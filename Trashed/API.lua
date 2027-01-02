-- Public read-only API for third-party addons (e.g., build evaluators, WeakAuras).
-- Keeps Trashed standalone: consumers declare OptionalDeps: Trashed and read _G.TrashedAPI.
local _, ns = ...
if not ns or not ns.active then return end

local Meter = ns.Trashed
local Log = ns.AutoCombatLog
local EH = ns.Ebonhold

local API_VERSION = 1
local VALID_EVENTS = {
    PULL_ENDED = true,
    SESSION_ENDED = true,
    RESET = true,
}

local callbacks = {
    PULL_ENDED = {},
    SESSION_ENDED = {},
    RESET = {},
}

local lastPullSummary = nil
local lastSessionSummary = nil

local function DeepCopy(val)
    if type(val) ~= "table" then return val end
    local out = {}
    for k, v in pairs(val) do
        out[k] = DeepCopy(v)
    end
    return out
end

local function FindSessionForRun(meterRun)
    if not meterRun or not Log then return nil end
    local active = Log.GetActiveSession and Log.GetActiveSession()
    if active and active.meter == meterRun then return active end
    local sessions = Log.GetSessions and Log.GetSessions()
    if type(sessions) == "table" then
        for i = #sessions, 1, -1 do
            if sessions[i] and sessions[i].meter == meterRun then
                return sessions[i]
            end
        end
    end
    return nil
end

local function ResolveGroupSize(kind, meterRun, segment)
    if kind == "pull" then
        if type(segment.groupSize) == "number" and segment.groupSize > 0 then
            return segment.groupSize
        end
        return segment.grouped and 2 or 1
    end
    local maxSize = 1
    if meterRun and type(meterRun.pulls) == "table" then
        for i = 1, #meterRun.pulls do
            local p = meterRun.pulls[i]
            local sz = (type(p.groupSize) == "number" and p.groupSize > 0) and p.groupSize
                or (p.grouped and 2 or 1)
            if sz > maxSize then maxSize = sz end
        end
    end
    return maxSize
end

local function ResolveTorment(kind, rec, segment)
    if kind == "pull" and type(segment.parts) == "table" then
        for name, part in pairs(segment.parts) do
            if name ~= "" and type(part) == "table" and type(part.tier) == "number" then
                return part.tier
            end
        end
    end
    if rec then
        local sf = rec.serverFacts
        if kind == "session" and sf and sf.runEnd and type(sf.runEnd.torment) == "number" then
            return sf.runEnd.torment
        end
        if sf and sf.runStart and type(sf.runStart.torment) == "number" then
            return sf.runStart.torment
        end
        if rec.build and type(rec.build.torment) == "number" then
            return rec.build.torment
        end
    end
    local snap = EH and EH.GetSnapshot and EH.GetSnapshot()
    if snap and snap.tormentKnown and type(snap.torment) == "number" then
        return snap.torment
    end
    return nil
end

local function ResolvePullFlags(kind, rec, meterRun, segment)
    if kind == "pull" then
        local isDummy = segment.isDummy == true
        local isBoss = segment.isBoss == true
        if not isBoss and not isDummy and (not rec or rec.kind ~= "trial") and type(segment.parts) == "table" then
            for name in pairs(segment.parts) do
                if name ~= "" then
                    isBoss = true
                    break
                end
            end
        end
        return isBoss, isDummy
    end
    local hasBoss, hasPulls, allDummy = false, false, true
    if meterRun and type(meterRun.pulls) == "table" then
        for i = 1, #meterRun.pulls do
            hasPulls = true
            local p = meterRun.pulls[i]
            local pBoss, pDummy = ResolvePullFlags("pull", rec, meterRun, p)
            if pBoss then hasBoss = true end
            if not pDummy then allDummy = false end
        end
    end
    return hasBoss, hasPulls and allDummy
end

