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

-- WotLK 3.3.5a absorb shield catalog with TrinityCore priority (lower consumed first),
-- school bitmask (nil = all schools), and default duration in seconds.
local Catalog = {}
local Extra = {
    CAP_INT32 = 2147483000,
    CAP_UINT32 = 4294967000,
    MAX_SPAN_AURAS = 64,
    MAX_SPAN_PAIRS = 128,
    sessionStart = nil,
    raidMarks = {},
    openDebuffs = {},
    openGroupBuffs = {},
    openBuffSpans = {},
    openDebuffSpans = {},
    realHpLogged = {},
    destDebuffs = {},
    debuffCache = {},
    debuffNames = nil,
}
do
    local shields = {}
    local function reg(prio, dur, school, ...)
        for i = 1, select("#", ...) do
            shields[select(i, ...)] = { prio = prio, dur = dur, school = school }
        end
    end
    -- Priority 1: school-specific wards/shields (only match when school bitmask overlaps)
    reg(1, 30, 0x04, 543, 8457, 8458, 10223, 10225, 27128, 43010) -- Fire Ward
    reg(1, 30, 0x10, 6143, 8461, 8462, 10177, 28609, 32796, 43012) -- Frost Ward
    reg(1, 30, 0x20, 6229, 11739, 11740, 28610, 47890, 47891) -- Shadow Ward
    reg(1, 5, 0x7E, 48707) -- Anti-Magic Shell
    reg(1, 10, 0x7E, 51052) -- Anti-Magic Zone
    reg(1, 120, 0x04, 7233, 17543, 28511, 53911) -- Fire Protection Potion
    reg(1, 120, 0x10, 7239, 17544, 28512, 53913) -- Frost Protection Potion
    reg(1, 120, 0x08, 7254, 17546, 28513, 53914) -- Nature Protection Potion
    reg(1, 120, 0x20, 7242, 17548, 28515, 53915) -- Shadow Protection Potion
    reg(1, 120, 0x40, 17549, 28536, 53910) -- Arcane Protection Potion
    reg(1, 120, 0x02, 7245, 17545, 28537) -- Holy Protection Potion
    -- Priority 2: proc/short shields
    reg(2, 6, nil, 58597) -- Sacred Shield
    reg(2, 15, nil, 64413) -- Val'anyr Blessing of Ancient Kings
    reg(2, 12, nil, 47753) -- Divine Aegis
    reg(2, 10, 0x01, 62606) -- Savage Defense (physical)
    -- Priority 3: primary cast shields & trinket absorbs
    reg(3, 30, nil, 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901, 25217, 25218, 48065, 48066) -- Power Word: Shield
    reg(3, 60, nil, 11426, 13031, 13032, 13033, 27134, 33405, 43038, 43039) -- Ice Barrier
    reg(3, 30, nil, 7812, 19438, 19440, 19441, 19442, 19443, 27273, 47985, 47986) -- Sacrifice (Voidwalker)
    reg(3, 60, nil, 1463, 8494, 8495, 10191, 10192, 10193, 27131, 43020) -- Mana Shield
    reg(3, 30, nil, 65011, 71586, 64763, 67694, 71638) -- Scarab Brooch, Corroded Skeleton Key, Seed of Budding Carnage, etc.
    Catalog.shields = shields
    Catalog.shieldBlocklist = { [53601] = true } -- Paladin Sacred Shield 30s non-absorb aura sharing name with 58597

    Catalog.shieldNames = {
        ["power word: shield"] = { prio = 3, dur = 30 },
        ["power word: barrier"] = { prio = 3, dur = 10 },
        ["divine aegis"] = { prio = 2, dur = 12 },
        ["sacred shield"] = { prio = 2, dur = 6 },
        ["protection of ancient kings"] = { prio = 2, dur = 15 },
        ["blessing of ancient kings"] = { prio = 2, dur = 15 },
        ["savage defense"] = { prio = 2, dur = 10, school = 0x01 },
        ["ice barrier"] = { prio = 3, dur = 60 },
        ["mana shield"] = { prio = 3, dur = 60 },
        ["fire ward"] = { prio = 1, dur = 30, school = 0x04 },
        ["frost ward"] = { prio = 1, dur = 30, school = 0x10 },
        ["shadow ward"] = { prio = 1, dur = 30, school = 0x20 },
        ["sacrifice"] = { prio = 3, dur = 30 },
        ["soul ward"] = { prio = 3, dur = 30 },
        ["anti-magic shell"] = { prio = 1, dur = 5, school = 0x7E },
        ["anti-magic zone"] = { prio = 1, dur = 10, school = 0x7E },
        ["fire protection"] = { prio = 1, dur = 120, school = 0x04 },
        ["frost protection"] = { prio = 1, dur = 120, school = 0x10 },
        ["nature protection"] = { prio = 1, dur = 120, school = 0x08 },
        ["shadow protection"] = { prio = 1, dur = 120, school = 0x20 },
        ["arcane protection"] = { prio = 1, dur = 120, school = 0x40 },
        ["holy protection"] = { prio = 1, dur = 120, school = 0x02 },
        ["hardened skin"] = { prio = 3, dur = 10 },
    }

    local cooldowns = {}
    for _, cid in ipairs({
        871, 12975, 48792, 55233, 48707, 51052, 61336, 22812, 22842,
        498, 642, 6940, 10278, 1038, 31821, 64205, 33206, 47788,
        64843, 64901, 47585, 31224, 26669, 19263, 45438, 30823,
        32182, 2825, 29166, 48447, 48477, 47883, 42650, 34477, 57934, 48788,
    }) do cooldowns[cid] = true end
    Catalog.cooldowns = cooldowns

    local potions = {}
    for _, pid in ipairs({
        53908, 53909, 53762, 43186, 43185, 53750, 28507, 28508, 28515, 28494, 28506, 6615,
        47874, 47875, 47876, 47877, 27235, 27236, 27237,
    }) do potions[pid] = true end
    Catalog.potions = potions
end

function Catalog.SchoolOverlap(a, b)
    if not b or b == 0 then return true end
    if not a or a == 0 then return false end
    if band then return band(a, b) ~= 0 end
    local x, y = a, b
    while x > 0 and y > 0 do
        if (x % 2 == 1) and (y % 2 == 1) then return true end
        x = floor(x / 2)
        y = floor(y / 2)
    end
    return false
end

