-- Headless LuaJIT / Lua 5.1 test suite for Resource Gains (Meter, Recorder, Settings, Profiles, API).
-- Run from repo root: luajit tests/resource_test.lua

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

local nowClock = 5000.0
local nowEpoch = 1798849000
local playerGUID = "0x0000000000000101"
local allyGUID   = "0x0000000000000202"
local ally2GUID  = "0x0000000000000203"
local petGUID    = "0xF140000000000303"
local totemGUID  = "0xF1300028D3000001"
local bossGUID   = "0xF130003E9C000001" -- Patchwerk (16028)

_G.GetLocale = function() return "enUS" end
_G.GetBuildInfo = function() return "3.3.5", "12340", "Jun 24 2010", 30300 end
_G.GetTime = function() return nowClock end
_G.time = function() return nowEpoch end
_G.date = os.date
_G.UnitGUID = function(u)
    if u == "player" then return playerGUID end
    if u == "pet" then return petGUID end
    return nil
end
_G.UnitName = function(u)
    if u == "player" then return "Trash" end
    if u == "pet" then return "Wolf" end
    return nil
end
_G.UnitClass = function() return "Shaman", "SHAMAN" end
_G.UnitLevel = function() return 80 end
_G.UnitClassification = function() return "worldboss" end
_G.GetRealmName = function() return "Ebonhold" end
_G.GetNumPartyMembers = function() return 1 end
_G.GetNumRaidMembers = function() return 0 end
_G.GetInstanceInfo = function() return "Naxxramas", "raid", 1, "10 Player", 10 end
_G.IsInInstance = function() return true, "raid" end
_G.GetRealZoneText = function() return "Naxxramas" end
_G.GetZoneText = function() return "Naxxramas" end
_G.GetAddOnMetadata = function() return "1.5.0" end
_G.UnitAttackSpeed = function() return 2.6, 2.6 end
_G.InCombatLockdown = function() return false end
_G.GetPlayerInfoByGUID = function(g)
    if g == allyGUID then return "Priest", "PRIEST", "Human", "Human", 2, "Priestbro", "" end
    if g == ally2GUID then return "Paladin", "PALADIN", "Human", "Human", 2, "Palabro", "" end
    return nil
end
_G.CreateFrame = function()
    return {
        RegisterEvent = function() end,
        UnregisterEvent = function() end,
        UnregisterAllEvents = function() end,
        SetScript = function() end,
        Hide = function() end,
        Show = function() end,
    }
end

local SPELLS = {
    [63375] = "Improved Stormstrike",
    [57669] = "Replenishment",
    [29131] = "Bloodrage",
    [14181] = "Relentless Strikes Effect",
    [50422] = "Scent of Blood",
    [34953] = "Go for the Throat",
    [54131] = "Bloodthirsty",
    [11016] = "Soul Bite",
    [16191] = "Mana Tide",
}
_G.GetSpellInfo = function(id)
    if SPELLS[id] then return SPELLS[id], "", "Interface\\Icons\\INV_Misc_QuestionMark" end
    return nil
end

