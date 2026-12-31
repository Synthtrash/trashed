local _, ns = ...
if not ns.active then return end

local Bosses = {}
ns.Bosses = Bosses

local function NormalizeName(s)
    if type(s) ~= "string" then return "" end
    return s:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
end

-- Read-only lookup against ProjectEbonhold.Journal / JournalData
local function FindJournalInstance(zoneName, isRaidHint)
    local eh = _G.ProjectEbonhold
    if type(eh) ~= "table" then return nil end
    local want = NormalizeName(zoneName)
    if want == "" then return nil end

    local lists = {}
    if type(eh.Journal) == "table" and type(eh.Journal.INSTANCES) == "table" and #eh.Journal.INSTANCES > 0 then
        lists[#lists + 1] = { items = eh.Journal.INSTANCES, defaultRaid = false }
    elseif type(eh.JournalData) == "table" then
        if type(eh.JournalData.dungeons) == "table" then
            lists[#lists + 1] = { items = eh.JournalData.dungeons, defaultRaid = false }
        end
        if type(eh.JournalData.raids) == "table" then
            lists[#lists + 1] = { items = eh.JournalData.raids, defaultRaid = true }
        end
    end

    local partial = nil
    for _, group in ipairs(lists) do
        for _, inst in ipairs(group.items) do
            if type(inst) == "table" and type(inst.name) == "string" then
                local norm = NormalizeName(inst.name)
                if norm == want then
                    return {
                        name = inst.name,
                        isRaid = (inst.isRaid == true) or group.defaultRaid or (isRaidHint == true),
                        map = inst.map,
                        bosses = type(inst.bosses) == "table" and inst.bosses or {},
                    }
                elseif not partial and (#norm >= 5 and (want:find(norm, 1, true) or norm:find(want, 1, true))) then
                    partial = {
                        name = inst.name,
                        isRaid = (inst.isRaid == true) or group.defaultRaid or (isRaidHint == true),
                        map = inst.map,
                        bosses = type(inst.bosses) == "table" and inst.bosses or {},
                    }
                end
            end
        end
    end
    return partial
end

-- Split multi-boss encounter names like "Skarvald & Dalronn" into normalized parts.
-- Preserve single-boss "Title, Subtitle" names unless paired with " and ".
local function SplitBossParts(bossName)
    local parts = {}
    local norm = NormalizeName(bossName)
    if norm == "" then return parts end
    local normalized = norm
    if norm:find("%s+and%s+") then
        normalized = norm:gsub(",%s+and%s+", " & "):gsub("%s+and%s+", " & "):gsub("%s*,%s*", " & ")
    elseif norm:find("&") then
        normalized = norm:gsub("%s*&%s*", " & ")
    end
    for part in normalized:gmatch("[^&]+") do
        local p = NormalizeName(part)
        if p ~= "" then
            parts[#parts + 1] = p
        end
    end
    return parts
end

local function CanonBossName(s)
    if type(s) ~= "string" then return "" end
    return s:lower():gsub("[^%a]", "")
end

-- Optimal string alignment distance (catches JournalData typos like Ghaz'rilla vs Gahz'rilla)
local function BossEditDistance(a, b)
    local la, lb = #a, #b
    if la == 0 then return lb end
    if lb == 0 then return la end
    local prev2, prev1 = nil, {}
    for j = 0, lb do prev1[j] = j end
    for i = 1, la do
        local cur = { [0] = i }
        local ca = a:byte(i)
        for j = 1, lb do
            local cb = b:byte(j)
            local cost = (ca == cb) and 0 or 1
            local del = prev1[j] + 1
            local ins = cur[j - 1] + 1
            local sub = prev1[j - 1] + cost
            local best = del < ins and del or ins
            if sub < best then best = sub end
            if prev2 and i > 1 and j > 1 and ca == b:byte(j - 1) and a:byte(i - 1) == cb then
                local trans = prev2[j - 2] + 1
                if trans < best then best = trans end
            end
            cur[j] = best
        end
        prev2 = prev1
        prev1 = cur
    end
    return prev1[lb]
end

local function BossNameMatches(deadNorm, deadCanon, targetNorm, wholeName)
    if deadNorm == targetNorm then return true end
    local targetCanon = CanonBossName(targetNorm)
    if deadCanon == "" or targetCanon == "" then return false end
    if deadCanon == targetCanon then return true end
    if not wholeName and #targetCanon >= 5 and deadCanon:find(targetCanon, 1, true) then return true end
    if #deadCanon >= 6 and #targetCanon >= 6 and math.abs(#deadCanon - #targetCanon) <= 2 then
        local maxDist = (#targetCanon >= 8 and #deadCanon >= 8) and 2 or 1
        if BossEditDistance(deadCanon, targetCanon) <= maxDist then
            return true
        end
    end
    return false
end

-- Group/event encounters whose Journal name doesn't match the killed NPC name.
-- "any" = killing the final/shared-HP boss finishes the encounter; "all" = every member must die.
local BOSS_ENCOUNTER_ALIASES = {
    ["the seven"] = {
        any = { "doom'rel" },
        members = { "anger'rel", "doom'rel", "dope'rel", "gloom'rel", "hate'rel", "seeth'rel", "vile'rel" },
    },
    ["ring of law"] = { any = { "anub'shiah", "eviscerator", "gorosh the dervish", "grizzle", "hedrum the creeper", "ok'thor the breaker" } },
    ["warchief rend blackhand"] = { any = { "warchief rend blackhand", "rend blackhand" } },
    ["baron rivendare"] = { any = { "baron rivendare", "lord aurius rivendare" } },
    ["lord aurius rivendare"] = { any = { "baron rivendare", "lord aurius rivendare" } },
    ["the bug family"] = { all = { "lord kri", "princess yauj", "vem" } },
    ["silithid royalty"] = { all = { "lord kri", "princess yauj", "vem" } },
    ["bug trio"] = { all = { "lord kri", "princess yauj", "vem" } },
    ["mograine and whitemane"] = { all = { "scarlet commander mograine", "high inquisitor whitemane" } },
    ["twin emperors"] = { any = { "emperor vek'lor", "emperor vek'nilash" } },
    ["the twin emperors"] = { any = { "emperor vek'lor", "emperor vek'nilash" } },
    ["opera event"] = { any = { "the big bad wolf", "julianne", "romulo", "the crone" } },
    ["opera hall"] = { any = { "the big bad wolf", "julianne", "romulo", "the crone" } },
    ["high king maulgar"] = {
        any = { "high king maulgar" },
        members = { "high king maulgar", "blindeye the seer", "kiggler the crazed", "krosh firehand", "olm the summoner" },
    },
    ["shade of akama"] = {
        any = { "shade of akama" },
        members = { "shade of akama", "ashtongue channeler" },
    },
    ["reliquary of souls"] = {
        any = { "essence of anger" },
        members = { "essence of suffering", "essence of desire", "essence of anger" },
    },
    ["the illidari council"] = { any = { "gathios the shatterer", "high nethermancer zerevor", "lady malande", "veras darkshadow" } },
    ["illidari council"] = { any = { "gathios the shatterer", "high nethermancer zerevor", "lady malande", "veras darkshadow" } },
    ["kalecgos"] = { any = { "sathrovarr the corruptor", "kalecgos" } },
    ["the eredar twins"] = { all = { "grand warlock alythess", "lady sacrolash" } },
    ["eredar twins"] = { all = { "grand warlock alythess", "lady sacrolash" } },
    ["the four horsemen"] = { all = { "thane korth'azz", "lady blaumeux", "sir zeliek", "baron rivendare" } },
    ["four horsemen"] = { all = { "thane korth'azz", "lady blaumeux", "sir zeliek", "baron rivendare" } },
    ["assembly of iron"] = { all = { "steelbreaker", "runemaster molgeim", "stormcaller brundir" } },
    ["the iron council"] = { all = { "steelbreaker", "runemaster molgeim", "stormcaller brundir" } },
    ["iron council"] = { all = { "steelbreaker", "runemaster molgeim", "stormcaller brundir" } },
    ["freya"] = {
        any = { "freya" },
        members = { "freya", "elder brightleaf", "elder ironbranch", "elder stonebark" },
    },
    ["yogg-saron"] = {
        any = { "yogg-saron" },
        members = { "sara", "brain of yogg-saron", "yogg-saron" },
    },
    ["beasts of northrend"] = {
        any = { "icehowl" },
        members = { "gormok the impaler", "acidmaw", "dreadscale", "icehowl" },
    },
    ["the beasts of northrend"] = {
        any = { "icehowl" },
        members = { "gormok the impaler", "acidmaw", "dreadscale", "icehowl" },
    },
    ["twin val'kyr"] = { any = { "fjola lightbane", "eydis darkbane" } },
    ["the twin val'kyr"] = { any = { "fjola lightbane", "eydis darkbane" } },
    ["twin valkyr"] = { any = { "fjola lightbane", "eydis darkbane" } },
    ["blood prince council"] = { any = { "prince valanar", "prince keleseth", "prince taldaram" } },
    ["blood council"] = { any = { "prince valanar", "prince keleseth", "prince taldaram" } },
}

-- Static fallback boss lists for Patch 1 + WotLK raids when ProjectEbonhold.Journal isn't loaded yet.
local FALLBACK_RAIDS = {
    ["molten core"] = {
        "Lucifron", "Magmadar", "Gehennas", "Garr", "Shazzrah",
        "Baron Geddon", "Sulfuron Harbinger", "Golemagg the Incinerator",
        "Majordomo Executus", "Ragnaros",
    },
    ["karazhan"] = {
        "Attumen the Huntsman", "Moroes", "Maiden of Virtue", "Opera Event",
        "The Curator", "Terestian Illhoof", "Shade of Aran", "Netherspite",
        "Chess Event", "Prince Malchezaar", "Nightbane",
    },
    ["gruul's lair"] = { "High King Maulgar", "Gruul the Dragonkiller" },
    ["magtheridon's lair"] = { "Magtheridon" },
    ["naxxramas"] = {
        "Anub'Rekhan", "Grand Widow Faerlina", "Maexxna",
        "Noth the Plaguebringer", "Heigan the Unclean", "Loatheb",
        "Instructor Razuvious", "Gothik the Harvester", "The Four Horsemen",
        "Patchwerk", "Grobbulus", "Gluth", "Thaddius",
        "Sapphiron", "Kel'Thuzad",
    },
    ["the eye of eternity"] = { "Malygos" },
    ["the obsidian sanctum"] = { "Sartharion" },
    ["ulduar"] = {
        "Flame Leviathan", "Ignis the Furnace Master", "Razorscale",
        "XT-002 Deconstructor", "Assembly of Iron", "Kologarn", "Auriaya",
        "Hodir", "Thorim", "Freya", "Mimiron", "General Vezax",
        "Yogg-Saron", "Algalon the Observer",
    },
    ["trial of the crusader"] = {
        "Beasts of Northrend", "Lord Jaraxxus", "Faction Champions",
        "Twin Val'kyr", "Anub'arak",
    },
    ["icecrown citadel"] = {
        "Lord Marrowgar", "Lady Deathwhisper", "Icecrown Gunship Battle",
        "Deathbringer Saurfang", "Festergut", "Rotface", "Professor Putricide",
        "Blood Prince Council", "Blood-Queen Lana'thel",
        "Valithria Dreamwalker", "Sindragosa", "The Lich King",
    },
}

local function FindFallbackRaid(zoneName)
    local want = NormalizeName(zoneName)
    if want == "" then return nil end
    local list = FALLBACK_RAIDS[want]
    local matchedName = want
    if not list and #want >= 5 then
        for name, bosses in pairs(FALLBACK_RAIDS) do
            if #name >= 5 and (want:find(name, 1, true) or name:find(want, 1, true)) then
                list, matchedName = bosses, name
                break
            end
        end
    end
    if not list then return nil end
    local bosses = {}
    for i, b in ipairs(list) do bosses[i] = { name = b } end
    return { name = matchedName, isRaid = true, bosses = bosses }
end

-- The journal lists some Violet Hold prisoners by event slot instead of NPC name.
local PRISONERS = {
    lavanthor = true,
    moragg = true,
    erekem = true,
    ichoron = true,
    xevozz = true,
    ["zuramat the obliterator"] = true,
}
function Bosses.MeterBoss(rec, name, guid)
    if rec.kind ~= "dungeon" and rec.kind ~= "raid" and rec.kind ~= "trial" then return end
    local norm, canon = NormalizeName(name), CanonBossName(name)
    local inst = FindJournalInstance(rec.zone, rec.kind == "raid")
    if not (inst and #inst.bosses > 0) then
        inst = FindFallbackRaid(rec.zone)
    end
    if inst and #inst.bosses > 0 then
        if inst.map == 608 and PRISONERS[norm] then return name, true end
        for _, boss in ipairs(inst.bosses) do
            local label = NormalizeName(boss.name)
            if BossNameMatches(norm, canon, label, true) then return boss.name, true end
            local alias = BOSS_ENCOUNTER_ALIASES[label]
            local parts = alias and (alias.members or alias.any or alias.all) or SplitBossParts(label)
            if alias or #parts > 1 then
                for _, part in ipairs(parts) do
                    if BossNameMatches(norm, canon, part) then return boss.name, true end
                end
            end
        end
        -- Scaled trash can have a skull too. A populated journal takes precedence.
        return nil, true
    end
    -- Without a journal, keep an already identified historical boss (no GUID).
    if not guid or (UnitGUID and UnitGUID("target") == guid and UnitClassification("target") == "worldboss") then return name, true end
    return nil, false
end

-- A single dead member of a council is not a kill. Meter attempts are independent
-- of the overlay's weekly lockouts and its dungeon-wide completion flags.
function Bosses.MeterBossComplete(name, killed)
    local label = NormalizeName(name)
    local alias = BOSS_ENCOUNTER_ALIASES[label]
    if alias and alias.any then
        for _, part in ipairs(alias.any) do
            for dead in pairs(killed) do
                if BossNameMatches(NormalizeName(dead), CanonBossName(dead), part) then return true end
            end
        end
        return false
    end
    local parts = alias and alias.all or SplitBossParts(label)
    if #parts <= 1 then return true end
    for _, part in ipairs(parts) do
        local found = false
        for dead in pairs(killed) do
            if BossNameMatches(NormalizeName(dead), CanonBossName(dead), part) then found = true; break end
        end
        if not found then return false end
    end
    return true
end

-- The dungeon overlay tracks weekly kills using the same journal and name rules.
Bosses.NormalizeName, Bosses.FindJournalInstance = NormalizeName, FindJournalInstance
Bosses.SplitBossParts, Bosses.CanonBossName = SplitBossParts, CanonBossName
Bosses.BossNameMatches, Bosses.aliases = BossNameMatches, BOSS_ENCOUNTER_ALIASES
