-- LuaJIT headless unit tests for _G.TrashedAPI v1.
-- Run from repo root: luajit tests/api_test.lua

local nowClock = 1000.0
local nowEpoch = 1798769000
local groupMembers = 0
local raidMembers = 0

-- Minimal WoW 3.3.5a environment stubs
_G.GetBuildInfo = function() return "3.3.5", "12340", "Jun 24 2010", 30300 end
_G.GetAddOnMetadata = function(_, key) return key == "Version" and "1.5.0" or nil end
_G.GetLocale = function() return "enUS" end
_G.GetTime = function() return nowClock end
_G.time = function() return nowEpoch end
_G.date = os.date
_G.UnitName = function(u)
    if u == "player" then return "Trash" end
    if u == "party1" then return "Ally" end
    return nil
end
_G.UnitClass = function(u)
    if u == "player" then return "Shaman", "SHAMAN" end
    if u == "party1" then return "Warrior", "WARRIOR" end
    return nil, nil
end
_G.UnitGUID = function(u)
    if u == "player" then return "0x0000000000000001" end
    if u == "party1" then return "0x0000000000000002" end
    return nil
end
_G.UnitLevel = function() return 80 end
_G.GetRealmName = function() return "Ebonhold" end
_G.GetRealZoneText = function() return "Naxxramas" end
_G.GetZoneText = function() return "Naxxramas" end
_G.GetSubZoneText = function() return "The Construct Quarter" end
_G.IsInInstance = function() return true, "raid" end
_G.GetInstanceInfo = function() return "Naxxramas", "raid", 1, "10 Player", 10, false, 0 end
_G.GetNumPartyMembers = function() return groupMembers end
_G.GetNumRaidMembers = function() return raidMembers end
_G.UnitExists = function(u) return u == "player" or (groupMembers > 0 and u == "party1") end
_G.UnitIsDeadOrGhost = function() return false end
_G.UnitAffectingCombat = function() return false end
_G.UnitHealth = function() return 25000 end
_G.UnitHealthMax = function() return 25000 end
_G.GetSpellInfo = function(id)
    local names = {
        [49238] = "Lightning Bolt",
        [1063079] = "Stormfang",
        [200608] = "Edict of the Four",
        [58734] = "Fire Nova",
        [155000] = "Ember Affix",
    }
    return names[id]
end
_G.LoggingCombat = function() return false end
_G.SlashCmdList = {}
_G.CreateFrame = function()
    local f = { scripts = {}, events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:UnregisterAllEvents() self.events = {} end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:GetScript(k) return self.scripts[k] end
    function f:Show() end
    function f:Hide() end
    function f:IsShown() return false end
    return f
end

-- Mock Ebonhold PerkService & HardmodeService
_G.ProjectEbonhold = {
    PerkService = {
        GetGrantedPerks = function()
            return {
                { spellId = 1063079, name = "Stormfang", stack = 2, quality = 3 },
                { spellId = 200608, name = "Edict of the Four", stack = 3, quality = 4 },
            }
        end,
        GetLockedPerks = function() return {} end,
    },
    HardmodeService = {
        IsDifficultyKnown = function() return true end,
        GetEffectiveDifficulty = function() return 5 end, -- Torment 4 (eff - 1)
    },
}

local ns = {}
local function loadAddonFile(rel)
    local chunk, err = loadfile("Trashed/" .. rel)
    assert(chunk, "failed to load " .. rel .. ": " .. tostring(err))
    chunk("Trashed", ns)
end

loadAddonFile("Shared.lua")
loadAddonFile("Locale.lua")
loadAddonFile("Locales/frFR.lua")
loadAddonFile("Ebonhold.lua")
loadAddonFile("Settings.lua")
loadAddonFile("Bosses.lua")
loadAddonFile("Meter.lua")
loadAddonFile("Recorder.lua")
loadAddonFile("API.lua")

-- Stub UI refresh hooks normally provided by UI.lua
ns.Trashed.Refresh = function() end
ns.Trashed.Dirty = function() end
ns.db = { ebonholdCfg = { meterEnabled = true } }
ns.AutoCombatLog.SetConfig(ns.db.ebonholdCfg, true)

local api = _G.TrashedAPI
assert(type(api) == "table", "expected _G.TrashedAPI table")

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "assertion failed", tostring(expected), tostring(actual)), 2)
    end
