local _, ns = ...
if not ns.active then return end

-- Shared Ebonhold Data Module (Stage 1)
-- Sole owner of reading native ProjectEbonhold state, distinguishing unavailable /
-- pending / confirmed-zero sources, normalizing Torment tiers, computing shared
-- offering payouts, and publishing combined updates to subscribed feature modules.
-- CRITICAL: NEVER touch ProjectEbonhold.onEventReceived or replace native handlers.

local SPELLS = {
    REPRIEVE = 95167,             -- Wintergrasp Reaper's Reprieve (protects Gaze)
    CHEAT_DEATH_ECHO = 200690,    -- Cheat-death Echo
    CHEAT_DEATH_IMMUNITY = 200691,-- Cheat-death immunity effect (NEVER Gaze protection)
    CHEAT_DEATH_CD = 200692,      -- Cheat-death cooldown
    SOUL_TETHER_CAST = 121127,    -- Soul Tether cast
    SOUL_TETHER_EFFECT = 121128,  -- Soul Tether related effect
}

local ROMAN_TORMENT = {"I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV"}

local Ebonhold = {
    SPELLS = SPELLS,
    ROMAN_TORMENT = ROMAN_TORMENT,
}
ns.Ebonhold = Ebonhold

local enabled = false
local lastSnap = nil
local subscribers = {}
local subscriberOrder = {}
local activeViews = {}
local eventFrame, tickerFrame
local tickElapsed = 0

-- Track hooked additive registrar function references so repeated enable/disable
-- cycles NEVER register duplicate callbacks, while late-loaded or replaced
-- ProjectEbonhold services still attach cleanly once.
local hookedCallboardFn = nil
local hookedSpecFn = nil
local hookedToolbeltFn = nil
local hookedTrialsFn = nil
local hookedLoadoutFn = nil
local hookedSoulPointsFn = nil
local callboardListeners = {}
local trialsListeners = {}

local EnsureAdditiveListeners -- forward declaration

function Ebonhold.RegisterCallboardListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    callboardListeners[id] = fn
    if EnsureAdditiveListeners then EnsureAdditiveListeners() end
end

function Ebonhold.UnregisterCallboardListener(id)
    if not id then return end
    callboardListeners[id] = nil
end

function Ebonhold.RegisterTrialsListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    trialsListeners[id] = fn
    if EnsureAdditiveListeners then EnsureAdditiveListeners() end
end

function Ebonhold.UnregisterTrialsListener(id)
    if not id then return end
    trialsListeners[id] = nil
end

function Ebonhold.GetTrialState()
    local eh = _G.ProjectEbonhold
    local tr = type(eh) == "table" and type(eh.Trials) == "table" and eh.Trials or nil
    if not tr or tr.enabled == false then return nil, nil end
    return type(tr.state) == "table" and tr.state or nil, tr
end

function Ebonhold.IsInTrial()
    local st = Ebonhold.GetTrialState()
    return st ~= nil and (tonumber(st.trial) or 0) > 0 and (tonumber(st.phase) or 0) >= 1
end

-- Formatting & shared calculation helpers ------------------------------------
function Ebonhold.FormatComma(n)
    if type(n) ~= "number" then return "--" end
    if n ~= n or n == math.huge or n == -math.huge then return "0" end
    local r = n >= 0 and math.floor(n + 0.5) or math.ceil(n - 0.5)
    if r == 0 then r = 0 end
    local neg = r < 0
    local s = string.format("%.0f", math.abs(r))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return neg and ("-" .. out) or out
end

function Ebonhold.FormatTime(sec)
    if type(sec) ~= "number" or sec < 0 then return "--" end
    sec = math.floor(sec + 0.5)
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%dh %02dm", h, m)
    end
    return string.format("%d:%02d", m, s)
end

function Ebonhold.FormatTorment(t)
    if type(t) ~= "number" then return "Torment --" end
    if t <= 0 then return "Normal" end
    return "Torment " .. (ROMAN_TORMENT[t] or tostring(t))
end

-- Exact offering payout formula matching modules/playerRun/player_run_ui.lua:795-810.
-- Each currency is calculated separately; carried balances already include earning bonuses.
function Ebonhold.CalcOfferPayout(balance, gauge)
    if type(balance) ~= "number" or type(gauge) ~= "number" then return nil end
    return math.floor(balance * (1 + gauge / 100) + 0.5)
end

-- Normalize HardmodeService.GetEffectiveDifficulty(): tier 1 = Normal (0), tier 2 = T1 (1), etc.
function Ebonhold.NormalizeTormentTier(effectiveTier)
    if type(effectiveTier) ~= "number" then return nil end
    return math.max(0, math.floor(effectiveTier) - 1)
end

-- Survival auras & spell readiness (by spell ID / spellbook) -----------------
local function ScanPlayerAuras(now)
    local found = {}
    local function scan(fn)
        if not fn then return end
        for i = 1, 40 do
            local name, _, _, _, _, duration, exp, _, _, _, spellId = fn("player", i)
            if not name then break end
            if spellId and (
                spellId == SPELLS.REPRIEVE
                or spellId == SPELLS.CHEAT_DEATH_ECHO
                or spellId == SPELLS.CHEAT_DEATH_IMMUNITY
                or spellId == SPELLS.CHEAT_DEATH_CD
                or spellId == SPELLS.SOUL_TETHER_CAST
                or spellId == SPELLS.SOUL_TETHER_EFFECT
            ) then
                local rem = nil
                if type(exp) == "number" and exp > 0 then
                    rem = math.max(0, exp - now)
                end
                found[spellId] = {
                    active = true,
                    name = name,
                    duration = type(duration) == "number" and duration or 0,
                    expiration = type(exp) == "number" and exp or 0,
                    remaining = rem,
                }
            end
        end
    end
    scan(UnitBuff)
    scan(UnitDebuff)
    return found
end

local function FindSpellByPattern(pattern)
    if type(pattern) ~= "string" or pattern == "" then return nil end
    local fold = ns.Locale and ns.Locale.Fold or nil
    local want = fold and fold(pattern) or pattern:lower()
    if GetSpellName then
        for i = 1, 240 do
            local name = GetSpellName(i, "spell")
            if not name then break end
            if type(name) == "string" then
                local hay = fold and fold(name) or name:lower()
                if hay:find(want, 1, true) then
                    return name
                end
            end
        end
    end
    return nil
end

local function ReadEmergencyExitState(now)
    local patterns = (ns.Locale and ns.Locale.EmergencyExitPatterns and ns.Locale.EmergencyExitPatterns()) or { "emergency exit" }
    local spellName
    for i = 1, #patterns do
        spellName = FindSpellByPattern(patterns[i])
        if spellName then break end
    end
    if not spellName then
        return false, false, nil, nil
    end
    if GetSpellCooldown then
        local start, duration, enable = GetSpellCooldown(spellName)
        if type(start) == "number" and type(duration) == "number" then
            if enable == 0 then
                return true, false, nil, spellName
            end
            if start > 0 and duration > 1.5 then
                local rem = math.max(0, (start + duration) - now)
                return true, rem <= 0.05, rem, spellName
            end
            return true, true, 0, spellName
        end
    end
    return true, false, nil, spellName
end

-- Contract & reset metadata normalization ------------------------------------
local function ExtractContractMeta(c, contractsSvc)
    if type(c) ~= "table" then return nil end
    local timeLeft
    if contractsSvc and type(contractsSvc.TimeLeft) == "function" then
        local ok, tl = pcall(contractsSvc.TimeLeft, c)
        if ok and type(tl) == "number" then timeLeft = tl end
    end
    if timeLeft == nil and type(c.timeLeft) == "number" then timeLeft = c.timeLeft end

    local outgrown = false
    if contractsSvc and type(contractsSvc.Outgrown) == "function" then
        local ok, og = pcall(contractsSvc.Outgrown, c)
        if ok and og then outgrown = true end
    end

    local rawKind = c.kind or c.type
    local kind
    if rawKind == 1 or rawKind == "Cull" then
        kind = "Cull"
    elseif rawKind == 2 or rawKind == "Execution" then
        kind = "Execution"
    elseif rawKind == 3 or rawKind == "Flawless" then
        kind = "Flawless"
    elseif type(rawKind) == "string" and rawKind ~= "" then
        kind = rawKind
    elseif c.isCull or type(c.killsRequired) == "number" or type(c.killGoal) == "number" or type(c.killsTotal) == "number" then
        kind = "Cull"
    elseif c.isExecution or c.execution then
        kind = "Execution"
    else
        kind = "Contract"
    end

    local killsDone = c.kills or c.killsDone or c.progress
    local killsTotal = c.killsRequired or c.killGoal or c.killsTotal or c.required or c.goal
    if kind ~= "Cull" then
        -- Never invent boss counts from Cull fields on Execution/Flawless contracts.
        killsDone, killsTotal = nil, nil
    end

    local bonus = c.bonus or c.gazeBonus or c.reaperBonus
    local levelMin = c.levelMin
    if levelMin == nil then levelMin = c.minLevel end
    local levelMax = c.levelMax
    if levelMax == nil then levelMax = c.maxLevel end

    local place = (type(c.zone) == "string" and c.zone ~= "" and c.zone)
        or (type(c.dungeon) == "string" and c.dungeon ~= "" and c.dungeon)
        or (type(c.name) == "string" and c.name ~= "" and c.name)
        or (type(c.title) == "string" and c.title ~= "" and c.title)
        or "Contract"

    local cid = c.key or c.id or c.contractId or c.uid
    if cid == nil or cid == "" then
        cid = place .. ":" .. tostring(kind) .. ":" .. tostring(bonus or "") .. ":" .. tostring(c.mapId or 0) .. ":" .. tostring(c.zoneId or 0)
    end

    local rawDur = c.duration or c.maxDuration or c.totalDuration or c.durationSeconds or c.timeTotal
    local durationSec = nil
    if type(rawDur) == "number" and rawDur > 0 then
        if rawDur <= 180 and (type(timeLeft) ~= "number" or timeLeft > rawDur) then
            durationSec = rawDur * 60
        else
            durationSec = rawDur
        end
    end

    return {
        id = cid,
        zone = place,
        kind = kind,
        bonus = type(bonus) == "number" and bonus or nil,
        state = c.state,
        completed = c.completed == true or c.done == true or c.state == 2,
        timeLeft = timeLeft,
        duration = durationSec,
        torment = type(c.torment) == "number" and c.torment or nil,
        levelMin = type(levelMin) == "number" and levelMin > 0 and levelMin or nil,
        levelMax = type(levelMax) == "number" and levelMax > 0 and levelMax or nil,
        mapId = type(c.mapId) == "number" and c.mapId or nil,
        zoneId = type(c.zoneId) == "number" and c.zoneId or nil,
        outgrown = outgrown,
        killsDone = type(killsDone) == "number" and killsDone or nil,
        killsTotal = type(killsTotal) == "number" and killsTotal or nil,
        invalidated = c.invalidated == true or c.failed == true,
        raw = c,
    }
end

local function ReadResetTimers(eh)
    local dailyIn, weeklyIn, weeklyStamp
    if type(eh.Callboard) == "table" and type(eh.Callboard.GetResetTimers) == "function" then
        local ok, a, b = pcall(eh.Callboard.GetResetTimers)
        if ok then
            if type(a) == "table" then
                local d = a.daily or a.dailySeconds or a.dailyReset
                local w = a.weekly or a.weeklySeconds or a.weeklyReset
                if type(d) == "number" and d >= 0 then dailyIn = d end
                if type(w) == "number" and w >= 0 then
                    weeklyIn = w
                    weeklyStamp = a.weeklyResetAt or a.weeklyId
                end
            else
                if type(a) == "number" and a >= 0 then dailyIn = a end
                if type(b) == "number" and b >= 0 then weeklyIn = b end
            end
        end
    end
    if weeklyIn == nil and type(eh.Contracts) == "table" then
        local w = eh.Contracts.resetIn or eh.Contracts.weeklyResetIn
        if type(w) == "number" and w >= 0 then
            weeklyIn = w
            weeklyStamp = eh.Contracts.resetAt
        end
    end
    return dailyIn, weeklyIn, weeklyStamp
end