function Extra.CountKeys(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function Extra.IsCapHit(raw)
    return type(raw) == "number" and ((raw >= Extra.CAP_INT32 and raw <= 2147483647) or (raw >= Extra.CAP_UINT32 and raw <= 4294967295))
end

function Extra.ResetTransient()
    Extra.sessionStart = nil
    Extra.openDebuffs = {}
    Extra.openGroupBuffs = {}
    Extra.openBuffSpans = {}
    Extra.openDebuffSpans = {}
    Extra.realHpLogged = {}
    Extra.destDebuffs = {}
    Extra.debuffCache = {}
    Extra.debuffNames = nil
end

function Extra.Round2(v)
    return max(0, floor(v * 100 + 0.5) / 100)
end

function Extra.RelT(now)
    if type(Extra.sessionStart) ~= "number" then return nil end
    local t = now or (GetTime and GetTime() or 0)
    return max(0, t - Extra.sessionStart)
end

function Extra.AppendSpan(map, id, s, e, maxAuras, maxPairs)
    if not map or id == nil or type(s) ~= "number" or type(e) ~= "number" then return end
    if s ~= s or e ~= e or s == math.huge or e == math.huge then return end
    maxAuras = maxAuras or Extra.MAX_SPAN_AURAS
    maxPairs = maxPairs or Extra.MAX_SPAN_PAIRS
    local rs = Extra.Round2(s)
    local re = max(rs, Extra.Round2(e))
    local arr = map[id]
    if arr then
        local n = #arr
        if n >= 2 and rs <= arr[n] + 0.01 then
            if re > arr[n] then arr[n] = re end
        elseif n < maxPairs * 2 then
            arr[n + 1] = rs
            arr[n + 2] = re
        end
    else
        if Extra.CountKeys(map) >= maxAuras then return end
        map[id] = { rs, re }
    end
end

function Extra.OpenDebuffSpan(id, dName, dest, cKey, startT)
    if not pull or id == nil or not dest or not startT then return end
    local open = Extra.openDebuffSpans
    local st = open[id]
    if not st then
        if Extra.CountKeys(open) >= 128 then return end
        st = { startT = startT, dests = {}, count = 0 }
        open[id] = st
    end
    local cmap = st.dests[dest]
    if not cmap then cmap = {}; st.dests[dest] = cmap end
    if not cmap[cKey] then
        cmap[cKey] = true
        st.count = (st.count or 0) + 1
    end
    if run and dName then
        run.debuffNames = run.debuffNames or {}
        if not run.debuffNames[id] and Extra.CountKeys(run.debuffNames) < 512 then
            run.debuffNames[id] = dName
        end
    end
end

function Extra.CloseDebuffSpan(id, dest, cKey, now)
    local open = Extra.openDebuffSpans
    local st = open[id]
    local cmap = st and st.dests and st.dests[dest]
    if not cmap or not cmap[cKey] then return end
    cmap[cKey] = nil
    if not next(cmap) then st.dests[dest] = nil end
    st.count = (st.count or 1) - 1
    if st.count <= 0 then
        local endT = pull and Extra.RelT(now) or nil
        if endT and pull then
            pull.debuffSpans = pull.debuffSpans or {}
            Extra.AppendSpan(pull.debuffSpans, id, st.startT, endT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
        end
        open[id] = nil
    end
end

function Extra.SetLastHp(guid, cur, maxHp, overflow, now)
    local cache = Extra.lastKnownHp
    if not cache then cache = {}; Extra.lastKnownHp = cache end
    local prev = cache[guid]
    if not prev and Extra.CountKeys(cache) >= 32 then
        local oldestK, oldestAt
        for k, v in pairs(cache) do
            local vat = v.at or 0
            if not oldestAt or vat < oldestAt then oldestK, oldestAt = k, vat end
        end
        if oldestK then cache[oldestK] = nil end
    end
    cache[guid] = { cur = cur, max = maxHp, overflow = overflow or false, at = now or 0 }
end

function Extra.RebuildDebuffNames(trace)
    if not trace or not trace.debuffs then
        Extra.debuffNames = nil
        return
    end
    local map = {}
    for i, label in ipairs(trace.debuffs) do
        if type(label) == "string" then map[label] = i end
    end
    Extra.debuffNames = map
end

function Extra.TargetByKey(dest, destFlags, toMe)
    if owners and owners[dest] then return owners[dest] end
    if not toMe and destFlags and (Flag(destFlags, 0x1000) or Flag(destFlags, 0x2000) or (Flag(destFlags, 0x800) and Flag(destFlags, 0x1))) then
        return "pet:taken"
    end
    return dest
end

function Extra.EnsureFromSource(sources, name, class)
    local key = "from:" .. name
    if sources[key] then return key end
    local count = 0
    for k in pairs(sources) do
        if type(k) == "string" and k:sub(1, 5) == "from:" then
            count = count + 1
            if count >= 200 then
                key = "from:Other"
                if not sources[key] then sources[key] = { name = "Other" } end
                return key
            end
        end
    end
    sources[key] = { name = name, classToken = class }
    return key
end

function Extra.BumpNestedCount(scope, field, actorKey, spellId, actorCap, spellCap)
    local map = scope[field]
    if not map then map = {}; scope[field] = map end
    local inner = map[actorKey]
    if not inner then
        if Extra.CountKeys(map) >= actorCap then return end
        inner = {}; map[actorKey] = inner
    end
    if not inner[spellId] and Extra.CountKeys(inner) >= spellCap then return end
    inner[spellId] = (inner[spellId] or 0) + 1
end

function Extra.CloseEntry(entry, now)
    if entry and entry.since then
        local dt = now - entry.since
        if dt > 0 then entry.secs = (entry.secs or 0) + dt end
        entry.since = nil
    end
end

function Extra.CloseAuras(now)
    local endT = pull and Extra.RelT(now) or nil
    for id, st in pairs(Extra.openDebuffs) do
        Extra.CloseEntry(st.pullEntry, now)
        Extra.CloseEntry(st.runEntry, now)
        Extra.openDebuffs[id] = nil
    end
    for id, st in pairs(Extra.openDebuffSpans) do
        if endT and pull then
            pull.debuffSpans = pull.debuffSpans or {}
            Extra.AppendSpan(pull.debuffSpans, id, st.startT, endT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
        end
        Extra.openDebuffSpans[id] = nil
    end
    for dest, map in pairs(Extra.openGroupBuffs) do
        for id, st in pairs(map) do
            Extra.CloseEntry(st.pullEntry, now)
            Extra.CloseEntry(st.runEntry, now)
            map[id] = nil
        end
        Extra.openGroupBuffs[dest] = nil
    end
    Extra.destDebuffs = {}
    Extra.debuffCache = {}
    Extra.realHpLogged = {}
end

function Extra.CloseAurasForDest(dest, now)
    if not dest then return end
    local endT = pull and Extra.RelT(now) or nil
    Extra.destDebuffs[dest] = nil
    Extra.debuffCache[dest] = nil
    for id, st in pairs(Extra.openDebuffs) do
        local cmap = st.dests and st.dests[dest]
        if cmap then
            local removed = Extra.CountKeys(cmap)
            st.dests[dest] = nil
            st.count = (st.count or removed) - removed
            if st.count <= 0 then
                Extra.CloseEntry(st.pullEntry, now)
                Extra.CloseEntry(st.runEntry, now)
                Extra.openDebuffs[id] = nil
            end
        end
    end
    for id, st in pairs(Extra.openDebuffSpans) do
        local cmap = st.dests and st.dests[dest]
        if cmap then
            local removed = Extra.CountKeys(cmap)
            st.dests[dest] = nil
            st.count = (st.count or removed) - removed
            if st.count <= 0 then
                if endT and pull then
                    pull.debuffSpans = pull.debuffSpans or {}
                    Extra.AppendSpan(pull.debuffSpans, id, st.startT, endT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
                end
                Extra.openDebuffSpans[id] = nil
            end
        end
    end
    local gmap = Extra.openGroupBuffs[dest]
    if gmap then
        for id, st in pairs(gmap) do
            Extra.CloseEntry(st.pullEntry, now)
            Extra.CloseEntry(st.runEntry, now)
            gmap[id] = nil
        end
        Extra.openGroupBuffs[dest] = nil
    end
end

function Extra.EnsureDebuff(scope, id, spell, key)
    local map = scope.debuffs
    if not map then map = {}; scope.debuffs = map end
    local entry = map[id]
    if not entry then
        if Extra.CountKeys(map) >= 48 then return nil end
        entry = { name = spell or tostring(id), src = key, apps = 0, secs = 0 }
        map[id] = entry
    end
    return entry
end

function Extra.EnsureGroupBuff(scope, dest, id, spell)
    local outer = scope.groupBuffs
    if not outer then outer = {}; scope.groupBuffs = outer end
    local map = outer[dest]
    if not map then
        if Extra.CountKeys(outer) >= 40 then return nil end
        map = {}; outer[dest] = map
    end
    local entry = map[id]
    if not entry then
        if Extra.CountKeys(map) >= 24 then return nil end
        entry = { name = spell or tostring(id), apps = 0, secs = 0 }
        map[id] = entry
    end
    return entry
end

-- Damage children whose IDs differ from the learned spell. Never classify a stock spell by
-- name alone (e.g. Mage Fire Blast vs 155100), or infer the trigger of a native follow-up.
local children = {
    [101925] = "Echo",
    [153100] = "Affix", [154100] = "Affix", [154101] = "Affix", [154400] = "Affix",
    [154800] = "Affix", [155000] = "Affix", [155100] = "Affix", [155200] = "Affix", [155400] = "Affix",
    [200015] = "Echo", [200030] = "Echo", [200043] = "Echo", [200049] = "Echo", [200051] = "Echo",
    [200073] = "Echo", [200078] = "Echo", [200079] = "Echo", [200086] = "Echo", [200120] = "Echo",
    [200207] = "Echo", [200214] = "Echo", [200218] = "Echo", [200221] = "Echo",
    [200233] = "Echo", [200235] = "Echo", [200422] = "Echo", [200426] = "Echo", [200587] = "Echo",
    [200600] = "Echo", [200608] = "Echo", [200610] = "Echo", [200611] = "Echo", [200612] = "Echo",
    [200643] = "Echo", [200645] = "Echo", [200647] = "Echo", [200652] = "Echo",
    [200664] = "Echo", [200673] = "Echo", [200697] = "Echo", [200698] = "Echo", [200702] = "Echo",
    [200721] = "Echo", [200723] = "Echo", [200757] = "Echo", [200836] = "Echo", [200847] = "Echo",
    [200848] = "Echo", [200854] = "Echo", [200865] = "Echo", [200868] = "Echo", [201251] = "Echo",
    [201302] = "Echo", [201310] = "Echo", [201420] = "Echo", [201435] = "Echo", [201436] = "Echo",
    [201443] = "Echo", [201445] = "Echo", [201449] = "Echo", [201761] = "Echo", [201781] = "Echo",
    [1000041] = "Echo", [1000047] = "Echo", [1000820] = "Echo",
    [1003013] = "Echo", [1003017] = "Echo", [1003021] = "Echo", [1003028] = "Echo", [1003029] = "Echo", [1003089] = "Echo",
    [1016003] = "Echo", [1016022] = "Echo", [1016035] = "Echo", [1016051] = "Echo", [1016055] = "Echo",
    [1030033] = "Echo", [1030065] = "Echo",
    [1060055] = "Echo", [1061801] = "Echo", [1063005] = "Echo", [1063017] = "Echo", [1063023] = "Echo", [1063028] = "Echo",
    [1063056] = "Echo", [1063079] = "Echo", [1063083] = "Echo", [1063085] = "Echo", [1063087] = "Echo", [1063088] = "Echo",
    [104891] = "Native", -- Earthen Cleave
}
-- Ebonhold Spell.dbc trigger links and parent spell descriptions. Some payoff
-- spells report SPELL_DAMAGE even though a periodic aura fired them (200584 -> 200643).
-- Never infer a parent from an adjacent hit, a buff snapshot or a shared name.
local triggers = {
    [10444] = "Flametongue Weapon", [25504] = "Windfury Weapon", [92006] = "Lava Lash",
    [100582] = "Killing blow", [100902] = "Enduring Vitality", [100942] = "Second Wind",
    [101438] = "Momentum stacks", [101925] = "Searing Brand", [103649] = "Overpowering Force", [111339] = "Killing blow",
    [156700] = "Vampirism",
    [200030] = "Immolation Aura", [200049] = "Burning Touch", [200051] = "Focused Assault",
    [200207] = "Scorched Sky", [200214] = "Riven Sky", [200218] = "Stormtorn Sky", [200221] = "Sanctified Sky",
    [200422] = "Open Wounds", [200426] = "Sweeping Blows", [200587] = "Widow's Venom",
    [200600] = "Drillmaster's Rebuke",
    [200608] = "Edict of the Four", [200610] = "Edict of the Four",
    [200611] = "Edict of the Four", [200612] = "Edict of the Four",
    [200643] = "Crypt Lord's Swarm", [200673] = "Double Strike",
    [200697] = "Reaper's Doom", [200698] = "Scorching Wounds", [200702] = "Reap the Weak",
    [200721] = "Arcane Weapon", [200723] = "Tunnel Vision",
    [200836] = "Shadow Crash", [200847] = "Constellations", [200848] = "Falling Stars", [200865] = "Unstable Missiles",
    [201251] = "Echoing Tides", [201302] = "Impaler's Tribute", [201310] = "Rage of the Colossus",
    [201420] = "Shattered Resonance", [201435] = "Unstable Infusion", [1000820] = "Soul Rift",
    [1003017] = "Enrage", [1003028] = "Heroic Strike",
    [1003029] = "Cleave", [1003089] = "Bloodrage", [1060055] = "Flame Shock",
    [1061801] = "Tidal Surge", [1063005] = "Maelstrom Weapon", [1063023] = "Stormstrike", [1063056] = "Spirit Wolves",
    [1063079] = "Windfury Attack", [1063085] = "Flametongue Attack",
    [1063087] = "Rolling Thunder", [1063088] = "Rolling Thunder",
}
local triggerIds = {
    [10444] = 58790, [25504] = 58804, [92006] = 60103, [100942] = 29838,
    [200030] = 200029, [200049] = 200048, [200051] = 200050,
    [200207] = 200205, [200214] = 200213, [200218] = 200216, [200221] = 200220,
    [200422] = 200421, [200426] = 200425, [200587] = 200585,
    [200643] = 200584, [200673] = 200672,
    [200697] = 200695, [200698] = 200699, [200702] = 200703,
    [200721] = 200720, [200723] = 200722,
    [200836] = 200834, [200865] = 200864,
    [201251] = 201250, [201302] = 201300, [201310] = 201308,
    [1003017] = 12880, [1003028] = 47450, [1003029] = 47520, [1003089] = 2687,
    [1060055] = 49233, [1063005] = 53817, [1063023] = 17364, [1063056] = 51533,
    [1063079] = 25504, [1063085] = 10444,
}
local periodic = {[100902] = true, [100942] = true, [155400] = true, [200643] = true, [200664] = true}

function Meter.ProcSource(id)
    local kind = children[id]
    local trigId = triggerIds[id]
    local trigName = trigId and GetSpellInfo and GetSpellInfo(trigId) or nil
    if type(trigName) ~= "string" or trigName == "" then trigName = nil end
    return trigName or triggers[id] or (kind ~= "Native" and kind or nil), periodic[id], kind, trigId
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
        for perkId, p in pairs(perks or {}) do
            if type(perkId) == "number" and GetSpellInfo then
                local locName = GetSpellInfo(perkId)
                if type(locName) == "string" and locName ~= "" then
                    names[locName] = true
                    if ns.Locale and ns.Locale.Fold then names[ns.Locale.Fold(locName)] = true end
                end
            end
            if type(p) == "table" and p.comment then
                local n = p.comment:gsub(" %- %a+$", ""):gsub("^[%a ]+ %- ", "")
                names[n] = true
                if ns.Locale and ns.Locale.Fold then names[ns.Locale.Fold(n)] = true end
            end
        end
        for _, family in pairs(affixes and affixes.families or {}) do
            for _, rank in pairs(family.ranks or {}) do
                if rank.passiveId then passives[rank.passiveId] = true end
            end
        end
    end
    if passives[id] or (affixes and affixes.bySpell and affixes.bySpell[id]) then return "Affix" end
    if id >= 200000 and type(name) == "string" then
        if names[name] then return "Echo" end
        if ns.Locale and ns.Locale.Fold and names[ns.Locale.Fold(name)] then return "Echo" end
        local paren = name:match("%((.-)%)$")
        if paren and (names[paren] or (ns.Locale and ns.Locale.Fold and names[ns.Locale.Fold(paren)])) then
            return "Echo"
        end
    end
    return "Other"
end

function Meter.ResetLocaleCaches()
    Catalog.shieldNamesLocalized = false
    perkIndex, affixIndex, names, passives = nil, nil, nil, nil
end

function Meter.ClassifyOrigin(id, name)
    return Origin(id, name)
end

function Meter.ActivePull()
    return pull, run
end

function Extra.EnsureSpell(spells, id, spellName)
    if not spells then return nil end
    local s = spells[id]
    if s then return s end
    if Extra.CountKeys(spells) >= 512 then return nil end
    s = { name = spellName or tostring(id), kind = Origin(id, spellName) }
    spells[id] = s
    return s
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

local function Add(segment, key, id, raw, effective, crit, school, now, glancing, crushing, isCap)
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
    if crit then
        spell.crits = spell.crits + 1
        spell.cHits = (spell.cHits or 0) + 1
        spell.cSum = (spell.cSum or 0) + raw
        if raw > 0 then spell.cMin = spell.cMin and min(spell.cMin, raw) or raw end
        spell.cMax = max(spell.cMax or 0, raw)
    else
        spell.nHits = (spell.nHits or 0) + 1
        spell.nSum = (spell.nSum or 0) + raw
        if raw > 0 then spell.nMin = spell.nMin and min(spell.nMin, raw) or raw end
        spell.nMax = max(spell.nMax or 0, raw)
    end
    if raw > 0 then spell.min = spell.min and min(spell.min, raw) or raw end
    spell.max = max(spell.max or 0, raw)
    spell.maxRaw = max(spell.maxRaw, raw)
    spell.maxEffective = max(spell.maxEffective, effective)
    if glancing then spell.glancing = (spell.glancing or 0) + 1 end
    if crushing then spell.crushing = (spell.crushing or 0) + 1 end
    if isCap then
        spell.capHits = (spell.capHits or 0) + 1
        actor.capHits = (actor.capHits or 0) + 1
        segment.capHits = (segment.capHits or 0) + 1
    end
end

function Extra.RecordEnemySpell(scope, id, spell, school, dest, raw, effective)
    if not scope or not dest or not raw or raw <= 0 then return end
    local es = scope.enemySpells
    if not es then es = {}; scope.enemySpells = es end
    local entry = es[id]
    if not entry then
        if Extra.CountKeys(es) >= 40 then return end
        entry = { name = spell or "Unknown", school = school, raw = 0, effective = 0, hits = 0, victims = {} }
        es[id] = entry
    end
    entry.school = MergeSchool(entry.school, school)
    entry.raw = entry.raw + raw
    entry.effective = entry.effective + effective
    entry.hits = entry.hits + 1
    local v = entry.victims[dest]
    if not v then
        if Extra.CountKeys(entry.victims) >= 40 then return end
        v = { raw = 0, effective = 0, hits = 0, max = 0 }
        entry.victims[dest] = v
    end
    v.raw = v.raw + raw
    v.effective = v.effective + effective
    v.hits = v.hits + 1
    v.max = max(v.max, raw)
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
        local actor = part.actors and part.actors[key]
        if (a and a.sec ~= nil) or (actor and actor.activeSec ~= nil) then
            return max(1, max(a and a.sec or 0, actor and actor.activeSec or 0))
        end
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
local channels = {"damage", "taken", "healing", "received", "resources"}
local function MergeSpellMap(dst, src)
    if not src then return dst end
    dst = dst or {}
    for sid, v in pairs(src) do dst[sid] = (dst[sid] or 0) + v end
    return dst
end

local function Accumulate(bin, field, raw, effective, peak, id, source, at, crit, spEff, spOver, spRawLegacy)
    local a = bin[field]
    if not a then
        a = {raw, effective, peak, id, source, at, crit}
        bin[field] = a
    else
        a[1], a[2] = a[1] + raw, a[2] + effective
        if peak > a[3] then a[3], a[4], a[5], a[6], a[7] = peak, id, source, at, crit end
    end
    if spEff or spOver or spRawLegacy then
        if spEff then a.sp = MergeSpellMap(a.sp, spEff) end
        if spOver then a.spO = MergeSpellMap(a.spO, spOver) end
        if spRawLegacy then a.spR = MergeSpellMap(a.spR, spRawLegacy) end
    elseif id then
        local eff = effective or 0
        local r = raw or 0
        if eff > 0 then
            a.sp = a.sp or {}
            a.sp[id] = (a.sp[id] or 0) + eff
        end
        if r > eff then
            a.spO = a.spO or {}
            a.spO[id] = (a.spO[id] or 0) + (r - eff)
        end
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
                    local bf = bin[field]
                    if bf then
                        Accumulate(prev, field, bf[1], bf[2], bf[3], bf[4], bf[5], bf[6], bf[7], bf.sp, bf.spO, bf.spR)
                    end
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
    local npcId = ns.Locale and ns.Locale.NpcId and ns.Locale.NpcId(guid)
    if not name and not npcId then return end
    local cacheKey = npcId or name
    local cached = bosses[cacheKey]
    if cached ~= nil then
        if cached == false then return nil end
        return cached.res, cached.enc, cached.npcId
    end
    local canCache = not npcId or (type(name) == "string" and name ~= "")
    local res, definite, enc, resNpcId = ns.Bosses.MeterBoss(rec, name, guid)
    if res then
        local entry = { res = res, enc = enc, npcId = resNpcId or npcId }
        if canCache then bosses[cacheKey] = entry end
        return entry.res, entry.enc, entry.npcId
    end
    if definite and canCache then bosses[cacheKey] = false end
    return nil
end

-- Wrath creature GUIDs encode the NPC ID in hex. Also accept server-specific
-- training dummies by name, but not invisible encounter helpers named "Dummy".
local dummyIDs = {[31144] = true, [31146] = true, [32666] = true, [32667] = true}
local function TrainingDummy(name, guid, flags)
    if ns.Locale and ns.Locale.IsTrainingDummy then
        return ns.Locale.IsTrainingDummy(name, guid, flags)
    end
    if Flag(flags, 0x400) then return false end
    return name and (name:find("Training Dummy", 1, true) or name == "Practice Dummy" or name == "Target Dummy")
        or (guid and guid:sub(1, 6) == "0xF130" and dummyIDs[tonumber(guid:sub(7, 12), 16)])
end

local function AppendUniqueId(tbl, field, val)
    if not val then return end
    local arr = tbl[field]
    if not arr then tbl[field] = { val }; return end
    for i = 1, #arr do
        if arr[i] == val then return end
    end
    arr[#arr + 1] = val
end

local timelineTargets
local function Engage(name, guid, t, dummy, encKey, npcId)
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
    if encKey then
        part.encKey = part.encKey or encKey
        if not pull.encounter then pull.encounter = encKey end
    end
    if npcId then
        part.npcId = part.npcId or npcId
        AppendUniqueId(part, "npcIds", npcId)
        pull.bossNpcId = pull.bossNpcId or npcId
        AppendUniqueId(pull, "bossNpcIds", npcId)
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

local function Kill(rec, part, name, t, guid)
    if name then defeated[name] = true end
    local deadId = ns.Locale and ns.Locale.NpcId and ns.Locale.NpcId(guid)
    if deadId then defeated[deadId] = true end
    for _, alive in pairs(timelineTargets) do if alive == part then return end end
    if part.killed or not ns.Bosses.MeterBossComplete(part.name, defeated, part.encKey, rec and rec.mapId) then return end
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
    best.mapId = best.mapId or rec.mapId
    best.npcId = best.npcId or part.npcId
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
    best.mapId = best.mapId or rec.mapId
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
    elseif rec.outcome == "completed" and rec.trial == 3 and (not best.clearSeconds or clearSec < best.clearSeconds) then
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

local function Record(t, field, key, id, raw, effective, crit, school, now, isAbsorb, isCap)
    local rc = Channel(run, field)
    Add(rc, key, id, raw, effective, crit, school, field == "healing" and now or nil, nil, nil, isCap)
    if field == "healing" then TouchActive(rc, key, now) end
    if isAbsorb then AddAbsorb(rc, key, id, effective) end
    if pull then
        local pc = Channel(pull, field)
        Add(pc, key, id, raw, effective, crit, school, field == "healing" and now or nil, nil, nil, isCap)
        if field == "healing" then TouchActive(pc, key, now) end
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
    Extra.ResetTransient()
    Extra.raidMarks = {}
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
            key = "pet:" .. tostring(owner or "?") .. ":" .. (name or "Pet")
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

local function GetShieldDesc(spellId, spellName)
    if spellId and Catalog.shieldBlocklist[spellId] then return nil end
    if spellId and Catalog.shields[spellId] then return Catalog.shields[spellId] end
    if (not spellId or spellId == 0 or spellId >= 100000) and type(spellName) == "string" then
        if not Catalog.shieldNamesLocalized and ns.Locale and ns.Locale.PopulateShieldNames then
            Catalog.shieldNamesLocalized = true
            ns.Locale.PopulateShieldNames(Catalog.shieldNames)
        end
        if ns.Locale and ns.Locale.LookupShieldByName then
            return ns.Locale.LookupShieldByName(Catalog.shieldNames, spellName)
        end
        return Catalog.shieldNames[spellName:lower()]
    end
    return nil
end

local function MarkDeadOwner(dest, now)
    if owners and dest and owners[dest] then
        if not deadOwners then deadOwners = {} end
        deadOwners[dest] = now + 5
    end
    if shieldStacks and dest then shieldStacks[dest] = nil end
end

local function TrackActiveHit(key, owner, part, now)
    TouchActive(run, key, now)
    TouchActive(pull, key, now)
    TouchActive(part, key, now)
    if owner then
        TouchActive(run, owner, now)
        TouchActive(pull, owner, now)
        TouchActive(part, owner, now)
    end
end

local function RecordTargetPair(t, dest, key, id, raw, effective, crit, school, now, healing, toMe, isCap, destFlags)
    local field = healing and "received" or "taken"
    local byField = healing and "receivedBy" or "takenBy"
    if toMe then
        Record(t, field, key, id, raw, effective, crit, school, now, nil, isCap)
    end
    local byKey = Extra.TargetByKey(dest, destFlags, toMe)
    if byKey == "pet:taken" and run.sources and not run.sources[byKey] then
        run.sources[byKey] = { name = "Pets" }
    end
    Add(Channel(run, byField), byKey, id, raw, effective, crit, school, nil, nil, nil, isCap)
    Add(Channel(pull, byField), byKey, id, raw, effective, crit, school, nil, nil, nil, isCap)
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

local function TopShieldCaster(dstGUID, now, school)
    local stack = shieldStacks and shieldStacks[dstGUID]
    if not stack then return nil end
    local best, bestIdx, bestPrio
    local i = 1
    while i <= #stack do
        local entry = stack[i]
        if entry.expires < now or (entry.removedAt and (now - entry.removedAt > 0.15)) then
            table.remove(stack, i)
        else
            if Catalog.SchoolOverlap(school, entry.school) then
                local p = entry.prio or 3
                -- <= so on priority tie, the more recent shield wins.
                if not best or p <= bestPrio then
                    best, bestIdx, bestPrio = entry, i, p
                end
            end
            i = i + 1
        end
    end
    if #stack == 0 then shieldStacks[dstGUID] = nil end
    return best, bestIdx
end

local function CreditShieldAbsorb(t, dest, destFlags, toMe, absNum, school, now)
    if not run then return end
    local shield, shieldIdx = TopShieldCaster(dest, now, school)
    if not shield or not shield.casterKey then return end
    if shield.removedAt ~= nil then
        local stack = shieldStacks and shieldStacks[dest]
        if stack and shieldIdx then
            table.remove(stack, shieldIdx)
            if #stack == 0 then shieldStacks[dest] = nil end
        end
    end
    local shieldCaster, shieldSpellId = shield.casterKey, shield.spellId or 0
    Extra.EnsureSpell(run.spells, shieldSpellId, "Absorb")
    Record(t, "healing", shieldCaster, shieldSpellId, absNum, absNum, false, school, now, true)
    local sOwner = run.sources[shieldCaster] and run.sources[shieldCaster].owner
    if sOwner then
        TouchActive(Channel(run, "healing"), sOwner, now)
        if pull then TouchActive(Channel(pull, "healing"), sOwner, now) end
    end
end

function Meter.ShieldAura(now, subEvent, srcGUID, srcName, srcFlags, dstGUID, spellId, spellName)
    local desc = dstGUID and run and GetShieldDesc(spellId, spellName)
    if not desc then return end
    local id = spellId or 0
    local stack = shieldStacks and shieldStacks[dstGUID]
    if subEvent == "SPELL_AURA_REMOVED" then
        if not stack then return end
        local casterKey = srcGUID and Source(srcGUID, srcName, srcFlags) or nil
        for i = #stack, 1, -1 do
            local e = stack[i]
            if not e.removedAt
                and (e.spellId == id or (spellName and run.spells[e.spellId] and run.spells[e.spellId].name == spellName))
                and (not casterKey or e.casterKey == casterKey) then
                e.removedAt = now
                break
            end
        end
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
    if id > 0 then
        Extra.EnsureSpell(run.spells, id, spellName or "Absorb")
    end
    if not shieldStacks then shieldStacks = {} end
    if not stack then stack = {}; shieldStacks[dstGUID] = stack end
    -- Move existing entry for same caster+spell to top and refresh expiry.
    for i = #stack, 1, -1 do
        local e = stack[i]
        if e.expires < now or (e.removedAt and (now - e.removedAt > 0.15)) then
            table.remove(stack, i)
        elseif e.casterKey == casterKey and e.spellId == id then
            table.remove(stack, i)
        end
    end
    stack[#stack + 1] = {
        casterKey = casterKey,
        spellId = id,
        prio = desc.prio or 3,
        school = desc.school,
        expires = now + (desc.dur or 30),
    }
    if #stack > 16 then table.remove(stack, 1) end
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

function Extra.TargetDebuffs(trace, dest)
    if not trace or not dest then return nil end
    local cached = Extra.debuffCache[dest]
    if cached ~= nil then return cached or nil end
    local dmap = Extra.destDebuffs[dest]
    if not dmap and UnitGUID and UnitDebuff and UnitGUID("target") == dest then
        if Extra.CountKeys(Extra.destDebuffs) < 128 then
            dmap = {}
            local seedStart = (pull and type(Extra.sessionStart) == "number" and targets and targets[dest] ~= nil)
                and max(0, pull.startT or 0) or nil
            local seededIds = seedStart and {} or nil
            for idx = 1, 40 do
                local dName, _, _, dCount, _, _, _, unitCaster, _, _, dId = UnitDebuff("target", idx)
                if not dName then break end
                if dId then
                    local cKey = (unitCaster and UnitGUID and UnitGUID(unitCaster)) or "?"
                    local st = (dCount and dCount > 1) and dCount or 1
                    local entry = dmap[dId]
                    if entry then
                        entry.casters[cKey] = st
                        if st > entry.stacks then entry.stacks = st end
                    else
                        dmap[dId] = { name = dName, stacks = st, casters = { [cKey] = st } }
                    end
                    if seedStart and (not Extra.openDebuffSpans[dId] or seededIds[dId]) then
                        seededIds[dId] = true
                        Extra.OpenDebuffSpan(dId, dName, dest, cKey, seedStart)
                    end
                end
            end
            if next(dmap) then Extra.destDebuffs[dest] = dmap else dmap = nil end
        end
    end
    if not dmap or not next(dmap) then
        Extra.debuffCache[dest] = false
        return nil
    end
    local list = {}
    for _, info in pairs(dmap) do
        if info and info.name then
            list[#list + 1] = info.name .. ((info.stacks or 1) > 1 and (" x" .. info.stacks) or "")
        end
    end
    if #list == 0 then
        Extra.debuffCache[dest] = false
        return nil
    end
    table.sort(list)
    local label = table.concat(list, ", ")
    if not trace.debuffs then trace.debuffs = {} end
    Extra.debuffNames = Extra.debuffNames or {}
    local idx = Extra.debuffNames[label]
    if not idx and #trace.debuffs < 256 then
        idx = #trace.debuffs + 1
        trace.debuffs[idx] = label
        Extra.debuffNames[label] = idx
    end
    if not idx then idx = 0 end
    Extra.debuffCache[dest] = idx
    return idx
end

local function TraceHit(now, t, field, key, id, target, raw, effective, crit, school, event, resisted, blocked, absorbed, stats, direct, missType, glancing, crushing, isCap, destGUID)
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
    if glancing then e.gl = true end
    if crushing then e.cr = true end
    if isCap then e.cap = true end
    if key == run.player or field == "taken" or field == "received" then
        e.effects = Effects(trace, now)
        if stats then e.ap, e.sp = stats.ap, stats.sp end
    end
    if field == "damage" and destGUID then
        e.debuffs = Extra.TargetDebuffs(trace, destGUID)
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

function Extra.SeedBuffSpans(now, startT)
    if not pull or type(Extra.sessionStart) ~= "number" then return end
    local open = Extra.openBuffSpans
    for id, exp in pairs(buffEnds) do
        if exp and exp > now and not open[id] then
            local isPassive = (exp == math.huge)
            local isLong = (not isPassive) and ((exp - now) > 600)
            open[id] = { startT = max(0, startT or 0), passive = isPassive, seeded = true, long = isLong }
        end
    end
end

function Extra.SyncBuffSpans(seen, now)
    if not pull or type(Extra.sessionStart) ~= "number" then return end
    local relT = Extra.RelT(now)
    if not relT then return end
    local open = Extra.openBuffSpans
    for id, st in pairs(open) do
        local exp = buffEnds[id]
        if (seen and not seen[id]) or not exp or exp <= now then
            pull.buffSpans = pull.buffSpans or {}
            Extra.AppendSpan(pull.buffSpans, id, st.startT, relT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
            open[id] = nil
        end
    end
    if seen then
        for id in pairs(seen) do
            local exp = buffEnds[id]
            if not open[id] and exp and exp > now then
                local isPassive = (exp == math.huge)
                local isLong = (not isPassive) and ((exp - now) > 600)
                open[id] = { startT = relT, passive = isPassive, seeded = false, long = isLong }
            end
        end
    end
end

function Extra.CloseBuffSpans(now)
    local open = Extra.openBuffSpans
    if not pull or type(Extra.sessionStart) ~= "number" or not next(open) then
        Extra.openBuffSpans = {}
        return
    end
    local endT = Extra.RelT(now)
    if not endT then
        Extra.openBuffSpans = {}
        return
    end
    local seededLong
    for id, st in pairs(open) do
        if not st.seeded or (not st.passive and not st.long) then
            pull.buffSpans = pull.buffSpans or {}
            Extra.AppendSpan(pull.buffSpans, id, st.startT, endT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
        elseif st.seeded and st.long then
            seededLong = seededLong or {}
            seededLong[#seededLong + 1] = id
        end
    end
    if seededLong then
        table.sort(seededLong, function(a, b)
            if type(a) ~= type(b) then return type(a) == "number" end
            return a < b
        end)
        for i = 1, #seededLong do
            local id = seededLong[i]
            local st = open[id]
            local map = pull.buffSpans
            if map and not map[id] and Extra.CountKeys(map) >= 48 then break end
            if not map then map = {}; pull.buffSpans = map end
            Extra.AppendSpan(map, id, st.startT, endT, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
        end
    end
    Extra.openBuffSpans = {}
end

function Meter.EndBuffScan(seen, now)
    local tNow = now or (GetTime and GetTime() or 0)
    if seen then
        for id in pairs(buffEnds) do
            if not seen[id] then buffEnds[id] = nil end
        end
    end
    buffStacks, effectUntil = seen, nil
    if pull and type(Extra.sessionStart) == "number" then
        Extra.SyncBuffSpans(seen, tNow)
    end
    RebuildDefSnap(tNow)
end

function Meter.AuraSpans(rec, segment, kind)
    if kind ~= "buff" and kind ~= "debuff" then return nil, nil end
    local m = rec and rec.meter
    if not segment or not m then return nil, nil end
    local isBuff = (kind == "buff")
    local names = isBuff and m.buffNames or m.debuffNames
    local saved = isBuff and segment.buffSpans or segment.debuffSpans
    if segment ~= pull then return saved, names end
    local open = isBuff and Extra.openBuffSpans or Extra.openDebuffSpans
    if not open or not next(open) then return saved, names end
    local nowRel = Extra.RelT(GetTime and GetTime() or 0)
    if not nowRel then return saved, names end
    local out = {}
    if saved then
        for id, arr in pairs(saved) do out[id] = arr end
    end
    local function mergeOne(id, st)
        local orig = saved and saved[id]
        if orig then
            local copy = {}
            for i = 1, #orig do copy[i] = orig[i] end
            out[id] = copy
        end
        Extra.AppendSpan(out, id, st.startT, nowRel, Extra.MAX_SPAN_AURAS, Extra.MAX_SPAN_PAIRS)
    end
    if isBuff then
        local seededLong
        for id, st in pairs(open) do
            if not st.seeded or (not st.passive and not st.long) then
                mergeOne(id, st)
            elseif st.seeded and st.long then
                seededLong = seededLong or {}
                seededLong[#seededLong + 1] = id
            end
        end
        if seededLong then
            table.sort(seededLong, function(a, b)
                if type(a) ~= type(b) then return type(a) == "number" end
                return a < b
            end)
            for i = 1, #seededLong do
                local id = seededLong[i]
                if not out[id] and Extra.CountKeys(out) >= 48 then break end
                mergeOne(id, open[id])
            end
        end
    else
        for id, st in pairs(open) do
            mergeOne(id, st)
        end
    end
    if not next(out) then return nil, names end
    return out, names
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
    if unit then
        if ns.GetRealHealth then
            local rCur, rMax = ns.GetRealHealth(unit)
            if rCur and rMax and rMax > 0 then
                hp, maxHp = rCur, rMax
            elseif UnitHealth and UnitHealthMax then
                hp, maxHp = UnitHealth(unit) or 0, UnitHealthMax(unit) or 0
            end
        elseif UnitHealth and UnitHealthMax then
            hp, maxHp = UnitHealth(unit) or 0, UnitHealthMax(unit) or 0
        end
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
    local mk = Extra.raidMarks and Extra.raidMarks[guid]
    if mk then v.mark = mk end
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
    Extra.CloseAuras(now)
    if pull then
        Extra.CloseBuffSpans(now)
        pull.seconds = PullTime(now)
        run.seconds = run.seconds + pull.seconds
        if buffAt then
            AddActive(buffTime, now)
            AddTimes(run.buffs, buffTime)
        end
        pull, targets, victims, defeated, timelineTargets = nil, {}, nil, nil, nil
    else
        Extra.openBuffSpans = {}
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
    if refresh then
        Meter.Refresh()
        if ns.OnApiPullEnded then ns.OnApiPullEnded(refresh, run) end
    end
end

function Meter.Detach(now)
    Meter.ClosePull(now)
    run, owners, deadOwners, targets, bosses, petKeys = nil, nil, nil, nil, nil, nil
    shieldStacks, guidToUnit, lastDeathAt = nil, nil, nil
    buffEnds, buffNames, activeDefSnap = {}, {}, nil
    effectNames, effectIndex, effectUntil = nil, nil, nil
    Extra.ResetTransient()
    Extra.lastKnownHp = {}
    Extra.liveResetAt = nil
    Extra.raidMarks = {}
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
    Extra.CloseAurasForDest(dest, now)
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
                if event == "UNIT_DIED" then Kill(rec, boss, target or boss.name, now - sessionStart, dest) end
            end
            if (not rec or rec.kind ~= "trial") and not next(timelineTargets) then
                pull.timelineEnd = now - sessionStart
                Meter.Dirty()
            end
        end
        if not next(targets) and not (rec and rec.kind == "trial" and rec.phase == 3) then Meter.ClosePull(now) end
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
    if type(sessionStart) == "number" then Extra.sessionStart = sessionStart end
    Extra.SeedBuffSpans(now, max(0, pull.startT))
    run.pulls[#run.pulls + 1] = pull
    if #run.pulls > MAX_PULLS then table.remove(run.pulls, 1) end
end

local function ResolvePart(rec, dest, target, destFlags, t)
    local part = targets[dest]
    if part then return part end
    local dummy = TrainingDummy(target, dest, destFlags)
    local trial = rec and rec.kind == "trial"
    local encounter, bEnc, bNpcId
    if dummy then
        encounter = target or "Training Dummy"
    else
        encounter, bEnc, bNpcId = BossName(rec, target, dest)
        if not encounter and trial then
            encounter = (rec.trial == 1 and "Trial of the Champion") or (rec.trial == 3 and "Trial of the Crusader") or target or "Trial"
        end
    end
    if encounter then
        part = Engage(encounter, dest, t, dummy or trial, bEnc, bNpcId)
        if dummy then
            pull.isDummy = true
        elseif not trial then
            pull.isBoss = true
        end
    end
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
function Meter.Event(rec, now, combatStart, playerGUID, event, src, name, flags, dest, target, destFlags, id, spell, raw, excess, crit, healing, school, sessionStart, stamp, resisted, blocked, absorbed, extraId, extraName, stats, missType, extra)
    if type(sessionStart) == "number" and (not run or rec.meter == run) then
        Extra.sessionStart = sessionStart
    end
    if event == "UNIT_DIED" or event == "UNIT_DESTROYED" then
        HandleUnitDeath(rec, now, dest, target, event, sessionStart)
        return
    end
    -- Recover signed 32-bit integer wraparound if a single hit exceeds 2,147,483,647 (preserves sentinels).
    if type(raw) == "number" and raw < 0 then raw = raw + 4294967296 end
    if type(excess) == "number" and excess < -1 then excess = excess + 4294967296 end
    if type(resisted) == "number" then
        if resisted <= -1000000 then resisted = resisted + 4294967296
        elseif resisted < 0 then resisted = 0 end
    end
    if type(blocked) == "number" then
        if blocked < -1 then blocked = blocked + 4294967296
        elseif blocked == -1 then blocked = 0 end
    end
    if type(absorbed) == "number" then
        if absorbed < -1 then absorbed = absorbed + 4294967296
        elseif absorbed == -1 then absorbed = 0 end
    end
    local glancing = extra and extra.glancing and true or false
    local crushing = extra and extra.crushing and true or false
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
        key = Extra.EnsureFromSource(run.sources, name)
    end
    if not run.sources[key] then
        local class
        if src and Flag(flags, 0x400) and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(src)) end
        run.sources[key] = { name = name or src, owner = owner, classToken = class }
    end
    if toFriendly and not toMe then
        local byKey = Extra.TargetByKey(dest, destFlags, false)
        if byKey == "pet:taken" then
            if not run.sources[byKey] then run.sources[byKey] = { name = "Pets" } end
        elseif byKey == dest and not run.sources[dest] then
            local dClass
            if dest and Flag(destFlags, 0x400) and GetPlayerInfoByGUID then dClass = select(2, GetPlayerInfoByGUID(dest)) end
            run.sources[dest] = { name = target or dest, owner = owners[dest], classToken = dClass }
        end
    end
    if summon then
        owners[dest], petKeys[dest] = owner or key, nil
        if deadOwners then deadOwners[dest] = nil end
        return
    end
    id, spell = id or 0, spell or "Unknown"
    if school == 0 then school = nil end
    if not missed and not extraId then Extra.EnsureSpell(run.spells, id, spell) end
    local effective = raw and raw - min(raw, max(0, tonumber(excess) or 0))
    -- Credit full enemy-side absorbed misses (SPELL_MISSED "ABSORB") so DPS against shielded bosses isn't lost,
    -- while preserving exact raw/effective/absorbed fields on partial SPELL_DAMAGE hits.
    if enemyAbsorb then
        raw = absNum
        effective = absNum
    end
    local isCap = not healing and not missed and not avoided and Extra.IsCapHit(raw)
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
            if not healing and absNum > 0 then
                CreditShieldAbsorb(t, dest, destFlags, toMe, absNum, school, now)
            end
            Incoming(now, dest, key, id, raw or 0, effective or 0, false, resisted, blocked, absorbed, crit, excess, school, missType)
            if not avoided then
                if toMe then
                    Record(t, "taken", key, id, raw, effective, crit, school, now, nil, isCap)
                end
                local byKey = Extra.TargetByKey(dest, destFlags, toMe)
                if byKey == "pet:taken" and not run.sources[byKey] then run.sources[byKey] = { name = "Pets" } end
                Add(Channel(run, "takenBy"), byKey, id, raw, effective, crit, school, nil, nil, nil, isCap)
                if not grouped and not (owners and owners[dest]) and raw and raw > 0 then
                    Extra.RecordEnemySpell(run, id, spell, school, dest, raw, effective)
                end
            end
            Meter.Dirty()
            return
        elseif not pull and run.count > 0 and (event == "SPELL_PERIODIC_DAMAGE" or (event == "SPELL_DAMAGE" and periodic[id])) then
            Add(run, key, id, raw, effective, crit, school, now, glancing, crushing, isCap)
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
            local boss, bEnc, bNpcId = BossName(rec, name, src)
            if boss then targets[src] = Engage(boss, src, t, rec and rec.kind == "trial", bEnc, bNpcId) end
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
                if not healing and not grouped and not (owners and owners[dest]) and raw and raw > 0 then
                    Extra.RecordEnemySpell(run, id, spell, school, dest, raw, effective)
                    Extra.RecordEnemySpell(pull, id, spell, school, dest, raw, effective)
                end
                local field = RecordTargetPair(t, dest, key, id, raw, effective, crit, school, now, healing, toMe, isCap, destFlags)
                if toMe then
                    TraceHit(now, t, field, key, id, target, raw, effective, crit, school, event, resisted, blocked, absorbed, stats, nil, nil, glancing, crushing, isCap)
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
                Extra.EnsureSpell(run.spells, id, spell)
                local victim = part and dest and Victim(part, dest, target, t, 0, 0, personal) or nil
                TraceHit(now, t, "damage", key, id, victim and victim.index or target, 0, 0, false, school, event, resisted, blocked, absorbed, stats, nil, missType, nil, nil, nil, dest)
            end
        end
        Sample(t, nil, nil, nil, nil, nil, nil, contact and key == run.player and IsSwing(event, id, spell) and contact)
        Meter.Dirty()
        return
    end
    pull.raw = pull.raw + raw
    pull.effective = pull.effective + effective
    if isCap then
        pull.capHits = (pull.capHits or 0) + 1
        part.capHits = (part.capHits or 0) + 1
    end
    Add(run, key, id, raw, effective, crit, school, now, glancing, crushing, isCap)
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
    Add(victim, key, id, raw, effective, crit, school, now, glancing, crushing, isCap)
    if not enemyAbsorb then
        if pull.realHp and pull.realHp[dest] then
            pull.realHp[dest].logged = (pull.realHp[dest].logged or 0) + effective
        else
            Extra.realHpLogged[dest] = (Extra.realHpLogged[dest] or 0) + effective
        end
    end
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
    TraceHit(now, t, "damage", key, id, victim.index, raw, effective, crit, school, event, resisted, blocked, absorbed, stats, direct, nil, glancing, crushing, isCap, dest)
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
            if (actor.capHits or 0) > 0 then row.capHits = (row.capHits or 0) + actor.capHits end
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
                if spell.min then row.min = row.min and min(row.min, spell.min) or spell.min end
                if spell.max then row.max = max(row.max or 0, spell.max) end
                if (spell.nHits or 0) > 0 then
                    row.nHits = (row.nHits or 0) + spell.nHits
                    row.nSum = (row.nSum or 0) + (spell.nSum or 0)
                    if spell.nMin then row.nMin = row.nMin and min(row.nMin, spell.nMin) or spell.nMin end
                    row.nMax = max(row.nMax or 0, spell.nMax or 0)
                end
                if (spell.cHits or 0) > 0 then
                    row.cHits = (row.cHits or 0) + spell.cHits
                    row.cSum = (row.cSum or 0) + (spell.cSum or 0)
                    if spell.cMin then row.cMin = row.cMin and min(row.cMin, spell.cMin) or spell.cMin end
                    row.cMax = max(row.cMax or 0, spell.cMax or 0)
                end
                if (spell.glancing or 0) > 0 then row.glancing = (row.glancing or 0) + spell.glancing end
                if (spell.crushing or 0) > 0 then row.crushing = (row.crushing or 0) + spell.crushing end
                if (spell.capHits or 0) > 0 then row.capHits = (row.capHits or 0) + spell.capHits end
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
            row.name = spell and spell.name or tostring(row.id)
            row.kind = spell and spell.kind or "Other"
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
    if not m then return field and 0 or (rec.damageTotals and rec.damageTotals.total or 0) end
    local data = part or m
    if field then
        data = data[field]
        if not data then return 0 end
        if field ~= "healing" then return data[metric] end
    end
    return OwnedTotal(m, data, metric)
end

-- OverflowHealth real-HP reconciliation: tracks actual 64-bit HP dropped per enemy GUID.
function Meter.UnitHealth(now, guid, cur, maxHp, isOverflow)
    if not guid or not cur or not maxHp or cur ~= cur or maxHp ~= maxHp or cur < 0 or maxHp <= 0 or maxHp >= math.huge then return end
    local cache = Extra.lastKnownHp
    if not cache then cache = {}; Extra.lastKnownHp = cache end
    local prev = cache[guid]
    if not pull then
        if prev and prev.overflow and not isOverflow and prev.at and now and (now - prev.at) <= 2.0 then return end
        Extra.SetLastHp(guid, cur, maxHp, isOverflow or false, now)
        return
    end
    local map = pull.realHp
    if not map then map = {}; pull.realHp = map end
    local entry = map[guid]
    if not entry then
        if Extra.CountKeys(map) >= 60 then return end
        local initDrop = 0
        local initOv = isOverflow or false
        if prev and prev.max == maxHp and prev.at and now and (now - prev.at) <= 2.0 then
            if prev.overflow then initOv = true end
            if (not prev.overflow or isOverflow) and cur < prev.cur and cur ~= maxHp then
                initDrop = prev.cur - cur
            end
        end
        entry = {
            max = maxHp,
            last = cur,
            dropped = initDrop,
            healed = 0,
            logged = Extra.realHpLogged[guid] or 0,
            overflow = initOv,
        }
        map[guid] = entry
        Extra.realHpLogged[guid] = nil
        Extra.SetLastHp(guid, cur, maxHp, initOv, now)
        return
    end
    if entry.overflow and not isOverflow then return end
    if isOverflow then entry.overflow = true end
    if maxHp < entry.max then
        entry.last = min(entry.last, cur)
    end
    if maxHp ~= entry.max then entry.max = maxHp end
    if cur < entry.last then
        if cur ~= maxHp then
            entry.dropped = entry.dropped + (entry.last - cur)
        end
        entry.last = cur
    elseif cur > entry.last then
        entry.last = cur
    end
    Extra.SetLastHp(guid, cur, maxHp, entry.overflow, now)
end

function Meter.EnemyHeal(now, guid, amount)
    if not pull or not pull.realHp or not guid or not amount or amount <= 0 then return end
    local entry = pull.realHp[guid]
    if entry then
        entry.healed = (entry.healed or 0) + amount
    end
end

function Meter.RealHpSummary(scope)
    if not scope then return nil end
    local dropped, healed, logged, overflow = 0, 0, 0, false
    local function fold(seg)
        local map = seg and seg.realHp
        if not map then return end
        local n, segLogged = 0, 0
        for _, e in pairs(map) do
            n = n + 1
            dropped = dropped + (e.dropped or 0)
            healed = healed + (e.healed or 0)
            segLogged = segLogged + (e.logged or 0)
            if e.overflow then overflow = true end
        end
        local singleVictim = true
        if seg.parts then
            local vCount = 0
            for _, bp in pairs(seg.parts) do
                if bp.victims then
                    for _ in pairs(bp.victims) do
                        vCount = vCount + 1
                        if vCount > 1 then singleVictim = false; break end
                    end
                end
                if not singleVictim then break end
            end
        end
        if n == 1 and singleVictim and segLogged == 0 and (seg.effective or 0) > 0 then
            segLogged = seg.effective
        end
        logged = logged + segLogged
    end
    if scope.realHp then
        fold(scope)
    elseif scope.pulls then
        for _, p in ipairs(scope.pulls) do fold(p) end
    end
    local capHits = scope.capHits or 0
    if dropped <= 0 and capHits <= 0 then return nil end
    return {
        dropped = dropped,
        healed = healed,
        logged = logged,
        excess = max(0, dropped - logged),
        overflow = overflow,
        capHits = capHits,
    }
end

function Meter.SpellCasts(scope, actorKey, spellId)
    if not scope or not scope.casts or not actorKey or not spellId then return 0 end
    local map = scope.casts[actorKey]
    return map and map[spellId] or 0
end

function Meter.Cast(rec, now, playerGUID, src, name, flags, dest, target, destFlags, id, spell, sessionStart)
    if not (pull or entered) or type(id) ~= "number" or id <= 0 then return end
    if not run or (rec and run ~= rec.meter) then return end
    local key, owner = Source(src, name, flags)
    local relT = 0
    if pull and sessionStart and now then
        relT = max(0, now - sessionStart - (pull.timelineStart or pull.startT or 0))
    end
    local spellName = spell or (run.spells and run.spells[id] and run.spells[id].name) or tostring(id)
    if key then
        if not run.sources[key] then
            local class
            if src and Flag(flags, 0x400) and GetPlayerInfoByGUID then class = select(2, GetPlayerInfoByGUID(src)) end
            run.sources[key] = { name = name or src, owner = owner, classToken = class }
        end
        if run.spells then
            Extra.EnsureSpell(run.spells, id, spellName)
        end
        Extra.BumpNestedCount(run, "casts", key, id, 40, 80)
        if pull then Extra.BumpNestedCount(pull, "casts", key, id, 40, 80) end
        if Catalog.cooldowns[id] then
            Extra.BumpNestedCount(run, "cooldowns", key, id, 40, 40)
            if pull then
                Extra.BumpNestedCount(pull, "cooldowns", key, id, 40, 40)
                local evs = pull.cdEvents
                if not evs then evs = {}; pull.cdEvents = evs end
                if #evs < 80 then
                    evs[#evs + 1] = { t = relT, key = key, id = id, name = spellName }
                end
            end
        end
        if Catalog.potions[id] then
            Extra.BumpNestedCount(run, "potions", key, id, 40, 24)
            Utility(run, key, "Potion", id, spellName, id, spellName)
            if pull then
                Extra.BumpNestedCount(pull, "potions", key, id, 40, 24)
                Utility(pull, key, "Potion", id, spellName, id, spellName)
            end
        end
    elseif pull and not Flag(flags, 0x10) then
        local evs = pull.enemyCasts
        if not evs then evs = {}; pull.enemyCasts = evs end
        if #evs < 120 then
            evs[#evs + 1] = { t = relT, id = id, name = spellName, src = name or "Unknown" }
        end
    end
end

function Meter.Aura(rec, now, subEvent, playerGUID, src, name, flags, dest, target, destFlags, id, spell, auraType, sessionStart, stacks)
    if not pull or type(id) ~= "number" or id <= 0 or not dest then return end
    if not run or (rec and run ~= rec.meter) then return end
    if type(sessionStart) == "number" then Extra.sessionStart = sessionStart end
    local toMe = dest == playerGUID
    local toFriendly = toMe or (owners and owners[dest] ~= nil)
        or (run.sources and run.sources[dest] ~= nil)
        or (destFlags and destFlags % 8 ~= 0 and (Flag(destFlags, 0x400) or Flag(destFlags, 0x10)))
    local isDose = subEvent == "SPELL_AURA_APPLIED_DOSE" or subEvent == "SPELL_AURA_REMOVED_DOSE"
    local isApply = subEvent == "SPELL_AURA_APPLIED" or isDose
    local isRefresh = subEvent == "SPELL_AURA_REFRESH"
    local isRemove = subEvent == "SPELL_AURA_REMOVED" or subEvent == "SPELL_AURA_BROKEN" or subEvent == "SPELL_AURA_BROKEN_SPELL"
    if not isApply and not isRefresh and not isRemove then return end

    if auraType == "DEBUFF" and not toFriendly then
        -- Always track active target debuffs generically for per-hit prerequisite inspection.
        local cKey = src or "?"
        local dmap = Extra.destDebuffs[dest]
        if not isRemove then
            local entry = dmap and dmap[id]
            local prevCasterStacks = entry and entry.casters[cKey] or 1
            local newStacks
            if isDose then
                local s = tonumber(stacks)
                if s ~= nil then
                    newStacks = s
                elseif subEvent == "SPELL_AURA_REMOVED_DOSE" then
                    newStacks = prevCasterStacks - 1
                else
                    newStacks = prevCasterStacks + 1
                end
            elseif isRefresh then
                newStacks = prevCasterStacks
            else
                newStacks = 1
            end
            if subEvent == "SPELL_AURA_REMOVED_DOSE" and newStacks <= 0 then
                isRemove = true
            else
                if not dmap then
                    if Extra.CountKeys(Extra.destDebuffs) < 128 then
                        dmap = {}; Extra.destDebuffs[dest] = dmap
                    end
                end
                if dmap then
                    if entry then
                        entry.casters[cKey] = newStacks
                        local maxS = 1
                        for _, cs in pairs(entry.casters) do
                            if cs > maxS then maxS = cs end
                        end
                        if maxS ~= entry.stacks then
                            entry.stacks = maxS
                            Extra.debuffCache[dest] = nil
                        end
                    else
                        local dName = spell or (GetSpellInfo and GetSpellInfo(id)) or ("Spell #" .. tostring(id))
                        dmap[id] = { name = dName, stacks = (newStacks > 1 and newStacks or 1), casters = { [cKey] = newStacks } }
                        Extra.debuffCache[dest] = nil
                    end
                end
            end
        end
        if isRemove and dmap then
            local entry = dmap[id]
            if entry then
                entry.casters[cKey] = nil
                if not next(entry.casters) then
                    dmap[id] = nil
                    if not next(dmap) then Extra.destDebuffs[dest] = nil end
                    Extra.debuffCache[dest] = nil
                else
                    local maxS = 1
                    for _, cs in pairs(entry.casters) do
                        if cs > maxS then maxS = cs end
                    end
                    if maxS ~= entry.stacks then
                        entry.stacks = maxS
                        Extra.debuffCache[dest] = nil
                    end
                end
            end
        end
        local key = Source(src, name, flags)
        if isRemove then
            Extra.CloseDebuffSpan(id, dest, cKey, now)
        elseif type(Extra.sessionStart) == "number" and ((targets and targets[dest] ~= nil) or key ~= nil) then
            local relT = Extra.RelT(now)
            if relT then
                local existing = dmap and dmap[id]
                local dName = spell or (existing and existing.name) or (GetSpellInfo and GetSpellInfo(id)) or ("Spell #" .. tostring(id))
                Extra.OpenDebuffSpan(id, dName, dest, cKey, relT)
            end
        end
        if not key then return end
        local st = Extra.openDebuffs[id]
        if isRemove then
            local cmap = st and st.dests and st.dests[dest]
            if cmap and cmap[cKey] then
                cmap[cKey] = nil
                if not next(cmap) then st.dests[dest] = nil end
                st.count = (st.count or 1) - 1
                if st.count <= 0 then
                    Extra.CloseEntry(st.pullEntry, now)
                    Extra.CloseEntry(st.runEntry, now)
                    Extra.openDebuffs[id] = nil
                end
            end
            return
        end
        local pe = Extra.EnsureDebuff(pull, id, spell, key)
        local re = Extra.EnsureDebuff(run, id, spell, key)
        if not pe and not re then return end
        if not st then
            st = { pullEntry = pe, runEntry = re, dests = {}, count = 0 }
            Extra.openDebuffs[id] = st
        end
        local cmap = st.dests[dest]
        if not cmap then cmap = {}; st.dests[dest] = cmap end
        if not cmap[cKey] then
            cmap[cKey] = true
            st.count = (st.count or 0) + 1
        end
        local opened = false
        if pe and not pe.since then pe.since = now; pe.apps = pe.apps + 1; opened = true end
        if re and not re.since then re.since = now; re.apps = re.apps + 1; opened = true end
        if not opened and subEvent == "SPELL_AURA_APPLIED" then
            if pe then pe.apps = pe.apps + 1 end
            if re then re.apps = re.apps + 1 end
        end
    elseif auraType == "BUFF" and toFriendly and not toMe and not (owners and owners[dest]) then
        local gmap = Extra.openGroupBuffs[dest]
        local st = gmap and gmap[id]
        if isRemove then
            if st then
                Extra.CloseEntry(st.pullEntry, now)
                Extra.CloseEntry(st.runEntry, now)
                gmap[id] = nil
                if not next(gmap) then Extra.openGroupBuffs[dest] = nil end
            end
            return
        end
        local pe = Extra.EnsureGroupBuff(pull, dest, id, spell)
        local re = Extra.EnsureGroupBuff(run, dest, id, spell)
        if not pe and not re then return end
        if not gmap then gmap = {}; Extra.openGroupBuffs[dest] = gmap end
        if not st then
            st = { pullEntry = pe, runEntry = re }
            gmap[id] = st
        end
        if pe and not pe.since then pe.since = now; pe.apps = pe.apps + 1 end
        if re and not re.since then re.since = now; re.apps = re.apps + 1 end
    end
end

Meter.POWER_TYPES = {
    [0] = { name = "Mana",        short = "Mana",   color = { .28, .62, 1.0 } },
    [1] = { name = "Rage",        short = "Rage",   color = { .95, .30, .30 } },
    [2] = { name = "Focus",       short = "Focus",  color = { 1.0, .56, .25 } },
    [3] = { name = "Energy",      short = "Energy", color = { 1.0, .86, .25 } },
    [5] = { name = "Runes",       short = "Runes",  color = { .55, .78, .92 } },
    [6] = { name = "Runic Power", short = "Runic",  color = { .24, .86, .95 } },
}

function Extra.AddResource(seg, actorKey, powerType, spellId, amount, casterName, playerKey)
    local res = seg.resources
    if not res then
        res = { total = 0, byPower = {}, actors = {} }
        seg.resources = res
    end
    local act = res.actors[actorKey]
    if not act then
        if (playerKey == nil or actorKey ~= playerKey) and Extra.CountKeys(res.actors) >= 40 then return end
        act = { total = 0, byPower = {} }
        res.actors[actorKey] = act
    end
    local pb = act.byPower[powerType]
    if not pb then
        if Extra.CountKeys(act.byPower) >= 6 then return end
        pb = { total = 0, ticks = 0, max = 0, spells = {} }
        act.byPower[powerType] = pb
    end
    local sp = pb.spells[spellId]
    if not sp then
        if Extra.CountKeys(pb.spells) >= 48 then return end
        sp = { amt = 0, ticks = 0, max = 0 }
        pb.spells[spellId] = sp
    end
    if casterName == "" then casterName = nil end
    if sp.ticks == 0 then
        sp.from = casterName
    elseif sp.from ~= casterName then
        sp.from = "Multiple"
    end
    res.total = res.total + amount
    res.byPower[powerType] = (res.byPower[powerType] or 0) + amount
    act.total = act.total + amount
    pb.total = pb.total + amount
    pb.ticks = pb.ticks + 1
    if amount > pb.max then pb.max = amount end
    sp.amt = sp.amt + amount
    sp.ticks = sp.ticks + 1
    if amount > sp.max then sp.max = amount end
end

function Meter.Resource(rec, now, playerGUID, subEvent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName, amount, powerType, sessionStart)
    if not rec or not pull or not run or run ~= rec.meter then return end
    if type(amount) ~= "number" or amount <= 0 or amount ~= amount or amount == math.huge then return end
    if Meter.POWER_TYPES[powerType] == nil then return end
    if not run.player and playerGUID then run.player = playerGUID end
    local isLeech = (subEvent == "SPELL_LEECH" or subEvent == "SPELL_PERIODIC_LEECH")
    local recipGUID, recipName, recipFlags
    if isLeech then
        recipGUID, recipName, recipFlags = srcGUID, srcName, srcFlags
    else
        recipGUID, recipName, recipFlags = dstGUID, dstName, dstFlags
    end
    local isMe = (playerGUID ~= nil and recipGUID == playerGUID)
    if not isMe and not (recipGUID and recipFlags and recipFlags % 8 ~= 0 and Flag(recipFlags, 0x400)) then return end
    local recipKey = recipGUID
    if not recipKey then return end
    if not run.sources[recipKey] then
        local class
        if recipFlags and Flag(recipFlags, 0x400) and GetPlayerInfoByGUID then
            class = select(2, GetPlayerInfoByGUID(recipGUID))
        end
        run.sources[recipKey] = { name = recipName or recipGUID, classToken = class }
    end
    local id = spellId or spellName or 0
    Extra.EnsureSpell(run.spells, id, spellName)
    local casterKey, casterLabel
    local srcOwner = srcGUID and owners and owners[srcGUID] or nil
    if srcOwner then
        if srcOwner ~= recipKey then
            casterKey = srcOwner
            casterLabel = (run.sources[srcOwner] and run.sources[srcOwner].name) or srcName
        end
    elseif srcGUID and srcGUID ~= recipGUID then
        if srcFlags and srcFlags % 8 ~= 0 and Flag(srcFlags, 0x400) then
            casterKey = srcGUID
            if not run.sources[casterKey] then
                local cClass
                if GetPlayerInfoByGUID then
                    cClass = select(2, GetPlayerInfoByGUID(srcGUID))
                end
                run.sources[casterKey] = { name = srcName or "Unknown", classToken = cClass }
            end
        end
        casterLabel = srcName
    end
    if casterLabel == "" or casterLabel == recipName then casterLabel = nil end
    local playerKey = run.player or playerGUID
    Extra.AddResource(run, recipKey, powerType, id, amount, casterLabel, playerKey)
    Extra.AddResource(pull, recipKey, powerType, id, amount, casterLabel, playerKey)
    if isMe then
        local baseStart = type(sessionStart) == "number" and sessionStart or Extra.sessionStart
        if type(baseStart) == "number" then
            local relT = now - baseStart
            local traceKey = casterKey or recipKey
            Sample(relT, "resources", traceKey, id, amount, amount, false)
            if timelineTargets and not pull.timelineEnd then
                local e = Trace(relT, "resources", traceKey, id)
                if e then
                    e.raw = amount
                    e.effective = amount
                    e.power = powerType
                    if subEvent == "SPELL_PERIODIC_ENERGIZE" or subEvent == "SPELL_PERIODIC_LEECH" then
                        e.tick = true
                    end
                end
            end
        end
    end
    Meter.Dirty()
end

function Meter.SetRaidMark(guid, mark)
    if not guid then return end
    if mark and mark >= 1 and mark <= 8 then
        Extra.raidMarks[guid] = mark
    else
        Extra.raidMarks[guid] = nil
    end
end

function Meter.ResetLive(now)
    now = now or (GetTime and GetTime() or 0)
    if pull then Meter.ClosePull(now) end
    pull, targets, victims, defeated, timelineTargets = nil, {}, nil, nil, nil
    entered, buffAt, buffTime, signals, signalTimes = nil, nil, nil, nil, nil
    Extra.ResetTransient()
    Extra.lastKnownHp = {}
    if run and run.trace then Extra.RebuildDebuffNames(run.trace) end
    Extra.liveResetAt = now
    if ns.OnApiReset then ns.OnApiReset("live") end
    if Meter.Dirty then Meter.Dirty() end
end
