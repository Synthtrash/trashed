local _, ns = ...
if not ns.active then return end

-- The combat logger owns session boundaries, Trial phases, build snapshots and CLEU decoding.
-- Summaries and bounded encounter traces are saved. Ownership and in-flight clocks die with the run.
local Meter = {}
ns.Trashed = Meter
local MAX_RUNS, MAX_PULLS, MAX_DEATHS, MAX_VICTIMS, MAX_PETS = 12, 80, 16, 40, 60
local MAX_RECENT = 25
local ACTIVE_IDLE_GAP = 5
local run, pull, entered, firstHit, lastHit, owners, deadOwners, targets, bosses, petKeys
local victims, defeated, shieldStacks, guidToUnit, lastDeathAt
local buffStacks, effectIndex, effectUntil, effectNames
local floor, max, min = math.floor, math.max, math.min
local band = bit and bit.band
local function Flag(flags, bitValue)
    if not flags then return false end
    if band then return band(flags, bitValue) ~= 0 end
    return floor(flags / bitValue) % 2 == 1
end

-- WotLK 3.3.5a absorb shield spell IDs + lowercased name fallback (any rank).
local ABSORB_SHIELD_IDS = {
    -- Power Word: Shield
    [17] = true, [592] = true, [600] = true, [3747] = true, [6065] = true, [6066] = true,
    [10898] = true, [10899] = true, [10900] = true, [10901] = true,
    [25217] = true, [25218] = true, [48065] = true, [48066] = true,
    -- Divine Aegis, Sacred Shield, Val'anyr (Protection of Ancient Kings)
    [47753] = true, [58597] = true, [64413] = true,
    -- Ice Barrier
    [11426] = true, [13031] = true, [13032] = true, [13033] = true,
    [27134] = true, [33405] = true, [43038] = true, [43039] = true,
    -- Mana Shield
    [1463] = true, [8494] = true, [8495] = true, [10191] = true,
    [10192] = true, [10193] = true, [27131] = true, [43020] = true,
    -- Fire Ward, Frost Ward, Shadow Ward
    [543] = true, [43010] = true,
    [6143] = true, [43012] = true,
    [6229] = true, [47891] = true,
    -- Sacrifice (Voidwalker), Anti-Magic Shell
    [7812] = true, [47986] = true, [48707] = true,
}
local ABSORB_SHIELD_NAMES = {
    ["power word: shield"] = true,
    ["divine aegis"] = true,
    ["sacred shield"] = true,
    ["protection of ancient kings"] = true,
    ["ice barrier"] = true,
    ["mana shield"] = true,
    ["fire ward"] = true,
    ["frost ward"] = true,
    ["shadow ward"] = true,
    ["sacrifice"] = true,
    ["anti-magic shell"] = true,
}

-- Damage children whose IDs differ from the learned spell. Never classify a stock spell by
-- name alone (e.g. Mage Fire Blast vs 155100), or infer the trigger of a native follow-up.
local children = {
    [153100] = "Affix", [154100] = "Affix", [154101] = "Affix", [154400] = "Affix",
    [154800] = "Affix", [155000] = "Affix", [155100] = "Affix", [155200] = "Affix", [155400] = "Affix",
    [200015] = "Echo", [200043] = "Echo", [200233] = "Echo", [200235] = "Echo",
    [200600] = "Echo", [200608] = "Echo", [200610] = "Echo", [200611] = "Echo", [200612] = "Echo",
    [200643] = "Echo", [200664] = "Echo", [200757] = "Echo", [200847] = "Echo", [200848] = "Echo",
    [200854] = "Echo", [200868] = "Echo",
    [201435] = "Echo", [201436] = "Echo", [201443] = "Echo", [201449] = "Echo", [201761] = "Echo",
    [1000041] = "Echo", [1003013] = "Echo", [1003017] = "Echo", [1003028] = "Echo", [1003029] = "Echo", [1003089] = "Echo",
    [1060055] = "Echo", [1063005] = "Echo", [1063017] = "Echo", [1063023] = "Echo", [1063028] = "Echo",
    [1063056] = "Echo", [1063079] = "Echo", [1063085] = "Echo", [1063087] = "Echo", [1063088] = "Echo",
    [104891] = "Native", -- Earthen Cleave
}
-- Ebonhold Spell.dbc trigger links and parent spell descriptions. Some payoff
-- spells report SPELL_DAMAGE even though a periodic aura fired them (200584 -> 200643).
-- Never infer a parent from an adjacent hit, a buff snapshot or a shared name.
local triggers = {
    [10444] = "Flametongue Weapon", [25504] = "Windfury Weapon", [92006] = "Lava Lash",
    [100582] = "Killing blow", [100902] = "Enduring Vitality", [100942] = "Second Wind",
    [101438] = "Momentum stacks", [103649] = "Overpowering Force", [111339] = "Killing blow",
    [156700] = "Vampirism", [200600] = "Drillmaster's Rebuke",
    [200608] = "Edict of the Four", [200610] = "Edict of the Four",
    [200611] = "Edict of the Four", [200612] = "Edict of the Four",
    [200643] = "Crypt Lord's Swarm", [200847] = "Constellations", [200848] = "Falling Stars",
    [201435] = "Unstable Infusion", [1003017] = "Enrage", [1003028] = "Heroic Strike",
    [1003029] = "Cleave", [1003089] = "Bloodrage", [1060055] = "Flame Shock",
    [1063005] = "Maelstrom Weapon", [1063023] = "Stormstrike", [1063056] = "Spirit Wolves",
    [1063079] = "Windfury Attack", [1063085] = "Flametongue Attack",
    [1063087] = "Rolling Thunder", [1063088] = "Rolling Thunder",
}
local periodic = {[100902] = true, [100942] = true, [155400] = true, [200643] = true, [200664] = true}

function Meter.ProcSource(id)
    local kind = children[id]
    return triggers[id] or (kind ~= "Native" and kind or nil), periodic[id], kind
end

local perkIndex, affixIndex, names, passives
local function Origin(id, name)
    if type(id) ~= "number" then return "Other" end -- environmental damage has a hazard name, not a spell ID
    if id < 100000 then return "Native" end
    if children[id] then return children[id] end
    local eh = _G.ProjectEbonhold
    if not eh then return "Other" end
    local perks, affixes = eh.PerkDatabase, eh.AffixDatabase
    if perks and perks[id] then return "Echo" end
    if not names or perks ~= perkIndex or affixes ~= affixIndex then
        perkIndex, affixIndex, names, passives = perks, affixes, {}, {}
        for _, p in pairs(perks or {}) do
            if p.comment then
                local n = p.comment:gsub(" %- %a+$", ""):gsub("^[%a ]+ %- ", "")
                names[n] = true
            end
        end
        for _, family in pairs(affixes and affixes.families or {}) do
            for _, rank in pairs(family.ranks or {}) do
                if rank.passiveId then passives[rank.passiveId] = true end
            end
        end
    end
    if passives[id] or (affixes and affixes.bySpell and affixes.bySpell[id]) then return "Affix" end
    if id >= 200000 and type(name) == "string" and (names[name] or names[name:match("%((.-)%)$") or ""]) then return "Echo" end
    return "Other"
end

local function TargetGroup(name)
    return {name = name, raw = 0, effective = 0, seconds = 0, victims = {}}
end

-- The same ID (especially Melee) can deal different damage across attackers
-- and pulls. Zero denotes a mixed total; old recordings have no school.
local function MergeSchool(a, b)
    if a and b and a ~= b then return 0 end
    return a or b
end

local function TouchActive(segment, key, now)
    if not segment or not key or not now then return end
    local map = segment.active
    if not map then map = {}; segment.active = map end
    local a = map[key]
    if not a then
        map[key] = { first = now, last = now, sec = 0 }
        return
    end
    local dt = now - a.last
    if dt > 0 then
        a.sec = a.sec + (dt <= ACTIVE_IDLE_GAP and dt or 1)
        a.last = now
    end
end