-- Core read-only snapshot builder --------------------------------------------
function Ebonhold.ReadSnapshot()
    local eh = _G.ProjectEbonhold
    local available = type(eh) == "table"
    local now = GetTime and GetTime() or 0

    local hp, hpMax
    if ns and type(ns.GetRealHealth) == "function" then
        hp, hpMax = ns.GetRealHealth("player")
    end
    if type(hp) ~= "number" or type(hpMax) ~= "number" or hpMax <= 0 then
        hp = UnitHealth and UnitHealth("player") or nil
        hpMax = UnitHealthMax and UnitHealthMax("player") or nil
    end
    local hpPct = (type(hp) == "number" and type(hpMax) == "number" and hpMax > 0) and (hp / hpMax * 100) or nil

    local snap = {
        available = available,
        now = now,
        level = UnitLevel and UnitLevel("player") or nil,
        zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or nil,
        inInstance = false,
        instanceType = "none",
        hp = hp,
        hpMax = hpMax,
        hpPct = hpPct,
        -- Strict Spell ID 95167 ONLY: cheat-death 200691 NEVER grants Gaze protection.
        reprieveRem = nil,
        reprieveActive = false,
        cheatDeathEcho = false,
        cheatDeathImmunity = false,
        cheatDeathImmunityRem = nil,
        cheatDeathOnCooldown = false,
        cheatDeathCooldownRem = nil,
        soulTetherActive = false,
        soulTetherRem = nil,
        emergencyExitKnown = false,
        emergencyExitReady = false,
        emergencyExitRem = nil,
        emergencyExitName = nil,
        sources = {
            run = "unavailable",
            gaze = "unavailable",
            torment = "unavailable",
            contracts = "unavailable",
            offerings = "unavailable",
            callboard = "unavailable",
            spec = "unavailable",
        },
    }

    if IsInInstance then
        local ok, inInst, instType = pcall(IsInInstance)
        if ok then
            snap.inInstance = inInst and true or false
            snap.instanceType = instType or "none"
        end
    end

    if not available then
        return snap
    end

    local auras = ScanPlayerAuras(now)
    local repAura = auras[SPELLS.REPRIEVE]
    local cdEcho = auras[SPELLS.CHEAT_DEATH_ECHO]
    local cdImm = auras[SPELLS.CHEAT_DEATH_IMMUNITY]
    local cdDebuff = auras[SPELLS.CHEAT_DEATH_CD]
    local tetherCast = auras[SPELLS.SOUL_TETHER_CAST]
    local tetherEff = auras[SPELLS.SOUL_TETHER_EFFECT]
    local eeKnown, eeReady, eeRem, eeName = ReadEmergencyExitState(now)

    snap.reprieveRem = repAura and repAura.remaining or nil
    snap.reprieveActive = repAura ~= nil and (repAura.remaining == nil or repAura.remaining > 0)
    snap.cheatDeathEcho = cdEcho ~= nil or (IsSpellKnown and IsSpellKnown(SPELLS.CHEAT_DEATH_ECHO) == true) or false
    snap.cheatDeathImmunity = cdImm ~= nil
    snap.cheatDeathImmunityRem = cdImm and cdImm.remaining or nil
    snap.cheatDeathOnCooldown = cdDebuff ~= nil
    snap.cheatDeathCooldownRem = cdDebuff and cdDebuff.remaining or nil
    snap.soulTetherActive = (tetherCast ~= nil) or (tetherEff ~= nil)
    snap.soulTetherRem = (tetherEff and tetherEff.remaining) or (tetherCast and tetherCast.remaining) or nil
    snap.emergencyExitKnown = eeKnown
    snap.emergencyExitReady = eeReady
    snap.emergencyExitRem = eeRem
    snap.emergencyExitName = eeName

    -- 1. PlayerRunService: read fresh table on every call (client replaces it on update).
    local runData
    if type(eh.PlayerRunService) == "table" and type(eh.PlayerRunService.GetCurrentData) == "function" then
        snap.sources.run = "pending"
        local ok, data = pcall(eh.PlayerRunService.GetCurrentData)
        if ok and type(data) == "table" then runData = data end
    end
    if runData then
        snap.runReceived = true
        snap.sources.run = "confirmed"
        if type(runData.soulPoints) == "number" then snap.ashes = runData.soulPoints end
        if type(runData.soulShards) == "number" then snap.shards = runData.soulShards end
        if type(runData.banksMaxWeek) == "number" then snap.banksMaxWeek = runData.banksMaxWeek end
        if type(runData.banksUsedWeek) == "number" then snap.banksUsedWeek = runData.banksUsedWeek end
        if runData.paidRezAvailable ~= nil then snap.paidRezAvailable = runData.paidRezAvailable == true end
        if type(runData.costNextReset) == "number" then snap.costNextReset = runData.costNextReset end
        if type(runData.costNextResetShards) == "number" then snap.costNextResetShards = runData.costNextResetShards end
        if type(runData.countCanAcceptedRezs) == "number" then snap.countCanAcceptedRezs = runData.countCanAcceptedRezs end
        if type(runData.rezRestriction) == "string" and runData.rezRestriction ~= "" then
            snap.rezRestriction = runData.rezRestriction
        elseif type(runData.cannotRezReason) == "string" and runData.cannotRezReason ~= "" then
            snap.rezRestriction = runData.cannotRezReason
        elseif runData.rezDisabled == true then
            snap.rezRestriction = "Resurrection disabled"
        end
    end

    -- 2. Reaper Gaze & cap (confirmed only when received == true).
    if type(eh.Reaper) == "table" then
        snap.sources.gaze = "pending"
        if eh.Reaper.received == true then
            snap.gazeKnown = true
            snap.sources.gaze = "confirmed"
            snap.gazeEnabled = eh.Reaper.enabled ~= false
            if type(eh.Reaper.gauge) == "number" then snap.gauge = eh.Reaper.gauge end
            if type(eh.Reaper.cap) == "number" and eh.Reaper.cap > 0 then snap.cap = eh.Reaper.cap end
            snap.pact = eh.Reaper.pact
            snap.harvested = eh.Reaper.harvested
        end
    end

    -- 3. HardmodeService effective difficulty (suppress unconfirmed tier).
    if type(eh.HardmodeService) == "table" and type(eh.HardmodeService.IsDifficultyKnown) == "function" then
        snap.sources.torment = "pending"
        local okK, known = pcall(eh.HardmodeService.IsDifficultyKnown)
        if okK and known == true and type(eh.HardmodeService.GetEffectiveDifficulty) == "function" then
            local okD, effTier = pcall(eh.HardmodeService.GetEffectiveDifficulty)
            if okD and type(effTier) == "number" then
                snap.tormentKnown = true
                snap.sources.torment = "confirmed"
                snap.effectiveTier = effTier
                snap.torment = Ebonhold.NormalizeTormentTier(effTier)
            end
        end
    end

    -- 4. Contracts & weekly offerings (confirmed only when received == true).
    local cs = eh.Contracts
    if type(cs) == "table" then
        snap.sources.contracts = "pending"
        snap.sources.offerings = "pending"
        if cs.received == true then
            snap.contractsKnown = true
            snap.sources.contracts = "confirmed"
            if type(cs.max) == "number" and type(cs.used) == "number" then
                snap.offeringsKnown = true
                snap.sources.offerings = "confirmed"
                snap.offeringsMax = cs.max
                snap.offeringsUsed = cs.used
                snap.offeringsRemaining = math.max(0, cs.max - cs.used)
            end
            if type(cs.price) == "number" then snap.offeringPrice = cs.price end

            local runningRaw, waitingRaw
            if type(cs.Running) == "function" then
                local ok, r = pcall(cs.Running)
                if ok and type(r) == "table" then runningRaw = r end
            end
            if type(cs.Waiting) == "function" then
                local ok, w = pcall(cs.Waiting)
                if ok and type(w) == "table" then waitingRaw = w end
            end

            if runningRaw then
                local cm = ExtractContractMeta(runningRaw, cs)
                if cm then
                    cm.running = true
                    cm.waiting = false
                    snap.contract = cm
                end
            elseif waitingRaw then
                local cm = ExtractContractMeta(waitingRaw, cs)
                if cm then
                    cm.running = false
                    cm.waiting = true
                    snap.contract = cm
                end
            end

            if type(cs.list) == "table" then
                snap.contractList = {}
                for _, item in ipairs(cs.list) do
                    local cm = ExtractContractMeta(item, cs)
                    if cm then
                        snap.contractList[#snap.contractList + 1] = cm
                        if not snap.contract and cm.state == 1 then
                            cm.running = type(cm.timeLeft) == "number" and cm.timeLeft > 0
                            cm.waiting = not cm.running
                            snap.contract = cm
                        end
                    end
                end
            end
        end
    end

    -- Reconcile offerings fallback with PlayerRunService banksMaxWeek/banksUsedWeek if Contracts unconfirmed.
    if not snap.offeringsKnown and type(snap.banksMaxWeek) == "number" and type(snap.banksUsedWeek) == "number" then
        snap.offeringsKnown = true
        snap.sources.offerings = "confirmed"
        snap.offeringsMax = snap.banksMaxWeek
        snap.offeringsUsed = snap.banksUsedWeek
        snap.offeringsRemaining = math.max(0, snap.banksMaxWeek - snap.banksUsedWeek)
    end

    -- 5. Shared offering payout preview (guaranteed identical for every consumer).
    if snap.gazeKnown and type(snap.gauge) == "number" then
        if type(snap.ashes) == "number" then
            snap.projectedAshes = Ebonhold.CalcOfferPayout(snap.ashes, snap.gauge)
            snap.gazeBonusAshes = snap.projectedAshes - snap.ashes
        end
        if type(snap.shards) == "number" then
            snap.projectedShards = Ebonhold.CalcOfferPayout(snap.shards, snap.gauge)
            snap.gazeBonusShards = snap.projectedShards - snap.shards
        end
    end

    -- 6. Call Board presence & confirmed reset timers.
    if type(eh.Callboard) == "table" then
        snap.sources.callboard = type(eh.Callboard.board) == "table" and "confirmed" or "pending"
        snap.callboardBoard = type(eh.Callboard.board) == "table" and eh.Callboard.board or nil
    end
    local dailyIn, weeklyIn, weeklyStamp = ReadResetTimers(eh)
    snap.dailyResetIn = dailyIn
    snap.weeklyResetIn = weeklyIn
    snap.weeklyResetStamp = weeklyStamp

    -- 7. Spec slot (confirmed slot ID, not editable name).
    if type(eh.Spec) == "table" and type(eh.Spec.GetSelectedSpec) == "function" then
        snap.sources.spec = "pending"
        local ok, specVal, specName = pcall(eh.Spec.GetSelectedSpec)
        if ok and specVal ~= nil then
            snap.sources.spec = "confirmed"
            snap.specKnown = true
            if type(specVal) == "table" then
                snap.specSlot = specVal.id or specVal.slot or specVal.index
                snap.specName = specVal.name or specName
            else
                snap.specSlot = specVal
                snap.specName = specName
            end
        end
    end

    return snap
end

-- Diff & targeted topic notification -----------------------------------------
local function ComputeChangedTopics(prev, cur, forceTopics)
    local changed = {}
    if type(forceTopics) == "table" then
        for k, v in pairs(forceTopics) do
            if v then changed[k] = true end
        end
    elseif type(forceTopics) == "string" then
        changed[forceTopics] = true
    end
    if not prev then
        changed.run = true; changed.gaze = true; changed.torment = true
        changed.contracts = true; changed.offerings = true; changed.reprieve = true
        changed.survival = true; changed.callboard = true; changed.spec = true
        changed.zone = true; changed.health = true
        return changed
    end
    if prev.available ~= cur.available
        or prev.runReceived ~= cur.runReceived
        or prev.ashes ~= cur.ashes or prev.shards ~= cur.shards
        or prev.projectedAshes ~= cur.projectedAshes or prev.projectedShards ~= cur.projectedShards then
        changed.run = true
    end
    if prev.gazeKnown ~= cur.gazeKnown or prev.gauge ~= cur.gauge
        or prev.cap ~= cur.cap or prev.gazeEnabled ~= cur.gazeEnabled then
        changed.gaze = true
        changed.run = true
    end
    if prev.tormentKnown ~= cur.tormentKnown or prev.torment ~= cur.torment
        or prev.effectiveTier ~= cur.effectiveTier then
        changed.torment = true
    end
    if prev.offeringsKnown ~= cur.offeringsKnown
        or prev.offeringsRemaining ~= cur.offeringsRemaining
        or prev.offeringsMax ~= cur.offeringsMax
        or prev.offeringsUsed ~= cur.offeringsUsed
        or prev.weeklyResetIn ~= cur.weeklyResetIn then
        changed.offerings = true
        changed.contracts = true
    end
    local pc, cc = prev.contract, cur.contract
    if (pc == nil) ~= (cc == nil)
        or prev.contractsKnown ~= cur.contractsKnown
        or (pc and cc and (pc.id ~= cc.id or pc.state ~= cc.state or pc.running ~= cc.running
            or pc.waiting ~= cc.waiting or pc.timeLeft ~= cc.timeLeft
            or pc.killsDone ~= cc.killsDone or pc.outgrown ~= cc.outgrown or pc.invalidated ~= cc.invalidated))
        or (prev.contractList and #prev.contractList or 0) ~= (cur.contractList and #cur.contractList or 0) then
        changed.contracts = true
    end
    if prev.reprieveRem ~= cur.reprieveRem or prev.reprieveActive ~= cur.reprieveActive then
        changed.reprieve = true
        changed.survival = true
    end
    if prev.paidRezAvailable ~= cur.paidRezAvailable
        or prev.costNextReset ~= cur.costNextReset
        or prev.costNextResetShards ~= cur.costNextResetShards
        or prev.countCanAcceptedRezs ~= cur.countCanAcceptedRezs
        or prev.rezRestriction ~= cur.rezRestriction
        or prev.cheatDeathEcho ~= cur.cheatDeathEcho
        or prev.cheatDeathImmunity ~= cur.cheatDeathImmunity
        or prev.cheatDeathOnCooldown ~= cur.cheatDeathOnCooldown
        or prev.cheatDeathCooldownRem ~= cur.cheatDeathCooldownRem
        or prev.emergencyExitKnown ~= cur.emergencyExitKnown
        or prev.emergencyExitReady ~= cur.emergencyExitReady then
        changed.survival = true
    end
    if prev.hp ~= cur.hp or prev.hpMax ~= cur.hpMax then
        changed.health = true
        changed.survival = true
    end
    if prev.zone ~= cur.zone or prev.inInstance ~= cur.inInstance
        or prev.instanceType ~= cur.instanceType or prev.level ~= cur.level then
        changed.zone = true
        changed.contracts = true
    end
    if prev.callboardBoard ~= cur.callboardBoard or prev.dailyResetIn ~= cur.dailyResetIn then
        changed.callboard = true
    end
    if prev.specSlot ~= cur.specSlot or prev.specName ~= cur.specName then
        changed.spec = true
    end
    return changed
end

local function WantsTopics(subTopics, changed)
    if subTopics.all then return true end
    for topic in pairs(changed) do
        if subTopics[topic] then return true end
    end
    return false
end

local function NormalizeTopicSet(topics)
    local set = {}
    if topics == nil or topics == "all" then
        set.all = true
    elseif type(topics) == "string" then
        set[topics] = true
    elseif type(topics) == "table" then
        local any = false
        for k, v in pairs(topics) do
            if type(k) == "number" and type(v) == "string" then
                set[v] = true; any = true
            elseif type(k) == "string" and v then
                set[k] = true; any = true
            end
        end
        if not any then set.all = true end
    else
        set.all = true
    end
    return set
end

function Ebonhold.Subscribe(id, topicsOrFn, fn)
    if not id then return end
    local topics, callback
    if type(topicsOrFn) == "function" then
        topics = "all"
        callback = topicsOrFn
    else
        topics = topicsOrFn
        callback = fn
    end
    if type(callback) ~= "function" then return end
    if not subscribers[id] then
        subscriberOrder[#subscriberOrder + 1] = id
    end
    subscribers[id] = {
        id = id,
        topics = NormalizeTopicSet(topics),
        fn = callback,
    }
end

function Ebonhold.Unsubscribe(id)
    if not id or not subscribers[id] then return end
    subscribers[id] = nil
    for i = #subscriberOrder, 1, -1 do
        if subscriberOrder[i] == id then
            table.remove(subscriberOrder, i)
            break
        end
    end
end

-- Bounded 1s ticker (ONLY runs while an active countdown or open view needs it)
local function NeedsTicker(snap)
    if not enabled then return false end
    for _, open in pairs(activeViews) do
        if open then return true end
    end
    if not snap or not snap.available then return false end
    if snap.contract and snap.contract.running and type(snap.contract.timeLeft) == "number" and snap.contract.timeLeft > 0 then
        return true
    end
    if type(snap.reprieveRem) == "number" and snap.reprieveRem > 0 then
        return true
    end
    if type(snap.cheatDeathImmunityRem) == "number" and snap.cheatDeathImmunityRem > 0 then
        return true
    end
    if type(snap.cheatDeathCooldownRem) == "number" and snap.cheatDeathCooldownRem > 0 then
        return true
    end
    return false
end

local function SyncTicker(snap)
    if not tickerFrame then return end
    if not NeedsTicker(snap) then
        tickerFrame:SetScript("OnUpdate", nil)
        tickElapsed = 0
        return
    end
    if not tickerFrame:GetScript("OnUpdate") then
        tickElapsed = 0
        tickerFrame:SetScript("OnUpdate", function(_, dt)
            if not enabled then
                tickerFrame:SetScript("OnUpdate", nil)
                return
            end
            tickElapsed = tickElapsed + (dt or 0)
            if tickElapsed < 1.0 then return end
            tickElapsed = 0
            Ebonhold.Refresh("tick")
        end)
    end
end

function Ebonhold.IsTickerRunning()
    return tickerFrame ~= nil and tickerFrame:GetScript("OnUpdate") ~= nil
end

function Ebonhold.SetActiveView(id, isOpen)
    if not id then return end
    if isOpen then
        activeViews[id] = true
    else
        activeViews[id] = nil
    end
    SyncTicker(lastSnap)
end

function Ebonhold.GetToolbeltState()
    local eh = _G.ProjectEbonhold
    local ts = type(eh) == "table" and eh.ToolbeltService
    if type(ts) ~= "table" or type(ts.GetState) ~= "function" then
        return nil, "unavailable"
    end
    local ok, st = pcall(ts.GetState)
    if not ok or type(st) ~= "table" then
        return nil, "pending"
    end
    if st.received ~= true then
        return st, "pending"
    end
    return st, "confirmed"
end

function Ebonhold.IsToolbeltOwned(ownedKey)
    if not ownedKey then return nil, "unavailable" end
    local st, status = Ebonhold.GetToolbeltState()
    if status ~= "confirmed" or type(st.owned) ~= "table" then
        return nil, status
    end
    local val = st.owned[ownedKey]
    if val == nil then return nil, "unavailable" end
    return val == true, "confirmed"
end

-- Safe additive listeners (NEVER touch ProjectEbonhold.onEventReceived) ------
EnsureAdditiveListeners = function()
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" then return end
    if type(eh.Callboard) == "table" and type(eh.Callboard.OnChanged) == "function" then
        if hookedCallboardFn ~= eh.Callboard.OnChanged then
            hookedCallboardFn = eh.Callboard.OnChanged
            pcall(eh.Callboard.OnChanged, function(ev, payload)
                if enabled then Ebonhold.Refresh("Callboard.OnChanged", {callboard = true, run = true}) end
                for _, fn in pairs(callboardListeners) do
                    pcall(fn, ev, payload)
                end
            end)
        end
    end
    if type(eh.Spec) == "table" and type(eh.Spec.AddListener) == "function" then
        if hookedSpecFn ~= eh.Spec.AddListener then
            hookedSpecFn = eh.Spec.AddListener
            pcall(eh.Spec.AddListener, function()
                if enabled then Ebonhold.Refresh("Spec.AddListener", {spec = true}) end
            end)
        end
    end
    if type(eh.ToolbeltService) == "table" and type(eh.ToolbeltService.OnChange) == "function" then
        if hookedToolbeltFn ~= eh.ToolbeltService.OnChange then
            hookedToolbeltFn = eh.ToolbeltService.OnChange
            pcall(eh.ToolbeltService.OnChange, function()
                if enabled then Ebonhold.Refresh("ToolbeltService.OnChange", {toolbelt = true}) end
            end)
        end
    end
    if type(eh.Trials) == "table" and type(eh.Trials.OnChanged) == "function" then
        if hookedTrialsFn ~= eh.Trials.OnChanged then
            hookedTrialsFn = eh.Trials.OnChanged
            pcall(eh.Trials.OnChanged, function(ev, payload)
                for _, fn in pairs(trialsListeners) do
                    pcall(fn, ev, payload)
                end
            end)
        end
    end
    local st = type(eh.SkillTree) == "table" and eh.SkillTree or nil
    local it = st and type(st.InfiniteTiers) == "table" and st.InfiniteTiers or nil
    if it and type(it.OnLoadoutData) == "function" and type(hooksecurefunc) == "function" then
        if hookedLoadoutFn ~= it.OnLoadoutData then
            hookedLoadoutFn = it.OnLoadoutData
            pcall(hooksecurefunc, it, "OnLoadoutData", function(parsed)
                if Ebonhold._OnParsedLoadoutData then
                    pcall(Ebonhold._OnParsedLoadoutData, parsed, "InfiniteTiers.OnLoadoutData")
                end
            end)
        end
    end
    if st and type(st.UpdateTotalSoulPoints) == "function" and type(hooksecurefunc) == "function" then
        if hookedSoulPointsFn ~= st.UpdateTotalSoulPoints then
            hookedSoulPointsFn = st.UpdateTotalSoulPoints
            pcall(hooksecurefunc, st, "UpdateTotalSoulPoints", function(spendable, committed, pools)
                if Ebonhold._OnAccountPoolsUpdate then
                    pcall(Ebonhold._OnAccountPoolsUpdate, spendable, committed, pools, nil, "SkillTree.UpdateTotalSoulPoints")
                end
            end)
        end
    end
end

local function EnsureEvents()
    if eventFrame then return end
    eventFrame = CreateFrame("Frame")
    tickerFrame = CreateFrame("Frame")
    for _, ev in ipairs({
        "PLAYER_ENTERING_WORLD",
        "ZONE_CHANGED_NEW_AREA",
        "PLAYER_LEVEL_UP",
        "UNIT_AURA",
        "UNIT_HEALTH",
        "PLAYER_DEAD",
        "PLAYER_ALIVE",
        "PLAYER_REGEN_ENABLED",
        "GOSSIP_SHOW",
        "SPELLS_CHANGED",
    }) do
        eventFrame:RegisterEvent(ev)
    end
    eventFrame:SetScript("OnEvent", function(_, event, unit)
        if not enabled then return end
        if (event == "UNIT_AURA" or event == "UNIT_HEALTH") and unit ~= "player" then return end
        EnsureAdditiveListeners()
        if event == "PLAYER_ENTERING_WORLD" then
            -- A cached balance from a previous login says nothing about this loadout.
            if not Ebonhold.GetLastSkillTreeLoadout() then Ebonhold.RequestSkillTreeLoadouts(false) end
            Ebonhold.RequestClassTree()
        end
        local force
        if event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" then
            force = {survival = true, reprieve = true, contracts = true}
        elseif event == "GOSSIP_SHOW" then
            force = {offerings = true, run = true}
        elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
            force = {zone = true, contracts = true, survival = true}
        elseif event == "PLAYER_REGEN_ENABLED" then
            force = {run = true, gaze = true, contracts = true, survival = true}
        elseif event == "UNIT_HEALTH" then
            force = {health = true, survival = true}
        end
        Ebonhold.Refresh(event, force)
    end)
end

-- Stage 5: Affix classification & fail-closed junk-sale protection -----------
local CLASS_BITS = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16,
    DEATHKNIGHT = 32, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024,
}

local function ClassMaskAllowed(mask, classBit)
    if not classBit or classBit <= 0 then return true end
    if mask == nil or mask == -1 or mask == 0 or type(mask) ~= "number" or mask < 0 then return true end
    return (math.floor(mask / classBit) % 2) == 1
end

function Ebonhold.ExtractRandomPropFromLink(link)
    if type(link) ~= "string" or link == "" then return nil end
    local itemStr = link:match("item:([%-%d:]+)")
    itemStr = itemStr and ("item:" .. itemStr) or link
    local idx, pos = 0, 1
    while true do
        idx = idx + 1
        local c = itemStr:find(":", pos, true)
        local tok = c and itemStr:sub(pos, c - 1) or itemStr:sub(pos)
        if idx == 8 then
            local n = tonumber(tok)
            return (n and n > 0) and n or nil
        end
        if not c then break end
        pos = c + 1
    end
    return nil
end

function Ebonhold.ClassifyItemAffix(link, classBitOverride)
    local enchId = Ebonhold.ExtractRandomPropFromLink(link)
    if not enchId then
        return { status = "none", enchantId = nil }
    end
    local svc = type(_G.ExtractionService) == "table" and _G.ExtractionService or nil
    if not svc then
        return { status = "unavailable", enchantId = enchId }
    end
    local list = type(svc.learnedAffixes) == "table" and svc.learnedAffixes or {}
    if #list == 0 then
        -- Learned list pending: report unknown and fail closed against sales!
        return { status = "unknown", enchantId = enchId, pending = true }
    end
    local affix = type(svc.affixByEnchant) == "table" and svc.affixByEnchant[enchId] or nil
    local function isRawLearned(raw)
        if raw.learned == true then return true end
        if raw.id and IsSpellKnown and IsSpellKnown(raw.id) == true then return true end
        return false
    end
    local bestRank = 0
    for _, raw in ipairs(list) do
        if type(raw) == "table" then
            if not affix and raw.enchantId == enchId then affix = raw end
            if affix and raw.familyId == affix.familyId and isRawLearned(raw) then
                local r = tonumber(raw.rank) or 1
                if r > bestRank then bestRank = r end
            end
        end
    end
    if not affix then
        return { status = "none", enchantId = enchId }
    end
    -- Second pass if affix was found partway through the loop
    if bestRank == 0 and affix.familyId ~= nil then
        for _, raw in ipairs(list) do
            if type(raw) == "table" and raw.familyId == affix.familyId and isRawLearned(raw) then
                local r = tonumber(raw.rank) or 1
                if r > bestRank then bestRank = r end
            end
        end
    end
    local droppedRank = tonumber(affix.rank) or 1
    local bit = classBitOverride
    if bit == nil and UnitClass then
        local _, tok = UnitClass("player")
        bit = tok and CLASS_BITS[tok] or nil
    end
    local classRelevant = ClassMaskAllowed(affix.classMask, bit)
    local status
    if bestRank == 0 then
        status = "new"
    elseif droppedRank > bestRank then
        status = "upgrade"
    else
        status = "known"
    end
    return {
        status = status,
        enchantId = enchId,
        familyId = affix.familyId,
        familyName = affix.familyName or affix.name or "Affix",
        currentRank = bestRank,
        droppedRank = droppedRank,
        classRelevant = classRelevant,
        appliedCount = tonumber(affix.appliedCount) or 0,
    }
end

-- Protect extractable (new / upgrade) AND pending-unknown affix items from automated sales!
function Ebonhold.IsProtectedAffixItem(link)
    local res = Ebonhold.ClassifyItemAffix(link)
    if res.status == "new" or res.status == "upgrade" or res.status == "unknown" then
        return true, res
    end
    return false, res
end

-- Passive read-only observer for Ebonhold addon messages (CHAT_MSG_ADDON "AAM0x9")
-- NEVER touches ProjectEbonhold.onEventReceived and NEVER calls sendToServer.
local LOOT_CARDS_PREFIX = "AAM0x9"
local DEFAULT_LOOT_CARDS_EVENT = 1248
local DEFAULT_DUNGEON_INFO_EVENT = 1298
local DEFAULT_LOADOUTS_EVENT = 3
local DEFAULT_COMMITTED_SOUL_POINTS_EVENT = 15
local lootCardsFrame = nil
local lootCardsInflight = {}
local lootCardsListeners = {}
local dungeonInfoListeners = {}
local skillTreeListeners = {}
local accountPoolsListeners = {}
local currentLootOffer = nil
local lastDungeonInfo = nil
local lastSkillTreeLoadout = nil
local lastAccountPools = nil
local lootOfferSeq = 0

function Ebonhold.ParseSkillTreeLoadoutMessage(body)
    if type(body) ~= "string" or body == "" then return nil end
    local globalPart, loadoutsPart = body:match("([^_]+)_?(.*)")
    if not globalPart then return nil end
    local nums = {}
    for n in globalPart:gmatch("(%d+)") do nums[#nums + 1] = tonumber(n) end
    if not nums[2] then return nil end
    local selectedId = nums[1]
    local selected = nil
    local defaultZero = nil
    local loadouts = {}
    if loadoutsPart and loadoutsPart ~= "" then
        for lstr in loadoutsPart:gmatch("([^;]+)") do
            local parts = {}
            for p in lstr:gmatch("([^,]+)") do parts[#parts + 1] = p end
            if #parts >= 3 then
                local lid = tonumber(parts[1])
                local lrec = {
                    id = lid,
                    name = parts[2],
                    spendablePoints = tonumber(parts[3]) or 0,
                    nodeRanks = {},
                    totalNodes = 0,
                    totalRanks = 0,
                }
                for i = 4, #parts do
                    local nid, rk = parts[i]:match("(%d+):(%d+)")
                    if nid and rk then
                        local nNum, rNum = tonumber(nid), tonumber(rk)
                        if nNum and rNum and rNum > 0 then
                            lrec.nodeRanks[nNum] = rNum
                            lrec.totalNodes = lrec.totalNodes + 1
                            lrec.totalRanks = lrec.totalRanks + rNum
                        end
                    end
                end
                loadouts[#loadouts + 1] = lrec
                if lid == selectedId then selected = lrec end
                if lid == 0 then defaultZero = lrec end
            end
        end
    end
    local pools = nil
    if nums[10] then
        pools = {
            shard   = { spendable = nums[5], banked = nums[6] },
            essence = { spendable = nums[7], banked = nums[8] },
            artisan = { spendable = nums[9], banked = nums[10] },
        }
    end
    return {
        selectedLoadoutId = selectedId,
        spendableSoulPoints = nums[2],
        totalCommittedSoulPoints = nums[3] or 0,
        maximumPermanentEchoes = nums[4],
        pools = pools,
        lifetimeSoulAshes = nums[11],
        nodeRankCap = nums[12],
        selected = selected or defaultZero or loadouts[1],
        loadoutCount = #loadouts,
        receivedAt = GetTime and GetTime() or 0,
        receivedEpoch = type(time) == "function" and time() or nil,
        source = "SEND_LOADOUTS",
    }
end

function Ebonhold.GetValidatedSkillTreeRanks()
    local eh = _G.ProjectEbonhold
    local bridge = eh and eh.SkillTree and eh.SkillTree.RebuildBridge
    if not bridge or type(bridge.ValidatedRanks) ~= "function" then return end
    local ok, ranks = pcall(bridge.ValidatedRanks)
    if not ok or type(ranks) ~= "table" then return end
    -- The UI can initialise every node to zero before the first server reply.
    for _, rank in pairs(ranks) do
        if (tonumber(rank) or 0) > 0 then return ranks, bridge end
    end
end

-- /reload fires PLAYER_LOGOUT before SavedVariables are written. A successful
-- Apply can change ValidatedRanks without another SEND_LOADOUTS packet.
local function SaveSkillTreeCache()
    local eh = _G.ProjectEbonhold
    local parsed = lastSkillTreeLoadout
    if not eh and not parsed then return end
    local char = ns.GetCharStore(nil, true)
    if not char then return end
    local now = type(time) == "function" and time() or nil
    local validated, bridge = Ebonhold.GetValidatedSkillTreeRanks()
    local selected = parsed and parsed.selected
    if selected and selected.id ~= parsed.selectedLoadoutId and selected.id ~= 0 then selected = nil end
    local ranks = validated or (selected and selected.nodeRanks)
    if not ranks then
        -- Keep the last good ranks for offline combat history, never label them fresh.
        local old = char.ebonholdSkillTreeCache or {}
        old.stale, old.logoutEpoch = true, now
        char.ebonholdSkillTreeCache = old
        return
    end

    local applied = { id = selected and selected.id, name = selected and selected.name,
        nodeRanks = {}, totalNodes = 0, totalRanks = 0 }
    for id, rank in pairs(ranks) do
        rank = tonumber(rank) or 0
        if rank > 0 then
            applied.nodeRanks[id] = rank
            applied.totalNodes = applied.totalNodes + 1
            applied.totalRanks = applied.totalRanks + rank
        end
    end
    local st = {
        logoutEpoch = now, receivedEpoch = parsed and parsed.receivedEpoch,
        source = validated and "RebuildBridge.ValidatedRanks" or parsed.source,
        selected = applied, selectedLoadoutId = applied.id,
        loadoutCount = parsed and parsed.loadoutCount,
        maximumPermanentEchoes = parsed and parsed.maximumPermanentEchoes,
    }
    char.ebonholdSkillTreeCache = st
    -- Pool() in the tree subtracts unconfirmed clicks. Use the server balances.
    local pools = parsed and lastAccountPools
    if pools then
        st.spendableSoulPoints = pools.ash.spendable
        st.totalCommittedSoulPoints = pools.ash.banked
        st.lifetimeSoulAshes = pools.lifetimeAsh
        st.pools = { shard = pools.shard, essence = pools.essence, artisan = pools.artisan }
        applied.spendablePoints = st.spendableSoulPoints
    end
    local ct = eh and eh.ClassTree
    if ct and ct.loaded then
        local ownedCopy, pendingCopy
        if type(ct.owned) == "table" then
            ownedCopy = {}
            for nid, flag in pairs(ct.owned) do
                if flag then ownedCopy[nid] = flag end
            end
        end
        if type(ct.pending) == "table" then
            pendingCopy = {}
            for nid, flag in pairs(ct.pending) do
                if flag then pendingCopy[nid] = flag end
            end
        end
        st.classTree = { owned = ownedCopy, pending = pendingCopy, ashes = ct.ashes }
    end
    local ps = eh and eh.PrestigeService
    if ps and ps.IsGateProgressKnown and ps.GetTotalPrestiges and ps.IsGateProgressKnown() then
        st.prestige = ps.GetTotalPrestiges()
    end

    local tree = _G.TalentDatabase and _G.TalentDatabase[0]
    if not tree or not tree.nodes then return end
    st.nodeNames = {}
    for _, node in ipairs(tree.nodes) do
        local id = node.id
        local rank = applied.nodeRanks[id]
        if node.classId then
            if st.classTree then
                rank = (ct.owned[id] or (ct.pending and ct.pending[id])) and 1 or nil
            end
        elseif bridge and bridge.Rank then
            local preview = bridge.Rank(id)
            if preview ~= (rank or 0) then
                st.pendingRanks = st.pendingRanks or {}
                st.pendingRanks[id] = preview
                rank = rank or preview
            end
        end
        if rank then
            local spells = node.spells
            local spell = spells and (spells[rank] or spells[1])
            st.nodeNames[id] = node.title or (spell and GetSpellInfo and GetSpellInfo(spell))
        end
    end
end

function Ebonhold._OnParsedLoadoutData(parsedData, srcLabel)
    if type(parsedData) ~= "table" then return end
    local loadouts = type(parsedData.loadouts) == "table" and parsedData.loadouts or {}
    local selId = parsedData.selectedLoadoutId
    local sel, zero = nil, nil
    for _, l in ipairs(loadouts) do
        if type(l) == "table" then
            if l.id == selId then sel = l end
            if l.id == 0 then zero = l end
        end
    end
    sel = sel or zero or loadouts[1]
    if not sel or type(sel.nodeRanks) ~= "table" then return end
    local norm = {
        selectedLoadoutId = selId,
        spendableSoulPoints = parsedData.spendableSoulPoints,
        totalCommittedSoulPoints = parsedData.totalCommitedSoulPoints or parsedData.totalCommittedSoulPoints or 0,
        maximumPermanentEchoes = parsedData.maximumPermanentEchoes,
        pools = parsedData.pools,
        lifetimeSoulAshes = parsedData.lifetimeSoulAshes,
        nodeRankCap = parsedData.nodeRankCap,
        selected = sel,
        loadoutCount = #loadouts,
        receivedAt = GetTime and GetTime() or 0,
        receivedEpoch = type(time) == "function" and time() or nil,
        source = srcLabel or "SEND_LOADOUTS",
    }
    lastSkillTreeLoadout = norm
    if Ebonhold._OnAccountPoolsUpdate then
        Ebonhold._OnAccountPoolsUpdate(norm.spendableSoulPoints, norm.totalCommittedSoulPoints, norm.pools, norm.lifetimeSoulAshes, norm.source)
    end
    for _, fn in pairs(skillTreeListeners) do
        pcall(fn, norm)
    end
end

local function HandleLoadoutsBody(body)
    local parsed = Ebonhold.ParseSkillTreeLoadoutMessage(body)
    if parsed then
        lastSkillTreeLoadout = parsed
        if Ebonhold._OnAccountPoolsUpdate then
            Ebonhold._OnAccountPoolsUpdate(parsed.spendableSoulPoints, parsed.totalCommittedSoulPoints, parsed.pools, parsed.lifetimeSoulAshes, "SEND_LOADOUTS")
        end
        for _, fn in pairs(skillTreeListeners) do
            pcall(fn, parsed)
        end
    end
end

function Ebonhold.ParseCommittedSoulPointsMessage(body)
    if type(body) ~= "string" or body == "" then return nil end
    local nums = {}
    for n in body:gmatch("(%d+)") do nums[#nums + 1] = tonumber(n) end
    if not nums[1] or not nums[2] then return nil end
    local pools = nil
    if nums[8] then
        pools = {
            shard   = { spendable = nums[3], banked = nums[4] },
            essence = { spendable = nums[5], banked = nums[6] },
            artisan = { spendable = nums[7], banked = nums[8] },
        }
    end
    return nums[1], nums[2], pools
end

function Ebonhold._OnAccountPoolsUpdate(ashSpendable, ashBanked, pools, lifetimeAsh, source)
    if type(ashSpendable) ~= "number" and type(ashBanked) ~= "number" and type(pools) ~= "table" then return end
    local store = ns.GetAccountStore and ns.GetAccountStore("accountCurrencyPools", true) or nil
    local rec = lastAccountPools or (type(store) == "table" and store.pools) or {}
    rec.ash = rec.ash or { spendable = 0, banked = 0 }
    rec.shard = rec.shard or { spendable = 0, banked = 0 }
    rec.essence = rec.essence or { spendable = 0, banked = 0 }
    rec.artisan = rec.artisan or { spendable = 0, banked = 0 }
    if type(ashSpendable) == "number" then rec.ash.spendable = ashSpendable end
    if type(ashBanked) == "number" then rec.ash.banked = ashBanked end
    if type(pools) == "table" then
        for _, k in ipairs({ "shard", "essence", "artisan" }) do
            if type(pools[k]) == "table" then
                if type(pools[k].spendable) == "number" then rec[k].spendable = pools[k].spendable end
                if type(pools[k].banked) == "number" then rec[k].banked = pools[k].banked end
            end
        end
    end
    if type(lifetimeAsh) == "number" and lifetimeAsh > (rec.lifetimeAsh or 0) then
        rec.lifetimeAsh = lifetimeAsh
    end
    rec.updatedEpoch = type(time) == "function" and time() or (rec.updatedEpoch or 0)
    rec.source = source or rec.source or "server"
    lastAccountPools = rec
    if type(store) == "table" then
        store.pools = rec
    end
    for _, fn in pairs(accountPoolsListeners) do
        pcall(fn, rec)
    end
end

function Ebonhold.GetAccountPools()
    if lastAccountPools then return lastAccountPools, true end
    local store = ns.GetAccountStore and ns.GetAccountStore("accountCurrencyPools", false) or nil
    if type(store) == "table" and type(store.pools) == "table" and store.pools.ash then
        lastAccountPools = store.pools
        return lastAccountPools, true
    end
    -- Live read fallback from ProjectEbonhold globals if populated before TrashUI loaded
    local eh = _G.ProjectEbonhold
    if type(eh) == "table" then
        local bankedAsh = type(eh.totalCommittedSoulAshes) == "number" and eh.totalCommittedSoulAshes or nil
        local lb = type(eh.lastBankedPools) == "table" and eh.lastBankedPools or nil
        local st = type(eh.SkillTree) == "table" and eh.SkillTree or nil
        local it = st and type(st.InfiniteTiers) == "table" and st.InfiniteTiers or nil
        local life = it and type(it.lifetimeAshes) == "number" and it.lifetimeAshes or nil
        if bankedAsh or lb or life then
            return {
                ash = { spendable = 0, banked = bankedAsh or 0 },
                shard = { spendable = 0, banked = (lb and lb.shard) or 0 },
                essence = { spendable = 0, banked = (lb and lb.essence) or 0 },
                artisan = { spendable = 0, banked = (lb and lb.artisan) or 0 },
                lifetimeAsh = life or bankedAsh or 0,
                source = "ProjectEbonhold_globals",
            }, true
        end
    end
    return nil, false
end

function Ebonhold.RegisterAccountPoolsListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    accountPoolsListeners[id] = fn
    Ebonhold.EnsureLootCardsWatcher()
end

function Ebonhold.UnregisterAccountPoolsListener(id)
    if not id then return end
    accountPoolsListeners[id] = nil
end

local lastLoadoutReqClock = nil
function Ebonhold.RequestSkillTreeLoadouts(force)
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" or type(eh.RequestLoadoutFromServer) ~= "function" then return false end
    local nowC = (type(GetTime) == "function" and GetTime()) or (type(time) == "function" and time()) or 0
    local throttle = force and 5.0 or 30.0
    if lastLoadoutReqClock and (nowC - lastLoadoutReqClock) < throttle then
        return false
    end
    lastLoadoutReqClock = nowC
    pcall(eh.RequestLoadoutFromServer)
    return true
end

local lastClassTreeReqClock
function Ebonhold.RequestClassTree()
    local eh = _G.ProjectEbonhold
    local ct = eh and eh.ClassTree
    if not ct or ct.loaded or type(ct.Request) ~= "function" then return end
    local now = GetTime()
    if lastClassTreeReqClock and now - lastClassTreeReqClock < 30 then return end
    lastClassTreeReqClock = now
    pcall(ct.Request)
end

function Ebonhold.RegisterSkillTreeListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    skillTreeListeners[id] = fn
    Ebonhold.EnsureLootCardsWatcher()
end

function Ebonhold.UnregisterSkillTreeListener(id)
    if not id then return end
    skillTreeListeners[id] = nil
end

function Ebonhold.GetLastSkillTreeLoadout()
    return lastSkillTreeLoadout
end

function Ebonhold.GetCachedSkillTreeLoadout()
    if lastSkillTreeLoadout then return lastSkillTreeLoadout, false end
    if ns.GetCharStore and (not ns.GetCharIdentity or ns.GetCharIdentity()) then
        local st = ns.GetCharStore("ebonholdSkillTreeCache", false)
        if type(st) == "table" and type(st.selected) == "table" and type(st.selected.nodeRanks) == "table" then
            return st, true
        end
    end
    return nil, false
end

function Ebonhold.ParseDungeonInfoMessage(body)
    if type(body) ~= "string" or body == "" then return nil end
    local parts = {}
    for seg in (body .. "|"):gmatch("([^|]*)|") do
        parts[#parts + 1] = seg
    end
    local cap = tonumber(parts[1])
    if not cap or cap <= 0 then return nil end
    local waitSec = tonumber(parts[2]) or 0
    local clearsRaw = parts[3] or ""
    local savedRaw = parts[4] or ""
    local heldFlag = parts[5]
    local held = (heldFlag ~= "0")
    local clears = {}
    for entry in clearsRaw:gmatch("[^;]+") do
        local name, secs, cleared = entry:match("^([^~]*)~([^~]*)~?(.*)$")
        if name ~= nil then
            local secNum = tonumber(secs) or 0
            if secNum > 0 then
                clears[#clears + 1] = {
                    zone = (name ~= "" and name) or "Dungeon",
                    freeInSec = secNum,
                    cleared = cleared == "1",
                }
            end
        end
    end
    local saved = {}
    for entry in savedRaw:gmatch("[^;]+") do
        local name, dead, total, cleared = entry:match("^([^~]*)~([^~]*)~([^~]*)~?(.*)$")
        if name ~= nil and name ~= "" then
            saved[#saved + 1] = {
                zone = name,
                dead = tonumber(dead) or 0,
                total = tonumber(total) or 0,
                cleared = cleared == "1",
            }
        end
    end
    return {
        cap = cap,
        waitBeforeNewSec = waitSec,
        clears = clears,
        saved = saved,
        held = held,
        raw = body,
    }
end

local function HandleDungeonInfoBody(body)
    local info = Ebonhold.ParseDungeonInfoMessage(body)
    if not info then return end
    info.receivedAt = GetTime and GetTime() or 0
    lastDungeonInfo = info
    for _, fn in pairs(dungeonInfoListeners) do
        pcall(fn, info)
    end
end

function Ebonhold.GetLastDungeonInfo()
    return lastDungeonInfo
end

function Ebonhold.ParseLootCardsMessage(body)
    if type(body) ~= "string" or body == "" then return nil end
    local kind = body:match("^(%u+)|")
    if not kind then return nil end
    if kind == "OFFER" then
        local list, bonus, waiting = body:match("^OFFER|([^|]*)|(%d)|?(%d*)")
        if not list then return nil end
        local disenchant = body:match("^OFFER|[^|]*|%d|%d*|([01]*)") or ""
        local isCache = body:match("^OFFER|[^|]*|%d|%d*|[01]*|([01])") == "1"
        local cards = {}
        for part in list:gmatch("[^;]+") do
            local entry, map, mapName, count, affix = part:match("^(%d+)~(%d+)~([^~]*)~?(%d*)~?(%-?%d*)$")
            if entry and #cards < 3 then
                local entryNum = tonumber(entry)
                local affixNum = tonumber(affix) or 0
                local item = affixNum ~= 0
                    and ("item:" .. entry .. ":0:0:0:0:0:" .. affixNum)
                    or ("item:" .. entry)
                local n = #cards + 1
                cards[n] = {
                    entry = entryNum,
                    item = item,
                    map = tonumber(map),
                    mapName = mapName,
                    count = tonumber(count) or 1,
                    affix = affixNum,
                    de = disenchant:sub(n, n) == "1",
                }
            end
        end
        return {
            kind = "OFFER",
            cards = cards,
            bonus = bonus == "1",
            waiting = tonumber(waiting) or 0,
            cache = isCache,
            raw = body,
        }
    elseif kind == "SKIP" then
        return { kind = "SKIP", waiting = tonumber(body:match("^SKIP|(%d+)")) or 0, raw = body }
    elseif kind == "OK" then
        return { kind = "OK", raw = body }
    elseif kind == "FAIL" then
        return { kind = "FAIL", reason = body:match("^FAIL|(.*)$") or "", raw = body }
    elseif kind == "WAITING" then
        return { kind = "WAITING", waiting = tonumber(body:match("^WAITING|(%d+)")) or 0, raw = body }
    end
    return { kind = kind, raw = body }
end

local function HandleLootCardsBody(body)
    local msg = Ebonhold.ParseLootCardsMessage(body)
    if not msg then return end
    if msg.kind == "OFFER" then
        lootOfferSeq = lootOfferSeq + 1
        msg.seq = lootOfferSeq
        msg.receivedAt = GetTime and GetTime() or 0
        currentLootOffer = msg
    elseif msg.kind == "SKIP" or msg.kind == "OK" then
        currentLootOffer = nil
    end
    for _, fn in pairs(lootCardsListeners) do
        pcall(fn, msg, currentLootOffer)
    end
end

function Ebonhold.GetCurrentLootOffer()
    return currentLootOffer
end

function Ebonhold.EnsureLootCardsWatcher()
    if lootCardsFrame then return end
    lootCardsFrame = CreateFrame("Frame")
    lootCardsFrame:RegisterEvent("CHAT_MSG_ADDON")
    lootCardsFrame:RegisterEvent("PLAYER_LOGOUT")
    lootCardsFrame:SetScript("OnEvent", function(_, event, prefix, payload)
        if event == "PLAYER_LOGOUT" then return SaveSkillTreeCache() end
        if prefix ~= LOOT_CARDS_PREFIX or type(payload) ~= "string" or payload == "" then return end
        local evtStr, rest = payload:match("^(%d+)\t(.*)$")
        if not evtStr then return end
        local evt = tonumber(evtStr, 10)
        local eh = _G.ProjectEbonhold
        local ss = type(eh) == "table" and type(eh.SS) == "table" and eh.SS or nil
        local lootEvt = (ss and ss.SEND_LOOT_CARDS_OFFER) or DEFAULT_LOOT_CARDS_EVENT
        local dungEvt = (ss and ss.SEND_DUNGEON_INFO) or DEFAULT_DUNGEON_INFO_EVENT
        local loadEvt = (ss and ss.SEND_LOADOUTS) or DEFAULT_LOADOUTS_EVENT
        local soulEvt = (ss and ss.SEND_PLAYER_UPDATED_COMMITTED_SOUL_POINTS) or DEFAULT_COMMITTED_SOUL_POINTS_EVENT
        if evt ~= lootEvt and evt ~= dungEvt and evt ~= loadEvt and evt ~= soulEvt then return end

        local function dispatchBody(fullBody)
            if evt == lootEvt then
                HandleLootCardsBody(fullBody)
            elseif evt == dungEvt then
                HandleDungeonInfoBody(fullBody)
            elseif evt == loadEvt then
                HandleLoadoutsBody(fullBody)
            elseif evt == soulEvt then
                local sp, bk, pl = Ebonhold.ParseCommittedSoulPointsMessage(fullBody)
                if sp or bk or pl then
                    Ebonhold._OnAccountPoolsUpdate(sp, bk, pl, nil, "SEND_PLAYER_UPDATED_COMMITTED_SOUL_POINTS")
                end
            end
        end

        local mid, idx, tot, slice = rest:match(
            "^@([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f])\t([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f])/([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f])\t(.*)$")
        if mid then
            local now = GetTime and GetTime() or 0
            local key = evt .. ":" .. mid
            local rec = lootCardsInflight[key]
            if not rec then
                rec = { total = tonumber(tot, 16) or 0, got = 0, parts = {}, t0 = now }
                lootCardsInflight[key] = rec
            end
            local i = tonumber(idx, 16) or 0
            if i >= 1 and i <= rec.total and not rec.parts[i] then
                rec.parts[i] = slice
                rec.got = rec.got + 1
            end
            if rec.total > 0 and rec.got == rec.total then
                local out = table.concat(rec.parts, "", 1, rec.total)
                lootCardsInflight[key] = nil
                dispatchBody(out)
            end
            for k, v in pairs(lootCardsInflight) do
                if now - (v.t0 or now) > 15 then lootCardsInflight[k] = nil end
            end
            return
        end
        dispatchBody(rest)
    end)
end

function Ebonhold.RegisterLootCardsListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    lootCardsListeners[id] = fn
    Ebonhold.EnsureLootCardsWatcher()
end

function Ebonhold.UnregisterLootCardsListener(id)
    if not id then return end
    lootCardsListeners[id] = nil
end

function Ebonhold.RegisterDungeonInfoListener(id, fn)
    if not id or type(fn) ~= "function" then return end
    dungeonInfoListeners[id] = fn
    Ebonhold.EnsureLootCardsWatcher()
end

function Ebonhold.UnregisterDungeonInfoListener(id)
    if not id then return end
    dungeonInfoListeners[id] = nil
end

-- Stage 6 helper: resolve learned spellbook variant by substring pattern -----
function Ebonhold.FindSpellbookVariant(pattern)
    if type(pattern) ~= "string" or pattern == "" then return nil end
    return FindSpellByPattern(pattern:lower())
end

-- Waystone lookup & user-clicked travel helpers ------------------------------
local function NormalizeWSName(s)
    if type(s) ~= "string" then return "" end
    if ns.Locale and ns.Locale.Fold then
        return ns.Locale.Fold(s)
    end
    return s:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
end

-- WotLK 3.3.5a baseline dungeon & raid level ranges (overridden by live Ebonhold Journal/Contracts data)
local INSTANCE_LEVELS_BY_MAP = {
    -- Vanilla Dungeons
    [389] = { 13, 18 }, -- Ragefire Chasm
    [43]  = { 17, 24 }, -- Wailing Caverns
    [36]  = { 17, 24 }, -- The Deadmines
    [33]  = { 22, 30 }, -- Shadowfang Keep
    [48]  = { 24, 32 }, -- Blackfathom Deeps
    [34]  = { 24, 32 }, -- The Stockade
    [90]  = { 29, 38 }, -- Gnomeregan
    [47]  = { 29, 38 }, -- Razorfen Kraul
    [189] = { 30, 45 }, -- Scarlet Monastery
    [129] = { 37, 46 }, -- Razorfen Downs
    [70]  = { 41, 51 }, -- Uldaman
    [209] = { 44, 54 }, -- Zul'Farrak
    [349] = { 46, 55 }, -- Maraudon
    [109] = { 50, 56 }, -- The Temple of Atal'Hakkar
    [230] = { 52, 60 }, -- Blackrock Depths
    [429] = { 55, 60 }, -- Dire Maul
    [229] = { 55, 60 }, -- Blackrock Spire
    [289] = { 58, 60 }, -- Scholomance
    [329] = { 58, 60 }, -- Stratholme
    -- TBC Dungeons
    [543] = { 60, 62 }, -- Hellfire Ramparts
    [542] = { 61, 63 }, -- The Blood Furnace
    [547] = { 62, 64 }, -- The Slave Pens
    [546] = { 63, 65 }, -- The Underbog
    [557] = { 64, 66 }, -- Mana-Tombs
    [558] = { 65, 67 }, -- Auchenai Crypts
    [560] = { 66, 68 }, -- Old Hillsbrad Foothills
    [556] = { 67, 69 }, -- Sethekk Halls
    [545] = { 68, 70 }, -- The Steamvault
    [555] = { 68, 70 }, -- Shadow Labyrinth
    [540] = { 68, 70 }, -- The Shattered Halls
    [269] = { 68, 70 }, -- The Black Morass
    [554] = { 68, 70 }, -- The Mechanar
    [553] = { 68, 70 }, -- The Botanica
    [552] = { 68, 70 }, -- The Arcatraz
    [585] = { 70, 70 }, -- Magisters' Terrace
    -- WotLK Dungeons
    [574] = { 69, 72 }, -- Utgarde Keep
    [576] = { 71, 73 }, -- The Nexus
    [601] = { 72, 74 }, -- Azjol-Nerub
    [619] = { 73, 75 }, -- Ahn'kahet: The Old Kingdom
    [600] = { 74, 76 }, -- Drak'Tharon Keep
    [608] = { 75, 77 }, -- The Violet Hold
    [604] = { 76, 78 }, -- Gundrak
    [599] = { 77, 79 }, -- Halls of Stone
    [602] = { 79, 80 }, -- Halls of Lightning
    [578] = { 79, 80 }, -- The Oculus
    [575] = { 79, 80 }, -- Utgarde Pinnacle
    [595] = { 79, 80 }, -- The Culling of Stratholme
    [650] = { 80, 80 }, -- Trial of the Champion
    [632] = { 80, 80 }, -- The Forge of Souls
    [658] = { 80, 80 }, -- Pit of Saron
    [668] = { 80, 80 }, -- Halls of Reflection
    -- Classic / TBC / WotLK Raids (Ebonhold scales endgame raids to 80 in Journal.INSTANCES)
    [409] = { 60, 60 }, -- Molten Core
    [469] = { 60, 60 }, -- Blackwing Lair
    [309] = { 60, 60 }, -- Zul'Gurub
    [509] = { 60, 60 }, -- Ruins of Ahn'Qiraj
    [531] = { 60, 60 }, -- Temple of Ahn'Qiraj
    [532] = { 70, 70 }, -- Karazhan
    [565] = { 70, 70 }, -- Gruul's Lair
    [544] = { 70, 70 }, -- Magtheridon's Lair
    [548] = { 70, 70 }, -- Serpentshrine Cavern
    [550] = { 70, 70 }, -- Tempest Keep
    [534] = { 70, 70 }, -- Hyjal Summit
    [564] = { 70, 70 }, -- Black Temple
    [568] = { 70, 70 }, -- Zul'Aman
    [580] = { 70, 70 }, -- Sunwell Plateau
    [249] = { 80, 80 }, -- Onyxia's Lair
    [533] = { 80, 80 }, -- Naxxramas
    [615] = { 80, 80 }, -- The Obsidian Sanctum
    [616] = { 80, 80 }, -- The Eye of Eternity
    [624] = { 80, 80 }, -- Vault of Archavon
    [603] = { 80, 80 }, -- Ulduar
    [649] = { 80, 80 }, -- Trial of the Crusader
    [631] = { 80, 80 }, -- Icecrown Citadel
    [724] = { 80, 80 }, -- The Ruby Sanctum
    [749] = { 78, 80 }, -- Sunken Sanctum
}

local INSTANCE_LEVELS_BY_NAME = {
    ["ragefire chasm"] = { 13, 18 },
    ["wailing caverns"] = { 17, 24 },
    ["the deadmines"] = { 17, 24 },
    ["deadmines"] = { 17, 24 },
    ["shadowfang keep"] = { 22, 30 },
    ["blackfathom deeps"] = { 24, 32 },
    ["the stockade"] = { 24, 32 },
    ["stockade"] = { 24, 32 },
    ["gnomeregan"] = { 29, 38 },
    ["razorfen kraul"] = { 29, 38 },
    ["scarlet monastery"] = { 30, 45 },
    ["scarlet monastery graveyard"] = { 28, 36 },
    ["scarlet monastery library"] = { 32, 39 },
    ["scarlet monastery armory"] = { 35, 42 },
    ["scarlet monastery cathedral"] = { 38, 45 },
    ["razorfen downs"] = { 37, 46 },
    ["uldaman"] = { 41, 51 },
    ["zul'farrak"] = { 44, 54 },
    ["zulfarrak"] = { 44, 54 },
    ["maraudon"] = { 46, 55 },
    ["the temple of atal'hakkar"] = { 50, 56 },
    ["temple of atal'hakkar"] = { 50, 56 },
    ["sunken temple"] = { 50, 56 },
    ["blackrock depths"] = { 52, 60 },
    ["dire maul"] = { 55, 60 },
    ["blackrock spire"] = { 55, 60 },
    ["lower blackrock spire"] = { 55, 60 },
    ["upper blackrock spire"] = { 55, 60 },
    ["scholomance"] = { 58, 60 },
    ["stratholme"] = { 58, 60 },
    ["hellfire ramparts"] = { 60, 62 },
    ["the blood furnace"] = { 61, 63 },
    ["blood furnace"] = { 61, 63 },
    ["the slave pens"] = { 62, 64 },
    ["slave pens"] = { 62, 64 },
    ["the underbog"] = { 63, 65 },
    ["underbog"] = { 63, 65 },
    ["mana-tombs"] = { 64, 66 },
    ["auchenai crypts"] = { 65, 67 },
    ["old hillsbrad foothills"] = { 66, 68 },
    ["escape from durnholde keep"] = { 66, 68 },
    ["sethekk halls"] = { 67, 69 },
    ["the steamvault"] = { 68, 70 },
    ["steamvault"] = { 68, 70 },
    ["shadow labyrinth"] = { 68, 70 },
    ["the shattered halls"] = { 68, 70 },
    ["shattered halls"] = { 68, 70 },
    ["the black morass"] = { 68, 70 },
    ["black morass"] = { 68, 70 },
    ["opening of the dark portal"] = { 68, 70 },
    ["the mechanar"] = { 68, 70 },
    ["mechanar"] = { 68, 70 },
    ["the botanica"] = { 68, 70 },
    ["botanica"] = { 68, 70 },
    ["the arcatraz"] = { 68, 70 },
    ["arcatraz"] = { 68, 70 },
    ["magisters' terrace"] = { 70, 70 },
    ["magister's terrace"] = { 70, 70 },
    ["utgarde keep"] = { 69, 72 },
    ["the nexus"] = { 71, 73 },
    ["nexus"] = { 71, 73 },
    ["azjol-nerub"] = { 72, 74 },
    ["ahn'kahet: the old kingdom"] = { 73, 75 },
    ["ahn'kahet"] = { 73, 75 },
    ["drak'tharon keep"] = { 74, 76 },
    ["the violet hold"] = { 75, 77 },
    ["violet hold"] = { 75, 77 },
    ["gundrak"] = { 76, 78 },
    ["halls of stone"] = { 77, 79 },
    ["halls of lightning"] = { 79, 80 },
    ["the oculus"] = { 79, 80 },
    ["oculus"] = { 79, 80 },
    ["utgarde pinnacle"] = { 79, 80 },
    ["the culling of stratholme"] = { 79, 80 },
    ["culling of stratholme"] = { 79, 80 },
    ["trial of the champion"] = { 80, 80 },
    ["the forge of souls"] = { 80, 80 },
    ["forge of souls"] = { 80, 80 },
    ["pit of saron"] = { 80, 80 },
    ["halls of reflection"] = { 80, 80 },
    ["molten core"] = { 60, 60 },
    ["blackwing lair"] = { 60, 60 },
    ["zul'gurub"] = { 60, 60 },
    ["ruins of ahn'qiraj"] = { 60, 60 },
    ["temple of ahn'qiraj"] = { 60, 60 },
    ["ahn'qiraj"] = { 60, 60 },
    ["karazhan"] = { 70, 70 },
    ["gruul's lair"] = { 70, 70 },
    ["magtheridon's lair"] = { 70, 70 },
    ["serpentshrine cavern"] = { 70, 70 },
    ["tempest keep"] = { 70, 70 },
    ["the eye"] = { 70, 70 },
    ["hyjal summit"] = { 70, 70 },
    ["battle for mount hyjal"] = { 70, 70 },
    ["black temple"] = { 70, 70 },
    ["zul'aman"] = { 70, 70 },
    ["sunwell plateau"] = { 70, 70 },
    ["onyxia's lair"] = { 80, 80 },
    ["naxxramas"] = { 80, 80 },
    ["the obsidian sanctum"] = { 80, 80 },
    ["obsidian sanctum"] = { 80, 80 },
    ["the eye of eternity"] = { 80, 80 },
    ["eye of eternity"] = { 80, 80 },
    ["vault of archavon"] = { 80, 80 },
    ["ulduar"] = { 80, 80 },
    ["trial of the crusader"] = { 80, 80 },
    ["icecrown citadel"] = { 80, 80 },
    ["the ruby sanctum"] = { 80, 80 },
    ["ruby sanctum"] = { 80, 80 },
    ["sunken sanctum"] = { 78, 80 },
}

local function ExtractLevelBounds(obj, fallbackRange)
    if type(obj) ~= "table" then
        if fallbackRange then return fallbackRange[1], fallbackRange[2] end
        return nil, nil
    end
    local lo = obj.minLevel or obj.levelMin
    local hi = obj.maxLevel or obj.levelMax
    if type(lo) == "number" and lo <= 0 then lo = nil end
    if type(hi) == "number" and hi <= 0 then hi = nil end
    if not lo or not hi then
        local lv = obj.level
        if type(lv) == "table" then
            local a = type(lv[1]) == "number" and lv[1] > 0 and lv[1] or nil
            local b = type(lv[2]) == "number" and lv[2] > 0 and lv[2] or nil
            local c = type(lv[3]) == "number" and lv[3] > 0 and lv[3] or nil
            if b and c then
                lo = lo or b
                hi = hi or c
            elseif a and b then
                lo = lo or a
                hi = hi or b
            elseif a then
                lo = lo or a
                hi = hi or a
            end
        elseif type(lv) == "number" and lv > 0 then
            if lv >= 78 then
                lo = lo or lv
                hi = hi or 80
            elseif fallbackRange and lv >= (fallbackRange[1] - 5) and lv <= (fallbackRange[2] + 5) then
                lo = lo or fallbackRange[1]
                hi = hi or fallbackRange[2]
            else
                lo = lo or math.max(1, lv - 4)
                hi = hi or math.min(80, lv + 4)
            end
        end
    end
    if not lo and not hi and fallbackRange then
        return fallbackRange[1], fallbackRange[2]
    end
    if lo and not hi then hi = lo end
    if hi and not lo then lo = hi end
    if lo and hi and lo > hi then lo, hi = hi, lo end
    return lo, hi
end

local function LookupFallbackRange(nameNorm, mapId)
    local nm = type(nameNorm) == "string" and nameNorm or ""
    if type(mapId) ~= "number" and nm ~= "" and ns.Locale and ns.Locale.ResolveMapId then
        mapId = ns.Locale.ResolveMapId(nm)
    end
    if type(mapId) == "number" and INSTANCE_LEVELS_BY_MAP[mapId] then
        return INSTANCE_LEVELS_BY_MAP[mapId]
    end
    if nm ~= "" then
        if INSTANCE_LEVELS_BY_NAME[nm] then
            return INSTANCE_LEVELS_BY_NAME[nm]
        end
        local stripped = (ns.Locale and ns.Locale.StripArticle and ns.Locale.StripArticle(nm)) or nm:gsub("^the ", "")
        if stripped ~= "" and INSTANCE_LEVELS_BY_NAME[stripped] then
            return INSTANCE_LEVELS_BY_NAME[stripped]
        end
    end
    if type(mapId) == "number" and ns.Locale and ns.Locale.MapCanonicalName then
        local canon = ns.Locale.MapCanonicalName(mapId)
        if type(canon) == "string" and canon ~= "" then
            local cNorm = NormalizeWSName(canon)
            if INSTANCE_LEVELS_BY_NAME[cNorm] then
                return INSTANCE_LEVELS_BY_NAME[cNorm]
            end
            local cStripped = (ns.Locale.StripArticle and ns.Locale.StripArticle(cNorm)) or cNorm:gsub("^the ", "")
            if cStripped ~= "" and INSTANCE_LEVELS_BY_NAME[cStripped] then
                return INSTANCE_LEVELS_BY_NAME[cStripped]
            end
        end
    end
    return nil
end

local function BuildJournalMeta()
    local meta = {}
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" then return meta end
    local function ingest(list, defaultKind)
        if type(list) ~= "table" then return end
        for _, inst in ipairs(list) do
            if type(inst) == "table" and type(inst.name) == "string" then
                local nm = NormalizeWSName(inst.name)
                local kind = (inst.isRaid == true or defaultKind == "raid") and "raid" or "dungeon"
                local fb = LookupFallbackRange(nm, inst.map)
                local lo, hi = ExtractLevelBounds(inst, fb)
                local rec = {
                    kind = kind,
                    minLevel = lo,
                    maxLevel = hi,
                    torment = inst.torment == true,
                }
                if nm ~= "" then meta[nm] = rec end
                if type(inst.map) == "number" then
                    meta["map:" .. inst.map] = rec
                end
            end
        end
    end
    if type(eh.Journal) == "table" and type(eh.Journal.INSTANCES) == "table" and #eh.Journal.INSTANCES > 0 then
        ingest(eh.Journal.INSTANCES, "dungeon")
    elseif type(eh.JournalData) == "table" then
        ingest(eh.JournalData.dungeons, "dungeon")
        ingest(eh.JournalData.raids, "raid")
    end
    -- Overlay live Death Contract level ranges when present (exact server-tuned bracket)
    if type(eh.Contracts) == "table" and type(eh.Contracts.list) == "table" then
        for _, c in ipairs(eh.Contracts.list) do
            if type(c) == "table" and (c.kind == "Execution" or c.type == "Execution" or c.isDungeon) then
                local lo = (type(c.levelMin) == "number" and c.levelMin > 0 and c.levelMin)
                    or (type(c.minLevel) == "number" and c.minLevel > 0 and c.minLevel)
                    or nil
                local hi = (type(c.levelMax) == "number" and c.levelMax > 0 and c.levelMax)
                    or (type(c.maxLevel) == "number" and c.maxLevel > 0 and c.maxLevel)
                    or nil
                if lo and hi then
                    local nm = NormalizeWSName(c.zone or c.zoneName or c.instanceName)
                    local keyMap = type(c.mapId) == "number" and ("map:" .. c.mapId) or nil
                    local existing = (keyMap and meta[keyMap]) or (nm ~= "" and meta[nm]) or nil
                    if existing then
                        existing.minLevel = lo
                        existing.maxLevel = hi
                    else
                        local rec = { kind = "dungeon", minLevel = lo, maxLevel = hi, torment = false }
                        if nm ~= "" then meta[nm] = rec end
                        if keyMap then meta[keyMap] = rec end
                    end
                end
            end
        end
    end
    return meta
end

local function LookupJournalMeta(raw, journalMeta)
    if not journalMeta then return nil end
    local mapId = raw.mapId or raw.map
    if type(mapId) == "number" and journalMeta["map:" .. mapId] then
        return journalMeta["map:" .. mapId]
    end
    local nm = NormalizeWSName(raw.name)
    if nm ~= "" and journalMeta[nm] then
        return journalMeta[nm]
    end
    return nil
end

local function ClassifyWaystoneKind(raw, jMeta)
    local rawType = raw.type or raw.category or raw.kind
    if type(rawType) == "string" then
        local tl = rawType:lower()
        if tl:find("raid", 1, true) then return "raid" end
        if tl:find("dungeon", 1, true) or tl:find("instance", 1, true) then return "dungeon" end
        if tl:find("town", 1, true) or tl:find("city", 1, true) or tl:find("capital", 1, true) then return "town" end
    elseif type(rawType) == "number" then
        if rawType == 2 then return "dungeon" end
        if rawType == 3 then return "raid" end
    end
    if raw.isRaid == true then return "raid" end
    if raw.isDungeon == true then return "dungeon" end
    if jMeta and jMeta.kind then
        return jMeta.kind
    end
    return "other"
end

function Ebonhold.GetWaystones()
    local eh = _G.ProjectEbonhold
    local svc = type(eh) == "table" and type(eh.CheckpointService) == "table" and eh.CheckpointService or nil
    if not svc or type(svc.GetCheckpoints) ~= "function" then return {} end
    local ok, rawNodes = pcall(svc.GetCheckpoints)
    if not ok or type(rawNodes) ~= "table" then return {} end

    local journalMeta = BuildJournalMeta()
    local out = {}
    for _, raw in ipairs(rawNodes) do
        if type(raw) == "table" and raw.id ~= nil then
            local unlocked = raw.unlocked == true
            local viaGroup = raw.viaGroup == true
            local jMeta = LookupJournalMeta(raw, journalMeta)
            local kind = ClassifyWaystoneKind(raw, jMeta)
            local name = raw.name or ("Waystone #" .. tostring(raw.id))
            local mapId = raw.mapId or raw.map
            local sub = raw.subName or raw.subzone or raw.wing or raw.areaName or raw.label or nil
            if type(sub) == "string" and (sub == "" or NormalizeWSName(sub) == NormalizeWSName(name)) then
                sub = nil
            end
            local minLevel, maxLevel = nil, nil
            local torment = (raw.torment == true) or (jMeta and jMeta.torment == true) or false
            if kind == "dungeon" or kind == "raid" then
                local fb = LookupFallbackRange(NormalizeWSName(name), mapId)
                local rawLo, rawHi = ExtractLevelBounds(raw, nil)
                if rawLo and rawHi then
                    minLevel, maxLevel = rawLo, rawHi
                elseif jMeta and jMeta.minLevel and jMeta.maxLevel then
                    minLevel, maxLevel = jMeta.minLevel, jMeta.maxLevel
                elseif fb then
                    minLevel, maxLevel = fb[1], fb[2]
                end
            end
            out[#out + 1] = {
                id = raw.id,
                name = name,
                displayName = name,
                subLabel = sub,
                zone = raw.zone or raw.zoneName or "",
                mapId = mapId,
                kind = kind,
                minLevel = minLevel,
                maxLevel = maxLevel,
                torment = torment,
                unlocked = unlocked,
                viaGroup = viaGroup,
                accessible = unlocked or viaGroup,
                raw = raw,
            }
        end
    end
    return out
end

function Ebonhold.IsWaystoneForLevel(ws, playerLevel)
    if not ws or type(playerLevel) ~= "number" or playerLevel <= 0 then return true end
    if ws.kind ~= "dungeon" and ws.kind ~= "raid" then return false end
    local lo, hi = ws.minLevel, ws.maxLevel
    if playerLevel >= 80 then
        if ws.torment == true then return true end
        if hi and hi >= 77 then return true end
        if ws.kind == "dungeon" and lo and lo >= 69 then return true end
        return false
    end
    if not lo or not hi then return false end
    return playerLevel >= (lo - 4) and playerLevel <= (hi + 4)
end

local function IsBetterDuplicateWaystone(a, b)
    if a.unlocked ~= b.unlocked then return a.unlocked end
    if a.accessible ~= b.accessible then return a.accessible end
    local aid = type(a.id) == "number" and a.id or math.huge
    local bid = type(b.id) == "number" and b.id or math.huge
    return aid < bid
end

function Ebonhold.GetDungeonWaystones()
    local all = Ebonhold.GetWaystones()
    local rawDungeons = {}
    local nameGroups = {}
    for _, ws in ipairs(all) do
        if ws.kind == "dungeon" or ws.kind == "raid" then
            rawDungeons[#rawDungeons + 1] = ws
            local nk = NormalizeWSName(ws.name)
            nameGroups[nk] = nameGroups[nk] or {}
            nameGroups[nk][#nameGroups[nk] + 1] = ws
        end
    end

    -- Disambiguate wings/checkpoints that differ by subLabel or zone; collapse identical duplicates
    local deduped = {}
    local byKey = {}
    for _, ws in ipairs(rawDungeons) do
        local nk = NormalizeWSName(ws.name)
        local grp = nameGroups[nk]
        local diff = ws.subLabel
        if not diff and grp and #grp > 1 then
            local distinctZones = {}
            local zoneCount = 0
            for _, gws in ipairs(grp) do
                local zk = NormalizeWSName(gws.zone)
                if zk ~= "" and zk ~= nk and not distinctZones[zk] then
                    distinctZones[zk] = true
                    zoneCount = zoneCount + 1
                end
            end
            if zoneCount > 1 and ws.zone ~= "" and NormalizeWSName(ws.zone) ~= nk then
                diff = ws.zone
            end
        end
        if diff then
            ws.displayName = ws.name .. " (" .. diff .. ")"
        else
            ws.displayName = ws.name
        end
        local key = nk .. "|" .. NormalizeWSName(diff or "")
        local prev = byKey[key]
        if not prev then
            byKey[key] = ws
            deduped[#deduped + 1] = ws
        elseif IsBetterDuplicateWaystone(ws, prev) then
            for i = 1, #deduped do
                if deduped[i] == prev then
                    deduped[i] = ws
                    break
                end
            end
            byKey[key] = ws
        end
    end

    table.sort(deduped, function(a, b)
        if a.accessible ~= b.accessible then return a.accessible end
        if a.kind ~= b.kind then return a.kind == "dungeon" end
        local alo = a.minLevel or 999
        local blo = b.minLevel or 999
        if alo ~= blo then return alo < blo end
        return NormalizeWSName(a.displayName) < NormalizeWSName(b.displayName)
    end)
    return deduped
end

local WAYSTONE_ALIASES = {
    ["sunken temple"] = { "the temple of atal'hakkar", "temple of atal'hakkar" },
    ["the temple of atal'hakkar"] = { "sunken temple", "temple of atal'hakkar" },
    ["temple of atal'hakkar"] = { "sunken temple", "the temple of atal'hakkar" },
    ["blackrock depths"] = { "blackrock mountain", "blackrock spire" },
    ["blackrock spire"] = { "blackrock mountain" },
    ["lower blackrock spire"] = { "blackrock spire", "blackrock mountain" },
    ["upper blackrock spire"] = { "blackrock spire", "blackrock mountain" },
    ["molten core"] = { "blackrock mountain", "blackrock spire" },
    ["blackwing lair"] = { "blackrock mountain", "blackrock spire" },
    ["old hillsbrad foothills"] = { "caverns of time", "escape from durnholde keep" },
    ["escape from durnholde keep"] = { "old hillsbrad foothills", "caverns of time" },
    ["the black morass"] = { "black morass", "caverns of time", "opening of the dark portal" },
    ["black morass"] = { "the black morass", "caverns of time" },
    ["the culling of stratholme"] = { "culling of stratholme", "caverns of time" },
    ["culling of stratholme"] = { "the culling of stratholme", "caverns of time" },
    ["hyjal summit"] = { "battle for mount hyjal", "caverns of time" },
    ["ahn'kahet: the old kingdom"] = { "ahn'kahet", "the old kingdom" },
    ["ahn'kahet"] = { "ahn'kahet: the old kingdom" },
    ["zul'farrak"] = { "zulfarrak" },
    ["zulfarrak"] = { "zul'farrak" },
    ["tempest keep"] = { "the eye" },
    ["the eye"] = { "tempest keep" },
    ["deadmines"] = { "the deadmines", "westfall" },
    ["scarlet monastery"] = { "scarlet monastery graveyard", "scarlet monastery library", "scarlet monastery armory", "scarlet monastery cathedral" },
    ["dire maul"] = { "dire maul east", "dire maul west", "dire maul north" },
    ["stratholme"] = { "stratholme live", "stratholme undead", "stratholme service entrance" },
    ["obsidian sanctum"] = { "the obsidian sanctum" },
    ["eye of eternity"] = { "the eye of eternity" },
    ["trial of the crusader"] = { "crusaders' coliseum" },
    ["trial of the champion"] = { "argent tournament" },
    ["icecrown citadel"] = { "icecrown" },
    ["ruby sanctum"] = { "the ruby sanctum" },
}

local function StripLeadingThe(s)
    if ns.Locale and ns.Locale.StripArticle then
        return ns.Locale.StripArticle(s)
    end
    return (s:gsub("^the ", ""))
end

function Ebonhold.FindWaystone(zoneName, mapId, preferDungeon, waystoneIdHint)
    local want = NormalizeWSName(zoneName)
    local wantStripped = StripLeadingThe(want)
    if type(mapId) ~= "number" and want ~= "" and ns.Locale and ns.Locale.ResolveMapId then
        mapId = ns.Locale.ResolveMapId(want)
    end
    if want == "" and type(mapId) ~= "number" and type(waystoneIdHint) ~= "number" then return nil end
    local all = Ebonhold.GetWaystones()
    local aliases = WAYSTONE_ALIASES[want] or WAYSTONE_ALIASES[wantStripped]
    if not aliases and type(mapId) == "number" and ns.Locale and ns.Locale.MapCanonicalName then
        local canon = ns.Locale.MapCanonicalName(mapId)
        if type(canon) == "string" and canon ~= "" then
            local cNorm = NormalizeWSName(canon)
            aliases = WAYSTONE_ALIASES[cNorm] or WAYSTONE_ALIASES[StripLeadingThe(cNorm)]
        end
    end
    local best, bestScore = nil, -1
    for _, ws in ipairs(all) do
        local score = -1
        local wName = NormalizeWSName(ws.name)
        local wNameStripped = StripLeadingThe(wName)
        local wZone = NormalizeWSName(ws.zone)
        local wZoneStripped = StripLeadingThe(wZone)
        if type(waystoneIdHint) == "number" and waystoneIdHint > 0 and ws.id == waystoneIdHint then
            score = 120
        elseif want ~= "" and (wName == want or (wantStripped ~= "" and wNameStripped == wantStripped)) then
            score = 100
        elseif type(mapId) == "number" and ws.mapId == mapId then
            score = 90
        elseif want ~= "" and (wZone == want or (wantStripped ~= "" and wZoneStripped == wantStripped)) then
            score = 80
        elseif aliases then
            for _, al in ipairs(aliases) do
                local alS = StripLeadingThe(al)
                if wName == al or wNameStripped == alS or wZone == al or wZoneStripped == alS then
                    score = 75
                    break
                elseif #al >= 5 and (wName:find(al, 1, true) or (wZone ~= "" and wZone:find(al, 1, true))) then
                    score = 68
                    break
                end
            end
        end
        if score < 0 and want ~= "" and #wantStripped >= 4 then
            if wName:find(wantStripped, 1, true) or (#wNameStripped >= 4 and wantStripped:find(wNameStripped, 1, true)) then
                score = 65
            elseif wZone ~= "" and (wZone:find(wantStripped, 1, true) or (#wZoneStripped >= 4 and wantStripped:find(wZoneStripped, 1, true))) then
                score = 50
            end
        end
        if score >= 0 then
            -- Always prefer an accessible waystone over an undiscovered/locked one
            if ws.accessible then score = score + 1000 end
            if ws.unlocked then score = score + 5 end
            if preferDungeon and (ws.kind == "dungeon" or ws.kind == "raid") then score = score + 10 end
            if score > bestScore then
                best, bestScore = ws, score
            end
        end
    end
    return best
end

function Ebonhold.TravelToWaystone(waystoneId)
    if InCombatLockdown and InCombatLockdown() then
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage((ns.standalone and "|cff73c7ffTrashed:|r " or ("|cff73c7ff" .. (ns.hostName or "TrashUI") .. ":|r ")) .. "Cannot travel via Waystone in combat.")
        end
        return false, "combat"
    end
    if not waystoneId or waystoneId == 0 then
        return false, "invalid"
    end
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" then return false, "unavailable" end
    if type(eh.Callboard) == "table" and type(eh.Callboard.Travel) == "function" then
        pcall(eh.Callboard.Travel, waystoneId)
        return true
    end
    local svc = type(eh.CheckpointService) == "table" and eh.CheckpointService or nil
    if svc then
        local fn = svc.TeleportToCheckpoint or svc.Travel or svc.Teleport
        if type(fn) == "function" then
            pcall(fn, waystoneId)
            return true
        end
    end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage((ns.standalone and "|cff73c7ffTrashed:|r " or ("|cff73c7ff" .. (ns.hostName or "TrashUI") .. ":|r ")) .. "Waystone travel service is unavailable.")
    end
    return false, "unavailable"
end

-- Stage 7: Account Progression Bar helpers (Prestige, Well, Torment) ---------
local WELL_MILESTONES_FALLBACK = { 1000000, 2000000, 25000000, 100000000, 215000000 }

function Ebonhold.GetPrestigeProgress()
    local eh = _G.ProjectEbonhold
    local ps = type(eh) == "table" and type(eh.PrestigeService) == "table" and eh.PrestigeService or nil
    if not ps then return { state = "unavailable" } end
    local okK, known = pcall(ps.IsGateProgressKnown)
    local okT, threshold = pcall(ps.GetGateThreshold)
    threshold = (okT and type(threshold) == "number") and threshold or 0
    if not okK or known ~= true then
        return { state = "pending", gateThreshold = threshold }
    end
    local _, progress = pcall(ps.GetGateProgress)
    local _, pShards, pEssence = pcall(ps.GetPendingEssence)
    local _, rate = pcall(ps.GetShardsPerEssence)
    local _, consumed = pcall(ps.GetShardsConsumed)
    local _, missing = pcall(ps.GetMissingShards)
    progress = type(progress) == "number" and progress or 0
    pShards = type(pShards) == "number" and pShards or 0
    pEssence = type(pEssence) == "number" and pEssence or 0
    rate = type(rate) == "number" and rate or 0
    consumed = type(consumed) == "number" and consumed or pShards
    missing = type(missing) == "number" and missing or (rate > 0 and math.max(0, rate - pShards) or 0)
    local retainedExcess = math.max(0, pShards - consumed)
    local roundingRem = (rate > 0 and consumed > 0) and (consumed % rate) or 0
    return {
        state = "confirmed",
        progress = progress,
        threshold = threshold,
        gateMet = threshold > 0 and progress >= threshold,
        shortfall = math.max(0, threshold - progress),
        pendingShards = pShards,
        pendingEssence = pEssence,
        shardsPerEssence = rate,
        shardsConsumed = consumed,
        retainedExcessShards = retainedExcess,
        roundingRemainder = roundingRem,
        missingShards = missing,
    }
end

function Ebonhold.GetWellProgress()
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" then return { state = "unavailable" } end
    local milestones = (type(eh.Constants) == "table" and type(eh.Constants.SOUL_ASHES_MILESTONES) == "table" and #eh.Constants.SOUL_ASHES_MILESTONES > 0 and eh.Constants.SOUL_ASHES_MILESTONES)
        or (type(eh.SoulAshesMilestones) == "table" and #eh.SoulAshesMilestones > 0 and eh.SoulAshesMilestones)
        or WELL_MILESTONES_FALLBACK
    local lifetime = nil
    if type(eh.PlayerRunService) == "table" and type(eh.PlayerRunService.GetCurrentData) == "function" then
        local ok, data = pcall(eh.PlayerRunService.GetCurrentData)
        if ok and type(data) == "table" then
            lifetime = data.lifetimeSoulPoints or data.totalSoulPoints or data.soulPointsLifetime
        end
    end
    if lifetime == nil and type(eh.totalLifetimeSoulAshes) == "number" then
        lifetime = eh.totalLifetimeSoulAshes
    end
    if type(lifetime) ~= "number" then
        return { state = "pending", milestones = milestones }
    end
    local earned, nextThresh, nextSlot = 0, nil, nil
    for i, m in ipairs(milestones) do
        if lifetime >= m then
            earned = earned + 1
        elseif not nextThresh then
            nextThresh = m
            nextSlot = i + 1
        end
    end
    return {
        state = "confirmed",
        lifetimeAshes = lifetime,
        earnedCount = earned,
        totalCount = #milestones,
        unlockedSlots = 1 + earned,
        isFull = earned >= #milestones,
        nextThreshold = nextThresh,
        nextSlot = nextSlot,
        shortfall = nextThresh and math.max(0, nextThresh - lifetime) or 0,
    }
end

function Ebonhold.GetNextTormentProgress()
    local eh = _G.ProjectEbonhold
    local hm = type(eh) == "table" and type(eh.HardmodeService) == "table" and eh.HardmodeService or nil
    if not hm then return { state = "unavailable" } end
    local okK, known = pcall(hm.IsCommittedSoulAshesKnown)
    if not okK or known ~= true then return { state = "pending" } end
    local _, committed = pcall(hm.GetCommittedSoulAshes)
    committed = type(committed) == "number" and committed or 0
    for tier = 2, 11 do
        local _, ashReq = pcall(hm.GetSoulAshRequirement, tier)
        ashReq = type(ashReq) == "number" and ashReq or 0
        if ashReq > 0 and committed < ashReq then
            return {
                state = "confirmed",
                torment = tier - 1,
                label = Ebonhold.FormatTorment(tier - 1),
                committed = committed,
                required = ashReq,
                shortfall = ashReq - committed,
                allUnlocked = false,
            }
        end
    end
    return { state = "confirmed", committed = committed, allUnlocked = true }
end

-- Public API -----------------------------------------------------------------
function Ebonhold.GetSnapshot(forceRefresh)
    if forceRefresh or not lastSnap then
        lastSnap = Ebonhold.ReadSnapshot()
    end
    return lastSnap
end

function Ebonhold.Refresh(reason, forceTopics)
    if not enabled then return lastSnap end
    EnsureAdditiveListeners()
    local prev = lastSnap
    local cur = Ebonhold.ReadSnapshot()
    lastSnap = cur
    local changed = ComputeChangedTopics(prev, cur, forceTopics)
    if next(changed) ~= nil or reason == "enable" then
        for i = 1, #subscriberOrder do
            local sub = subscribers[subscriberOrder[i]]
            if sub and (reason == "enable" or WantsTopics(sub.topics, changed)) then
                sub.fn(cur, changed, reason or "refresh", prev)
            end
        end
    end
    SyncTicker(cur)
    return cur
end

function Ebonhold.IsEnabled()
    return enabled
end

function Ebonhold.SetEnabled(on)
    local want = on and true or false
    if not want then
        enabled = false
        lastSnap = nil
        activeViews = {}
        if tickerFrame then tickerFrame:SetScript("OnUpdate", nil) end
        tickElapsed = 0
        return
    end
    local wasEnabled = enabled
    enabled = true
    EnsureEvents()
    EnsureAdditiveListeners()
    Ebonhold.EnsureLootCardsWatcher()
    if not wasEnabled then
        lastSnap = nil
        Ebonhold.Refresh("enable")
    else
        Ebonhold.Refresh("apply")
    end
end

-- Eagerly listen for login-time passive AAM0x9 packets (e.g. SEND_LOADOUTS).
if type(CreateFrame) == "function" then
    Ebonhold.EnsureLootCardsWatcher()
end