local function BuildSnapshotFromRec(rec)
    local b = rec and rec.build
    if type(b) ~= "table" then return nil end
    local echoMap = {}
    if type(b.echoes) == "table" and type(b.echoes.list) == "table" then
        for i = 1, #b.echoes.list do
            local entry = b.echoes.list[i]
            if type(entry) == "table" and type(entry.spellId) == "number" and entry.spellId > 0 then
                echoMap[entry.spellId] = (echoMap[entry.spellId] or 0) + (tonumber(entry.stacks) or 1)
            end
        end
    end
    local talentsSummary = (type(b.talents) == "table" and type(b.talents.summary) == "string" and b.talents.summary ~= "")
        and b.talents.summary or nil
    return {
        classToken = b.classToken,
        talentsSummary = talentsSummary,
        echoes = echoMap,
        uniqueEchoes = (type(b.echoes) == "table" and tonumber(b.echoes.uniqueCount)) or 0,
        totalEchoStacks = (type(b.echoes) == "table" and tonumber(b.echoes.totalStacks)) or 0,
        masteryPct = type(b.stats) == "table" and b.stats.masteryPct or nil,
        versatilityPct = type(b.stats) == "table" and b.stats.versatilityPct or nil,
    }
end

local function FoldPlayerDamage(meterRun, node, playerKey, spellsOut, totals)
    if type(node) ~= "table" then return end
    if not node.actors then
        local children = node.parts or node.victims
        if type(children) == "table" then
            for _, child in pairs(children) do
                FoldPlayerDamage(meterRun, child, playerKey, spellsOut, totals)
            end
        end
        return
    end
    local sources = meterRun.sources or {}
    for key, actor in pairs(node.actors) do
        local src = sources[key]
        local isDirect = key == playerKey
        local isPet = (not isDirect) and (src ~= nil and src.owner == playerKey)
        if isDirect or isPet then
            totals.raw = totals.raw + (actor.raw or 0)
            totals.effective = totals.effective + (actor.effective or 0)
            totals.capHits = totals.capHits + (actor.capHits or 0)
            if type(actor.spells) == "table" then
                for id, sp in pairs(actor.spells) do
                    local row = spellsOut[id]
                    if not row then
                        row = {
                            id = id,
                            raw = 0,
                            effective = 0,
                            hits = 0,
                            crits = 0,
                            maxHit = 0,
                            capHits = 0,
                            hasDirect = false,
                            hasPet = false,
                        }
                        spellsOut[id] = row
                    end
                    row.raw = row.raw + (sp.raw or 0)
                    row.effective = row.effective + (sp.effective or 0)
                    row.hits = row.hits + (sp.hits or 0)
                    row.crits = row.crits + (sp.crits or 0)
                    local mx = sp.maxRaw or sp.max or 0
                    if mx > row.maxHit then row.maxHit = mx end
                    row.capHits = row.capHits + (sp.capHits or 0)
                    if isDirect then row.hasDirect = true else row.hasPet = true end
                end
            end
        end
    end
end

local function FoldPlayerHealing(meterRun, segment, playerKey)
    local heal = segment and segment.healing
    if type(heal) ~= "table" or type(heal.actors) ~= "table" then return 0 end
    local sources = meterRun.sources or {}
    local total = 0
    for key, actor in pairs(heal.actors) do
        local src = sources[key]
        if key == playerKey or (src and src.owner == playerKey) then
            total = total + (actor.effective or 0)
        end
    end
    return total
end

local function SumPlayerCasts(meterRun, segment, playerKey, spellId)
    if not segment or type(segment.casts) ~= "table" or not playerKey then return 0 end
    local sources = meterRun.sources or {}
    local total = 0
    for key, map in pairs(segment.casts) do
        if type(map) == "table" and map[spellId] then
            local src = sources[key]
            if key == playerKey or (src and src.owner == playerKey) then
                total = total + map[spellId]
            end
        end
    end
    return total
end