end

local function assertNear(actual, expected, eps, msg)
    if type(actual) ~= "number" or math.abs(actual - expected) > (eps or 1e-3) then
        error(string.format("%s: expected ~%s, got %s", msg or "assertion failed", tostring(expected), tostring(actual)), 2)
    end
end

-- 1. Version, recording state, and ClassifySpell
local major, addonVer = api.GetVersion()
assertEq(major, 1, "apiVersion")
assertEq(addonVer, "1.5.0", "addonVersion")
assertEq(api.IsRecording(), false, "IsRecording idle")

local kind, trigger, isPeriodic, triggerSpellId = api.ClassifySpell(1063079, "Stormfang")
assertEq(kind, "Echo", "ClassifySpell Echo kind")
assertEq(trigger, "Windfury Attack", "ClassifySpell Echo trigger")
assertEq(isPeriodic, false, "ClassifySpell Echo periodic")
assertEq(triggerSpellId, 25504, "ClassifySpell Echo triggerSpellId")

local owKind, owTrig, owPer, owTrigId = api.ClassifySpell(200422, "Plaies ouvertes")
assertEq(owKind, "Echo", "ClassifySpell Open Wounds child kind")
assertEq(owTrig, "Open Wounds", "ClassifySpell Open Wounds trigger fallback")
assertEq(owPer, false, "ClassifySpell Open Wounds periodic flag")
assertEq(owTrigId, 200421, "ClassifySpell Open Wounds triggerSpellId")

local dsKind, dsTrig, dsPer, dsTrigId = api.ClassifySpell(200673, "Double frappe")
assertEq(dsKind, "Echo", "ClassifySpell Double Strike child kind")
assertEq(dsTrig, "Double Strike", "ClassifySpell Double Strike trigger fallback")
assertEq(dsPer, false, "ClassifySpell Double Strike periodic flag")
assertEq(dsTrigId, 200672, "ClassifySpell Double Strike triggerSpellId")

local nKind, nTrig, nPer, nTrigId = api.ClassifySpell(49238, "Lightning Bolt")
assertEq(nKind, "Native", "ClassifySpell Native kind")
assertEq(nTrig, nil, "ClassifySpell Native trigger")
assertEq(nPer, false, "ClassifySpell Native periodic")
assertEq(nTrigId, nil, "ClassifySpell Native triggerSpellId")

-- 2. Callback registration validation & error isolation
local ok, err = api.RegisterCallback("", "PULL_ENDED", function() end)
assertEq(ok, false, "reject empty owner")
assert(type(err) == "string", "error message returned")

ok, err = api.RegisterCallback("Test", "BOGUS_EVENT", function() end)
assertEq(ok, false, "reject unknown event")

ok, err = api.RegisterCallback("Test", "PULL_ENDED", "not-a-fn")
assertEq(ok, false, "reject non-function")

local pullEvents = {}
local sessionEvents = {}
local resetCount = 0

