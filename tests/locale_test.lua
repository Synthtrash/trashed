-- Headless LuaJIT test suite for ID-first localization & frFR support.
-- Run from repo root: luajit tests/locale_test.lua

local function assertEq(actual, expected, msg)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", msg or "assertion failed", tostring(expected), tostring(actual)), 2)
    end
end

-- Mock a French (frFR) WoW 3.3.5a (build 12340) client environment.
local activeLocale = "frFR"
local nowClock = 2000.0
local nowEpoch = 1798845000
local playerGUID = "0x0000000000000042"

_G.GetLocale = function() return activeLocale end
_G.GetBuildInfo = function() return "3.3.5", "12340", "Jun 24 2010", 30300 end
_G.GetTime = function() return nowClock end
_G.time = function() return nowEpoch end
_G.date = os.date
_G.UnitGUID = function(u) return u == "player" and playerGUID or nil end
_G.UnitName = function(u) return u == "player" and "Chamanfr" or nil end
_G.UnitClass = function() return "Chaman", "SHAMAN" end
_G.UnitLevel = function() return 80 end
_G.UnitClassification = function() return "elite" end
_G.GetRealmName = function() return "Ebonhold" end
_G.GetNumPartyMembers = function() return 0 end
_G.GetNumRaidMembers = function() return 0 end
_G.GetInstanceInfo = function() return "Les salles de Pierre", "party", 2, "Héroïque", 5 end
_G.IsInInstance = function() return true, "party" end
_G.GetRealZoneText = function() return "Les salles de Pierre" end
_G.GetZoneText = function() return "Les salles de Pierre" end
_G.GetAddOnMetadata = function() return "1.5.0" end
_G.UnitAttackSpeed = function() return 2.6, 2.6 end
_G.InCombatLockdown = function() return false end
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

-- Mock French WoW 3.3.5a GlobalStrings
_G.UNKNOWN = "Inconnu"
_G.UNKNOWNOBJECT = "Entité inconnue"
_G.RANK = "Rang"
_G.SPELL_TIME_REMAINING_SEC = "%d |4seconde:secondes; restantes"
_G.SPELL_CAST_TIME_INSTANT = "Incantation immédiate"
_G.SPELL_PASSIVE = "Passif"
_G.MELEE_RANGE = "Allonge"
_G.ITEM_SPELL_TRIGGER_ONEQUIP = "Équipé :"
_G.ITEM_SPELL_TRIGGER_ONUSE = "Utiliser :"
_G.DURABILITY_TEMPLATE = "Durabilité %d / %d"

-- Mock French GetSpellInfo(id)
local FR_SPELLS = {
    [17]      = "Mot de pouvoir : Bouclier",
    [48066]   = "Mot de pouvoir : Bouclier",
    [32182]   = "Héroïsme",
    [2825]    = "Furie sanguinaire",
    [30823]   = "Rage du chaman",
    [51533]   = "Esprit farouche",
    [54758]   = "Accélération hyper-vitesse",
    [49233]   = "Horion de flammes",
    [8050]    = "Horion de flammes",
    [49238]   = "Éclair",
    [17364]   = "Frappe-tempête",
    [60103]   = "Fouet de lave",
    [58804]   = "Arme Furie-des-vents",
    [58790]   = "Arme Langue de feu",
    [25504]   = "Attaque Furie-des-vents",
    [10444]   = "Attaque Langue de feu",
    [101781]  = "Sortie d'urgence",
    [200421]  = "Plaies ouvertes",
    [200422]  = "Plaies ouvertes",
    [200672]  = "Double frappe",
    [200673]  = "Double frappe",
    [299998]  = "Écho français dynamique",
    [299999]  = "Écho français dynamique",
}
_G.GetSpellInfo = function(id)
    local name = FR_SPELLS[id]
    if name then return name, "", "Interface\\Icons\\INV_Misc_QuestionMark" end
    return nil
end