local function CountPlayerDeaths(kind, meterRun, segment, playerKey)
    if not meterRun or type(meterRun.deaths) ~= "table" or not playerKey then return 0 end
    local count = 0
    local pullNum = (kind == "pull") and segment.number or nil
    for i = 1, #meterRun.deaths do
        local d = meterRun.deaths[i]
        if d and d.victimKey == playerKey and (not pullNum or d.pull == pullNum) then
            count = count + 1
        end
    end
    return count
end

local function AppendUnique(out, seen, val)
    if type(val) ~= "number" or seen[val] then return end
    seen[val] = true
    out[#out + 1] = val
end

local function CollectPullBossIds(p, out, seen)
    if type(p) ~= "table" then return nil end
    local enc = p.encounter
    if type(p.bossNpcIds) == "table" then
        for i = 1, #p.bossNpcIds do AppendUnique(out, seen, p.bossNpcIds[i]) end
    end
    AppendUnique(out, seen, p.bossNpcId)
    if type(p.parts) == "table" then
        local partNames = {}
        for name in pairs(p.parts) do
            if type(name) == "string" and name ~= "" then
                partNames[#partNames + 1] = name
            end
        end
        table.sort(partNames)
        for i = 1, #partNames do
            local part = p.parts[partNames[i]]
            if type(part) == "table" then
                if not enc and type(part.encKey) == "string" then enc = part.encKey end
                if type(part.npcIds) == "table" then
                    for j = 1, #part.npcIds do AppendUnique(out, seen, part.npcIds[j]) end
                end
                AppendUnique(out, seen, part.npcId)
            end
        end
    end
    return enc
end

local function ResolveBossIds(kind, meterRun, segment)
    local ids, seen = {}, {}
    local enc = nil
    if kind == "pull" then
        enc = CollectPullBossIds(segment, ids, seen)
    elseif meterRun and type(meterRun.pulls) == "table" then
        for i = 1, #meterRun.pulls do
            CollectPullBossIds(meterRun.pulls[i], ids, seen)
        end
    end
    local bossNpcIds = #ids > 0 and ids or nil
    local bossNpcId = bossNpcIds and bossNpcIds[1] or nil
    return bossNpcId, bossNpcIds, enc
end

local function BuildResourcesSummary(kind, meterRun, segment, playerKey, duration)
    local res = segment and segment.resources
    local act = res and type(res.actors) == "table" and playerKey and res.actors[playerKey]
    if not act or not act.total or act.total <= 0 then return nil end
    local spellMeta = meterRun and meterRun.spells or {}
    local pTypes = Meter and Meter.POWER_TYPES or nil
    local byPower = {}
    if type(act.byPower) == "table" then
        for powerType, pb in pairs(act.byPower) do
            if type(pb) == "table" and (pb.total or 0) > 0 then
                local pInfo = pTypes and pTypes[powerType]
                local pTotal = pb.total
                local spellsOut = {}
                if type(pb.spells) == "table" then
                    for spellId, sp in pairs(pb.spells) do
                        if type(sp) == "table" and (sp.amt or 0) > 0 then
                            local meta = spellMeta[spellId]
                            local spellName = (meta and meta.name)
                                or (type(spellId) == "number" and GetSpellInfo and GetSpellInfo(spellId))
                                or tostring(spellId)
                            spellsOut[spellId] = {
                                id = spellId,
                                name = spellName,
                                total = sp.amt,
                                share = pTotal > 0 and (sp.amt / pTotal) or 0,
                                perSec = duration > 0 and (sp.amt / duration) or 0,
                                ticks = sp.ticks or 0,
                                maxGain = sp.max or 0,
                                from = sp.from,
                            }
                        end
                    end
                end
                byPower[powerType] = {
                    name = (pInfo and pInfo.name) or ("Power " .. tostring(powerType)),
                    total = pTotal,
                    perSec = duration > 0 and (pTotal / duration) or 0,
                    ticks = pb.ticks or 0,
                    maxGain = pb.max or 0,
                    spells = spellsOut,
                }
            end
        end
    end
    if not next(byPower) then return nil end
    return {
        total = act.total,
        byPower = byPower,
    }
end

local function BuildSummary(kind, rec, meterRun, segment)
    if not meterRun or not segment then return nil end
    local playerKey = meterRun.player
    local duration = Meter.Seconds(rec or { meter = meterRun }, segment, false) or 0
    if duration < 0 then duration = 0 end
    local activeTime = (playerKey and Meter.ActorActiveSeconds(segment, playerKey, duration)) or duration
    if activeTime < 0 then activeTime = 0 end

    local groupSize = ResolveGroupSize(kind, meterRun, segment)
    local isBoss, isDummy = ResolvePullFlags(kind, rec, meterRun, segment)
    local torment = ResolveTorment(kind, rec, segment)
    local bossNpcId, bossNpcIds, encounter = ResolveBossIds(kind, meterRun, segment)
    local zoneName = (rec and rec.zone) or meterRun.name
    local mapId = (rec and rec.mapId) or meterRun.mapId
        or (ns.Locale and ns.Locale.ResolveMapId and ns.Locale.ResolveMapId(zoneName)) or nil
    if not mapId and bossNpcId and ns.Locale and ns.Locale.BossByNpcId then
        local bInfo = ns.Locale.BossByNpcId(bossNpcId)
        if bInfo then mapId = bInfo.map end
    end

    local totals = { raw = 0, effective = 0, capHits = 0 }
    local rawSpells = {}
    if playerKey then
        FoldPlayerDamage(meterRun, segment, playerKey, rawSpells, totals)
    end

    local byOrigin = {
        Echo   = { raw = 0, effective = 0, share = 0, dps = 0, activeDps = 0 },
        Affix  = { raw = 0, effective = 0, share = 0, dps = 0, activeDps = 0 },
        Native = { raw = 0, effective = 0, share = 0, dps = 0, activeDps = 0 },
        Other  = { raw = 0, effective = 0, share = 0, dps = 0, activeDps = 0 },
    }

    local spells = {}
    local spellMeta = meterRun.spells or {}
    for id, row in pairs(rawSpells) do
        local meta = spellMeta[id]
        local spellName = (meta and meta.name) or (type(id) == "number" and GetSpellInfo and GetSpellInfo(id)) or tostring(id)
        local origin = (meta and meta.kind) or (Meter.ClassifyOrigin and Meter.ClassifyOrigin(id, spellName)) or "Other"
        if not byOrigin[origin] then origin = "Other" end
        local trigger, isPeriodic, triggerSpellId = nil, false, nil
        if type(id) == "number" and Meter.ProcSource then
            local trig, per, _, trigId = Meter.ProcSource(id)
            trigger = trig
            isPeriodic = per == true
            triggerSpellId = trigId
        end
        local share = totals.effective > 0 and (row.effective / totals.effective) or 0
        local dps = duration > 0 and (row.effective / duration) or 0
        spells[id] = {
            id = id,
            name = spellName,
            kind = origin,
            trigger = trigger,
            triggerSpellId = triggerSpellId,
            isPeriodic = isPeriodic,
            isPet = row.hasPet and not row.hasDirect,
            raw = row.raw,
            effective = row.effective,
            share = share,
            dps = dps,
            hits = row.hits,
            crits = row.crits,
            casts = SumPlayerCasts(meterRun, segment, playerKey, id),
            maxHit = row.maxHit,
            capHits = row.capHits,
        }
        local ob = byOrigin[origin]
        ob.raw = ob.raw + row.raw
        ob.effective = ob.effective + row.effective
    end

    for _, ob in pairs(byOrigin) do
        ob.share = totals.effective > 0 and (ob.effective / totals.effective) or 0
        ob.dps = duration > 0 and (ob.effective / duration) or 0
        ob.activeDps = activeTime > 0 and (ob.effective / activeTime) or 0
    end

    local healingEff = playerKey and FoldPlayerHealing(meterRun, segment, playerKey) or 0
    local playerSrc = playerKey and meterRun.sources and meterRun.sources[playerKey] or nil
    local buildRec = rec and rec.build or nil
    local playerDps = duration > 0 and (totals.effective / duration) or 0
    local playerActiveDps = activeTime > 0 and (totals.effective / activeTime) or 0

    local realHp = nil
    local playerRealDps = nil
    local playerRealActiveDps = nil
    local rh = Meter.RealHpSummary and Meter.RealHpSummary(segment) or nil
    if rh then
        local rhDps = duration > 0 and (rh.dropped / duration) or 0
        local rhActiveDps = activeTime > 0 and (rh.dropped / activeTime) or 0
        realHp = {
            scope = (groupSize == 1) and "solo" or "group",
            dropped = rh.dropped,
            healed = rh.healed,
            logged = rh.logged,
            excess = rh.excess,
            overflow = rh.overflow == true,
            capHits = rh.capHits or 0,
            realDps = rhDps,
            realActiveDps = rhActiveDps,
        }
        if groupSize == 1 and rh.dropped > 0 then
            playerRealDps = rhDps
            playerRealActiveDps = rhActiveDps
        end
    end

    local endedAt = (kind == "session" and rec and rec.endedAtEpoch)
        or (type(time) == "function" and time()) or 0

    return {
        apiVersion = API_VERSION,
        kind = kind,
        sessionId = rec and rec.id or nil,
        pullNumber = (kind == "pull") and segment.number or nil,
        pullCount = (kind == "session") and (meterRun.pulls and #meterRun.pulls or 0) or 1,
        name = segment.name or (rec and rec.zone) or "Unknown",
        zone = (rec and rec.zone) or meterRun.name or "Unknown",
        mapId = mapId,
        bossNpcId = bossNpcId,
        bossNpcIds = bossNpcIds,
        encounter = encounter,
        instanceType = (rec and rec.kind) or "open_world",
        isBoss = isBoss,
        isDummy = isDummy,
        torment = torment,
        groupSize = groupSize,
        duration = duration,
        activeTime = activeTime,
        endedAt = endedAt,
        player = {
            name = (playerSrc and playerSrc.name) or (buildRec and buildRec.name) or (UnitName and UnitName("player")) or "Player",
            classToken = (playerSrc and playerSrc.classToken) or (buildRec and buildRec.classToken) or (UnitClass and select(2, UnitClass("player"))) or nil,
            level = (buildRec and buildRec.level) or (UnitLevel and UnitLevel("player")) or nil,
            avgIlvl = buildRec and buildRec.avgIlvl or nil,
            damageRaw = totals.raw,
            damageEffective = totals.effective,
            dps = playerDps,
            activeDps = playerActiveDps,
            realDps = playerRealDps,
            realActiveDps = playerRealActiveDps,
            healingEffective = healingEff,
            hps = duration > 0 and (healingEff / duration) or 0,
            deaths = CountPlayerDeaths(kind, meterRun, segment, playerKey),
            capHits = totals.capHits,
        },
        realHp = realHp,
        byOrigin = byOrigin,
        spells = spells,
        resources = BuildResourcesSummary(kind, meterRun, segment, playerKey, duration),
        build = BuildSnapshotFromRec(rec),
    }
end

local function Emit(event, payload)
    local map = callbacks[event]
    if not map or not next(map) then return end
    local owners = {}
    for owner in pairs(map) do
        owners[#owners + 1] = owner
    end
    table.sort(owners)
    for i = 1, #owners do
        local fn = map[owners[i]]
        if type(fn) == "function" then
            if payload ~= nil then
                pcall(fn, DeepCopy(payload))
            else
                pcall(fn)
            end
        end
    end
end

function ns.OnApiPullEnded(closedPull, meterRun)
    if not closedPull or not meterRun then return end
    local rec = FindSessionForRun(meterRun)
    local summary = BuildSummary("pull", rec, meterRun, closedPull)
    if not summary then return end
    lastPullSummary = summary
    Emit("PULL_ENDED", summary)
end

function ns.OnApiSessionEnded(rec)
    if not rec or not rec.meter then return end
    local summary = BuildSummary("session", rec, rec.meter, rec.meter)
    if not summary then return end
    lastSessionSummary = summary
    Emit("SESSION_ENDED", summary)
end

function ns.OnApiReset(scope)
    if scope == "sessions" then
        lastPullSummary = nil
        lastSessionSummary = nil
    end
    Emit("RESET")
end

local API = {}

function API.GetVersion()
    return API_VERSION, ns.version
end

function API.IsRecording()
    return Meter and Meter.Recording and Meter.Recording() == true or false
end

function API.RegisterCallback(owner, event, fn)
    if type(owner) ~= "string" or owner == "" then
        return false, "owner must be a non-empty string"
    end
    if not VALID_EVENTS[event] then
        return false, "unknown event: " .. tostring(event)
    end
    if type(fn) ~= "function" then
        return false, "callback must be a function"
    end
    callbacks[event][owner] = fn
    return true
end

function API.UnregisterCallback(owner, event)
    if type(owner) ~= "string" or owner == "" then
        return false
    end
    if event == nil then
        for _, map in pairs(callbacks) do
            map[owner] = nil
        end
        return true
    end
    if not VALID_EVENTS[event] then
        return false
    end
    callbacks[event][owner] = nil
    return true
end

function API.GetLastPull()
    if lastPullSummary then
        return DeepCopy(lastPullSummary)
    end
    local activePull = Meter and Meter.ActivePull and Meter.ActivePull() or nil
    local sessions = Log and Log.GetSessions and Log.GetSessions()
    if type(sessions) == "table" then
        for i = #sessions, 1, -1 do
            local rec = sessions[i]
            local m = rec and rec.meter
            if m and type(m.pulls) == "table" then
                for j = #m.pulls, 1, -1 do
                    if m.pulls[j] and m.pulls[j] ~= activePull then
                        return BuildSummary("pull", rec, m, m.pulls[j])
                    end
                end
            end
        end
    end
    return nil
end

function API.GetCurrentPull()
    if not Meter or not Meter.ActivePull then return nil end
    local activePull, activeRun = Meter.ActivePull()
    if not activePull or not activeRun then return nil end
    local rec = FindSessionForRun(activeRun)
    return BuildSummary("pull", rec, activeRun, activePull)
end

function API.GetLastSession()
    if lastSessionSummary then
        return DeepCopy(lastSessionSummary)
    end
    local sessions = Log and Log.GetSessions and Log.GetSessions()
    if type(sessions) == "table" then
        for i = #sessions, 1, -1 do
            local rec = sessions[i]
            if rec and rec.finalized and rec.meter then
                return BuildSummary("session", rec, rec.meter, rec.meter)
            end
        end
    end
    return nil
end

function API.GetSessions(limit)
    local out = {}
    local sessions = Log and Log.GetSessions and Log.GetSessions()
    if type(sessions) ~= "table" then return out end
    local maxCount = (type(limit) == "number" and limit > 0) and math.floor(limit) or #sessions
    for i = #sessions, 1, -1 do
        local rec = sessions[i]
        if rec and rec.meter then
            out[#out + 1] = BuildSummary("session", rec, rec.meter, rec.meter)
            if #out >= maxCount then break end
        end
    end
    return out
end

function API.ClassifySpell(spellId, spellName)
    local kind = (Meter and Meter.ClassifyOrigin) and Meter.ClassifyOrigin(spellId, spellName) or "Other"
    local trigger, isPeriodic, triggerSpellId = nil, false, nil
    if type(spellId) == "number" and Meter and Meter.ProcSource then
        local trig, per, _, trigId = Meter.ProcSource(spellId)
        trigger = trig
        isPeriodic = per == true
        triggerSpellId = trigId
    end
    return kind, trigger, isPeriodic, triggerSpellId
end

ns.API = API
_G.TrashedAPI = API