local function Add(segment, key, id, raw, effective, crit, school, now)
    segment.raw = segment.raw + raw
    segment.effective = segment.effective + effective
    local actor = segment.actors[key]
    if not actor then
        actor = { raw = 0, effective = 0, spells = {} }
        segment.actors[key] = actor
    end
    actor.raw = actor.raw + raw
    actor.effective = actor.effective + effective
    if now then
        if not actor.activeFirst then
            actor.activeFirst, actor.activeLast, actor.activeSec = now, now, 0
        else
            local dt = now - actor.activeLast
            if dt > 0 then
                actor.activeSec = actor.activeSec + (dt <= ACTIVE_IDLE_GAP and dt or 1)
                actor.activeLast = now
            end
        end
    end
    local spell = actor.spells[id]
    if not spell then
        spell = { raw = 0, effective = 0, hits = 0, crits = 0, maxRaw = 0, maxEffective = 0 }
        actor.spells[id] = spell
    end
    if school and school ~= spell.school then spell.school = MergeSchool(spell.school, school) end
    spell.raw = spell.raw + raw
    spell.effective = spell.effective + effective
    spell.hits = spell.hits + 1
    if crit then spell.crits = spell.crits + 1 end
    spell.maxRaw = max(spell.maxRaw, raw)
    spell.maxEffective = max(spell.maxEffective, effective)
end

local function AddAbsorb(segment, key, id, amount)
    if not segment or not amount or amount <= 0 then return end
    segment.absorbs = (segment.absorbs or 0) + amount
    local actor = segment.actors and segment.actors[key]
    if actor then
        actor.absorbs = (actor.absorbs or 0) + amount
        local spell = actor.spells and actor.spells[id]
        if spell then spell.absorbs = (spell.absorbs or 0) + amount end
    end
end

function Meter.ActorActiveSeconds(part, key, fallbackSec)
    if part and key then
        local a = part.active and part.active[key]
        if a and a.sec ~= nil then return max(1, a.sec) end
        local actor = part.actors and part.actors[key]
        if actor and actor.activeSec ~= nil then return max(1, actor.activeSec) end
    end
    return fallbackSec
end

function Meter.ActorRate(part, key, total, fallbackSec, useActive)
    local sec = (useActive ~= false) and Meter.ActorActiveSeconds(part, key, fallbackSec) or (fallbackSec or 0)
    if not sec or sec <= 0 then return 0, 0 end
    return (total or 0) / sec, sec
end

-- Only outgoing damage is partitioned by boss. A heal or incoming hit belongs to
-- the whole pull, even when the fight involves multiple bosses and adds.
local function Channel(segment, field)
    local data = segment[field]
    if not data then
        data = { raw = 0, effective = 0, actors = {} }
        segment[field] = data
    end
    return data
end

-- Each encounter starts at zero. A run shares one sample budget.
local MAX_SAMPLES = 512
local channels = {"damage", "taken", "healing", "received"}
local function Accumulate(bin, field, raw, effective, peak, id, source, at, crit)
    local a = bin[field]
    if not a then
        bin[field] = {raw, effective, peak, id, source, at, crit}
    else
        a[1], a[2] = a[1] + raw, a[2] + effective
        if peak > a[3] then a[3], a[4], a[5], a[6], a[7] = peak, id, source, at, crit end
    end
end

local function Compact(series)
    local oldest = run.pulls[1].number
    local n, prev = 0, nil
    for _, bin in ipairs(series) do
        if bin.pull >= oldest then
            bin.slot = floor(bin.slot / 2)
            if prev and bin.slot == prev.slot and bin.pull == prev.pull then
                for _, field in ipairs(channels) do
                    if bin[field] then Accumulate(prev, field, unpack(bin[field])) end
                end
                prev.meleeStart = prev.meleeStart or bin.meleeStart
                prev.meleeEnd = bin.meleeEnd or prev.meleeEnd
            else
                n, prev = n + 1, bin
                series[n] = bin
            end
        end
    end
    for i = #series, n + 1, -1 do series[i] = nil end
    series.step = series.step * 2
end

local function BossName(rec, name, guid)
    if not name then return end
    if bosses[name] == nil then bosses[name] = ns.Bosses.MeterBoss(rec, name, guid) or false end
    return bosses[name]
end

-- Wrath creature GUIDs encode the NPC ID in hex. Also accept server-specific
-- training dummies by name, but not invisible encounter helpers named "Dummy".
local dummyIDs = {[31144] = true, [31146] = true, [32666] = true, [32667] = true}
local function TrainingDummy(name, guid, flags)
    if Flag(flags, 0x400) then return false end
    return name and (name:find("Training Dummy", 1, true) or name == "Practice Dummy" or name == "Target Dummy")
        or guid:sub(1, 6) == "0xF130" and dummyIDs[tonumber(guid:sub(7, 12), 16)]
end

local timelineTargets
local function Engage(name, guid, t, dummy)
    if not timelineTargets then
        timelineTargets, defeated = {}, {}
        pull.name, pull.timelineStart = name, t
        if UnitAttackSpeed then pull.meleeEnd = t end
    end
    pull.timelineEnd = nil
    -- Practice uses the pull clock, never a boss segment or kill record.
    if dummy then timelineTargets[guid] = pull; return end
    local part = pull.parts[name]
    if not part then
        part = TargetGroup(name)
        pull.parts[name] = part
        part.startT = t
        if UnitAttackSpeed then part.meleeEnd = t end
        local snap = ns.Ebonhold.GetSnapshot()
        part.tier = snap and snap.torment or nil
    end
    timelineTargets[guid] = part
    return part
end

local function Swing(part, t, speed)
    part.meleeGap = (part.meleeGap or 0) + max(0, t - part.meleeEnd)
    part.meleeEnd = max(part.meleeEnd, t + speed)
end

function Meter.MeleeTime(part, start, stop)
    if part.meleeEnd and stop > start then
        return max(0, min(stop, part.meleeEnd) - start - (part.meleeGap or 0))
    end
end