-- Throwing callback (alphabetically first) must not block other consumers
assert(api.RegisterCallback("A_Broken", "PULL_ENDED", function()
    error("boom from consumer")
end))
-- Mutating callback must not corrupt payload seen by later consumers or GetLastPull()
assert(api.RegisterCallback("B_Mutator", "PULL_ENDED", function(p)
    p.player.dps = -999
    p.spells = nil
    if p.bossNpcIds then p.bossNpcIds[1] = -1 end
end))
assert(api.RegisterCallback("C_EbonBuilds", "PULL_ENDED", function(p)
    pullEvents[#pullEvents + 1] = p
end))
assert(api.RegisterCallback("C_EbonBuilds", "SESSION_ENDED", function(s)
    sessionEvents[#sessionEvents + 1] = s
end))
assert(api.RegisterCallback("C_EbonBuilds", "RESET", function()
    resetCount = resetCount + 1
end))

-- 3. Solo boss pull with Echo + Native + Pet + OverflowHealth
local Meter = ns.Trashed
local playerGUID = "0x0000000000000001"
local petGUID = "0xF140000000000099"
local bossGUID = "0xF130003E9C000001" -- Patchwerk (16028)
local rec = {
    id = 7,
    kind = "raid",
    zone = "Naxxramas",
    startedAtEpoch = nowEpoch - 100,
    build = {
        name = "Trash",
        classToken = "SHAMAN",
        level = 80,
        avgIlvl = 232.5,
        torment = 4,
        talents = { summary = "0/53/18" },
        echoes = {
            uniqueCount = 2,
            totalStacks = 5,
            list = {
                { spellId = 1063079, name = "Stormfang", stacks = 2 },
                { spellId = 200608, name = "Edict of the Four", stacks = 3 },
            },
        },
        stats = { masteryPct = 24.5, versatilityPct = 11.2 },
    },
    serverFacts = { runStart = { torment = 4 } },
}

-- Register session into AutoCombatLog history via active session hook workaround:
-- Build a live pull directly via Meter.Event
local sessionStart = 1000.0
nowClock = 1000.0
Meter.Enter(nowClock)
-- Native cast + damage (1000)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 49238, "Lightning Bolt", 1000, 0, false, false, 8, sessionStart)
Meter.Cast(rec, nowClock, playerGUID, playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 49238, "Lightning Bolt", sessionStart)
-- Summon pet + pet hit (500)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_SUMMON", playerGUID, "Trash", 0x511, petGUID, "Fire Elemental", 0x1111, 2894, "Fire Elemental Totem", 0, 0, false, false, 4, sessionStart)
nowClock = 1005.0
Meter.Event(rec, nowClock, 1000.0, playerGUID, "SPELL_DAMAGE", petGUID, "Fire Elemental", 0x1111, bossGUID, "Patchwerk", 0x10a48, 58734, "Fire Nova", 500, 0, false, false, 4, sessionStart)
-- Echo proc hit (2500, crit)
nowClock = 1010.0
Meter.Event(rec, nowClock, 1000.0, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 1063079, "Stormfang", 2500, 0, true, false, 8, sessionStart)
-- OverflowHealth real HP drop of 6000 (vs 4000 logged -> 2000 excess)
Meter.UnitHealth(1000.0, bossGUID, 10000, 10000, true)
Meter.UnitHealth(1010.0, bossGUID, 4000, 10000, true)

-- Mid-pull check: GetCurrentPull works, GetLastPull does NOT leak open pull
assertEq(api.IsRecording(), true, "IsRecording during pull")
local live = api.GetCurrentPull()
assert(live ~= nil, "GetCurrentPull returns active pull")
assertEq(live.player.damageEffective, 4000, "live damageEffective")
assertEq(api.GetLastPull(), nil, "GetLastPull nil while only open pull exists")

-- Close solo boss pull (duration = 10s)
Meter.ClosePull(nowClock)

assertEq(#pullEvents, 1, "PULL_ENDED fired once")
local p1 = pullEvents[1]
assertEq(p1.apiVersion, 1, "pull apiVersion")
assertEq(p1.kind, "pull", "pull kind")
assertEq(p1.isBoss, true, "Patchwerk isBoss")
assertEq(p1.isDummy, false, "Patchwerk not isDummy")
assertEq(p1.mapId, 533, "Naxxramas mapId")
assertEq(p1.bossNpcId, 16028, "Patchwerk bossNpcId")
assert(type(p1.bossNpcIds) == "table" and p1.bossNpcIds[1] == 16028, "Patchwerk bossNpcIds")
assertEq(p1.encounter, "patchwerk", "Patchwerk canonical encounter key")
assertEq(p1.groupSize, 1, "solo groupSize")
assertNear(p1.duration, 10.0, 0.01, "pull duration")
assertEq(p1.player.damageEffective, 4000, "solo player effective damage")
assertNear(p1.player.dps, 400.0, 0.1, "solo logged dps")
assertNear(p1.player.realDps, 600.0, 0.1, "solo OverflowHealth realDps")
assert(p1.realHp ~= nil, "realHp present")
assertEq(p1.realHp.scope, "solo", "realHp solo scope")
assertEq(p1.realHp.overflow, true, "realHp overflow flag")
assertEq(p1.realHp.dropped, 6000, "realHp dropped")
assertEq(p1.realHp.excess, 2000, "realHp excess")
assertNear(p1.byOrigin.Echo.effective, 2500, 0.1, "Echo effective")
assertNear(p1.byOrigin.Echo.share, 2500 / 4000, 1e-4, "Echo share")
assertEq(p1.spells[1063079].kind, "Echo", "Stormfang kind")
assertEq(p1.spells[1063079].trigger, "Windfury Attack", "Stormfang trigger")
assertEq(p1.spells[1063079].triggerSpellId, 25504, "Stormfang triggerSpellId")
assertEq(p1.spells[1063079].isPet, false, "Stormfang not pet")
assertEq(p1.spells[58734].isPet, true, "Fire Nova marked isPet")
assertEq(p1.spells[49238].casts, 1, "Lightning Bolt casts")

-- Immutability check against B_Mutator
local lastPull = api.GetLastPull()
assert(lastPull ~= nil and lastPull.spells ~= nil, "GetLastPull unaffected by consumer mutation")
assertNear(lastPull.player.dps, 400.0, 0.1, "GetLastPull dps intact")
assert(lastPull.bossNpcIds ~= nil and lastPull.bossNpcIds[1] == 16028, "GetLastPull bossNpcIds unaffected by mutation")

-- 4. Group pull: realHp.scope == "group", player.realDps == nil, ally damage excluded
groupMembers = 4
local allyGUID = "0x0000000000000002"
local mobGUID = "0xF130003E9D000002"
nowClock = 1020.0
Meter.Enter(nowClock)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, mobGUID, "Grobbulus", 0x10a48, 49238, "Lightning Bolt", 1000, 0, false, false, 8, sessionStart)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", allyGUID, "Ally", 0x512, mobGUID, "Grobbulus", 0x10a48, 47450, "Heroic Strike", 9000, 0, false, false, 1, sessionStart)
Meter.UnitHealth(1020.0, mobGUID, 20000, 20000, true)
nowClock = 1030.0
Meter.UnitHealth(1030.0, mobGUID, 10000, 20000, true)
Meter.ClosePull(nowClock)

assertEq(#pullEvents, 2, "group PULL_ENDED fired")
local p2 = pullEvents[2]
assertEq(p2.groupSize, 5, "5-man groupSize")
assertEq(p2.player.damageEffective, 1000, "ally damage excluded from player-only v1")
assertEq(p2.spells[47450], nil, "ally spell excluded from player spells")
assert(p2.realHp ~= nil and p2.realHp.scope == "group", "group realHp scope")
assertEq(p2.player.realDps, nil, "player.realDps nil in group pulls")
assertEq(p2.player.realActiveDps, nil, "player.realActiveDps nil in group pulls")
assertNear(p2.realHp.realDps, 1000.0, 0.1, "realHp.realDps still exposes total group real DPS")

-- 5. Training Dummy pull in open-world city sets isDummy = true, isBoss = false, mapId = nil
groupMembers = 0
local dummyRec = { id = 70, kind = "open_world", zone = "Hurlevent", startedAtEpoch = nowEpoch, build = rec.build }
local dummyGUID = "0xF1300079A8000001" -- NPC 31144
nowClock = 1040.0
Meter.Enter(nowClock)
Meter.Event(dummyRec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, dummyGUID, "Heroic Training Dummy", 0x10a48, 49238, "Lightning Bolt", 800, 0, false, false, 8, sessionStart)
nowClock = 1045.0
Meter.ClosePull(nowClock)

assertEq(#pullEvents, 3, "dummy PULL_ENDED fired")
assertEq(pullEvents[3].isDummy, true, "dummy flagged isDummy")
assertEq(pullEvents[3].isBoss, false, "dummy not flagged isBoss")
assertEq(pullEvents[3].mapId, nil, "open-world city dummy has nil mapId (Hurlevent != Stockade)")
assertEq(pullEvents[3].bossNpcId, nil, "dummy has nil bossNpcId")
assertEq(pullEvents[3].bossNpcIds, nil, "dummy has nil bossNpcIds")
assertEq(pullEvents[3].encounter, nil, "dummy has nil encounter")

-- 5b. Dungeon trash pull has mapId set, isBoss = false, bossNpcId/bossNpcIds/encounter = nil
local trashRec = { id = 71, kind = "dungeon", zone = "Halls of Stone", mapId = 599, startedAtEpoch = nowEpoch, build = rec.build }
local trashGUID = "0xF130006D00000001" -- non-boss trash mob
nowClock = 1050.0
Meter.Enter(nowClock)
Meter.Event(trashRec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, trashGUID, "Dark Rune Warrior", 0x10a48, 49238, "Lightning Bolt", 900, 0, false, false, 8, sessionStart)
nowClock = 1055.0
Meter.ClosePull(nowClock)

assertEq(#pullEvents, 4, "trash PULL_ENDED fired")
assertEq(pullEvents[4].isBoss, false, "trash not flagged isBoss")
assertEq(pullEvents[4].isDummy, false, "trash not flagged isDummy")
assertEq(pullEvents[4].mapId, 599, "dungeon trash pull preserves mapId")
assertEq(pullEvents[4].bossNpcId, nil, "trash pull has nil bossNpcId")
assertEq(pullEvents[4].bossNpcIds, nil, "trash pull has nil bossNpcIds")
assertEq(pullEvents[4].encounter, nil, "trash pull has nil encounter")

-- 6. SESSION_ENDED & build.echoes spellId map
rec.endedAtEpoch = nowEpoch
rec.finalized = true
ns.OnApiSessionEnded(rec)
assertEq(#sessionEvents, 1, "SESSION_ENDED fired")
local s1 = sessionEvents[1]
assertEq(s1.kind, "session", "session kind")
assertEq(s1.sessionId, 7, "sessionId")
assertEq(s1.mapId, 533, "session mapId")
assertEq(s1.bossNpcId, 16028, "session bossNpcId")
assert(type(s1.bossNpcIds) == "table" and s1.bossNpcIds[1] == 16028, "session bossNpcIds")
assertEq(s1.encounter, nil, "session encounter is nil (pulls only)")
assertEq(s1.pullCount, 2, "session pullCount")
assertEq(s1.torment, 4, "session torment")
assert(s1.build ~= nil, "session build present")
assertEq(s1.build.talentsSummary, "0/53/18", "build talentsSummary")
assertEq(s1.build.echoes[1063079], 2, "build.echoes[1063079]")
assertEq(s1.build.echoes[200608], 3, "build.echoes[200608]")
assertNear(s1.build.masteryPct, 24.5, 0.01, "build masteryPct")

local lastSess = api.GetLastSession()
assert(lastSess ~= nil and lastSess.sessionId == 7, "GetLastSession returns finalized session")

-- 6b. GetSessions(limit) via AutoCombatLog history
local hist = ns.AutoCombatLog.GetSessions()
hist[#hist + 1] = rec
local rec2 = {
    id = 8,
    kind = "party",
    zone = "Utgarde Keep",
    endedAtEpoch = nowEpoch + 60,
    finalized = true,
    build = rec.build,
    meter = rec.meter,
}
hist[#hist + 1] = rec2
local allSess = api.GetSessions()
assertEq(#allSess, 2, "GetSessions returns all recorded sessions")
assertEq(allSess[1].sessionId, 8, "GetSessions newest-first [1]")
assertEq(allSess[2].sessionId, 7, "GetSessions newest-first [2]")
local top1 = api.GetSessions(1)
assertEq(#top1, 1, "GetSessions(1) respects limit")
assertEq(top1[1].sessionId, 8, "GetSessions(1) returns newest")

-- 7. RESET & UnregisterCallback (single event vs all events)
Meter.ResetLive(nowClock)
assertEq(resetCount, 1, "RESET fired on ResetLive")

ns.AutoCombatLog.ClearSessions()
assertEq(resetCount, 2, "RESET fired on ClearSessions")
assertEq(api.GetLastPull(), nil, "GetLastPull cleared after ClearSessions")
assertEq(api.GetLastSession(), nil, "GetLastSession cleared after ClearSessions")

assert(api.UnregisterCallback("C_EbonBuilds", "PULL_ENDED"))
Meter.ResetLive(nowClock)
assertEq(resetCount, 3, "unregistering one event leaves RESET intact")

assert(api.UnregisterCallback("C_EbonBuilds"))
Meter.ResetLive(nowClock)
assertEq(resetCount, 3, "unregistered owner receives no further events")

print("TrashedAPI v1 tests: ALL PASSED")
