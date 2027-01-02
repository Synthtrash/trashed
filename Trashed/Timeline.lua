local _, ns = ...
if not ns.active then return end
local Meter, Comma, fmt = ns.Trashed, ns.Ebonhold.FormatComma, string.format
local floor, ceil, min, max, abs, sqrt = math.floor, math.ceil, math.min, math.max, math.abs, math.sqrt
local W, H, COMPACT, X, Y, PW, PH = 884, 686, 584, 14, 144, 856, 168
local EPS = 1e-7 -- Repeated zooms can move an exact boundary by a few floating-point bits.
local COMBAT_THROTTLE = 1.0
local BURST_COLOR = {.35, .85, 1}
local MAJOR_CD_NAMES = {
    ["heroism"] = true, ["bloodlust"] = true,
    ["shamanistic rage"] = true, ["feral spirit"] = true,
    ["recklessness"] = true, ["death wish"] = true, ["bladestorm"] = true,
    ["berserking"] = true, ["berserk"] = true, ["blood fury"] = true,
    ["avenging wrath"] = true, ["metamorphosis"] = true,
    ["icy veins"] = true, ["combustion"] = true, ["arcane power"] = true,
    ["adrenaline rush"] = true, ["killing spree"] = true, ["shadow dance"] = true, ["blade flurry"] = true,
    ["bestial wrath"] = true, ["rapid fire"] = true,
    ["power infusion"] = true, ["shadowfiend"] = true,
    ["unbreakable armor"] = true, ["summon gargoyle"] = true, ["hysteria"] = true, ["dancing rune weapon"] = true,
    ["starfall"] = true, ["tiger's fury"] = true,
}
local channels = {"damage", "taken", "healing", "received", "resources"}
local titles = {"Damage done", "Damage taken", "Healing done", "Healing received", "Resource gains"}
local sections = {"Sources", "Targets", "Abilities", "Combat log", "Buffs", "Debuffs"}
local dimensions = {"source", "target", "id"}
local rates = {"DPS", "DTPS", "HPS", "HPS", "RPS"}
local colors = {{.35,.83,1}, {1,.70,.28}, {.44,.91,.53}, {1,.48,.65}, {.76,.60,1}}
local columns = {
    {"name", 240}, {"total", 104, "Amount"}, {"share", 66, "Share"}, {"rate", 86},
    {"hits", 58, "Hits"}, {"crit", 68, "Crit %"}, {"avg", 86, "Avg hit"}, {"peak", 88, "Max hit"},
    {"miss", 52, "Miss"}, {"parry", 54, "Parry"}, {"dodge", 58, "Dodge"},
    {"block", 56, "Block"}, {"resist", 58, "Resist"},
    {"min", 72, "Min hit"}, {"glancing", 58, "Glance"}, {"casts", 56, "Casts"},
    {"dpc", 76, "DPC"}, {"capHits", 48, "Cap"},
}
local colShort = {
    [2] = "Amount", [3] = "Share", [4] = "DPS", [5] = "Hits",
    [6] = "Crit %", [7] = "Avg", [8] = "Max", [9] = "Miss",
    [10] = "Parry", [11] = "Dodge", [12] = "Block", [13] = "Resist",
    [14] = "Min", [15] = "Glance", [16] = "Casts", [17] = "DPC", [18] = "Cap",
}
local logFields = {
    {"Time", 70}, {"Ability", 163}, {"Source", 83}, {"Target", 159},
    {"Result", 67}, {"Proc", 120}, {"Raw", 96}, {"Effective", 98},
}
local markerLegend = {
    {label = "Uptime", x = 14, w = 46, key = "timelineLaneUptime", tip = "Melee uptime estimated from your swings, including misses."},
    {label = "Burst", x = 74, w = 36, key = "timelineLaneBurst", tip = "Burst cooldown and trinket windows."},
    {label = "Near-death", x = 124, w = 66, key = "timelineLaneNearDeath", tip = "Near-death health drops recorded during the encounter."},
    {label = "Death", x = 204, w = 38, key = "timelineLaneDeath", tip = "Death events recorded during the encounter."},
    {label = "Major CDs", x = 256, w = 64, key = "timelineLaneCDs", tip = "Major player cooldown windows detected from active buffs."},
}
local helpLines = {
    "Timeline controls",
    "Wheel or drag on graph to zoom",
    "Click graph to pin cursor · click again to unpin",
    "Click an ability row to filter · click column headers to sort",
    "Scroll table or combat log with mouse wheel",
    "Right-click to step back / close",
}

local T = {
    HUD_H = 295, HUD_Y = 116, HUD_PH = 136,
    BURST_BAND = {.35, .85, 1, .14},
    MAJOR_CD = {.78, .56, 1},
    MAJOR_CD_BAND = {.78, .56, 1, .12},
    CMP_COLOR = {.58, .80, 1, .72},
    MISS_LABELS = {
        PARRY = "Parry", DODGE = "Dodge", MISS = "Miss", BLOCK = "Block",
        RESIST = "Resist", IMMUNE = "Immune", DEFLECT = "Deflect", EVADE = "Evade",
        ABSORB = "Absorb", REFLECT = "Reflect",
    },
    MISS_KEYS = {
        PARRY = "parry", DODGE = "dodge", MISS = "miss", BLOCK = "block",
        RESIST = "resist", IMMUNE = "immune",
    },
    MISS_WARN = {BLOCK = true, RESIST = true, ABSORB = true},
    AVOID_ORDER = {
        {"parry", "Parry"}, {"dodge", "Dodge"}, {"miss", "Miss"},
        {"block", "Block"}, {"resist", "Resist"}, {"immune", "Immune"},
        {"other", "Avoid"},
    },
    SPLIT_REPORT_COLS = {{1, 226}, {2, 106}, {4, 88}},
    SPLIT_LOG_COLS = {{1, 68}, {2, 132}, {4, 90}, {5, 54}, {8, 80}},
    GRAN_STEPS = {false, .25, .5, 1.0},
    CHART_LABELS = {"Lines", "HUD"},
    BOTTOM_LABELS = {"Tabs", "Split"},
    CURVE_LABELS = {"2px", "3px", "Fill"},
    GRAN_LABELS = {"Auto", "0.25s", "0.5s", "1.0s"},
    ReportCols = columns,
    ColShort = colShort,
    SECTION_WIDTHS = {74, 72, 76, 88, 60, 72},
    AURA_BAND_COLORS = {
        {.24, .88, .76},
        {1.0, .78, .26},
        {.76, .52, 1.0},
        {1.0, .44, .56},
    },
    AURA_BUFF_COLOR = {.24, .88, .76},
    AURA_DEBUFF_COLOR = {1.0, .58, .30},
    AURA_TRACK_X = 348,
    AURA_TRACK_W = 504,
    AURA_MAX_BARS = 24,
    AURA_HEADERS = {
        {"Aura", 0, 224, "LEFT"},
        {"Uptime", 224, 66, "RIGHT"},
        {"Apps", 290, 52, "RIGHT"},
    },
}
local EMPTY_CFG = {}

function T.Cfg()
    local cfg = ns.db and ns.db.ebonholdCfg
    return type(cfg) == "table" and cfg or EMPTY_CFG
end

function T.ChartMode(cfg)
    local m = (cfg or T.Cfg()).timelineChartMode
    return (m == 2 or m == 3) and 2 or 1
end

function T.BottomMode(cfg)
    return (cfg or T.Cfg()).timelineBottomMode == 2 and 2 or 1
end

function T.CurveStyle(cfg)
    local s = (cfg or T.Cfg()).timelineCurveStyle
    return (s == 2 or s == 3) and s or 1
end

function T.Granularity(cfg)
    local g = (cfg or T.Cfg()).timelineGranularity
    return (g == 2 or g == 3 or g == 4) and g or 1
end

function T.Opacity(cfg)
    local v = (cfg or T.Cfg()).timelineOpacity
    if type(v) ~= "number" or v ~= v then return 90 end
    return floor(ns.Clamp(v, 55, 95) / 5 + .5) * 5
end

function T.LaneOn(cfg, key)
    return (cfg or T.Cfg())[key] ~= false
end

