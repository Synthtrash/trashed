-- ID-first localization registry and WoW 3.3.5a (build 12340) locale engine.
-- Numeric IDs (Map.dbc, NPC entry GUIDs, Spell IDs) are the source of truth.
-- Language packs in Trashed/Locales/<code>.lua call ns.Locale.Register(code, data).
local _, ns = ...
if not ns or not ns.active then return end

local Locale = {}
ns.Locale = Locale

local band = bit and bit.band
local floor = math.floor

-- UTF-8 diacritic, NBSP, curly-apostrophe, and Cyrillic uppercase folder (Lua 5.1 :lower() is ASCII-only).
local DIACRITIC_MAP = {
    ["À"] = "a",
    ["Á"] = "a",
    ["Â"] = "a",
    ["Ã"] = "a",
    ["Ä"] = "a",
    ["Å"] = "a",
    ["à"] = "a",
    ["á"] = "a",
    ["â"] = "a",
    ["ã"] = "a",
    ["ä"] = "a",
    ["å"] = "a",
    ["Æ"] = "ae",
    ["æ"] = "ae",
    ["Ç"] = "c",
    ["ç"] = "c",
    ["È"] = "e",
    ["É"] = "e",
    ["Ê"] = "e",
    ["Ë"] = "e",
    ["è"] = "e",
    ["é"] = "e",
    ["ê"] = "e",
    ["ë"] = "e",
    ["Ì"] = "i",
    ["Í"] = "i",
    ["Î"] = "i",
    ["Ï"] = "i",
    ["ì"] = "i",
    ["í"] = "i",
    ["î"] = "i",
    ["ï"] = "i",
    ["Ñ"] = "n",
    ["ñ"] = "n",
    ["Ò"] = "o",
    ["Ó"] = "o",
    ["Ô"] = "o",
    ["Õ"] = "o",
    ["Ö"] = "o",
    ["Ø"] = "o",
    ["ò"] = "o",
    ["ó"] = "o",
    ["ô"] = "o",
    ["õ"] = "o",
    ["ö"] = "o",
    ["ø"] = "o",
    ["Œ"] = "oe",
    ["œ"] = "oe",
    ["Ù"] = "u",
    ["Ú"] = "u",
    ["Û"] = "u",
    ["Ü"] = "u",
    ["ù"] = "u",
    ["ú"] = "u",
    ["û"] = "u",
    ["ü"] = "u",
    ["Ý"] = "y",
    ["Ÿ"] = "y",
    ["ý"] = "y",
    ["ÿ"] = "y",
    ["ß"] = "ss",
    ["ẞ"] = "ss",
    ["’"] = "'",
    ["‘"] = "'",
    [" "] = " ",
    [" "] = " ",
    ["Ё"] = "ё",
    ["А"] = "а",
    ["Б"] = "б",
    ["В"] = "в",
    ["Г"] = "г",
    ["Д"] = "д",
    ["Е"] = "е",
    ["Ж"] = "ж",
    ["З"] = "з",
    ["И"] = "и",
    ["Й"] = "й",
    ["К"] = "к",
    ["Л"] = "л",
    ["М"] = "м",
    ["Н"] = "н",
    ["О"] = "о",
    ["П"] = "п",
    ["Р"] = "р",
    ["С"] = "с",
    ["Т"] = "т",
    ["У"] = "у",
    ["Ф"] = "ф",
    ["Х"] = "х",
    ["Ц"] = "ц",
    ["Ч"] = "ч",
    ["Ш"] = "ш",
    ["Щ"] = "щ",
    ["Ъ"] = "ъ",
    ["Ы"] = "ы",
    ["Ь"] = "ь",
    ["Э"] = "э",
    ["Ю"] = "ю",
    ["Я"] = "я",
}

-- Bounded memo cache for Fold() so hot CLEU/UI lookups avoid repeated regex passes.
local foldCache, foldCacheCount = {}, 0
local function FoldRaw(s)
    local out = s:gsub("[\194-\244][\128-\191]+", DIACRITIC_MAP)
    return out:lower()
end

local function Fold(s)
    if type(s) ~= "string" then return "" end
    local cached = foldCache[s]
    if cached ~= nil then return cached end
    local out = FoldRaw(s):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if foldCacheCount >= 512 then foldCache, foldCacheCount = {}, 0 end
    foldCache[s] = out
    foldCacheCount = foldCacheCount + 1
    return out
end
Locale.Fold = Fold