_G.ProjectEbonhold = {
    Journal = { INSTANCES = {} },
    PerkDatabase = {},
    AffixDatabase = { families = {}, bySpell = {} },
    PerkService = { GetGrantedPerks = function() return {} end, GetLockedPerks = function() return {} end },
    HardmodeService = { IsDifficultyKnown = function() return false end },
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
loadAddonFile("Profiles.lua")
loadAddonFile("API.lua")

ns.Trashed.Refresh = function() end
ns.Trashed.Dirty = function() end
ns.Trashed.Apply = function() end
ns.RefreshTrashedOptions = function() end
ns.db = { ebonholdCfg = { meterEnabled = true, meterTimelineDetails = true } }
ns.FillSettings(ns.db.ebonholdCfg, ns.TrashedSettings.groups)
ns.AutoCombatLog.SetConfig(ns.db.ebonholdCfg, true)

local Meter = ns.Trashed
local Settings = ns.TrashedSettings
local Profiles = ns.TrashedProfiles
local API = _G.TrashedAPI

-- 1. Settings menu[17], meterDefaultView == 17 ("Death logs") migration -> 18, and Profiles.Load preservation
assertEq(#Settings.menu, 17, "17 metrics in menu")
assertEq(Settings.menu[17].key, "meterShowResources", "menu[17] is meterShowResources")
assertEq(Settings.DefaultView({ meterDefaultView = 18 }), 18, "Death logs view value is 18")
assertEq(Settings.secondViews[13], "Resources", "secondViews[13] is Resources")

local oldUserCfg = { meterDefaultView = 17 }
Settings.MigrateDefaults(oldUserCfg)
assertEq(oldUserCfg.meterDefaultView, 18, "existing Death logs default (17) migrates to 18")

local newUserCfg = { meterShowResources = true, meterDefaultView = 17 }
Settings.MigrateDefaults(newUserCfg)
assertEq(newUserCfg.meterDefaultView, 17, "new user choosing Resources (17) is NOT migrated")

-- Pre-1.4.2 saved profile omitting meterShowResources must NOT clobber explicit false on Profiles.Load
ns.db.ebonholdCfg.meterShowResources = false
local pStore = ns.GetAccountStore("trashedProfiles", true)
pStore.Legacy = { meterWidth = 360 }
local loadedOk = Profiles.Load("Legacy")
assertEq(loadedOk, true, "Profiles.Load legacy profile succeeds")
assertEq(ns.db.ebonholdCfg.meterWidth, 360, "legacy profile width applied")
assertEq(ns.db.ebonholdCfg.meterShowResources, false, "Profiles.Load preserves explicit meterShowResources = false")
-- Whereas ApplyPreset("Original") still resets defaults cleanly
Profiles.ApplyPreset("Original")
assertEq(ns.db.ebonholdCfg.meterShowResources, true, "ApplyPreset Original resets meterShowResources to default true")

-- 2. POWER_TYPES excludes Happiness (4) and includes combat power types 0,1,2,3,5,6
assert(Meter.POWER_TYPES[0] ~= nil, "Mana present")
assert(Meter.POWER_TYPES[1] ~= nil, "Rage present")
assert(Meter.POWER_TYPES[2] ~= nil, "Focus present")
assert(Meter.POWER_TYPES[3] ~= nil, "Energy present")
assertEq(Meter.POWER_TYPES[4], nil, "Happiness excluded")
assert(Meter.POWER_TYPES[5] ~= nil, "Runes present")
assert(Meter.POWER_TYPES[6] ~= nil, "Runic Power present")

-- 3. Out-of-combat energize does NOT create a pull or record resources
local rec = {
    id = 50,
    kind = "raid",
    zone = "Naxxramas",
    mapId = 533,
    build = { name = "Trash", classToken = "SHAMAN", level = 80, echoes = { list = {} } },
}
local sessionStart = nowClock
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 900, 0, sessionStart)
assertEq(API.IsRecording(), false, "out-of-combat energize does not start pull")
assertEq(rec.meter, nil, "out-of-combat energize creates no meter run")

-- 4. Active boss pull: self Mana, ally Replenishment + multi-caster -> "Multiple", Rage, RP, Leech, pet Focus ignored
Meter.Enter(nowClock)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 49238, "Lightning Bolt", 2000, 0, false, false, 8, sessionStart)
-- Summon pet + ally totem
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_SUMMON", playerGUID, "Trash", 0x511, petGUID, "Wolf", 0x1111, 51533, "Feral Spirit", 0, 0, false, false, 8, sessionStart)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_SUMMON", allyGUID, "Priestbro", 0x512, totemGUID, "Mana Tide Totem", 0x2112, 16190, "Mana Tide Totem", 0, 0, false, false, 8, sessionStart)