function T.ActiveCols(cfg)
    local raw = (cfg or T.Cfg()).timelineCols
    local list, on = {1}, {}
    if type(raw) == "string" and raw ~= "" then
        for tok in raw:gmatch("%d+") do
            local idx = tonumber(tok)
            if idx and idx >= 2 and idx <= #columns and not on[idx] then
                on[idx] = true
                list[#list + 1] = idx
            end
        end
    end
    if #list == 1 then
        for i = 2, 8 do list[#list + 1] = i; on[i] = true end
    end
    return list, on
end

function T.ToggleCol(cfg, idx)
    local list, on = T.ActiveCols(cfg)
    if on[idx] then
        if #list <= 2 then return end
        local parts = {}
        for k = 2, #list do
            if list[k] ~= idx then parts[#parts + 1] = tostring(list[k]) end
        end
        return table.concat(parts, ",")
    end
    local parts = {}
    for k = 2, #list do parts[#parts + 1] = tostring(list[k]) end
    parts[#parts + 1] = tostring(idx)
    return table.concat(parts, ",")
end

function T.MoveCol(cfg, idx, dir)
    local list, on = T.ActiveCols(cfg)
    if not on[idx] then return end
    local pos
    for k = 2, #list do
        if list[k] == idx then pos = k; break end
    end
    if not pos then return end
    local target = pos + (dir or -1)
    if target < 2 or target > #list then return end
    list[pos], list[target] = list[target], list[pos]
    local parts = {}
    for k = 2, #list do parts[#parts + 1] = tostring(list[k]) end
    return table.concat(parts, ",")
end

function T.MajorCDList(label, cache)
    local cached = cache[label]
    if cached ~= nil then return cached end
    local found = false
    for part in string.gmatch(label, "[^,]+") do
        local name = part:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+x%d+$", "")
        if (ns.Locale and ns.Locale.IsMajorCD(nil, name)) or MAJOR_CD_NAMES[name:lower()] then
            if not found then found = {} end
            found[#found + 1] = name
        end
    end
    cache[label] = found
    return found
end

local function BinAmt(a, isRaw)
    local v = a[isRaw and 1 or 2]
    if v ~= nil then return v end
    if isRaw then return a.raw or a.effective or 0 end
    return a.effective or a.raw or 0
end

local function BinSpellVal(a, sid, isRaw)
    local eff = (a.sp and a.sp[sid]) or 0
    if not isRaw then return eff end
    if a.spO and a.spO[sid] then return eff + a.spO[sid] end
    if a.spR and a.spR[sid] then return max(eff, a.spR[sid]) end
    return eff
end

local function AddBinSpells(f, i, a, names, selected, m)
    local isRaw = f.raw
    local spMap, spO, spR = a.sp, a.spO, a.spR
    local binSum, added = 0, false
    local function handle(sid)
        local val = BinSpellVal(a, sid, isRaw)
        if not names[3][sid] then
            local sp = m.spells and m.spells[sid]
            names[3][sid] = (sp and sp.name) or ("Spell #" .. tostring(sid))
        end
        if not selected[3] or selected[3] == sid then
            binSum = binSum + val
            T.AddSeries(f, i, sid, val)
            added = true
        end
    end
    if spMap then
        for sid in pairs(spMap) do handle(sid) end
    end
    if isRaw then
        if spO then
            for sid in pairs(spO) do
                if not (spMap and spMap[sid]) then handle(sid) end
            end
        end
        if spR then
            for sid in pairs(spR) do
                if not (spMap and spMap[sid]) and not (spO and spO[sid]) then handle(sid) end
            end
        end
    end
    return binSum, added
end

function T.CapListText(text, maxItems, maxChars)
    if not text or text == "" then return text end
    maxItems, maxChars = maxItems or 16, maxChars or 280
    local items = {}
    for item in string.gmatch(text, "[^,]+") do
        items[#items + 1] = item:gsub("^%s+", ""):gsub("%s+$", "")
    end
    local total = #items
    if total <= maxItems and #text <= maxChars then return text end
    local kept, len = {}, 0
    for i = 1, min(total, maxItems) do
        local s = items[i]
        local addLen = (i > 1 and 2 or 0) + #s
        if i > 1 and len + addLen > maxChars then break end
        kept[i] = s
        len = len + addLen
    end
    local rem = total - #kept
    if rem > 0 then
        return table.concat(kept, ", ") .. fmt(", +%d more", rem)
    end
    return table.concat(kept, ", ")
end

function T.SpanOverlap(spans, winA, winB)
    if not spans or winB <= winA then return 0, 0 end
    local total, windows = 0, 0
    for i = 1, #spans - 1, 2 do
        local s, e = spans[i], spans[i + 1]
        if s and e and e > s and s < winB and e > winA then
            local cs = s > winA and s or winA
            local ce = e < winB and e or winB
            if ce > cs then
                total = total + (ce - cs)
                windows = windows + 1
            end
        end
    end
    return total, windows
end

function T.AuraName(m, part, kind, id, namesMap)
    if namesMap and namesMap[id] then return namesMap[id] end
    if kind == "buff" then
        if m and m.buffNames and m.buffNames[id] then return m.buffNames[id] end
    else
        if m and m.debuffNames and m.debuffNames[id] then return m.debuffNames[id] end
        local d = part and part.debuffs and part.debuffs[id]
        if type(d) == "table" and d.name then return d.name end
    end
    local sp = m and m.spells and m.spells[id]
    if sp and sp.name then return sp.name end
    if type(id) == "number" and GetSpellInfo then
        local name = GetSpellInfo(id)
        if name then return name end
    end
    return "Spell #" .. tostring(id)
end

function T.GetAuraSpans(f, kind)
    local rec, part = f and f.rec, f and f.part
    if not rec or not part then return nil, nil end
    local m = rec.meter
    local names
    if Meter.AuraSpans then
        local spans, mapNames = Meter.AuraSpans(rec, part, kind)
        names = mapNames
        if spans and next(spans) ~= nil then
            if not names and m then
                names = kind == "buff" and m.buffNames or m.debuffNames
            end
            return spans, names
        end
    end
    local spans = kind == "buff" and part.buffSpans or part.debuffSpans
    if not names and m then
        names = kind == "buff" and m.buffNames or m.debuffNames
    end
    if spans and next(spans) ~= nil then return spans, names end
    return nil, names
end

function T.ActiveAurasAt(f, kind, at)
    local spansMap, namesMap = T.GetAuraSpans(f, kind)
    if not spansMap then return nil end
    local m, part = f.rec and f.rec.meter, f.part
    local list, seen = {}, {}
    for id, spans in pairs(spansMap) do
        if type(spans) == "table" then
            for i = 1, #spans - 1, 2 do
                local s, e = spans[i], spans[i + 1]
                if s and e and s <= at + 0.02 and e > at then
                    local name = T.AuraName(m, part, kind, id, namesMap)
                    if not seen[name] then
                        seen[name] = true
                        list[#list + 1] = name
                    end
                    break
                end
            end
        end
    end
    table.sort(list)
    return list
end

function T.AuraPinColor(f, kind, id)
    local pins = f and f.pinnedAuras
    if not pins then return nil end
    for i = 1, #pins do
        local pin = pins[i]
        if pin.kind == kind and pin.id == id then
            return T.AURA_BAND_COLORS[pin.colorIdx], i
        end
    end
    return nil
end

function T.TogglePinAura(f, kind, id)
    local pins = f.pinnedAuras
    if not pins then
        pins = {}
        f.pinnedAuras = pins
    end
    for i = 1, #pins do
        if pins[i].kind == kind and pins[i].id == id then
            table.remove(pins, i)
            if #pins == 0 then f.pinnedAuras = nil end
            return false
        end
    end
    local used = {}
    for i = 1, #pins do used[pins[i].colorIdx] = true end
    local colorIdx
    if #pins >= #T.AURA_BAND_COLORS then
        colorIdx = pins[1].colorIdx
        table.remove(pins, 1)
    else
        for i = 1, #T.AURA_BAND_COLORS do
            if not used[i] then colorIdx = i; break end
        end
    end
    pins[#pins + 1] = {kind = kind, id = id, colorIdx = colorIdx or 1}
    return true
end

function T.SortAuraRows(f)
    if not f.auraRows then return end
    local sortCol = f.auraSort or 2
    local asc = f.auraAsc and true or false
    table.sort(f.auraRows, function(a, b)
        if sortCol == 1 then
            if a.name ~= b.name then
                if asc then return a.name < b.name end
                return a.name > b.name
            end
            if a.uptimePct ~= b.uptimePct then return a.uptimePct > b.uptimePct end
        elseif sortCol == 3 then
            local aw, bw = a.windows or 0, b.windows or 0
            if aw ~= bw then
                if asc then return aw < bw end
                return aw > bw
            end
            if a.uptimePct ~= b.uptimePct then return a.uptimePct > b.uptimePct end
        else
            if a.uptimePct ~= b.uptimePct then
                if asc then return a.uptimePct < b.uptimePct end
                return a.uptimePct > b.uptimePct
            end
            if a.fullPct ~= b.fullPct then
                if asc then return a.fullPct < b.fullPct end
                return a.fullPct > b.fullPct
            end
        end
        if a.name ~= b.name then return a.name < b.name end
        return tostring(a.id) < tostring(b.id)
    end)
end

function T.BuildAuraRows(f, kind)
    local rows = {}
    local m, part = f.rec and f.rec.meter, f.part
    if not part then
        f.auraRows, f.auraKind, f.auraHasSpans = rows, kind, false
        return rows
    end
    local fullA = f.start or 0
    local fullB = fullA + (f.duration or 0)
    local fullDur = max(0.01, f.duration or 0)
    local winA = fullA + (f.left or 0)
    local winB = fullA + (f.right or f.duration or 0)
    local winDur = max(0.01, winB - winA)
    local spansMap, namesMap = T.GetAuraSpans(f, kind)
    f.auraHasSpans = spansMap ~= nil
    if spansMap then
        for id, spans in pairs(spansMap) do
            if type(spans) == "table" and #spans >= 2 then
                local fullSec, fullWin = T.SpanOverlap(spans, fullA, fullB)
                if fullSec > 0 or #spans >= 2 then
                    local activeSec, visWin = T.SpanOverlap(spans, winA, winB)
                    rows[#rows + 1] = {
                        id = id, kind = kind,
                        name = T.AuraName(m, part, kind, id, namesMap),
                        spans = spans,
                        activeSec = activeSec,
                        uptimePct = min(100, activeSec * 100 / winDur),
                        fullSec = fullSec,
                        fullPct = min(100, fullSec * 100 / fullDur),
                        windows = visWin,
                        fullWindows = fullWin,
                        legacy = false,
                    }
                end
            end
        end
    elseif kind == "buff" and part.buffs then
        for id, secs in pairs(part.buffs) do
            if type(secs) == "number" and secs > 0 then
                local fullPct = min(100, secs * 100 / fullDur)
                rows[#rows + 1] = {
                    id = id, kind = kind,
                    name = T.AuraName(m, part, kind, id, namesMap),
                    spans = nil,
                    activeSec = secs, uptimePct = fullPct,
                    fullSec = secs, fullPct = fullPct,
                    windows = nil, fullWindows = nil,
                    legacy = true,
                }
            end
        end
    elseif kind == "debuff" and part.debuffs then
        for id, entry in pairs(part.debuffs) do
            local secs = type(entry) == "table" and (entry.secs or 0) or (type(entry) == "number" and entry or 0)
            local apps = type(entry) == "table" and entry.apps or nil
            if secs > 0 or (apps and apps > 0) then
                local fullPct = min(100, secs * 100 / fullDur)
                rows[#rows + 1] = {
                    id = id, kind = kind,
                    name = T.AuraName(m, part, kind, id, namesMap),
                    spans = nil,
                    activeSec = secs, uptimePct = fullPct,
                    fullSec = secs, fullPct = fullPct,
                    windows = apps, fullWindows = apps,
                    legacy = true,
                }
            end
        end
    end
    f.auraRows, f.auraKind = rows, kind
    T.SortAuraRows(f)
    return rows
end

function T.CoalesceBars(spans, winA, winB, trackW, maxBars)
    local raw = {}
    if not spans or winB <= winA then return raw end
    local winSpan = max(0.001, winB - winA)
    for i = 1, #spans - 1, 2 do
        local s, e = spans[i], spans[i + 1]
        if s and e and e > s and s < winB and e > winA then
            local cs = s > winA and s or winA
            local ce = e < winB and e or winB
            local px1 = (cs - winA) * trackW / winSpan
            local px2 = max(px1 + 2, (ce - winA) * trackW / winSpan)
            if px2 > trackW then
                px2 = trackW
                if px1 > px2 - 2 then px1 = max(0, px2 - 2) end
            end
            raw[#raw + 1] = {px1, px2}
        end
    end
    if #raw <= 1 then return raw end
    table.sort(raw, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] < b[2]
    end)
    local out = {raw[1]}
    for i = 2, #raw do
        local cur = out[#out]
        local nxt = raw[i]
        if nxt[1] <= cur[2] + 1 then
            if nxt[2] > cur[2] then cur[2] = nxt[2] end
        else
            out[#out + 1] = nxt
        end
    end
    while #out > maxBars do
        local bestIdx, bestGap = 1, out[2][1] - out[1][2]
        for i = 2, #out - 1 do
            local gap = out[i + 1][1] - out[i][2]
            if gap < bestGap then bestIdx, bestGap = i, gap end
        end
        if out[bestIdx + 1][2] > out[bestIdx][2] then
            out[bestIdx][2] = out[bestIdx + 1][2]
        end
        table.remove(out, bestIdx + 1)
    end
    return out
end

function T.MajorCDWindows(f)
    local m, number = f.rec and f.rec.meter, f.part and f.part.number
    local spansMap, namesMap = T.GetAuraSpans(f, "buff")
    if spansMap then
        local windows = {}
        for id, spans in pairs(spansMap) do
            local name = T.AuraName(m, f.part, "buff", id, namesMap)
            if ((ns.Locale and ns.Locale.IsMajorCD(id, name)) or (name and MAJOR_CD_NAMES[name:lower()])) and type(spans) == "table" then
                for i = 1, #spans - 1, 2 do
                    local s, e = spans[i], spans[i + 1]
                    if s and e and e > s then
                        windows[#windows + 1] = {name = name, startT = s, endT = max(e, s + .5)}
                    end
                end
            end
        end
        table.sort(windows, function(a, b)
            if a.startT ~= b.startT then return a.startT < b.startT end
            return a.name < b.name
        end)
        local merged, lastByName = {}, {}
        for i = 1, #windows do
            local w = windows[i]
            local prev = lastByName[w.name]
            if prev and w.startT <= prev.endT + 0.25 then
                if w.endT > prev.endT then prev.endT = w.endT end
            else
                merged[#merged + 1] = w
                lastByName[w.name] = w
            end
        end
        f.majorCDs = #merged > 0 and merged or nil
        return
    end
    local trace = m and m.trace
    local effects = trace and trace.effects
    if not trace or not effects or not number then f.majorCDs = nil; return end
    if f.cdEffectsRef ~= effects then
        f.cdEffectsRef, f.cdParseCache = effects, {}
    end
    local cache, windows, open, activeSet = f.cdParseCache, {}, {}, {}
    local hasActive = false
    local start, tn = f.start or 0, #trace
    for j = 0, tn - 1 do
        local e = trace[(trace.first - 1 + j) % tn + 1]
        if e.pull > number then break end
        if e.pull == number and e.effects ~= 0 and (e.source == m.player or e.effects ~= nil) then
            local label = e.effects and effects[e.effects]
            local cds = label and T.MajorCDList(label, cache)
            if hasActive then
                for k in pairs(activeSet) do activeSet[k] = nil end
                hasActive = false
            end
            if cds then
                for _, name in ipairs(cds) do
                    activeSet[name] = true
                    hasActive = true
                    local w = open[name]
                    if not w then
                        w = {name = name, startT = start + e.t, lastT = start + e.t}
                        open[name] = w
                        windows[#windows + 1] = w
                    elseif (start + e.t) - w.lastT > 6 then
                        w.endT = max(w.lastT, w.startT + .5)
                        w = {name = name, startT = start + e.t, lastT = start + e.t}
                        open[name] = w
                        windows[#windows + 1] = w
                    else
                        w.lastT = start + e.t
                    end
                end
            end
            for name, w in pairs(open) do
                if not activeSet[name] then
                    w.endT = max(w.lastT, w.startT + .5)
                    open[name] = nil
                end
            end
        end
    end
    for _, w in pairs(open) do
        w.endT = max(w.lastT, w.startT + .5)
    end
    f.majorCDs = #windows > 0 and windows or nil
end

function T.Clock(t, precise)
    if precise then
        local ms = floor(t * 1000 + .5)
        return fmt("%d:%02d.%03d", floor(ms / 60000), floor(ms / 1000) % 60, ms % 1000)
    end
    local cs = floor(t * 100 + .5)
    return fmt("%d:%02d", floor(cs / 6000), floor(cs / 100) % 60)
        .. (cs % 100 > 0 and fmt(".%02d", cs % 100) or "")
end

function T.Bounds(rec, part)
    local start = part.timelineStart or part.bossStart or part.startT
    return start, part.timelineEnd or part.bossEnd or max(start, part.startT + Meter.Seconds(rec, part))
end

function T.PullName(p, rec)
    local prefix = "Pull " .. p.number .. " · "
    if rec then
        local start, stop = T.Bounds(rec, p)
        prefix = prefix .. Meter.DurationLabel(stop-start) .. " · "
    end
    return prefix .. p.name
end

function T.HasTimeline(rec, p)
    -- Older timelines also contain trash, hazards and late ticks.
    if not rec or not rec.meter or not p then return false end
    local tl = rec.meter.timeline
    return p.timelineStart or p.bossStart or (tl and tl.startT and p.parts and p.parts[p.name] and ns.Bosses.MeterBoss(rec, p.name))
end

function T.MissLabel(miss)
    if not miss then return nil end
    local u = tostring(miss):upper()
    return T.MISS_LABELS[u] or (u:sub(1, 1) .. u:sub(2):lower())
end

function T.IsAvoidedHit(e)
    return e and (e.miss ~= nil or (e.blocked or 0) > 0 or (e.resisted or 0) > 0)
end

function T.AvoidRec(avoid, id)
    if id == nil then return nil end
    local r = avoid.bySpell[id]
    if not r then
        r = {total = 0, parry = 0, dodge = 0, miss = 0, block = 0, resist = 0, immune = 0, other = 0, partialBlock = 0, partialResist = 0}
        avoid.bySpell[id] = r
    end
    return r
end

function T.TrackAvoid(avoid, e)
    if e.miss then
        local u = tostring(e.miss):upper()
        local k = T.MISS_KEYS[u] or "other"
        avoid.total = avoid.total + 1
        avoid.byType[u] = (avoid.byType[u] or 0) + 1
        local r = T.AvoidRec(avoid, e.id)
        if r then
            r.total = r.total + 1
            r[k] = r[k] + 1
        end
    else
        local blk = (e.blocked or 0) > 0
        local res = (e.resisted or 0) > 0
        if blk then avoid.partialBlock = avoid.partialBlock + 1 end
        if res then avoid.partialResist = avoid.partialResist + 1 end
        if (e.absorbed or 0) > 0 then avoid.partialAbsorb = avoid.partialAbsorb + 1 end
        if blk or res then
            local r = T.AvoidRec(avoid, e.id)
            if r then
                if blk then r.partialBlock = r.partialBlock + 1 end
                if res then r.partialResist = r.partialResist + 1 end
            end
        end
    end
end

function T.AvoidSummary(avoid, limit)
    if not avoid then return nil end
    local counts = {}
    for miss, n in pairs(avoid.byType) do
        counts[#counts + 1] = {n = n, label = T.MissLabel(miss)}
    end
    table.sort(counts, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.label < b.label
    end)
    if avoid.partialBlock > 0 then counts[#counts + 1] = {n = avoid.partialBlock, label = "Blk"} end
    if avoid.partialResist > 0 then counts[#counts + 1] = {n = avoid.partialResist, label = "Res"} end
    if #counts == 0 then return nil end
    local parts, cap = {}, limit or 3
    for i = 1, min(#counts, cap) do
        parts[#parts + 1] = counts[i].n .. " " .. counts[i].label
    end
    return table.concat(parts, " · ")
end

function T.AvoidSpellLine(r)
    if not r then return nil end
    local parts = {}
    for _, spec in ipairs(T.AVOID_ORDER) do
        local n = r[spec[1]]
        if n and n > 0 then parts[#parts + 1] = n .. " " .. spec[2] end
    end
    if r.partialBlock > 0 then parts[#parts + 1] = r.partialBlock .. " Partial Block" end
    if r.partialResist > 0 then parts[#parts + 1] = r.partialResist .. " Partial Resist" end
    if #parts == 0 then return nil end
    return table.concat(parts, " · ")
end

function T.LogCount(f)
    return f.avoidOnly and (f.avoidIndices and #f.avoidIndices or 0) or (f.logEntries and #f.logEntries or 0)
end

function T.LogIdxAt(f, pos)
    if not pos or pos < 1 then return nil end
    if f.avoidOnly then
        return f.avoidIndices and f.avoidIndices[pos]
    end
    return f.logEntries and pos <= #f.logEntries and pos or nil
end

function T.LogPosOf(f, logIdx)
    if not logIdx then return nil end
    if f.avoidOnly then
        return f.avoidLookup and f.avoidLookup[logIdx]
    end
    return logIdx
end

function T.ClassLabel(tok)
    if type(tok) ~= "string" or tok == "" then return nil end
    return tok:sub(1, 1):upper() .. tok:sub(2):lower()
end

function T.PlayerClass(m, key)
    local src = m and m.sources and key and m.sources[key]
    return src and src.classToken or nil
end

function T.SpellCastsCount(part, actorKey, spellId)
    if not part or not part.casts or not spellId then return 0 end
    if actorKey then
        if Meter.SpellCasts then return Meter.SpellCasts(part, actorKey, spellId) end
        local map = part.casts[actorKey]
        return map and map[spellId] or 0
    end
    local total = 0
    for akey, map in pairs(part.casts) do
        if Meter.SpellCasts then
            total = total + Meter.SpellCasts(part, akey, spellId)
        elseif type(map) == "table" then
            total = total + (map[spellId] or 0)
        end
    end
    return total
end

function T.ActorCastsCount(part, actorKey)
    if not part or not part.casts or not actorKey then return 0 end
    local map = part.casts[actorKey]
    if type(map) ~= "table" then return 0 end
    local total = 0
    for _, n in pairs(map) do total = total + (n or 0) end
    return total
end

function T.SamePullMates(rec, part, tab)
    local out = {}
    if not rec or not rec.meter or not part or not part.grouped then return out end
    local m = rec.meter
    local mField
    if tab == 2 then mField = "takenBy"
    elseif tab == 3 then mField = "healing"
    elseif tab == 4 then mField = "receivedBy"
    elseif tab == 5 then return out end
    local rows = Meter.Rows and Meter.Rows(m, part, nil, false, "effective", nil, mField)
    if not rows or #rows == 0 then return out end
    local myClass = T.PlayerClass(m, m.player) or (rec.build and rec.build.classToken)
    for _, row in ipairs(rows) do
        local key = row.key
        local src = m.sources and key and m.sources[key]
        local isEnemy = type(key) == "string" and key:sub(1, 5) == "from:"
        if key and key ~= m.player and not isEnemy and (not src or not src.owner) then
            local cls = src and src.classToken or nil
            local sameClass = (myClass and cls and cls == myClass) and true or false
            local clsLbl = T.ClassLabel(cls)
            local name = row.name or (src and src.name) or tostring(key)
            out[#out + 1] = {
                kind = "mate",
                sameClass = sameClass,
                total = row.effective or 0,
                name = name,
                label = clsLbl and fmt("Same pull · %s (%s)", name, clsLbl) or fmt("Same pull · %s", name),
                value = {kind = "mate", rec = rec, part = part, key = key, name = name, classToken = cls},
            }
        end
    end
    table.sort(out, function(a, b)
        if a.sameClass ~= b.sameClass then return a.sameClass end
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    return out
end

function T.SimilarRuns(rec, part, tab)
    local out = {}
    if not rec or not part then return out end
    local mates = T.SamePullMates(rec, part, tab)
    local sessions = ns.AutoCombatLog and ns.AutoCombatLog.GetSessions and ns.AutoCombatLog.GetSessions()
    if not sessions then return mates end
    local curName = part.name
    local curTier = part.tier or (rec.build and rec.build.torment) or 0
    local curZone = rec.zone
    local curTrial = rec.kind == "trial" and rec.trial
    for si = #sessions, 1, -1 do
        local s = sessions[si]
        local pulls = s and s.meter and s.meter.pulls
        if pulls then
            for pi = #pulls, 1, -1 do
                local p = pulls[pi]
                if not (s == rec and p == part) and T.HasTimeline(s, p) then
                    local pTier = p.tier or (s.build and s.build.torment) or 0
                    local rank
                    if curName and p.name == curName and pTier == curTier then
                        rank = 1
                    elseif curName and p.name == curName then
                        rank = 2
                    elseif curTrial and s.kind == "trial" and s.trial == curTrial then
                        rank = 3
                    elseif curZone and s.zone == curZone then
                        rank = 4
                    end
                    if rank then
                        local start, stop = T.Bounds(s, p)
                        local dur = Meter.DurationLabel(max(0, stop - start))
                        local tierTxt = pTier > 0 and ("T" .. pTier .. " · ") or ""
                        out[#out + 1] = {
                            rank = rank,
                            sid = s.id or 0,
                            pnum = p.number or 0,
                            label = fmt("#%d · %s%s (%s)", s.id or 0, tierTxt, p.name or "Unknown", dur),
                            value = {rec = s, part = p},
                        }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.sid ~= b.sid then return a.sid > b.sid end
        return a.pnum > b.pnum
    end)
    if #out > 15 then
        for i = #out, 16, -1 do out[i] = nil end
    end
    if #mates > 0 then
        local merged = {}
        for _, item in ipairs(mates) do merged[#merged + 1] = item end
        for _, item in ipairs(out) do merged[#merged + 1] = item end
        return merged
    end
    return out
end

function T.BuildMateCompare(f, cmp)
    local m, p = f.rec and f.rec.meter, f.part
    if not m or not p then return end
    local mateKey = cmp.key
    local field = channels[f.tab]
    if field == "resources" then
        f.cmpMate, f.cmpSpells, f.cmpSum = cmp, {}, nil
        f.cmpTotal, f.cmpDur, f.cmpDps = 0, f.duration, 0
        f.cmpMelee, f.cmpMeleePct = nil, nil
        return
    end
    local metric = f.raw and "raw" or "effective"
    local spellFilter = f.filters and f.filters[3]
    local sum, total, spells = {}, 0, {}
    local foundTrace = false
    local trace = m.trace
    if trace and p.hasTrace then
        local tn = #trace
        for j = 0, tn - 1 do
            local e = trace[(trace.first - 1 + j) % tn + 1]
            if e.pull > p.number then break end
            if e.pull == p.number and e.field == field then
                local src = m.sources and e.source and m.sources[e.source]
                local owner = src and src.owner
                if e.source == mateKey or owner == mateKey then
                    foundTrace = true
                    if not e.miss and (not spellFilter or e.id == spellFilter) then
                        local v = e[metric] or 0
                        local i = T.Bucket(f, e.t)
                        if i then
                            sum[i] = (sum[i] or 0) + v
                            total = total + v
                            local sp = spells[e.id]
                            if not sp then
                                sp = {total = 0, hits = 0, crits = 0}
                                spells[e.id] = sp
                            end
                            sp.total = sp.total + v
                            sp.hits = sp.hits + 1
                            if e.crit or e.c then sp.crits = sp.crits + 1 end
                        end
                    end
                end
            end
        end
    end
    if not foundTrace and Meter.Rows then
        local mField
        if field ~= "damage" then mField = field end
        local rows = Meter.Rows(m, p, mateKey, false, metric, nil, mField)
        for _, row in ipairs(rows or {}) do
            local v = row[metric] or 0
            if not spellFilter or row.id == spellFilter then
                total = total + v
            end
            spells[row.id] = {total = v, hits = row.hits or 0, crits = row.crits or 0}
        end
    end
    local denom = foundTrace and max(0, f.right - f.left) or (f.duration or 0)
    f.cmpMate = cmp
    f.cmpSpells = spells
    f.cmpSum = foundTrace and sum or nil
    f.cmpTotal = total
    f.cmpDur = f.duration
    f.cmpDps = denom > 0 and (total / denom) or 0
    f.cmpMelee, f.cmpMeleePct = nil, nil
end

function T.BuildCompare(f)
    local cmp = f.cmp
    f.cmpMate, f.cmpSpells = nil, nil
    if not cmp or not cmp.rec or not cmp.part or not cmp.rec.meter then
        f.cmpSum, f.cmpTotal, f.cmpDur, f.cmpDps, f.cmpMelee, f.cmpMeleePct = nil, nil, nil, nil, nil, nil
        return
    end
    if cmp.kind == "mate" then
        T.BuildMateCompare(f, cmp)
        return
    end
    local s, p = cmp.rec, cmp.part
    local m = s.meter
    local cStart, cStop = T.Bounds(s, p)
    local cDur = max(0, cStop - cStart)
    local field = channels[f.tab]
    local metric = f.raw and "raw" or "effective"
    local spellFilter = f.filters and f.filters[3]
    local sum, total = {}, 0
    local foundTrace = false
    local trace = m.trace
    if trace and p.hasTrace then
        local tn = #trace
        for j = 0, tn - 1 do
            local e = trace[(trace.first - 1 + j) % tn + 1]
            if e.pull > p.number then break end
            if e.pull == p.number and e.field == field then
                foundTrace = true
                if not e.miss and (not spellFilter or e.id == spellFilter) then
                    local i = T.Bucket(f, e.t)
                    if i then
                        local v = e[metric] or 0
                        sum[i] = (sum[i] or 0) + v
                        total = total + v
                    end
                end
            end
        end
    end
    if not foundTrace and m.timeline then
        local bins = m.timeline
        local shift = bins.startT and cStart - bins.startT or 0
        for _, bin in ipairs(bins) do
            local a = bin.pull == p.number and bin[field]
            if a then
                local v
                if spellFilter then
                    if a.sp or a.spO or a.spR then
                        v = BinSpellVal(a, spellFilter, f.raw)
                    else
                        v = 0
                    end
                else
                    v = BinAmt(a, f.raw)
                end
                if v > 0 then
                    local i = T.Bucket(f, max(0, bin.slot * bins.step - shift))
                    if i then
                        sum[i] = (sum[i] or 0) + v
                        total = total + v
                    end
                end
            end
        end
    end
    local cMelee, cMeleePct
    if p.meleeEnd and cDur > 0 then
        cMelee = Meter.MeleeTime(p, cStart, cStop)
        cMeleePct = cMelee and (cMelee * 100 / cDur) or nil
    elseif m.timeline and cDur > 0 then
        local segs = {}
        for _, bin in ipairs(m.timeline) do
            if bin.pull == p.number and bin.meleeStart and bin.meleeEnd and bin.meleeEnd > bin.meleeStart then
                segs[#segs + 1] = {bin.meleeStart, bin.meleeEnd}
            end
        end
        local acc = 0
        if #segs > 0 then
            table.sort(segs, function(a, b) return a[1] < b[1] end)
            local curS, curE = segs[1][1], segs[1][2]
            for i = 2, #segs do
                local s0, e0 = segs[i][1], segs[i][2]
                if s0 <= curE then
                    if e0 > curE then curE = e0 end
                else
                    acc = acc + (curE - curS)
                    curS, curE = s0, e0
                end
            end
            acc = acc + (curE - curS)
        end
        if acc > 0 then
            cMelee = min(cDur, acc)
            cMeleePct = cMelee * 100 / cDur
        end
    end
    local cmpSpan = max(0, min(f.right, cDur) - f.left)
    f.cmpSum = sum
    f.cmpTotal = total
    f.cmpDur = cDur
    f.cmpDps = cmpSpan > 0 and (total / cmpSpan) or 0
    f.cmpMelee = cMelee
    f.cmpMeleePct = cMeleePct
end

function T.SourceLabel(m, key)
    local src = m.sources[key]
    if not src then return "Unknown" end
    local owner = src.owner and m.sources[src.owner]
    return owner and (src.name .. " / " .. owner.name) or src.name
end

function T.Place(obj, parent, x, y, w, h)
    obj:ClearAllPoints()
    obj:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    obj:SetWidth(w); obj:SetHeight(h)
end

function T.Paint(label, text, color)
    label:SetText(text)
    label:SetTextColor(unpack(color))
end

function T.TipAnchor(owner)
    local cx = owner and owner.GetCenter and owner:GetCenter()
    local half = (UIParent and UIParent.GetWidth and UIParent:GetWidth() or 1024) / 2
    if cx and cx < half then return "ANCHOR_RIGHT" end
    return "ANCHOR_LEFT"
end

function T.Bucket(f, at)
    -- Include the exact encounter end, but never count a zoom boundary twice.
    if at < f.left - EPS or at > f.right + EPS or (at >= f.right - EPS and f.right < f.duration) then return end
    return min(f.count, floor((at - f.left + EPS) / f.step) + 1)
end

function T.AddSeries(f, index, id, amount, hit)
    local s = f.byID[id]
    if not s then
        s = {id = id, total = 0, hits = 0, crits = 0, strongest = {}}
        f.byID[id], f.series[#f.series + 1] = s, s
    end
    s[index], s.total = (s[index] or 0) + amount, s.total + amount
    s.hits = s.hits + 1
    if hit then
        if hit.crit then s.crits = s.crits + 1 end
        f.logEntries[#f.logEntries + 1] = hit
    end
    f.sum[index] = (f.sum[index] or 0) + amount
end

function T.AddSignal(t, e)
    local s = t[e.id] or {}
    s[e.signal] = (s[e.signal] or 0) + 1
    t[e.id] = s
end

function T.Procs(s)
    if s.casts then return s.casts .. (s.casts == 1 and " cast" or " casts") end
    if s.auras then return s.auras .. (s.auras == 1 and " application" or " applications") end
    return "~" .. s.direct .. (s.direct == 1 and " activation" or " activations")
end

function T.Ranked(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return tostring(a.id) < tostring(b.id)
end

-- Old traces stored a name, not a unit. Only numbered hits can be split safely.
function T.TargetLabels(part)
    local names, seen = {}, {}
    for _, group in pairs(part.parts) do
        for index, v in pairs(group.victims or {}) do
            local other = seen[v.name]
            if other then
                names[other] = "#" .. other .. "  " .. v.name
                names[index] = "#" .. index .. "  " .. v.name
            else
                seen[v.name], names[index] = index, v.name
            end
        end
    end
    return names
end

function T.Collect(f)
    local m, number = f.rec.meter, f.part.number
    local trace, field = m.trace, channels[f.tab]
    f.series, f.byID, f.hits, f.procs, f.signals, f.totals, f.logEntries = {}, {}, {}, {}, {}, {}, {}
    f.avoid = {total = 0, byType = {}, partialBlock = 0, partialResist = 0, partialAbsorb = 0, bySpell = {}}
    f.avoidIndices, f.avoidLookup, f.hitCount = {}, {}, 0
    local selected, names, spells = f.filters, {{}, {}, {}}, {}
    local targets = field == "damage" and T.TargetLabels(f.part)
    f.names, f.sum, f.exact, f.byName, f.firstHit, f.fullBackfill, f.hasBinSpells = names, {}, false, false, nil, false, false
    if trace then
        local metric = f.raw and "raw" or "effective"
        for j = 0, #trace - 1 do
            local e = trace[(trace.first - 1 + j) % #trace + 1]
            if e.pull > number then break end
            if e.pull == number then
                if e.field ~= "proc" then
                    f.exact = true
                    f.firstHit = f.firstHit or e.t
                end
                -- Keep the whole pull in the pickers even in an empty zoom window.
                local target
                if e.field == "resources" then
                    target = (e.power ~= nil) and e.power or -1
                else
                    target = e.target or "Unknown"
                end
                if e.field == field then
                    if not names[1][e.source] then
                        names[1][e.source] = T.SourceLabel(m, e.source)
                    end
                    if not names[2][target] then
                        if field == "resources" then
                            local ptInfo = Meter.POWER_TYPES and Meter.POWER_TYPES[target]
                            names[2][target] = (ptInfo and ptInfo.name) or "Resource"
                        else
                            names[2][target] = targets and targets[target] or target
                            if targets and type(target) == "string" then f.byName = true end
                        end
                    end
                    if not names[3][e.id] then
                        local sp = m.spells[e.id]
                        local name = sp and sp.name or ("Spell #" .. tostring(e.id))
                        local other = spells[name]
                        if other then
                            names[3][other] = name .. " #" .. other
                            names[3][e.id] = name .. " #" .. e.id
                        else spells[name], names[3][e.id] = e.id, name end
                    end
                end
                local i = T.Bucket(f, e.t)
                if i then
                    if e.signal then
                        T.AddSignal(f.procs, e)
                        f.signals[i] = f.signals[i] or {}
                        T.AddSignal(f.signals[i], e)
                    end
                    if e.field ~= "proc" and (e.field ~= field or
                        (not selected[1] or selected[1] == e.source) and (not selected[2] or selected[2] == target)
                        and (not selected[3] or selected[3] == e.id)) then
                        if e.miss then
                            if e.field == field then
                                T.TrackAvoid(f.avoid, e)
                                f.logEntries[#f.logEntries + 1] = e
                            end
                        else
                            f.totals[e.field] = (f.totals[e.field] or 0) + e[metric]
                            if e.field == field then
                                f.hitCount = f.hitCount + 1
                                T.TrackAvoid(f.avoid, e)
                                T.AddSeries(f, i, e.id, e[metric], e)
                            end
                        end
                    end
                end
            end
        end
    end
    if not f.exact then
        -- A compact bin records per-spell sums (a.sp/a.spO) on newer runs, or legacy a.spR/peak-only on older runs.
        local keepSpell = f.filters and f.filters[3]
        f.filters = {}
        if keepSpell then f.filters[3] = keepSpell end
        selected = f.filters
        local bins = m.timeline
        local shift = bins.startT and f.start - bins.startT or 0
        for _, bin in ipairs(bins) do
            if bin.pull == number then
                local i = T.Bucket(f, max(0, bin.slot * bins.step - shift))
                if i then
                    for _, name in ipairs(channels) do
                        local a = bin[name]
                        if a then
                            local amount = BinAmt(a, f.raw)
                            local hasSp = a.sp or a.spO or a.spR
                            if name == field and hasSp then
                                f.hasBinSpells = true
                                local binSum = AddBinSpells(f, i, a, names, selected, m)
                                f.totals[name] = (f.totals[name] or 0) + binSum
                                if a[6] and (not selected[3] or a[4] == selected[3]) then
                                    f.hitCount = f.hitCount + 1
                                    f.logEntries[#f.logEntries + 1] = {bin = i, t = max(0, a[6] - shift), raw = a[3], id = a[4], source = a[5], crit = a[7]}
                                elseif binSum > 0 then
                                    f.hitCount = f.hitCount + 1
                                end
                            elseif name == field then
                                f.totals[name] = (f.totals[name] or 0) + amount
                                f.hitCount = f.hitCount + 1
                                local peakHit
                                if a[6] and (not selected[3] or a[4] == selected[3]) then
                                    peakHit = {bin = i, t = max(0, a[6] - shift), raw = a[3], id = a[4], source = a[5], crit = a[7]}
                                end
                                T.AddSeries(f, i, "all", amount, peakHit)
                            else
                                f.totals[name] = (f.totals[name] or 0) + amount
                            end
                        end
                    end
                end
            end
        end
    end
    local traceOverflow = f.exact and m.trace and m.trace.lost == number and f.firstHit and f.left < f.firstHit - EPS
    if traceOverflow and not selected[1] and not selected[2] and m.timeline and #m.timeline > 0 then
        local bins = m.timeline
        local shift = bins.startT and f.start - bins.startT or 0
        local addedBins = false
        for _, bin in ipairs(bins) do
            if bin.pull == number then
                local bt = max(0, bin.slot * bins.step - shift)
                if bt + bins.step <= f.firstHit + 0.05 then
                    local i = T.Bucket(f, bt)
                    if i then
                        for _, name in ipairs(channels) do
                            local a = bin[name]
                            if a then
                                local amount = BinAmt(a, f.raw)
                                local hasSp = a.sp or a.spO or a.spR
                                if name == field and hasSp then
                                    f.hasBinSpells = true
                                    local binSum, added = AddBinSpells(f, i, a, names, selected, m)
                                    if added then addedBins = true end
                                    f.totals[name] = (f.totals[name] or 0) + binSum
                                elseif not selected[3] then
                                    f.totals[name] = (f.totals[name] or 0) + amount
                                    if name == field then
                                        f.sum[i] = (f.sum[i] or 0) + amount
                                        addedBins = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        if addedBins then
            f.fullBackfill = true
            -- When unzoomed on a long pull where trace rolled off, match exact full-pull channel totals.
            if not f.span and not selected[3] and f.part then
                local metric = f.raw and "raw" or "effective"
                local p = f.part
                if (p[metric] or 0) > (f.totals.damage or 0) then f.totals.damage = p[metric] end
                if p.taken and (p.taken[metric] or 0) > (f.totals.taken or 0) then f.totals.taken = p.taken[metric] end
                if p.healing and (p.healing[metric] or 0) > (f.totals.healing or 0) then f.totals.healing = p.healing[metric] end
                if p.received and (p.received[metric] or 0) > (f.totals.received or 0) then f.totals.received = p.received[metric] end
                if p.resources then
                    local pr = 0
                    if p.resources.actors and m.player then
                        local pa = p.resources.actors[m.player]
                        pr = pa and pa.total or 0
                    else
                        pr = p.resources.total or 0
                    end
                    if pr > (f.totals.resources or 0) then f.totals.resources = pr end
                end
            end
        end
    end
    table.sort(f.series, T.Ranked)
    for i, s in ipairs(f.series) do
        s.rank, s.label = i, s.id == "all" and "All abilities" or names[3][s.id]
    end
    f.total = f.totals[field] or 0
    f.missing = f.exact and m.trace.lost == number and f.firstHit >= f.left - EPS
    f.partial = f.exact and (f.part.traceGap or f.missing)
    f.unrecorded = f.missing and f.right < f.firstHit - EPS and not f.fullBackfill
    -- Full-fight backfilled views cover the entire [left, right] span safely.
    if (f.fullBackfill or (not f.part.traceGap and (not f.missing or f.left >= f.firstHit - EPS))) and f.right > f.left then
        f.seconds = f.right - f.left
    else f.seconds = nil end

    -- Index the ordered hits once. Hover never rescans the fight.
    for n, e in ipairs(f.logEntries) do
        if T.IsAvoidedHit(e) then
            local pos = #f.avoidIndices + 1
            f.avoidIndices[pos] = n
            f.avoidLookup[n] = pos
        end
        local i = e.bin or T.Bucket(f, e.t)
        local bucket = f.hits[i]
        if not bucket then
            bucket = {first = n, best = n}
            f.hits[i] = bucket
        end
        bucket.last = n
        if (e.raw or 0) > (f.logEntries[bucket.best].raw or 0) then bucket.best = n end
        local ser = f.byID[f.exact and e.id or "all"]
        if ser then
            local bySpell = ser.strongest
            if not bySpell[i] or (e.raw or 0) > (f.logEntries[bySpell[i]].raw or 0) then bySpell[i] = n end
        end
    end
end

function T.FoldPullReport(f, rows, map)
    local m, p = f.rec and f.rec.meter, f.part
    if not m or not p or not Meter.Rows then return end
    local field = channels[f.tab]
    local metric = f.raw and "raw" or "effective"
    local sec = f.section
    if f.tab == 5 then
        local res = p.resources
        local pKey = m and m.player
        local act = res and type(res.actors) == "table" and pKey and res.actors[pKey]
        if not act or type(act.byPower) ~= "table" then return end
        local pTypes = Meter.POWER_TYPES
        local function emptyRow(key, name)
            return {
                key = key, name = name,
                total = 0, hits = 0, crits = 0, peak = 0, excess = 0,
                miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                min = nil, max = 0,
                nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
            }
        end
        local powerFilter = f.filters and f.filters[2]
        local spellFilter = f.filters and f.filters[3]
        if sec == 1 then
            local selfLabel = T.SourceLabel(m, pKey)
            for pt, pb in pairs(act.byPower) do
                if (not powerFilter or pt == powerFilter) and type(pb.spells) == "table" then
                    for sid, sp in pairs(pb.spells) do
                        local amt = sp.amt or 0
                        if amt > 0 and (not spellFilter or sid == spellFilter) then
                            local caster = sp.from or selfLabel
                            local r = map[caster]
                            if not r then
                                r = emptyRow(caster, caster)
                                map[caster], rows[#rows + 1] = r, r
                            end
                            r.total = r.total + amt
                            r.hits = r.hits + (sp.ticks or 0)
                            local mx = sp.max or 0
                            if mx > r.peak then r.peak, r.max = mx, mx end
                        end
                    end
                end
            end
        elseif sec == 2 then
            for pt, pb in pairs(act.byPower) do
                local amt = pb.total or 0
                if amt > 0 and (not powerFilter or pt == powerFilter) then
                    local info = pTypes and pTypes[pt]
                    local r = emptyRow(pt, (info and info.name) or ("Power " .. tostring(pt)))
                    r.total = amt
                    r.hits = pb.ticks or 0
                    r.peak = pb.max or 0
                    r.max = r.peak
                    map[pt], rows[#rows + 1] = r, r
                end
            end
        else
            for pt, pb in pairs(act.byPower) do
                if (not powerFilter or pt == powerFilter) and type(pb.spells) == "table" then
                    for sid, sp in pairs(pb.spells) do
                        local amt = sp.amt or 0
                        if amt > 0 and (not spellFilter or sid == spellFilter) then
                            local r = map[sid]
                            if not r then
                                local sm = m.spells and m.spells[sid]
                                local sname = (sm and sm.name) or (f.names and f.names[3] and f.names[3][sid])
                                    or (type(sid) == "number" and GetSpellInfo and GetSpellInfo(sid))
                                    or ("Spell #" .. tostring(sid))
                                r = emptyRow(sid, sname)
                                map[sid], rows[#rows + 1] = r, r
                            end
                            r.total = r.total + amt
                            r.hits = r.hits + (sp.ticks or 0)
                            local mx = sp.max or 0
                            if mx > r.peak then r.peak, r.max = mx, mx end
                        end
                    end
                end
            end
        end
        return
    end
    local mField
    if field ~= "damage" then mField = field end
    if sec == 1 then
        -- Sources from full pull summary, rolling up spell stats from actor.spells.
        local list = Meter.Rows(m, p, nil, false, metric, nil, mField)
        for _, act in ipairs(list or {}) do
            local key = act.key or act.name or "Unknown"
            local r = {
                key = key, name = act.name or T.SourceLabel(m, key),
                total = act[metric] or 0, hits = act.hits or 0, crits = act.crits or 0,
                peak = f.raw and (act.maxRaw or act.max or 0) or (act.maxEffective or act.max or 0),
                excess = max(0, (act.raw or 0) - (act.effective or 0)),
                miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                min = act.min, max = act.max or 0,
                nHits = act.nHits or 0, nSum = act.nSum or 0, nMin = act.nMin, nMax = act.nMax or 0,
                cHits = act.cHits or 0, cSum = act.cSum or 0, cMin = act.cMin, cMax = act.cMax or 0,
                glancing = act.glancing or 0, crushing = act.crushing or 0, capHits = act.capHits or 0,
                casts = 0, dpc = 0,
            }
            local spRows = Meter.Rows(m, p, key, false, metric, nil, mField)
            if spRows and #spRows > 0 then
                local hits, crits, peak, minV, maxV = 0, 0, 0, nil, 0
                local nHits, nSum, nMin, nMax = 0, 0, nil, 0
                local cHits, cSum, cMin, cMax = 0, 0, nil, 0
                local glancing, crushing, capHits = 0, 0, 0
                local miss, parry, dodge, block, resist = 0, 0, 0, 0, 0
                for _, sp in ipairs(spRows) do
                    hits = hits + (sp.hits or 0)
                    crits = crits + (sp.crits or 0)
                    local spPeak = f.raw and (sp.maxRaw or sp.max or 0) or (sp.maxEffective or sp.max or 0)
                    if spPeak > peak then peak = spPeak end
                    if sp.min then minV = minV and min(minV, sp.min) or sp.min end
                    if (sp.max or 0) > maxV then maxV = sp.max end
                    nHits = nHits + (sp.nHits or 0)
                    nSum = nSum + (sp.nSum or 0)
                    if sp.nMin then nMin = nMin and min(nMin, sp.nMin) or sp.nMin end
                    if (sp.nMax or 0) > nMax then nMax = sp.nMax end
                    cHits = cHits + (sp.cHits or 0)
                    cSum = cSum + (sp.cSum or 0)
                    if sp.cMin then cMin = cMin and min(cMin, sp.cMin) or sp.cMin end
                    if (sp.cMax or 0) > cMax then cMax = sp.cMax end
                    glancing = glancing + (sp.glancing or 0)
                    crushing = crushing + (sp.crushing or 0)
                    capHits = capHits + (sp.capHits or 0)
                    miss = miss + (sp.miss or 0)
                    parry = parry + (sp.parry or 0)
                    dodge = dodge + (sp.dodge or 0)
                    block = block + (sp.block or 0)
                    resist = resist + (sp.resist or 0)
                end
                r.hits, r.crits, r.peak, r.min, r.max = hits, crits, peak, minV, maxV
                r.nHits, r.nSum, r.nMin, r.nMax = nHits, nSum, nMin, nMax
                r.cHits, r.cSum, r.cMin, r.cMax = cHits, cSum, cMin, cMax
                r.glancing, r.crushing = glancing, crushing
                r.capHits = capHits > 0 and capHits or (act.capHits or 0)
                r.miss, r.parry, r.dodge, r.block, r.resist = miss, parry, dodge, block, resist
            end
            map[key], rows[#rows + 1] = r, r
        end
        return
    elseif sec == 2 then
        -- Targets must respect the active channel.
        if f.tab == 1 then
            if p.parts then
                for _, grp in pairs(p.parts) do
                    for _, v in pairs(grp.victims or {}) do
                        local key = v.index or v.name or "Unknown"
                        local amt = v[metric] or 0
                        if amt > 0 then
                            local r = map[key]
                            if not r then
                                r = {
                                    key = key, name = v.name or tostring(key),
                                    total = 0, hits = 0, crits = 0, peak = 0, excess = 0,
                                    miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                                    min = nil, max = 0,
                                    nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                                    cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                                    glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                                }
                                map[key], rows[#rows + 1] = r, r
                            end
                            r.total = r.total + amt
                            r.excess = r.excess + max(0, (v.raw or 0) - (v.effective or 0))
                        end
                    end
                end
            end
        elseif f.tab == 2 or f.tab == 4 then
            local ch = p[field]
            local amt = ch and ch[metric] or 0
            if amt > 0 then
                local key = m.player or "player"
                local r = {
                    key = key, name = T.SourceLabel(m, key),
                    total = amt, hits = 0, crits = 0, peak = 0,
                    excess = max(0, ((ch and ch.raw) or 0) - ((ch and ch.effective) or 0)),
                    miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                    min = nil, max = 0,
                    nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                    cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                    glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                }
                map[key], rows[#rows + 1] = r, r
            end
        elseif f.tab == 3 and p.receivedBy then
            local list = Meter.Rows(m, p, nil, false, metric, nil, "receivedBy")
            for _, act in ipairs(list or {}) do
                local amt = act[metric] or 0
                if amt > 0 then
                    local key = act.key or act.name or "Unknown"
                    local r = {
                        key = key, name = act.name or T.SourceLabel(m, key),
                        total = amt, hits = 0, crits = 0, peak = 0,
                        excess = max(0, (act.raw or 0) - (act.effective or 0)),
                        miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                        min = nil, max = 0,
                        nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                        cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                        glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                    }
                    map[key], rows[#rows + 1] = r, r
                end
            end
        end
        return
    end
    local spellFilter = f.filters and f.filters[3]
    local list = Meter.Rows(m, p, f.filters and f.filters[1] or true, true, metric, nil, mField)
    for _, sp in ipairs(list or {}) do
        local key = sp.id
        if not spellFilter or key == spellFilter then
            local r = map[key]
            if not r then
                local name = sp.name or (f.names and f.names[3] and f.names[3][key]) or ("Spell #" .. tostring(key))
                r = {
                    key = key, name = name,
                    total = 0, hits = 0, crits = 0, peak = 0, excess = 0,
                    miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                    min = nil, max = 0,
                    nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                    cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                    glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                }
                map[key], rows[#rows + 1] = r, r
            end
            r.total = sp[metric] or 0
            r.hits = sp.hits or 0
            r.crits = sp.crits or 0
            r.peak = f.raw and (sp.maxRaw or sp.max or 0) or (sp.maxEffective or sp.max or 0)
            r.excess = max(0, (sp.raw or 0) - (sp.effective or 0))
            r.min = sp.min
            r.max = sp.max or r.peak
            r.nHits = sp.nHits or 0
            r.nSum = sp.nSum or 0
            r.nMin = sp.nMin
            r.nMax = sp.nMax or 0
            r.cHits = sp.cHits or 0
            r.cSum = sp.cSum or 0
            r.cMin = sp.cMin
            r.cMax = sp.cMax or 0
            r.glancing = sp.glancing or 0
            r.crushing = sp.crushing or 0
            r.capHits = sp.capHits or 0
        end
    end
end

function T.Breakdown(f)
    local rows, map, field = {}, {}, dimensions[f.section]
    local metric = f.raw and "raw" or "effective"
    if (not f.exact or (f.fullBackfill and not f.span)) and f.section >= 1 and f.section <= 3 then
        T.FoldPullReport(f, rows, map)
        if f.section == 3 then
            -- Merge recorded avoidance counts from the detailed hit log onto full-pull rows.
            for _, e in ipairs(f.logEntries) do
                if e.id and map[e.id] then
                    local r = map[e.id]
                    if e.miss then
                        local u = tostring(e.miss):upper()
                        if u == "MISS" then r.miss = r.miss + 1
                        elseif u == "PARRY" then r.parry = r.parry + 1
                        elseif u == "DODGE" then r.dodge = r.dodge + 1
                        elseif u == "BLOCK" then r.block = r.block + 1
                        elseif u == "RESIST" then r.resist = r.resist + 1 end
                    else
                        if (e.blocked or 0) > 0 then r.block = r.block + 1 end
                        if (e.resisted or 0) > 0 then r.resist = r.resist + 1 end
                    end
                end
            end
        end
    elseif f.fullBackfill and f.span and #f.logEntries == 0 and f.section == 3 then
        for _, s in ipairs(f.series) do
            if (s.total or 0) > 0 then
                local r = {
                    key = s.id, name = s.label or (f.names and f.names[3] and f.names[3][s.id]) or ("Spell #" .. tostring(s.id)),
                    total = s.total, hits = 0, crits = 0,
                    peak = 0, excess = 0,
                    miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                    min = nil, max = 0,
                    nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                    cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                    glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                }
                map[s.id], rows[#rows + 1] = r, r
            end
        end
    else
        for _, e in ipairs(f.logEntries) do
            local key
            if f.tab == 5 and f.section == 2 then
                key = (e.power ~= nil) and e.power or -1
            else
                key = e[field] or "Unknown"
            end
            local r = map[key]
            if not r then
                r = {
                    key = key, name = f.names[f.section][key],
                    total = 0, hits = 0, crits = 0, peak = 0, excess = 0,
                    miss = 0, parry = 0, dodge = 0, block = 0, resist = 0,
                    min = nil, max = 0,
                    nHits = 0, nSum = 0, nMin = nil, nMax = 0,
                    cHits = 0, cSum = 0, cMin = nil, cMax = 0,
                    glancing = 0, crushing = 0, capHits = 0, casts = 0, dpc = 0,
                }
                map[key], rows[#rows+1] = r, r
            end
            if e.miss then
                local u = tostring(e.miss):upper()
                if u == "MISS" then r.miss = r.miss + 1
                elseif u == "PARRY" then r.parry = r.parry + 1
                elseif u == "DODGE" then r.dodge = r.dodge + 1
                elseif u == "BLOCK" then r.block = r.block + 1
                elseif u == "RESIST" then r.resist = r.resist + 1 end
            else
                local amount = e[metric] or 0
                r.total, r.hits, r.peak = r.total + amount, r.hits + 1, max(r.peak, amount)
                r.excess = r.excess + (e.raw or 0) - (e.effective or 0)
                if amount > 0 then r.min = r.min and min(r.min, amount) or amount end
                r.max = max(r.max, amount)
                if e.crit or e.c then
                    r.crits = r.crits + 1
                    r.cHits = r.cHits + 1
                    r.cSum = r.cSum + amount
                    if amount > 0 then r.cMin = r.cMin and min(r.cMin, amount) or amount end
                    r.cMax = max(r.cMax, amount)
                else
                    r.nHits = r.nHits + 1
                    r.nSum = r.nSum + amount
                    if amount > 0 then r.nMin = r.nMin and min(r.nMin, amount) or amount end
                    r.nMax = max(r.nMax, amount)
                end
                if e.gl then r.glancing = r.glancing + 1 end
                if e.cr then r.crushing = r.crushing + 1 end
                if e.cap then r.capHits = r.capHits + 1 end
                if (e.blocked or 0) > 0 then r.block = r.block + 1 end
                if (e.resisted or 0) > 0 then r.resist = r.resist + 1 end
            end
        end
    end
    local sec = f.section
    local p = f.part
    local srcFilter = f.filters and f.filters[1]
    for _, r in ipairs(rows) do
        r.share = f.total > 0 and r.total * 100 / f.total or 0
        r.rate = f.seconds and r.total / f.seconds or 0
        r.crit = r.hits > 0 and (100 * r.crits / r.hits) or 0
        r.avg = r.hits > 0 and (r.total / r.hits) or 0
        if f.tab == 5 then
            r.casts, r.castsReal = r.hits, false
            r.dpc = r.hits > 0 and (r.total / r.hits) or 0
        else
            local c = 0
            if sec == 3 then
                c = T.SpellCastsCount(p, srcFilter, r.key)
            elseif sec == 1 then
                c = T.ActorCastsCount(p, r.key)
            end
            if c > 0 then
                r.casts, r.castsReal = c, true
            else
                r.casts, r.castsReal = r.hits, false
            end
            r.dpc = r.casts > 0 and (r.total / r.casts) or 0
        end
    end
    f.report = rows
end

function T.SortReport(f)
    local key = columns[f.sort][1]
    table.sort(f.report, function(a, b)
        local av, bv = a[key] or 0, b[key] or 0
        if av ~= bv then
            if f.ascending then return av < bv end
            return av > bv
        end
        if a.name ~= b.name then return a.name < b.name end
        return tostring(a.key) < tostring(b.key)
    end)
end

function T.CapInfo(f)
    local p = f.part
    if not p then return nil end
    local rh = Meter.RealHpSummary and Meter.RealHpSummary(p) or nil
    local capHits = (rh and rh.capHits) or p.capHits or 0
    local hasOverflow = rh and rh.overflow and (rh.excess or 0) > 0
    if capHits <= 0 and not hasOverflow then return nil end
    return {capHits = capHits, rh = rh, hasOverflow = hasOverflow}
end

-- Wrath has no Line regions. Shear a centred white stroke across each
-- segment's bounding rectangle, keeping perpendicular thickness constant.
function T.Stroke(f, plot, x, dx, y1, y2, color, thickness)
    local dy = y2 - y1
    local len = sqrt(dx * dx + dy * dy)
    if len == 0 then return end
    local ph = f.plotH or PH
    local thick = (thickness or 2) >= 3
    local pad = thick and 3 or 2
    local top, bottom = max(0, min(y1, y2) - pad), min(ph, max(y1, y2) + pad)
    if bottom <= top then return end
    local n = f.used + 1
    local line = f.lines[n]
    if not line then
        line = plot:CreateTexture(nil, "ARTWORK")
        line:SetTexture(ns.TrashedMedia .. "Trace.tga")
        f.lines[n] = line
    end
    f.used = n
    local k = dx / len / (thick and 341 or 512)
    T.Place(line, plot, x, top, dx, bottom - top)
    line:SetTexCoord(0, .5 + (top-y1)*k, 0, .5 + (bottom-y1)*k, 1, .5 + (top-y2)*k, 1, .5 + (bottom-y2)*k)
    line:SetVertexColor(unpack(color)); line:Show()
end

function T.FillCol(f, plot, x, dx, y, color, alpha)
    local ph = f.plotH or PH
    local h = ph - y
    if h < 1 or dx <= 0 then return end
    local n = f.fillUsed + 1
    local col = f.fills[n]
    if not col then
        col = plot:CreateTexture(nil, "BORDER")
        f.fills[n] = col
    end
    f.fillUsed = n
    T.Place(col, plot, x, y, dx, h)
    col:SetTexture(color[1], color[2], color[3], alpha or .16)
    col:Show()
end

function T.ResolveFocus(f, rec, segment, active)
    local m = rec and rec.meter
    local bins = m and m.timeline
    if not bins then return nil end
    if f.focus and m.pulls[1] and f.focus.number < m.pulls[1].number then f.focus = nil end
    local focus = f.focus
    if not focus and active and f.part and m.pulls[1] and f.part.number >= m.pulls[1].number then
        for i = #m.pulls, 1, -1 do
            if m.pulls[i] == f.part and T.HasTimeline(rec, f.part) then
                focus = f.part; break
            end
        end
    end
    if not focus then
        for i = #m.pulls, 1, -1 do
            local part = m.pulls[i]
            if (not segment or part == segment or part.parts[segment.name] == segment) and T.HasTimeline(rec, part) then
                focus = part; break
            end
        end
    end
    return focus
end

function T.DirtyKey(f, rec, focus, raw)
    local m = rec and rec.meter
    local trace = m and m.trace
    local tn = trace and #trace or 0
    local tl, tf, tt, tr, tp = 0, 0, 0, 0, 0
    if trace and tn > 0 then
        tl, tf = trace.lost or 0, trace.first or 1
        local e = trace[(tf - 1 + tn - 1) % tn + 1]
        if e then tp, tt, tr = e.pull or 0, e.t or 0, e.raw or 0 end
    end
    local bins = m and m.timeline
    local bn = bins and #bins or 0
    local b1, b2, b3, b4, b5, bm, bp = 0, 0, 0, 0, 0, 0, 0
    if bins and bn > 0 then
        local lb = bins[bn]
        if lb then
            bp, bm = lb.pull or 0, lb.meleeEnd or 0
            if lb.damage then b1 = lb.damage[1] or 0 end
            if lb.taken then b2 = lb.taken[1] or 0 end
            if lb.healing then b3 = lb.healing[1] or 0 end
            if lb.received then b4 = lb.received[1] or 0 end
            if lb.resources then b5 = lb.resources[1] or lb.resources.raw or lb.resources.effective or 0 end
        end
    end
    local bw = rec and rec.burstWindows
    local bwn = bw and #bw or 0
    local bws, bwe = 0, 0
    if bw and bwn > 0 then
        local lw = bw[bwn]
        if lw then bws, bwe = lw.startT or 0, lw.endT or 0 end
    end
    local surv = rec and rec.farming and rec.farming.survivability
    local dn, ndn = surv and #surv.deathEvents or 0, surv and #surv.nearDeathEvents or 0
    local cdN = focus and focus.cdEvents and #focus.cdEvents or 0
    local ecN = focus and focus.enemyCasts and #focus.enemyCasts or 0
    local capN = focus and focus.capHits or 0
    local resN = focus and focus.resources and focus.resources.total or 0
    local rhN = 0
    if focus and focus.realHp then for _, e in pairs(focus.realHp) do rhN = rhN + (e.dropped or 0) end end
    local fl = f.filters or {}
    local cfg = T.Cfg()
    return table.concat({
        tostring(rec and rec.id or 0), tostring(rec and rec.finalized or false),
        tostring(focus and focus.number or 0), tostring(focus and focus.timelineStart or 0),
        tostring(focus and focus.timelineEnd or 0), tostring(focus and focus.bossEnd or 0),
        tostring(focus and focus.endT or 0), tostring(focus and focus.seconds or 0),
        tostring(focus and focus.hasTrace or false), tostring(focus and focus.traceGap or false),
        tostring(focus and focus.meleeEnd or 0),
        tostring(m and #m.pulls or 0), tostring(m and m.deaths and #m.deaths or 0),
        cdN, ecN, capN, rhN, resN,
        tn, tl, tf, tp, tt, tr,
        bn, bp, b1, b2, b3, b4, b5, bm,
        bwn, bws, bwe, dn, ndn,
        f.tab or 1, f.section or 3, f.sort or 2, tostring(f.ascending or false),
        tostring(raw or false), tostring(f.combined or false), f.offset or 0,
        f.left or 0, tostring(f.span or "full"),
        tostring(fl[1] or ""), tostring(fl[2] or ""), tostring(fl[3] or ""),
        tostring(f.cmp and f.cmp.rec and f.cmp.rec.id or 0), tostring(f.cmp and f.cmp.part and f.cmp.part.number or 0),
        tostring(f.cmp and f.cmp.key or ""),
        tostring(f.avoidOnly or false),
        T.Opacity(cfg), T.ChartMode(cfg), T.BottomMode(cfg), T.CurveStyle(cfg), T.Granularity(cfg), cfg.meterNumberFormat or 1,
        tostring(cfg.meterGlassStyle ~= false), tostring(cfg.timelineAutoFreeze == true),
        tostring(cfg.timelineAbbreviate ~= false), tostring(cfg.timelineGridlines ~= false),
        tostring(T.LaneOn(cfg, "timelineLaneUptime")), tostring(T.LaneOn(cfg, "timelineLaneBurst")),
        tostring(T.LaneOn(cfg, "timelineLaneNearDeath")), tostring(T.LaneOn(cfg, "timelineLaneDeath")),
        tostring(T.LaneOn(cfg, "timelineLaneCDs")),
        f.auraOffset or 0, f.auraSort or 2, tostring(f.auraAsc or false),
        tostring(f.pinnedAuras and #f.pinnedAuras or 0),
    }, "|")
end

function T.IsUserInspecting(f)
    return (f.span ~= nil) or (f.filters and next(f.filters) ~= nil) or (f.pin ~= nil)
end

function T.MarkerColors(p)
    return {p.accent, BURST_COLOR, p.warn, p.danger, T.MAJOR_CD}
end

function ns.CreateTrashedTimeline(Short, DamageSchool)
    local f = CreateFrame("Frame", "TrashedTimeline", UIParent)
    f:Hide(); f:SetFrameStrata("DIALOG"); f:SetFrameLevel(30); f:SetToplevel(true)
    f:SetWidth(W); f:SetHeight(COMPACT); f:SetPoint("CENTER", UIParent, "CENTER")
    f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f.box, f.tab, f.lines, f.fills = ns.MakeBox(f), 1, {}, {}
    f.used, f.fillUsed, f.plotH = 0, 0, PH
    tinsert(UISpecialFrames, f:GetName())

    local st = {
        pixelsPerUnit = 1,
        texts = {}, buttons = {}, tabs = {}, marks = {}, ticks = {}, levels = {},
        hgrids = {}, vgrids = {}, chartBtns = {},
        filters = {}, views = {}, reportHeaders = {}, reportRows = {}, logRows = {},
        auraHeaders = {}, auraRows = {}, auraBands = {},
        swatches = {}, markKeys = {},
    }
    local ui, fn = {}, {}

    function fn.FmtNum(v)
        if T.Cfg().timelineAbbreviate ~= false then return Short(v) end
        return Comma(v)
    end

    function fn.ApplyChrome()
        local p = f.palette
        if not p then return end
        local cfg = T.Cfg()
        local op = T.Opacity(cfg) / 100
        local snap = ns.db and ns.db.pixelSnap
        if ns.ApplyGlassChrome and cfg.meterGlassStyle ~= false then
            ns.ApplyGlassChrome(f, f.box, p, op, snap)
        else
            f.box:Set(p.sheet, op, p.outline, 1, .28, snap)
        end
        st.headerBg:SetTexture(p.chrome[1], p.chrome[2], p.chrome[3], ns.ApplyGlassChrome and cfg.meterGlassStyle ~= false and op * .85 or 1)
        if st.gear and st.gear.box then
            local gop = max(.88, min(.96, op + .08))
            if ns.ApplyGlassChrome and cfg.meterGlassStyle ~= false then
                ns.ApplyGlassChrome(st.gear, st.gear.box, p, gop, snap)
            else
                st.gear.box:Set(p.chrome, gop, p.outline, 1, .45, snap)
            end
        end
        f.glassKey = (cfg.meterGlassStyle ~= false and "1" or "0") .. ":" .. T.Opacity(cfg)
    end

    function fn.Raise()
        if f.Raise then f:Raise() end
    end

    f:SetScript("OnMouseDown", fn.Raise)
    f:SetScript("OnShow", fn.Raise)
    f:SetScript("OnDragStart", function(self) fn.Raise(); self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        fn.SavePos()
    end)

    st.headerBg = f:CreateTexture(nil, "BACKGROUND")
    T.Place(st.headerBg, f, 0, 0, W, 36)
    st.headerDiv = f:CreateTexture(nil, "OVERLAY")
    T.Place(st.headerDiv, f, 0, 36, W, 1)

    st.chart = CreateFrame("Frame", nil, f)
    st.chart:SetAllPoints(f)
    st.plot = CreateFrame("Frame", nil, st.chart)
    T.Place(st.plot, st.chart, X, Y, PW, PH)
    st.plot:EnableMouse(true); st.plot:EnableMouseWheel(true)
    f.plot = st.plot
    st.background = st.plot:CreateTexture(nil, "BACKGROUND")
    st.background:SetAllPoints(st.plot)
    st.cursor = st.plot:CreateTexture(nil, "OVERLAY")
    st.cursor:SetTexture(1, 1, 1, .14)
    st.needle = st.plot:CreateTexture(nil, "OVERLAY")
    st.point = st.plot:CreateTexture(nil, "OVERLAY")
    st.brush = st.plot:CreateTexture(nil, "OVERLAY")
    st.brush:Hide()
    st.gap = st.plot:CreateTexture(nil, "BORDER")
    st.gap:Hide()
    st.markerBand = CreateFrame("Frame", nil, st.chart)
    T.Place(st.markerBand, st.chart, X, Y - 12, PW, 12)
    st.markerBand:EnableMouse(true)

    function fn.SavePos()
        local cfg = ns.db and ns.db.ebonholdCfg
        if type(cfg) == "table" then
            local left, bottom, height = f:GetLeft(), f:GetBottom(), f:GetHeight()
            if left and bottom and height then
                cfg.timelineX, cfg.timelineY = left, bottom + height
            end
        end
    end

    function fn.RestorePos()
        local cfg = ns.db and ns.db.ebonholdCfg
        if type(cfg) == "table" and type(cfg.timelineX) == "number" and type(cfg.timelineY) == "number" then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cfg.timelineX, cfg.timelineY)
        end
    end

    function fn.Text(parent, x, y, w, h, size, bold, align)
        local l = parent:CreateFontString(nil, "OVERLAY")
        T.Place(l, parent, x, y, w, h)
        l:SetJustifyH(align or "LEFT")
        l.size, l.bold = size, bold
        st.texts[#st.texts + 1] = l
        return l
    end

    function fn.ButtonBorder(b, hovered)
        local p = f.palette
        if not p then return end
        local fill = b.fillColor or p.button
        local border = b.borderColor or p.outline
        local alpha = hovered and (b.hoverAlpha or .30) or (b.restAlpha or 0)
        b.box:Set(fill, b.fillAlpha or 1, border, 1, alpha, ns.db.pixelSnap)
    end

    function fn.Button(parent, x, y, w, h, name, onClick)
        local b = CreateFrame("Button", nil, parent)
        T.Place(b, parent, x, y, w, h)
        b.box = ns.MakeBox(b)
        b.label = fn.Text(b, 0, 0, w, h, 11, true, "CENTER")
        b.caption = name
        b.restAlpha, b.hoverAlpha = 0, .30
        b:SetHighlightTexture(ns.WHITE); b:GetHighlightTexture():SetVertexColor(1, 1, 1, .06)
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(self)
            fn.ButtonBorder(self, true)
            if self.showTip then self.showTip(self) end
        end)
        b:SetScript("OnLeave", function(self)
            fn.ButtonBorder(self, false)
            if self.hideTip then self.hideTip(self) end
        end)
        b:SetScript("OnHide", function(self)
            fn.ButtonBorder(self, false)
            if self.hideTip then self.hideTip(self) end
        end)
        st.buttons[#st.buttons + 1] = b
        return b
    end

    function fn.LeaveTip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end

    function fn.ShowTip(owner, tip, anchor)
        local text = type(tip) == "function" and tip() or tip
        if not text then return end
        GameTooltip:SetOwner(owner, anchor or "ANCHOR_TOP")
        GameTooltip:ClearLines()
        if type(text) == "table" then
            local p = f.palette
            for idx, line in ipairs(text) do
                if type(line) == "table" then
                    GameTooltip:AddDoubleLine(line[1], line[2], 1, 1, 1, 1, 1, 1)
                elseif idx == 1 and p and #text > 1 then
                    GameTooltip:AddLine(line, p.accent[1], p.accent[2], p.accent[3])
                else
                    GameTooltip:AddLine(line, 1, 1, 1, true)
                end
            end
        elseif text ~= "" then
            GameTooltip:AddLine(text, 1, 1, 1, true)
        else
            return
        end
        GameTooltip:Show()
    end

    function fn.Expand(label, tip, anchorFn)
        local region = CreateFrame("Frame", nil, label:GetParent())
        region:SetAllPoints(label); region:EnableMouse(true)
        region:SetScript("OnEnter", function(self)
            local text = type(tip) == "function" and tip() or tip or label:GetText()
            fn.ShowTip(self, text, anchorFn and anchorFn(self) or "ANCHOR_TOP")
        end)
        region:SetScript("OnLeave", fn.LeaveTip)
        region:SetScript("OnHide", fn.LeaveTip)
        return region
    end

    function fn.AttachTip(widget, tip)
        widget.showTip = function(self) fn.ShowTip(self, tip, T.TipAnchor(self)) end
        widget.hideTip = fn.LeaveTip
        if not widget.box then
            widget:SetScript("OnEnter", widget.showTip)
            widget:SetScript("OnLeave", fn.LeaveTip)
            widget:SetScript("OnHide", fn.LeaveTip)
        end
    end

    function fn.StyleDropdown(b, hovered)
        local p = f.palette
        if not p then return end
        b.box:Set(p.field, 1, p.outline, 1, hovered and .30 or 0, ns.db.pixelSnap)
    end

    -- Header controls (Row 1: title, compact duration, pull picker, compare picker, Lines/HUD, Live/Frozen, Cfg, ?, X)
    ui.title = fn.Text(f, 14, 7, 204, 22, 13, true)
    ui.duration = fn.Text(st.chart, 222, 7, 66, 22, 13, true)
    fn.Expand(ui.duration, "Full encounter duration")
    ui.empty = fn.Text(f, 16, COMPACT/2 - 16, W-32, 32, 13, false, "CENTER")
    -- Graph top edge metadata & compact marker keys
    ui.mode = fn.Text(st.chart, 334, 113, 158, 16, 10)
    ui.range = fn.Text(st.chart, 494, 113, 140, 16, 10, true, "RIGHT")
    ui.peakLabel = fn.Text(st.chart, 640, 113, 108, 16, 11, true, "RIGHT")
    ui.uptime = fn.Text(st.chart, 14, 334, W-28, 16, 10)
    fn.Expand(ui.uptime, "Estimated from your swings, including misses.")
    ui.summary = fn.Text(st.chart, 540, 357, 330, 22, 12, true, "RIGHT")
    ui.interval = fn.Text(st.chart, 14, 384, 440, 22, 12, true)
    ui.cursorLabel = fn.Text(st.chart, 458, 384, 70, 22, 11, false, "RIGHT")
    ui.here = fn.Text(st.chart, 532, 384, 114, 22, 11, true, "RIGHT")
    ui.counter = fn.Text(st.chart, 688, 384, 148, 22, 11, true, "CENTER")
    ui.headline = fn.Text(st.chart, 14, 554, W-130, 22, 11, true)

    -- Compact inline marker strip legend above the plot
    for i, item in ipairs(markerLegend) do
        local sw = st.chart:CreateTexture(nil, "OVERLAY")
        T.Place(sw, st.chart, item.x, 119, 10, 3)
        st.swatches[i] = sw
        local lbl = fn.Text(st.chart, item.x + 13, 114, item.w, 14, 10)
        st.markKeys[i] = lbl
        fn.Expand(lbl, item.tip, T.TipAnchor)
    end

    -- Details panel (expands downward cleanly below COMPACT height)
    st.extra = CreateFrame("Frame", nil, st.chart)
    T.Place(st.extra, st.chart, 0, 580, W, H-580); st.extra:Hide()
    function fn.SetDetails(open)
        -- Expand downwards without moving the graph or the selected hit.
        if f:IsShown() then
            local left, top = f:GetLeft(), f:GetBottom() + f:GetHeight()
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
        f:SetHeight(open and H or COMPACT)
        st.toggle.caption = open and "Less" or "Details"
        st.toggle.label:SetText(st.toggle.caption)
        if open then st.extra:Show() else st.extra:Hide() end
    end
    st.toggle = fn.Button(st.chart, W-106, 554, 92, 22, "Details", function()
        fn.SetDetails(not st.extra:IsShown())
        fn.Inspect(f.index, f.selected, true)
    end)
    ui.detail = fn.Text(st.extra, 14, 4, W-28, 18, 11)
    ui.totals = fn.Text(st.extra, 14, 22, W-28, 18, 11)
    ui.effects = fn.Text(st.extra, 14, 40, W-28, 18, 11)
    ui.procs = fn.Text(st.extra, 14, 58, W-28, 18, 11)
    ui.stats = fn.Text(st.extra, 14, 76, W-28, 18, 11)

    fn.Expand(ui.effects); fn.Expand(ui.procs); fn.Expand(ui.interval); fn.Expand(ui.headline)
    fn.Expand(ui.detail); fn.Expand(ui.totals); fn.Expand(ui.mode); fn.Expand(ui.summary)
    fn.Expand(ui.here, function()
        if f.missing and not f.fullBackfill and f.index and f.left + f.index * f.step <= f.firstHit then
            return "Outside detailed hit log window."
        end
        local amt = f.index and f.sum and f.sum[f.index] or 0
        local lines = {
            "At cursor",
            {"Interval total", Comma(amt)},
        }
        if f.cmp and f.cmpSum and (f.cmp.rec or f.cmpMate) then
            local camt = f.cmpSum[f.index] or 0
            local diff = amt - camt
            local dtxt = (diff >= 0 and "+" or "") .. Comma(diff)
            if camt > 0 then dtxt = dtxt .. fmt(" (%+.1f%%)", diff * 100 / camt) end
            local cname = f.cmpMate and (f.cmpMate.name or "Mate") or ("#" .. (f.cmp.rec.id or 0))
            lines[#lines + 1] = {"Compare (" .. cname .. ")", Comma(camt)}
            lines[#lines + 1] = {"Delta", dtxt}
        end
        lines[#lines + 1] = "Visible-range totals appear in the tabs above; filters apply to the active tab."
        return lines
    end)

    for i = 0, 4 do
        local tx = i == 0 and X or (i == 4 and (X + PW - 74) or (X + i * PW / 4 - 37))
        local align = i == 0 and "LEFT" or (i == 4 and "RIGHT" or "CENTER")
        st.ticks[i] = fn.Text(st.chart, tx, Y + PH + 4, 74, 16, 10, false, align)
        local y = i * PH / 4
        local ly = i == 4 and (PH - 14) or (y + 2)
        st.levels[i] = fn.Text(st.plot, 5, ly, 84, 13, 10, false, "LEFT")
        local grid = st.plot:CreateTexture(nil, "BORDER")
        T.Place(grid, st.plot, 0, y, PW, 1); grid:SetTexture(1, 1, 1, .08)
        st.hgrids[i] = grid
    end
    for i = 1, 3 do
        local vg = st.plot:CreateTexture(nil, "BORDER")
        T.Place(vg, st.plot, i * PW / 4, 0, 1, PH); vg:SetTexture(1, 1, 1, .05)
        st.vgrids[i] = vg
    end

    function fn.ClearSelection()
        f.index, f.selected, f.pin, f.pinRow, f.overRow = nil, nil, nil, nil, nil
        f.logOffset, f.reportOffset, f.offset = 0, 0, 0
        f.drag = nil; st.brush:Hide()
        ns.ClosePicker(st.chart)
    end

    function fn.Reset()
        f.left, f.span, f.filters, f.combined = 0, nil, {}, false
        f.avoidOnly = false
        f.auraOffset, f.pinnedAuras = 0, nil
        f.section, f.sort, f.ascending = f.section or 3, 2, false
        fn.ClearSelection()
    end

    function fn.Close(_, button)
        if button ~= "RightButton" then return end
        local effBm = f.exact and T.BottomMode() or 1
        if f.filters and f.filters[3] then
            f.filters[3] = nil
            if effBm ~= 2 and f.section == 4 then f.section = 3 end
            fn.ClearSelection(); f:Draw(); return
        elseif f.filters and f.filters[1] then
            f.filters[1] = nil
            if effBm ~= 2 and f.section == 3 then f.section = 1 end
            fn.ClearSelection(); f:Draw(); return
        elseif f.filters and f.filters[2] then
            f.filters[2] = nil
            if effBm ~= 2 and f.section == 1 then f.section = 2 end
            fn.ClearSelection(); f:Draw(); return
        elseif f.avoidOnly then
            f.avoidOnly = false
            fn.ClearSelection(); f:Draw(); return
        end
        f:Hide()
    end

    f:SetScript("OnMouseUp", fn.Close)
    f:SetScript("OnHide", function(self)
        f.drag = nil; st.brush:Hide(); self:StopMovingOrSizing()
        ns.ClosePicker(self)
        st.plot:SetScript("OnUpdate", nil)
        st.markerBand:SetScript("OnUpdate", nil)
        fn.LeaveTip(st.markerBand)
        if st.extra:IsShown() then fn.SetDetails(false) end
        if st.gear then st.gear:Hide() end
        f.rec, f.part, f.segment, f.focus, f.hits, f.tab = nil, nil, nil, nil, nil, 1
        f.byID, f.series, f.signals, f.procs, f.totals, f.logEntries = nil, nil, nil, nil, nil, nil
        f.avoid, f.avoidIndices, f.avoidLookup, f.avoidOnly, f.hitCount = nil, nil, nil, false, nil
        f.cmp, f.cmpSum, f.cmpTotal, f.cmpDur, f.cmpDps, f.cmpMelee, f.cmpMeleePct = nil, nil, nil, nil, nil, nil, nil
        f.cmpMate, f.cmpSpells, f.capInfo = nil, nil, nil
        f.report = nil
        f.auraRows, f.auraOffset, f.pinnedAuras, f.auraSort, f.auraAsc, f.auraKind, f.auraHasSpans = nil, 0, nil, nil, nil, nil, nil
        f.names, f.sum, f.section = nil, nil, nil
        f.majorCDs, f.cdEffectsRef, f.cdParseCache = nil, nil, nil
        f.frozen, f.manualFrozen, f.hoverFrozen = false, false, false
        f.dirtyKey, f.lastRefresh, f.pending, f.titleText, f.glassKey = nil, nil, nil, nil, nil
        f.appliedMode, f.appliedSplit = nil, nil
        fn.Reset()
    end)

    st.pick = ns.MakeDropdownButton(f, nil, 192, function(b)
        if not f.rec or not f.rec.meter then return end
        local items, pulls = {}, f.rec.meter.pulls
        for i = #pulls, 1, -1 do
            local p = pulls[i]
            if T.HasTimeline(f.rec, p) then items[#items + 1] = {label = T.PullName(p, f.rec), value = p} end
        end
        ns.OpenPicker(b, items, f.part, function(p)
            f.focus = p
            if f.cmp and (f.cmp.kind == "mate" or (f.cmp.rec == f.rec and f.cmp.part == p)) then f.cmp = nil end
            fn.Reset()
            f:Draw()
        end)
    end)
    T.Place(st.pick, f, 294, 7, 192, 22)
    st.pick:SetScript("OnEnter", function(self) fn.StyleDropdown(self, true) end)
    st.pick:SetScript("OnLeave", function(self) fn.StyleDropdown(self, false) end)

    st.cmpPick = ns.MakeDropdownButton(f, nil, 114, function(b)
        if not f.rec or not f.part then return end
        local sims = T.SimilarRuns(f.rec, f.part, f.tab)
        local items = {{label = "Off (no compare)", value = false}}
        local selected = false
        for _, sim in ipairs(sims) do
            items[#items + 1] = {label = sim.label, value = sim.value}
            if f.cmp then
                if f.cmp.kind == "mate" and sim.value.kind == "mate" and sim.value.key == f.cmp.key then
                    selected = sim.value
                elseif f.cmp.kind ~= "mate" and sim.value.kind ~= "mate" and sim.value.rec == f.cmp.rec and sim.value.part == f.cmp.part then
                    selected = sim.value
                end
            end
        end
        ns.OpenPicker(b, items, selected, function(val)
            f.cmp = val or nil
            f:Draw()
        end)
    end)
    T.Place(st.cmpPick, f, 492, 7, 114, 22)
    st.cmpPick:SetScript("OnEnter", function(self)
        fn.StyleDropdown(self, true)
        if f.cmp and f.cmp.kind == "mate" then
            local cls = T.ClassLabel(f.cmp.classToken)
            fn.ShowTip(self, {
                "Comparing vs raidmate",
                cls and (f.cmp.name .. " (" .. cls .. ")") or (f.cmp.name or "Unknown"),
                "Same pull · Click to change or disable comparison.",
            }, T.TipAnchor(self))
        elseif f.cmp and f.cmp.rec and f.cmp.part then
            fn.ShowTip(self, {
                "Comparing against #" .. (f.cmp.rec.id or 0),
                f.cmp.part.name or "Unknown",
                "Click to change or disable comparison overlay.",
            }, T.TipAnchor(self))
        else
            fn.ShowTip(self, "Compare against a same-pull raidmate or a similar saved run", T.TipAnchor(self))
        end
    end)
    st.cmpPick:SetScript("OnLeave", function(self)
        fn.StyleDropdown(self, false)
        fn.LeaveTip(self)
    end)
    st.cmpPick:SetScript("OnHide", fn.LeaveTip)

    function fn.SetCfg(key, val)
        local cfg = ns.db and ns.db.ebonholdCfg
        if type(cfg) == "table" then cfg[key] = val end
        if key == "timelineOpacity" or key == "meterGlassStyle" then fn.ApplyChrome() end
        if key == "timelineAutoFreeze" and not val and f.hoverFrozen then
            f.hoverFrozen = false
            fn.SyncFreeze()
            if not f.manualFrozen and f.pending then
                local a = f.pending
                f:Refresh(a.rec, a.segment, a.palette, a.raw, a.face, a.bold, a.flags, true)
                if st.gear and st.gear:IsShown() then fn.SyncGear() end
                return
            end
        end
        if st.gear and st.gear:IsShown() then fn.SyncGear() end
        if f.rec and f.palette then f:Draw() else fn.ApplyLayout() end
    end

    for i, label in ipairs(T.CHART_LABELS) do
        local bw = i == 1 and 44 or 40
        local bx = i == 1 and 612 or 658
        local b = fn.Button(f, bx, 7, bw, 22, label, function()
            fn.SetCfg("timelineChartMode", i)
        end)
        b.label.size = 10
        b.underline = b:CreateTexture(nil, "OVERLAY")
        b.underline:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
        b.underline:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
        b.underline:SetHeight(2); b.underline:Hide()
        fn.AttachTip(b, i == 1 and "Multi-line ability breakdown" or "Compact floating chart-only HUD")
        st.chartBtns[i] = b
    end

    function fn.SyncFreeze()
        f.frozen = f.manualFrozen or f.hoverFrozen
        fn.UpdateFreezeBtn()
    end

    function fn.UpdateFreezeBtn()
        local p = f.palette
        local b = f.freezeBtn
        if not b then return end
        b.caption = f.frozen and "Frozen" or "Live"
        if p then
            b.fillColor = f.frozen and p.field or p.button
            b.borderColor = f.frozen and p.warn or p.outline
            b.restAlpha = f.frozen and .35 or 0
            b.hoverAlpha = f.frozen and .55 or .30
            fn.ButtonBorder(b, false)
            T.Paint(b.label, b.caption, f.frozen and p.warn or p.ready)
        else
            b.label:SetText(b.caption)
        end
    end

    f.freezeBtn = fn.Button(f, 704, 7, 62, 22, "Live", function()
        f.manualFrozen = not f.manualFrozen
        f.hoverFrozen = false
        fn.SyncFreeze()
        if not f.frozen then
            if f.pending then
                local a = f.pending
                f:Refresh(a.rec, a.segment, a.palette, a.raw, a.face, a.bold, a.flags, true)
            else
                f:Draw()
            end
        end
    end)
    fn.AttachTip(f.freezeBtn, function()
        if f.manualFrozen then return "Updates paused - click to resume live tracking." end
        if f.hoverFrozen then return "Auto-paused while hovering graph - click to lock frozen." end
        return "Live updates active (throttled to 1s in combat) - click to freeze."
    end)

    function fn.SyncGear()
        local g, p = st.gearUI, f.palette
        if not g or not p then return end
        local cfg = T.Cfg()
        T.Paint(g.opVal, T.Opacity(cfg) .. "%", p.ink)
        local cm = T.ChartMode(cfg)
        for i, b in ipairs(g.chartBtns) do fn.Active(b, cm == i, p, p.field) end
        local bm = T.BottomMode(cfg)
        for i, b in ipairs(g.bottomBtns) do fn.Active(b, bm == i, p, p.field) end
        local cs = T.CurveStyle(cfg)
        for i, b in ipairs(g.curveBtns) do fn.Active(b, cs == i, p, p.field) end
        local gr = T.Granularity(cfg)
        for i, b in ipairs(g.granBtns) do fn.Active(b, gr == i, p, p.field) end
        for i, item in ipairs(markerLegend) do
            fn.Active(g.laneBtns[i], T.LaneOn(cfg, item.key), p, p.field)
        end
        fn.Active(g.autoFreezeBtn, cfg.timelineAutoFreeze == true, p, p.field)
        fn.Active(g.abbrevBtn, cfg.timelineAbbreviate ~= false, p, p.field)
        fn.Active(g.gridBtn, cfg.timelineGridlines ~= false, p, p.field)
        local _, colOn = T.ActiveCols(cfg)
        for idx, b in pairs(g.colBtns) do
            fn.Active(b, colOn[idx] == true, p, p.field)
        end
    end

    function fn.BuildGear()
        local gear = CreateFrame("Frame", "TrashedTimelineGear", UIParent)
        gear:Hide(); gear:SetFrameStrata("FULLSCREEN_DIALOG"); gear:SetFrameLevel(50); gear:SetToplevel(true)
        gear:SetWidth(248); gear:SetHeight(498); gear:SetClampedToScreen(true); gear:EnableMouse(true)
        gear.box = ns.MakeBox(gear)
        gear:SetScript("OnMouseUp", function(self, btn) if btn == "RightButton" then self:Hide() end end)
        tinsert(UISpecialFrames, gear:GetName())
        local g = {texts = {}, buttons = {}, chartBtns = {}, bottomBtns = {}, curveBtns = {}, granBtns = {}, laneBtns = {}, colBtns = {}}
        local function gText(x, y, w, h, size, bold, align, txt)
            local l = fn.Text(gear, x, y, w, h, size, bold, align)
            if f.face then l:SetFont(bold and f.bold or f.face, size, f.flags); ns.SetShadow(l) end
            if txt then l:SetText(txt) end
            g.texts[#g.texts + 1] = l
            return l
        end
        local function gBtn(x, y, w, h, caption, onClick, tip, noUnderline)
            local b = fn.Button(gear, x, y, w, h, caption, onClick)
            b.label.size = 10
            if not noUnderline then
                b.underline = b:CreateTexture(nil, "OVERLAY")
                b.underline:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
                b.underline:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
                b.underline:SetHeight(2); b.underline:Hide()
            end
            if tip then fn.AttachTip(b, tip) end
            g.buttons[#g.buttons + 1] = b
            return b
        end
        g.title = gText(12, 7, 190, 18, 12, true, "LEFT", "Timeline Settings")
        g.close = gBtn(216, 6, 20, 18, "×", function() gear:Hide() end, "Close settings", true)

        g.opLbl = gText(12, 33, 108, 18, 10, true, "LEFT", "Glass Opacity")
        g.opMinus = gBtn(126, 32, 26, 20, "-", function() fn.SetCfg("timelineOpacity", max(55, T.Opacity() - 5)) end, "Decrease opacity", true)
        g.opVal = gText(154, 33, 52, 18, 11, true, "CENTER", "90%")
        g.opPlus = gBtn(208, 32, 26, 20, "+", function() fn.SetCfg("timelineOpacity", min(95, T.Opacity() + 5)) end, "Increase opacity", true)

        gText(12, 60, 224, 14, 10, true, "LEFT", "Chart Mode")
        for i, label in ipairs(T.CHART_LABELS) do
            g.chartBtns[i] = gBtn(12 + (i - 1) * 114, 75, 110, 20, label, function() fn.SetCfg("timelineChartMode", i) end)
        end
        gText(12, 102, 224, 14, 10, true, "LEFT", "Bottom Layout")
        for i, label in ipairs(T.BOTTOM_LABELS) do
            g.bottomBtns[i] = gBtn(12 + (i - 1) * 114, 117, 110, 20, label, function() fn.SetCfg("timelineBottomMode", i) end)
        end
        gText(12, 144, 224, 14, 10, true, "LEFT", "Curve Style")
        for i, label in ipairs(T.CURVE_LABELS) do
            g.curveBtns[i] = gBtn(12 + (i - 1) * 76, 159, 72, 20, label, function() fn.SetCfg("timelineCurveStyle", i) end)
        end
        gText(12, 186, 224, 14, 10, true, "LEFT", "Granularity")
        for i, label in ipairs(T.GRAN_LABELS) do
            g.granBtns[i] = gBtn(12 + (i - 1) * 57, 201, 53, 20, label, function() fn.SetCfg("timelineGranularity", i) end)
        end
        gText(12, 228, 224, 14, 10, true, "LEFT", "Marker Lanes")
        local lanePos = {{12, 243, 68}, {84, 243, 62}, {150, 243, 86}, {12, 266, 110}, {126, 266, 110}}
        for i, item in ipairs(markerLegend) do
            local lp = lanePos[i]
            g.laneBtns[i] = gBtn(lp[1], lp[2], lp[3], 20, item.label, function()
                fn.SetCfg(item.key, not T.LaneOn(nil, item.key))
            end, item.tip)
        end
        gText(12, 293, 224, 14, 10, true, "LEFT", "Behavior")
        g.autoFreezeBtn = gBtn(12, 308, 110, 20, "Auto-freeze hover", function()
            fn.SetCfg("timelineAutoFreeze", not (T.Cfg().timelineAutoFreeze == true))
        end, "Pause live redraws while hovering the graph")
        g.abbrevBtn = gBtn(126, 308, 110, 20, "Abbreviate", function()
            fn.SetCfg("timelineAbbreviate", not (T.Cfg().timelineAbbreviate ~= false))
        end, "Toggle short (3.07B) vs comma-formatted numbers")
        g.gridBtn = gBtn(12, 331, 224, 19, "Show gridlines", function()
            fn.SetCfg("timelineGridlines", not (T.Cfg().timelineGridlines ~= false))
        end, "Toggle horizontal and vertical plot gridlines")

        gText(12, 357, 160, 14, 10, true, "LEFT", "Table Columns")
        g.resetCols = gBtn(186, 355, 50, 16, "Reset", function()
            f.appliedCols = nil
            fn.SetCfg("timelineCols", "2,3,4,5,6,7,8")
        end, "Reset table columns and order to default", true)
        for n = 0, #columns - 2 do
            local idx = n + 2
            local colX = 12 + (n % 4) * 57
            local colY = 374 + floor(n / 4) * 23
            local b = gBtn(colX, colY, 53, 20, colShort[idx], function(_, btn)
                local nextVal
                if btn == "RightButton" then
                    nextVal = T.MoveCol(T.Cfg(), idx, (IsShiftKeyDown and IsShiftKeyDown()) and 1 or -1)
                else
                    nextVal = T.ToggleCol(T.Cfg(), idx)
                end
                if nextVal then
                    f.appliedCols = nil
                    fn.SetCfg("timelineCols", nextVal)
                end
            end, function()
                local list, on = T.ActiveCols()
                local title = (columns[idx][3] or "DPS") .. " column"
                if on[idx] then
                    local pos = 1
                    for k = 2, #list do if list[k] == idx then pos = k - 1; break end end
                    return {title, fmt("Position #%d of %d", pos, #list - 1), "Left-click to hide · Right-click to move left · Shift+Right-click to move right"}
                end
                return {title, "Hidden · Left-click to show"}
            end)
            if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            g.colBtns[idx] = b
        end

        st.gear, st.gearUI = gear, g
    end

    function fn.StyleGear()
        local gear, g, p = st.gear, st.gearUI, f.palette
        if not gear or not p then return end
        for _, l in ipairs(g.texts) do
            if f.face then l:SetFont(l.bold and f.bold or f.face, l.size, f.flags); ns.SetShadow(l) end
            l:SetTextColor(unpack(l == g.title and p.accent or p.muted))
        end
        for _, b in ipairs(g.buttons) do
            if f.face then b.label:SetFont(f.bold, b.label.size, f.flags); ns.SetShadow(b.label) end
            b.fillColor, b.borderColor, b.restAlpha, b.hoverAlpha = p.button, p.outline, 0, .30
            fn.ButtonBorder(b, false)
            T.Paint(b.label, b.caption, p.ink)
        end
        fn.ApplyChrome()
        fn.SyncGear()
    end

    st.gearBtn = fn.Button(f, 772, 7, 36, 22, "Cfg", function()
        if not st.gear then fn.BuildGear() end
        if st.gear:IsShown() then st.gear:Hide(); return end
        fn.StyleGear()
        st.gear:ClearAllPoints()
        local bottom = st.gearBtn.GetBottom and st.gearBtn:GetBottom() or 0
        if bottom > st.gear:GetHeight() + 8 then
            st.gear:SetPoint("TOPRIGHT", st.gearBtn, "BOTTOMRIGHT", 0, -4)
        else
            st.gear:SetPoint("BOTTOMRIGHT", st.gearBtn, "TOPRIGHT", 0, 4)
        end
        st.gear:Show()
    end)
    st.gearBtn.label.size = 10
    fn.AttachTip(st.gearBtn, "Customise timeline glass, modes, curves, and lanes")

    st.help = fn.Button(f, 814, 7, 26, 22, "?", function() end)
    fn.AttachTip(st.help, helpLines)

    st.closeBtn = fn.Button(f, 846, 7, 24, 22, "X", function() f:Hide() end)
    st.closeBtn.label.size = 11
    fn.AttachTip(st.closeBtn, "Close timeline")

    for i, name in ipairs(titles) do
        local b = fn.Button(st.chart, 14 + (i-1)*172, 42, 168, 38, name, function()
            f.tab, f.filters, f.avoidOnly = i, {}, false
            fn.ClearSelection()
            f:Draw()
        end)
        T.Place(b.label, b, 6, 2, 156, 15)
        b.value = fn.Text(b, 6, 17, 156, 18, 13, true, "CENTER")
        b.underline = b:CreateTexture(nil, "OVERLAY")
        b.underline:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
        b.underline:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
        b.underline:SetHeight(2); b.underline:Hide()
        fn.AttachTip(b, function()
            local total = f.totals and f.totals[channels[i]] or 0
            local val = f.unrecorded and "-" or Comma(total)
            return {
                titles[i],
                {f.raw and "Raw total" or "Effective total", val},
                "Click to view this channel.",
            }
        end)
        st.tabs[i] = b
    end

    function fn.Window(span, left)
        f.span = span < f.duration and span or nil
        f.left = ns.Clamp(left, 0, max(0, f.duration-span))
        fn.ClearSelection()
        f:Draw()
    end

    st.retained = fn.Button(st.chart, 400, 112, 88, 18, "Zoom to hits", function()
        fn.Window(f.duration-f.firstHit, f.firstHit)
    end)
    st.retained.label.size = 10

    function fn.MinimumSpan()
        return f.exact and (f.duration < .25 and .005 or .1) or f.rec.meter.timeline.step
    end

    function fn.Zoom(factor, fraction)
        local span = f.span or f.duration
        local nextSpan = min(f.duration, max(fn.MinimumSpan(), span * factor))
        if nextSpan ~= span then fn.Window(nextSpan, f.left + (span-nextSpan)*fraction) end
    end

    function fn.Pan(dir)
        if f.span then fn.Window(f.span, f.left + dir*f.span/2) end
    end

    function fn.MouseX()
        return ns.Clamp((GetCursorPosition() / st.plot:GetEffectiveScale() - st.plot:GetLeft()) / PW, 0, 1)
    end

    st.plot:SetScript("OnMouseWheel", function(_, d) fn.Zoom(d > 0 and .5 or 2, fn.MouseX()) end)
    st.panLeft = fn.Button(st.chart, 754, 112, 26, 18, "<", function() fn.Pan(-1) end)
    st.panRight = fn.Button(st.chart, 783, 112, 26, 18, ">", function() fn.Pan(1) end)
    st.zoomOut = fn.Button(st.chart, 815, 112, 26, 18, "-", function() fn.Zoom(2, .5) end)
    st.zoomIn = fn.Button(st.chart, 844, 112, 26, 18, "+", function() fn.Zoom(.5, f.index and (f.index-.5)/f.count or .5) end)
    fn.AttachTip(st.panLeft, "Pan left")
    fn.AttachTip(st.panRight, "Pan right")
    fn.AttachTip(st.zoomOut, "Zoom out")
    fn.AttachTip(st.zoomIn, "Zoom in")

    st.fullFight = fn.Button(st.chart, 800, 86, 70, 22, "Full fight", function() fn.Window(f.duration, 0) end)
    st.fullFight:Hide()

    function fn.Filter(index, key)
        f.filters[index] = key
        if index == 3 then f.combined = false end
        fn.ClearSelection()
        f:Draw()
    end

    st.all = fn.Button(st.chart, 578, 86, 122, 22, "", function()
        if f.filters[3] then fn.Filter(3, nil); return end
        f.combined = not f.combined
        f:Draw()
    end)

    for i = 1, #dimensions do
        local b = ns.MakeDropdownButton(st.chart, nil, 182, function(self)
            local options = {}
            for id, name in pairs(f.names[i]) do options[#options+1] = {value = id, label = name} end
            table.sort(options, function(a, b) return a.label < b.label end)
            table.insert(options, 1, {value = false, label = self.caption})
            ns.OpenPicker(self, options, f.filters[i] or false, function(id) fn.Filter(i, id or nil) end)
        end)
        T.Place(b, st.chart, 14 + (i-1)*188, 86, 182, 22)
        b.caption = "All " .. sections[i]:lower()
        b:SetScript("OnEnter", function(self) fn.StyleDropdown(self, true) end)
        b:SetScript("OnLeave", function(self) fn.StyleDropdown(self, false) end)
        st.filters[i] = b
    end

    st.clear = fn.Button(st.chart, 706, 86, 88, 22, "Clear filters", function()
        f.filters, f.avoidOnly = {}, false; fn.ClearSelection(); f:Draw()
    end)
    st.clear:Hide()

    st.avoidBtn = fn.Button(st.chart, 640, 332, 230, 18, "", function()
        f.avoidOnly = not f.avoidOnly
        if f.avoidOnly and (not f.exact or T.BottomMode() == 1) and f.section ~= 4 then
            f.section = 4
        end
        fn.ClearSelection()
        f:Draw()
    end)
    st.avoidBtn.label.size = 10
    fn.AttachTip(st.avoidBtn, function()
        if not f.avoid then return "No avoided or mitigated hits recorded." end
        local lines = {
            "Avoided & mitigated hits",
            {"Full avoids", Comma(f.avoid.total)},
            {"Partial blocks", Comma(f.avoid.partialBlock)},
            {"Partial resists", Comma(f.avoid.partialResist)},
            f.avoidOnly and "Click to show all hits in Combat log." or "Click to filter Combat log to avoided/mitigated hits.",
        }
        return lines
    end)
    st.avoidBtn:Hide()

    st.capBadge = fn.Button(st.chart, 694, 332, 176, 18, "", function() end)
    st.capBadge.label.size = 10
    fn.AttachTip(st.capBadge, function()
        local ci = f.capInfo
        if not ci then return "No 32-bit cap hits or Real HP discrepancy recorded." end
        local lines = {"32-bit Server Cap & Real HP"}
        if (ci.capHits or 0) > 0 then
            lines[#lines + 1] = {"Cap hits (32-bit cap)", Comma(ci.capHits)}
        end
        local rh = ci.rh
        if rh and (rh.dropped or 0) > 0 then
            lines[#lines + 1] = {"Real HP dropped", Comma(rh.dropped)}
            lines[#lines + 1] = {"Logged damage", Comma(rh.logged or 0)}
            lines[#lines + 1] = {"Unlogged excess", Comma(rh.excess or 0)}
            if (rh.healed or 0) > 0 then
                lines[#lines + 1] = {"Enemy healed", Comma(rh.healed)}
            end
            lines[#lines + 1] = {"OverflowHealth", rh.overflow and "Active" or "No overflow"}
        end
        lines[#lines + 1] = "WoW 3.3.5a combat log clamps single hits at 2^31-1 (2,147,483,647). OverflowHealth measures actual 64-bit HP deltas."
        return lines
    end)
    st.capBadge:Hide()

    do
        local bx = 14
        for i, name in ipairs(sections) do
            local bw = T.SECTION_WIDTHS[i]
            local b = fn.Button(st.chart, bx, 356, bw, 24, name, function()
                f.section, f.reportOffset, f.auraOffset = i, 0, 0
                f.overRow = nil
                if f.exact and T.BottomMode() == 2 then
                    fn.SetCfg("timelineBottomMode", 1)
                else
                    f:Draw()
                end
            end)
            b.label.size = 11
            b.underline = b:CreateTexture(nil, "OVERLAY")
            b.underline:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
            b.underline:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
            b.underline:SetHeight(2); b.underline:Hide()
            st.views[i] = b
            bx = bx + bw + 4
        end
    end

    st.splitBtn = fn.Button(st.chart, 484, 356, 50, 24, "Split", function()
        fn.SetCfg("timelineBottomMode", T.BottomMode() == 2 and 1 or 2)
    end)
    st.splitBtn.label.size = 10
    st.splitBtn.underline = st.splitBtn:CreateTexture(nil, "OVERLAY")
    st.splitBtn.underline:SetPoint("BOTTOMLEFT", st.splitBtn, "BOTTOMLEFT", 0, 0)
    st.splitBtn.underline:SetPoint("BOTTOMRIGHT", st.splitBtn, "BOTTOMRIGHT", 0, 0)
    st.splitBtn.underline:SetHeight(2); st.splitBtn.underline:Hide()
    fn.AttachTip(st.splitBtn, "Toggle Split Dive (Abilities + synced millisecond Hit Log)")

    function fn.Mark(t, finish, y, h, color)
        local x = t - f.start
        local last = (finish or t) - f.start
        if x > f.right or last < f.left then return end
        local scale = PW / max(.001, f.right-f.left)
        local left = min(PW-3, max(0, x-f.left)*scale)
        local right = min(PW, (last-f.left)*scale)
        local mark = st.marks[f.markCount+1] or st.plot:CreateTexture(nil, "OVERLAY")
        f.markCount = f.markCount + 1; st.marks[f.markCount] = mark
        T.Place(mark, st.plot, left, y, max(3, right-left), h)
        mark:SetTexture(unpack(color)); mark:Show()
    end

    function fn.Contains(t, a, b)
        return t >= a - EPS and (t < b - EPS or (f.right == f.duration and f.index == f.count and t <= b + .001))
    end

    function fn.MarkerTip(force)
        if not f.rec or not f.part then return end
        local px = fn.MouseX() * PW
        if not force and st.lastMarkerX and abs(px - st.lastMarkerX) < 1 then return end
        st.lastMarkerX = px
        local p, cfg = f.palette, T.Cfg()
        local span = max(.001, f.right - f.left)
        local rel = f.left + (px / PW) * span
        local at = f.start + rel
        local tol = max(.05, span * 5 / PW)
        local t = GameTooltip
        t:SetOwner(st.markerBand, T.TipAnchor(st.markerBand))
        t:ClearLines()
        t:AddLine("Markers at " .. T.Clock(rel, f.precise), p.accent[1], p.accent[2], p.accent[3])
        local found = false
        if T.LaneOn(cfg, "timelineLaneUptime") and f.part.meleeEnd and f.rec.meter and f.rec.meter.timeline then
            for _, bin in ipairs(f.rec.meter.timeline) do
                if bin.pull == f.part.number and bin.meleeStart and bin.meleeStart <= at + tol and (bin.meleeEnd or bin.meleeStart) >= at - tol then
                    t:AddLine("Melee uptime", p.accent[1], p.accent[2], p.accent[3])
                    found = true
                    break
                end
            end
        end
        local shownCDs
        if T.LaneOn(cfg, "timelineLaneBurst") then
            for _, w in ipairs(f.rec.burstWindows or {}) do
                local stop = w.endT or (f.start + f.duration)
                if w.startT <= at + tol and stop >= at - tol then
                    t:AddLine("Burst: " .. w.name, BURST_COLOR[1], BURST_COLOR[2], BURST_COLOR[3])
                    shownCDs = shownCDs or {}; shownCDs[w.name] = true
                    found = true
                end
            end
        end
        if T.LaneOn(cfg, "timelineLaneCDs") and f.majorCDs then
            for _, w in ipairs(f.majorCDs) do
                if w.startT <= at + tol and w.endT >= at - tol and not (shownCDs and shownCDs[w.name]) then
                    t:AddLine("Major CD: " .. w.name, T.MAJOR_CD[1], T.MAJOR_CD[2], T.MAJOR_CD[3])
                    found = true
                end
            end
        end
        local surv = f.rec.farming and f.rec.farming.survivability
        if surv then
            if T.LaneOn(cfg, "timelineLaneNearDeath") then
                for _, e in ipairs(surv.nearDeathEvents) do
                    if abs(e.t - at) <= tol then
                        t:AddLine(fmt("Near-death: %.1f%% HP", e.hpPct), p.warn[1], p.warn[2], p.warn[3])
                        found = true
                    end
                end
            end
            if T.LaneOn(cfg, "timelineLaneDeath") then
                for _, e in ipairs(surv.deathEvents) do
                    if abs(e.t - at) <= tol then
                        t:AddLine("Death", p.danger[1], p.danger[2], p.danger[3])
                        found = true
                    end
                end
            end
        end
        local activeBuffs = T.ActiveAurasAt(f, "buff", at)
        if activeBuffs and #activeBuffs > 0 then
            t:AddLine("Buffs: " .. T.CapListText(table.concat(activeBuffs, ", "), 8, 160),
                T.AURA_BUFF_COLOR[1], T.AURA_BUFF_COLOR[2], T.AURA_BUFF_COLOR[3], true)
            found = true
        end
        local activeDebuffs = T.ActiveAurasAt(f, "debuff", at)
        if activeDebuffs and #activeDebuffs > 0 then
            t:AddLine("Debuffs: " .. T.CapListText(table.concat(activeDebuffs, ", "), 8, 160),
                T.AURA_DEBUFF_COLOR[1], T.AURA_DEBUFF_COLOR[2], T.AURA_DEBUFF_COLOR[3], true)
            found = true
        end
        if not found then
            t:AddLine("No markers in this spot", p.muted[1], p.muted[2], p.muted[3])
        end
        t:Show()
    end

    st.markerBand:SetScript("OnEnter", function(self)
        st.lastMarkerX = nil
        self:SetScript("OnUpdate", function() fn.MarkerTip(false) end)
        fn.MarkerTip(true)
    end)
    st.markerBand:SetScript("OnLeave", function(self)
        st.lastMarkerX = nil
        self:SetScript("OnUpdate", nil)
        fn.LeaveTip(self)
    end)
    st.markerBand:SetScript("OnHide", function(self)
        st.lastMarkerX = nil
        self:SetScript("OnUpdate", nil)
        fn.LeaveTip(self)
    end)

    -- Log and Report tables
    function fn.Cells(parent, y, bold)
        local cells, x = {}, 0
        for i, field in ipairs(logFields) do
            cells[i] = fn.Text(parent, x+5, y, field[2]-10, 20, 11, bold, i >= 7 and "RIGHT" or "LEFT")
            x = x + field[2]
        end
        return cells
    end

    st.log = CreateFrame("Frame", nil, st.chart)
    T.Place(st.log, st.chart, 14, 410, W-28, 140)
    st.headers = fn.Cells(st.log, 0, true)
    fn.Expand(st.headers[6], "What triggered the hit. Echo or Affix means only the type is known. ~ means estimated. - means no reliable trigger. Ticks are not new activations.")
    ui.noEvents = fn.Text(st.log, 0, 36, W-28, 40, 12, false, "CENTER")
    st.report = CreateFrame("Frame", nil, st.chart)
    T.Place(st.report, st.chart, 14, 410, W-28, 140)
    ui.noRows = fn.Text(st.report, 0, 36, W-28, 40, 12, false, "CENTER")
    st.splitDiv = st.chart:CreateTexture(nil, "OVERLAY")
    T.Place(st.splitDiv, st.chart, 439, 410, 1, 138)
    st.splitDiv:Hide()

    function fn.ReportSection()
        return (f.exact and T.BottomMode() == 2) and 3 or f.section
    end

    function fn.ScrollReport(delta)
        f.reportOffset = ns.Clamp(f.reportOffset + delta, 0, max(0, #f.report - #st.reportRows))
        fn.PaintReport()
    end

    function fn.SortBy(b, btn)
        if btn == "RightButton" then
            if T.BottomMode() == 2 and f.exact then return end
            if b.index and b.index >= 2 then
                local nextVal = T.MoveCol(T.Cfg(), b.index, (IsShiftKeyDown and IsShiftKeyDown()) and 1 or -1)
                if nextVal then
                    f.appliedCols = nil
                    fn.SetCfg("timelineCols", nextVal)
                end
            end
            return
        end
        if f.sort == b.index then f.ascending = not f.ascending
        else f.sort, f.ascending = b.index, b.index == 1 end
        f.reportOffset = 0
        T.SortReport(f); fn.PaintReport()
    end

    function fn.Drill(row, button)
        if button == "RightButton" then fn.Close(row, button); return end
        local r = f.report and f.report[f.reportOffset+row.position]
        if not r then return end
        if f.exact and T.BottomMode() == 2 then
            local nextKey
            if f.filters[3] ~= r.key then nextKey = r.key end
            fn.Filter(3, nextKey)
            return
        end
        local index = f.section
        if not f.exact and (index == 1 or index == 2) then return end
        -- Target -> contributors -> spells -> matching events.
        f.section = index == 2 and 1 or index == 1 and 3 or 4
        fn.Filter(index, r.key)
    end

    function fn.RowTip(row)
        local r = f.report and f.report[f.reportOffset+row.position]
        if not r then return end
        local sec, p = fn.ReportSection(), f.palette
        local t = GameTooltip
        t:SetOwner(row, T.TipAnchor(row)); t:ClearLines(); t:AddLine(r.name)
        t:AddDoubleLine(f.raw and "Raw" or "Effective", Comma(r.total))
        if f.tab == 5 then
            t:AddDoubleLine("Gain / tick", Comma(r.avg))
            t:AddDoubleLine("Ticks / maximum", Comma(r.hits) .. " / " .. Comma(r.peak))
        else
            t:AddDoubleLine((f.tab == 3 or f.tab == 4) and "Overheal" or "Overkill", Comma(r.excess))
            t:AddDoubleLine("Hits / critical", r.hits .. " / " .. r.crits)
            t:AddDoubleLine("Average / maximum", Comma(r.avg) .. " / " .. Comma(r.peak))
        end
        if r.hits > 0 then
            if (r.nHits or 0) > 0 then
                t:AddDoubleLine("Normal (Min/Avg/Max)", fmt("%d (%.1f%%) · %s / %s / %s",
                    r.nHits, r.nHits * 100 / r.hits,
                    fn.FmtNum(r.nMin or 0), fn.FmtNum(r.nSum / r.nHits), fn.FmtNum(r.nMax or 0)),
                    p.muted[1], p.muted[2], p.muted[3], 1, 1, 1)
            end
            if (r.cHits or 0) > 0 then
                t:AddDoubleLine("Crit (Min/Avg/Max)", fmt("%d (%.1f%%) · %s / %s / %s",
                    r.cHits, r.cHits * 100 / r.hits,
                    fn.FmtNum(r.cMin or 0), fn.FmtNum(r.cSum / r.cHits), fn.FmtNum(r.cMax or 0)),
                    p.warn[1], p.warn[2], p.warn[3], 1, 1, 1)
            end
            if (r.glancing or 0) > 0 then
                t:AddDoubleLine("Glancing", fmt("%d (%.1f%%)", r.glancing, r.glancing * 100 / r.hits),
                    p.warn[1], p.warn[2], p.warn[3], p.warn[1], p.warn[2], p.warn[3])
            end
            if (r.crushing or 0) > 0 then
                t:AddDoubleLine("Crushing", fmt("%d (%.1f%%)", r.crushing, r.crushing * 100 / r.hits),
                    p.danger[1], p.danger[2], p.danger[3], p.danger[1], p.danger[2], p.danger[3])
            end
        end
        if (r.casts or 0) > 0 and (f.tab ~= 5 or r.castsReal) then
            local unit = r.castsReal and "cast" or "hit"
            t:AddDoubleLine(r.castsReal and "Casts / per cast" or "Hits / per hit",
                fmt("%s %ss · %s / %s", Comma(r.casts), unit, fn.FmtNum(r.dpc or 0), unit))
        end
        if (r.capHits or 0) > 0 then
            t:AddLine(fmt("%d %s at 32-bit server cap", r.capHits, r.capHits == 1 and "hit" or "hits"),
                p.warn[1], p.warn[2], p.warn[3], true)
        end
        if sec == 3 then
            if f.cmpMate and f.cmpSpells then
                local mr = f.cmpSpells[r.key]
                local mname = f.cmpMate.name or "Mate"
                if mr then
                    local diff = r.total - mr.total
                    local pct = mr.total > 0 and fmt(", %+.1f%%", diff * 100 / mr.total) or ""
                    t:AddDoubleLine("vs " .. mname, fmt("%s (%s%s)", fn.FmtNum(mr.total), (diff >= 0 and "+" or "") .. fn.FmtNum(diff), pct),
                        T.CMP_COLOR[1], T.CMP_COLOR[2], T.CMP_COLOR[3], 1, 1, 1)
                else
                    t:AddDoubleLine("vs " .. mname, "Not used",
                        T.CMP_COLOR[1], T.CMP_COLOR[2], T.CMP_COLOR[3], p.muted[1], p.muted[2], p.muted[3])
                end
            end
            local trigger = Meter.ProcSource(r.key)
            if trigger then t:AddDoubleLine("Proc", trigger) end
            if f.tab == 1 and f.procs[r.key] and not f.filters[2] and (not f.filters[1] or f.filters[1] == f.rec.meter.player) then
                t:AddDoubleLine("Your procs", T.Procs(f.procs[r.key]))
            end
            local avLine = f.avoid and T.AvoidSpellLine(f.avoid.bySpell[r.key])
            if avLine then t:AddDoubleLine("Avoided / mitigated", avLine) end
        end
        t:Show()
    end

    do
        local x = 0
        for i, col in ipairs(columns) do
            local b = fn.Button(st.report, x, 0, col[2], 20, "", fn.SortBy)
            b.index = i
            if i >= 2 and b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            T.Place(b.label, b, 5, 0, col[2]-10, 20)
            b.label:SetJustifyH(i == 1 and "LEFT" or "RIGHT")
            fn.AttachTip(b, i >= 2 and "Click to sort · Right-click to move left · Shift+Right-click to move right" or "Click to sort")
            st.reportHeaders[i], x = b, x + col[2]
        end
        for i = 1, 6 do
            local row = CreateFrame("Button", nil, st.report)
            row.position, row.cells = i, {}
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(row)
            row.bg:SetTexture(1, 1, 1, i % 2 == 1 and .04 or .015)
            row.bar = row:CreateTexture(nil, "BORDER")
            row.stripe = row:CreateTexture(nil, "ARTWORK"); T.Place(row.stripe, row, 0, 0, 3, 20)
            row:SetHighlightTexture(ns.WHITE); row:GetHighlightTexture():SetVertexColor(1, 1, 1, .09)
            row:EnableMouseWheel(true); row:SetScript("OnMouseWheel", function(_, delta) fn.ScrollReport(-delta) end)
            if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            row:SetScript("OnClick", fn.Drill); row:SetScript("OnEnter", fn.RowTip)
            row:SetScript("OnLeave", fn.LeaveTip); row:SetScript("OnHide", fn.LeaveTip)
            x = 0
            for j, col in ipairs(columns) do
                row.cells[j] = fn.Text(row, x+5, 0, col[2]-10, 20, 11, j == 1, j == 1 and "LEFT" or "RIGHT")
                x = x + col[2]
            end
            st.reportRows[i] = row
        end
    end

    st.auras = CreateFrame("Frame", nil, st.chart)
    T.Place(st.auras, st.chart, 14, 410, W - 28, 140)
    st.auras:EnableMouseWheel(true)
    st.auras:Hide()
    ui.noAuras = fn.Text(st.auras, 0, 36, W - 28, 40, 12, false, "CENTER")
    ui.auraTimelineHdr = fn.Text(st.auras, T.AURA_TRACK_X, 0, 508, 20, 11, true, "LEFT")
    st.auraOverlay = CreateFrame("Frame", nil, st.auras)
    st.auraOverlay:SetAllPoints(st.auras)
    st.auraOverlay:SetFrameLevel(st.auras:GetFrameLevel() + 5)
    st.auraCursor = st.auraOverlay:CreateTexture(nil, "OVERLAY")
    st.auraCursor:Hide()

    function fn.ScrollAuras(delta)
        local n = f.auraRows and #f.auraRows or 0
        f.auraOffset = ns.Clamp((f.auraOffset or 0) + delta, 0, max(0, n - #st.auraRows))
        fn.PaintAuras()
    end

    st.auras:SetScript("OnMouseWheel", function(_, delta) fn.ScrollAuras(-delta) end)

    function fn.SortAurasBy(b)
        local idx = b.index or 2
        if (f.auraSort or 2) == idx then
            f.auraAsc = not f.auraAsc
        else
            f.auraSort, f.auraAsc = idx, idx == 1
        end
        f.auraOffset = 0
        T.SortAuraRows(f)
        fn.PaintAuras()
    end

    function fn.AuraRowTip(row)
        local r = f.auraRows and f.auraRows[(f.auraOffset or 0) + row.position]
        if not r then return end
        local p = f.palette
        local pinCol = T.AuraPinColor(f, r.kind, r.id)
        local defCol = r.kind == "buff" and T.AURA_BUFF_COLOR or T.AURA_DEBUFF_COLOR
        local titleCol = pinCol or defCol
        local t = GameTooltip
        t:SetOwner(row, T.TipAnchor(row))
        t:ClearLines()
        t:AddLine(r.name, titleCol[1], titleCol[2], titleCol[3])
        local fullDur = max(0.01, f.duration or 0)
        if r.legacy then
            t:AddDoubleLine("Full pull uptime", fmt("%.1f%% · %.2fs / %.2fs", r.fullPct, r.fullSec, fullDur), 1, 1, 1, 1, 1, 1)
            if r.windows then
                t:AddDoubleLine("Applications", Comma(r.windows), 1, 1, 1, 1, 1, 1)
            end
            t:AddLine("Legacy recording without interval timestamps. Record a new pull to view timeline bars and pin overlay bands.", p.muted[1], p.muted[2], p.muted[3], true)
        else
            local winDur = max(0.01, (f.right or f.duration or 0) - (f.left or 0))
            t:AddDoubleLine("Visible range uptime", fmt("%.1f%% · %.2fs / %.2fs", r.uptimePct, r.activeSec, winDur), 1, 1, 1, 1, 1, 1)
            t:AddDoubleLine("Full pull uptime", fmt("%.1f%% · %.2fs / %.2fs", r.fullPct, r.fullSec, fullDur), p.muted[1], p.muted[2], p.muted[3], 1, 1, 1)
            t:AddDoubleLine("Windows (visible / pull)", fmt("%d / %d", r.windows or 0, r.fullWindows or 0), p.muted[1], p.muted[2], p.muted[3], 1, 1, 1)
            local winA = (f.start or 0) + (f.left or 0)
            local winB = (f.start or 0) + (f.right or f.duration or 0)
            local list = {}
            if r.spans then
                for i = 1, #r.spans - 1, 2 do
                    local s, e = r.spans[i], r.spans[i + 1]
                    if s and e and e > s and s < winB and e > winA then
                        list[#list + 1] = {s, e}
                    end
                end
                if #list == 0 then
                    for i = 1, #r.spans - 1, 2 do
                        local s, e = r.spans[i], r.spans[i + 1]
                        if s and e and e > s then list[#list + 1] = {s, e} end
                    end
                end
            end
            if #list > 0 then
                t:AddLine(" ")
                local start = f.start or 0
                for i = 1, min(#list, 6) do
                    local seg = list[i]
                    t:AddLine(T.Clock(max(0, seg[1] - start), f.precise) .. " - " .. T.Clock(max(0, seg[2] - start), f.precise), p.ink[1], p.ink[2], p.ink[3])
                end
                if #list > 6 then
                    t:AddLine(fmt("+%d more windows", #list - 6), p.muted[1], p.muted[2], p.muted[3])
                end
            end
            t:AddLine(" ")
            t:AddLine(pinCol and "Pinned on graph · Left-click to unpin · Right-click to clear all pins" or "Left-click to pin overlay band on graph · Right-click to clear all pins", p.accent[1], p.accent[2], p.accent[3], true)
        end
        t:Show()
    end

    function fn.DrawAuraBands()
        local pins = f.pinnedAuras
        local used, ph = 0, f.plotH or PH
        if pins and #pins > 0 and f.rec and f.part then
            local winA = (f.start or 0) + (f.left or 0)
            local winB = (f.start or 0) + (f.right or f.duration or 0)
            if winB > winA then
                for _, pin in ipairs(pins) do
                    local spansMap = T.GetAuraSpans(f, pin.kind)
                    local spans = spansMap and spansMap[pin.id]
                    local col = T.AURA_BAND_COLORS[pin.colorIdx]
                    if type(spans) == "table" and col then
                        local segs = T.CoalesceBars(spans, winA, winB, PW, 32)
                        for i = 1, #segs do
                            local px1, px2 = segs[i][1], segs[i][2]
                            local w = max(2, px2 - px1)
                            if px1 + w > PW then w = max(1, PW - px1) end
                            used = used + 1
                            local band = st.auraBands[used]
                            if not band then
                                band = {
                                    fill = st.plot:CreateTexture(nil, "BORDER"),
                                    cap = st.plot:CreateTexture(nil, "OVERLAY"),
                                }
                                st.auraBands[used] = band
                            end
                            T.Place(band.fill, st.plot, px1, 0, w, ph)
                            band.fill:SetTexture(col[1], col[2], col[3], .16)
                            band.fill:Show()
                            T.Place(band.cap, st.plot, px1, 0, w, 2)
                            band.cap:SetTexture(col[1], col[2], col[3], .85)
                            band.cap:Show()
                        end
                    end
                end
            end
        end
        for i = used + 1, #st.auraBands do
            st.auraBands[i].fill:Hide()
            st.auraBands[i].cap:Hide()
        end
    end

    function fn.AuraClick(row, button)
        if button == "RightButton" then
            if f.pinnedAuras and #f.pinnedAuras > 0 then
                f.pinnedAuras = nil
                fn.DrawAuraBands()
                fn.PaintAuras()
                if f.index then fn.Inspect(f.index, f.selected, true) end
                return
            end
            fn.Close(row, button)
            return
        end
        local r = f.auraRows and f.auraRows[(f.auraOffset or 0) + row.position]
        if not r or r.legacy or not r.spans then return end
        T.TogglePinAura(f, r.kind, r.id)
        fn.DrawAuraBands()
        fn.PaintAuras()
        if f.index then fn.Inspect(f.index, f.selected, true) end
        if GameTooltip:IsOwned(row) and GameTooltip:IsShown() then fn.AuraRowTip(row) end
    end

    function fn.PaintAuras()
        local p = f.palette
        if not p then return end
        local rows = f.auraRows or {}
        local n = #rows
        local sortCol = f.auraSort or 2
        local asc = f.auraAsc and true or false
        f.auraOffset = ns.Clamp(f.auraOffset or 0, 0, max(0, n - #st.auraRows))
        for i, b in ipairs(st.auraHeaders) do
            local label = T.AURA_HEADERS[i][1]
            if sortCol == i then label = label .. (asc and " ^" or " v") end
            T.Paint(b.label, label, sortCol == i and p.accent or p.ink)
        end
        T.Paint(ui.auraTimelineHdr, "Timeline  (click row to pin band · right-click to clear)", p.muted)
        local winA = (f.start or 0) + (f.left or 0)
        local winB = (f.start or 0) + (f.right or f.duration or 0)
        for i, row in ipairs(st.auraRows) do
            local r = rows[i + f.auraOffset]
            if r then
                local pinCol = T.AuraPinColor(f, r.kind, r.id)
                local defCol = r.kind == "buff" and T.AURA_BUFF_COLOR or T.AURA_DEBUFF_COLOR
                local barCol = pinCol or defCol
                if pinCol then
                    row.bg:SetTexture(pinCol[1], pinCol[2], pinCol[3], .14)
                    row.stripe:SetTexture(pinCol[1], pinCol[2], pinCol[3], 1)
                    row.stripe:Show()
                else
                    row.bg:SetTexture(1, 1, 1, i % 2 == 1 and .04 or .015)
                    row.stripe:Hide()
                end
                T.Paint(row.cells[1], r.name, pinCol or (r.legacy and p.muted or p.ink))
                T.Paint(row.cells[2], fmt("%.1f%%", r.uptimePct or 0), r.uptimePct > 0 and p.ink or p.muted)
                T.Paint(row.cells[3], r.windows and Comma(r.windows) or "-", (r.windows and r.windows > 0) and p.ink or p.muted)
                row.track:SetTexture(1, 1, 1, r.legacy and .03 or .06)
                local barUsed = 0
                if not r.legacy and r.spans and winB > winA then
                    local segs = T.CoalesceBars(r.spans, winA, winB, T.AURA_TRACK_W, T.AURA_MAX_BARS)
                    for k = 1, #segs do
                        barUsed = barUsed + 1
                        local bar = row.bars[barUsed]
                        local px1, px2 = segs[k][1], segs[k][2]
                        T.Place(bar, row, T.AURA_TRACK_X + px1, 4, max(2, px2 - px1), 12)
                        bar:SetTexture(barCol[1], barCol[2], barCol[3], pinCol and .90 or .68)
                        bar:Show()
                    end
                end
                for k = barUsed + 1, #row.bars do row.bars[k]:Hide() end
                row:Show()
                if GameTooltip:IsOwned(row) and GameTooltip:IsShown() then fn.AuraRowTip(row) end
            else
                row:Hide()
            end
        end
        if n == 0 then
            local emptyTxt = f.section == 5 and "No buffs recorded for this pull" or "No debuffs recorded for this pull"
            T.Paint(ui.noAuras, emptyTxt, p.muted)
            ui.noAuras:Show()
        else
            ui.noAuras:Hide()
        end
    end

    do
        for i, spec in ipairs(T.AURA_HEADERS) do
            local b = fn.Button(st.auras, spec[2], 0, spec[3], 20, spec[1], fn.SortAurasBy)
            b.index = i
            T.Place(b.label, b, 5, 0, max(8, spec[3] - 10), 20)
            b.label:SetJustifyH(spec[4])
            fn.AttachTip(b, "Click to sort")
            st.auraHeaders[i] = b
        end
        for i = 1, 6 do
            local row = CreateFrame("Button", nil, st.auras)
            row.position, row.cells, row.bars = i, {}, {}
            T.Place(row, st.auras, 0, i * 20, W - 28, 20)
            row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(row)
            row.stripe = row:CreateTexture(nil, "ARTWORK"); T.Place(row.stripe, row, 0, 0, 3, 20)
            row:SetHighlightTexture(ns.WHITE); row:GetHighlightTexture():SetVertexColor(1, 1, 1, .09)
            row:EnableMouseWheel(true)
            row:SetScript("OnMouseWheel", function(_, delta) fn.ScrollAuras(-delta) end)
            if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            row:SetScript("OnClick", fn.AuraClick)
            row:SetScript("OnEnter", fn.AuraRowTip)
            row:SetScript("OnLeave", fn.LeaveTip)
            row:SetScript("OnHide", fn.LeaveTip)
            row.cells[1] = fn.Text(row, 6, 0, 214, 20, 11, true, "LEFT")
            row.cells[2] = fn.Text(row, 224, 0, 62, 20, 11, false, "RIGHT")
            row.cells[3] = fn.Text(row, 290, 0, 48, 20, 11, false, "RIGHT")
            row.track = row:CreateTexture(nil, "BORDER")
            T.Place(row.track, row, T.AURA_TRACK_X, 4, T.AURA_TRACK_W, 12)
            row.track:SetTexture(1, 1, 1, .06)
            for k = 1, T.AURA_MAX_BARS do
                local bar = row:CreateTexture(nil, "ARTWORK")
                bar:Hide()
                row.bars[k] = bar
            end
            st.auraRows[i] = row
        end
    end

    function fn.FocusReport(e)
        local sec = fn.ReportSection()
        local key
        if e then
            if f.tab == 5 and sec == 2 then
                key = (e.power ~= nil) and e.power or -1
            else
                key = e[dimensions[sec]] or "Unknown"
            end
        end
        for _, row in ipairs(st.reportRows) do
            if key ~= nil and key == row.key then row.stripe:Show() else row.stripe:Hide() end
        end
    end

    function fn.PaintReport()
        if not f.report then return end
        local p, n, sec = f.palette, #f.report, fn.ReportSection()
        local split = f.exact and T.BottomMode() == 2
        f.reportOffset = min(f.reportOffset, max(0, n-#st.reportRows))
        for i, b in ipairs(st.reportHeaders) do
            local label = columns[i][3] or (i == 1 and sections[sec] or rates[f.tab])
            if f.tab == 3 or f.tab == 4 then
                if i == 7 then label = "Avg heal"
                elseif i == 8 then label = "Max heal"
                elseif i == 14 then label = "Min heal"
                elseif i == 17 then label = "HPC" end
            elseif f.tab == 5 then
                if i == 5 then label = "Ticks"
                elseif i == 7 then label = "Avg gain"
                elseif i == 8 then label = "Max gain"
                elseif i == 14 then label = "Min gain"
                elseif i == 17 then label = "GPC" end
            end
            if f.sort == i then label = label .. (f.ascending and " ^" or " v") end
            T.Paint(b.label, label, f.sort == i and p.accent or p.ink)
        end
        local barW = split and T.SPLIT_REPORT_COLS[1][2] or (f.nameColW or columns[1][2])
        local isTotal = f.combined
        for i, row in ipairs(st.reportRows) do
            local r = f.report[i+f.reportOffset]
            if r then
                row.key = r.key
                local c, s = row.cells, sec == 3 and f.byID[r.key]
                local color = s and not isTotal and colors[s.rank-f.offset] or p.accent
                T.Paint(c[1], r.name, color); T.Paint(c[2], fn.FmtNum(r.total), p.ink)
                T.Paint(c[3], fmt("%.1f%%", r.share), p.ink)
                T.Paint(c[4], f.seconds and fn.FmtNum(r.rate) or "-", p.ink)
                T.Paint(c[5], Comma(r.hits), p.ink); T.Paint(c[6], fmt("%.1f%%", r.crit), p.ink)
                T.Paint(c[7], fn.FmtNum(r.avg), p.ink); T.Paint(c[8], fn.FmtNum(r.peak), p.ink)
                T.Paint(c[9], r.miss > 0 and Comma(r.miss) or "-", r.miss > 0 and p.danger or p.muted)
                T.Paint(c[10], r.parry > 0 and Comma(r.parry) or "-", r.parry > 0 and p.danger or p.muted)
                T.Paint(c[11], r.dodge > 0 and Comma(r.dodge) or "-", r.dodge > 0 and p.danger or p.muted)
                T.Paint(c[12], r.block > 0 and Comma(r.block) or "-", r.block > 0 and p.warn or p.muted)
                T.Paint(c[13], r.resist > 0 and Comma(r.resist) or "-", r.resist > 0 and p.warn or p.muted)
                T.Paint(c[14], r.min and fn.FmtNum(r.min) or "-", r.min and p.ink or p.muted)
                T.Paint(c[15], (r.glancing or 0) > 0 and Comma(r.glancing) or "-", (r.glancing or 0) > 0 and p.warn or p.muted)
                T.Paint(c[16], (r.casts or 0) > 0 and Comma(r.casts) or "-", (r.casts or 0) > 0 and (r.castsReal and p.ink or p.muted) or p.muted)
                T.Paint(c[17], (r.dpc or 0) > 0 and fn.FmtNum(r.dpc) or "-", (r.dpc or 0) > 0 and p.ink or p.muted)
                T.Paint(c[18], (r.capHits or 0) > 0 and Comma(r.capHits) or "-", (r.capHits or 0) > 0 and p.warn or p.muted)
                if r.share > 0 then
                    T.Place(row.bar, row, 0, 1, barW*r.share/100, 18)
                    row.bar:SetTexture(color[1], color[2], color[3], .2); row.bar:Show()
                else row.bar:Hide() end
                row.stripe:SetTexture(unpack(p.accent)); row:Show()
                if GameTooltip:IsOwned(row) and GameTooltip:IsShown() then fn.RowTip(row) end
            else row:Hide() end
        end
        T.Paint(ui.noRows, n == 0 and "No matching hits in this range" or "", p.muted)
        fn.FocusReport(f.logEntries[f.selected])
    end

    function fn.Slot(e)
        return e.bin or T.Bucket(f, e.t)
    end

    function fn.PinRow(n)
        local e = f.logEntries[n]
        if not e then return end
        if f.pin and f.pinRow == n then f.pin, f.pinRow = nil, nil
        else f.pin, f.pinRow = e.bin and f.left+(e.bin-1)*f.step or e.t, n end
        fn.Inspect(fn.Slot(e), n, true)
    end

    function fn.HitTip(row, e)
        if not row or not e or not f.exact or not f.rec or not f.rec.meter then return end
        local m, p = f.rec.meter, f.palette
        local t = GameTooltip
        t:SetOwner(row, T.TipAnchor(row)); t:ClearLines()
        local spell = m.spells and m.spells[e.id]
        local spellName = (spell and spell.name) or ("Spell #" .. tostring(e.id))
        t:AddLine(T.Clock(e.t, true) .. "  ·  " .. spellName)
        local srcName = (f.names and f.names[1] and f.names[1][e.source]) or T.SourceLabel(m, e.source)
        local dstName
        if f.tab == 5 then
            local dstKey = (e.power ~= nil) and e.power or -1
            local pInfo = Meter.POWER_TYPES and e.power ~= nil and Meter.POWER_TYPES[e.power]
            dstName = (pInfo and pInfo.name) or (f.names and f.names[2] and f.names[2][dstKey]) or "Resource"
        else
            dstName = e.target and ((f.names and f.names[2] and f.names[2][e.target]) or e.target) or "Unknown"
        end
        t:AddLine(srcName .. " > " .. dstName, p.muted[1], p.muted[2], p.muted[3])
        if e.miss then
            t:AddDoubleLine("Result", T.MissLabel(e.miss), p.muted[1], p.muted[2], p.muted[3], p.danger[1], p.danger[2], p.danger[3])
        else
            local tags = {}
            if e.crit then tags[#tags + 1] = "Crit" end
            if e.gl then tags[#tags + 1] = "Glancing" end
            if e.cr then tags[#tags + 1] = "Crushing" end
            if (e.blocked or 0) > 0 then tags[#tags + 1] = "Blocked" end
            if (e.resisted or 0) > 0 then tags[#tags + 1] = "Resisted" end
            if (e.absorbed or 0) > 0 then tags[#tags + 1] = "Absorbed" end
            if e.tick then tags[#tags + 1] = "Tick" end
            if e.cap then tags[#tags + 1] = "32-bit Cap" end
            local tagTxt = #tags > 0 and (" (" .. table.concat(tags, ", ") .. ")") or ""
            local valLbl = f.tab == 5 and "Gained" or (f.raw and "Raw" or "Effective")
            t:AddDoubleLine(valLbl, Comma(f.raw and e.raw or e.effective) .. tagTxt,
                p.muted[1], p.muted[2], p.muted[3], 1, 1, 1)
            if e.ap or e.sp then
                local stTxt = (e.ap and ("AP " .. Comma(e.ap)) or "") .. (e.ap and e.sp and " · " or "") .. (e.sp and ("SP " .. Comma(e.sp)) or "")
                t:AddDoubleLine("Stats", stTxt, p.muted[1], p.muted[2], p.muted[3], p.ink[1], p.ink[2], p.ink[3])
            end
        end
        local trace = m.trace
        local buffTxt, buffCol
        if e.effects == 0 then
            buffTxt, buffCol = "Snapshot limit reached (256)", p.warn
        elseif (f.tab == 1 or f.tab == 3) and e.source and m and m.player and e.source ~= m.player and not e.effects then
            buffTxt, buffCol = "Not recorded for pets/raidmates", p.muted
        else
            local rawBuffs = e.effects and trace and trace.effects and trace.effects[e.effects]
            if rawBuffs then
                buffTxt, buffCol = T.CapListText(rawBuffs, 16, 280), p.ink
            else
                buffTxt, buffCol = "None", p.muted
            end
        end
        t:AddLine(" ")
        t:AddLine(f.tab == 5 and "Your buffs at gain:" or "Your buffs at hit:", p.accent[1], p.accent[2], p.accent[3])
        t:AddLine(buffTxt, buffCol[1], buffCol[2], buffCol[3], true)
        if f.tab == 1 then
            local debuffTxt, debuffCol
            if e.debuffs == 0 then
                debuffTxt, debuffCol = "Snapshot limit reached (256)", p.warn
            else
                local rawDebuffs = e.debuffs and trace and trace.debuffs and trace.debuffs[e.debuffs]
                if rawDebuffs then
                    debuffTxt, debuffCol = T.CapListText(rawDebuffs, 16, 280), p.ink
                else
                    debuffTxt, debuffCol = "None", p.muted
                end
            end
            t:AddLine("Target debuffs at hit:", p.warn[1], p.warn[2], p.warn[3])
            t:AddLine(debuffTxt, debuffCol[1], debuffCol[2], debuffCol[3], true)
        end
        t:Show()
    end

    function fn.Browse(row)
        local n = T.LogIdxAt(f, f.logOffset + row.position)
        local e = n and f.logEntries[n]
        if not e then return end
        f.overRow = row
        fn.Inspect(fn.Slot(e), n, true)
        fn.HitTip(row, e)
    end

    function fn.ScrollLog(row, delta)
        local offset = ns.Clamp(f.logOffset - delta, 0, max(0, T.LogCount(f)-#st.logRows))
        if offset == f.logOffset then return end
        f.logOffset = offset
        fn.Browse(row)
    end

    function fn.LeaveRow(row)
        fn.LeaveTip(row)
        if f.overRow ~= row then return end
        f.overRow = nil
        if f.pin then fn.Inspect(T.Bucket(f, f.pin) or f.index, f.pinRow, true) end
    end

    function fn.RowClick(row, button)
        if button == "RightButton" then fn.Close(row, button); return end
        local n = T.LogIdxAt(f, f.logOffset + row.position)
        if n then fn.PinRow(n) end
    end

    for i = 1, 6 do
        local row = CreateFrame("Button", nil, st.log)
        row.position, row.cells = i, fn.Cells(row, 0)
        row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints(row)
        row.stripe = row:CreateTexture(nil, "BORDER")
        T.Place(row.stripe, row, 0, 0, 3, 20)
        row:EnableMouseWheel(true); row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnMouseWheel", fn.ScrollLog); row:SetScript("OnEnter", fn.Browse)
        row:SetScript("OnLeave", fn.LeaveRow); row:SetScript("OnHide", fn.LeaveTip); row:SetScript("OnClick", fn.RowClick)
        st.logRows[i] = row
    end

    function fn.PaintLog(i, selected, stay)
        local p, m, n = f.palette, f.rec.meter, T.LogCount(f)
        local split, isTotal = f.exact and T.BottomMode() == 2, f.combined
        local selPos = T.LogPosOf(f, selected)
        if not stay and selPos and (selPos <= f.logOffset or selPos > f.logOffset+#st.logRows) then
            f.logOffset = selPos - 3
        end
        f.logOffset = ns.Clamp(f.logOffset, 0, max(0, n-#st.logRows))
        for j, row in ipairs(st.logRows) do
            local k = T.LogIdxAt(f, j + f.logOffset)
            local e = k and f.logEntries[k]
            if e then
                local s = f.byID[f.exact and e.id or "all"]
                local color = s and not isTotal and colors[s.rank-f.offset] or p.ink
                local active, related = selected == k, fn.Slot(e) == i
                if active or related then
                    row.bg:SetTexture(p.accent[1], p.accent[2], p.accent[3], active and .23 or .09)
                else row.bg:SetTexture(1, 1, 1, j % 2 == 1 and .04 or .015) end
                if active then row.stripe:SetTexture(unpack(p.accent)); row.stripe:Show() else row.stripe:Hide() end
                local c = row.cells
                local spell = m.spells[e.id]
                local spellName = f.exact and (s and s.label or (spell and spell.name or ("Spell #" .. tostring(e.id)))) or (spell and spell.name or ("Spell #" .. tostring(e.id)))
                T.Paint(c[1], T.Clock(e.t, true), active and p.accent or p.ink)
                T.Paint(c[2], spellName, e.miss and p.muted or color)
                T.Paint(c[3], f.names[1][e.source] or T.SourceLabel(m, e.source), p.ink)
                if f.tab == 5 and f.exact then
                    local dstKey = (e.power ~= nil) and e.power or -1
                    T.Paint(c[4], f.names[2][dstKey] or "Resource", p.ink)
                else
                    T.Paint(c[4], e.target and (f.names[2][e.target] or e.target) or (f.exact and "Unknown" or "-"), p.ink)
                end
                if e.miss then
                    local mlabel = T.MissLabel(e.miss)
                    local u = tostring(e.miss):upper()
                    T.Paint(c[5], mlabel, T.MISS_WARN[u] and p.warn or p.danger)
                    T.Paint(c[6], "-", p.muted)
                    T.Paint(c[7], "-", p.muted)
                    T.Paint(c[8], "-", p.muted)
                else
                    local cause, periodic = Meter.ProcSource(e.id)
                    local pInfo = (f.tab == 5 and f.exact and Meter.POWER_TYPES and e.power ~= nil) and Meter.POWER_TYPES[e.power] or nil
                    local kind
                    if not f.exact then
                        kind = "Peak"
                    elseif f.tab == 5 then
                        kind = (pInfo and pInfo.short) or "Gain"
                    elseif e.tick or periodic then
                        kind = "Tick"
                    elseif f.tab == 3 or f.tab == 4 then
                        kind = "Heal"
                    else
                        kind = "Hit"
                    end
                    local result = e.crit and kind .. " crit" or kind
                    local resColor = e.crit and p.warn or (pInfo and pInfo.color) or p.muted
                    local hasPart = false
                    if (e.blocked or 0) > 0 then result = result .. " · Blk"; hasPart = true end
                    if (e.resisted or 0) > 0 then result = result .. " · Res"; hasPart = true end
                    if hasPart then resColor = p.warn end
                    T.Paint(c[5], result, resColor)
                    local estimate = not cause and e.signal == "direct" and spell and spell.kind
                    T.Paint(c[6], cause or (estimate and "~" .. estimate) or "-", cause and p.accent or estimate and p.warn or p.muted)
                    T.Paint(c[7], Comma(e.raw), (f.raw or not f.exact) and p.ink or p.muted)
                    if split then
                        local val = (f.raw or not f.exact) and e.raw or e.effective
                        T.Paint(c[8], Comma(val), p.ink)
                    else
                        T.Paint(c[8], f.exact and Comma(e.effective) or "-", f.raw and p.muted or p.ink)
                    end
                end
                row:Show()
            else row:Hide() end
        end
        if n == 0 then
            T.Paint(ui.noEvents, f.avoidOnly and "No avoided or mitigated hits in this range" or ("No " .. titles[f.tab]:lower() .. " in this time range"), p.muted)
            ui.noEvents:Show()
        else ui.noEvents:Hide() end
        local unit = f.avoidOnly and "Avoided" or (f.exact and "Hit" or "Peak")
        local status = n == 0 and (f.avoidOnly and "No avoided hits" or "No hits") or (f.avoidOnly and (n .. " avoided") or (n .. " " .. unit:lower() .. (n == 1 and "" or "s")))
        T.Paint(ui.counter, selPos and fmt("%s %d of %d", unit, selPos, n) or status, p.muted)
    end

    function fn.Highlight(i, e)
        if not e then st.needle:Hide(); st.point:Hide(); return end
        local isTotal = f.combined
        local s = f.byID[f.exact and e.id or "all"]
        local color = isTotal and f.palette.accent or (s and colors[s.rank-f.offset])
        local span, ph = f.right-f.left, f.plotH or PH
        local x = span > 0 and ns.Clamp((e.t-f.left)/span, 0, 1)*PW or PW/2
        T.Place(st.needle, st.plot, min(x, PW-1), 0, 1, ph)
        st.needle:SetTexture(unpack(color or f.palette.accent)); st.needle:Show()
        if color and (isTotal or s) then
            local y = ph - ((isTotal and f.sum or s)[i] or 0) * st.pixelsPerUnit
            T.Place(st.point, st.plot, (i-.5)*PW/f.count-3, y-3, 6, 6)
            st.point:SetTexture(unpack(color)); st.point:Show()
        else st.point:Hide() end
    end

    function fn.Inspect(i, selected, stay)
        local m, p, cfg = f.rec.meter, f.palette, T.Cfg()
        local ph, cm, bm = f.plotH or PH, T.ChartMode(cfg), T.BottomMode(cfg)
        f.index = i
        T.Place(st.cursor, st.plot, (i-1)*PW/f.count, 0, PW/f.count, ph)
        local curTxt = f.missing and not f.fullBackfill and f.left+i*f.step <= f.firstHit and "-" or fn.FmtNum(f.sum[i] or 0)
        if f.cmp and f.cmpSum then
            curTxt = curTxt .. " / " .. fn.FmtNum(f.cmpSum[i] or 0)
        end
        T.Paint(ui.here, curTxt, p.ink)
        local a, b = f.left + (i-1)*f.step, min(f.right, f.left+i*f.step)
        local context = T.Clock(a, f.precise) .. " - " .. T.Clock(b, f.precise)
        a, b = a + f.start, b + f.start
        local surv = f.rec.farming and f.rec.farming.survivability
        if surv then
            if T.LaneOn(cfg, "timelineLaneDeath") then
                for _, e in ipairs(surv.deathEvents) do if fn.Contains(e.t, a, b) then context = context .. "  ·  Death" end end
            end
            if T.LaneOn(cfg, "timelineLaneNearDeath") then
                for _, e in ipairs(surv.nearDeathEvents) do
                    if fn.Contains(e.t, a, b) then context = context .. fmt("  ·  %.1f%% HP", e.hpPct) end
                end
            end
        end
        local shownNames
        if T.LaneOn(cfg, "timelineLaneBurst") then
            for _, w in ipairs(f.rec.burstWindows or {}) do
                if w.startT < b and (not w.endT or w.endT > a) then
                    context = context .. "  ·  " .. w.name
                    shownNames = shownNames or {}; shownNames[w.name] = true
                end
            end
        end
        if T.LaneOn(cfg, "timelineLaneCDs") and f.majorCDs then
            for _, w in ipairs(f.majorCDs) do
                if w.startT < b and w.endT > a and not (shownNames and shownNames[w.name]) then
                    context = context .. "  ·  " .. w.name
                    shownNames = shownNames or {}; shownNames[w.name] = true
                end
            end
        end
        local pinned = f.pin and T.Bucket(f, f.pin) == i and (not f.overRow or f.pinRow == selected)
        T.Paint(ui.interval, context .. (pinned and "  ·  Pinned" or ""), p.accent)
        local bucket = f.hits[i]
        if not bucket then selected = nil
        elseif not selected or selected < bucket.first or selected > bucket.last then selected = bucket.best end
        f.selected = selected
        local e = f.logEntries[selected]
        if cm == 2 then
            st.auraCursor:Hide()
            fn.Highlight(i, e)
            return
        end
        if st.auras:IsShown() then
            local kind = f.section == 5 and "buff" or "debuff"
            local frac = (i - 0.5) / max(1, f.count)
            T.Place(st.auraCursor, st.auraOverlay, T.AURA_TRACK_X + frac * T.AURA_TRACK_W, 20, 1, 120)
            st.auraCursor:SetTexture(p.accent[1], p.accent[2], p.accent[3], .85)
            st.auraCursor:Show()
            local at = f.start + f.left + (i - 0.5) * f.step
            local list = T.ActiveAurasAt(f, kind, at)
            if list then
                local activeTxt = #list > 0 and T.CapListText(table.concat(list, ", "), 10, 140) or "None"
                T.Paint(ui.headline, "Active " .. (kind == "buff" and "buffs" or "debuffs") .. " at " .. T.Clock(at - f.start, f.precise) .. "  ·  " .. activeTxt, p.ink)
            else
                T.Paint(ui.headline, "Interval bars require a new recording · Showing aggregate pull uptime", p.muted)
            end
            fn.Highlight(i, e)
            return
        end
        st.auraCursor:Hide()
        if st.extra:IsShown() then
            local signals = f.signals[i]
            local names = {}
            if signals then
                for id, counts in pairs(signals) do
                    names[#names+1] = (m.spells[id] and m.spells[id].name or "#" .. id) .. ": " .. T.Procs(counts)
                end
                table.sort(names)
            end
            T.Paint(ui.procs, f.exact and ("Your procs in interval  ·  " .. (#names > 0 and table.concat(names, "   /   ") or "No signal recorded")) or "", p.muted)
        end
        if bm == 2 and f.exact then
            fn.FocusReport(e)
            fn.PaintLog(i, selected, stay)
            fn.Highlight(i, e)
        elseif st.report:IsShown() then
            fn.FocusReport(e); fn.Highlight(i, e)
            return
        else
            fn.PaintLog(i, selected, stay)
            fn.Highlight(i, e)
        end
        if not e then
            T.Paint(ui.headline, "No " .. titles[f.tab]:lower() .. " in this interval", p.muted)
            ui.detail:SetText(""); ui.totals:SetText(""); ui.effects:SetText(""); ui.stats:SetText("")
            return
        end
        if not f.exact then
            T.Paint(ui.headline, "Biggest raw hit only. This recording has no individual hit history.", p.muted)
            return
        end
        local spell, school = m.spells[e.id], DamageSchool(e.school)
        local spellName = spell and spell.name or ("Spell #" .. tostring(e.id))
        local sourceLabel = f.names[1][e.source] or T.SourceLabel(m, e.source)
        local label
        if e.miss then
            label = fmt("%s   %s   %s   ·   %s", T.Clock(e.t, f.precise), T.MissLabel(e.miss), spellName, sourceLabel)
        else
            label = fmt("%s   %s%s   %s   ·   %s", T.Clock(e.t, f.precise), Comma(e.raw), e.crit and " crit" or "", spellName, sourceLabel)
        end
        if f.tab == 5 and f.exact then
            local dstKey = (e.power ~= nil) and e.power or -1
            label = label .. "  >  " .. (f.names[2][dstKey] or "Resource")
        elseif f.exact then
            label = label .. "  >  " .. (e.target and (f.names[2][e.target] or e.target) or "Unknown")
        elseif e.target then
            label = label .. "  >  " .. (f.names[2][e.target] or e.target)
        end
        T.Paint(ui.headline, label, p.ink)
        if e.miss then
            ui.headline:SetTextColor(unpack(T.MISS_WARN[tostring(e.miss):upper()] and p.warn or p.danger))
        elseif school then ui.headline:SetTextColor(school.r, school.g, school.b) end
        if not st.extra:IsShown() then return end
        local _, periodic, origin = Meter.ProcSource(e.id)
        local info
        if e.miss then
            info = fmt("%s  ·  %s  ·  Avoided (%s)", origin or (spell and spell.kind or "Attack"), school and school.name or "Unknown school", T.MissLabel(e.miss))
        elseif f.tab == 5 then
            local pInfo = Meter.POWER_TYPES and e.power ~= nil and Meter.POWER_TYPES[e.power]
            local pName = (pInfo and pInfo.name) or "Resource"
            info = fmt("%s  ·  %s  ·  %s  ·  Gained %s", origin or (spell and spell.kind or "Resource"), pName,
                (e.tick or periodic) and "Periodic" or "Direct", Comma(e.effective or e.raw or 0))
        else
            info = fmt("%s  ·  %s  ·  %s  ·  Raw %s  ·  Effective %s  ·  %s %s", origin or (spell and spell.kind or "Attack"), school and school.name or "Unknown school",
                (e.tick or periodic) and "Periodic" or "Direct", Comma(e.raw), Comma(e.effective), (f.tab == 3 or f.tab == 4) and "Overheal" or "Overkill", Comma(e.raw-e.effective))
            if e.resisted then info = info .. "  ·  Resisted " .. Comma(e.resisted) end
            if e.blocked then info = info .. "  ·  Blocked " .. Comma(e.blocked) end
            if e.absorbed then info = info .. "  ·  Absorbed " .. Comma(e.absorbed) end
        end
        T.Paint(ui.detail, info, p.ink)
        local s, proc = f.byID[e.id], f.procs[e.id]
        local text
        if s and f.tab == 5 then
            text = fmt("Visible range  ·  %s  ·  %s total  ·  Ticks: %d", spellName, Comma(s.total), s.hits)
        elseif s then
            text = fmt("Visible range  ·  %s  ·  %s total  ·  Hits: %d  ·  Crits: %d (%.1f%%)", spellName, Comma(s.total), s.hits, s.crits, 100*s.crits/s.hits)
        else
            text = fmt("Visible range  ·  %s  ·  0 %s", spellName, f.tab == 5 and "ticks" or "hits")
        end
        local avRec = f.avoid and f.avoid.bySpell[e.id]
        if avRec and avRec.total > 0 then
            local avLine = T.AvoidSpellLine(avRec)
            if avLine then text = text .. "  ·  " .. avLine end
        end
        if f.tab == 1 and proc then text = text .. "  ·  Your procs: " .. T.Procs(proc) end
        T.Paint(ui.totals, text, p.ink)
        local buffs, warnCap
        if e.effects and e.effects ~= 0 and m.trace and m.trace.effects and m.trace.effects[e.effects] then
            buffs = T.CapListText(m.trace.effects[e.effects], 16, 280)
        else
            local fb = T.ActiveAurasAt(f, "buff", f.start + e.t)
            if fb and #fb > 0 then
                buffs = T.CapListText(table.concat(fb, ", "), 16, 280)
            elseif e.effects == 0 then
                buffs, warnCap = "Snapshot limit reached (256)", true
            elseif (f.tab == 1 or f.tab == 3) and e.source and m and m.player and e.source ~= m.player and not e.effects then
                buffs = "Not recorded for pets/raidmates"
            else
                buffs = "None recorded"
            end
        end
        local debuffTxt = ""
        if e.debuffs and e.debuffs ~= 0 and m.trace and m.trace.debuffs and m.trace.debuffs[e.debuffs] then
            debuffTxt = "  ·  Target debuffs: " .. T.CapListText(m.trace.debuffs[e.debuffs], 16, 280)
        else
            local fb = T.ActiveAurasAt(f, "debuff", f.start + e.t)
            if fb and #fb > 0 then
                debuffTxt = "  ·  Target debuffs: " .. T.CapListText(table.concat(fb, ", "), 16, 280)
            elseif e.debuffs == 0 then
                debuffTxt, warnCap = "  ·  Target debuffs: Snapshot limit reached (256)", true
            end
        end
        T.Paint(ui.effects, "Your active effects  ·  " .. buffs .. debuffTxt, warnCap and p.warn or p.muted)
        local sample = (e.ap and "AP " .. Comma(e.ap) .. "  ·  " or "") .. (e.sp and "Max spell power " .. Comma(e.sp) .. "  ·  " or "")
        T.Paint(ui.stats, sample .. "Effects and sampled stats show context, not proven damage multipliers.  ~ = estimated.", p.muted)
    end

    function fn.Cycle(dir)
        if st.auras:IsShown() then return fn.ScrollAuras(dir * #st.auraRows) end
        if st.report:IsShown() and not st.log:IsShown() then return fn.ScrollReport(dir * #st.reportRows) end
        local n = T.LogCount(f)
        if n == 0 then return end
        local cur = T.LogPosOf(f, f.selected)
        local pos = ((cur or (dir > 0 and 0 or 1))-1+dir) % n + 1
        local k = T.LogIdxAt(f, pos)
        local e = k and f.logEntries[k]
        if not e then return end
        if f.pin then f.pin, f.pinRow = e.bin and f.left+(e.bin-1)*f.step or e.t, k end
        fn.Inspect(fn.Slot(e), k)
    end

    st.prevCycle = fn.Button(st.chart, 656, 384, 28, 22, "<<", function() fn.Cycle(-1) end)
    st.nextCycle = fn.Button(st.chart, 840, 384, 30, 22, ">>", function() fn.Cycle(1) end)
    fn.AttachTip(st.prevCycle, function()
        return st.report:IsShown() and not st.log:IsShown() and "Previous 6 rows" or "Previous hit"
    end)
    fn.AttachTip(st.nextCycle, function()
        return st.report:IsShown() and not st.log:IsShown() and "Next 6 rows" or "Next hit"
    end)

    function fn.UnderCursor(i)
        local bucket = f.hits[i]
        if not bucket then return end
        if f.combined then return bucket.best end
        local best, distance = bucket.best, 8
        local y = select(2, GetCursorPosition()) / st.plot:GetEffectiveScale() - st.plot:GetBottom()
        for j = f.offset+1, min(#f.series, f.offset+#colors) do
            local s = f.series[j]
            if s.strongest[i] then
                local diff = abs(y - (s[i] or 0) * st.pixelsPerUnit)
                if diff < distance then best, distance = s.strongest[i], diff end
            end
        end
        return best
    end

    function fn.Hover()
        if f.drag and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            f.drag = nil; st.brush:Hide()
        end
        if f.drag then
            local x = fn.MouseX()
            local width = abs(x - f.drag) * PW
            if width >= 4 then
                T.Place(st.brush, st.plot, min(f.drag, x)*PW, 0, width, f.plotH or PH)
                st.brush:Show()
            else st.brush:Hide() end
            return
        end
        if f.pin then return end
        local i = min(f.count, floor(fn.MouseX()*f.count)+1)
        local selected = fn.UnderCursor(i)
        if i ~= f.index or f.selected ~= selected then fn.Inspect(i, selected) end
    end

    st.plot:SetScript("OnEnter", function(self)
        if T.Cfg().timelineAutoFreeze == true and not f.manualFrozen and not f.hoverFrozen then
            f.hoverFrozen = true
            fn.SyncFreeze()
        end
        self:SetScript("OnUpdate", fn.Hover); fn.Hover()
    end)
    st.plot:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        if f.hoverFrozen then
            f.hoverFrozen = false
            fn.SyncFreeze()
            if not f.manualFrozen and f.pending and f:IsShown() then
                local a = f.pending
                f:Refresh(a.rec, a.segment, a.palette, a.raw, a.face, a.bold, a.flags, true)
            end
        end
    end)
    st.plot:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then f.drag = fn.MouseX() end
    end)
    st.plot:SetScript("OnMouseUp", function(self, button)
        local start = f.drag
        f.drag = nil; st.brush:Hide()
        if button == "RightButton" then return fn.Close(self, button) end
        if start then
            local x, span = fn.MouseX(), f.right-f.left
            local width = abs(x-start)
            if width * PW >= 4 then
                if span > fn.MinimumSpan() then fn.Window(max(fn.MinimumSpan(), span*width), f.left + min(start,x)*span) end
                return
            end
        end
        if f.pin then
            f.pin, f.pinRow = nil, nil
            fn.Hover()
        else
            fn.Hover(); f.pin, f.pinRow = f.left + (f.index-1)*f.step, f.selected
        end
        fn.Inspect(f.index, f.selected)
    end)

    function fn.Curves()
        local p, cfg = f.palette, T.Cfg()
        local ph, cs = f.plotH or PH, T.CurveStyle(cfg)
        local isTotal = f.combined or (f.fullBackfill and not f.hasBinSpells)
        local high, best, biggest = 0, nil, -1
        f.offset = 0
        local first, last = 1, min(#colors, #f.series)
        T.Paint(st.all.label, f.filters[3] and "Show all" or f.combined and "Split by ability" or "Combine abilities", p.accent)
        if isTotal then first, last = 1, 1 end
        for i = first, last do
            local s = isTotal and f.sum or f.series[i]
            for j = 1, f.count do
                local amount = s[j] or 0
                if amount > high then high = amount end
                if s[j] and amount > biggest then biggest, best = amount, j end
            end
        end
        if f.cmp and f.cmpSum then
            for j = 1, f.count do
                local amount = f.cmpSum[j] or 0
                if amount > high then high = amount end
            end
        end
        st.pixelsPerUnit = ph / max(1, high)
        T.Paint(ui.peakLabel, "Peak  " .. fn.FmtNum(high), p.ink)
        for i = 0, 4 do
            T.Paint(st.ticks[i], T.Clock(f.left + (f.right-f.left)*i/4, f.precise), p.muted)
            T.Paint(st.levels[i], i == 4 and "" or fn.FmtNum(high*(4-i)/4), p.muted)
        end
        local showGrid = cfg.timelineGridlines ~= false
        for i = 0, 4 do if showGrid then st.hgrids[i]:Show() else st.hgrids[i]:Hide() end end
        for i = 1, 3 do if showGrid then st.vgrids[i]:Show() else st.vgrids[i]:Hide() end end

        fn.DrawAuraBands()
        f.fillUsed = 0
        local dx = PW/f.count
        if cs == 3 and (isTotal or f.series[1]) then
            local fs = isTotal and f.sum or f.series[1]
            local fc = isTotal and p.accent or colors[1]
            for j = 1, f.count do
                local val = fs[j] or 0
                if val > 0 then
                    T.FillCol(f, st.plot, (j - 1) * dx, dx, ph - val * st.pixelsPerUnit, fc, .16)
                end
            end
        end
        for i = f.fillUsed + 1, #f.fills do f.fills[i]:Hide() end

        f.used = 0
        if f.cmp and f.cmpSum then
            local prev
            for j = 1, f.count do
                local y = ph - (f.cmpSum[j] or 0) * st.pixelsPerUnit
                if j == 1 and f.cmpSum[j] then T.Stroke(f, st.plot, 0, dx/2, y, y, T.CMP_COLOR, 2) end
                if prev and (prev < ph or y < ph) then T.Stroke(f, st.plot, (j-1.5)*dx, dx, prev, y, T.CMP_COLOR, 2) end
                if j == f.count and f.cmpSum[j] then T.Stroke(f, st.plot, PW-dx/2, dx/2, y, y, T.CMP_COLOR, 2) end
                prev = y
            end
        end
        local strokePx = cs == 2 and 3 or 2
        for i = first, last do
            local s = isTotal and f.sum or f.series[i]
            local color = colors[f.combined and 1 or i]
            local prev
            for j = 1, f.count do
                local y = ph - (s[j] or 0) * st.pixelsPerUnit
                if j == 1 and s[j] then T.Stroke(f, st.plot, 0, dx/2, y, y, color, strokePx) end
                if prev and (prev < ph or y < ph) then T.Stroke(f, st.plot, (j-1.5)*dx, dx, prev, y, color, strokePx) end
                if j == f.count and s[j] then T.Stroke(f, st.plot, PW-dx/2, dx/2, y, y, color, strokePx) end
                prev = y
            end
        end
        for i = f.used+1, #f.lines do f.lines[i]:Hide() end
        return best or 1
    end

    function fn.Markers(stop)
        local p, part, rec, cfg = f.palette, f.part, f.rec, T.Cfg()
        f.markCount = 0
        for i, sw in ipairs(st.swatches) do
            local on = T.LaneOn(cfg, markerLegend[i].key)
            sw:SetAlpha(on and 1 or .30)
            st.markKeys[i]:SetAlpha(on and 1 or .40)
        end
        local uptimeText, curMeleePct
        if part.meleeEnd and f.duration > 0 then
            local active = Meter.MeleeTime(part, f.start, stop)
            curMeleePct = active*100/f.duration
            uptimeText = fmt("Melee uptime  ·  %.1f%%  ·  %.2fs / %.2fs",
                curMeleePct, active, f.duration)
            if T.LaneOn(cfg, "timelineLaneUptime") then
                for _, bin in ipairs(rec.meter.timeline) do
                    if bin.pull == part.number and bin.meleeStart then fn.Mark(bin.meleeStart, bin.meleeEnd, -11, 2, p.accent) end
                end
            end
        else uptimeText = f.duration == 0 and "Instant encounter" or "Melee uptime not recorded" end
        if f.cmp and (f.cmpSum or f.cmpMate) then
            local clbl = f.cmpMate and (f.cmpMate.name or "Mate") or ("#" .. (f.cmp.rec and f.cmp.rec.id or 0))
            local dmgPart
            if (f.cmpTotal or 0) > 0 then
                local pct = (f.total - f.cmpTotal) * 100 / f.cmpTotal
                local chWord = f.tab == 5 and "gain" or ((f.tab == 3 or f.tab == 4) and "heal" or "dmg")
                dmgPart = fmt("vs %s: %+.1f%% %s", clbl, pct, chWord)
            else
                dmgPart = fmt("vs %s: %s vs 0", clbl, fn.FmtNum(f.total))
            end
            if curMeleePct and f.cmpMeleePct then
                uptimeText = fmt("%s  ·  %s  ·  Uptime %.1f%% vs %.1f%% (%+.1f%%)",
                    uptimeText, dmgPart, curMeleePct, f.cmpMeleePct, curMeleePct - f.cmpMeleePct)
            else
                uptimeText = uptimeText .. "  ·  " .. dmgPart
            end
        end
        T.Paint(ui.uptime, uptimeText, p.muted)
        if T.LaneOn(cfg, "timelineLaneBurst") then
            for _, w in ipairs(rec.burstWindows or {}) do fn.Mark(w.startT, w.endT or stop, -8, 2, BURST_COLOR) end
        end
        if T.LaneOn(cfg, "timelineLaneCDs") and f.majorCDs then
            for _, w in ipairs(f.majorCDs) do fn.Mark(w.startT, w.endT or stop, -5, 2, T.MAJOR_CD) end
        end
        local surv = rec.farming and rec.farming.survivability
        if surv then
            if T.LaneOn(cfg, "timelineLaneNearDeath") then
                for _, e in ipairs(surv.nearDeathEvents) do fn.Mark(e.t, nil, -2, 2, p.warn) end
            end
            if T.LaneOn(cfg, "timelineLaneDeath") then
                for _, e in ipairs(surv.deathEvents) do fn.Mark(e.t, nil, -2, 2, p.danger) end
            end
        end
        for i = f.markCount+1, #st.marks do st.marks[i]:Hide() end
    end

    function fn.LayoutBottom(split)
        local colKey = split and "split" or (T.Cfg().timelineCols or "2,3,4,5,6,7,8")
        if f.appliedSplit == split and f.appliedCols == colKey then return end
        f.appliedSplit, f.appliedCols = split, colKey
        local pixel = f.pixel or 1
        if split then
            T.Place(st.report, st.chart, 14, 410, 420, 140)
            T.Place(st.log, st.chart, 446, 410, 424, 140)
            ui.noRows:SetWidth(420); ui.noEvents:SetWidth(424)
            local rShow, rx = {}, 0
            for _, spec in ipairs(T.SPLIT_REPORT_COLS) do rShow[spec[1]] = {rx, spec[2]}; rx = rx + spec[2] end
            for j, hdr in ipairs(st.reportHeaders) do
                local s = rShow[j]
                if s then
                    T.Place(hdr, st.report, s[1], 0, s[2], 20)
                    T.Place(hdr.label, hdr, 5, 0, s[2]-10, 20)
                    hdr:Show()
                else hdr:Hide() end
            end
            for i, row in ipairs(st.reportRows) do
                local y = floor(i*20/pixel+.5)*pixel
                T.Place(row, st.report, 0, y, 420, 20)
                for j, cell in ipairs(row.cells) do
                    local s = rShow[j]
                    if s then T.Place(cell, row, s[1]+5, 0, s[2]-10, 20); cell:Show() else cell:Hide() end
                end
            end
            local lShow, lx = {}, 0
            for _, spec in ipairs(T.SPLIT_LOG_COLS) do lShow[spec[1]] = {lx, spec[2]}; lx = lx + spec[2] end
            for j, hdr in ipairs(st.headers) do
                local s = lShow[j]
                if s then
                    T.Place(hdr, st.log, s[1]+5, 0, s[2]-10, 20)
                    hdr:Show()
                else hdr:Hide() end
            end
            for i, row in ipairs(st.logRows) do
                local y = floor(i*20/pixel+.5)*pixel
                T.Place(row, st.log, 0, y, 424, 20)
                for j, cell in ipairs(row.cells) do
                    local s = lShow[j]
                    if s then T.Place(cell, row, s[1]+5, 0, s[2]-10, 20); cell:Show() else cell:Hide() end
                end
            end
        else
            local totalW = W - 28
            T.Place(st.report, st.chart, 14, 410, totalW, 140)
            T.Place(st.log, st.chart, 14, 410, totalW, 140)
            ui.noRows:SetWidth(totalW); ui.noEvents:SetWidth(totalW)
            local activeList, activeMap = T.ActiveCols()
            if f.sort ~= 1 and not activeMap[f.sort] then f.sort = activeList[2] or 1 end
            local rightSum = 0
            for k = 2, #activeList do rightSum = rightSum + columns[activeList[k]][2] end
            local minName = 150
            local scale = rightSum > (totalW - minName) and ((totalW - minName) / rightSum) or 1
            local rShow, usedRight = {}, 0
            for k = #activeList, 2, -1 do
                local idx = activeList[k]
                local cw = max(38, floor(columns[idx][2] * scale + .5))
                usedRight = usedRight + cw
                rShow[idx] = {totalW - usedRight, cw}
            end
            local nameW = max(110, totalW - usedRight)
            f.nameColW = nameW
            rShow[1] = {0, nameW}
            for j, hdr in ipairs(st.reportHeaders) do
                local s = rShow[j]
                if s then
                    T.Place(hdr, st.report, s[1], 0, s[2], 20)
                    T.Place(hdr.label, hdr, 5, 0, max(8, s[2]-10), 20)
                    hdr:Show()
                else hdr:Hide() end
            end
            for i, row in ipairs(st.reportRows) do
                local y = floor(i*20/pixel+.5)*pixel
                T.Place(row, st.report, 0, y, totalW, 20)
                for j, cell in ipairs(row.cells) do
                    local s = rShow[j]
                    if s then T.Place(cell, row, s[1]+5, 0, max(8, s[2]-10), 20); cell:Show() else cell:Hide() end
                end
            end
            local lx = 0
            for j, fld in ipairs(logFields) do
                T.Place(st.headers[j], st.log, lx+5, 0, fld[2]-10, 20)
                st.headers[j]:Show(); lx = lx + fld[2]
            end
            for i, row in ipairs(st.logRows) do
                local y = floor(i*20/pixel+.5)*pixel
                T.Place(row, st.log, 0, y, totalW, 20)
                lx = 0
                for j, fld in ipairs(logFields) do
                    T.Place(row.cells[j], row, lx+5, 0, fld[2]-10, 20)
                    row.cells[j]:Show(); lx = lx + fld[2]
                end
            end
        end
    end

    function fn.ApplyLayout()
        local cm = T.ChartMode()
        local hud = cm == 2
        local py, ph = hud and T.HUD_Y or Y, hud and T.HUD_PH or PH
        f.plotH = ph
        if f.appliedMode ~= cm then
            f.appliedMode = cm
            if f:IsShown() then
                local left, bottom, h = f:GetLeft(), f:GetBottom(), f:GetHeight()
                if left and bottom and h then
                    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bottom + h)
                end
            end
            if hud and st.extra:IsShown() then fn.SetDetails(false) end
            f:SetHeight(hud and T.HUD_H or (st.extra:IsShown() and H or COMPACT))
            T.Place(ui.empty, f, 16, hud and (T.HUD_H/2 + 2) or (COMPACT/2 - 16), W-32, 32)
            T.Place(st.plot, st.chart, X, py, PW, ph)
            T.Place(st.markerBand, st.chart, X, py - 12, PW, 12)
            local lyOff = hud and 28 or 0
            for i, item in ipairs(markerLegend) do
                T.Place(st.swatches[i], st.chart, item.x, 119 - lyOff, 10, 3)
                T.Place(st.markKeys[i], st.chart, item.x + 13, 114 - lyOff, item.w, 14)
            end
            T.Place(ui.mode, st.chart, 318, 113 - lyOff, ui.mode:GetWidth(), 16)
            T.Place(st.retained, st.chart, 410, 112 - lyOff, 80, 18)
            T.Place(ui.range, st.chart, 494, 113 - lyOff, 140, 16)
            T.Place(ui.peakLabel, st.chart, 640, 113 - lyOff, 108, 16)
            T.Place(st.panLeft, st.chart, 754, 112 - lyOff, 26, 18)
            T.Place(st.panRight, st.chart, 783, 112 - lyOff, 26, 18)
            T.Place(st.zoomOut, st.chart, 815, 112 - lyOff, 26, 18)
            T.Place(st.zoomIn, st.chart, 844, 112 - lyOff, 26, 18)
            for i = 0, 4 do
                local tx = i == 0 and X or (i == 4 and (X + PW - 74) or (X + i * PW / 4 - 37))
                T.Place(st.ticks[i], st.chart, tx, py + ph + (hud and 2 or 4), 74, 16)
                local gy = i * ph / 4
                local ly = i == 4 and (ph - 14) or (gy + 2)
                T.Place(st.levels[i], st.plot, 5, ly, 84, 13)
                T.Place(st.hgrids[i], st.plot, 0, gy, PW, 1)
            end
            for i = 1, 3 do
                T.Place(st.vgrids[i], st.plot, i * PW / 4, 0, 1, ph)
            end
            if hud then
                T.Place(ui.interval, st.chart, 14, 272, 640, 18)
                T.Place(ui.cursorLabel, st.chart, 668, 272, 70, 18)
                T.Place(ui.here, st.chart, 742, 272, 128, 18)
            else
                T.Place(ui.interval, st.chart, 14, 384, 440, 22)
                T.Place(ui.cursorLabel, st.chart, 458, 384, 70, 22)
                T.Place(ui.here, st.chart, 532, 384, 114, 22)
            end
        end
        if f.palette then
            for i, b in ipairs(st.chartBtns) do fn.Active(b, cm == i, f.palette, f.palette.chrome) end
        end
    end

    function fn.Active(b, active, p, inactiveFill)
        b.fillColor = active and p.buttonSelected or (inactiveFill or p.field)
        b.borderColor = p.outline
        b.restAlpha = 0
        b.hoverAlpha = .30
        fn.ButtonBorder(b, false)
        if b.underline then
            if active then
                b.underline:SetTexture(unpack(p.accent))
                b.underline:Show()
            else
                b.underline:Hide()
            end
        end
        T.Paint(b.label, b.caption, active and p.accent or (inactiveFill and p.muted or p.ink))
    end

    function fn.ReportView()
        local p, cm, bm = f.palette, T.ChartMode(), T.BottomMode()
        local hud = cm == 2
        local effBm = (not hud and f.exact) and bm or 1
        local split = not hud and effBm == 2
        if hud then
            st.all:Hide(); st.clear:Hide(); st.fullFight:Hide(); ui.uptime:Hide(); st.avoidBtn:Hide(); st.capBadge:Hide()
            for _, b in ipairs(st.filters) do b:Hide() end
            for _, b in ipairs(st.views) do b:Hide() end
            st.splitBtn:Hide(); ui.summary:Hide(); ui.counter:Hide()
            st.prevCycle:Hide(); st.nextCycle:Hide()
            st.report:Hide(); st.log:Hide(); st.auras:Hide(); st.auraCursor:Hide(); st.splitDiv:Hide()
            ui.headline:Hide(); st.toggle:Hide()
            if st.extra:IsShown() then fn.SetDetails(false) end
            f.report = nil
            return
        end
        ui.uptime:Show(); ui.summary:Show(); ui.counter:Show()
        local av = f.avoid
        local hasAvoid = f.exact and av and (av.total > 0 or av.partialBlock > 0 or av.partialResist > 0)
        local showAvoid = hasAvoid or f.avoidOnly
        local ci = T.CapInfo(f)
        f.capInfo = ci
        if ci then
            local capTxt
            if ci.capHits > 0 then
                capTxt = ci.hasOverflow and fmt("[CAP %d · +HP]", ci.capHits) or fmt("[CAP %d]", ci.capHits)
            else
                capTxt = fmt("Real HP: %s vs %s", fn.FmtNum(ci.rh.dropped), fn.FmtNum(ci.rh.logged))
            end
            st.capBadge.caption = capTxt
            st.capBadge.fillColor = p.field
            st.capBadge.borderColor = p.warn
            st.capBadge.restAlpha = .40
            st.capBadge.hoverAlpha = .65
            fn.ButtonBorder(st.capBadge, false)
            T.Paint(st.capBadge.label, capTxt, p.warn)
            if showAvoid then
                T.Place(st.capBadge, st.chart, 482, 332, 150, 18)
                st.capBadge.label:SetWidth(150)
            else
                T.Place(st.capBadge, st.chart, 694, 332, 176, 18)
                st.capBadge.label:SetWidth(176)
            end
            st.capBadge:Show()
        else
            st.capBadge:Hide()
        end
        if showAvoid then
            local avTxt = T.AvoidSummary(av, 3)
            st.avoidBtn.caption = avTxt and ("Avoided: " .. avTxt) or "Avoided: 0"
            st.avoidBtn.fillColor = f.avoidOnly and p.field or p.button
            st.avoidBtn.borderColor = f.avoidOnly and p.warn or p.outline
            st.avoidBtn.restAlpha = f.avoidOnly and .45 or 0
            st.avoidBtn.hoverAlpha = f.avoidOnly and .65 or .30
            fn.ButtonBorder(st.avoidBtn, false)
            T.Paint(st.avoidBtn.label, st.avoidBtn.caption, p.warn)
            st.avoidBtn:Show()
            ui.uptime:SetWidth(ci and 460 or 620)
        else
            st.avoidBtn:Hide()
            ui.uptime:SetWidth(ci and 672 or (W-28))
        end
        if not f.section or f.section < 1 or f.section > 6 then f.section = 3 end
        local auraMode = (f.section == 5 or f.section == 6) and effBm == 1
        local tableMode = f.section >= 1 and f.section <= 3 and effBm == 1
        if tableMode or auraMode then
            ui.counter:Hide(); st.prevCycle:Hide(); st.nextCycle:Hide()
        else
            ui.counter:Show(); st.prevCycle:Show(); st.nextCycle:Show()
        end
        ui.headline:Show()
        T.Place(ui.headline, st.chart, 14, 554, W - 130, 22)
        if f.exact and not auraMode and (split or not tableMode) then st.toggle:Show()
        else
            st.toggle:Hide()
            if st.extra:IsShown() then fn.SetDetails(false) end
        end
        if f.span then st.fullFight:Show() else st.fullFight:Hide() end
        if f.exact then
            st.all:Show()
            if next(f.filters) or f.avoidOnly then st.clear:Show() else st.clear:Hide() end
            for i, b in ipairs(st.filters) do
                b:Show()
                local label = f.filters[i] and (f.names[i][f.filters[i]] or "-") or b.caption
                if i == 2 and f.byName then label = label .. " (by name)" end
                T.Paint(b.label, label, f.filters[i] and p.accent or p.ink)
            end
            st.splitBtn:Show(); fn.Active(st.splitBtn, bm == 2, p, p.sheet)
        else
            if f.hasBinSpells then st.all:Show() else st.all:Hide() end
            if next(f.filters) then st.clear:Show() else st.clear:Hide() end
            st.splitBtn:Hide()
            for _, b in ipairs(st.filters) do b:Hide() end
        end
        do
            local bx = 14
            for i, b in ipairs(st.views) do
                local bw = T.SECTION_WIDTHS[i]
                T.Place(b, st.chart, bx, 356, bw, 24)
                b:Show(); fn.Active(b, effBm == 1 and f.section == i, p, p.sheet)
                bx = bx + bw + 4
            end
        end
        T.Place(st.splitBtn, st.chart, 484, 356, 50, 24)
        local parts = {}
        if f.seconds then parts[#parts+1] = fn.FmtNum(f.total/f.seconds) .. " " .. rates[f.tab] end
        if f.exact then
            local hc = f.hitCount or 0
            parts[#parts+1] = Comma(hc) .. (hc == 1 and " hit" or " hits")
        end
        if f.cmp and (f.cmpSum or f.cmpMate) and f.seconds and (f.cmpDps or 0) > 0 then
            local curRate = f.total / f.seconds
            parts[#parts+1] = fmt("vs %s (%+.1f%%)", fn.FmtNum(f.cmpDps), (curRate - f.cmpDps) * 100 / f.cmpDps)
        end
        local text = #parts > 0 and table.concat(parts, "  ·  ") or ""
        T.Paint(ui.summary, f.unrecorded and "No hit log in range" or text, p.ink)
        fn.LayoutBottom(split)
        if split then
            st.auras:Hide(); st.auraCursor:Hide()
            st.report:Show(); st.log:Show()
            st.splitDiv:SetTexture(p.outline[1], p.outline[2], p.outline[3], .20)
            st.splitDiv:Show()
            local savedSec = f.section
            f.section = 3
            T.Breakdown(f); T.SortReport(f)
            f.section = savedSec
            fn.PaintReport()
            T.Paint(ui.headline, f.byName and "Same-name targets merged in this recording" or "", p.muted)
        elseif auraMode then
            f.report = nil
            st.splitDiv:Hide()
            st.report:Hide(); st.log:Hide()
            st.auras:Show()
            T.BuildAuraRows(f, f.section == 5 and "buff" or "debuff")
            fn.PaintAuras()
        elseif tableMode then
            st.auras:Hide(); st.auraCursor:Hide()
            st.splitDiv:Hide()
            st.log:Hide(); st.report:Show()
            T.Breakdown(f); T.SortReport(f); fn.PaintReport()
            T.Paint(ui.headline, f.byName and "Same-name targets merged in this recording" or "", p.muted)
        else
            f.report = nil
            st.auras:Hide(); st.auraCursor:Hide()
            st.splitDiv:Hide()
            st.report:Hide(); st.log:Show()
        end
    end

    function f:Draw(resolvedFocus)
        local rec, segment, p = self.rec, self.segment, self.palette
        local m = rec and rec.meter
        local bins = m and m.timeline
        local inspecting = T.IsUserInspecting(self)
        local focus = resolvedFocus or T.ResolveFocus(self, rec, segment, inspecting)
        if self.part ~= focus then
            if self.cmp and self.cmp.kind == "mate" then self.cmp = nil end
            self.pinnedAuras, self.auraOffset = nil, 0
            if self.part and focus and inspecting then
                self.part = focus
            else
                fn.Reset()
                self.part = focus
            end
        end
        fn.ApplyLayout()
        if not focus then
            st.chart:Hide(); st.pick:Hide(); st.cmpPick:Hide(); st.plot:SetScript("OnUpdate", nil)
            st.markerBand:SetScript("OnUpdate", nil); fn.LeaveTip(st.markerBand)
            T.Paint(ui.empty, segment and "No timeline for this pull" or rec and rec.finalized and "No timeline recorded for this run"
                or "Waiting for a boss or training dummy", p.muted)
            self.dirtyKey = T.DirtyKey(self, rec, nil, self.raw)
            return
        end
        st.chart:Show(); st.pick:Show(); st.cmpPick:Show(); ui.empty:SetText("")
        T.Paint(st.pick.label, T.PullName(focus), p.ink)
        local cmpText
        if self.cmp and self.cmp.kind == "mate" then
            cmpText = "vs " .. (self.cmp.name or "Mate")
        elseif self.cmp and self.cmp.rec then
            cmpText = "vs #" .. (self.cmp.rec.id or 0)
        else
            cmpText = "Compare"
        end
        T.Paint(st.cmpPick.label, cmpText, self.cmp and p.accent or p.ink)
        local start, stop = T.Bounds(rec, focus)
        self.start, self.duration = start, max(0, stop-start)
        if self.span and self.span >= self.duration then
            self.span, self.left = nil, 0
        elseif self.span then
            self.left = ns.Clamp(self.left, 0, max(0, self.duration - self.span))
        end
        self.right = self.left + (self.span or self.duration)
        if self.right >= self.duration - EPS then self.right = self.duration end
        local span = self.right-self.left
        self.precise = span > 0 and span < .1 - EPS
        local gran = T.Granularity()
        local resolution
        if m.trace and focus.hasTrace then
            if gran == 2 then resolution = .25
            elseif gran == 3 then resolution = .5
            elseif gran == 4 then resolution = 1.0
            else resolution = self.precise and .001 or span < .25 and .01 or self.span and .025 or .25 end
        else
            resolution = T.GRAN_STEPS[gran] and max(bins.step, T.GRAN_STEPS[gran]) or bins.step
        end
        self.count = min(72, max(1, ceil((span-EPS)/resolution)))
        self.step = span > 0 and span/self.count or .001
        T.Collect(self)
        T.BuildCompare(self)
        T.MajorCDWindows(self)
        T.Paint(ui.duration, T.Clock(self.duration, self.duration > 0 and self.duration < .1), p.muted)
        T.Paint(ui.range, self.span and (T.Clock(self.left, self.precise) .. " – " .. T.Clock(self.right, self.precise)) or "", p.accent)
        local coverage = not self.exact and "Summary only"
            or self.fullBackfill and ("Summary < " .. T.Clock(self.firstHit) .. " · Hits from " .. T.Clock(self.firstHit))
            or focus.traceGap and "Partial hits"
            or self.missing and ("Hits from " .. T.Clock(self.firstHit))
            or next(self.filters) and "Filtered"
            or (self.tab == 2 or self.tab == 4 or self.tab == 5) and "To you" or "Group + pets"
        if self.missing and self.firstHit > self.left + EPS and self.firstHit < self.duration then
            st.retained:Show(); ui.mode:SetWidth(90)
        else st.retained:Hide(); ui.mode:SetWidth(172) end
        local ph = self.plotH or PH
        if self.missing and self.firstHit > self.left and span > 0 then
            T.Place(st.gap, st.plot, 0, 0, PW*min(1, (self.firstHit-self.left)/span), ph)
            st.gap:SetTexture(p.warn[1], p.warn[2], p.warn[3], .09); st.gap:Show()
        else st.gap:Hide() end
        T.Paint(ui.mode, coverage .. "  ·  " .. (self.raw and "Raw" or "Effective"), self.partial and p.warn or p.muted)
        for i, b in ipairs(st.tabs) do
            fn.Active(b, i == self.tab, p, p.field)
            T.Paint(b.value, self.unrecorded and "-" or fn.FmtNum(self.totals[channels[i]] or 0), i == self.tab and p.accent or p.ink)
        end
        st.panLeft:SetAlpha(self.span and 1 or .4)
        st.panRight:SetAlpha(self.span and 1 or .4)
        local best = fn.Curves()
        fn.ReportView()
        fn.Markers(stop)
        local index = self.pin and T.Bucket(self, self.pin) or (st.plot:GetScript("OnUpdate") and min(self.count, floor(fn.MouseX()*self.count)+1)) or best
        if self.overRow and T.LogIdxAt(self, self.logOffset+self.overRow.position) and T.ChartMode() ~= 2 then fn.Browse(self.overRow)
        else
            self.overRow = nil
            fn.Inspect(index, self.pin and self.pinRow or st.plot:GetScript("OnUpdate") and fn.UnderCursor(index))
        end
        self.dirtyKey = T.DirtyKey(self, rec, focus, self.raw)
    end

    function f:SetTab(tab)
        if type(tab) == "number" and tab >= 1 and tab <= #channels then
            self.tab, self.filters, self.avoidOnly = tab, {}, false
            self.dirtyKey = nil
            fn.ClearSelection()
            if self.rec and self.palette and self:IsShown() then self:Draw() end
        end
    end

    function f:Refresh(rec, segment, palette, raw, face, bold, flags, force, initialTab)
        if type(initialTab) == "number" and initialTab >= 1 and initialTab <= #channels then
            self.tab, self.filters, self.avoidOnly = initialTab, {}, false
            fn.ClearSelection()
        elseif not self.tab or self.tab < 1 or self.tab > #channels then
            self.tab = 1
        end
        self.pending = {rec = rec, segment = segment, palette = palette, raw = raw, face = face, bold = bold, flags = flags}
        if self.frozen and self:IsShown() then return end

        local shown = self:IsShown()
        local styleChanged = self.palette ~= palette or self.face ~= face or self.bold ~= bold or self.flags ~= flags
        local recChanged = rec ~= self.rec
        local segChanged = segment ~= self.segment
        local rawChanged = self.raw ~= raw
        local inCombat = (InCombatLockdown and InCombatLockdown())
            or (UnitAffectingCombat and UnitAffectingCombat("player"))
            or (rec and not rec.finalized)
        local now = GetTime and GetTime() or 0
        if shown and not force and not styleChanged and not recChanged and not segChanged and not rawChanged and inCombat
            and self.lastRefresh and (now - self.lastRefresh) < COMBAT_THROTTLE then
            return
        end

        if recChanged then
            self.rec, self.segment, self.focus, self.cmp = rec, segment, nil, nil
            fn.Reset(); ns.ClosePicker(self)
        elseif segChanged then
            self.segment, self.focus = segment, nil
            if self.cmp and self.cmp.kind == "mate" then self.cmp = nil end
            if not T.IsUserInspecting(self) then fn.Reset() end
            ns.ClosePicker(self)
        end
        self.raw = raw

        if styleChanged then
            self.palette, self.face, self.bold, self.flags = palette, face, bold, flags
            fn.ApplyChrome()
            st.headerDiv:SetTexture(palette.outline[1], palette.outline[2], palette.outline[3], .18)
            st.pick.box:Set(palette.field, 1, palette.outline, 1, 0, ns.db.pixelSnap)
            st.pick.label:SetFont(face, 11, flags); st.pick.arrow:SetTextColor(unpack(palette.accent))
            st.cmpPick.box:Set(palette.field, 1, palette.outline, 1, 0, ns.db.pixelSnap)
            st.cmpPick.label:SetFont(face, 11, flags); st.cmpPick.arrow:SetTextColor(unpack(palette.accent))
            st.background:SetTexture(unpack(palette.field))
            st.brush:SetTexture(palette.accent[1], palette.accent[2], palette.accent[3], .22)
            for _, b in ipairs(st.filters) do
                b.box:Set(palette.field, 1, palette.outline, 1, 0, ns.db.pixelSnap)
                b.label:SetFont(face, 11, flags); b.arrow:SetTextColor(unpack(palette.accent))
            end
            for _, l in ipairs(st.texts) do l:SetFont(l.bold and bold or face, l.size, flags); ns.SetShadow(l) end
            for _, b in ipairs(st.buttons) do
                b.fillColor = palette.button
                b.borderColor = palette.outline
                b.restAlpha = 0
                b.hoverAlpha = .30
                fn.ButtonBorder(b, false)
                T.Paint(b.label, b.caption, palette.ink)
            end
            for _, b in ipairs(st.reportHeaders) do
                b.fillColor = palette.sheet
                fn.ButtonBorder(b, false)
            end
            for _, b in ipairs(st.auraHeaders) do
                b.fillColor = palette.sheet
                fn.ButtonBorder(b, false)
            end
            st.help.fillColor = palette.chrome
            fn.ButtonBorder(st.help, false)
            T.Paint(st.help.label, "?", palette.muted)
            st.gearBtn.fillColor = palette.chrome
            fn.ButtonBorder(st.gearBtn, false)
            T.Paint(st.gearBtn.label, "Cfg", palette.ink)
            st.closeBtn.fillColor = {.28, .08, .09}
            st.closeBtn.borderColor = palette.danger
            st.closeBtn.restAlpha = .35
            st.closeBtn.hoverAlpha = .85
            fn.ButtonBorder(st.closeBtn, false)
            T.Paint(st.closeBtn.label, "X", palette.danger)
            fn.UpdateFreezeBtn()
            if st.gear then fn.StyleGear() end
            local mcols = T.MarkerColors(palette)
            for i, sw in ipairs(st.swatches) do
                sw:SetTexture(unpack(mcols[i]))
                T.Paint(st.markKeys[i], markerLegend[i].label, palette.muted)
            end
            T.Paint(ui.cursorLabel, "At cursor", palette.muted)
            for i, cell in ipairs(st.headers) do T.Paint(cell, logFields[i][1], palette.muted) end
        else
            local cfg = T.Cfg()
            local gk = (cfg.meterGlassStyle ~= false and "1" or "0") .. ":" .. T.Opacity(cfg)
            if gk ~= self.glassKey then fn.ApplyChrome() end
        end

        local scale = min(1, (UIParent:GetWidth()-24)/W, (UIParent:GetHeight()-24)/H)
        if self.scale ~= scale then
            self.scale = scale
            self:SetScale(scale)
        end
        if not self.positioned then
            self.positioned = true
            fn.RestorePos()
        end
        local pixel = ns.Pixel(self, 1)
        if self.pixel ~= pixel then
            self.pixel = pixel
            local rw = (self.exact and T.BottomMode() == 2) and 420 or W-28
            local lw = (self.exact and T.BottomMode() == 2) and 424 or W-28
            for i, row in ipairs(st.logRows) do
                local y = floor(i*20/pixel+.5)*pixel
                T.Place(row, st.log, 0, y, lw, 20)
                T.Place(st.reportRows[i], st.report, 0, y, rw, 20)
                T.Place(st.auraRows[i], st.auras, 0, y, W - 28, 20)
            end
        end

        local titleText = rec and ("Timeline  ·  #" .. rec.id .. "  " .. (rec.zone or "")) or "Timeline"
        if titleText ~= self.titleText or styleChanged then
            self.titleText = titleText
            T.Paint(ui.title, titleText, palette.accent)
        end

        local focus = T.ResolveFocus(self, rec, segment, T.IsUserInspecting(self))
        local key = T.DirtyKey(self, rec, focus, raw)
        if shown and not force and not styleChanged and not recChanged and not segChanged and key == self.dirtyKey then
            return
        end
        self.lastRefresh = now
        self:Draw(focus)
    end

    return f
end