-- Fold a Lua pattern string without corrupting uppercase %A/%D/%S/%W/%P/%U/%C/%L/%X escapes.
local function FoldPattern(pat)
    if type(pat) ~= "string" or pat == "" then return nil end
    local s = pat:gsub("[\194-\244][\128-\191]+", DIACRITIC_MAP)
    -- Protect %X escape pairs before lowercasing literal letters.
    local parts, i, n = {}, 1, #s
    while i <= n do
        if s:byte(i) == 37 and i < n then
            parts[#parts + 1] = s:sub(i, i + 1)
            i = i + 2
        else
            parts[#parts + 1] = s:sub(i, i):lower()
            i = i + 1
        end
    end
    local folded = table.concat(parts)
    local ok = pcall(string.find, "", folded)
    if not ok then return nil end
    return folded
end

local function ActiveLocale()
    if type(GetLocale) == "function" then
        local loc = GetLocale()
        if type(loc) == "string" and loc ~= "" then return loc end
    end
    return "enUS"
end
Locale.ActiveLocale = ActiveLocale

-- Extract 24-bit NPC entry ID from strict 18-char WoW 3.3.5a Creature (0xF130/0xF530) or Vehicle (0xF150/0xF550) GUID.
function Locale.NpcId(guid)
    if type(guid) ~= "string" or #guid ~= 18 then return nil end
    local hex = guid:match("^0[xX][fF][15][35]0(%x%x%x%x%x%x)%x%x%x%x%x%x$")
    if not hex then return nil end
    local nid = tonumber(hex, 16)
    if not nid or nid <= 0 then return nil end
    return nid
end

-- Verified WotLK 3.3.5a Map.dbc IDs (74 dungeons & raids; ID as source of truth).
local MAPS = {
    [33] = { en = "Shadowfang Keep" },
    [34] = { en = "The Stockade" },
    [36] = { en = "The Deadmines" },
    [43] = { en = "Wailing Caverns" },
    [47] = { en = "Razorfen Kraul" },
    [48] = { en = "Blackfathom Deeps" },
    [70] = { en = "Uldaman" },
    [90] = { en = "Gnomeregan" },
    [109] = { en = "The Temple of Atal'Hakkar" },
    [129] = { en = "Razorfen Downs" },
    [189] = { en = "Scarlet Monastery" },
    [209] = { en = "Zul'Farrak" },
    [229] = { en = "Blackrock Spire" },
    [230] = { en = "Blackrock Depths" },
    [249] = { en = "Onyxia's Lair", isRaid = true },
    [269] = { en = "The Black Morass" },
    [289] = { en = "Scholomance" },
    [309] = { en = "Zul'Gurub", isRaid = true },
    [329] = { en = "Stratholme" },
    [349] = { en = "Maraudon" },
    [389] = { en = "Ragefire Chasm" },
    [409] = { en = "Molten Core", isRaid = true },
    [429] = { en = "Dire Maul" },
    [469] = { en = "Blackwing Lair", isRaid = true },
    [509] = { en = "Ruins of Ahn'Qiraj", isRaid = true },
    [531] = { en = "Temple of Ahn'Qiraj", isRaid = true },
    [532] = { en = "Karazhan", isRaid = true },
    [533] = { en = "Naxxramas", isRaid = true },
    [534] = { en = "Hyjal Summit", isRaid = true },
    [540] = { en = "The Shattered Halls" },
    [542] = { en = "The Blood Furnace" },
    [543] = { en = "Hellfire Ramparts" },
    [544] = { en = "Magtheridon's Lair", isRaid = true },
    [545] = { en = "The Steamvault" },
    [546] = { en = "The Underbog" },
    [547] = { en = "The Slave Pens" },
    [548] = { en = "Serpentshrine Cavern", isRaid = true },
    [550] = { en = "Tempest Keep", isRaid = true },
    [552] = { en = "The Arcatraz" },
    [553] = { en = "The Botanica" },
    [554] = { en = "The Mechanar" },
    [555] = { en = "Shadow Labyrinth" },
    [556] = { en = "Sethekk Halls" },
    [557] = { en = "Mana-Tombs" },
    [558] = { en = "Auchenai Crypts" },
    [560] = { en = "Old Hillsbrad Foothills" },
    [564] = { en = "Black Temple", isRaid = true },
    [565] = { en = "Gruul's Lair", isRaid = true },
    [568] = { en = "Zul'Aman", isRaid = true },
    [574] = { en = "Utgarde Keep" },
    [575] = { en = "Utgarde Pinnacle" },
    [576] = { en = "The Nexus" },
    [578] = { en = "The Oculus" },
    [580] = { en = "Sunwell Plateau", isRaid = true },
    [585] = { en = "Magisters' Terrace" },
    [595] = { en = "The Culling of Stratholme" },
    [599] = { en = "Halls of Stone" },
    [600] = { en = "Drak'Tharon Keep" },
    [601] = { en = "Azjol-Nerub" },
    [602] = { en = "Halls of Lightning" },
    [603] = { en = "Ulduar", isRaid = true },
    [604] = { en = "Gundrak" },
    [608] = { en = "The Violet Hold" },
    [615] = { en = "The Obsidian Sanctum", isRaid = true },
    [616] = { en = "The Eye of Eternity", isRaid = true },
    [619] = { en = "Ahn'kahet: The Old Kingdom" },
    [624] = { en = "Vault of Archavon", isRaid = true },
    [631] = { en = "Icecrown Citadel", isRaid = true },
    [632] = { en = "The Forge of Souls" },
    [649] = { en = "Trial of the Crusader", isRaid = true, trial = 3 },
    [650] = { en = "Trial of the Champion", trial = 1 },
    [658] = { en = "Pit of Saron" },
    [668] = { en = "Halls of Reflection" },
    [724] = { en = "The Ruby Sanctum", isRaid = true },
}
Locale.MAPS = MAPS

local BOSS_NPCS = {}
local ENCOUNTERS = {}
local ENCOUNTER_BY_KEY = {} -- unambiguous encKey -> entry (false if ambiguous across maps)
Locale.BOSS_NPCS = BOSS_NPCS
Locale.ENCOUNTERS = ENCOUNTERS

local function EncMapKey(mapId, encKey)
    return tostring(mapId) .. ":" .. encKey
end

local function RegBoss(mapId, canon, rule, npcIds, killIds)
    local encKey = Fold(canon)
    local mKey = EncMapKey(mapId, encKey)
    local multi = (#npcIds > 1) or (rule == "all") or (rule == "event")
    local entry = { map = mapId, enc = encKey, canon = canon, rule = rule, killIds = killIds or npcIds, memberIds = npcIds }
    if not ENCOUNTERS[mKey] then
        ENCOUNTERS[mKey] = entry
        if ENCOUNTER_BY_KEY[encKey] == nil then
            ENCOUNTER_BY_KEY[encKey] = entry
        elseif ENCOUNTER_BY_KEY[encKey] ~= entry then
            ENCOUNTER_BY_KEY[encKey] = false
        end
    end
    for i = 1, #npcIds do
        local nid = npcIds[i]
        if not BOSS_NPCS[nid] then
            BOSS_NPCS[nid] = { map = mapId, enc = encKey, canon = canon, rule = rule, multi = multi }
        end
    end
end

local function LoadBossBatch1()
    -- [33] Shadowfang Keep
    RegBoss(33, "Rethilgore", "single", {3914})
    RegBoss(33, "Razorclaw the Butcher", "single", {3886})
    RegBoss(33, "Baron Silverlaine", "single", {3887})
    RegBoss(33, "Commander Springvale", "single", {4278})
    RegBoss(33, "Odo the Blindwatcher", "single", {4279})
    RegBoss(33, "Fenrus the Devourer", "single", {4274})
    RegBoss(33, "Wolf Master Nandos", "single", {3927})
    RegBoss(33, "Archmage Arugal", "single", {4275})
    -- [34] The Stockade
    RegBoss(34, "Targorr the Dread", "single", {1696})
    RegBoss(34, "Kam Deepfury", "single", {1666})
    RegBoss(34, "Hamhock", "single", {1717})
    RegBoss(34, "Dextren Ward", "single", {1663})
    RegBoss(34, "Bazil Thredd", "single", {1716})
    -- [36] The Deadmines
    RegBoss(36, "Rhahk'Zor", "single", {644})
    RegBoss(36, "Sneed", "single", {643})
    RegBoss(36, "Gilnid", "single", {1763})
    RegBoss(36, "Mr. Smite", "single", {646})
    RegBoss(36, "Cookie", "single", {645})
    RegBoss(36, "Captain Greenskin", "single", {647})
    RegBoss(36, "Edwin VanCleef", "single", {639})
    -- [43] Wailing Caverns
    RegBoss(43, "Lady Anacondra", "single", {3671})
    RegBoss(43, "Lord Cobrahn", "single", {3669})
    RegBoss(43, "Kresh", "single", {3653})
    RegBoss(43, "Lord Pythas", "single", {3670})
    RegBoss(43, "Skum", "single", {3674})
    RegBoss(43, "Lord Serpentis", "single", {3673})
    RegBoss(43, "Verdan the Everliving", "single", {5775})
    RegBoss(43, "Mutanus the Devourer", "single", {3654})
    -- [47] Razorfen Kraul
    RegBoss(47, "Death Speaker Jargba", "single", {4428})
    RegBoss(47, "Roogug", "single", {6168})
    RegBoss(47, "Aggem Thorncurse", "single", {4424})
    RegBoss(47, "Overlord Ramtusk", "single", {4420})
    RegBoss(47, "Agathelos the Raging", "single", {4422})
    RegBoss(47, "Charlga Razorflank", "single", {4421})
    -- [48] Blackfathom Deeps
    RegBoss(48, "Ghamoo-ra", "single", {4887})
    RegBoss(48, "Lady Sarevess", "single", {4831})
    RegBoss(48, "Gelihast", "single", {6243})
    RegBoss(48, "Lorgus Jett", "single", {12902})
    RegBoss(48, "Old Serra'kis", "single", {4830})
    RegBoss(48, "Twilight Lord Kelris", "single", {4832})
    RegBoss(48, "Aku'mai", "single", {4829})
    -- [70] Uldaman
    RegBoss(70, "The Lost Dwarves", "all", {6906, 6907, 6908})
    RegBoss(70, "Revelosh", "single", {6910})
    RegBoss(70, "Ironaya", "single", {7228})
    RegBoss(70, "Obsidian Sentinel", "single", {7023})
    RegBoss(70, "Ancient Stone Keeper", "single", {7206})
    RegBoss(70, "Galgann Firehammer", "single", {7291})
    RegBoss(70, "Grimlok", "single", {4854})
    RegBoss(70, "Archaedas", "single", {2748})
    -- [90] Gnomeregan
    RegBoss(90, "Grubbis", "single", {7361})
    RegBoss(90, "Viscous Fallout", "single", {7079})
    RegBoss(90, "Electrocutioner 6000", "single", {6235})
    RegBoss(90, "Crowd Pummeler 9-60", "single", {6229})
    RegBoss(90, "Mekgineer Thermaplugg", "single", {7800})
    -- [109] The Temple of Atal'Hakkar
    RegBoss(109, "Atal'alarion", "single", {8580})
    RegBoss(109, "Dreamscythe", "single", {5721})
    RegBoss(109, "Weaver", "single", {5720})
    RegBoss(109, "Jammal'an the Prophet", "any", {5710, 5711}, {5710})
    RegBoss(109, "Morphaz", "single", {5719})
    RegBoss(109, "Hazzas", "single", {5722})
    RegBoss(109, "Avatar of Hakkar", "single", {8443})
    RegBoss(109, "Shade of Eranikus", "single", {5709})
    -- [129] Razorfen Downs
    RegBoss(129, "Tuten'kash", "single", {7355})
    RegBoss(129, "Plaguemaw the Rotting", "single", {7356})
    RegBoss(129, "Mordresh Fire Eye", "single", {7357})
    RegBoss(129, "Glutton", "single", {8567})
    RegBoss(129, "Ragglesnout", "single", {7354})
    RegBoss(129, "Amnennar the Coldbringer", "single", {7358})
    -- [189] Scarlet Monastery
    RegBoss(189, "Interrogator Vishas", "single", {3983})
    RegBoss(189, "Azshir the Sleepless", "single", {6490})
    RegBoss(189, "Fallen Champion", "single", {6488})
    RegBoss(189, "Ironspine", "single", {6489})
    RegBoss(189, "Bloodmage Thalnos", "single", {4543})
    RegBoss(189, "Houndmaster Loksey", "single", {3974})
    RegBoss(189, "Arcanist Doan", "single", {6487})
    RegBoss(189, "Herod", "single", {3975})
    RegBoss(189, "Mograine and Whitemane", "all", {3976, 3977})
    -- [209] Zul'Farrak
    RegBoss(209, "Antu'sul", "single", {8127})
    RegBoss(209, "Theka the Martyr", "single", {7272})
    RegBoss(209, "Witch Doctor Zum'rah", "single", {7271})
    RegBoss(209, "Nekrum Gutchewer", "single", {7796})
    RegBoss(209, "Shadowpriest Sezz'ziz", "single", {7275})
    RegBoss(209, "Hydromancer Velratha", "single", {7795})
    RegBoss(209, "Gahz'rilla", "single", {7273})
    RegBoss(209, "Chief Ukorz Sandscalp", "any", {7267, 7797}, {7267})
    -- [229] Blackrock Spire
    RegBoss(229, "Highlord Omokk", "single", {9196})
    RegBoss(229, "Shadow Hunter Vosh'gajin", "single", {9236})
    RegBoss(229, "War Master Voone", "single", {9237})
    RegBoss(229, "Mother Smolderweb", "single", {10596})
    RegBoss(229, "Quartermaster Zigris", "single", {9736})
    RegBoss(229, "Halycon", "single", {10220})
    RegBoss(229, "Gizrul the Slavener", "single", {10268})
    RegBoss(229, "Overlord Wyrmthalak", "single", {9568})
    RegBoss(229, "Pyroguard Emberseer", "single", {9816})
    RegBoss(229, "Warchief Rend Blackhand", "any", {10429, 10339}, {10429})
    RegBoss(229, "The Beast", "single", {10430})
    RegBoss(229, "General Drakkisath", "single", {10363})
    -- [230] Blackrock Depths
    RegBoss(230, "High Interrogator Gerstahn", "single", {9018})
    RegBoss(230, "Lord Roccor", "single", {9025})
    RegBoss(230, "Houndmaster Grebmar", "single", {9319})
    RegBoss(230, "Ring of Law", "any", {9027, 9028, 9029, 9030, 9031, 9032})
    RegBoss(230, "Pyromancer Loregrain", "single", {9024})
    RegBoss(230, "Warder Stilgiss", "all", {9041, 9042})
    RegBoss(230, "Fineous Darkvire", "single", {9056})
    RegBoss(230, "Lord Incendius", "single", {9017})
    RegBoss(230, "Bael'Gar", "single", {9016})
    RegBoss(230, "General Angerforge", "single", {9033})
    RegBoss(230, "Golem Lord Argelmach", "single", {8983})
    RegBoss(230, "Hurley Blackbreath", "single", {9537})
    RegBoss(230, "Phalanx", "single", {9502})
    RegBoss(230, "Ribbly Screwspigot", "single", {9543})
    RegBoss(230, "Plugger Spazzring", "single", {9499})
    RegBoss(230, "Ambassador Flamelash", "single", {9156})
    RegBoss(230, "Panzor the Invincible", "single", {8923})
    RegBoss(230, "The Seven", "any", {9035, 9034, 9036, 9037, 9038, 9039, 9040}, {9039})
    RegBoss(230, "Magmus", "single", {9938})
    RegBoss(230, "Emperor Dagran Thaurissan", "single", {9019})
    -- [249] Onyxia's Lair
    RegBoss(249, "Onyxia", "single", {10184})
    -- [269] The Black Morass
    RegBoss(269, "Chrono Lord Deja", "single", {17879})
    RegBoss(269, "Temporus", "single", {17880})
    RegBoss(269, "Aeonus", "single", {17881})
    -- [289] Scholomance
    RegBoss(289, "Kirtonos the Herald", "single", {10506})
    RegBoss(289, "Rattlegore", "single", {11622})
    RegBoss(289, "Marduk Blackpool", "single", {10433})
    RegBoss(289, "Vectus", "single", {10432})
    RegBoss(289, "Ras Frostwhisper", "single", {10508})
    RegBoss(289, "Doctor Theolen Krastinov", "single", {11261})
    RegBoss(289, "Lorekeeper Polkelt", "single", {10503})
    RegBoss(289, "The Ravenian", "single", {10507})
    RegBoss(289, "Lord Alexei Barov", "single", {10504})
    RegBoss(289, "Lady Illucia Barov", "single", {10502})
    RegBoss(289, "Instructor Malicia", "single", {10505})
    RegBoss(289, "Darkmaster Gandling", "single", {1853})
    -- [309] Zul'Gurub
    RegBoss(309, "High Priestess Jeklik", "single", {14517})
    RegBoss(309, "High Priest Venoxis", "single", {14507})
    RegBoss(309, "High Priestess Mar'li", "single", {14510})
    RegBoss(309, "Bloodlord Mandokir", "single", {11382})
    RegBoss(309, "Edge of Madness", "any", {15082, 15083, 15084, 15085})
    RegBoss(309, "High Priest Thekal", "single", {14509})
    RegBoss(309, "Gahz'ranka", "single", {15114})
    RegBoss(309, "High Priestess Arlokk", "single", {14515})
    RegBoss(309, "Jin'do the Hexxer", "single", {11380})
    RegBoss(309, "Hakkar", "single", {14834})
    -- [329] Stratholme
    RegBoss(329, "Skul", "single", {10393})
    RegBoss(329, "The Unforgiven", "single", {10516})
    RegBoss(329, "Hearthsinger Forresten", "single", {10558})
    RegBoss(329, "Postmaster Malown", "single", {11143})
    RegBoss(329, "Timmy the Cruel", "single", {10808})
    RegBoss(329, "Malor the Zealous", "single", {11032})
    RegBoss(329, "Cannon Master Willey", "single", {10997})
    RegBoss(329, "Archivist Galford", "single", {10811})
    RegBoss(329, "Balnazzar", "single", {10813})
    RegBoss(329, "Stonespine", "single", {10809})
    RegBoss(329, "Magistrate Barthilas", "single", {10435})
    RegBoss(329, "Baroness Anastari", "single", {10436})
    RegBoss(329, "Nerub'enkan", "single", {10437})
    RegBoss(329, "Maleki the Pallid", "single", {10438})
    RegBoss(329, "Ramstein the Gorger", "single", {10439})
    RegBoss(329, "Baron Rivendare", "single", {10440})
    -- [349] Maraudon
    RegBoss(349, "Noxxion", "single", {13282})
    RegBoss(349, "Razorlash", "single", {12258})
    RegBoss(349, "Lord Vyletongue", "single", {12236})
    RegBoss(349, "Celebras the Cursed", "single", {12225})
    RegBoss(349, "Landslide", "single", {12203})
    RegBoss(349, "Tinkerer Gizlock", "single", {13601})
    RegBoss(349, "Rotgrip", "single", {13596})
    RegBoss(349, "Princess Theradras", "single", {12201})
    -- [389] Ragefire Chasm
    RegBoss(389, "Oggleflint", "single", {11517})
    RegBoss(389, "Taragaman the Hungerer", "single", {11520})
    RegBoss(389, "Jergosh the Invoker", "single", {11518})
    RegBoss(389, "Bazzalan", "single", {11519})
    -- [409] Molten Core
    RegBoss(409, "Lucifron", "single", {12118})
    RegBoss(409, "Magmadar", "single", {11982})
    RegBoss(409, "Gehennas", "single", {12259})
    RegBoss(409, "Garr", "single", {12057})
    RegBoss(409, "Shazzrah", "single", {12264})
    RegBoss(409, "Baron Geddon", "single", {12056})
    RegBoss(409, "Sulfuron Harbinger", "single", {12098})
    RegBoss(409, "Golemagg the Incinerator", "single", {11988})
    RegBoss(409, "Majordomo Executus", "single", {12018})
    RegBoss(409, "Ragnaros", "single", {11502})
    -- [429] Dire Maul
    RegBoss(429, "Pusillin", "single", {14354})
    RegBoss(429, "Zevrim Thornhoof", "single", {11490})
    RegBoss(429, "Hydrospawn", "single", {13280})
    RegBoss(429, "Lethtendris", "single", {14327})
    RegBoss(429, "Alzzin the Wildshaper", "single", {11492})
    RegBoss(429, "Tendris Warpwood", "single", {11489})
    RegBoss(429, "Illyanna Ravenoak", "single", {11488})
    RegBoss(429, "Magister Kalendris", "single", {11487})
    RegBoss(429, "Immol'thar", "single", {11496})
    RegBoss(429, "Prince Tortheldrin", "single", {11486})
    RegBoss(429, "Guard Mol'dar", "single", {14326})
    RegBoss(429, "Stomper Kreeg", "single", {14322})
    RegBoss(429, "Guard Fengus", "single", {14321})
    RegBoss(429, "Guard Slip'kik", "single", {14323})
    RegBoss(429, "Captain Kromcrush", "single", {14325})
    RegBoss(429, "King Gordok", "any", {11501, 14324}, {11501})
    -- [469] Blackwing Lair
    RegBoss(469, "Razorgore the Untamed", "single", {12435})
    RegBoss(469, "Vaelastrasz the Corrupt", "single", {13020})
    RegBoss(469, "Broodlord Lashlayer", "single", {12017})
    RegBoss(469, "Firemaw", "single", {11983})
    RegBoss(469, "Ebonroc", "single", {14601})
    RegBoss(469, "Flamegor", "single", {11981})
    RegBoss(469, "Chromaggus", "single", {14020})
    RegBoss(469, "Nefarian", "single", {11583})
    -- [509] Ruins of Ahn'Qiraj
    RegBoss(509, "Kurinnaxx", "single", {15348})
    RegBoss(509, "General Rajaxx", "single", {15341})
    RegBoss(509, "Moam", "single", {15340})
    RegBoss(509, "Buru the Gorger", "single", {15370})
    RegBoss(509, "Ayamiss the Hunter", "single", {15369})
    RegBoss(509, "Ossirian the Unscarred", "single", {15339})
end
LoadBossBatch1()

local function LoadBossBatch2()
    -- [531] Temple of Ahn'Qiraj
    RegBoss(531, "The Prophet Skeram", "single", {15263})
    RegBoss(531, "Silithid Royalty", "all", {15511, 15543, 15544})
    RegBoss(531, "Battleguard Sartura", "single", {15516})
    RegBoss(531, "Fankriss the Unyielding", "single", {15510})
    RegBoss(531, "Viscidus", "single", {15299})
    RegBoss(531, "Princess Huhuran", "single", {15509})
    RegBoss(531, "Twin Emperors", "any", {15275, 15276})
    RegBoss(531, "Ouro", "single", {15517})
    RegBoss(531, "C'Thun", "any", {15727, 15589}, {15727})
    -- [532] Karazhan
    RegBoss(532, "Attumen the Huntsman", "any", {16152, 16151}, {16152})
    RegBoss(532, "Moroes", "single", {15687})
    RegBoss(532, "Maiden of Virtue", "single", {16457})
    RegBoss(532, "Opera Event", "any", {17521, 17533, 17534, 18168})
    RegBoss(532, "The Curator", "single", {15691})
    RegBoss(532, "Terestian Illhoof", "single", {15688})
    RegBoss(532, "Shade of Aran", "single", {16524})
    RegBoss(532, "Netherspite", "single", {15689})
    RegBoss(532, "Chess Event", "event", {})
    RegBoss(532, "Prince Malchezaar", "single", {15690})
    RegBoss(532, "Nightbane", "single", {17225})
    -- [533] Naxxramas
    RegBoss(533, "Anub'Rekhan", "single", {15956})
    RegBoss(533, "Grand Widow Faerlina", "single", {15953})
    RegBoss(533, "Maexxna", "single", {15952})
    RegBoss(533, "Noth the Plaguebringer", "single", {15954})
    RegBoss(533, "Heigan the Unclean", "single", {15936})
    RegBoss(533, "Loatheb", "single", {16011})
    RegBoss(533, "Instructor Razuvious", "single", {16061})
    RegBoss(533, "Gothik the Harvester", "single", {16060})
    RegBoss(533, "The Four Horsemen", "all", {16063, 16064, 16065, 30549})
    RegBoss(533, "Patchwerk", "single", {16028})
    RegBoss(533, "Grobbulus", "single", {15931})
    RegBoss(533, "Gluth", "single", {15932})
    RegBoss(533, "Thaddius", "single", {15928})
    RegBoss(533, "Sapphiron", "single", {15989})
    RegBoss(533, "Kel'Thuzad", "single", {15990})
    -- [534] Hyjal Summit
    RegBoss(534, "Rage Winterchill", "single", {17767})
    RegBoss(534, "Anetheron", "single", {17808})
    RegBoss(534, "Kaz'rogal", "single", {17888})
    RegBoss(534, "Azgalor", "single", {17842})
    RegBoss(534, "Archimonde", "single", {17968})
    -- [540] The Shattered Halls
    RegBoss(540, "Grand Warlock Nethekurse", "single", {16807})
    RegBoss(540, "Blood Guard Porung", "single", {20923})
    RegBoss(540, "Warbringer O'mrogg", "single", {16809})
    RegBoss(540, "Warchief Kargath Bladefist", "single", {16808})
    -- [542] The Blood Furnace
    RegBoss(542, "The Maker", "single", {17381})
    RegBoss(542, "Broggok", "single", {17380})
    RegBoss(542, "Keli'dan the Breaker", "single", {17377})
    -- [543] Hellfire Ramparts
    RegBoss(543, "Watchkeeper Gargolmar", "single", {17306})
    RegBoss(543, "Omor the Unscarred", "single", {17308})
    RegBoss(543, "Vazruden the Herald", "all", {17537, 17536})
    -- [544] Magtheridon's Lair
    RegBoss(544, "Magtheridon", "single", {17257})
    -- [545] The Steamvault
    RegBoss(545, "Hydromancer Thespia", "single", {17797})
    RegBoss(545, "Mekgineer Steamrigger", "single", {17796})
    RegBoss(545, "Warlord Kalithresh", "single", {17798})
    -- [546] The Underbog
    RegBoss(546, "Hungarfen", "single", {17770})
    RegBoss(546, "Ghaz'an", "single", {18105})
    RegBoss(546, "Swamplord Musel'ek", "single", {17826})
    RegBoss(546, "The Black Stalker", "single", {17882})
    -- [547] The Slave Pens
    RegBoss(547, "Mennu the Betrayer", "single", {17941})
    RegBoss(547, "Rokmar the Crackler", "single", {17991})
    RegBoss(547, "Quagmirran", "single", {17942})
    -- [548] Serpentshrine Cavern
    RegBoss(548, "Hydross the Unstable", "single", {21216})
    RegBoss(548, "The Lurker Below", "single", {21217})
    RegBoss(548, "Leotheras the Blind", "single", {21215})
    RegBoss(548, "Fathom-Lord Karathress", "single", {21214})
    RegBoss(548, "Morogrim Tidewalker", "single", {21213})
    RegBoss(548, "Lady Vashj", "single", {21212})
    -- [550] Tempest Keep
    RegBoss(550, "Al'ar", "single", {19514})
    RegBoss(550, "Void Reaver", "single", {19516})
    RegBoss(550, "High Astromancer Solarian", "single", {18805})
    RegBoss(550, "Kael'thas Sunstrider", "single", {19622})
    -- [552] The Arcatraz
    RegBoss(552, "Zereketh the Unbound", "single", {20870})
    RegBoss(552, "Dalliah the Doomsayer", "single", {20885})
    RegBoss(552, "Wrath-Scryer Soccothrates", "single", {20886})
    RegBoss(552, "Harbinger Skyriss", "single", {20912})
    -- [553] The Botanica
    RegBoss(553, "Commander Sarannis", "single", {17976})
    RegBoss(553, "High Botanist Freywinn", "single", {17975})
    RegBoss(553, "Thorngrin the Tender", "single", {17978})
    RegBoss(553, "Laj", "single", {17980})
    RegBoss(553, "Warp Splinter", "single", {17977})
    -- [554] The Mechanar
    RegBoss(554, "Mechano-Lord Capacitus", "single", {19219})
    RegBoss(554, "Nethermancer Sepethrea", "single", {19221})
    RegBoss(554, "Pathaleon the Calculator", "single", {19220})
    -- [555] Shadow Labyrinth
    RegBoss(555, "Ambassador Hellmaw", "single", {18731})
    RegBoss(555, "Blackheart the Inciter", "single", {18667})
    RegBoss(555, "Grandmaster Vorpil", "single", {18732})
    RegBoss(555, "Murmur", "single", {18708})
    -- [556] Sethekk Halls
    RegBoss(556, "Darkweaver Syth", "single", {18472})
    RegBoss(556, "Anzu", "single", {23035})
    RegBoss(556, "Talon King Ikiss", "single", {18473})
    -- [557] Mana-Tombs
    RegBoss(557, "Pandemonius", "single", {18341})
    RegBoss(557, "Tavarok", "single", {18343})
    RegBoss(557, "Nexus-Prince Shaffar", "single", {18344})
    -- [558] Auchenai Crypts
    RegBoss(558, "Shirrak the Dead Watcher", "single", {18371})
    RegBoss(558, "Exarch Maladaar", "single", {18373})
    -- [560] Old Hillsbrad Foothills
    RegBoss(560, "Lieutenant Drake", "single", {17848})
    RegBoss(560, "Captain Skarloc", "single", {17862})
    RegBoss(560, "Epoch Hunter", "single", {18096})
    -- [564] Black Temple
    RegBoss(564, "High Warlord Naj'entus", "single", {22887})
    RegBoss(564, "Supremus", "single", {22898})
    RegBoss(564, "Shade of Akama", "single", {22841})
    RegBoss(564, "Teron Gorefiend", "single", {22871})
    RegBoss(564, "Gurtogg Bloodboil", "single", {22948})
    RegBoss(564, "Reliquary of Souls", "any", {23418, 23419, 23420}, {23420})
    RegBoss(564, "Mother Shahraz", "single", {22947})
    RegBoss(564, "The Illidari Council", "any", {22949, 22950, 22951, 22952, 23426}, {22949, 22950, 22951, 22952})
    RegBoss(564, "Illidan Stormrage", "single", {22917})
    -- [565] Gruul's Lair
    RegBoss(565, "High King Maulgar", "any", {18831, 18832, 18834, 18835, 18836}, {18831})
    RegBoss(565, "Gruul the Dragonkiller", "single", {19044})
    -- [568] Zul'Aman
    RegBoss(568, "Nalorakk", "single", {23576})
    RegBoss(568, "Akil'zon", "single", {23574})
    RegBoss(568, "Jan'alai", "single", {23578})
    RegBoss(568, "Halazzi", "single", {23577})
    RegBoss(568, "Hex Lord Malacrass", "single", {24239})
    RegBoss(568, "Zul'jin", "single", {23863})
    -- [574] Utgarde Keep
    RegBoss(574, "Prince Keleseth", "single", {23953})
    RegBoss(574, "Skarvald & Dalronn", "all", {24200, 24201})
    RegBoss(574, "Ingvar the Plunderer", "single", {23954})
end
LoadBossBatch2()

local function LoadBossBatch3()
    -- [575] Utgarde Pinnacle
    RegBoss(575, "Svala Sorrowgrave", "single", {26668})
    RegBoss(575, "Gortok Palehoof", "single", {26687})
    RegBoss(575, "Skadi the Ruthless", "single", {26693})
    RegBoss(575, "King Ymiron", "single", {26861})
    -- [576] The Nexus
    RegBoss(576, "Commander Stoutbeard", "single", {26796})
    RegBoss(576, "Commander Kolurg", "single", {26798})
    RegBoss(576, "Grand Magus Telestra", "single", {26731})
    RegBoss(576, "Anomalus", "single", {26763})
    RegBoss(576, "Ormorok the Tree-Shaper", "single", {26794})
    RegBoss(576, "Keristrasza", "single", {26723})
    -- [578] The Oculus
    RegBoss(578, "Drakos the Interrogator", "single", {27654})
    RegBoss(578, "Varos Cloudstrider", "single", {27447})
    RegBoss(578, "Mage-Lord Urom", "single", {27655})
    RegBoss(578, "Ley-Guardian Eregos", "single", {27656})
    -- [580] Sunwell Plateau
    RegBoss(580, "Kalecgos", "any", {24850, 24892}, {24892})
    RegBoss(580, "Brutallus", "single", {24882})
    RegBoss(580, "Felmyst", "single", {25038})
    RegBoss(580, "The Eredar Twins", "all", {25165, 25166})
    RegBoss(580, "M'uru", "any", {25741, 25840}, {25840})
    RegBoss(580, "Kil'jaeden", "single", {25315})
    -- [585] Magisters' Terrace
    RegBoss(585, "Selin Fireheart", "single", {24723})
    RegBoss(585, "Vexallus", "single", {24744})
    RegBoss(585, "Priestess Delrissa", "single", {24560})
    RegBoss(585, "Kael'thas Sunstrider", "single", {24664})
    -- [595] The Culling of Stratholme
    RegBoss(595, "Meathook", "single", {26529})
    RegBoss(595, "Salramm the Fleshcrafter", "single", {26530})
    RegBoss(595, "Chrono-Lord Epoch", "single", {26532})
    RegBoss(595, "Mal'Ganis", "single", {26533})
    -- [599] Halls of Stone
    RegBoss(599, "Krystallus", "single", {27977})
    RegBoss(599, "Maiden of Grief", "single", {27975})
    RegBoss(599, "Tribunal of Ages", "event", {})
    RegBoss(599, "Sjonnir the Ironshaper", "single", {27978})
    -- [600] Drak'Tharon Keep
    RegBoss(600, "Trollgore", "single", {26630})
    RegBoss(600, "Novos the Summoner", "single", {26631})
    RegBoss(600, "King Dred", "single", {27483})
    RegBoss(600, "The Prophet Tharon'ja", "single", {26632})
    -- [601] Azjol-Nerub
    RegBoss(601, "Krik'thir the Gatewatcher", "single", {28684})
    RegBoss(601, "Hadronox", "single", {28921})
    RegBoss(601, "Anub'arak", "single", {29120})
    -- [602] Halls of Lightning
    RegBoss(602, "General Bjarngrim", "single", {28586})
    RegBoss(602, "Volkhan", "single", {28587})
    RegBoss(602, "Ionar", "single", {28546})
    RegBoss(602, "Loken", "single", {28923})
    -- [603] Ulduar
    RegBoss(603, "Flame Leviathan", "single", {33113})
    RegBoss(603, "Ignis the Furnace Master", "single", {33118})
    RegBoss(603, "Razorscale", "single", {33186})
    RegBoss(603, "XT-002 Deconstructor", "single", {33293})
    RegBoss(603, "Assembly of Iron", "all", {32867, 32927, 32857})
    RegBoss(603, "Kologarn", "single", {32930})
    RegBoss(603, "Auriaya", "single", {33515})
    RegBoss(603, "Hodir", "single", {32845})
    RegBoss(603, "Thorim", "single", {32865})
    RegBoss(603, "Freya", "any", {32906, 32913, 32914, 32915}, {32906})
    RegBoss(603, "Mimiron", "all", {33350, 33432, 33651, 33670}, {33432, 33651, 33670})
    RegBoss(603, "General Vezax", "single", {33271})
    RegBoss(603, "Yogg-Saron", "any", {33288, 33134, 33890}, {33288})
    RegBoss(603, "Algalon the Observer", "single", {32871})
    -- [604] Gundrak
    RegBoss(604, "Slad'ran", "single", {29304})
    RegBoss(604, "Drakkari Colossus", "any", {29307, 29573}, {29307})
    RegBoss(604, "Moorabi", "single", {29305})
    RegBoss(604, "Eck the Ferocious", "single", {29932})
    RegBoss(604, "Gal'darah", "single", {29306})
    -- [608] The Violet Hold
    RegBoss(608, "Lavanthor", "single", {29312})
    RegBoss(608, "Moragg", "single", {29316})
    RegBoss(608, "Erekem", "single", {29315})
    RegBoss(608, "Ichoron", "single", {29313})
    RegBoss(608, "Xevozz", "single", {29266})
    RegBoss(608, "Zuramat the Obliterator", "single", {29314})
    RegBoss(608, "Cyanigosa", "single", {31134})
    -- [615] The Obsidian Sanctum
    RegBoss(615, "Sartharion", "single", {28860})
    -- [616] The Eye of Eternity
    RegBoss(616, "Malygos", "single", {28859})
    -- [619] Ahn'kahet: The Old Kingdom
    RegBoss(619, "Elder Nadox", "single", {29309})
    RegBoss(619, "Prince Taldaram", "single", {29308})
    RegBoss(619, "Jedoga Shadowseeker", "single", {29310})
    RegBoss(619, "Amanitar", "single", {30258})
    RegBoss(619, "Herald Volazj", "single", {29311})
    -- [624] Vault of Archavon
    RegBoss(624, "Archavon the Stone Watcher", "single", {31125})
    RegBoss(624, "Emalon the Storm Watcher", "single", {33993})
    RegBoss(624, "Koralon the Flame Watcher", "single", {35013})
    RegBoss(624, "Toravon the Ice Watcher", "single", {38433})
    -- [631] Icecrown Citadel
    RegBoss(631, "Lord Marrowgar", "single", {36612})
    RegBoss(631, "Lady Deathwhisper", "single", {36855})
    RegBoss(631, "Icecrown Gunship Battle", "event", {36948, 36939}, {})
    RegBoss(631, "Deathbringer Saurfang", "single", {37813})
    RegBoss(631, "Festergut", "single", {36626})
    RegBoss(631, "Rotface", "single", {36627})
    RegBoss(631, "Professor Putricide", "single", {36678})
    RegBoss(631, "Blood Prince Council", "any", {37970, 37972, 37973})
    RegBoss(631, "Blood-Queen Lana'thel", "single", {37955})
    RegBoss(631, "Valithria Dreamwalker", "event", {36789}, {})
    RegBoss(631, "Sindragosa", "single", {36853})
    RegBoss(631, "The Lich King", "single", {36597})
    -- [632] The Forge of Souls
    RegBoss(632, "Bronjahm", "single", {36497})
    RegBoss(632, "Devourer of Souls", "single", {36502})
    -- [649] Trial of the Crusader
    RegBoss(649, "Beasts of Northrend", "any", {34796, 35144, 34799, 34797}, {34797})
    RegBoss(649, "Lord Jaraxxus", "single", {34780})
    RegBoss(649, "Faction Champions", "event", {34453, 34454, 34455, 34456, 34458, 34450, 34451, 34460, 34461, 34463, 34465, 34466, 34467, 34468, 34469, 34470, 34471, 34472, 34473, 34474, 34475}, {})
    RegBoss(649, "Twin Val'kyr", "any", {34496, 34497})
    RegBoss(649, "Anub'arak", "single", {34564})
    -- [650] Trial of the Champion
    RegBoss(650, "Grand Champions", "event", {35572, 35569, 35571, 35570, 35617, 34705, 34702, 34657, 34703, 34701})
    RegBoss(650, "Eadric the Pure", "single", {35119})
    RegBoss(650, "Argent Confessor Paletress", "single", {34928})
    RegBoss(650, "The Black Knight", "single", {35451})
    -- [658] Pit of Saron
    RegBoss(658, "Forgemaster Garfrost", "single", {36494})
    RegBoss(658, "Krick & Ick", "any", {36476, 36477})
    RegBoss(658, "Scourgelord Tyrannus", "single", {36658})
    -- [668] Halls of Reflection
    RegBoss(668, "Falric", "single", {38112})
    RegBoss(668, "Marwyn", "single", {38113})
    RegBoss(668, "The Lich King", "event", {36954}, {})
    -- [724] The Ruby Sanctum
    RegBoss(724, "Baltharus the Warborn", "single", {39751})
    RegBoss(724, "Saviana Ragefire", "single", {39747})
    RegBoss(724, "General Zarithrian", "single", {39746})
    RegBoss(724, "Halion", "any", {39863, 40142})
end
LoadBossBatch3()

local function LoadEncounterAliases()
    do local mk = EncMapKey(603, "assembly of iron"); if not ENCOUNTERS[mk] then local e = { map = 603, enc = "assembly of iron", canon = "Assembly of Iron", rule = "all", killIds = {32867, 32927, 32857}, memberIds = {32867, 32927, 32857} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["assembly of iron"] == nil then ENCOUNTER_BY_KEY["assembly of iron"] = e end end end
    do local mk = EncMapKey(329, "baron rivendare"); if not ENCOUNTERS[mk] then local e = { map = 329, enc = "baron rivendare", canon = "Baron Rivendare", rule = "any", killIds = {10440}, memberIds = {10440} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["baron rivendare"] == nil then ENCOUNTER_BY_KEY["baron rivendare"] = e end end end
    do local mk = EncMapKey(649, "beasts of northrend"); if not ENCOUNTERS[mk] then local e = { map = 649, enc = "beasts of northrend", canon = "Beasts of Northrend", rule = "any", killIds = {34797}, memberIds = {34796, 35144, 34799, 34797} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["beasts of northrend"] == nil then ENCOUNTER_BY_KEY["beasts of northrend"] = e end end end
    do local mk = EncMapKey(631, "blood council"); if not ENCOUNTERS[mk] then local e = { map = 631, enc = "blood council", canon = "Blood Council", rule = "any", killIds = {37970, 37972, 37973}, memberIds = {37970, 37972, 37973} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["blood council"] == nil then ENCOUNTER_BY_KEY["blood council"] = e end end end
    do local mk = EncMapKey(631, "blood prince council"); if not ENCOUNTERS[mk] then local e = { map = 631, enc = "blood prince council", canon = "Blood Prince Council", rule = "any", killIds = {37970, 37972, 37973}, memberIds = {37970, 37972, 37973} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["blood prince council"] == nil then ENCOUNTER_BY_KEY["blood prince council"] = e end end end
    do local mk = EncMapKey(531, "bug trio"); if not ENCOUNTERS[mk] then local e = { map = 531, enc = "bug trio", canon = "Bug Trio", rule = "all", killIds = {15511, 15543, 15544}, memberIds = {15511, 15543, 15544} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["bug trio"] == nil then ENCOUNTER_BY_KEY["bug trio"] = e end end end
    do local mk = EncMapKey(580, "eredar twins"); if not ENCOUNTERS[mk] then local e = { map = 580, enc = "eredar twins", canon = "Eredar Twins", rule = "all", killIds = {25165, 25166}, memberIds = {25165, 25166} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["eredar twins"] == nil then ENCOUNTER_BY_KEY["eredar twins"] = e end end end
    do local mk = EncMapKey(533, "four horsemen"); if not ENCOUNTERS[mk] then local e = { map = 533, enc = "four horsemen", canon = "Four Horsemen", rule = "all", killIds = {16063, 16064, 16065, 30549}, memberIds = {16063, 16064, 16065, 30549} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["four horsemen"] == nil then ENCOUNTER_BY_KEY["four horsemen"] = e end end end
    do local mk = EncMapKey(603, "freya"); if not ENCOUNTERS[mk] then local e = { map = 603, enc = "freya", canon = "Freya", rule = "any", killIds = {32906}, memberIds = {32906, 32913, 32914, 32915} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["freya"] == nil then ENCOUNTER_BY_KEY["freya"] = e end end end
    do local mk = EncMapKey(565, "high king maulgar"); if not ENCOUNTERS[mk] then local e = { map = 565, enc = "high king maulgar", canon = "High King Maulgar", rule = "any", killIds = {18831}, memberIds = {18831, 18832, 18834, 18835, 18836} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["high king maulgar"] == nil then ENCOUNTER_BY_KEY["high king maulgar"] = e end end end
    do local mk = EncMapKey(564, "illidari council"); if not ENCOUNTERS[mk] then local e = { map = 564, enc = "illidari council", canon = "Illidari Council", rule = "any", killIds = {22949, 22950, 22951, 22952}, memberIds = {22949, 22950, 22951, 22952, 23426} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["illidari council"] == nil then ENCOUNTER_BY_KEY["illidari council"] = e end end end
    do local mk = EncMapKey(603, "iron council"); if not ENCOUNTERS[mk] then local e = { map = 603, enc = "iron council", canon = "Iron Council", rule = "all", killIds = {32867, 32927, 32857}, memberIds = {32867, 32927, 32857} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["iron council"] == nil then ENCOUNTER_BY_KEY["iron council"] = e end end end
    do local mk = EncMapKey(580, "kalecgos"); if not ENCOUNTERS[mk] then local e = { map = 580, enc = "kalecgos", canon = "Kalecgos", rule = "any", killIds = {24892}, memberIds = {24850, 24892} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["kalecgos"] == nil then ENCOUNTER_BY_KEY["kalecgos"] = e end end end
    do local mk = EncMapKey(658, "krick & ick"); if not ENCOUNTERS[mk] then local e = { map = 658, enc = "krick & ick", canon = "Krick & Ick", rule = "any", killIds = {36476, 36477}, memberIds = {36476, 36477} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["krick & ick"] == nil then ENCOUNTER_BY_KEY["krick & ick"] = e end end end
    do local mk = EncMapKey(329, "lord aurius rivendare"); if not ENCOUNTERS[mk] then local e = { map = 329, enc = "lord aurius rivendare", canon = "Lord Aurius Rivendare", rule = "any", killIds = {10440}, memberIds = {10440} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["lord aurius rivendare"] == nil then ENCOUNTER_BY_KEY["lord aurius rivendare"] = e end end end
    do local mk = EncMapKey(189, "mograine and whitemane"); if not ENCOUNTERS[mk] then local e = { map = 189, enc = "mograine and whitemane", canon = "Mograine and Whitemane", rule = "all", killIds = {3976, 3977}, memberIds = {3976, 3977} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["mograine and whitemane"] == nil then ENCOUNTER_BY_KEY["mograine and whitemane"] = e end end end
    do local mk = EncMapKey(532, "opera event"); if not ENCOUNTERS[mk] then local e = { map = 532, enc = "opera event", canon = "Opera Event", rule = "any", killIds = {17521, 17533, 17534, 18168}, memberIds = {17521, 17533, 17534, 18168} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["opera event"] == nil then ENCOUNTER_BY_KEY["opera event"] = e end end end
    do local mk = EncMapKey(532, "opera hall"); if not ENCOUNTERS[mk] then local e = { map = 532, enc = "opera hall", canon = "Opera Hall", rule = "any", killIds = {17521, 17533, 17534, 18168}, memberIds = {17521, 17533, 17534, 18168} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["opera hall"] == nil then ENCOUNTER_BY_KEY["opera hall"] = e end end end
    do local mk = EncMapKey(564, "reliquary of souls"); if not ENCOUNTERS[mk] then local e = { map = 564, enc = "reliquary of souls", canon = "Reliquary of Souls", rule = "any", killIds = {23420}, memberIds = {23418, 23419, 23420} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["reliquary of souls"] == nil then ENCOUNTER_BY_KEY["reliquary of souls"] = e end end end
    do local mk = EncMapKey(230, "ring of law"); if not ENCOUNTERS[mk] then local e = { map = 230, enc = "ring of law", canon = "Ring of Law", rule = "any", killIds = {9027, 9028, 9029, 9030, 9031, 9032}, memberIds = {9027, 9028, 9029, 9030, 9031, 9032} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["ring of law"] == nil then ENCOUNTER_BY_KEY["ring of law"] = e end end end
    do local mk = EncMapKey(564, "shade of akama"); if not ENCOUNTERS[mk] then local e = { map = 564, enc = "shade of akama", canon = "Shade of Akama", rule = "any", killIds = {22841}, memberIds = {22841} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["shade of akama"] == nil then ENCOUNTER_BY_KEY["shade of akama"] = e end end end
    do local mk = EncMapKey(531, "silithid royalty"); if not ENCOUNTERS[mk] then local e = { map = 531, enc = "silithid royalty", canon = "Silithid Royalty", rule = "all", killIds = {15511, 15543, 15544}, memberIds = {15511, 15543, 15544} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["silithid royalty"] == nil then ENCOUNTER_BY_KEY["silithid royalty"] = e end end end
    do local mk = EncMapKey(574, "skarvald & dalronn"); if not ENCOUNTERS[mk] then local e = { map = 574, enc = "skarvald & dalronn", canon = "Skarvald & Dalronn", rule = "all", killIds = {24200, 24201}, memberIds = {24200, 24201} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["skarvald & dalronn"] == nil then ENCOUNTER_BY_KEY["skarvald & dalronn"] = e end end end
    do local mk = EncMapKey(649, "the beasts of northrend"); if not ENCOUNTERS[mk] then local e = { map = 649, enc = "the beasts of northrend", canon = "The Beasts of Northrend", rule = "any", killIds = {34797}, memberIds = {34796, 35144, 34799, 34797} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the beasts of northrend"] == nil then ENCOUNTER_BY_KEY["the beasts of northrend"] = e end end end
    do local mk = EncMapKey(531, "the bug family"); if not ENCOUNTERS[mk] then local e = { map = 531, enc = "the bug family", canon = "The Bug Family", rule = "all", killIds = {15511, 15543, 15544}, memberIds = {15511, 15543, 15544} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the bug family"] == nil then ENCOUNTER_BY_KEY["the bug family"] = e end end end
    do local mk = EncMapKey(580, "the eredar twins"); if not ENCOUNTERS[mk] then local e = { map = 580, enc = "the eredar twins", canon = "The Eredar Twins", rule = "all", killIds = {25165, 25166}, memberIds = {25165, 25166} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the eredar twins"] == nil then ENCOUNTER_BY_KEY["the eredar twins"] = e end end end
    do local mk = EncMapKey(533, "the four horsemen"); if not ENCOUNTERS[mk] then local e = { map = 533, enc = "the four horsemen", canon = "The Four Horsemen", rule = "all", killIds = {16063, 16064, 16065, 30549}, memberIds = {16063, 16064, 16065, 30549} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the four horsemen"] == nil then ENCOUNTER_BY_KEY["the four horsemen"] = e end end end
    do local mk = EncMapKey(564, "the illidari council"); if not ENCOUNTERS[mk] then local e = { map = 564, enc = "the illidari council", canon = "The Illidari Council", rule = "any", killIds = {22949, 22950, 22951, 22952}, memberIds = {22949, 22950, 22951, 22952, 23426} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the illidari council"] == nil then ENCOUNTER_BY_KEY["the illidari council"] = e end end end
    do local mk = EncMapKey(603, "the iron council"); if not ENCOUNTERS[mk] then local e = { map = 603, enc = "the iron council", canon = "The Iron Council", rule = "all", killIds = {32867, 32927, 32857}, memberIds = {32867, 32927, 32857} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the iron council"] == nil then ENCOUNTER_BY_KEY["the iron council"] = e end end end
    do local mk = EncMapKey(230, "the seven"); if not ENCOUNTERS[mk] then local e = { map = 230, enc = "the seven", canon = "The Seven", rule = "any", killIds = {9039}, memberIds = {9035, 9034, 9036, 9037, 9038, 9039, 9040} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the seven"] == nil then ENCOUNTER_BY_KEY["the seven"] = e end end end
    do local mk = EncMapKey(531, "the twin emperors"); if not ENCOUNTERS[mk] then local e = { map = 531, enc = "the twin emperors", canon = "The Twin Emperors", rule = "any", killIds = {15275, 15276}, memberIds = {15275, 15276} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the twin emperors"] == nil then ENCOUNTER_BY_KEY["the twin emperors"] = e end end end
    do local mk = EncMapKey(649, "the twin val'kyr"); if not ENCOUNTERS[mk] then local e = { map = 649, enc = "the twin val'kyr", canon = "The Twin Val'kyr", rule = "any", killIds = {34496, 34497}, memberIds = {34496, 34497} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["the twin val'kyr"] == nil then ENCOUNTER_BY_KEY["the twin val'kyr"] = e end end end
    do local mk = EncMapKey(531, "twin emperors"); if not ENCOUNTERS[mk] then local e = { map = 531, enc = "twin emperors", canon = "Twin Emperors", rule = "any", killIds = {15275, 15276}, memberIds = {15275, 15276} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["twin emperors"] == nil then ENCOUNTER_BY_KEY["twin emperors"] = e end end end
    do local mk = EncMapKey(649, "twin val'kyr"); if not ENCOUNTERS[mk] then local e = { map = 649, enc = "twin val'kyr", canon = "Twin Val'kyr", rule = "any", killIds = {34496, 34497}, memberIds = {34496, 34497} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["twin val'kyr"] == nil then ENCOUNTER_BY_KEY["twin val'kyr"] = e end end end
    do local mk = EncMapKey(649, "twin valkyr"); if not ENCOUNTERS[mk] then local e = { map = 649, enc = "twin valkyr", canon = "Twin Valkyr", rule = "any", killIds = {34496, 34497}, memberIds = {34496, 34497} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["twin valkyr"] == nil then ENCOUNTER_BY_KEY["twin valkyr"] = e end end end
    do local mk = EncMapKey(229, "warchief rend blackhand"); if not ENCOUNTERS[mk] then local e = { map = 229, enc = "warchief rend blackhand", canon = "Warchief Rend Blackhand", rule = "any", killIds = {10429}, memberIds = {10429, 10339} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["warchief rend blackhand"] == nil then ENCOUNTER_BY_KEY["warchief rend blackhand"] = e end end end
    do local mk = EncMapKey(603, "yogg-saron"); if not ENCOUNTERS[mk] then local e = { map = 603, enc = "yogg-saron", canon = "Yogg-Saron", rule = "any", killIds = {33288}, memberIds = {33134, 33890, 33288} }; ENCOUNTERS[mk] = e; if ENCOUNTER_BY_KEY["yogg-saron"] == nil then ENCOUNTER_BY_KEY["yogg-saron"] = e end end end
end
LoadEncounterAliases()

-- Verified WotLK 3.3.5a training dummy NPC entry IDs.
local DUMMY_NPCS = {
    [31144] = true, [31146] = true, [32541] = true, [32542] = true, [32543] = true, [32545] = true, [32546] = true, [32547] = true, [32666] = true, [32667] = true,
}
Locale.DUMMY_NPCS = DUMMY_NPCS

local SPIRIT_WOLF_NPCS = { [29264] = true }
Locale.SPIRIT_WOLF_NPCS = SPIRIT_WOLF_NPCS

-- Major cooldown spell IDs (Timeline Major CDs lane; names resolved via GetSpellInfo).
local MAJOR_CD_IDS = {
    [13750] = "adrenaline rush",
    [12042] = "arcane power",
    [31884] = "avenging wrath",
    [50334] = "berserk",
    [26297] = "berserking",
    [19574] = "bestial wrath",
    [13877] = "blade flurry",
    [46924] = "bladestorm",
    [20572] = "blood fury", [33697] = "blood fury", [33702] = "blood fury",
    [2825] = "bloodlust",
    [11129] = "combustion", [28682] = "combustion",
    [49028] = "dancing rune weapon",
    [12292] = "death wish",
    [1061908] = "echoed fury",
    [16166] = "elemental mastery", [64701] = "elemental mastery",
    [51533] = "feral spirit",
    [32182] = "heroism",
    [54758] = "hyperspeed acceleration",
    [49016] = "hysteria",
    [12472] = "icy veins",
    [51690] = "killing spree",
    [47241] = "metamorphosis", [59672] = "metamorphosis",
    [10060] = "power infusion",
    [3045] = "rapid fire",
    [1719] = "recklessness",
    [51713] = "shadow dance",
    [34433] = "shadowfiend",
    [30823] = "shamanistic rage",
    [48505] = "starfall", [53199] = "starfall", [53200] = "starfall", [53201] = "starfall",
    [49206] = "summon gargoyle",
    [5217] = "tiger's fury", [6793] = "tiger's fury", [9845] = "tiger's fury", [9846] = "tiger's fury", [50212] = "tiger's fury", [50213] = "tiger's fury",
    [51271] = "unbreakable armor",
}
Locale.MAJOR_CD_IDS = MAJOR_CD_IDS

-- Burst cooldown spell IDs (Recorder burst windows; preserves custom Ebonhold IDs).
local BURST_SPELL_IDS = {
    [32182] = "Heroism",
    [2825] = "Bloodlust",
    [30823] = "Shamanistic Rage",
    [51533] = "Feral Spirit",
    [16166] = "Elemental Mastery",
    [64701] = "Elemental Mastery",
    [26297] = "Berserking",
    [20572] = "Blood Fury",
    [33697] = "Blood Fury",
    [33702] = "Blood Fury",
    [54758] = "Hyperspeed Acceleration",
    [12472] = "Icy Veins",
    [12042] = "Arcane Power",
    [11129] = "Combustion",
    [28682] = "Combustion",
    [31884] = "Avenging Wrath",
    [13750] = "Adrenaline Rush",
    [51713] = "Shadow Dance",
    [12292] = "Death Wish",
    [1719] = "Recklessness",
    [47241] = "Metamorphosis",
    [59672] = "Metamorphosis",
    [50334] = "Berserk",
    [48505] = "Starfall",
    [53199] = "Starfall",
    [53200] = "Starfall",
    [53201] = "Starfall",
    [3045] = "Rapid Fire",
    [19574] = "Bestial Wrath",
    [10060] = "Power Infusion",
    [49016] = "Hysteria",
    [51271] = "Unbreakable Armor",
    [1061908] = "Echoed Fury",
}
Locale.BURST_SPELL_IDS = BURST_SPELL_IDS

-- Shaman tracked CDs & core spells (all WotLK 3.3.5a ranks + Ebonhold custom shock IDs).
local SHAMAN_SPELLS = {
    { canon = "Flame Shock", tracked = true, repId = 49233, ids = {8050, 8052, 8053, 10447, 10448, 29228, 25457, 49232, 49233, 92013} },
    { canon = "Stormstrike", tracked = true, repId = 17364, ids = {17364} },
    { canon = "Lava Lash", tracked = true, repId = 60103, ids = {60103} },
    { canon = "Earth Shock", tracked = true, repId = 49231, ids = {8042, 8044, 8045, 8046, 10412, 10413, 10414, 25454, 49230, 49231, 92015} },
    { canon = "Feral Spirit", tracked = true, repId = 51533, ids = {51533} },
    { canon = "Shamanistic Rage", tracked = true, repId = 30823, ids = {30823} },
    { canon = "Fire Elemental Totem", tracked = true, repId = 2894, ids = {2894} },
    { canon = "Heroism", tracked = true, repId = 32182, ids = {32182} },
    { canon = "Bloodlust", tracked = true, repId = 2825, ids = {2825} },
    { canon = "Lightning Bolt", tracked = false, repId = 49238, ids = {403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208, 25448, 25449, 49237, 49238} },
}
local SHAMAN_ID_TO_CANON = {}
local SHAMAN_RANK_SETS = {}
for i = 1, #SHAMAN_SPELLS do
    local e = SHAMAN_SPELLS[i]
    local rset = {}
    for j = 1, #e.ids do
        local sid = e.ids[j]
        rset[sid] = true
        if e.tracked then SHAMAN_ID_TO_CANON[sid] = e.canon end
    end
    SHAMAN_RANK_SETS[e.canon] = rset
end
Locale.SHAMAN_SPELLS = SHAMAN_SPELLS

-- Weapon imbue & poison spell IDs (all WotLK ranks for Shaman imbues + Rogue poison reps).
local IMBUE_SPELL_TO_CANON = {
    [8232] = "Windfury Weapon", [8235] = "Windfury Weapon", [10486] = "Windfury Weapon", [16362] = "Windfury Weapon", [25505] = "Windfury Weapon", [58801] = "Windfury Weapon", [58803] = "Windfury Weapon", [58804] = "Windfury Weapon",
    [8024] = "Flametongue Weapon", [8027] = "Flametongue Weapon", [8030] = "Flametongue Weapon", [16339] = "Flametongue Weapon", [16341] = "Flametongue Weapon", [16342] = "Flametongue Weapon", [25489] = "Flametongue Weapon", [58785] = "Flametongue Weapon", [58789] = "Flametongue Weapon", [58790] = "Flametongue Weapon",
    [8033] = "Frostbrand Weapon", [8038] = "Frostbrand Weapon", [10456] = "Frostbrand Weapon", [16355] = "Frostbrand Weapon", [16356] = "Frostbrand Weapon", [25500] = "Frostbrand Weapon", [58794] = "Frostbrand Weapon", [58795] = "Frostbrand Weapon", [58796] = "Frostbrand Weapon",
    [51730] = "Earthliving Weapon", [51988] = "Earthliving Weapon", [51991] = "Earthliving Weapon", [51992] = "Earthliving Weapon", [51993] = "Earthliving Weapon", [51994] = "Earthliving Weapon",
    [8017] = "Rockbiter Weapon", [8018] = "Rockbiter Weapon", [8019] = "Rockbiter Weapon", [10399] = "Rockbiter Weapon", [16314] = "Rockbiter Weapon", [16315] = "Rockbiter Weapon", [16316] = "Rockbiter Weapon", [25479] = "Rockbiter Weapon", [25485] = "Rockbiter Weapon",
}
local IMBUE_REP_IDS = {
    { id = 58804, canon = "Windfury Weapon" },
    { id = 58790, canon = "Flametongue Weapon" },
    { id = 58796, canon = "Frostbrand Weapon" },
    { id = 51994, canon = "Earthliving Weapon" },
    { id = 25485, canon = "Rockbiter Weapon" },
    { id = 2818, canon = "Deadly Poison" },
    { id = 8679, canon = "Instant Poison" },
    { id = 13218, canon = "Wound Poison" },
    { id = 3408, canon = "Crippling Poison" },
    { id = 5761, canon = "Mind-numbing Poison" },
    { id = 26785, canon = "Anesthetic Poison" },
}
Locale.IMBUE_SPELL_TO_CANON = IMBUE_SPELL_TO_CANON

-- Representative WotLK 3.3.5a spell IDs for dynamic GetSpellInfo() shield name localization.
local SHIELD_REP_SPELLS = {
    { id = 48066, desc = { prio = 3, dur = 30 } }, -- power word: shield
    { id = 47753, desc = { prio = 2, dur = 12 } }, -- divine aegis
    { id = 58597, desc = { prio = 2, dur = 6 } }, -- sacred shield
    { id = 64413, desc = { prio = 2, dur = 15 } }, -- protection of ancient kings
    { id = 64411, desc = { prio = 2, dur = 15 } }, -- blessing of ancient kings
    { id = 62606, desc = { prio = 2, dur = 10, school = 0x01 } }, -- savage defense
    { id = 43039, desc = { prio = 3, dur = 60 } }, -- ice barrier
    { id = 43020, desc = { prio = 3, dur = 60 } }, -- mana shield
    { id = 43010, desc = { prio = 1, dur = 30, school = 0x04 } }, -- fire ward
    { id = 43012, desc = { prio = 1, dur = 30, school = 0x10 } }, -- frost ward
    { id = 47891, desc = { prio = 1, dur = 30, school = 0x20 } }, -- shadow ward
    { id = 47986, desc = { prio = 3, dur = 30 } }, -- sacrifice
    { id = 48707, desc = { prio = 1, dur = 5, school = 0x7E } }, -- anti-magic shell
    { id = 51052, desc = { prio = 1, dur = 10, school = 0x7E } }, -- anti-magic zone
    { id = 53911, desc = { prio = 1, dur = 120, school = 0x04 } }, -- fire protection
    { id = 53913, desc = { prio = 1, dur = 120, school = 0x10 } }, -- frost protection
    { id = 53914, desc = { prio = 1, dur = 120, school = 0x08 } }, -- nature protection
    { id = 53915, desc = { prio = 1, dur = 120, school = 0x20 } }, -- shadow protection
    { id = 53910, desc = { prio = 1, dur = 120, school = 0x40 } }, -- arcane protection
    { id = 28537, desc = { prio = 1, dur = 120, school = 0x02 } }, -- holy protection
}

local EMERGENCY_EXIT_ID = 101781
Locale.EMERGENCY_EXIT_ID = EMERGENCY_EXIT_ID

-- Per-locale pack storage: base English rules always apply; non-English packs apply only when active
-- (except mapByName, which stays cross-locale so saved logs from any locale resolve mapId).
local mapByName = {}
local mapKeysDesc = {}
local mapKeysDirty = true
local localePacks = {}

local BASE_EN = {
    articles = { "the " },
    conjunctions = { " and " },
    unknownSentinels = { ["unknown"] = true, ["unknown entity"] = true },
    dummySubstrings = { "training dummy" },
    dummyExact = { ["practice dummy"] = true, ["target dummy"] = true },
    spiritWolves = { "spirit wolf" },
    emergencyExit = { "emergency exit" },
    imbues = {
        { pat = "windfury", canon = "Windfury Weapon" },
        { pat = "flametongue", canon = "Flametongue Weapon" },
        { pat = "frostbrand", canon = "Frostbrand Weapon" },
        { pat = "earthliving", canon = "Earthliving Weapon" },
        { pat = "rockbiter", canon = "Rockbiter Weapon" },
        { pat = "deadly poison", canon = "Deadly Poison" },
        { pat = "instant poison", canon = "Instant Poison" },
        { pat = "wound poison", canon = "Wound Poison" },
        { pat = "crippling poison", canon = "Crippling Poison" },
        { pat = "mind%-numbing poison", canon = "Mind-numbing Poison" },
        { pat = "anesthetic poison", canon = "Anesthetic Poison" },
        { pat = "sharpening stone", canon = "Sharpening Stone" },
        { pat = "weightstone", canon = "Weightstone" },
        { pat = "wizard oil", canon = "Wizard Oil" },
        { pat = "mana oil", canon = "Mana Oil" },
    },
    itemSkipPrefixes = {
        "^equip:", "^use:", "^set:", "^chance on hit:", "^socket bonus:", "^durability",
    },
    shields = {},
    tooltipTags = { tormented = true, magic = true, curse = true, disease = true, poison = true },
    tooltipNoise = {
        "^rank %d+$",
        "^%d[%d%., ]*[%a]+ remaining$",
        "^instant$",
        "^instant cast$",
        "^passive$",
        "^channeled$",
        "^melee range$",
        "^%d[%d%.,%- ]*yd range$",
        "^%d[%d%., ]*sec cast$",
        "^%d[%d%., ]*min cast$",
        "^%d[%d%., ]*[%a]+ cooldown$",
        "^%d[%d%., ]*%%?%s*base%s+mana$",
        "^%d[%d%., ]*%%?%s*mana$",
        "^%d[%d%., ]*%s+energy$",
        "^%d[%d%., ]*%s+rage$",
        "^%d[%d%., ]*%s+runic power$",
    },
    tooltipSpellOnlyNoise = {},
    tooltipUnitNoise = {
        "^%d[%d%., ]*[smhd]%s*$",
    },
    encounters = {},
}

local function AddMapAlias(mapId, rawName)
    if type(mapId) ~= "number" or type(rawName) ~= "string" then return end
    local k = Fold(rawName)
    if k ~= "" and not mapByName[k] then
        mapByName[k] = mapId
        mapKeysDirty = true
    end
end

for mid, info in pairs(MAPS) do
    AddMapAlias(mid, info.en)
    local bare = Fold(info.en):gsub("^the ", "")
    if bare ~= "" and not mapByName[bare] then
        mapByName[bare] = mid
        mapKeysDirty = true
    end
end
local EN_MAP_ALIASES = {
    { 36, "Deadmines" },
    { 34, "Stockade" },
    { 109, "Sunken Temple" },
    { 189, "Scarlet Monastery Graveyard" },
    { 189, "Scarlet Monastery Library" },
    { 189, "Scarlet Monastery Armory" },
    { 189, "Scarlet Monastery Cathedral" },
    { 209, "ZulFarrak" },
    { 229, "Lower Blackrock Spire" },
    { 229, "Upper Blackrock Spire" },
    { 269, "Opening of the Dark Portal" },
    { 531, "Ahn'Qiraj" },
    { 534, "Battle for Mount Hyjal" },
    { 550, "The Eye" },
    { 560, "Escape from Durnholde Keep" },
    { 585, "Magister's Terrace" },
    { 619, "Ahn'kahet" },
    { 595, "Old Stratholme" },
}
for i = 1, #EN_MAP_ALIASES do AddMapAlias(EN_MAP_ALIASES[i][1], EN_MAP_ALIASES[i][2]) end

local function ActivePack()
    local loc = ActiveLocale()
    return localePacks[loc]
end

local function AppendUnique(list, seen, val)
    if val and val ~= "" and not seen[val] then
        seen[val] = true
        list[#list + 1] = val
    end
end

function Locale.Register(code, data)
    if type(code) ~= "string" or type(data) ~= "table" then return end
    local pack = {
        articles = {}, conjunctions = {}, unknownSentinels = {},
        dummySubstrings = {}, dummyExact = {}, spiritWolves = {}, emergencyExit = {},
        imbues = {}, itemSkipPrefixes = {}, shields = {},
        tooltipTags = {}, tooltipNoise = {}, tooltipSpellOnlyNoise = {}, tooltipUnitNoise = {},
        encounters = {},
    }
    if type(data.articles) == "table" then
        local seen = {}
        for i = 1, #data.articles do
            local raw = data.articles[i]
            if type(raw) == "string" and raw ~= "" then
                -- Preserve trailing whitespace/apostrophe so 'la ' never matches 'lady'!
                local a = FoldRaw(raw):gsub("^%s+", "")
                if a ~= "" and (a:sub(-1) == " " or a:sub(-1) == "'") then
                    AppendUnique(pack.articles, seen, a)
                end
            end
        end
        table.sort(pack.articles, function(a, b) return #a > #b end)
    end
    if type(data.conjunctions) == "table" then
        local seen = {}
        for i = 1, #data.conjunctions do
            local raw = data.conjunctions[i]
            if type(raw) == "string" and raw ~= "" then
                -- Preserve word-boundary whitespace so ' et ' never splits 'betrayer' or 'sethekk'!
                local word = Fold(raw)
                if word ~= "" then AppendUnique(pack.conjunctions, seen, " " .. word .. " ") end
            end
        end
    end
    if type(data.maps) == "table" then
        for mid, names in pairs(data.maps) do
            if type(names) == "string" then
                AddMapAlias(mid, names)
            elseif type(names) == "table" then
                for i = 1, #names do AddMapAlias(mid, names[i]) end
            end
        end
    end
    if type(data.encounters) == "table" then
        for encKey, label in pairs(data.encounters) do
            pack.encounters[Fold(encKey)] = label
        end
    end
    if type(data.dummies) == "table" then
        local seen = {}
        for i = 1, #data.dummies do AppendUnique(pack.dummySubstrings, seen, Fold(data.dummies[i])) end
    end
    if type(data.dummyExact) == "table" then
        for i = 1, #data.dummyExact do
            local d = Fold(data.dummyExact[i])
            if d ~= "" then pack.dummyExact[d] = true end
        end
    end
    if type(data.spiritWolves) == "table" then
        local seen = {}
        for i = 1, #data.spiritWolves do AppendUnique(pack.spiritWolves, seen, Fold(data.spiritWolves[i])) end
    end
    if type(data.emergencyExit) == "table" then
        local seen = {}
        for i = 1, #data.emergencyExit do AppendUnique(pack.emergencyExit, seen, Fold(data.emergencyExit[i])) end
    end
    if type(data.unknownSentinels) == "table" then
        for i = 1, #data.unknownSentinels do
            local u = Fold(data.unknownSentinels[i])
            if u ~= "" then pack.unknownSentinels[u] = true end
        end
    end
    if type(data.imbues) == "table" then
        local seen = {}
        for i = 1, #data.imbues do
            local e = data.imbues[i]
            if type(e) == "table" and e.pat and e.canon then
                local fp = FoldPattern(e.pat)
                if fp and not seen[fp] then
                    seen[fp] = true
                    pack.imbues[#pack.imbues + 1] = { pat = fp, canon = e.canon }
                end
            end
        end
    end
    if type(data.itemSkipPrefixes) == "table" then
        local seen = {}
        for i = 1, #data.itemSkipPrefixes do AppendUnique(pack.itemSkipPrefixes, seen, FoldPattern(data.itemSkipPrefixes[i])) end
    end
    if type(data.shields) == "table" then
        for sname, desc in pairs(data.shields) do
            pack.shields[Fold(sname)] = desc
        end
    end
    if type(data.tooltipTags) == "table" then
        for i = 1, #data.tooltipTags do
            local t = Fold(data.tooltipTags[i])
            if t ~= "" then pack.tooltipTags[t] = true end
        end
    end
    if type(data.tooltipNoise) == "table" then
        local seen = {}
        for i = 1, #data.tooltipNoise do AppendUnique(pack.tooltipNoise, seen, FoldPattern(data.tooltipNoise[i])) end
    end
    if type(data.tooltipSpellOnlyNoise) == "table" then
        local seen = {}
        for i = 1, #data.tooltipSpellOnlyNoise do AppendUnique(pack.tooltipSpellOnlyNoise, seen, FoldPattern(data.tooltipSpellOnlyNoise[i])) end
    end
    if type(data.tooltipUnitNoise) == "table" then
        local seen = {}
        for i = 1, #data.tooltipUnitNoise do AppendUnique(pack.tooltipUnitNoise, seen, FoldPattern(data.tooltipUnitNoise[i])) end
    end
    localePacks[code] = pack
    if Locale.ResetCaches then Locale.ResetCaches() end
end

function Locale.StripArticle(s)
    local f = Fold(s)
    if f == "" then return "" end
    local pack = ActivePack()
    if pack then
        for i = 1, #pack.articles do
            local a = pack.articles[i]
            if #f > #a and f:sub(1, #a) == a then return f:sub(#a + 1) end
        end
    end
    for i = 1, #BASE_EN.articles do
        local a = BASE_EN.articles[i]
        if #f > #a and f:sub(1, #a) == a then return f:sub(#a + 1) end
    end
    return f
end

local function EnsureMapKeysSorted()
    if not mapKeysDirty then return mapKeysDesc end
    mapKeysDesc = {}
    for k in pairs(mapByName) do mapKeysDesc[#mapKeysDesc + 1] = k end
    table.sort(mapKeysDesc, function(a, b)
        if #a ~= #b then return #a > #b end
        return a < b
    end)
    mapKeysDirty = false
    return mapKeysDesc
end

-- Resolve localized zone name -> Map.dbc ID safely (no reverse substring matching on open-world zones!).
function Locale.ResolveMapId(zoneName)
    if type(zoneName) ~= "string" or zoneName == "" then return nil end
    local f = Fold(zoneName)
    if mapByName[f] then return mapByName[f] end
    -- Strip trailing difficulty/size parenthetical like '(Heroic)', '(25)', '(Héroïque)'
    local noParen = f:gsub("%s*%([^)]*%)%s*$", "")
    if noParen ~= f and mapByName[noParen] then return mapByName[noParen] end
    -- Try article stripping using active pack + registered packs (exact only)
    local bare = Locale.StripArticle(noParen)
    if bare ~= noParen and mapByName[bare] then return mapByName[bare] end
    for _, pack in pairs(localePacks) do
        for i = 1, #pack.articles do
            local a = pack.articles[i]
            if #noParen > #a and noParen:sub(1, #a) == a then
                local sub = noParen:sub(#a + 1)
                if mapByName[sub] then return mapByName[sub] end
            end
        end
    end
    -- Deterministic longest-prefix match ONLY when zoneName has an explicit wing/subzone delimiter (':', ' - ')
    if noParen:find(":", 1, true) or noParen:find(" - ", 1, true) then
        local keys = EnsureMapKeysSorted()
        for i = 1, #keys do
            local k = keys[i]
            if #k >= 6 then
                if noParen:sub(1, #k + 1) == k .. ":" or noParen:sub(1, #k + 3) == k .. " - " then
                    return mapByName[k]
                end
            end
        end
    end
    return nil
end

function Locale.MapCanonicalName(mapId)
    local m = type(mapId) == "number" and MAPS[mapId] or nil
    return m and m.en or nil
end

function Locale.IsTrialMap(mapId, zoneName)
    if mapId == 650 or mapId == 649 then return true end
    local resolved = Locale.ResolveMapId(zoneName)
    return resolved == 650 or resolved == 649
end

function Locale.BossByNpcId(npcId)
    return type(npcId) == "number" and BOSS_NPCS[npcId] or nil
end

function Locale.BossByGuid(guid)
    local npcId = Locale.NpcId(guid)
    if not npcId then return nil, nil end
    return BOSS_NPCS[npcId], npcId
end

function Locale.EncounterDisplayName(encKey, fallbackName, mapId)
    local k = Fold(encKey)
    local pack = ActivePack()
    if pack and pack.encounters[k] then return pack.encounters[k] end
    local enc = (type(mapId) == "number" and ENCOUNTERS[EncMapKey(mapId, k)]) or ENCOUNTER_BY_KEY[k]
    return fallbackName or (type(enc) == "table" and enc.canon) or encKey
end

function Locale.EncounterCompleteByIds(encKey, defeated, mapId)
    if type(defeated) ~= "table" then return nil end
    local hasNumeric = false
    local inferredMap = type(mapId) == "number" and mapId or nil
    for k in pairs(defeated) do
        if type(k) == "number" then
            hasNumeric = true
            if not inferredMap and BOSS_NPCS[k] then inferredMap = BOSS_NPCS[k].map end
        end
    end
    if not hasNumeric then return nil end
    local fk = encKey and Fold(encKey) or nil
    if not fk or fk == "" then return nil end
    local enc = (inferredMap and ENCOUNTERS[EncMapKey(inferredMap, fk)]) or ENCOUNTER_BY_KEY[fk]
    if type(enc) ~= "table" then return nil end
    if enc.rule == "event" then return true end
    local kids = enc.killIds
    if type(kids) ~= "table" or #kids == 0 then return true end
    if enc.rule == "all" then
        for i = 1, #kids do
            if not defeated[kids[i]] then return false end
        end
        return true
    end
    for i = 1, #kids do
        if defeated[kids[i]] then return true end
    end
    return false
end

-- Resolve a localized council display name back to its canonical English encKey for name-only fallbacks.
function Locale.EncounterCanonicalKey(displayName)
    if type(displayName) ~= "string" or displayName == "" then return nil end
    local f = Fold(displayName)
    local pack = ActivePack()
    if pack then
        for encKey, label in pairs(pack.encounters) do
            if Fold(label) == f then return encKey end
        end
    end
    return nil
end

function Locale.SplitConjunctions(norm)
    local s = Fold(norm)
    if s == "" then return {} end
    local replaced = false
    local function applyConjs(list)
        for i = 1, #list do
            local c = list[i]
            local esc = c:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            if s:find(esc) then
                s = s:gsub("," .. esc, " & "):gsub(esc, " & ")
                replaced = true
            end
        end
    end
    applyConjs(BASE_EN.conjunctions)
    local pack = ActivePack()
    if pack then applyConjs(pack.conjunctions) end
    if replaced then
        s = s:gsub("%s*,%s*", " & ")
    elseif s:find("&", 1, true) then
        s = s:gsub("%s*&%s*", " & "):gsub("%s*,%s*", " & ")
    end
    local parts = {}
    for p in s:gmatch("[^&]+") do
        local clean = p:gsub("^%s+", ""):gsub("%s+$", "")
        if clean ~= "" then parts[#parts + 1] = clean end
    end
    return parts
end

local function HasPlayerControlFlag(flags)
    if type(flags) ~= "number" then return false end
    if band then return band(flags, 0x400) ~= 0 end
    return floor(flags / 1024) % 2 == 1
end

function Locale.IsTrainingDummy(name, guid, flags)
    if HasPlayerControlFlag(flags) then return false end
    local npcId = Locale.NpcId(guid)
    if npcId and DUMMY_NPCS[npcId] then return true end
    if type(name) == "string" and name ~= "" then
        local f = Fold(name)
        if BASE_EN.dummyExact[f] then return true end
        for i = 1, #BASE_EN.dummySubstrings do
            if f:find(BASE_EN.dummySubstrings[i], 1, true) then return true end
        end
        local pack = ActivePack()
        if pack then
            if pack.dummyExact[f] then return true end
            for i = 1, #pack.dummySubstrings do
                if f:find(pack.dummySubstrings[i], 1, true) then return true end
            end
        end
    end
    return false
end

function Locale.IsSpiritWolf(guid, name)
    local npcId = Locale.NpcId(guid)
    if npcId and SPIRIT_WOLF_NPCS[npcId] then return true end
    if type(name) == "string" and name ~= "" then
        local f = Fold(name)
        for i = 1, #BASE_EN.spiritWolves do
            if f:find(BASE_EN.spiritWolves[i], 1, true) then return true end
        end
        local pack = ActivePack()
        if pack then
            for i = 1, #pack.spiritWolves do
                if f:find(pack.spiritWolves[i], 1, true) then return true end
            end
        end
    end
    return false
end

-- Lazy runtime GetSpellInfo(id) caches so spell-name paths localize on any client automatically.
local majorCdNameCache, burstNameCache, shamanNameToCanon, imbueLocalCache

local function EnsureMajorCdNames()
    if majorCdNameCache then return majorCdNameCache end
    majorCdNameCache = {}
    for id, enName in pairs(MAJOR_CD_IDS) do
        majorCdNameCache[Fold(enName)] = true
        if type(GetSpellInfo) == "function" then
            local locName = GetSpellInfo(id)
            if type(locName) == "string" and locName ~= "" then
                majorCdNameCache[Fold(locName)] = true
                majorCdNameCache[locName:lower()] = true
            end
        end
    end
    return majorCdNameCache
end

function Locale.IsMajorCD(spellId, spellName)
    if type(spellId) == "number" and MAJOR_CD_IDS[spellId] then return true end
    if type(spellName) == "string" and spellName ~= "" then
        local cache = EnsureMajorCdNames()
        if cache[spellName:lower()] or cache[Fold(spellName)] then return true end
    end
    return false
end

local function EnsureBurstNames()
    if burstNameCache then return burstNameCache end
    burstNameCache = {}
    for id, enName in pairs(BURST_SPELL_IDS) do
        burstNameCache[Fold(enName)] = true
        if type(GetSpellInfo) == "function" then
            local locName = GetSpellInfo(id)
            if type(locName) == "string" and locName ~= "" then
                burstNameCache[Fold(locName)] = true
                burstNameCache[locName:lower()] = true
            end
        end
    end
    return burstNameCache
end

function Locale.IsBurstSpell(spellId, spellName)
    if type(spellId) == "number" and BURST_SPELL_IDS[spellId] then return true end
    if type(spellName) == "string" and spellName ~= "" then
        local cache = EnsureBurstNames()
        if cache[spellName:lower()] or cache[Fold(spellName)] then return true end
    end
    return false
end

local function EnsureShamanNames()
    if shamanNameToCanon then return shamanNameToCanon end
    shamanNameToCanon = {}
    for i = 1, #SHAMAN_SPELLS do
        local e = SHAMAN_SPELLS[i]
        shamanNameToCanon[Fold(e.canon)] = e.canon
        if type(GetSpellInfo) == "function" then
            local locName = GetSpellInfo(e.repId)
            if type(locName) == "string" and locName ~= "" then
                shamanNameToCanon[Fold(locName)] = e.canon
                shamanNameToCanon[locName:lower()] = e.canon
            end
        end
    end
    return shamanNameToCanon
end

function Locale.ShamanSpellLocalName(entry)
    if type(entry) ~= "table" then return nil end
    if type(GetSpellInfo) == "function" and entry.repId then
        local locName = GetSpellInfo(entry.repId)
        if type(locName) == "string" and locName ~= "" then return locName end
    end
    return entry.canon
end

function Locale.ShamanTrackedCanon(spellId, spellName)
    if type(spellId) == "number" and SHAMAN_ID_TO_CANON[spellId] then
        return SHAMAN_ID_TO_CANON[spellId]
    end
    if type(spellName) == "string" and spellName ~= "" then
        local cache = EnsureShamanNames()
        local c = cache[spellName:lower()] or cache[Fold(spellName)]
        if c then
            for i = 1, #SHAMAN_SPELLS do
                if SHAMAN_SPELLS[i].canon == c and SHAMAN_SPELLS[i].tracked then return c end
            end
        end
    end
    return nil
end

function Locale.IsShamanSpell(canonKey, spellId, spellName)
    local rset = SHAMAN_RANK_SETS[canonKey]
    if type(spellId) == "number" and rset and rset[spellId] then return true end
    if type(spellName) == "string" and spellName ~= "" then
        local cache = EnsureShamanNames()
        return (cache[spellName:lower()] or cache[Fold(spellName)]) == canonKey
    end
    return false
end

local function EnsureImbueLocal()
    if imbueLocalCache then return imbueLocalCache end
    imbueLocalCache = {}
    if type(GetSpellInfo) == "function" then
        for i = 1, #IMBUE_REP_IDS do
            local e = IMBUE_REP_IDS[i]
            local locName = GetSpellInfo(e.id)
            if type(locName) == "string" and locName ~= "" then
                local f = Fold(locName)
                if f ~= "" then
                    imbueLocalCache[#imbueLocalCache + 1] = { plain = f, canon = e.canon }
                end
            end
        end
    end
    return imbueLocalCache
end

function Locale.ImbueFromSpell(spellId, spellName)
    if type(spellId) == "number" and IMBUE_SPELL_TO_CANON[spellId] then
        return IMBUE_SPELL_TO_CANON[spellId]
    end
    if type(spellName) == "string" and spellName ~= "" then
        local f = Fold(spellName)
        local locList = EnsureImbueLocal()
        for i = 1, #locList do
            if f == locList[i].plain then return locList[i].canon end
        end
        local pack = ActivePack()
        if pack then
            for i = 1, #pack.imbues do
                if f:find(pack.imbues[i].pat) then return pack.imbues[i].canon end
            end
        end
        for i = 1, #BASE_EN.imbues do
            if f:find(BASE_EN.imbues[i].pat) then return BASE_EN.imbues[i].canon end
        end
    end
    return nil
end

function Locale.MatchKnownImbueText(txt)
    if type(txt) ~= "string" or txt == "" then return nil end
    local f = Fold(txt)
    local cleaned = txt:gsub("%s*%([^)]*%)$", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local locList = EnsureImbueLocal()
    for i = 1, #locList do
        if f:find(locList[i].plain, 1, true) then
            return locList[i].canon, cleaned
        end
    end
    local pack = ActivePack()
    if pack then
        for i = 1, #pack.imbues do
            if f:find(pack.imbues[i].pat) then
                return pack.imbues[i].canon, cleaned
            end
        end
    end
    for i = 1, #BASE_EN.imbues do
        if f:find(BASE_EN.imbues[i].pat) then
            return BASE_EN.imbues[i].canon, cleaned
        end
    end
    return nil
end

-- Compile WoW 3.3.5a GlobalStrings format templates into safe Lua patterns.
local function FormatToPattern(fmtStr)
    if type(fmtStr) ~= "string" or fmtStr == "" then return nil end
    local s = Fold(fmtStr)
    -- Collapse WoW plural escape |4singular:plural; (including empty-singular |4:s;) to optional word tail.
    s = s:gsub("|4[^;]+;", "\001W\001")
    s = s:gsub("%%%%", "\001P\001")
    s = s:gsub("%%[%d%$%.%-+]*[dfgiu]", "\001N\001")
    s = s:gsub("%%[%d%$%.%-+]*s", "\001S\001")
    s = s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    s = s:gsub("\001P\001", "%%%%")
    s = s:gsub("\001N\001", "%%d[%%d%%., ]*")
    s = s:gsub("\001S\001", ".+")
    s = s:gsub("\001W\001", "[^%%s]*")
    local pat = "^" .. s .. "$"
    local ok = pcall(string.find, "", pat)
    return ok and pat or nil
end

local itemGlobalPats, tipGlobalPats, tipUnitGlobalPats
local ITEM_SKIP_GLOBALS = {
    "ITEM_SPELL_TRIGGER_ONEQUIP", "ITEM_SPELL_TRIGGER_ONUSE", "ITEM_SPELL_TRIGGER_ONPROC",
    "ITEM_SET_BONUS", "ITEM_SET_BONUS_GRAY", "ITEM_SOCKET_BONUS", "DURABILITY_TEMPLATE",
}
local TIP_NOISE_GLOBALS = {
    "SPELL_TIME_REMAINING_SEC", "SPELL_TIME_REMAINING_MIN", "SPELL_TIME_REMAINING_HOURS", "SPELL_TIME_REMAINING_DAYS",
    "INT_SPELL_DURATION_SEC", "INT_SPELL_DURATION_MIN", "INT_SPELL_DURATION_HOURS", "INT_SPELL_DURATION_DAYS",
    "SPELL_CAST_TIME_INSTANT", "SPELL_CAST_TIME_INSTANT_NO_MANA", "SPELL_PASSIVE", "SPELL_CAST_CHANNELED",
    "MELEE_RANGE", "SPELL_RANGE", "SPELL_CAST_TIME_SEC", "SPELL_CAST_TIME_MIN",
    "SPELL_RECAST_TIME_SEC", "SPELL_RECAST_TIME_MIN", "SPELL_RECAST_TIME_HOURS",
    "MANA_COST", "MANA_COST_LARGE", "MANA_COST_PER_TIME", "ENERGY_COST", "RAGE_COST", "RUNIC_POWER_COST",
}
local TIP_UNIT_GLOBALS = {
    "SECOND_ONELETTER_ABBR", "MINUTE_ONELETTER_ABBR", "HOUR_ONELETTER_ABBR", "DAY_ONELETTER_ABBR",
    "SECONDS_ABBR", "MINUTES_ABBR", "HOURS_ABBR", "DAYS_ABBR",
}

local function EnsureItemGlobalPats()
    if itemGlobalPats then return itemGlobalPats end
    itemGlobalPats = {}
    for i = 1, #ITEM_SKIP_GLOBALS do
        local val = _G[ITEM_SKIP_GLOBALS[i]]
        if type(val) == "string" and val ~= "" then
            local head = Fold(val):gsub("%%[%d%$%.%-+]*[dfgius].*$", ""):gsub("%s+$", "")
            if #head >= 3 then
                itemGlobalPats[#itemGlobalPats + 1] = "^" .. head:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            end
        end
    end
    return itemGlobalPats
end

function Locale.IsItemNonImbueLine(txt)
    if type(txt) ~= "string" or txt == "" then return true end
    local f = Fold(txt)
    if f:find("^%+") then return true end
    local gp = EnsureItemGlobalPats()
    for i = 1, #gp do
        if f:find(gp[i]) then return true end
    end
    local pack = ActivePack()
    if pack then
        for i = 1, #pack.itemSkipPrefixes do
            if f:find(pack.itemSkipPrefixes[i]) then return true end
        end
    end
    for i = 1, #BASE_EN.itemSkipPrefixes do
        if f:find(BASE_EN.itemSkipPrefixes[i]) then return true end
    end
    return false
end

local function EnsureTipGlobalPats()
    if tipGlobalPats then return tipGlobalPats, tipUnitGlobalPats end
    tipGlobalPats, tipUnitGlobalPats = {}, {}
    local rankLbl = _G.RANK
    if type(rankLbl) == "string" and rankLbl ~= "" then
        tipGlobalPats[#tipGlobalPats + 1] = "^" .. Fold(rankLbl):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1") .. "%s+%d+$"
    end
    local timeRem = _G.TIME_REMAINING
    if type(timeRem) == "string" and #timeRem >= 4 then
        local tr = Fold(timeRem):gsub("[: ]+$", "")
        if #tr >= 4 then
            -- Anchor with ^ so prose containing 'time remaining' is never stripped.
            tipGlobalPats[#tipGlobalPats + 1] = "^" .. tr:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1") .. "%s*:"
        end
    end
    for i = 1, #TIP_NOISE_GLOBALS do
        local pat = FormatToPattern(_G[TIP_NOISE_GLOBALS[i]])
        if pat then tipGlobalPats[#tipGlobalPats + 1] = pat end
    end
    for i = 1, #TIP_UNIT_GLOBALS do
        local pat = FormatToPattern(_G[TIP_UNIT_GLOBALS[i]])
        if pat then tipUnitGlobalPats[#tipUnitGlobalPats + 1] = pat end
    end
    return tipGlobalPats, tipUnitGlobalPats
end

local function MatchAny(s, list)
    if not list then return false end
    for i = 1, #list do
        if s:match(list[i]) then return true end
    end
    return false
end

function Locale.IsTooltipNoiseLine(txt, isUnitBuff, numLines)
    if type(txt) ~= "string" then return true end
    local trimmed = txt:match("^%s*(.-)%s*$")
    if trimmed == "" then return true end
    local f = Fold(trimmed)
    local pack = ActivePack()
    if not f:find("%s") and ((numLines and numLines <= 2) or BASE_EN.tooltipTags[f] or (pack and pack.tooltipTags[f])) then
        return true
    end
    local gp, ugp = EnsureTipGlobalPats()
    if MatchAny(f, gp) or MatchAny(f, BASE_EN.tooltipNoise) then return true end
    if pack and MatchAny(f, pack.tooltipNoise) then return true end
    if not isUnitBuff then
        if MatchAny(f, BASE_EN.tooltipSpellOnlyNoise) then return true end
        if pack and MatchAny(f, pack.tooltipSpellOnlyNoise) then return true end
    else
        if MatchAny(f, ugp) or MatchAny(f, BASE_EN.tooltipUnitNoise) then return true end
        if pack and MatchAny(f, pack.tooltipUnitNoise) then return true end
    end
    return false
end

-- Re-clean cached SavedVariables buff descriptions so previously saved countdown lines self-heal.
function Locale.SanitizeBuffDesc(body)
    if type(body) ~= "string" or body == "" then return nil, false end
    local kept, changed = {}, false
    for line in (body .. "\n"):gmatch("([^\n]*)\n") do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed ~= "" then
            if Locale.IsTooltipNoiseLine(trimmed, true, 3) then
                changed = true
            else
                kept[#kept + 1] = trimmed
            end
        end
    end
    local clean = #kept > 0 and table.concat(kept, "\n") or nil
    return clean, changed
end

function Locale.PopulateShieldNames(shieldNames)
    if type(shieldNames) ~= "table" then return end
    local pack = ActivePack()
    if pack then
        for sname, desc in pairs(pack.shields) do
            if not shieldNames[sname] then shieldNames[sname] = desc end
        end
    end
    if type(GetSpellInfo) == "function" then
        for i = 1, #SHIELD_REP_SPELLS do
            local e = SHIELD_REP_SPELLS[i]
            local locName = GetSpellInfo(e.id)
            if type(locName) == "string" and locName ~= "" then
                local low = locName:lower()
                local folded = Fold(locName)
                if not shieldNames[low] then shieldNames[low] = e.desc end
                if not shieldNames[folded] then shieldNames[folded] = e.desc end
            end
        end
    end
end

function Locale.LookupShieldByName(shieldNames, spellName)
    if type(shieldNames) ~= "table" or type(spellName) ~= "string" then return nil end
    return shieldNames[spellName:lower()] or shieldNames[Fold(spellName)]
end

function Locale.EmergencyExitPatterns()
    local out, seen = {}, {}
    if type(GetSpellInfo) == "function" then
        local locName = GetSpellInfo(EMERGENCY_EXIT_ID)
        if type(locName) == "string" and locName ~= "" then
            AppendUnique(out, seen, Fold(locName))
        end
    end
    local pack = ActivePack()
    if pack then
        for i = 1, #pack.emergencyExit do AppendUnique(out, seen, pack.emergencyExit[i]) end
    end
    for i = 1, #BASE_EN.emergencyExit do AppendUnique(out, seen, BASE_EN.emergencyExit[i]) end
    return out
end

function Locale.IsUnknownSentinel(val)
    if type(val) ~= "string" then return true end
    local f = Fold(val)
    if f == "" or BASE_EN.unknownSentinels[f] then return true end
    local pack = ActivePack()
    if pack and pack.unknownSentinels[f] then return true end
    if type(_G.UNKNOWN) == "string" and Fold(_G.UNKNOWN) == f then return true end
    if type(_G.UNKNOWNOBJECT) == "string" and Fold(_G.UNKNOWNOBJECT) == f then return true end
    return false
end

function Locale.ResetCaches()
    majorCdNameCache, burstNameCache, shamanNameToCanon, imbueLocalCache = nil, nil, nil, nil
    itemGlobalPats, tipGlobalPats, tipUnitGlobalPats = nil, nil, nil
    foldCache, foldCacheCount = {}, 0
end