nowClock = nowClock + 2.0
-- Self Mana energize (Improved Stormstrike: 800, then 1200)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 800, 0, sessionStart)
nowClock = nowClock + 2.0
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 1200, 0, sessionStart)
-- Two different allies granting Replenishment -> sp.from becomes "Multiple", and run.sources populated for both
Meter.Resource(rec, nowClock, playerGUID, "SPELL_PERIODIC_ENERGIZE", allyGUID, "Priestbro", 0x512, playerGUID, "Trash", 0x511, 57669, "Replenishment", 300, 0, sessionStart)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_PERIODIC_ENERGIZE", ally2GUID, "Palabro", 0x512, playerGUID, "Trash", 0x511, 57669, "Replenishment", 200, 0, sessionStart)
-- Totem owned by allyGUID granting Mana Tide -> collapses caster to Priestbro
Meter.Resource(rec, nowClock, playerGUID, "SPELL_PERIODIC_ENERGIZE", totemGUID, "Mana Tide Totem", 0x2112, playerGUID, "Trash", 0x511, 16191, "Mana Tide", 400, 0, sessionStart)
-- Ally gaining their own Energy (recorded in meter group resources, excluded from player API & timeline)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", allyGUID, "Priestbro", 0x512, allyGUID, "Priestbro", 0x512, 14181, "Relentless Strikes Effect", 25, 3, sessionStart)
-- Multi-resource on player: Rage (25) + Runic Power (10)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_PERIODIC_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 29131, "Bloodrage", 25, 1, sessionStart)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 50422, "Scent of Blood", 10, 6, sessionStart)
-- Pet Focus (powerType 2) & Pet Happiness (powerType 4): players-only filter excludes pets cleanly
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, petGUID, "Wolf", 0x1111, 34953, "Go for the Throat", 50, 2, sessionStart)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_PERIODIC_ENERGIZE", petGUID, "Wolf", 0x1111, petGUID, "Wolf", 0x1111, 54131, "Bloodthirsty", 21, 4, sessionStart)
-- Unowned raid guardian gaining Focus: must NOT burn petCount or actors cap
local unownedPet = "0xF130009999000001"
local petCountBefore = rec.meter.petCount or 0
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", unownedPet, "Guardian", 0x2114, unownedPet, "Guardian", 0x2114, 34953, "Go for the Throat", 50, 2, sessionStart)
assertEq(rec.meter.petCount or 0, petCountBefore, "unowned guardian resource gain does not increment petCount")
-- Leech cast by player on boss: player (srcGUID) gains 300 Mana
Meter.Resource(rec, nowClock, playerGUID, "SPELL_LEECH", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 11016, "Soul Bite", 300, 0, sessionStart)
-- Hostile mob gaining Mana: ignored!
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", bossGUID, "Patchwerk", 0x10a48, bossGUID, "Patchwerk", 0x10a48, 57669, "Replenishment", 9999, 0, sessionStart)
-- Invalid values (0, negative, NaN): ignored!
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 0, 0, sessionStart)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", -50, 0, sessionStart)
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 0/0, 0, sessionStart)

-- Mid-pull API.GetCurrentPull() check + sessionStart == nil fallback check
local live = API.GetCurrentPull()
assert(live ~= nil and live.resources ~= nil, "GetCurrentPull exposes live resources")
assertEq(live.resources.byPower[0].total, 3200, "live Mana total 3200")
Meter.Resource(rec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 100, 0, nil)

nowClock = nowClock + 6.0 -- total 10s pull
Meter.ClosePull(nowClock)

-- Verify meter run & pull resource tables
local m = rec.meter
assert(m ~= nil and m.resources ~= nil, "run.resources populated")
assertEq(m.resources.byPower[2], nil, "Pet Focus excluded (player-only)")
assertEq(m.resources.byPower[4], nil, "Happiness excluded")
assertEq(m.resources.byPower[0], 3300, "Total Mana: 800 + 1200 + 300 + 200 + 400 + 300 + 100 = 3300")
assertEq(m.resources.byPower[1], 25, "Total Rage: 25")
assertEq(m.resources.byPower[3], 25, "Ally Energy recorded in meter group resources")
assertEq(m.resources.byPower[6], 10, "Total Runic Power: 10")
assert(m.sources[allyGUID] ~= nil and m.sources[allyGUID].name == "Priestbro", "unrostered ally1 populated in run.sources")
assert(m.sources[ally2GUID] ~= nil and m.sources[ally2GUID].name == "Palabro", "unrostered ally2 populated in run.sources")