-- Mock English-only ProjectEbonhold.Journal + PerkDatabase (matches live server behavior)
_G.ProjectEbonhold = {
    Journal = {
        INSTANCES = {
            {
                name = "Gundrak",
                map = 604,
                isRaid = false,
                bosses = {
                    { name = "Slad'ran" },
                    { name = "Drakkari Colossus" },
                    { name = "Moorabi" },
                    { name = "Eck the Ferocious" },
                    { name = "Gal'darah" },
                },
            },
            {
                name = "Halls of Stone",
                map = 599,
                isRaid = false,
                bosses = {
                    { name = "Krystallus" },
                    { name = "Maiden of Grief" },
                    { name = "Tribunal of Ages" },
                    { name = "Sjonnir The Ironshaper" },
                },
            },
            {
                name = "Utgarde Keep",
                map = 574,
                isRaid = false,
                bosses = {
                    { name = "Prince Keleseth" },
                    { name = "Skarvald & Dalronn" },
                    { name = "Ingvar the Plunderer" },
                },
            },
        },
    },
    PerkDatabase = {
        [200421] = { comment = "Open Wounds - Common" },
        [200672] = { comment = "Double Strike - Rare" },
        [299998] = { comment = "Dynamic English Comment - Epic" },
    },
    AffixDatabase = { families = {}, bySpell = {} },
    PerkService = {
        GetGrantedPerks = function() return {} end,
        GetLockedPerks = function() return {} end,
    },
    HardmodeService = {
        IsDifficultyKnown = function() return true end,
        GetEffectiveDifficulty = function() return 3 end, -- Torment 2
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

ns.Trashed.Refresh = function() end
ns.Trashed.Dirty = function() end
ns.db = { ebonholdCfg = { meterEnabled = true } }
ns.AutoCombatLog.SetConfig(ns.db.ebonholdCfg, true)

local L = ns.Locale
local Bosses = ns.Bosses
local Meter = ns.Trashed
local API = _G.TrashedAPI

-- Helper: build 3.3.5a creature (0xF130) or vehicle (0xF150) GUID for an NPC entry ID
local function npcGuid(npcId, vehicle)
    return string.format("0x%s%06X000001", vehicle and "F150" or "F130", npcId)
end

-- 1. GUID NPC ID extraction (Creature 0xF130, Vehicle 0xF150, Player rejected)
assertEq(L.NpcId(npcGuid(29307, false)), 29307, "0xF130 creature NPC ID")
assertEq(L.NpcId(npcGuid(36476, true)), 36476, "0xF150 vehicle NPC ID (Ick)")
assertEq(L.NpcId("0x0000000000000372"), nil, "player GUID returns nil")
assertEq(L.NpcId("0xF140001234000001"), nil, "pet GUID returns nil")

-- 2. Map ID resolution on frFR (Halls of Stone, Gundrak, Pit of Saron, Trials, ICC)
assertEq(L.ResolveMapId("Les salles de Pierre"), 599, "frFR Halls of Stone -> 599")
assertEq(L.ResolveMapId("Gundrak"), 604, "frFR Gundrak -> 604")
assertEq(L.ResolveMapId("La fosse de Saron"), 658, "frFR Pit of Saron -> 658")
assertEq(L.ResolveMapId("L'épreuve du champion"), 650, "frFR ToC 5m -> 650")
assertEq(L.ResolveMapId("L'épreuve du croisé"), 649, "frFR ToC raid -> 649")
assertEq(L.ResolveMapId("Citadelle de la Couronne de glace"), 631, "frFR ICC -> 631")
assertEq(L.ResolveMapId("L'Œil de l'éternité"), 616, "frFR Eye of Eternity (OE ligature) -> 616")
assertEq(L.IsTrialMap(nil, "L'épreuve du champion"), true, "frFR Trial of the Champion detected")
assertEq(L.IsTrialMap(nil, "L'épreuve du croisé"), true, "frFR Trial of the Crusader detected")

-- Journal lookup by French zone name finds English Journal entry via Map ID
local hosInst = Bosses.FindJournalInstance("Les salles de Pierre", false)
assert(hosInst ~= nil and hosInst.map == 599 and hosInst.name == "Halls of Stone", "FindJournalInstance matches Halls of Stone via mapId 599")

-- 3. Gundrak (frFR): ALL bosses recognized (incl. Colosse drakkari & Eck le Féroce), zero poisoning
local gundrakRec = { id = 10, kind = "dungeon", zone = "Gundrak", meter = nil }
local b1, d1, e1, id1 = Bosses.MeterBoss(gundrakRec, "Colosse drakkari", npcGuid(29307))
assertEq(d1, true, "Drakkari Colossus definite")
assertEq(id1, 29307, "Drakkari Colossus npcId")
assertEq(e1, "drakkari colossus", "Drakkari Colossus encKey")
assertEq(gundrakRec.mapId, 604, "Gundrak mapId backfilled")

local b2, d2, e2, id2 = Bosses.MeterBoss(gundrakRec, "Eck le Féroce", npcGuid(29932))
assertEq(b2, "Eck le Féroce", "Eck le Féroce keeps localized display name")
assertEq(d2, true, "Eck definite")
assertEq(id2, 29932, "Eck npcId")

-- 4. Halls of Stone (frFR): Krystallus, Damoiselle de peine, Sjonnir all recognized + Records recorded
local hosRec = {
    id = 11,
    kind = "dungeon",
    zone = "Les salles de Pierre",
    instanceDiff = 2,
    raidSize = 5,
    difficultyName = "Héroïque",
    build = { classToken = "SHAMAN", torment = 2, echoes = { list = {} } },
}
local sessionStart = nowClock
Meter.Enter(nowClock)

local maidenGuid = npcGuid(27975)
Meter.Event(hosRec, nowClock, nowClock, playerGUID, "SPELL_DAMAGE", playerGUID, "Chamanfr", 0x511, maidenGuid, "Damoiselle de peine", 0x10a48, 200422, "Plaies ouvertes", 5000, 0, false, false, 1, sessionStart)
nowClock = nowClock + 4.0
Meter.Event(hosRec, nowClock, nowClock - 4.0, playerGUID, "SPELL_DAMAGE", playerGUID, "Chamanfr", 0x511, maidenGuid, "Damoiselle de peine", 0x10a48, 200673, "Double frappe", 3000, 0, false, false, 1, sessionStart)
nowClock = nowClock + 1.0
Meter.Event(hosRec, nowClock, nowClock - 5.0, playerGUID, "SPELL_DAMAGE", playerGUID, "Chamanfr", 0x511, maidenGuid, "Damoiselle de peine", 0x10a48, 299999, "Écho français dynamique", 2000, 0, false, false, 1, sessionStart)
Meter.Event(hosRec, nowClock, nowClock - 5.0, playerGUID, "UNIT_DIED", "0x0000000000000000", nil, 0x80000000, maidenGuid, "Damoiselle de peine", 0x10a48, nil, nil, 0, 0, false, false, nil, sessionStart)

assertEq(hosRec.mapId, 599, "Halls of Stone mapId backfilled")
local pull = API.GetLastPull()
assert(pull ~= nil, "Halls of Stone pull finalized on Maiden kill")
assertEq(pull.isBoss, true, "Maiden of Grief isBoss == true on frFR")
assertEq(pull.mapId, 599, "API pull mapId == 599")
assertEq(pull.bossNpcId, 27975, "API pull bossNpcId == 27975")
assertEq(pull.encounter, "maiden of grief", "API pull canonical encounter")
-- Echo classification on frFR (Open Wounds 200422, Double Strike 200673, dynamic GetSpellInfo perk 299999)
assertEq(pull.spells[200422].kind, "Echo", "200422 Open Wounds classified as Echo on frFR")
assertEq(pull.spells[200422].triggerSpellId, 200421, "200422 triggerSpellId == 200421")
assertEq(pull.spells[200422].trigger, "Plaies ouvertes", "200422 localized trigger via GetSpellInfo")
assertEq(pull.spells[200673].kind, "Echo", "200673 Double Strike classified as Echo on frFR")
assertEq(pull.spells[200673].triggerSpellId, 200672, "200673 triggerSpellId == 200672")
assertEq(pull.spells[299999].kind, "Echo", "dynamic French PerkDatabase Echo classified as Echo (not Other)")
assertEq(pull.byOrigin.Other.effective, 0, "zero Echoes misclassified as Other on frFR")
assertEq(pull.byOrigin.Echo.effective, 10000, "all 3 Echo hits summed under byOrigin.Echo")

-- Verify boss & instance records were populated on frFR!
Meter.RecordInstanceBest(hosRec)
local records = ns.GetCharStore("meterRecords", false)
assert(records ~= nil, "meterRecords created on frFR")
local foundBossPB, foundInstPB = false, false
for _, recBest in pairs(records) do
    if recBest.scope == "boss" and recBest.npcId == 27975 and recBest.mapId == 599 then foundBossPB = true end
    if recBest.scope == "instance" and recBest.mapId == 599 then foundInstPB = true end
end
assertEq(foundBossPB, true, "Boss PB recorded with mapId & npcId on frFR")
assertEq(foundInstPB, true, "Instance PB recorded with mapId on frFR")

-- 5. Council multi-boss kill completion by numeric NPC ID on frFR
local ukRec = { id = 12, kind = "dungeon", zone = "Donjon d'Utgarde" }
local skName, skDef, skEnc, skId = Bosses.MeterBoss(ukRec, "Skarvald le Constructeur", npcGuid(24200))
assertEq(skDef, true, "Skarvald definite")
assertEq(skEnc, "skarvald & dalronn", "Skarvald encKey")
assertEq(skId, 24200, "Skarvald npcId")
assertEq(skName, "Skarvald et Dalronn", "frFR council display name")
assertEq(Bosses.MeterBossComplete(skName, { ["Skarvald le Constructeur"] = true, [24200] = true }, skEnc), false, "partial council kill is NOT complete")
assertEq(Bosses.MeterBossComplete(skName, { ["Skarvald le Constructeur"] = true, [24200] = true, ["Dalronn le Contrôleur"] = true, [24201] = true }, skEnc), true, "full council kill IS complete")

-- 6. Vehicle boss (Ick 0xF150 in Pit of Saron)
local posRec = { id = 13, kind = "dungeon", zone = "La fosse de Saron" }
local ickName, ickDef, ickEnc, ickId = Bosses.MeterBoss(posRec, "Ick", npcGuid(36476, true))
assertEq(ickDef, true, "Ick 0xF150 recognized")
assertEq(ickId, 36476, "Ick npcId 36476")
assertEq(posRec.mapId, 658, "Pit of Saron mapId 658")

-- 7. Major cooldowns & Burst spells on frFR (both by ID and by localized French name)
assertEq(L.IsMajorCD(32182, nil), true, "MajorCD by ID 32182")
assertEq(L.IsMajorCD(54758, nil), true, "MajorCD by ID 54758 Hyperspeed Acceleration")
assertEq(L.IsMajorCD(nil, "Héroïsme"), true, "MajorCD by French GetSpellInfo name")
assertEq(L.IsMajorCD(nil, "Rage du chaman"), true, "MajorCD by French Shamanistic Rage")
assertEq(L.IsMajorCD(nil, "Accélération hyper-vitesse"), true, "MajorCD by French Hyperspeed Acceleration")
assertEq(L.IsBurstSpell(54758, nil), true, "Burst by ID 54758")
assertEq(L.IsBurstSpell(nil, "Héroïsme"), true, "Burst by French name")
assertEq(L.ShamanTrackedCanon(8050, nil), "Flame Shock", "Lower rank Flame Shock ID tracked")
assertEq(L.ShamanTrackedCanon(92013, nil), "Flame Shock", "Ebonhold custom Flame Shock ID tracked")
assertEq(L.ShamanTrackedCanon(nil, "Horion de flammes"), "Flame Shock", "French Flame Shock name tracked")
assertEq(L.IsSpiritWolf(npcGuid(29264), "Esprit du loup"), true, "Spirit Wolf by NPC ID 29264")
assertEq(L.IsSpiritWolf(nil, "Esprit du loup"), true, "Spirit Wolf by French name")

-- 8. Effect description tooltip cleanup + SavedVariables self-healing on frFR
assertEq(L.IsTooltipNoiseLine("7 secondes restantes", true, 3), true, "strips '7 secondes restantes'")
assertEq(L.IsTooltipNoiseLine("1 seconde restante", true, 3), true, "strips '1 seconde restante'")
assertEq(L.IsTooltipNoiseLine("3 jours restants", true, 3), true, "strips '3 jours restants'")
assertEq(L.IsTooltipNoiseLine("Rang 9", false, 4), true, "strips 'Rang 9'")
assertEq(L.IsTooltipNoiseLine("Incantation immédiate", false, 4), true, "strips GlobalString Instant")
assertEq(L.IsTooltipNoiseLine("Instantané", false, 4), true, "strips 'Instantané'")
assertEq(L.IsTooltipNoiseLine("Passif", false, 4), true, "strips 'Passif'")
assertEq(L.IsTooltipNoiseLine("Allonge", false, 4), true, "strips 'Allonge'")
assertEq(L.IsTooltipNoiseLine("Portée de 30 m", false, 4), true, "strips 'Portée de 30 m'")
assertEq(L.IsTooltipNoiseLine("1,5 s d'incantation", false, 4), true, "strips cast time")
assertEq(L.IsTooltipNoiseLine("10 s de recharge", false, 4), true, "strips cooldown")
assertEq(L.IsTooltipNoiseLine("14% du mana de base", false, 4), true, "strips base mana")
assertEq(L.IsTooltipNoiseLine("100 Énergie", false, 4), true, "strips Energy")
assertEq(L.IsTooltipNoiseLine("Tourmenté", true, 3), true, "strips 'Tourmenté'")
assertEq(L.IsTooltipNoiseLine("Malédiction", true, 3), true, "strips 'Malédiction'")
assertEq(L.IsTooltipNoiseLine("Augmente votre hâte de 20% pendant 12 sec.", true, 3), false, "keeps real French effect body")

local cleaned, changed = L.SanitizeBuffDesc("Augmente la hâte de 20%.\n7 secondes restantes")
assertEq(changed, true, "SanitizeBuffDesc detects dirty line")
assertEq(cleaned, "Augmente la hâte de 20%.", "SanitizeBuffDesc strips remaining countdown")

local onlyNoise, changed2 = L.SanitizeBuffDesc("7 secondes restantes")
assertEq(changed2, true, "SanitizeBuffDesc detects noise-only cached entry")
assertEq(onlyNoise, nil, "SanitizeBuffDesc clears noise-only cached entry")

-- 9. Weapon enchants/imbues, Training Dummies, Shields, Emergency Exit, Unknown sentinels
assertEq(L.ImbueFromSpell(58804, nil), "Windfury Weapon", "Windfury Weapon R8 by ID")
assertEq(L.ImbueFromSpell(8024, nil), "Flametongue Weapon", "Flametongue Weapon R1 by ID")
local imbCanon = L.MatchKnownImbueText("Arme Furie-des-vents (58 min.)")
assertEq(imbCanon, "Windfury Weapon", "frFR Windfury tooltip text")
local pCanon = L.MatchKnownImbueText("Poison mortel IX")
assertEq(pCanon, "Deadly Poison", "frFR Deadly Poison tooltip text")
local sCanon = L.MatchKnownImbueText("Pierre à aiguiser dense")
assertEq(sCanon, "Sharpening Stone", "frFR Sharpening Stone tooltip text")
assertEq(L.IsItemNonImbueLine("Équipé : Augmente la puissance d'attaque."), true, "skips frFR Equip:")
assertEq(L.IsItemNonImbueLine("Durabilité 90 / 100"), true, "skips frFR Durability")
assertEq(L.IsItemNonImbueLine("Arme Furie-des-vents (58 min.)"), false, "keeps frFR imbue line")

assertEq(L.IsTrainingDummy("Mannequin d'entraînement", nil, 0x10a48), true, "frFR dummy by name")
assertEq(L.IsTrainingDummy("Custom Dummy", npcGuid(32546), 0x10a48), true, "dummy by WotLK NPC ID 32546")
assertEq(L.IsTrainingDummy("Mannequin d'entraînement", npcGuid(31146), 0x511), false, "player-controlled dummy rejected")

local shTbl = {}
L.PopulateShieldNames(shTbl)
assert(L.LookupShieldByName(shTbl, "Mot de pouvoir : Bouclier") ~= nil, "GetSpellInfo localized PW:S shield")
assert(L.LookupShieldByName(shTbl, "Mot de pouvoir : Barrière") ~= nil, "frFR PW:Barrier shield fallback")
assert(L.LookupShieldByName(shTbl, "Peau durcie") ~= nil, "frFR Hardened Skin shield fallback")

local eePats = L.EmergencyExitPatterns()
assertEq(eePats[1], "sortie d'urgence", "Emergency Exit resolves localized GetSpellInfo(101781)")
assertEq(L.IsUnknownSentinel("Inconnu"), true, "rejects frFR 'Inconnu'")
assertEq(L.IsUnknownSentinel("Entité inconnue"), true, "rejects frFR 'Entité inconnue'")
assertEq(L.IsUnknownSentinel("Ebonhold"), false, "accepts valid realm name")

-- 10. Hostile-audit regression coverage
-- 10a. Articles & conjunctions preserve word boundaries (never split words like Lady/Betrayer/Sethekk)
assertEq(L.StripArticle("Lady Deathwhisper"), "lady deathwhisper", "StripArticle does not corrupt Lady")
assertEq(L.StripArticle("Lavanthor"), "lavanthor", "StripArticle does not corrupt Lavanthor")
assertEq(L.StripArticle("Leotheras the Blind"), "leotheras the blind", "StripArticle does not corrupt Leotheras")
assertEq(L.StripArticle("Le fort Pourpre"), "fort pourpre", "StripArticle strips 'le ' cleanly")
local sp1 = L.SplitConjunctions("Mograine et Blanchetête")
assertEq(#sp1, 2, "SplitConjunctions 'Mograine et Blanchetête' count")
assertEq(sp1[1], "mograine", "SplitConjunctions part 1")
assertEq(sp1[2], "blanchetete", "SplitConjunctions part 2")
local sp2 = L.SplitConjunctions("Betrayer")
assertEq(#sp2, 1, "SplitConjunctions does not split 'Betrayer' on 'et'")
local sp3 = L.SplitConjunctions("Sethekk")
assertEq(#sp3, 1, "SplitConjunctions does not split 'Sethekk' on 'et'")

-- 10b. ResolveMapId false-positive guards (open-world zones & parentheticals)
assertEq(L.ResolveMapId("Hurlevent"), nil, "frFR Stormwind City must NOT match The Stockade")
assertEq(L.ResolveMapId("Icecrown"), nil, "open-world Icecrown must NOT match ICC")
assertEq(L.ResolveMapId("Couronne de glace"), nil, "frFR open-world Icecrown must NOT match ICC")
assertEq(L.ResolveMapId("Hillsbrad Foothills"), nil, "open-world Hillsbrad must NOT match Old Hillsbrad")
assertEq(L.ResolveMapId("Prison"), nil, "generic 'Prison' must NOT match Stockade")
assertEq(L.ResolveMapId("The Culling of Stratholme (Heroic)"), 595, "CoS (Heroic) -> 595 not Stratholme 329")
assertEq(L.ResolveMapId("Ruines d'Ahn'Qiraj (25)"), 509, "AQ20 (25) -> 509 not AQ40 531")
assertEq(L.ResolveMapId("Old Stratholme"), 595, "Old Stratholme -> 595")

-- 10c. Shared-name boss map scoping & fixed encounter kill rules
assertEq(L.EncounterCompleteByIds("anub'arak", { [34564] = true }, 649), true, "ToC Anub'arak (649) completes on 34564")
assertEq(L.EncounterCompleteByIds("kael'thas sunstrider", { [24664] = true }, 585), true, "MgT Kael'thas (585) completes on 24664")
assertEq(L.EncounterCompleteByIds("the lich king", { [36954] = true }, 668), true, "HoR Lich King (668) completes on 36954")
assertEq(L.EncounterCompleteByIds("mimiron", { [33432] = true, [33651] = true }, 603), false, "Mimiron needs all 3 P4 vehicles")
assertEq(L.EncounterCompleteByIds("mimiron", { [33432] = true, [33651] = true, [33670] = true }, 603), true, "Mimiron completes when all 3 P4 vehicles die")
assertEq(L.EncounterCompleteByIds("drakkari colossus", { [29573] = true }, 604), false, "Drakkari Elemental alone does not complete Colossus")
assertEq(L.EncounterCompleteByIds("drakkari colossus", { [29307] = true }, 604), true, "Drakkari Colossus completes on 29307")
assertEq(L.EncounterCompleteByIds("kalecgos", { [24850] = true }, 580), false, "Kalecgos dragon dying is wipe, not kill")
assertEq(L.EncounterCompleteByIds("kalecgos", { [24892] = true }, 580), true, "Sathrovarr dying completes Kalecgos")
assertEq(L.BossByNpcId(30452), nil, "Tenebron standalone drake not merged into Sartharion")
assertEq(L.BossByNpcId(15929), nil, "Stalagg P1 add not merged into Thaddius")
assertEq(L.BossByNpcId(28070), nil, "Brann Bronzebeard friendly NPC not in BOSS_NPCS")

-- 10d. Strict NpcId validation & read-only MeterBoss(guid=nil)
assertEq(L.NpcId("0xF130000000000000"), nil, "rejects zero NPC entry")
assertEq(L.NpcId("0xF130007250"), nil, "rejects truncated 12-char GUID")
assertEq(L.NpcId("0xF1B0007250000001"), nil, "rejects non-unit nibble 0xB")
assertEq(L.NpcId("0xF13G007250000001"), nil, "rejects non-hex nibble 6")
local roRec = { id = 99, kind = "dungeon", zone = "Les salles de Pierre" }
Bosses.MeterBoss(roRec, "Damoiselle de peine", nil)
assertEq(roRec.mapId, nil, "read-only MeterBoss(guid=nil) does not mutate rec.mapId")

-- 10e. NBSP (\194\160), |4:s; plural escape, missing FR tooltip noise, and NO prose over-stripping
assertEq(L.IsItemNonImbueLine("Équipé\194\160: Augmente la puissance des sorts."), true, "NBSP frFR Equip skipped")
assertEq(L.IsTooltipNoiseLine("Recharge\194\160: 2 min", false, 4), true, "NBSP frFR Recharge filtered")
assertEq(L.IsTooltipNoiseLine("Portée\194\160: 30 m", false, 4), true, "NBSP frFR Portée filtered")
assertEq(L.IsTooltipNoiseLine("30 m de portée", false, 4), true, "frFR '30 m de portée' filtered")
assertEq(L.IsTooltipNoiseLine("1 000 Énergie", false, 4), true, "frFR space-separated Energy filtered")
assertEq(L.IsTooltipNoiseLine("1500 de mana toutes les 5 sec.", true, 3), false, "does NOT over-strip FR mana prose")
assertEq(L.IsTooltipNoiseLine("Réduit le temps d'incantation", true, 3), false, "does NOT over-strip FR cast-time prose")
assertEq(L.IsTooltipNoiseLine("Réduit le temps de recharge", true, 3), false, "does NOT over-strip FR cooldown prose")
assertEq(L.IsTooltipNoiseLine("Instantané et augmente les dégâts de 20%.", true, 3), false, "does NOT over-strip FR Instant prose")
assertEq(L.IsTooltipNoiseLine("Grants 10% haste for the time remaining.", true, 3), false, "does NOT over-strip EN remaining prose")
assertEq(L.IsTooltipNoiseLine("Instantly restores 500 health.", true, 3), false, "does NOT over-strip EN Instantly prose")

-- 10f. enUS isolation & Journal PB key preservation
activeLocale = "enUS"
_G.SPELL_TIME_REMAINING_SEC = "%d |4seconde:secondes; restante|4:s;"
_G.UNKNOWN = "Unknown"
_G.UNKNOWNOBJECT = "Unknown Entity"
L.ResetCaches()
assertEq(L.IsTooltipNoiseLine("1 seconde restante", true, 3), true, "FormatToPattern handles empty-singular |4:s;")
assertEq(L.IsTooltipNoiseLine("100 mana restored every 5 sec.", true, 3), false, "frFR patterns do NOT leak onto enUS")
assertEq(L.IsUnknownSentinel("Inconnu"), false, "frFR sentinel 'Inconnu' does NOT block player name on enUS")
local enHosRec = { id = 100, kind = "dungeon", zone = "Halls of Stone" }
local sjonName = Bosses.MeterBoss(enHosRec, "Sjonnir the Ironshaper", npcGuid(27978))
assertEq(sjonName, "Sjonnir The Ironshaper", "enUS preserves exact Journal boss.name PB key")

-- 10g. Extensibility & pattern safety: registering a brand-new locale pack (e.g. deDE) with %S and malformed pattern
L.Register("deDE", {
    articles = { "die ", "der ", "das " },
    conjunctions = { " und " },
    maps = { [599] = { "Hallen des Steins" } },
    encounters = { ["assembly of iron"] = "Versammlung des Eisens" },
    dummies = { "trainingsattrappe" },
    tooltipNoise = { "^%d+%s+%S+%s+verbleibend$", "unclosed(capture" },
})
activeLocale = "deDE"
assertEq(L.ResolveMapId("Hallen des Steins"), 599, "newly registered deDE map resolves to 599")
assertEq(L.EncounterDisplayName("assembly of iron"), "Versammlung des Eisens", "deDE encounter display name")
assertEq(L.IsTrainingDummy("Trainingsattrappe", nil, 0x10a48), true, "deDE training dummy matches")
assertEq(L.IsTooltipNoiseLine("7 Sekunden verbleibend", true, 3), true, "deDE %S escape preserved and malformed pattern ignored")

print("Trashed Locale & frFR tests: ALL PASSED")