local function Kill(rec, part, name, t)
    defeated[name] = true
    for _, alive in pairs(timelineTargets) do if alive == part then return end end
    if part.killed or not ns.Bosses.MeterBossComplete(part.name, defeated) then return end
    part.killed = true
    part.seconds = t - part.startT
    local tier, snap = part.tier, ns.Ebonhold.GetSnapshot()
    local snapTier = snap and snap.torment or nil
    -- A kill inside one client frame has no measurable time or rate.
    -- Skip if Torment changed mid-fight; allow non-Ebonhold nil/nil (recorded as T0).
    if part.seconds <= 0 or tier ~= snapTier then return end
    local pbTier = tier or 0
    local damage = Meter.Personal(rec, "effective", nil, part)
    if damage <= 0 then return end
    local mode = pull.grouped and "Group" or "Solo"
    local instDiff, raidSize = rec.instanceDiff, rec.raidSize
    if (not instDiff or not raidSize) and GetInstanceInfo then
        local ok, _, _, dIdx, _, maxP = pcall(GetInstanceInfo)
        if ok then
            instDiff = instDiff or dIdx
            raidSize = raidSize or maxP
        end
    end
    local keyParts = {rec.kind, rec.zone, part.name, pbTier, mode}
    if (raidSize and raidSize > 0) or (instDiff and instDiff > 0) then
        keyParts[#keyParts + 1] = tostring(raidSize or 0) .. "x" .. tostring(instDiff or 0)
    end
    local key = table.concat(keyParts, ":")
    part.match, part.mode = key, mode
    local records = ns.GetCharStore("meterRecords", true)
    if not records then return end
    local best = records[key] or {scope = "boss", name = part.name, zone = rec.zone, tier = pbTier, mode = mode,
        raidSize = raidSize, instanceDiff = instDiff, difficultyName = rec.difficultyName}
    best.scope = "boss"
    records[key] = best
    local wins = {}
    if not best.seconds or part.seconds < best.seconds then
        best.seconds = part.seconds
        wins[#wins + 1] = "Time"
    end
    local dps = damage / part.seconds
    if not best.dps or dps > best.dps then
        best.dps = dps
        wins[#wins + 1] = "DPS"
    end
    local active = Meter.MeleeTime(part, part.startT, t)
    if active and active > 0 and (not best.melee or active / part.seconds > best.melee) then
        best.melee = active / part.seconds
        wins[#wins + 1] = "Melee"
    end
    if #wins > 0 then
        best.run, best.pull = rec.id, pull.number
        part.best = table.concat(wins, " · ")
        pull.best = part.best
        local bt = GetTime and GetTime() or 0
        part.bestAt, pull.bestAt = bt, bt
    end
end

function Meter.RecordInstanceBest(rec)
    if not rec or not rec.meter or rec.incomplete then return end
    if rec.kind ~= "dungeon" and rec.kind ~= "raid" and rec.kind ~= "trial" then return end
    local m = rec.meter
    local sec = (rec.kind == "trial" and rec.trialResult and type(rec.trialResult.elapsedMs) == "number" and rec.trialResult.elapsedMs > 0)
        and (rec.trialResult.elapsedMs / 1000) or Meter.Seconds(rec, m)
    local damage = Meter.Personal(rec, "effective")
    if not sec or sec <= 0 or damage <= 0 then return end
    local bossKills, grouped, firstPullT, lastBossEndT = 0, false, nil, nil
    for _, p in ipairs(m.pulls or {}) do
        if p.grouped then grouped = true end
        if p.startT and (not firstPullT or p.startT < firstPullT) then
            firstPullT = p.startT
        end
        for name, bp in pairs(p.parts or {}) do
            if name ~= "" and bp.killed then
                bossKills = bossKills + 1
                local killT = (bp.startT or p.startT or 0) + (bp.seconds or 0)
                if not lastBossEndT or killT > lastBossEndT then lastBossEndT = killT end
            end
        end
    end
    if rec.kind ~= "trial" and bossKills == 0 then return end
    if rec.kind == "trial" and not rec.trialResult and sec < 10 then return end
    local wallSpan = (firstPullT and lastBossEndT and lastBossEndT > firstPullT) and (lastBossEndT - firstPullT) or nil
    local clearSec = rec.kind == "trial" and sec or (wallSpan and max(sec, wallSpan) or sec)
    rec.clearSeconds = clearSec
    m.clearSeconds = clearSec
    local pbTier = (rec.build and rec.build.torment) or 0
    local mode = grouped and "Group" or "Solo"
    local instDiff, raidSize = rec.instanceDiff, rec.raidSize
    local label = rec.zone or "Unknown"
    if rec.kind == "trial" then
        label = (rec.trial == 1 and "Trial of the Champion") or (rec.trial == 3 and "Trial of the Crusader") or label
    end
    local keyParts = {"instance", rec.kind, label, pbTier, mode}
    if (raidSize and raidSize > 0) or (instDiff and instDiff > 0) then
        keyParts[#keyParts + 1] = tostring(raidSize or 0) .. "x" .. tostring(instDiff or 0)
    end
    local key = table.concat(keyParts, ":")
    local records = ns.GetCharStore("meterRecords", true)
    if not records then return end
    local best = records[key] or {scope = "instance", kind = rec.kind, name = label, zone = rec.zone or label,
        tier = pbTier, mode = mode, raidSize = raidSize, instanceDiff = instDiff, difficultyName = rec.difficultyName}
    best.scope = "instance"
    records[key] = best
    local wins = {}
    if rec.kind ~= "trial" then
        local prevKills = best.bossKills or 0
        if not best.clearSeconds or (bossKills > prevKills) or (bossKills == prevKills and clearSec < best.clearSeconds) then
            best.clearSeconds = clearSec
            best.seconds = sec
            best.bossKills = bossKills
            wins[#wins + 1] = "Clear"
        end
    elseif not best.clearSeconds or clearSec < best.clearSeconds then
        best.clearSeconds = clearSec
        best.seconds = sec
    end
    local dps = damage / sec
    if not best.dps or dps > best.dps then
        best.dps = dps
        wins[#wins + 1] = "DPS"
    end
    local score = rec.trialResult and rec.trialResult.score
    if score and (not best.score or score > best.score) then
        best.score = score
        wins[#wins + 1] = "Score"
    end
    if #wins > 0 then
        best.run, best.pull = rec.id, 0
        best.bossKills = max(best.bossKills or 0, bossKills)
        rec.best = table.concat(wins, " · ")
        m.best = rec.best
        local bt = GetTime and GetTime() or 0
        rec.bestAt, m.bestAt = bt, bt
    end
end

-- These queued attacks replace a white swing. Match localized names across ranks.
local replacements = {}
for _, id in ipairs({78, 845, 6807, 56815, 2973}) do -- Heroic Strike, Cleave, Maul, Rune Strike, Raptor Strike
    local name = GetSpellInfo(id)
    if name then replacements[name] = true end
end

local function IsSwing(event, id, spell)
    return event == "SWING_DAMAGE" or event == "SWING_MISSED"
        or ((event == "SPELL_DAMAGE" or event == "SPELL_MISSED") and id < 100000 and replacements[spell])
end

local function Sample(t, field, key, id, raw, effective, crit, swing)
    if not timelineTargets or pull.timelineEnd then return end
    local s = run.timeline
    if not s then
        s = {step = .25}
        run.timeline = s
    end
    local at, number = t - pull.timelineStart, pull.number
    local bin, slot = s[#s], floor(at / s.step)
    while #s >= MAX_SAMPLES and (bin.pull ~= number or bin.slot ~= slot) do
        Compact(s)
        bin, slot = s[#s], floor(at / s.step)
    end
    if not bin or bin.pull ~= number or bin.slot ~= slot then
        bin = {slot = slot, pull = number}
        s[#s + 1] = bin
    end
    if field then Accumulate(bin, field, raw, effective, raw, id, key, at, crit) end
    if swing and pull.meleeEnd then
        -- Wrath doesn't identify the hand. Cover one fast-hand interval, merging
        -- overlaps. Keep exact gaps independent of the display's sample resolution.
        local speed, off = UnitAttackSpeed("player")
        if not speed or speed <= 0 then pull.meleeEnd, swing.meleeEnd = nil, nil; return end
        if off and off > 0 then speed = min(speed, off) end
        Swing(pull, t, speed)
        if swing ~= pull then Swing(swing, t, speed) end
        bin.meleeStart, bin.meleeEnd = bin.meleeStart or t, pull.meleeEnd
    end
end

local function Record(t, field, key, id, raw, effective, crit, school, now, isAbsorb)
    local rc = Channel(run, field)
    Add(rc, key, id, raw, effective, crit, school, field == "healing" and now or nil)
    if isAbsorb then AddAbsorb(rc, key, id, effective) end
    if pull then
        local pc = Channel(pull, field)
        Add(pc, key, id, raw, effective, crit, school, field == "healing" and now or nil)
        if isAbsorb then AddAbsorb(pc, key, id, effective) end
    end
    Sample(t, field, key, id, raw, effective, crit)
end

local function Owner(unit, pet)
    local guid = UnitGUID(unit)
    if not guid then return end
    if guidToUnit then guidToUnit[guid] = unit end
    local source = run.sources[guid]
    if not source then
        source = { name = UnitName(unit) or guid }
        run.sources[guid] = source
    end
    local _, class = UnitClass(unit)
    source.classToken = class or source.classToken
    local petGUID = UnitGUID(pet)
    if petGUID and petGUID ~= guid then
        owners[petGUID] = guid
        if deadOwners then deadOwners[petGUID] = nil end
        if guidToUnit then guidToUnit[petGUID] = pet end
    end
end

local function GroupSize()
    return max(GetNumRaidMembers(), GetNumPartyMembers() + 1)
end

function Meter.Roster()
    if not run or not UnitGUID then return end
    if pull and pull.groupSize ~= 0 and pull.groupSize ~= GroupSize() then
        pull.grouped, pull.groupSize = true, 0 -- roster changed during this pull
        Meter.Dirty()
    end
    guidToUnit = {}
    Owner("player", "pet")
    local raid = GetNumRaidMembers()
    local prefix = raid > 0 and "raid" or "party"
    for i = 1, (raid > 0 and raid or GetNumPartyMembers()) do
        Owner(prefix .. i, prefix .. "pet" .. i)
    end
end

local function Attach(rec, playerGUID)
    run = rec.meter
    if not run then
        run = {name = rec.zone, raw = 0, effective = 0, seconds = 0, actors = {}}
        rec.meter = run
        run.pulls, run.sources, run.spells, run.count = {}, {}, {}, 0
    end
    run.player = playerGUID
    if playerGUID then run.sources[playerGUID] = { name = rec.build.name, classToken = rec.build.classToken } end
    owners, deadOwners, targets, bosses, petKeys = {}, {}, {}, {}, {}
    shieldStacks, guidToUnit, lastDeathAt = {}, {}, {}
    effectNames, effectIndex, effectUntil = nil, nil, nil
    Meter.Roster()
end

local function Source(guid, name, flags)
    if not guid then return end
    if guid == run.player then return guid end
    local owner = owners[guid]
    if not owner and (not flags or flags % 8 == 0) then return end
    if not owner and Flag(flags, 0x400) then return guid end
    if not owner and not Flag(flags, 0x1000) and not Flag(flags, 0x2000)
        and not (Flag(flags, 0x800) and Flag(flags, 0x1)) then return end
    if not owner and Flag(flags, 1) then owner = run.player end
    -- A new summon can reuse a GUID. Retain the individual even when its owner
    -- summons another wolf with the same name and GUID in the same fight.
    -- Once MAX_PETS buckets exist, collapse new pets by name to bound run.sources.
    local key = petKeys[guid]
    if not key then
        if (run.petCount or 0) >= MAX_PETS then
            key = "pet:" .. (name or "Pet")
            petKeys[guid] = key
            if not run.sources[key] then
                run.sources[key] = { name = name or "Pet", owner = owner }
            end
        else
            run.petCount = (run.petCount or 0) + 1
            key = "pet:" .. run.petCount
            petKeys[guid] = key
            run.sources[key] = { name = (name or "Pet") .. " #" .. run.petCount, owner = owner }
        end
    end
    return key, owner
end

local function IsAbsorbShield(spellId, spellName)
    if spellId and ABSORB_SHIELD_IDS[spellId] then return true end
    if type(spellName) == "string" then
        return ABSORB_SHIELD_NAMES[spellName:lower()] == true
    end
    return false
end

local function MarkDeadOwner(dest, now)
    if owners and dest and owners[dest] then
        if not deadOwners then deadOwners = {} end
        deadOwners[dest] = now + 5
    end
    if shieldStacks and dest then shieldStacks[dest] = nil end
end

local function TrackActiveHit(key, owner, part, now)
    TouchActive(pull, key, now)
    TouchActive(part, key, now)
    if owner then
        TouchActive(run, owner, now)
        TouchActive(pull, owner, now)
        TouchActive(part, owner, now)
    end
end

local function RecordTargetPair(t, dest, key, id, raw, effective, crit, school, now, healing, toMe)
    local field = healing and "received" or "taken"
    local byField = healing and "receivedBy" or "takenBy"
    if toMe then
        Record(t, field, key, id, raw, effective, crit, school, now)
    end
    Add(Channel(run, byField), dest, id, raw, effective, crit, school)
    Add(Channel(pull, byField), dest, id, raw, effective, crit, school)
    return field
end

local function PruneDeadOwners(now)
    if not deadOwners then return end
    for guid, exp in pairs(deadOwners) do
        if exp <= now then
            deadOwners[guid] = nil
            if owners then owners[guid] = nil end
            if petKeys then petKeys[guid] = nil end
        end
    end
end

local function TopShieldCaster(dstGUID, now)
    local stack = shieldStacks and shieldStacks[dstGUID]
    if not stack then return nil end
    for i = #stack, 1, -1 do
        local entry = stack[i]
        if entry.expires < now then
            table.remove(stack, i)
        else
            return entry
        end
    end
    shieldStacks[dstGUID] = nil
    return nil
end

local function CreditShieldAbsorb(t, dest, destFlags, toMe, absNum, school, now)
    local shield = TopShieldCaster(dest, now)
    if not shield or not shield.casterKey then return end
    local shieldCaster, shieldSpellId = shield.casterKey, shield.spellId or 0
    if not run.spells[shieldSpellId] then run.spells[shieldSpellId] = { name = "Absorb", kind = Origin(shieldSpellId, "Absorb") } end
    Record(t, "healing", shieldCaster, shieldSpellId, absNum, absNum, false, school, now, true)
    local sOwner = run.sources[shieldCaster] and run.sources[shieldCaster].owner
    if sOwner then TouchActive(Channel(run, "healing"), sOwner, now); TouchActive(Channel(pull, "healing"), sOwner, now) end
end

function Meter.ShieldAura(now, subEvent, srcGUID, srcName, srcFlags, dstGUID, spellId, spellName)
    if not run or not dstGUID or not IsAbsorbShield(spellId, spellName) then return end
    local id = spellId or 0
    local stack = shieldStacks and shieldStacks[dstGUID]
    if subEvent == "SPELL_AURA_REMOVED" then
        if not stack then return end
        local casterKey = srcGUID and Source(srcGUID, srcName, srcFlags) or nil
        for i = #stack, 1, -1 do
            local e = stack[i]
            if (e.spellId == id or (spellName and run.spells[e.spellId] and run.spells[e.spellId].name == spellName))
                and (not casterKey or e.casterKey == casterKey) then
                table.remove(stack, i)
                break
            end
        end
        if #stack == 0 then shieldStacks[dstGUID] = nil end
        return
    end
    if subEvent ~= "SPELL_AURA_APPLIED" and subEvent ~= "SPELL_AURA_REFRESH" then return end
    local casterKey, owner = Source(srcGUID, srcName, srcFlags)
    if not casterKey then return end
    if not run.sources[casterKey] then
        local class
        if srcGUID and Flag(srcFlags, 0x400) and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(srcGUID)) end
        run.sources[casterKey] = { name = srcName or srcGUID, owner = owner, classToken = class }
    end
    if id > 0 and not run.spells[id] then
        run.spells[id] = { name = spellName or "Absorb", kind = Origin(id, spellName) }
    end
    if not shieldStacks then shieldStacks = {} end
    if not stack then stack = {}; shieldStacks[dstGUID] = stack end
    -- Move existing entry for same caster+spell to top and refresh expiry.
    for i = #stack, 1, -1 do
        local e = stack[i]
        if e.expires < now then
            table.remove(stack, i)
        elseif e.casterKey == casterKey and e.spellId == id then
            table.remove(stack, i)
        end
    end
    stack[#stack + 1] = { casterKey = casterKey, spellId = id, expires = now + 35 }
    if #stack > 8 then table.remove(stack, 1) end
end

-- Zone changes, summons and out-of-combat damage can create a session without a fight.
function Meter.LatestRun(sessions)
    for i = #sessions, 1, -1 do
        local rec = sessions[i]
        if rec.meter and rec.meter.count > 0 then return rec end
    end
end

local function TrimHistory()
    local sessions = ns.AutoCombatLog.GetSessions()
    -- Reserve one detail slot for Live even after multiple hazard-only zones.
    local last = Meter.LatestRun(sessions)
    local kept = last and 1 or 0
    for i = #sessions, 1, -1 do
        local m = sessions[i].meter
        if sessions[i] ~= last and m and (m == run or m.count > 0 or m.taken) then
            kept = kept + 1
            if kept > MAX_RUNS then sessions[i].meter = nil end
        end
    end
end

-- Reuse the logger's UnitBuff scan. Keep only spell names and covered seconds,
-- never absolute GetTime() values, in the saved meter.
local buffEnds, buffNames = {}, {}
local buffAt, buffTime, buffSyncFn
local activeDefSnap = nil

-- Exact events are optional and bounded independently of the compact boss totals.
-- The per-run ring retains the newest samples; the chart labels partial coverage.
local MAX_EVENTS = 4096
local function Effects(trace, now)
    if effectUntil and now < effectUntil then return effectIndex end
    local names = {}
    effectUntil = math.huge
    for id, expires in pairs(buffEnds) do
        if expires > now and buffNames[id] then
            local count = buffStacks and buffStacks[id] or 1
            names[#names + 1] = buffNames[id] .. (count > 1 and " x" .. count or "")
            effectUntil = min(effectUntil, expires)
        end
    end
    if #names == 0 then effectIndex = nil; return end
    table.sort(names)
    local label = table.concat(names, ", ")
    effectNames = effectNames or {}
    effectIndex = effectNames[label]
    if not effectIndex and #trace.effects < 256 then
        effectIndex = #trace.effects + 1
        trace.effects[effectIndex], effectNames[label] = label, effectIndex
    end
    if not effectIndex then effectIndex = 0 end
    return effectIndex
end

local function Trace(t, field, key, id)
    if not timelineTargets or pull.timelineEnd then return end
    if not ns.db.ebonholdCfg.meterTimelineDetails then pull.traceGap = true; return end
    pull.hasTrace = true
    local trace = run.trace
    if not trace then
        trace = {first = 1, effects = {}}
        run.trace = trace
    end
    local i = #trace + 1
    local e
    if i > MAX_EVENTS then
        i = trace.first
        e = trace[i]
        trace.first, trace.lost = i % MAX_EVENTS + 1, e.pull
        for k in pairs(e) do e[k] = nil end
    else
        e = {}
        trace[i] = e
    end
    e.pull, e.t, e.field, e.source, e.id = pull.number, t - pull.timelineStart, field, key, id
    return e, trace
end

local function TraceHit(now, t, field, key, id, target, raw, effective, crit, school, event, resisted, blocked, absorbed, stats, direct, missType)
    local e, trace = Trace(t, field, key, id)
    if not e then return end
    e.raw, e.effective, e.target, e.school = raw or 0, effective or 0, target, school
    if crit then e.crit = true end
    if periodic[id] or event == "SPELL_PERIODIC_DAMAGE" or event == "SPELL_PERIODIC_HEAL" then e.tick = true end
    if direct then e.signal = "direct" end
    if missType ~= nil then e.miss = missType end
    if (tonumber(resisted) or 0) > 0 then e.resisted = tonumber(resisted) end
    if (tonumber(blocked) or 0) > 0 then e.blocked = tonumber(blocked) end
    if (tonumber(absorbed) or 0) > 0 then e.absorbed = tonumber(absorbed) end
    if key == run.player or field == "taken" or field == "received" then
        e.effects = Effects(trace, now)
        if stats then e.ap, e.sp = stats.ap, stats.sp end
    end
end


local defensive = {}
for _, id in ipairs({
    871, 12975, 2565, 55694, 20230, 23920, 30823, 200691, 101048, 48792, 48707, 55233,
    51271, 49222, 498, 642, 1022, 6940, 22812, 61336, 22842, 19263, 5277, 31224,
    1966, 45438, 47788, 33206, 47585, 17, 11426, 543, 6143, 6229, 7812,
}) do
    defensive[id] = true
    local name = GetSpellInfo(id)
    if name then defensive[name] = true end
end

local function RebuildDefSnap(now)
    local snap
    for id, expires in pairs(buffEnds) do
        local name = buffNames[id]
        if expires > now and (defensive[id] or (name and defensive[name])) then
            if not snap then snap = {} end
            snap[#snap + 1] = name or tostring(id)
            snap[#snap + 1] = expires
        end
    end
    activeDefSnap = snap
end

function Meter.SetBuffSync(fn)
    buffSyncFn = fn
end

local function AddActive(times, now)
    for id, expires in pairs(buffEnds) do
        local dt = min(expires, now) - buffAt
        if dt > 0 then times[id] = (times[id] or 0) + dt end
    end
end

function Meter.ScanBuffs(now)
    if buffAt then
        AddActive(buffTime, now)
        buffAt = now
    end
    -- Keep existing buffEnds during the scan to prevent UNIT_AURA flicker;
    -- callers invoke Meter.EndBuffScan(seen, now) after iterating UnitBuff.
    return buffEnds, buffNames
end

function Meter.EndBuffScan(seen, now)
    if seen then
        for id in pairs(buffEnds) do
            if not seen[id] then buffEnds[id] = nil end
        end
    end
    buffStacks, effectUntil = seen, nil
    RebuildDefSnap(now or (GetTime and GetTime() or 0))
end

local function AddTimes(total, times)
    for id, sec in pairs(times) do total[id] = (total[id] or 0) + sec end
end

function Meter.BuffTimes(segment)
    if not buffAt or not pull or (segment ~= pull and segment ~= run) then return segment.buffs end
    local times = {}
    if segment == run then AddTimes(times, run.buffs) end
    AddTimes(times, buffTime)
    AddActive(times, GetTime())
    return times
end

-- Only the last ten seconds are kept in memory per friendly actor (capped at MAX_RECENT).
-- Reuse expired rows until a death transfers the window to saved history. HP is sampled, not inferred.
local recentByKey = {}

local function FormatDefSnap(snap, at)
    if not snap or #snap == 0 then return nil end
    local out
    for i = 1, #snap, 2 do
        if snap[i + 1] > at then
            out = out and (out .. ", " .. snap[i]) or snap[i]
        end
    end
    return out
end

local function Defenses(now)
    local active
    for id, expires in pairs(buffEnds) do
        local name = buffNames[id]
        if expires > now and (defensive[id] or (name and defensive[name])) then
            active = active and (active .. ", " .. name) or name
        end
    end
    return active
end

local function Survival(data, e)
    local s = data.survival
    if not s then
        s = {absorbed = 0, blocked = 0, resisted = 0, selfRaw = 0, selfEffective = 0, hits = {}}
        data.survival = s
    end
    if e.heal then
        if e.key == run.player then
            s.selfRaw, s.selfEffective = s.selfRaw + e.raw, s.selfEffective + e.effective
        end
        return
    end
    s.absorbed, s.blocked, s.resisted = s.absorbed + e.absorbed, s.blocked + e.blocked, s.resisted + e.resisted
    local hits = s.hits
    if e.raw > 0 and (#hits < 5 or hits[5].raw < e.raw) then
        local i = min(5, #hits + 1)
        local hit = hits[i] or {}
        while i > 1 and hits[i - 1].raw < e.raw do hits[i] = hits[i - 1]; i = i - 1 end
        hit.key, hit.id, hit.raw, hit.effective = e.key, e.id, e.raw, e.effective
        hits[i] = hit
    end
end

local function HasRecentIncoming(destKey, now)
    local ring = destKey and recentByKey[destKey]
    if not ring or ring.newest < ring.oldest then return false end
    local last = ring.buf[ring.newest]
    return last ~= nil and last.t >= now - 10
end

local function Incoming(now, destKey, key, id, raw, effective, healing, resisted, blocked, absorbed, crit, overkill, school, missType)
    if not destKey then return end
    local ring = recentByKey[destKey]
    if not ring then
        ring = { buf = {}, oldest = 1, newest = 0 }
        recentByKey[destKey] = ring
    end
    local buf = ring.buf
    local e = buf[ring.oldest]
    if e and (e.t < now - 10 or (ring.newest - ring.oldest + 1) >= MAX_RECENT) then
        buf[ring.oldest], ring.oldest = nil, ring.oldest + 1
    else
        e = {}
    end
    ring.newest = ring.newest + 1
    buf[ring.newest] = e
    local isMe = destKey == run.player
    local unit = isMe and "player" or (guidToUnit and guidToUnit[destKey])
    local hp, maxHp = 0, 0
    if unit and UnitHealth and UnitHealthMax then
        hp, maxHp = UnitHealth(unit) or 0, UnitHealthMax(unit) or 0
    end
    e.t, e.key, e.id, e.raw, e.effective, e.heal = now, key, id, raw, effective, healing
    e.resisted, e.blocked, e.absorbed = tonumber(resisted) or 0, tonumber(blocked) or 0, tonumber(absorbed) or 0
    e.crit = crit or nil
    e.overkill = (tonumber(overkill) or 0) > 0 and tonumber(overkill) or nil
    e.school = school or nil
    e.missType = missType or nil
    e.hp, e.maxHp, e.defenses, e.defSnap = hp, maxHp, nil, isMe and activeDefSnap or nil
    if isMe and (not healing or entered) then
        Survival(run, e)
        if pull then Survival(pull, e) end
    end
end

-- Backward-compatible: Meter.Death(rec, now) defaults to local player.
-- Also supports Meter.Death(rec, now, destGUID, destName, destFlags) for any party/raid member.
function Meter.Death(rec, now, destGUID, destName, destFlags)
    if not run or rec.meter ~= run then return end
    local victimKey = destGUID or run.player
    if not victimKey then return end
    local isMe = victimKey == run.player
    if not isMe and destFlags and not Flag(destFlags, 0x400) and not (owners and owners[victimKey]) and not (guidToUnit and guidToUnit[victimKey]) then
        return
    end
    if lastDeathAt and lastDeathAt[victimKey] and (now - lastDeathAt[victimKey]) < 1.5 then return end
    if not lastDeathAt then lastDeathAt = {} end
    lastDeathAt[victimKey] = now
    local src = run.sources and run.sources[victimKey]
    if not src and destName then
        local class
        if destGUID and Flag(destFlags, 0x400) and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(destGUID)) end
        src = { name = destName, classToken = class }
        if run.sources then run.sources[victimKey] = src end
    end
    local bossName = pull and pull.timelineStart and pull.name or nil
    local death = {
        number = run.count,
        pull = pull and pull.number or run.count,
        boss = bossName,
        at = now,
        victimKey = victimKey,
        victimName = (src and src.name) or destName or (isMe and "You") or "Unknown",
        victimClass = src and src.classToken or nil,
        defenses = isMe and Defenses(now) or nil,
    }
    local ring = recentByKey[victimKey]
    if ring then
        local buf = ring.buf
        for i = ring.newest, ring.oldest, -1 do
            local e = buf[i]
            if not e or e.t < now - 10 then break end
            local hitAt = e.t
            e.t = now - hitAt
            if e.defSnap then
                e.defenses = FormatDefSnap(e.defSnap, hitAt)
                e.defSnap = nil
            end
            death[#death + 1] = e
        end
        recentByKey[victimKey] = nil
    end
    run.deaths = run.deaths or {}
    run.deaths[#run.deaths + 1] = death
    if #run.deaths > MAX_DEATHS then table.remove(run.deaths, 1) end
    Meter.Dirty()
end

local function Utility(data, key, action, id, spell, extraId, extraName)
    local events = data.utility
    if not events then events = {}; data.utility = events end
    local k = key .. ":" .. action .. ":" .. id .. ":" .. extraId
    local e = events[k]
    if not e then
        e = {key = key, action = action, id = id, spell = spell, extraId = extraId, name = extraName, count = 0}
        events[k] = e
    end
    e.count = e.count + 1
end

-- Count distinct combat-log timestamps per player spell, not individual AoE
-- victims. A cast or debuff application is stronger evidence than direct hits.
local signals, signalTimes, pendingSignals
local function CountSignal(data, id, field, count)
    local counts = data[id]
    if not counts then counts = {}; data[id] = counts end
    counts[field] = (counts[field] or 0) + count
end

function Meter.ProcSignal(id, name, stamp, field, t)
    if (field == "direct" and periodic[id]) or (not pull and not entered) then return end
    local kind = run and run.spells[id] and run.spells[id].kind or Origin(id, name)
    if kind ~= "Echo" and kind ~= "Affix" then return end
    if not signals then signals, signalTimes = {}, {casts = {}, auras = {}, direct = {}} end
    if signalTimes[field][id] == stamp then return end
    signalTimes[field][id] = stamp
    CountSignal(signals, id, field, 1)
    if pull then
        pull.procs = signals
        run.procs = run.procs or {}
        CountSignal(run.procs, id, field, 1)
    end
    if field == "direct" then return true end
    if t and ns.db.ebonholdCfg.meterTimelineDetails then
        if timelineTargets then
            local e = Trace(t, "proc", run.player, id)
            if e then e.signal = field end
        elseif not pull then
            -- A cast or application can precede the first damage in the same frame.
            if not pendingSignals or pendingSignals.t ~= t then pendingSignals = {t = t} end
            pendingSignals[#pendingSignals + 1] = {id, field}
        end
    end
end

local function School(data, school, raw, effective)
    data.schools = data.schools or {}
    local mask = school or -1
    local s = data.schools[mask]
    if not s then s = {raw = 0, effective = 0}; data.schools[mask] = s end
    s.raw, s.effective = s.raw + raw, s.effective + effective
end

-- One spell breakdown per enemy, not another copy for its boss group and pull.
-- Number enemies in first-hit order across the pull, even for identical names.
-- Bounded at MAX_VICTIMS per pull; extra targets collapse into bucket MAX_VICTIMS.
local function Victim(part, guid, name, t, raw, effective, personal)
    local v = victims[guid]
    if not v then
        if victims.count >= MAX_VICTIMS then
            v = part.victims[MAX_VICTIMS]
            if not v then
                v = {name = "Other targets", startT = t, raw = 0, effective = 0, myRaw = 0, myEffective = 0, actors = {}, index = MAX_VICTIMS}
                part.victims[MAX_VICTIMS] = v
            end
            victims[guid] = v
        else
            v = {name = name or "Unknown", startT = t, raw = 0, effective = 0, myRaw = 0, myEffective = 0, actors = {}}
            victims[guid] = v
            victims.count = victims.count + 1
            v.index = victims.count
            part.victims[v.index] = v
        end
    end
    part.raw, part.effective = part.raw + raw, part.effective + effective
    if personal then v.myRaw, v.myEffective = v.myRaw + raw, v.myEffective + effective end
    return v
end

local function PullTime(now)
    if not pull then return 0 end
    return max(0, (entered and now or lastHit) - (entered or firstHit))
end

function Meter.DurationLabel(seconds)
    return string.format(seconds > 0 and seconds < .1 - 1e-7 and "%.3fs" or "%.2fs", seconds)
end

function Meter.Seconds(rec, segment, combatOnly)
    if not segment then return 0 end
    if not combatOnly and segment == rec.meter and rec.kind == "trial" then
        local ms = rec.elapsedMs or rec.lastElapsedMs or 0
        if not rec.finalized and rec.runStartGetTime then
            return max(0, GetTime() - rec.runStartGetTime + (rec.runStartElapsedMs or 0) / 1000)
        end
        if ms > 0 then return ms / 1000 end
    end
    local sec = segment.seconds
    if pull and (segment == run or segment == pull) then sec = sec + PullTime(GetTime()) end
    return sec
end

function Meter.ClosePull(now)
    local refresh = pull
    if pull then
        pull.seconds = PullTime(now)
        run.seconds = run.seconds + pull.seconds
        if buffAt then
            AddActive(buffTime, now)
            AddTimes(run.buffs, buffTime)
        end
        pull, targets, victims, defeated, timelineTargets = nil, {}, nil, nil, nil
    end
    entered, buffAt, buffTime, signals, signalTimes = nil, nil, nil, nil, nil
    for id in pairs(buffEnds) do buffEnds[id] = nil end
    activeDefSnap, buffStacks, effectUntil, pendingSignals = nil, nil, nil, nil
    PruneDeadOwners(now)
    if shieldStacks then
        for g in pairs(shieldStacks) do TopShieldCaster(g, now) end
    end
    for k, ring in pairs(recentByKey) do
        local last = ring.buf[ring.newest]
        if not last or last.t < now - 10 then recentByKey[k] = nil end
    end
    if refresh then Meter.Refresh() end
end

function Meter.Detach(now)
    Meter.ClosePull(now)
    run, owners, deadOwners, targets, bosses, petKeys = nil, nil, nil, nil, nil, nil
    shieldStacks, guidToUnit, lastDeathAt = nil, nil, nil
    buffEnds, buffNames, activeDefSnap = {}, {}, nil
    effectNames, effectIndex, effectUntil = nil, nil, nil
    recentByKey = {}
end

function Meter.Enter(now)
    if entered then return end
    -- A ranged hit can arrive before PLAYER_REGEN_DISABLED.
    entered = pull and min(now, firstHit) or now
    buffAt, buffTime = entered, pull and pull.buffs or {}
    if buffSyncFn then buffSyncFn() end
    if pull then Meter.Dirty() end
end

function Meter.Recording()
    return pull ~= nil and entered ~= nil
end

local function HandleUnitDeath(rec, now, dest, target, event, sessionStart)
    local part = pull and targets[dest]
    if part ~= nil then
        if victims[dest] then victims[dest].endT = now - sessionStart end
        targets[dest], victims[dest] = nil, nil
        -- Surviving adds keep Live running, not the boss graph.
        if timelineTargets and timelineTargets[dest] then
            local boss = timelineTargets[dest]
            timelineTargets[dest] = nil
            if boss ~= pull then
                boss.seconds = now - sessionStart - boss.startT
                if event == "UNIT_DIED" then Kill(rec, boss, target or boss.name, now - sessionStart) end
            end
            if (not rec or rec.kind ~= "trial") and not next(timelineTargets) then
                pull.timelineEnd = now - sessionStart
                Meter.Dirty()
            end
        end
        if not next(targets) then Meter.ClosePull(now) end
    end
    -- Keep owner mapping for 5s so in-flight totem/Gargoyle/Shadowfiend shots stay attributed.
    MarkDeadOwner(dest, now)
end

local function StartPull(rec, now, combatStart, sessionStart, healing, toFriendly, name, target)
    -- A chain pull can start without a fresh regen event. Never reuse the
    -- start timestamp from the previous pack.
    if not entered and (combatStart or rec.kind == "trial") then Meter.Enter(now) end
    firstHit = now
    local label = healing and "Healing" or (toFriendly and name or target)
    run.buffs = run.buffs or {}
    -- Recording can be re-enabled during a session kept open by the logger.
    if run.buffNames and run.buffNames ~= buffNames then
        for id, bName in pairs(run.buffNames) do buffNames[id] = bName end
    end
    run.buffNames = buffNames
    local size = GroupSize()
    pull = { name = label or "Unknown", raw = 0, effective = 0, seconds = 0, parts = {}, buffs = buffTime or {},
        grouped = size > 1, groupSize = size, procs = signals }
    victims = {count = 0}
    if signals then
        run.procs = run.procs or {}
        for effect, counts in pairs(signals) do
            for field, n in pairs(counts) do CountSignal(run.procs, effect, field, n) end
        end
    end
    run.count = run.count + 1
    pull.number = run.count
    pull.startT = (entered or now) - sessionStart
    run.pulls[#run.pulls + 1] = pull
    if #run.pulls > MAX_PULLS then table.remove(run.pulls, 1) end
end

local function ResolvePart(rec, dest, target, destFlags, t)
    local part = targets[dest]
    if part then return part end
    local dummy = TrainingDummy(target, dest, destFlags)
    local trial = rec and rec.kind == "trial"
    local encounter = dummy and (target or "Training Dummy")
        or BossName(rec, target, dest)
        or (trial and ((rec.trial == 1 and "Trial of the Champion") or (rec.trial == 3 and "Trial of the Crusader") or target or "Trial"))
    if encounter then part = Engage(encounter, dest, t, dummy or trial) end
    if not part then
        part = pull.parts[""] or TargetGroup("")
        pull.parts[""] = part
    end
    targets[dest] = part
    return part
end

local function FlushPendingSignals(t)
    if not pendingSignals then return end
    if pendingSignals.t == t then
        for _, s in ipairs(pendingSignals) do
            local e = Trace(t, "proc", run.player, s[1])
            if e then e.signal = s[2] end
        end
    end
    pendingSignals = nil
end

-- Only outgoing damage returns personal credit to the Trial score reconciler.
function Meter.Event(rec, now, combatStart, playerGUID, event, src, name, flags, dest, target, destFlags, id, spell, raw, excess, crit, healing, school, sessionStart, stamp, resisted, blocked, absorbed, extraId, extraName, stats, missType)
    if event == "UNIT_DIED" or event == "UNIT_DESTROYED" then
        HandleUnitDeath(rec, now, dest, target, event, sessionStart)
        return
    end
    -- Recover signed 32-bit integer wraparound if a single hit exceeds 2,147,483,647 (preserves -1 overkill sentinel).
    if type(raw) == "number" and raw < 0 then raw = raw + 4294967296 end
    if type(excess) == "number" and excess < -1 then excess = excess + 4294967296 end
    local summon = event == "SPELL_SUMMON" or event == "SPELL_CREATE"
    local toMe = dest == playerGUID
    local toFriendly = toMe or (owners and owners[dest] ~= nil)
        or (destFlags and destFlags % 8 ~= 0 and (Flag(destFlags, 0x400) or Flag(destFlags, 0x10)))
    local absNum = tonumber(absorbed) or 0
    local avoided = toFriendly and not healing and (not raw or raw <= 0)
        and (absNum > 0 or (tonumber(blocked) or 0) > 0 or (tonumber(resisted) or 0) > 0
            or missType == "MISS" or missType == "DODGE" or missType == "PARRY" or missType == "IMMUNE"
            or missType == "DEFLECT" or missType == "EVADE")
    local enemyAbsorb = not toFriendly and not healing and absNum > 0 and (not raw or raw <= 0)
    local missed = not toFriendly and not enemyAbsorb and (event == "SWING_MISSED" or event == "SPELL_MISSED")
    if missed and not pull and (rec.kind == "trial" or not IsSwing(event, id, spell)) then return end
    if not dest or (not summon and not missed and not extraId and not avoided and not enemyAbsorb and (not raw or raw <= 0)) then return end
    if not toFriendly and not healing and not summon and not extraId and (src == dest or Flag(destFlags, 0x10) or (destFlags and destFlags % 8 ~= 0)) then return end
    if not run or run ~= rec.meter then
        Attach(rec, playerGUID)
    elseif not run.player and playerGUID then
        run.player = playerGUID
        Meter.Roster()
    end
    if healing and not toFriendly then return end
    if not summon and not healing and not toFriendly and not extraId and owners[dest] then return end
    if missed and not pull and not (TrainingDummy(target, dest, destFlags) or BossName(rec, target, dest)) then return end
    local key, owner = Source(src, name, flags)
    if summon then
        if not key or src == dest then return end
    elseif extraId then
        if not key or not extraName or (not entered and not pull and not combatStart) then return end
    elseif not key and not toFriendly then return end
    if not summon and pull and not entered and not combatStart and now - lastHit > 5 then
        Meter.ClosePull(lastHit)
        if missed and (rec.kind == "trial" or not IsSwing(event, id, spell) or not (TrainingDummy(target, dest, destFlags) or BossName(rec, target, dest))) then return end
    end
    -- The game can keep its combat flag after the last enemy dies.
    local passive = healing and not entered and rec.kind ~= "trial"
    if passive and (not toFriendly or not HasRecentIncoming(dest, now)) then return end
    local grouped = key ~= nil
    if grouped and toFriendly and not healing and not summon and not extraId and src ~= dest then return end
    if not key then
        name = (event == "ENVIRONMENTAL_DAMAGE" or event == "ENVIRONMENTAL_MISSED") and "Environment" or name or "Unknown"
        key = "from:" .. name
    end
    if not run.sources[key] then
        local class
        if src and Flag(flags, 0x400) and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(src)) end
        run.sources[key] = { name = name or src, owner = owner, classToken = class }
    end
    if toFriendly and not toMe and not run.sources[dest] then
        local dClass
        if dest and Flag(destFlags, 0x400) and GetPlayerInfoByGUID then dClass = select(2, GetPlayerInfoByGUID(dest)) end
        run.sources[dest] = { name = target or dest, owner = owners[dest], classToken = dClass }
    end
    if summon then
        owners[dest], petKeys[dest] = owner or key, nil
        if deadOwners then deadOwners[dest] = nil end
        return
    end
    id, spell = id or 0, spell or "Unknown"
    if school == 0 then school = nil end
    if not missed and not extraId and not run.spells[id] then run.spells[id] = { name = spell, kind = Origin(id, spell) } end
    local effective = raw and raw - min(raw, max(0, tonumber(excess) or 0))
    -- Credit full enemy-side absorbed misses (SPELL_MISSED "ABSORB") so DPS against shielded bosses isn't lost,
    -- while preserving exact raw/effective/absorbed fields on partial SPELL_DAMAGE hits.
    if enemyAbsorb then
        raw = absNum
        effective = absNum
    end
    if passive then
        -- A lingering DoT can still kill after combat. Include nearby heals in
        -- that recap without reopening the pull or padding the healing meter.
        Incoming(now, dest, key, id, raw, effective, true, nil, nil, nil, nil, nil, school, missType)
        return
    end
    crit = crit == true or crit == 1
    if run.count == 0 and not run.taken then TrimHistory() end
    local personal = key == run.player or (run.player and owner == run.player)
    local t = now - sessionStart
    if not entered and rec.kind ~= "trial" then
        -- Post-combat ticks still count towards run totals, but must not open
        -- a new pull, advance an unflagged pull, or allow passive heals in.
        if toFriendly and not extraId and (event == "ENVIRONMENTAL_DAMAGE" or event == "ENVIRONMENTAL_MISSED" or src == dest or event == "SPELL_PERIODIC_DAMAGE" or event == "SPELL_PERIODIC_MISSED") then
            Incoming(now, dest, key, id, raw or 0, effective or 0, false, resisted, blocked, absorbed, crit, excess, school, missType)
            if not avoided then
                if toMe then
                    Record(t, "taken", key, id, raw, effective, crit, school, now)
                end
                Add(Channel(run, "takenBy"), dest, id, raw, effective, crit, school)
            end
            Meter.Dirty()
            return
        elseif not pull and run.count > 0 and (event == "SPELL_PERIODIC_DAMAGE" or (event == "SPELL_DAMAGE" and periodic[id])) then
            Add(run, key, id, raw, effective, crit, school, now)
            if owner then TouchActive(run, owner, now) end
            if personal then School(run, school, raw, effective) end
            Meter.Dirty()
            return personal
        end
    end
    if not pull then
        StartPull(rec, now, combatStart, sessionStart, healing, toFriendly, name, target)
    end
    lastHit = now
    if grouped and not personal and not pull.grouped and (owner or Flag(flags, 0x400)) then
        pull.grouped, pull.groupSize = true, 0 -- group credit without a complete roster
    end
    if extraId then
        local action = event == "SPELL_INTERRUPT" and "Kick" or event == "SPELL_STOLEN" and "Steal" or "Dispel"
        Utility(run, key, action, id, spell, extraId, extraName)
        Utility(pull, key, action, id, spell, extraId, extraName)
        Meter.Dirty()
        return
    end
    if healing or toFriendly then
        -- A mob that has hit us but hasn't been hit back is still alive.
        if not healing and not grouped and src and event ~= "ENVIRONMENTAL_DAMAGE" and event ~= "ENVIRONMENTAL_MISSED"
            and event ~= "SPELL_PERIODIC_DAMAGE" and targets[src] == nil then
            targets[src] = false
            local boss = BossName(rec, name, src)
            if boss then targets[src] = Engage(boss, src, t) end
        end
        if healing and grouped then
            Record(t, "healing", key, id, raw, effective, crit, school, now)
            if owner then TouchActive(Channel(run, "healing"), owner, now); TouchActive(Channel(pull, "healing"), owner, now) end
            TraceHit(now, t, "healing", key, id, target, raw, effective, crit, school, event, nil, nil, absorbed, stats)
        end
        if toFriendly then
            -- 3.3.5a absorb-shield healing attribution from active shield stack (fallback to friendly self-absorb).
            if not healing and absNum > 0 then
                CreditShieldAbsorb(t, dest, destFlags, toMe, absNum, school, now)
            end
            Incoming(now, dest, key, id, raw or 0, effective or 0, healing, resisted, blocked, absorbed, crit, excess, school, missType)
            if avoided then
                Sample(t)
                if toMe and missType then
                    TraceHit(now, t, "taken", key, id, target, 0, 0, false, school, event, resisted, blocked, absorbed, stats, nil, missType)
                end
            else
                local field = RecordTargetPair(t, dest, key, id, raw, effective, crit, school, now, healing, toMe)
                if toMe then
                    TraceHit(now, t, field, key, id, target, raw, effective, crit, school, event, resisted, blocked, absorbed, stats)
                end
            end
        end
        Meter.Dirty()
        return
    end
    if pull.raw == 0 and target and not pull.timelineStart then pull.name = target end
    local part = ResolvePart(rec, dest, target, destFlags, t)
    if part.name ~= "" then part.seconds = max(part.seconds, t - part.startT) end
    local contact = timelineTargets and timelineTargets[dest]
    if missed then
        if missType then
            if key == run.player then
                local av = pull.avoid
                if not av then av = { total = 0, byType = {} }; pull.avoid = av end
                av.total = av.total + 1
                av.byType[missType] = (av.byType[missType] or 0) + 1
            end
            if timelineTargets and not pull.timelineEnd then
                if not run.spells[id] then run.spells[id] = { name = spell, kind = Origin(id, spell) } end
                local victim = part and dest and Victim(part, dest, target, t, 0, 0, personal) or nil
                TraceHit(now, t, "damage", key, id, victim and victim.index or target, 0, 0, false, school, event, resisted, blocked, absorbed, stats, nil, missType)
            end
        end
        Sample(t, nil, nil, nil, nil, nil, nil, contact and key == run.player and IsSwing(event, id, spell) and contact)
        Meter.Dirty()
        return
    end
    pull.raw = pull.raw + raw
    pull.effective = pull.effective + effective
    Add(run, key, id, raw, effective, crit, school, now)
    TrackActiveHit(key, owner, part, now)
    if key == run.player then
        if (tonumber(blocked) or 0) > 0 then
            local av = pull.avoid
            if not av then av = { total = 0, byType = {} }; pull.avoid = av end
            av.partialBlock = (av.partialBlock or 0) + 1
        end
        if (tonumber(resisted) or 0) > 0 then
            local av = pull.avoid
            if not av then av = { total = 0, byType = {} }; pull.avoid = av end
            av.partialResist = (av.partialResist or 0) + 1
        end
    end
    local victim = Victim(part, dest, target, t, raw, effective, personal)
    Add(victim, key, id, raw, effective, crit, school, now)
    FlushPendingSignals(t)
    local direct
    if personal then
        School(run, school, raw, effective)
        School(pull, school, raw, effective)
        if key == run.player and event ~= "SPELL_PERIODIC_DAMAGE" and id >= 100000 then
            direct = Meter.ProcSignal(id, spell, stamp, "direct")
        end
    end
    -- Store the pull-local enemy number instead of repeating its name on every hit.
    TraceHit(now, t, "damage", key, id, victim.index, raw, effective, crit, school, event, resisted, blocked, absorbed, stats, direct)
    Sample(t, "damage", key, id, raw, effective, crit, contact and key == run.player and IsSwing(event, id, spell) and contact)
    Meter.Dirty()
    return personal
end

-- Runs, individual enemies and older boss groups already have actor totals.
-- Fold a pull or multi-unit encounter only when it is selected.
local function Collect(rows, sources, segment, selected, split)
    if not segment.actors then
        for _, child in pairs(segment.parts or segment.victims) do Collect(rows, sources, child, selected, split) end
        return
    end
    for key, actor in pairs(segment.actors) do
        local source = sources[key]
        local group = not split and source and source.owner or key
        if not selected then
            local row = rows[group]
            if not row then
                local gs = sources[group]
                row = { key = group, name = gs and gs.name or "Unknown", raw = 0, effective = 0 }
                rows[group] = row
            end
            row.raw = row.raw + actor.raw
            row.effective = row.effective + actor.effective
        elseif selected == true or selected == group then
            for id, spell in pairs(actor.spells) do
                local row = rows[id]
                if not row then
                    row = { id = id, hits = 0, crits = 0, raw = 0, effective = 0, maxRaw = 0, maxEffective = 0 }
                    rows[id] = row
                end
                row.school = MergeSchool(row.school, spell.school)
                row.raw = row.raw + spell.raw
                row.effective = row.effective + spell.effective
                row.hits = row.hits + spell.hits
                row.crits = row.crits + spell.crits
                row.maxRaw = max(row.maxRaw, spell.maxRaw)
                row.maxEffective = max(row.maxEffective, spell.maxEffective)
            end
        end
    end
end

function Meter.Rows(m, segment, selected, split, metric, filter, field)
    if field then segment = segment[field] end
    if not segment then return {}, 0 end
    local rows, list, total = {}, {}, 0
    Collect(rows, m.sources, segment, selected, split)
    for _, row in pairs(rows) do
        if row.id then
            local spell = m.spells[row.id]
            row.name, row.kind = spell.name, spell.kind
        else
            local src = m.sources[row.key]
            local owner = src and src.owner and m.sources[src.owner]
            if owner and owner.name then
                row.name = row.name .. " / " .. owner.name
            end
            row.activeSec = Meter.ActorActiveSeconds(segment, row.key, nil)
        end
        total = total + row[metric]
        if not filter or filter == row.kind then list[#list + 1] = row end
    end
    table.sort(list, function(a, b)
        if a[metric] ~= b[metric] then return a[metric] > b[metric] end
        if a.name ~= b.name then return a.name < b.name end
        if type(a.id) ~= type(b.id) then return type(a.id) == "number" end
        return (a.id or a.key) < (b.id or b.key)
    end)
    return list, total
end

local function OwnedTotal(m, data, metric)
    if data.myRaw then return metric == "raw" and data.myRaw or data.myEffective end
    local total = 0
    if not data.actors then
        for _, child in pairs(data.parts or data.victims) do total = total + OwnedTotal(m, child, metric) end
        return total
    end
    for key, actor in pairs(data.actors) do
        local src = m.sources[key]
        if key == m.player or (m.player and src and src.owner == m.player) then total = total + actor[metric] end
    end
    return total
end

function Meter.Personal(rec, metric, field, part)
    local m = rec.meter
    if not m then return field and 0 or rec.damageTotals.total end
    local data = part or m
    if field then
        data = data[field]
        if not data then return 0 end
        if field ~= "healing" then return data[metric] end
    end
    return OwnedTotal(m, data, metric)
end