-- Verify Timeline channel #5 bins & trace entries match player total 1-to-1!
assert(m.timeline ~= nil and #m.timeline >= 1, "timeline bins created")
local tlResSum = 0
for i = 1, #m.timeline do
    assert(m.timeline[i].slot >= 0, "no negative bin slot on sessionStart == nil fallback")
    local br = m.timeline[i].resources
    if br then tlResSum = tlResSum + (br[2] or 0) end
end
assertEq(tlResSum, 3335, "Timeline resources channel matches player total 3335 exactly (1-to-1)")

local traceResCount, foundPeriodicMana = 0, false
for i = 1, #m.trace do
    local e = m.trace[i]
    if e and e.field == "resources" then
        traceResCount = traceResCount + 1
        assert(e.t >= 0, "no negative trace timestamp on sessionStart == nil fallback")
        assertEq(e.target, nil, "slim trace entry omits redundant e.target string")
        if e.id == 57669 and e.power == 0 and e.tick == true and e.raw == 300 then
            foundPeriodicMana = true
        end
    end
end
assertEq(traceResCount, 9, "9 player resource trace events recorded")
assertEq(foundPeriodicMana, true, "periodic Replenishment trace has e.power=0 and e.tick=true")

-- Verify TrashedAPI pull.resources & DeepCopy immutability
local p1 = API.GetLastPull()
assert(p1 ~= nil and p1.resources ~= nil, "API pull.resources populated")
assertEq(p1.resources.total, 3335, "player API total matches Timeline 3335 exactly")
assertEq(p1.resources.byPower[0].name, "Mana", "byPower[0].name")
assertEq(p1.resources.byPower[0].total, 3300, "byPower[0].total")
assertNear(p1.resources.byPower[0].perSec, 330.0, 0.1, "byPower[0].perSec")
assertEq(p1.resources.byPower[0].spells[63375].total, 2100, "Improved Stormstrike total")
assertEq(p1.resources.byPower[0].spells[63375].ticks, 3, "Improved Stormstrike ticks")
assertEq(p1.resources.byPower[0].spells[63375].maxGain, 1200, "Improved Stormstrike maxGain")
assertEq(p1.resources.byPower[0].spells[63375].from, nil, "self-cast spell keeps from == nil")
assertEq(p1.resources.byPower[0].spells[57669].from, "Multiple", "two allies on Replenishment -> from == Multiple")
assertEq(p1.resources.byPower[0].spells[16191].from, "Priestbro", "totem collapses caster to owner Priestbro")
assertEq(p1.resources.byPower[0].spells[11016].total, 300, "Soul Bite leech credited to player")
assertEq(p1.resources.byPower[1].total, 25, "Rage separated in byPower[1]")
assertEq(p1.resources.byPower[2], nil, "Pet Focus excluded from player API summary")
assertEq(p1.resources.byPower[3], nil, "Ally Energy excluded from player API summary")
assertEq(p1.resources.byPower[6].total, 10, "Runic Power separated in byPower[6]")

-- DeepCopy mutation isolation
p1.resources.total = -999
p1.resources.byPower[0].spells[63375].total = -999
local p1Again = API.GetLastPull()
assertEq(p1Again.resources.total, 3335, "DeepCopy isolates resources.total")
assertEq(p1Again.resources.byPower[0].spells[63375].total, 2100, "DeepCopy isolates nested spell total")

-- Verify pull with zero resource gains has resources == nil, and session aggregates across pulls
nowClock = nowClock + 5.0
Meter.Enter(nowClock)
Meter.Event(rec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 49238, "Lightning Bolt", 1000, 0, false, false, 8, sessionStart)
nowClock = nowClock + 5.0
Meter.ClosePull(nowClock)
local p2 = API.GetLastPull()
assertEq(p2.resources, nil, "pull without resource gains keeps resources == nil")

rec.endedAtEpoch = nowEpoch + 30
rec.finalized = true
ns.OnApiSessionEnded(rec)
local s1 = API.GetLastSession()
assert(s1 ~= nil and s1.resources ~= nil, "session.resources aggregated cleanly")
assertEq(s1.resources.total, 3335, "session.resources.total == 3335")

-- 5. 40-actor cap reserves player slot #41 so player is NEVER dropped
local capRec = {
    id = 51, kind = "raid", zone = "Naxxramas", mapId = 533,
    build = { name = "Trash", classToken = "SHAMAN", level = 80, echoes = { list = {} } },
}
Meter.ResetLive(nowClock)
Meter.Enter(nowClock)
Meter.Event(capRec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Trash", 0x511, bossGUID, "Patchwerk", 0x10a48, 49238, "Lightning Bolt", 500, 0, false, false, 8, nowClock)
for i = 1, 42 do
    local ag = string.format("0x000000000000%04X", 0x1000 + i)
    Meter.Resource(capRec, nowClock, playerGUID, "SPELL_ENERGIZE", ag, "Ally" .. i, 0x514, ag, "Ally" .. i, 0x514, 57669, "Replenishment", 100, 0, nowClock)
end
Meter.Resource(capRec, nowClock, playerGUID, "SPELL_ENERGIZE", playerGUID, "Trash", 0x511, playerGUID, "Trash", 0x511, 63375, "Improved Stormstrike", 777, 0, nowClock)
assert(capRec.meter.resources.actors[playerGUID] ~= nil, "player reserved even when 40 allies already logged")
assertEq(capRec.meter.resources.actors[playerGUID].total, 777, "reserved player Mana recorded accurately")
Meter.ClosePull(nowClock + 2)

print("Trashed Resource Gains tests: ALL PASSED")
