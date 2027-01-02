local _, ns = ...
if not ns.active then return end
local Meter, Log, EH = ns.Trashed, ns.AutoCombatLog, ns.Ebonhold
local HUD, Comma, fmt = ns.TrashedSettings, EH.FormatComma, string.format

local C = {
    FOOT = 24,
    SHARE_GAP = 4,
    fonts = { [2] = "Fonts\\FRIZQT__.TTF", [3] = "Fonts\\ARIALN.TTF", [4] = "Fonts\\MORPHEUS.TTF", [5] = "Fonts\\skurri.ttf" },
    outlines = { [2] = "", [3] = "OUTLINE", [4] = "THICKOUTLINE" },
    origins = {
        Echo   = { 0.74, 0.56, 1.00 },
        Affix  = { 0.35, 0.84, 0.96 },
        Native = { 0.58, 0.64, 0.72 },
        Other  = { 0.92, 0.68, 0.30 },
    },
    schools = {
        [0]  = { name = "Mixed",    r = .12, g = .79, b = .72 },
        [1]  = { name = "Physical", r = .70, g = .76, b = .84 },
        [2]  = { name = "Holy",     r = 1,   g = .83, b = .14 },
        [4]  = { name = "Fire",     r = 1,   g = .34, b = .06 },
        [8]  = { name = "Nature",   r = .20, g = .82, b = .32 },
        [16] = { name = "Frost",    r = .12, g = .72, b = 1 },
        [32] = { name = "Shadow",   r = .62, g = .33, b = 1 },
        [64] = { name = "Arcane",   r = 1,   g = .32, b = .72 },
    },
    views = {
        { head = "Group", column = "Damage", rate = "DPS", personal = "My damage", tip = "Damage dealt by your group. Bosses excludes adds." },
        { field = "taken", incoming = true, head = "To you", column = "Taken", rate = "DTPS", personal = "Damage taken", tip = "Damage dealt to your group or to you by each attacker, including self-damage and hazards." },
        { field = "healing", heal = true, head = "Group", column = "Healing", rate = "HPS", personal = "My healing", tip = "Healing and absorb shields done to the group and its pets in combat." },
        { field = "received", incoming = true, heal = true, head = "To you", column = "Healing", rate = "HPS", personal = "Healing received", tip = "Healing you received in combat, including self-heals." },
        { field = "buffs", buffs = true, head = "Your buffs", column = "Active", rate = "Uptime", tip = "Your buff uptime during combat. Refreshes and overlapping stacks count once." },
        { report = "targets", head = "Enemy", column = "Damage", rate = "Share", tip = "Click an enemy for player damage, then a player for abilities. DPS runs from the first hit to death or pull end." },
        { report = "survival", head = "Your survival", column = "Amount", rate = "Share", tip = "Mitigation, self-healing and the five largest hits on you." },
        { report = "utility", head = "Spell stopped", column = "Action", rate = "Count", tip = "Successful group interrupts, dispels and steals. Hover to see who used what." },
        { report = "procs", head = "Effect", tip = "Your Echo and affix damage, excluding pets. Hover for procs per minute and how activations were counted." },
        { report = "damageType", head = "You + pets", column = "Damage", rate = "Share", tip = "Switch between school and origin. Each hit counts once in each breakdown." },
        { report = "absorbs", head = "Absorbs", column = "Absorbed", rate = "Share", tip = "Damage prevented by shields and absorbs. Click a player to inspect shield spells." },
        { report = "overheal", head = "Overhealing", column = "Overheal", rate = "OH %", tip = "Overhealing done by player and spell. Click a player to inspect spells." },
        { report = "debuffs", head = "Debuff", column = "Active", rate = "Uptime", tip = "Debuff uptime on hostile targets during combat." },
        { report = "cooldowns", head = "Cooldown", column = "Uses", rate = "Per min", tip = "Defensive and major raid cooldowns used." },
        { report = "avoidable", head = "Enemy spell", column = "Damage", rate = "Share", tip = "Enemy abilities by damage dealt. Click a spell to see which players got hit." },
        { report = "threat", head = "Threat", column = "Threat", rate = "%", tip = "Live threat against your current target." },
        { label = "Resources", title = "Resources", report = "resources", key = "meterShowResources", head = "Resources", column = "Gained", rate = "Rate", tip = "Mana, Rage, Energy, Runic Power and Focus gained by player and spell. Click a player to inspect spells." },
    },
    powerTypes = {
        [0] = { name = "Mana",        short = "Mana",  color = { .28, .62, 1 } },
        [1] = { name = "Rage",        short = "Rage",  color = { .95, .3,  .3 } },
        [2] = { name = "Focus",       short = "Focus", color = { 1,   .56, .25 } },
        [3] = { name = "Energy",      short = "Energy", color = { 1,  .86, .25 } },
        [5] = { name = "Runes",       short = "Runes", color = { .55, .78, .92 } },
        [6] = { name = "Runic Power", short = "Runic", color = { .24, .86, .95 } },
    },
    filters = HUD.soloFilters,
    targetFilters = {"All", "Skull", "Marked"},
    markTags = {"[Star]", "[Circle]", "[Diamond]", "[Tri]", "[Moon]", "[Square]", "[X]", "[Skull]"},
    diffStats = {"DPS", "Crit", "Avg hit"},
    scopes = {"Live", "Runs", "Pulls", "Bosses", "Timeline", "Records", "Deaths"},
    quickScopes = {"Live", "Pulls", "Bosses", "Timeline", "Records", "Deaths"},
    ratings = {"Similar", "Check", "Mismatch"},
    slots = {"Head", "Neck", "Shoulders", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Ring 1", "Ring 2", "Trinket 1", "Trinket 2", "Back", "Main hand", "Off hand", "Ranged", "Tabard"},
    classes = {"Mage", "Rogue", "Warrior", "Hunter", "Priest", "Druid", "Warlock", "Shaman", "Paladin", "Death Knight"},
    commands = {
        damage = 1, taken = 2, healing = 3, received = 4, buffs = 5,
        targets = 6, survival = 7, utility = 8, procs = 9, type = 10,
        absorbs = 11, overheal = 12, overhealing = 12, debuffs = 13,
        cooldowns = 14, cds = 14, avoidable = 15, enemyspells = 15, threat = 16,
        resources = 17, mana = 17, power = 17,
    },
    -- Maps HUD.secondViews index -> { metricIndex, page }
    secondMap = {
        { 1, "Live" },
        { 3, "Live" },
        { 2, "Live" },
        { 1, "Deaths" },
        { 8, "Live" },
        { 9, "Live" },
        { 11, "Live" },
        { 12, "Live" },
        { 13, "Live" },
        { 14, "Live" },
        { 15, "Live" },
        { 16, "Live" },
        { 17, "Live" },
    },
    reportTargets = {
        { label = "Copy for Discord", value = "DISCORD" },
        { label = "Report to Party", value = "PARTY" },
        { label = "Report to Raid", value = "RAID" },
        { label = "Report to Guild", value = "GUILD" },
        { label = "Report to Officer", value = "OFFICER" },
        { label = "Report to Say", value = "SAY" },
        { label = "Whisper Target", value = "WHISPER" },
    },
    reportChannels = {
        { label = "Discord", value = "DISCORD" },
        { label = "Party", value = "PARTY" },
        { label = "Raid", value = "RAID" },
        { label = "Guild", value = "GUILD" },
        { label = "Officer", value = "OFFICER" },
        { label = "Say", value = "SAY" },
        { label = "Whisper", value = "WHISPER" },
    },
    summaryParts = {},
}

local S = {
    preview = false,
    cfg = nil,
    savedSettings = nil,
    startView = nil,
    palette = nil,
    palSig = nil,
    face = nil,
    boldFace = nil,
    flags = "",
    hover = nil,
    dirty = false,
    elapsed = 0,
    timeline = nil,
    copyFrame = nil,
    reportModal = nil,
    quickSwitcher = nil,
    win1 = nil,
    win2 = nil,
    reportWin = nil,
    deathTip = nil,
}

local U, R, W = {}, {}, {}

-- ---------------------------------------------------------------------------
-- Core Utilities & Caching (Potato-PC safe)
-- ---------------------------------------------------------------------------

function U.Short(value)
    if not value then return "0" end
    return ns.FormatNumber(value, S.cfg and S.cfg.meterNumberFormat or 1)
end

function U.Percent(active, sec)
    return fmt("%.1f%%", sec and sec > 0 and 100 * active / sec or 0)
end

function U.Rate(amount, sec)
    return sec and sec > 0 and U.Short(amount / sec) or "instant"
end

function U.FormatDuration(sec)
    sec = sec or 0
    if sec >= 3600 then
        return fmt("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, math.floor(sec % 60))
    elseif sec >= 60 then
        return fmt("%d:%05.2f", math.floor(sec / 60), sec % 60)
    end
    return fmt("%.2fs", sec)
end

local function EnsureScanTip()
    if S.scanTip ~= nil then return S.scanTip or nil end
    local name = (ns.standalone and "Trashed" or ((ns.hostName or "TrashUI") .. "Trashed")) .. "SpellScanTip"
    local tip = CreateFrame("GameTooltip", name, UIParent, "GameTooltipTemplate")
    if tip and tip.SetOwner and tip.ClearLines and tip.NumLines then
        S.scanTip, S.scanTipName = tip, name
        return tip
    end
    S.scanTip = false
    return nil
end

local function ReadScanLines(tip, isUnitBuff)
    local prefix = S.scanTipName .. "TextLeft"
    local lines, n = {}, tip:NumLines() or 0
    local noiseFn = ns.Locale and ns.Locale.IsTooltipNoiseLine
    for i = 2, n do
        local fs = _G[prefix .. i]
        local txt = fs and fs.GetText and fs:GetText()
        if type(txt) == "string" then
            txt = txt:match("^%s*(.-)%s*$")
            if noiseFn then
                if txt ~= "" and not noiseFn(txt, isUnitBuff, n) then
                    lines[#lines + 1] = txt
                end
            else
                local isTag = (not txt:find("%s") and (n <= 2 or txt == "Tormented" or txt == "Magic" or txt == "Curse" or txt == "Disease" or txt == "Poison"))
                if txt ~= ""
                    and not isTag
                    and not txt:match("^Rank %d+$")
                    and not txt:match("remaining$")
                    and not txt:match("^Instant")
                    and not txt:match("^Passive$")
                    and not txt:match("^Channeled$")
                    and not txt:match("^Melee Range$")
                    and not txt:match("^%d[%d%.,%- ]*yd range$")
                    and not txt:match("^%d[%d%., ]*sec cast$")
                    and not txt:match("^%d[%d%., ]*[%a]+ cooldown$")
                    and not txt:match("^%d[%d%., ]*%%?%s*[Bb]?a?s?e?%s*Mana$")
                    and not txt:match("^%d+%s+Energy$")
                    and not txt:match("^%d+%s+Rage$")
                    and not txt:match("^%d+%s+Runic Power$") then
                    if not isUnitBuff or not txt:match("^%d[%d%., ]*[smhd]%s*$") then
                        lines[#lines + 1] = txt
                    end
                end
            end
        end
    end
    if tip.Hide then tip:Hide() end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

local function SaveBuffDesc(id, body)
    if not body then return end
    S.spellDesc = S.spellDesc or {}
    S.spellDesc[id] = body
    local store = ns.GetAccountStore and ns.GetAccountStore("meterBuffDescs", true)
    if store and not store[id] then
        local count = 0
        for _ in pairs(store) do count = count + 1; if count >= 500 then return end end
        store[id] = body
    end
end

function Meter.CaptureBuffDesc(id, buffIndex)
    if type(id) ~= "number" or id <= 0 or not buffIndex then return end
    S.buffDescSeen = S.buffDescSeen or {}
    if S.buffDescSeen[id] then return end
    local dirtyCleared = false
    local store = ns.GetAccountStore and ns.GetAccountStore("meterBuffDescs", false)
    if store and type(store[id]) == "string" and store[id] ~= "" then
        local body = store[id]
        if ns.Locale and ns.Locale.SanitizeBuffDesc then
            local clean, changed = ns.Locale.SanitizeBuffDesc(body)
            if changed then
                store[id] = clean
                if not clean then dirtyCleared = true end
            elseif not clean then
                dirtyCleared = true
            end
            body = clean
        end
        if body and body ~= "" then
            S.spellDesc = S.spellDesc or {}
            S.spellDesc[id] = body
            S.buffDescSeen[id] = true
            return
        end
    end
    local tip = EnsureScanTip()
    if not tip or not tip.SetUnitBuff then return end
    tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    if not pcall(tip.SetUnitBuff, tip, "player", buffIndex) then return end
    local body = ReadScanLines(tip, true)
    if body then
        if dirtyCleared and store and store[id] ~= nil then store[id] = nil end
        SaveBuffDesc(id, body)
        S.buffDescSeen[id] = true
    elseif not dirtyCleared then
        S.buffDescSeen[id] = true
    end
end

function U.SpellDescription(id)
    if type(id) ~= "number" or id <= 0 then return nil end
    S.spellDesc = S.spellDesc or {}
    if type(S.spellDesc[id]) == "string" then return S.spellDesc[id] end
    local dirtyCleared = false
    local store = ns.GetAccountStore and ns.GetAccountStore("meterBuffDescs", false)
    if store and type(store[id]) == "string" and store[id] ~= "" then
        local body = store[id]
        if ns.Locale and ns.Locale.SanitizeBuffDesc then
            local clean, changed = ns.Locale.SanitizeBuffDesc(body)
            if changed then
                store[id] = clean
                if not clean then dirtyCleared = true end
            elseif not clean then
                dirtyCleared = true
            end
            body = clean
        end
        if body and body ~= "" then
            S.spellDesc[id] = body
            return body
        end
    end
    -- Live buff check: reads AuraDescription directly if the buff is active right now.
    if type(UnitBuff) == "function" then
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, _, sid = UnitBuff("player", i)
            if not name then break end
            if sid == id then
                local tip = EnsureScanTip()
                if tip and tip.SetUnitBuff then
                    tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
                    tip:ClearLines()
                    if pcall(tip.SetUnitBuff, tip, "player", i) then
                        local body = ReadScanLines(tip, true)
                        if body then
                            if dirtyCleared and store and store[id] ~= nil then store[id] = nil end
                            SaveBuffDesc(id, body)
                            return body
                        end
                    end
                end
                break
            end
        end
    end
    if S.spellDesc[id] == false then return nil end
    local tip = EnsureScanTip()
    if not tip or not tip.SetHyperlink then
        if not dirtyCleared then S.spellDesc[id] = false end
        return nil
    end
    tip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    if not pcall(tip.SetHyperlink, tip, "spell:" .. id) then
        if not dirtyCleared then S.spellDesc[id] = false end
        return nil
    end
    local body = ReadScanLines(tip, false)
    if body then
        S.spellDesc[id] = body
        if dirtyCleared and store and store[id] ~= nil then store[id] = nil end
        return body
    end
    if not dirtyCleared then S.spellDesc[id] = false end
    return nil
end

function U.StripEscapes(text)
    if type(text) ~= "string" then return tostring(text or "") end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|H[^|]*|h([^|]*)|h", "%1")
    text = text:gsub("|T[^|]*|t", "")
    text = text:gsub("[\r\n]+", " ")
    text = text:gsub("[%z\1-\31\127]", " ")
    text = text:gsub("|", "")
    return text
end

function U.SafeChatLine(text)
    text = U.StripEscapes(text)
    if #text <= 250 then return text end
    local cut = 247
    while cut > 0 do
        local nb = text:byte(cut + 1)
        if nb and nb >= 128 and nb < 192 then
            cut = cut - 1
        else
            break
        end
    end
    while cut > 0 do
        local b = text:byte(cut)
        if b and b >= 192 then
            cut = cut - 1
        else
            break
        end
    end
    return text:sub(1, cut) .. "..."
end

function U.RGBSig(t)
    if type(t) ~= "table" then return "" end
    return fmt("%.3f,%.3f,%.3f", t[1] or 0, t[2] or 0, t[3] or 0)
end

function U.MeterPalette(cfg)
    cfg = cfg or S.cfg
    if not cfg then return ns.GetPalette() end
    local sig
    if cfg.meterTheme == 1 then
        local db = ns.db
        sig = "ui:" .. tostring(db and db.theme) .. ":" .. tostring(db and db.customAccent) .. ":" .. U.RGBSig(db and db.accentColor)
        if S.palette and S.palSig == sig then return S.palette end
        S.palette, S.palSig = ns.GetPalette(), sig
        return S.palette
    end
    local theme = ns.THEMES[cfg.meterTheme - 1]
    if theme then
        sig = "t:" .. theme.key
        if S.palette and S.palSig == sig then return S.palette end
        S.palette, S.palSig = ns.Palette(theme.key), sig
        return S.palette
    end
    sig = "c:" .. U.RGBSig(cfg.meterAccent) .. ":" .. U.RGBSig(cfg.meterBackground) .. ":" .. U.RGBSig(cfg.meterText)
    if S.palette and S.palSig == sig then return S.palette end
    local p = ns.Palette("graphite", cfg.meterAccent)
    p.sheet, p.ink = cfg.meterBackground, cfg.meterText
    S.palette, S.palSig = p, sig
    return p
end

-- A hybrid hit (e.g. Frostfire) has several school bits. Blend each mask once.
function U.DamageSchool(mask)
    if not mask or mask < 0 or mask > 127 then return end
    local cached = C.schools[mask]
    if cached then return cached end
    local name, r, g, b, n = nil, 0, 0, 0, 0
    for i = 0, 6 do
        local flag = 2 ^ i
        if math.floor(mask / flag) % 2 == 1 then
            local c = C.schools[flag]
            name = name and (name .. " / " .. c.name) or c.name
            r, g, b, n = r + c.r, g + c.g, b + c.b, n + 1
        end
    end
    C.schools[mask] = { name = name, r = r / n, g = g / n, b = b / n }
    return C.schools[mask]
end

function U.Show(widget, enabled)
    if not widget then return end
    if enabled then widget:Show() else widget:Hide() end
end

function U.Place(obj, x, y, width, height, parent)
    obj:ClearAllPoints()
    obj:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    obj:SetWidth(width)
    obj:SetHeight(height)
end

function U.Paint(label, text, color)
    label:SetTextColor(color[1], color[2], color[3])
    label:SetText(text or "")
end

function U.Label(w, parent, align, bold)
    local l = parent:CreateFontString(nil, "OVERLAY")
    l:SetJustifyH(align or "LEFT")
    if l.SetWordWrap then l:SetWordWrap(false) end
    l.bold = bold
    w.labels[#w.labels + 1] = l
    return l
end

function U.SetControlBox(b, pal, hovered)
    if not b or not b.isControl or not b.box or not pal then return end
    local snap = ns.db and ns.db.pixelSnap
    b.box:Set(pal.field, hovered and 0.78 or 0.45, pal.outline, 1, hovered and 0.35 or 0, snap)
end

function U.Leave(b)
    if S.hover == b then S.hover = nil end
    if b and b.isControl then U.SetControlBox(b, U.MeterPalette(S.cfg), false) end
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    if S.cfg and (S.cfg.meterAutoHide or 1) > 1 and W.ApplyAutoHide then W.ApplyAutoHide() end
end

function U.TooltipAnchor(owner)
    local parent = owner and owner:GetParent() or owner
    if parent and parent.GetCenter and UIParent and UIParent.GetCenter then
        local fx = parent:GetCenter()
        local ux = UIParent:GetCenter()
        local fs = (parent.GetScale and parent:GetScale()) or 1
        if fx and ux and fx * fs < ux then return "ANCHOR_RIGHT" end
    end
    return "ANCHOR_LEFT"
end

function U.SpecialPage(w)
    local p = w.page
    return p == "AbilityDiff" or p == "RecordDiff" or p == "Boss diff" or p == "Records" or p == "Deaths" or p == "Recap"
end

function U.Visible(w)
    if w and w.id == 2 then
        return not S.preview and Meter.enabled and S.cfg and S.cfg.meterVisible and S.cfg.meterSecondWindow
    end
    return S.preview or (Meter.enabled and S.cfg and S.cfg.meterVisible)
end

function U.Time(w, rec, seg)
    if rec.meter then return Meter.Seconds(rec, seg or rec.meter, w and w.view and w.view.buffs) end
    return rec.kind == "trial" and (rec.elapsedMs or rec.lastElapsedMs or 0) / 1000
        or rec.farming and rec.farming.combatTimeSec or 0
end

function U.Title(rec)
    if rec.kind == "trial" then
        return fmt("#%d  %s · try %d", rec.id, rec.trial == 1 and "Champion" or "Crusader", rec.attempt or 1)
    end
    local tier = rec.build and rec.build.torment
    return fmt("#%d  %s%s", rec.id, tier and ("T" .. tier .. "  ") or "", rec.zone)
end

function U.HasData(rec, field)
    if field then
        if field == "taken" then return rec.meter and (rec.meter.takenBy or rec.meter.taken) end
        return rec.meter and rec.meter[field]
    end
    return (rec.meter and (rec.meter.count > 0 or rec.meter.taken or rec.meter.takenBy))
        or (rec.damageTotals and rec.damageTotals.total > 0)
end

function U.Current(w)
    if w.pinned then return w.pinned end
    if w.page == "Deaths" then
        local sessions = Log.GetSessions()
        for i = #sessions, 1, -1 do
            local m = sessions[i].meter
            if m and m.deaths and #m.deaths > 0 then return sessions[i] end
        end
    end
    local active = Log.GetActiveSession()
    if active and not Meter.Wants(active.kind) then active = nil end
    if active and active.meter and active.meter.count > 0 then return active end
    local sessions = Log.GetSessions()
    local last = Meter.LatestRun(sessions)
    if last then return last end
    for i = #sessions, 1, -1 do
        if U.HasData(sessions[i]) then return sessions[i] end
    end
    return active
end

-- Safe lookup for actor active seconds; returns nil when single-timestamp (0s) so
-- single-hit test pulls and one-shots fall back to the segment clock cleanly.
function U.RawActiveSeconds(part, key)
    if not part or not key then return nil end
    local a = part.active and part.active[key]
    if a and a.sec and a.sec > 0 then return a.sec end
    local actor = part.actors and part.actors[key]
    if actor and actor.activeSec and actor.activeSec > 0 then return actor.activeSec end
    return nil
end

function U.ActorDisplayRate(part, key, amount, segSec, useActive)
    if not segSec or segSec <= 0 then return 0, 0, false end
    if useActive and key then
        local rawAct = U.RawActiveSeconds(part, key)
        if rawAct and rawAct > 0 then
            local rate, effSec = Meter.ActorRate(part, key, amount, segSec, true)
            if effSec > segSec then return amount / segSec, segSec, false end
            return rate, effSec, true
        end
    end
    return amount / segSec, segSec, false
end

-- Reads absorbs from Meter.lua actor/spell structs (since Meter.Rows omits row.absorbs).
function U.GetAbsorbs(m, part, field, key, spellId, split)
    if not part then return 0 end
    local data = field and part[field] or part
    if not data then return 0 end
    local total = 0
    local function Scan(seg)
        if not seg.actors then
            for _, child in pairs(seg.parts or seg.victims or {}) do Scan(child) end
            return
        end
        for k, a in pairs(seg.actors) do
            local src = m and m.sources and m.sources[k]
            local grp = not split and src and src.owner or k
            if not key or grp == key then
                if spellId then
                    local sp = a.spells and a.spells[spellId]
                    if sp and sp.absorbs then total = total + sp.absorbs end
                elseif a.absorbs then
                    total = total + a.absorbs
                end
            end
        end
    end
    if not key and not spellId and data.absorbs then return data.absorbs end
    Scan(data)
    return total
end

-- Returns aggregated hit stats (hits, crits, raw, effective, absorbs) for an actor row.
function U.ActorSpellStats(m, part, key, field, split)
    if not m or not part or not key then return nil end
    local data = field and part[field] or part
    if not data then return nil end
    local hits, crits, raw, effective, absorbs = 0, 0, 0, 0, 0
    local function Scan(seg)
        if not seg.actors then
            for _, child in pairs(seg.parts or seg.victims or {}) do Scan(child) end
            return
        end
        for k, a in pairs(seg.actors) do
            local src = m.sources[k]
            local grp = not split and src and src.owner or k
            if grp == key then
                absorbs = absorbs + (a.absorbs or 0)
                for _, sp in pairs(a.spells or {}) do
                    hits = hits + (sp.hits or 0)
                    crits = crits + (sp.crits or 0)
                    raw = raw + (sp.raw or 0)
                    effective = effective + (sp.effective or 0)
                end
            end
        end
    end
    Scan(data)
    if hits == 0 and raw == 0 and absorbs == 0 then return nil end
    return hits, crits, raw, effective, absorbs
end

-- Checks if part.takenBy has multiple friendly victims (raid/party mode).
function U.CountActors(data)
    if not data or not data.actors then return 0 end
    local n = 0
    for _ in pairs(data.actors) do
        n = n + 1
        if n >= 2 then return n end
    end
    return n
end

function U.UseRaidTaken(w, part)
    if not part or w.view.field ~= "taken" then return false end
    return part.takenBy ~= nil and U.CountActors(part.takenBy) >= 2
end

function U.SaveSettings()
    if ns.SaveActiveProfile then ns.SaveActiveProfile() end
    ns.RefreshTrashedOptions()
    local opts = _G.TrashUIOptions or _G.TrashHubOptions
    if ns.RefreshOptions and opts and opts:IsShown() then ns.RefreshOptions(true) end
end

function U.IsLocked(w, cfg)
    if not cfg then return false end
    if w and w.id == 2 then return cfg.meter2Locked and true or false end
    return cfg.meterLocked and true or false
end

function U.IsClickThrough(w, cfg)
    if not cfg then return false end
    if w and w.id == 2 then return cfg.meter2ClickThrough and true or false end
    return cfg.meterClickThrough and true or false
end

function U.Save(key, value)
    if not S.cfg then return end
    S.cfg[key] = value
    U.SaveSettings()
end

function U.Toggle(key)
    U.Save(key, not S.cfg[key])
    if key == "meterVisible" or key == "meterLocked" or key == "meterClickThrough"
        or key == "meterSecondWindow" or key == "meter2Locked" or key == "meter2ClickThrough" then
        Meter.Apply(S.cfg, ns.db.ebonhold)
    else
        W.RenderAll()
    end
end

function U.OpenSettings()
    if S.win1 then ns.ClosePicker(S.win1.frame) end
    if S.win2 then ns.ClosePicker(S.win2.frame) end
    ns.OpenTrashedOptions()
end

function U.Entry(list, name, left, right, before, after)
    local d = { name = name, left = left, right = right, before = before, after = after }
    list[#list + 1] = d
    return d
end

function U.Performance(list, label, old, new)
    U.Entry(list, label, U.Short(old), U.Short(new), Comma(old), Comma(new))
end

function U.Gear(build)
    local items = {}
    for _, item in ipairs(build.gear or {}) do items[item.slot] = item end
    return items
end

function U.Item(item)
    if not item then return "Empty" end
    local gems = item.gems and #item.gems > 0 and (" · gems " .. table.concat(item.gems, ", ")) or ""
    local enchant = (item.enchantId or 0) > 0 and (" · enchant " .. item.enchantId) or ""
    local affix = item.affixId and (" · affix " .. (item.affixName or item.affixId)) or ""
    return (item.name or tostring(item.itemId)) .. " (" .. (item.iLvl or "?") .. ")" .. affix .. enchant .. gems
end

function U.Echoes(build)
    local out = {}
    for _, echo in ipairs(build.echoes and build.echoes.list or {}) do
        out[echo.name] = (out[echo.name] or 0) + echo.stacks
    end
    return out
end

function U.Descending(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.name < b.name
end

function U.BuffRows(list, m, part, sec)
    for id, active in pairs(Meter.BuffTimes(part)) do
        local d = U.Entry(list, m.buffNames[id], fmt("%.2fs", active), U.Percent(active, sec))
        d.amount, d.sec, d.uptime = active, sec, true
        if type(id) == "number" then d.iconId, d.hint = id, "Spell #" .. id end
    end
    table.sort(list, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.name < b.name
    end)
end

function U.BuffSummary(d, part, sec)
    local count = 0
    for _ in pairs(Meter.BuffTimes(part)) do count = count + 1 end
    d.left, d.right = count, fmt("%.2fs", sec)
end

function U.MatchRuns(a, b)
    if a.kind ~= b.kind or a.zone ~= b.zone or a.trial ~= b.trial then return 3, "Different content" end
    local x, y = a.meter, b.meter
    if not x or not y then return 2, "Raw log only" end
    local ta, tb = a.build and a.build.torment, b.build and b.build.torment
    if ta and tb and ta ~= tb then return 3, "Different Torment" end
    if a.incomplete or b.incomplete then return 2, "Incomplete recording" end
    if not a.finalized or not b.finalized then return 2, "Run in progress" end
    if a.outcome ~= b.outcome then return 3, "Different outcomes" end
    if U.Time(S.win1, a) <= 0 or U.Time(S.win1, b) <= 0 then return 2, "Missing duration" end
    if a.kind == "trial" then
        local ra, rb = a.trialResult, b.trialResult
        if not ra or not rb then return 2, "Missing Trial result" end
        if ra.teamSize ~= rb.teamSize then return 3, "Different team sizes" end
        if ra.startWave ~= rb.startWave or ra.crusaderWaves ~= rb.crusaderWaves then return 3, "Different waves" end
    end
    if x.count ~= y.count then return 3, "Different pulls" end
    if x.count == 0 or #x.pulls ~= x.count or #y.pulls ~= y.count then return 2, "Partial pull history" end
    local counts = {}
    for i, p in ipairs(x.pulls) do
        local other = y.pulls[i]
        if p.grouped ~= other.grouped then return 3, "Solo vs group" end
        if not p.groupSize or not other.groupSize or p.groupSize == 0 or other.groupSize == 0 then return 2, "Unknown group size" end
        if p.groupSize ~= other.groupSize then return 3, "Group size differs" end
        if p.name ~= other.name then return 3, "Different fights" end
        for name, group in pairs(p.parts) do
            local peer = other.parts[name]
            if not peer or group.killed ~= peer.killed then return 3, "Boss or add mix" end
            if not group.victims or not peer.victims then return 2, "Missing enemy detail" end
            for _, v in pairs(group.victims) do counts[v.name] = (counts[v.name] or 0) + 1 end
            for _, v in pairs(peer.victims) do
                local n = counts[v.name]
                if not n then return 3, "Different enemies" end
                counts[v.name] = n > 1 and n - 1 or nil
            end
            if next(counts) then return 3, "Different enemies" end
        end
        for name in pairs(other.parts) do if not p.parts[name] then return 3, "Boss or add mix" end end
    end
    if not ta or not tb then
        if not ta and not tb and not _G.ProjectEbonhold then
            return 1, fmt("%d %s", x.count, x.count == 1 and "pull" or "pulls")
        end
        return 2, "Unknown Torment"
    end
    return 1, fmt("T%d · %d %s", ta, x.count, x.count == 1 and "pull" or "pulls")
end

function U.CompareTip(w, t, base, run, metric, rating, why)
    local view = w.view
    t:AddLine(C.ratings[rating] .. ": " .. why, 1, .8, .35)
    t:AddLine("Left: baseline " .. U.Title(base), 1, 1, 1, true)
    t:AddLine("Right: selected run " .. U.Title(run), 1, 1, 1, true)
    if rating == 1 then
        t:AddLine("Same content, Torment, group size and enemy mix. Fight length and tactics can still affect rates.", .8, .8, .8, true)
    end
    if view.buffs then
        t:AddLine("Your buff uptime as a share of combat time.", .8, .8, .8, true)
    else
        local basis = view.incoming and "to you" or "by you and your pets"
        local clock = (base.kind == "trial" or run.kind == "trial") and "elapsed time for Trials, combat time otherwise" or "combat time"
        t:AddLine((metric == "raw" and "Raw " or "Effective ") .. view.column:lower() .. " " .. basis .. " / " .. clock .. ".", .8, .8, .8, true)
        t:AddLine(rating == 1 and "Change = (run rate / baseline rate - 1) × 100. No change shown for a zero baseline."
            or "Values shown for reference. No percentage change for unmatched runs.", .8, .8, .8, true)
    end
    t:AddLine("Whole runs include adds. Use Boss diff for matching boss kills only.", .68, .82, 1, true)
end

function U.Compare(w, list, old, new, metric, comparable)
    local view = w.view
    local ta, tb = U.Time(w, old), U.Time(w, new)
    if view.buffs then
        local a, b = Meter.BuffTimes(old.meter), Meter.BuffTimes(new.meter)
        for id, sec in pairs(a) do
            U.Entry(list, old.meter.buffNames[id], U.Percent(sec, ta), U.Percent(b[id] or 0, tb))
        end
        for id, sec in pairs(b) do
            if not a[id] then U.Entry(list, new.meter.buffNames[id], "0.0%", U.Percent(sec, tb)) end
        end
        table.sort(list, function(x, y) return x.name < y.name end)
    else
        local a, b = Meter.Personal(old, metric, view.field), Meter.Personal(new, metric, view.field)
        if ta > 0 and tb > 0 then
            local delta = comparable and a > 0 and fmt("  %+.1f%%", (b / tb * ta / a - 1) * 100) or ""
            U.Performance(list, "My " .. view.rate .. delta, a / ta, b / tb)
        end
        U.Performance(list, view.personal, a, b)
    end
    local clock = "Combat seconds"
    if not view.buffs and (old.kind == "trial" or new.kind == "trial") then
        clock = old.kind == new.kind and "Elapsed seconds" or "Seconds (mixed)"
    end
    U.Entry(list, clock, fmt("%.2f", ta), fmt("%.2f", tb))
    if old.trialResult and new.trialResult then U.Performance(list, "Official score", old.trialResult.score, new.trialResult.score) end
    local x, y = old.build, new.build
    if not x or not y then U.Entry(list, "No build snapshot"); return end
    U.Entry(list, "Item level", fmt("%.1f", x.avgIlvl or 0), fmt("%.1f", y.avgIlvl or 0))
    local prev, cur = U.Gear(x), U.Gear(y)
    for slot, label in ipairs(C.slots) do
        local from, to = prev[slot], cur[slot]
        if (from and from.link) ~= (to and to.link) then
            U.Entry(list, label, from and from.iLvl or "-", to and to.iLvl or "-", U.Item(from), U.Item(to))
        end
    end
    prev, cur = U.Echoes(x), U.Echoes(y)
    if not next(prev) or not next(cur) then U.Entry(list, "Echo data missing"); return end
    local keys = {}
    for name in pairs(prev) do if not cur[name] then cur[name] = 0 end end
    for name, n in pairs(cur) do if n ~= prev[name] then keys[#keys + 1] = name end end
    table.sort(keys)
    for _, name in ipairs(keys) do U.Entry(list, "Echo · " .. name, prev[name] or 0, cur[name]) end
end

function U.AddRealHpLine(t, scope)
    if not scope or not Meter.RealHpSummary then return false end
    local rh = Meter.RealHpSummary(scope)
    if rh and (rh.overflow or (rh.excess or 0) > 0 or (rh.capHits or 0) > 0) then
        t:AddLine(fmt("Real HP drop: %s (logged %s · %d cap hits)", U.Short(rh.dropped), U.Short(rh.logged), rh.capHits or 0), 1, 0.78, 0.25)
        return true
    end
    return false
end

function U.TooltipTargets(m, part, actorKey, metric, split, limit)
    if not m or not part or not actorKey or limit <= 0 then return nil, 0 end
    local byName, total = {}, 0
    local function ScanVictims(victims)
        for _, v in pairs(victims or {}) do
            local amt = 0
            for k, a in pairs(v.actors or {}) do
                local src = m.sources and m.sources[k]
                local grp = not split and src and src.owner or k
                if grp == actorKey then amt = amt + (a[metric] or 0) end
            end
            if amt > 0 then
                local vName = v.name or "Unknown"
                local e = byName[vName]
                if not e then e = { name = vName, amount = 0, mark = v.mark }; byName[vName] = e end
                e.amount = e.amount + amt
                if v.mark and (not e.mark or v.mark == 8) then e.mark = v.mark end
                total = total + amt
            end
        end
    end
    local function ScanSeg(seg)
        if not seg then return end
        if seg.victims then ScanVictims(seg.victims) end
        if seg.parts then for _, child in pairs(seg.parts) do ScanSeg(child) end end
        if seg.pulls then for _, p in ipairs(seg.pulls) do ScanSeg(p) end end
    end
    ScanSeg(part)
    local out = {}
    for _, e in pairs(byName) do out[#out + 1] = e end
    if #out == 0 then return nil, 0 end
    table.sort(out, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.name < b.name
    end)
    return out, total
end

function U.TooltipPets(m, part, ownerKey, field, metric, expandSpells)
    if not m or not part or not ownerKey then return nil, 0 end
    local data = field and part[field] or part
    if not data then return nil, 0 end
    local byPet, total = {}, 0
    local function ScanSeg(seg)
        if not seg then return end
        if not seg.actors then
            for _, child in pairs(seg.parts or seg.victims or {}) do ScanSeg(child) end
            return
        end
        for k, a in pairs(seg.actors) do
            local src = m.sources and m.sources[k]
            if src and src.owner == ownerKey then
                local amt = a[metric] or 0
                if amt > 0 then
                    local p = byPet[k]
                    if not p then
                        p = { key = k, name = src.name or "Pet", amount = 0, spells = {} }
                        byPet[k] = p
                    end
                    p.amount = p.amount + amt
                    total = total + amt
                    if expandSpells then
                        for sid, sp in pairs(a.spells or {}) do
                            local sa = sp[metric] or 0
                            if sa > 0 then
                                p.spells[sid] = (p.spells[sid] or 0) + sa
                            end
                        end
                    end
                end
            end
        end
    end
    ScanSeg(data)
    local out = {}
    for _, p in pairs(byPet) do
        if expandSpells then
            local sl = {}
            for sid, sa in pairs(p.spells) do
                local sn = m.spells and m.spells[sid] and m.spells[sid].name or ("Spell #" .. tostring(sid))
                sl[#sl + 1] = { name = sn, amount = sa }
            end
            table.sort(sl, function(a, b)
                if a.amount ~= b.amount then return a.amount > b.amount end
                return a.name < b.name
            end)
            p.spellList = sl
        end
        out[#out + 1] = p
    end
    if #out == 0 then return nil, 0 end
    table.sort(out, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        return a.name < b.name
    end)
    return out, total
end

function U.TopAbilities(w, t, d, cap)
    local limit = cap or S.cfg.meterTop
    if limit == 0 or not (d.key or d.part or d.rec) then return 0 end
    local r = d.rec or w.rec
    local m = r and r.meter
    if not m then return 0 end
    local view = w.view
    local selected = d.key or d.part ~= nil or view.incoming or m.player
    if not selected then return 0 end
    local part = d.part or (d.key and (w.enemy and w.enemy.victim or w.part)) or m
    local metric = S.cfg.meterRaw and "raw" or "effective"
    local field = d.rowField or view.field
    local spells, total = Meter.Rows(m, part, selected, not d.rec and S.cfg.meterSplitPets, metric, nil, field)
    if total <= 0 then return 0 end
    local shown = 0
    for i = 1, math.min(limit, #spells) do
        local s = spells[i]
        if s[metric] == 0 then break end
        shown = shown + 1
        local isHeal = field == "healing" or field == "received" or field == "receivedBy"
        local school = not isHeal and U.DamageSchool(s.school)
        local color = S.cfg.meterSchoolColors and school
        local label = fmt("%s  %.1f%%", U.Short(s[metric]), 100 * s[metric] / total)
        if school then label = label .. "  ·  " .. school.name end
        if color then
            t:AddDoubleLine(i .. ". " .. s.name, label, color.r, color.g, color.b, color.r, color.g, color.b)
        else t:AddDoubleLine(i .. ". " .. s.name, label, 1, 1, 1, 1, 1, 1) end
    end
    return #spells - shown
end

function U.Tooltip(b)
    S.hover = b
    if b and b.isControl then U.SetControlBox(b, U.MeterPalette(S.cfg), true) end
    local w = b.win or S.win1
    if S.cfg and (S.cfg.meterAutoHide or 1) > 1 and W.ApplyAutoHide then W.ApplyAutoHide() end
    local view, cfg = w.view, S.cfg
    local t, data = GameTooltip, b.data
    local shift = IsShiftKeyDown and IsShiftKeyDown() or false
    local ctrl = IsControlKeyDown and IsControlKeyDown() or false
    local alt = IsAltKeyDown and IsAltKeyDown() or false
    t:SetOwner(b, U.TooltipAnchor(b))
    t:ClearLines()
    if not data then
        t:AddLine(b.tip or "", 1, 1, 1, true)
        if b == w.frame.cog then
            t:AddDoubleLine("Totals", cfg.meterRaw and "Raw" or "Effective")
            t:AddDoubleLine("Pets", cfg.meterSplitPets and "Split" or "Merged")
            t:AddDoubleLine("Rate basis", cfg.meterActiveTime ~= false and "Active time" or "Segment time")
        elseif b == w.frame.headTip and w.part then
            U.AddRealHpLine(t, w.part)
        end
    else
        t:AddLine(data.name)
        if w.page == "Compare" then
            U.CompareTip(w, t, data.rec, w.rec, data.metric, data.rating, data.reason)
        elseif w.page == "Diff" then
            U.CompareTip(w, t, w.baseline, w.rec, w.compareMetric, w.rating, w.reason)
        end
        if data.procDamage then
            t:AddDoubleLine(data.kind .. "  #" .. tostring(data.iconId), data.right .. " of your damage")
            t:AddDoubleLine(cfg.meterRaw and "Raw damage" or "Effective damage", Comma(data.procDamage))
            local n, signals = data.procCount, data.signals
            if n and n > 0 then
                t:AddDoubleLine(signals.casts and "Casts" or signals.auras and "Applications / refreshes" or "Direct-hit timestamps", Comma(n))
                t:AddDoubleLine(signals.casts and "Procs/min" or "Estimated procs/min", data.sec > 0 and fmt("%.1f", n * 60 / data.sec) or "-")
                t:AddDoubleLine(signals.casts and "Avg. damage/cast" or signals.auras and "Avg. damage/application" or "Est. damage/proc", Comma(data.procDamage / n))
            else
                t:AddDoubleLine("Procs", "Unknown")
                t:AddLine("No activation recorded. Ticks don't count.", .68, .82, 1, true)
            end
        elseif data.id and view.report ~= "resources" then
            local label = type(data.id) == "number" and (data.kind .. "  #" .. data.id) or "Environment"
            t:AddDoubleLine(label, fmt("%.1f%% of %s", data.share or 0, view.heal and "healing" or "damage"))
            local school = not view.heal and U.DamageSchool(data.school)
            if school then t:AddDoubleLine("Damage type", school.name, 1, 1, 1, school.r, school.g, school.b) end
            if data.hits and data.hits > 0 then
                t:AddDoubleLine(view.heal and "Heals / critical heals" or "Hits / critical hits",
                    fmt("%d / %d (%.1f%%)", data.hits, data.crits or 0, (data.crits or 0) * 100 / data.hits))
                t:AddDoubleLine(view.heal and "Average / biggest heal" or "Average / biggest hit",
                    Comma((data.amount or 0) / data.hits) .. " / " .. Comma(data.peak or 0))
            end
            if data.absorbs and data.absorbs > 0 then
                t:AddDoubleLine("Absorbed (shields)", Comma(data.absorbs), 1, 1, 1, .45, .86, .95)
            end
        elseif view.report == "resources" and data.iconId then
            local desc = U.SpellDescription(data.iconId)
            if desc and desc ~= "" then
                t:AddLine(desc, .92, .94, .98, true)
                t:AddLine(" ")
            end
        end
        if data.raw then
            t:AddDoubleLine("Raw / effective", Comma(data.raw) .. " / " .. Comma(data.effective or 0))
            local diff = data.raw - (data.effective or 0)
            if view.heal or view.report == "overheal" then
                local ohPct = data.raw > 0 and (diff * 100 / data.raw) or 0
                t:AddDoubleLine("Overhealing", fmt("%s (%.1f%%)", Comma(diff), ohPct))
            else
                t:AddDoubleLine("Overkill", Comma(diff))
            end
        end
        if data.uptime then
            local desc = U.SpellDescription(data.iconId)
            if desc then
                t:AddLine(desc, .92, .94, .98, true)
                t:AddLine(" ")
            end
            t:AddDoubleLine("Active / combat", fmt("%.2fs / %.2fs", data.amount, data.sec), .72, .75, .80, 1, 1, 1)
            t:AddDoubleLine("Uptime", data.right, .72, .75, .80, .45, 1, .67)
        elseif data.amount then
            local rateLabel = w.enemy and "DPS" or view.rate
            local extraSpells, hasTargets, hasPets = 0, false, false
            if data.key and data.sec and data.sec > 0 and not w.enemy and w.page == "Live" then
                local part = w.part
                local r = w.rec
                local m = r and r.meter
                local rawAct = U.RawActiveSeconds(data.rowField and part and part[data.rowField] or part, data.key)
                local actSec = (rawAct and rawAct > 0) and math.min(data.sec, rawAct) or data.sec
                local actRate = actSec > 0 and (data.amount / actSec) or 0
                local segRate = data.amount / data.sec
                t:AddDoubleLine("Active " .. rateLabel, fmt("%s (%.2fs · %.0f%%)", Comma(actRate), actSec, math.min(100, actSec * 100 / data.sec)))
                t:AddDoubleLine("Segment " .. rateLabel, fmt("%s (%.2fs)", Comma(segRate), data.sec))
                if data.absorbs and data.absorbs > 0 then
                    t:AddDoubleLine("Absorbs", Comma(data.absorbs), 1, 1, 1, .45, .86, .95)
                end
                if not data.raw and m and part then
                    local hits, crits, rawSum, effSum, absSum = U.ActorSpellStats(m, part, data.key, data.rowField or view.field, cfg.meterSplitPets)
                    if hits and hits > 0 then
                        local avg = (cfg.meterRaw and rawSum or effSum) / hits
                        t:AddDoubleLine("Crit % / Avg hit", fmt("%.1f%% / %s", crits * 100 / hits, Comma(avg)))
                    end
                    if rawSum and effSum and rawSum > effSum then
                        if view.heal then
                            t:AddDoubleLine("Overheal", fmt("%s (%.1f%%)", Comma(rawSum - effSum), rawSum > 0 and (rawSum - effSum) * 100 / rawSum or 0))
                        else
                            t:AddDoubleLine("Overkill", Comma(rawSum - effSum))
                        end
                    end
                    if absSum and absSum > 0 and not (data.absorbs and data.absorbs > 0) then
                        t:AddDoubleLine("Absorbs", Comma(absSum), 1, 1, 1, .45, .86, .95)
                    end
                end
            else
                t:AddDoubleLine(fmt("%.2fs", data.sec or 0), data.sec and data.sec > 0 and (Comma(data.amount / data.sec) .. " " .. rateLabel) or "Instant")
            end
            if w.page ~= "Compare" then
                extraSpells = U.TopAbilities(w, t, data, shift and 30 or cfg.meterTop) or 0
            end
            if data.key and not w.enemy and w.page == "Live" and not view.buffs and not view.report and w.rec and w.rec.meter and w.part then
                local m, part = w.rec.meter, w.part
                local metric = cfg.meterRaw and "raw" or "effective"
                local field = data.rowField or view.field
                if not field then
                    local targets, tTotal = U.TooltipTargets(m, part, data.key, metric, cfg.meterSplitPets, ctrl and 15 or 2)
                    if targets and #targets > 0 then
                        hasTargets = true
                        local lim = ctrl and 15 or 2
                        t:AddLine(ctrl and "Targets (all)" or "Targets", .72, .75, .80)
                        for i = 1, math.min(lim, #targets) do
                            local tg = targets[i]
                            local tag = (tg.mark and C.markTags[tg.mark] and (C.markTags[tg.mark] .. " ")) or ""
                            t:AddDoubleLine("  " .. tag .. tg.name, fmt("%s  %.1f%%", U.Short(tg.amount), tTotal > 0 and tg.amount * 100 / tTotal or 0), .92, .94, .98, .82, .85, .90)
                        end
                    end
                end
                if not cfg.meterSplitPets then
                    local pets, pTotal = U.TooltipPets(m, part, data.key, field, metric, alt)
                    if pets and #pets > 0 then
                        hasPets = true
                        local lim = alt and #pets or 2
                        t:AddLine(alt and "Pets (expanded)" or "Pets", .72, .75, .80)
                        for i = 1, math.min(lim, #pets) do
                            local pt = pets[i]
                            local pct = data.amount > 0 and (pt.amount * 100 / data.amount) or (pTotal > 0 and pt.amount * 100 / pTotal or 0)
                            t:AddDoubleLine("  " .. pt.name, fmt("%s  %.1f%%", U.Short(pt.amount), pct), .92, .94, .98, .68, .86, 1)
                            if alt and pt.spellList then
                                for j = 1, math.min(5, #pt.spellList) do
                                    local sp = pt.spellList[j]
                                    t:AddDoubleLine("    " .. sp.name, U.Short(sp.amount), .72, .75, .80, .72, .75, .80)
                                end
                            end
                        end
                    end
                end
                U.AddRealHpLine(t, part)
            end
            if extraSpells > 0 or hasTargets or hasPets then
                data._modHint = "Hold Shift: all spells · Ctrl: targets · Alt: pets"
            else
                data._modHint = nil
            end
        end
        if (data.capHits or 0) > 0 then
            t:AddLine(fmt("Server cap hits: %d (at 32-bit cap)", data.capHits), 1, 0.78, 0.25)
        end
        if data.rec then
            local r = data.rec
            t:AddLine((r.startedAtLog or "") .. " · " .. (r.outcome or r.kind), .8, .8, .8)
            if r.clearSeconds and r.clearSeconds > 0 then
                t:AddDoubleLine("Clear time", U.FormatDuration(r.clearSeconds), .72, .75, .80, 1, 1, 1)
            end
            if r.build then
                local echoCount = r.build.echoes and r.build.echoes.uniqueCount or 0
                local echoStr = (echoCount > 0 or _G.ProjectEbonhold) and fmt(" · %d Echoes", echoCount) or ""
                t:AddLine(fmt("Item level %.1f%s", r.build.avgIlvl or 0, echoStr))
            end
            if not r.meter then t:AddLine("Log only: personal raw damage, no ability details.") else U.AddRealHpLine(t, r.meter) end
        end
        if data.part and not data.rec then
            U.AddRealHpLine(t, data.part)
        end
        if data.best then
            local best = data.best
            local isInst = best.scope == "instance"
            if isInst then
                t:AddLine("Instance Personal Best", .45, 1, .67)
            else
                t:AddLine("Boss Personal Best · " .. (best.zone or ""), .82, .85, .90)
            end
            t:AddLine(" ")
            local bestClear = best.clearSeconds or best.seconds or 0
            t:AddDoubleLine(isInst and "Fastest clear" or "Fastest kill", U.FormatDuration(bestClear), .72, .75, .80, 1, 1, 1)
            if isInst and best.clearSeconds and best.seconds and math.abs(best.clearSeconds - best.seconds) >= 0.05 then
                t:AddDoubleLine("Combat time", U.FormatDuration(best.seconds), .72, .75, .80, .82, .85, .90)
            end
            t:AddDoubleLine("Best effective DPS", Comma(best.dps or 0), .72, .75, .80, .45, 1, .67)
            if isInst then
                if best.bossKills and best.bossKills > 0 then
                    t:AddDoubleLine("Bosses killed", tostring(best.bossKills), .72, .75, .80, 1, 1, 1)
                end
                if best.score then
                    t:AddDoubleLine("Best score", Comma(best.score), .72, .75, .80, 1, .86, .42)
                end
            else
                t:AddDoubleLine("Best melee uptime", best.melee and U.Percent(best.melee, 1) or "-", .72, .75, .80, 1, 1, 1)
            end
            t:AddLine(" ")
            local count = data.matchCount or 0
            if count >= 2 then
                t:AddLine(fmt("Click to compare side-by-side (%d saved)", count), .68, .82, 1)
            elseif count == 1 then
                t:AddLine("Click to inspect this PB", .68, .82, 1)
                t:AddLine("Run again to unlock side-by-side comparison", .62, .65, .72)
            else
                t:AddLine("Saved record only (run history pruned)", .62, .65, .72)
            end
        else
            if data.before then
                t:AddLine(" ")
                t:AddLine((w.page == "Diff" and "Baseline: " or "Before: ") .. data.before, .8, .8, .8, true)
                t:AddLine((w.page == "Diff" and "Selected: " or "After: ") .. data.after, .8, 1, .8, true)
            end
            local footHint = data.hint and data._modHint and (data.hint .. " · " .. data._modHint) or data.hint or data._modHint
            if footHint then t:AddLine(footHint, .68, .82, 1, true) end
        end
        if data.part and data.part.best then t:AddLine("New Boss PB · " .. data.part.best, .45, 1, .67) end
        if data.rec and data.rec.best then t:AddLine("New Instance PB · " .. data.rec.best, .45, 1, .67) end
    end
    t:Show()
end

-- ---------------------------------------------------------------------------
-- Report Builders (R)
-- ---------------------------------------------------------------------------

function R.targets(w, list, m, part, metric)
    local total, detailed, tFilter = 0, false, w.targetFilter or 1
    local function AddTargets(p, victims, boss)
        for i, v in pairs(victims) do
            local mk = v.mark
            if (tFilter == 1) or (tFilter == 2 and mk == 8) or (tFilter == 3 and mk and mk >= 1) then
                local mTag = (mk and C.markTags[mk]) and (C.markTags[mk] .. " ") or ""
                local label = (part == m and p.number .. "." or "") .. i .. "  " .. mTag .. v.name
                local d = U.Entry(list, label, U.Short(v[metric]))
                d.value, d.raw, d.effective = v[metric], v.raw, v.effective
                if v.actors then d.victim, d.pull, d.boss, detailed = v, p, boss, true end
                d.hint = fmt("%sPull %d · %s\nYou + pets: %s · Group: %s\n%s", boss and "Boss · " or "", p.number, p.name,
                    Comma(metric == "raw" and v.myRaw or v.myEffective), Comma(v[metric]),
                    v.actors and "Click for player damage and DPS" or "No player breakdown in this recording")
                total = total + d.value
            end
        end
    end
    local function AddPull(p)
        if p.victims then return AddTargets(p, p.victims) end
        for name, group in pairs(p.parts) do
            if group.victims then AddTargets(p, group.victims, name ~= "") end
        end
    end
    if part == m then for _, p in ipairs(m.pulls) do AddPull(p) end else AddPull(part) end
    for _, d in ipairs(list) do d.right = U.Percent(d.value, total) end
    table.sort(list, U.Descending)
    w.headTip = detailed and "Click an enemy for player damage · Right-click to go back" or "Enemy totals only"
    return fmt("%d %s · %s", #list, #list == 1 and "enemy" or "enemies", U.Short(total))
end

function R.survival(w, list, m, part, metric)
    local s = part.survival
    if not s then
        w.headTip = "Mitigation, self-healing, and top 5 largest hits by raw damage"
        return "0 mitigated"
    end
    local taken = part.taken and part.taken[metric] or 0
    local incoming = taken + s.absorbed + s.blocked + s.resisted
    local function Stat(name, amount, total, basis)
        local d = U.Entry(list, name, U.Short(amount), U.Percent(amount, total))
        d.value, d.hint = amount, Comma(amount) .. " of " .. Comma(total) .. " " .. basis
        return d
    end
    Stat("Absorbed", s.absorbed, incoming, "damage before mitigation")
    Stat("Blocked", s.blocked, incoming, "damage before mitigation")
    Stat("Resisted", s.resisted, incoming, "damage before mitigation")
    Stat("Self-healing", metric == "raw" and s.selfRaw or s.selfEffective,
        part.received and part.received[metric] or 0, "healing received")
    for i, hit in ipairs(s.hits) do
        local d = Stat(i .. "  " .. m.spells[hit.id].name, hit[metric], taken, "damage taken")
        d.iconId, d.hint = hit.id, m.sources[hit.key].name .. "\n" .. d.hint
    end
    w.headTip = "Mitigation, self-healing, and top 5 largest hits by raw damage"
    return fmt("Taken %s · %s mitigated", U.Short(taken), U.Percent(s.absorbed + s.blocked + s.resisted, incoming))
end

function R.utility(w, list, m, part)
    local kicks, dispels, potions = 0, 0, 0
    for _, e in pairs(part.utility or {}) do
        local who = m.sources[e.key] and m.sources[e.key].name or "Unknown"
        local d = U.Entry(list, e.name .. " · " .. who, e.action, e.count)
        d.iconId, d.value = e.extraId or e.id, e.count
        if e.action == "Potion" then
            d.hint = fmt("%s drank %s (#%d)", who, e.spell, e.id)
            potions = potions + e.count
        else
            d.hint = fmt("%s used %s (#%d) on %s (#%d)", who, e.spell, e.id, e.name, e.extraId)
            if e.action == "Kick" then kicks = kicks + e.count else dispels = dispels + e.count end
        end
    end
    table.sort(list, U.Descending)
    w.headTip = "Successful group interrupts, dispels, steals and potions · Hover for who used what"
    local potStr = potions > 0 and fmt(" · %d %s", potions, potions == 1 and "potion" or "potions") or ""
    return fmt("%d interrupts · %d dispels / steals%s", kicks, dispels, potStr)
end

function R.procs(w, list, m, part, metric, sec)
    local spells, total = Meter.Rows(m, part, m.player, true, metric)
    local nameCounts, procCountTotal, procDmgTotal = {}, 0, 0
    local nonEH = not _G.ProjectEbonhold
    for _, s in ipairs(spells) do
        if s.kind == "Echo" or s.kind == "Affix" or (nonEH and s.kind == "Other" and type(s.id) == "number" and s.id >= 100000) then
            local counts = part.procs and part.procs[s.id]
            local n = counts and (counts.casts or counts.auras or counts.direct)
            local count = n and (counts.casts and "" or "~") .. (n < 100000 and n or ns.FormatShort(n)) or "-"
            local d = U.Entry(list, s.name, count, U.Percent(s[metric], total))
            d.procDamage, d.procCount, d.signals, d.sec = s[metric], n, counts, sec
            d.kind, d.iconId, d.school = s.kind, s.id, s.school
            d.value = w.procSort == "Procs" and (n or 0) or s[metric]
            nameCounts[s.name] = (nameCounts[s.name] or 0) + 1
            if n and n > 0 then procCountTotal = procCountTotal + n end
            procDmgTotal = procDmgTotal + (s[metric] or 0)
        end
    end
    for _, d in ipairs(list) do
        if nameCounts[d.name] > 1 and type(d.iconId) == "number" then
            d.caption = d.name .. " #" .. d.iconId
        end
    end
    if w.procSort == "Procs" then table.sort(list, U.Descending) end
    w.headTip = "Click a heading to sort · ~ indicates estimated proc count"
    local countStr = procCountTotal < 100000 and tostring(procCountTotal) or ns.FormatShort(procCountTotal)
    local ppm = sec and sec > 0 and fmt("%.1f/min", procCountTotal * 60 / sec) or "-"
    return fmt("%s procs · %s · %s", countStr, ppm, U.Short(procDmgTotal)), w.procSort == "Share" and total or 0
end

function R.damageType(w, list, m, part, metric)
    local amounts, total = {}, 0
    if w.byOrigin or not part.schools then
        local spells = Meter.Rows(m, part, m.player, false, metric)
        for _, s in ipairs(spells) do
            local k = w.byOrigin and s.kind or s.school or -1
            amounts[k] = (amounts[k] or 0) + s[metric]
        end
    else
        for mask, data in pairs(part.schools) do amounts[mask] = data[metric] end
    end
    for _, amount in pairs(amounts) do total = total + amount end
    for key, amount in pairs(amounts) do
        local school = not w.byOrigin and U.DamageSchool(key)
        local d = U.Entry(list, w.byOrigin and key or school and school.name or "Unknown", U.Short(amount), U.Percent(amount, total))
        d.value, d.hint = amount, Comma(amount) .. " of " .. Comma(total) .. " damage"
        if school then d.school = key elseif w.byOrigin then d.kind = key end
    end
    table.sort(list, U.Descending)
    w.headTip = w.byOrigin and "Click Origin to switch to damage schools" or "Click School to switch to origins"
    return fmt("%s · %s", w.byOrigin and "By origin" or "By school", U.Short(total))
end

function R.absorbs(w, list, m, part, _, sec)
    local healData = part and part.healing
    if not healData or not healData.actors then
        w.headTip = "Damage prevented by shields and absorbs"
        return "0 absorbed", 0
    end
    local split = S.cfg and S.cfg.meterSplitPets
    if w.actor then
        local bySpell, total = {}, 0
        for k, a in pairs(healData.actors) do
            local src = m.sources and m.sources[k]
            local grp = not split and src and src.owner or k
            if grp == w.actor then
                for sid, sp in pairs(a.spells or {}) do
                    local amt = sp.absorbs or 0
                    if amt > 0 then
                        local e = bySpell[sid]
                        if not e then e = { amount = 0, hits = 0 }; bySpell[sid] = e end
                        e.amount = e.amount + amt
                        e.hits = e.hits + (sp.hits or 0)
                        total = total + amt
                    end
                end
            end
        end
        for sid, e in pairs(bySpell) do
            local sName = (m.spells and m.spells[sid] and m.spells[sid].name) or (GetSpellInfo and GetSpellInfo(sid)) or ("Spell #" .. tostring(sid))
            local d = U.Entry(list, sName, U.Short(e.amount), U.Percent(e.amount, total))
            d.value, d.iconId, d.absorbs = e.amount, type(sid) == "number" and sid or nil, e.amount
            d.hint = fmt("%s absorbed · %d hits\nRight-click to go back", Comma(e.amount), e.hits)
        end
        table.sort(list, U.Descending)
        local who = (m.sources and m.sources[w.actor] and m.sources[w.actor].name) or "Unknown"
        w.headTip = "Shield spells by absorbed damage · Right-click to go back"
        return fmt("%s absorbed", U.Short(total)), list[1] and list[1].value or 0, who
    end
    local byActor, total = {}, 0
    for k, a in pairs(healData.actors) do
        local amt = a.absorbs or 0
        if amt > 0 then
            local src = m.sources and m.sources[k]
            local grp = not split and src and src.owner or k
            byActor[grp] = (byActor[grp] or 0) + amt
            total = total + amt
        end
    end
    for grp, amt in pairs(byActor) do
        local src = m.sources and m.sources[grp]
        local d = U.Entry(list, src and src.name or "Unknown", U.Short(amt), U.Percent(amt, total))
        d.key, d.value, d.absorbs, d.class = grp, amt, amt, src and src.classToken
        d.hint = fmt("%s absorbed (%s)\nClick to inspect shield spells", Comma(amt), U.Percent(amt, total))
    end
    table.sort(list, U.Descending)
    w.headTip = "Damage prevented by shields and absorbs · Click a player to inspect shield spells"
    return fmt("%s absorbed · %s/s", U.Short(total), sec and sec > 0 and U.Rate(total, sec) or "0"), list[1] and list[1].value or 0
end

function R.overheal(w, list, m, part)
    local healData = part and part.healing
    if not healData or not healData.actors then
        w.headTip = "Overhealing done by player and spell"
        return "OH 0 · 0.0%", 0
    end
    local split = S.cfg and S.cfg.meterSplitPets
    if w.actor then
        local bySpell, totalOH, totalRaw = {}, 0, 0
        for k, a in pairs(healData.actors) do
            local src = m.sources and m.sources[k]
            local grp = not split and src and src.owner or k
            if grp == w.actor then
                for sid, sp in pairs(a.spells or {}) do
                    local raw, eff = sp.raw or 0, sp.effective or 0
                    local oh = math.max(0, raw - eff)
                    if oh > 0 then
                        local e = bySpell[sid]
                        if not e then e = { oh = 0, raw = 0, eff = 0 }; bySpell[sid] = e end
                        e.oh = e.oh + oh
                        e.raw = e.raw + raw
                        e.eff = e.eff + eff
                        totalOH = totalOH + oh
                        totalRaw = totalRaw + raw
                    end
                end
            end
        end
        for sid, e in pairs(bySpell) do
            local sName = (m.spells and m.spells[sid] and m.spells[sid].name) or (GetSpellInfo and GetSpellInfo(sid)) or ("Spell #" .. tostring(sid))
            local pct = e.raw > 0 and (e.oh * 100 / e.raw) or 0
            local d = U.Entry(list, sName, U.Short(e.oh), fmt("%.1f%%", pct))
            d.value, d.iconId, d.raw, d.effective = e.oh, type(sid) == "number" and sid or nil, e.raw, e.eff
            d.hint = fmt("Overheal %s of %s raw (%.1f%%)\nRight-click to go back", Comma(e.oh), Comma(e.raw), pct)
        end
        table.sort(list, U.Descending)
        local who = (m.sources and m.sources[w.actor] and m.sources[w.actor].name) or "Unknown"
        w.headTip = "Overhealing by spell · Right-click to go back"
        return fmt("OH %s · %.1f%%", U.Short(totalOH), totalRaw > 0 and (totalOH * 100 / totalRaw) or 0), list[1] and list[1].value or 0, who
    end
    local byActor, totalOH, totalRaw = {}, 0, 0
    for k, a in pairs(healData.actors) do
        local raw, eff = a.raw or 0, a.effective or 0
        local oh = math.max(0, raw - eff)
        totalRaw = totalRaw + raw
        if oh > 0 then
            local src = m.sources and m.sources[k]
            local grp = not split and src and src.owner or k
            local e = byActor[grp]
            if not e then e = { oh = 0, raw = 0, eff = 0 }; byActor[grp] = e end
            e.oh = e.oh + oh
            e.raw = e.raw + raw
            e.eff = e.eff + eff
            totalOH = totalOH + oh
        end
    end
    for grp, e in pairs(byActor) do
        local src = m.sources and m.sources[grp]
        local pct = e.raw > 0 and (e.oh * 100 / e.raw) or 0
        local d = U.Entry(list, src and src.name or "Unknown", U.Short(e.oh), fmt("%.1f%%", pct))
        d.key, d.value, d.raw, d.effective, d.class = grp, e.oh, e.raw, e.eff, src and src.classToken
        d.hint = fmt("Overheal %s of %s raw (%.1f%%)\nClick to inspect spells", Comma(e.oh), Comma(e.raw), pct)
    end
    table.sort(list, U.Descending)
    w.headTip = "Overhealing done by player · Click a player to inspect spells"
    return fmt("OH %s · %.1f%%", U.Short(totalOH), totalRaw > 0 and (totalOH * 100 / totalRaw) or 0), list[1] and list[1].value or 0
end

function R.debuffs(w, list, m, part, _, sec)
    local scope = part or m
    local map = scope and scope.debuffs
    if not map then
        w.headTip = "Debuff uptime on hostile targets during combat"
        return "0 debuffs", 0
    end
    local live = not (w.rec and w.rec.finalized)
    local now = live and (GetTime and GetTime() or 0) or 0
    for id, e in pairs(map) do
        local active = (e.secs or 0) + ((live and e.since) and math.max(0, now - e.since) or 0)
        local clamped = (sec and sec > 0) and math.min(active, sec) or active
        local d = U.Entry(list, e.name or ("Spell #" .. tostring(id)), fmt("%.1fs", active), sec and sec > 0 and U.Percent(clamped, sec) or "0.0%")
        d.value, d.iconId = active, type(id) == "number" and id or nil
        local who = (e.src and m and m.sources and m.sources[e.src] and m.sources[e.src].name) or "Unknown"
        d.hint = fmt("Caster: %s\nApplications: %d\nActive: %.2fs / %.2fs", who, e.apps or 0, active, sec or 0)
    end
    table.sort(list, U.Descending)
    w.headTip = "Debuff uptime on hostile targets · Hover for applications and caster"
    local peak = (sec and sec > 0) and sec or (list[1] and list[1].value or 0)
    return fmt("%d %s · %.1fs", #list, #list == 1 and "debuff" or "debuffs", sec or 0), peak
end

function R.cooldowns(w, list, m, part, _, sec)
    local scope = part or m
    local cds = scope and scope.cooldowns
    if not cds then
        w.headTip = "Defensive and major raid cooldowns used"
        return "0 cooldowns used", 0
    end
    local eventsByKey = {}
    local function CollectEvents(evs)
        for _, ev in ipairs(evs or {}) do
            local k = tostring(ev.key) .. ":" .. tostring(ev.id)
            local ts = eventsByKey[k]
            if not ts then ts = {}; eventsByKey[k] = ts end
            ts[#ts + 1] = U.ShortTime(ev.t) or fmt("%.1fs", ev.t or 0)
        end
    end
    if part and part ~= m then
        CollectEvents(part.cdEvents)
    elseif m then
        if m.cdEvents then CollectEvents(m.cdEvents) end
        if m.pulls then for _, p in ipairs(m.pulls) do CollectEvents(p.cdEvents) end end
    end
    local total = 0
    for actorKey, spells in pairs(cds) do
        local src = m and m.sources and m.sources[actorKey]
        local who = src and src.name or "Unknown"
        for spellId, count in pairs(spells) do
            if count and count > 0 then
                local sName = (m and m.spells and m.spells[spellId] and m.spells[spellId].name) or (GetSpellInfo and GetSpellInfo(spellId)) or ("Spell #" .. tostring(spellId))
                local ppm = sec and sec > 0 and fmt("%.1f/m", count * 60 / sec) or "-"
                local d = U.Entry(list, sName .. " · " .. who, tostring(count), ppm)
                d.value, d.iconId, d.class = count, type(spellId) == "number" and spellId or nil, src and src.classToken
                local ts = eventsByKey[tostring(actorKey) .. ":" .. tostring(spellId)]
                d.hint = fmt("%s used %s (#%d) × %d%s", who, sName, spellId, count, (ts and #ts > 0) and ("\nTimestamps: " .. table.concat(ts, ", ")) or "")
                total = total + count
            end
        end
    end
    table.sort(list, U.Descending)
    w.headTip = "Defensive and major raid cooldowns used · Hover for timestamps"
    return fmt("%d %s used", total, total == 1 and "cooldown" or "cooldowns"), list[1] and list[1].value or 0
end

function R.avoidable(w, list, m, part, metric)
    local scope = part or m
    local es = scope and scope.enemySpells
    if not es then
        w.headTip = "Enemy abilities by damage dealt · Click a spell to see victims"
        return "0 spells · 0", 0
    end
    if w.avoidSpell and es[w.avoidSpell] then
        local entry = es[w.avoidSpell]
        local spTotal = entry[metric] or 0
        for dest, v in pairs(entry.victims or {}) do
            local src = m and m.sources and m.sources[dest]
            local who = src and src.name or tostring(dest)
            local amt = v[metric] or 0
            local d = U.Entry(list, who, U.Short(amt), U.Percent(amt, spTotal))
            d.value, d.class, d.raw, d.effective, d.hits, d.peak = amt, src and src.classToken, v.raw, v.effective, v.hits, v.max
            d.hint = fmt("Hits: %d · Max hit: %s\nTotal: %s (Raw: %s)\nRight-click to go back", v.hits or 0, Comma(v.max or 0), Comma(v.effective or 0), Comma(v.raw or 0))
        end
        table.sort(list, U.Descending)
        w.headTip = "Players hit by " .. (entry.name or "spell") .. " · Right-click to go back"
        return fmt("%s · %d hits", U.Short(spTotal), entry.hits or 0), list[1] and list[1].value or 0, entry.name or "Enemy spell"
    end
    w.avoidSpell = nil
    local total = 0
    for id, entry in pairs(es) do
        local amt = entry[metric] or 0
        if amt > 0 then
            local vCount = 0
            for _ in pairs(entry.victims or {}) do vCount = vCount + 1 end
            local d = U.Entry(list, entry.name or "Unknown", U.Short(amt))
            d.avoidSpell, d.value, d.school, d.iconId = id, amt, entry.school, type(id) == "number" and id or nil
            d.raw, d.effective, d.hits = entry.raw, entry.effective, entry.hits
            d.hint = fmt("Hits: %d · Players hit: %d\nClick to see which players got hit", entry.hits or 0, vCount)
            total = total + amt
        end
    end
    for _, d in ipairs(list) do d.right = U.Percent(d.value, total) end
    table.sort(list, U.Descending)
    w.headTip = "Enemy abilities by damage dealt · Click a spell to see which players got hit"
    return fmt("%d %s · %s", #list, #list == 1 and "spell" or "spells", U.Short(total)), list[1] and list[1].value or 0
end

function R.threat(w, list)
    w.headTip = "Live threat against your current target"
    if not UnitExists or not UnitExists("target") or not UnitDetailedThreatSituation then
        return "No target", 0
    end
    if UnitCanAttack and not UnitCanAttack("player", "target") then
        return "Friendly target", 0
    end
    local seen = {}
    local function CheckUnit(unit)
        if not UnitExists(unit) then return end
        local key = (UnitGUID and UnitGUID(unit)) or (UnitName and UnitName(unit)) or unit
        if seen[key] then return end
        local isTanking, status, scaledpct, rawpct, threatvalue = UnitDetailedThreatSituation(unit, "target")
        if threatvalue == nil and scaledpct == nil and not isTanking then return end
        seen[key] = true
        local tv = (threatvalue or 0) / 100
        local pct = scaledpct or rawpct or 0
        if tv <= 0 and pct <= 0 and not isTanking then return end
        local name = (UnitName and UnitName(unit)) or unit
        local class = UnitClass and select(2, UnitClass(unit))
        local tag, tint = "", nil
        if isTanking or status == 3 then
            tag, tint = " [TANK]", S.palette and S.palette.danger or {0.82, 0.24, 0.28}
        elseif status == 2 then
            tag, tint = " [PULL]", S.palette and S.palette.warn or {0.98, 0.80, 0.44}
        elseif status == 1 then
            tag, tint = " [HIGH]", S.palette and S.palette.warn or {0.98, 0.80, 0.44}
        end
        local d = U.Entry(list, name .. tag, U.Short(tv), fmt("%.0f%%", pct))
        d.value, d.rawThreat, d.class, d.tint = tv, tv, class, tint
        d.hint = fmt("%s\nThreat: %s (%.1f%%)%s", name, Comma(tv), pct,
            (isTanking or status == 3) and "\nCurrently tanking target" or (status == 2 and "\nPulling aggro!" or ""))
    end
    CheckUnit("player")
    CheckUnit("pet")
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then
        for i = 1, raid do CheckUnit("raid" .. i); CheckUnit("raidpet" .. i) end
    else
        local party = GetNumPartyMembers and GetNumPartyMembers() or 0
        for i = 1, party do CheckUnit("party" .. i); CheckUnit("partypet" .. i) end
    end
    table.sort(list, function(a, b)
        if (a.rawThreat or 0) ~= (b.rawThreat or 0) then return (a.rawThreat or 0) > (b.rawThreat or 0) end
        return a.name < b.name
    end)
    local tName = (UnitName and UnitName("target")) or "Target"
    return fmt("%s · %d %s", tName, #list, #list == 1 and "unit" or "units"), list[1] and list[1].value or 0
end

function R.resources(w, list, m, part, _, sec)
    local res = part and part.resources
    if not res or not res.actors then
        w.headTip = "Mana, Rage, Energy, Runic Power and Focus gained by player and spell"
        return "No resource gains recorded", 1
    end
    local PT = Meter.POWER_TYPES or C.powerTypes
    local function PowerInfo(pType)
        return PT[pType] or { name = "Power " .. tostring(pType), short = "P" .. tostring(pType), color = { .55, .78, .92 } }
    end
    local function SpellName(sid)
        if m and m.spells and m.spells[sid] and m.spells[sid].name then return m.spells[sid].name end
        if type(sid) == "number" and GetSpellInfo then
            local n = GetSpellInfo(sid)
            if n then return n end
        end
        return tostring(sid)
    end
    local dur = (sec and sec > 0) and sec or 0
    local function RateText(val)
        return dur > 0 and (U.Short(val / dur) .. "/s") or "0/s"
    end
    local function SortPowerEntries(byPower)
        local arr = {}
        for pType, pd in pairs(byPower or {}) do
            local amt = type(pd) == "table" and (pd.total or 0) or (tonumber(pd) or 0)
            if amt > 0 then
                arr[#arr + 1] = { pType = pType, amt = amt, data = type(pd) == "table" and pd or nil }
            end
        end
        table.sort(arr, function(a, b)
            if a.amt ~= b.amt then return a.amt > b.amt end
            return tostring(a.pType) < tostring(b.pType)
        end)
        return arr
    end
    local function PowerFooter(byPower, totalAmt)
        local sorted = SortPowerEntries(byPower)
        if #sorted == 0 then
            return fmt("Total %s · %s", U.Short(totalAmt or 0), RateText(totalAmt or 0))
        end
        local parts = {}
        for i = 1, #sorted do
            local pe = sorted[i]
            parts[i] = PowerInfo(pe.pType).short .. " " .. U.Short(pe.amt)
        end
        return table.concat(parts, " · ")
    end

    if w.actor then
        local src = m and m.sources and m.sources[w.actor]
        local actorName = (src and src.name) or tostring(w.actor)
        local act = res.actors[w.actor]
        if not act or not act.byPower then
            w.headTip = "Resource gains by spell · Right-click to go back"
            return "No resource gains for " .. actorName, 1, actorName
        end
        local powerCount = 0
        local actTotal = act.total or 0
        local flat = {}
        for pType, pd in pairs(act.byPower) do
            local pTotal = pd and pd.total or 0
            if pTotal > 0 then
                powerCount = powerCount + 1
                if (act.total or 0) == 0 then actTotal = actTotal + pTotal end
                local pInfo = PowerInfo(pType)
                for sid, sp in pairs(pd.spells or {}) do
                    local amt = sp and sp.amt or 0
                    if amt > 0 then
                        flat[#flat + 1] = {
                            pType = pType,
                            pInfo = pInfo,
                            pTotal = pTotal,
                            sid = sid,
                            sName = SpellName(sid),
                            amt = amt,
                            ticks = sp.ticks or 0,
                            max = sp.max or 0,
                            from = sp.from,
                        }
                    end
                end
            end
        end
        table.sort(flat, function(a, b)
            if a.amt ~= b.amt then return a.amt > b.amt end
            if a.sName ~= b.sName then return a.sName < b.sName end
            return tostring(a.pType) < tostring(b.pType)
        end)
        local multiPower = powerCount > 1
        for i = 1, #flat do
            local e = flat[i]
            local caption = multiPower and (e.sName .. " · " .. e.pInfo.short) or e.sName
            local pct = e.pTotal > 0 and (e.amt * 100 / e.pTotal) or 0
            local d = U.Entry(list, e.sName, U.Short(e.amt), RateText(e.amt))
            d.caption = caption
            d.color = e.pInfo.color
            d.iconId = type(e.sid) == "number" and e.sid or nil
            d.id = e.sid
            d.value = multiPower and pct or e.amt
            d.share = pct
            local lines = {
                fmt("%s · %s (%s · %.1f%% of %s)", e.pInfo.name, U.Short(e.amt), RateText(e.amt), pct, e.pInfo.name),
            }
            if e.ticks > 0 then
                lines[#lines + 1] = fmt("Procs: %dx · Avg: %s · Max: %s", e.ticks, U.Short(e.amt / e.ticks), U.Short(e.max))
            elseif e.max > 0 then
                lines[#lines + 1] = fmt("Max: %s", U.Short(e.max))
            end
            if e.from and e.from ~= "" then
                lines[#lines + 1] = "From: " .. e.from
            end
            lines[#lines + 1] = "Right-click to go back"
            d.hint = table.concat(lines, "\n")
        end
        w.headTip = "Resource gains by spell · Click a row or right-click to go back"
        return PowerFooter(act.byPower, actTotal), multiPower and 100 or (list[1] and list[1].value or 1), actorName
    end

    local totalAll = res.total or 0
    if totalAll <= 0 then
        for _, act in pairs(res.actors) do
            local actTotal = act and act.total or 0
            if actTotal <= 0 and act and act.byPower then
                for _, pd in pairs(act.byPower) do
                    actTotal = actTotal + (pd and pd.total or 0)
                end
            end
            totalAll = totalAll + actTotal
        end
    end
    for key, act in pairs(res.actors) do
        local actTotal = act and act.total or 0
        if actTotal <= 0 and act and act.byPower then
            for _, pd in pairs(act.byPower) do
                actTotal = actTotal + (pd and pd.total or 0)
            end
        end
        if actTotal > 0 then
            local src = m and m.sources and m.sources[key]
            local srcName = (src and src.name) or tostring(key)
            local srcClass = src and src.classToken
            local pList = SortPowerEntries(act.byPower)
            local shorts, tipLines = {}, {}
            for i = 1, #pList do
                local pe = pList[i]
                local pInfo = PowerInfo(pe.pType)
                shorts[#shorts + 1] = pInfo.short
                tipLines[#tipLines + 1] = fmt("%s: %s (%s)", pInfo.name, U.Short(pe.amt), RateText(pe.amt))
                local spList = {}
                for sid, sp in pairs(pe.data and pe.data.spells or {}) do
                    local amt = sp and sp.amt or 0
                    if amt > 0 then
                        spList[#spList + 1] = { name = SpellName(sid), amt = amt, ticks = sp.ticks or 0 }
                    end
                end
                table.sort(spList, function(a, b)
                    if a.amt ~= b.amt then return a.amt > b.amt end
                    return a.name < b.name
                end)
                for j = 1, math.min(5, #spList) do
                    local sp = spList[j]
                    local pct = pe.amt > 0 and (sp.amt * 100 / pe.amt) or 0
                    local tickTxt = sp.ticks > 0 and fmt(", %dx", sp.ticks) or ""
                    tipLines[#tipLines + 1] = fmt("  %s: %s (%.0f%%%s)", sp.name, U.Short(sp.amt), pct, tickTxt)
                end
            end
            if not U.IsClickThrough(w, S.cfg) then
                tipLines[#tipLines + 1] = "Click to inspect spells"
            end
            local label = #shorts > 0 and (srcName .. " · " .. table.concat(shorts, ", ")) or srcName
            local d = U.Entry(list, srcName, U.Short(actTotal), RateText(actTotal))
            d.key = key
            d.caption = label
            d.class = srcClass
            d.value = actTotal
            d.share = totalAll > 0 and (actTotal * 100 / totalAll) or 0
            d.hint = table.concat(tipLines, "\n")
        end
    end
    table.sort(list, U.Descending)
    w.headTip = "Resource gains by player · Click a player to inspect spells"
    return PowerFooter(res.byPower, totalAll), list[1] and list[1].value or 1
end

function R.DeathRows(w, list, rec)
    local m = rec and rec.meter
    local pal = S.palette
    if w.page == "Deaths" then
        local deaths = m and m.deaths
        for i = deaths and #deaths or 0, 1, -1 do
            local death, hit = deaths[i]
            for _, e in ipairs(death) do
                if not e.heal and (e.raw or 0) > 0 then hit = e; break end
            end
            local pullNum = death.pull or death.number
            local isOther = death.victimKey and m.player and death.victimKey ~= m.player
            local victim = death.victimName or (death.victimKey and m.sources[death.victimKey] and m.sources[death.victimKey].name) or "You"
            local spellName = hit and m.spells[hit.id] and m.spells[hit.id].name or "Death"
            local label = "Pull " .. tostring(pullNum) .. " · " .. spellName .. (isOther and (" · " .. victim) or "")
            local d = U.Entry(list, label, hit and U.Short(hit.raw) or "-", #death)
            d.death, d.class = death, death.victimClass
            local parts = {}
            if death.boss then parts[#parts + 1] = death.boss .. " · " .. victim
            elseif isOther then parts[#parts + 1] = victim end
            if hit then
                local srcName = m.sources[hit.key] and m.sources[hit.key].name or "Unknown"
                local extra = (hit.crit and " CRIT" or "") .. (hit.overkill and (" · Overkill " .. Comma(hit.overkill)) or "")
                parts[#parts + 1] = "Last hit from " .. srcName .. extra
            end
            parts[#parts + 1] = "Defensives at death: " .. (death.defenses or "none detected")
            parts[#parts + 1] = "Click for the last 10 seconds."
            d.hint = table.concat(parts, "\n")
        end
        w.headTip = "Click a death to inspect the last 10 seconds · Newest first · Right-click to go back"
        return rec and U.Title(rec) or "Death history", "Last hit", "Raw", "Events", fmt("%d %s", #list, #list == 1 and "death" or "deaths"), "No deaths recorded"
    end
    local death = w.baseline
    for _, e in ipairs(death or {}) do
        local spell = m.spells[e.id] and m.spells[e.id].name or "Unknown"
        local who = m.sources[e.key] and m.sources[e.key].name or "Unknown"
        local health = e.maxHp and e.maxHp > 0 and U.Percent(e.hp, e.maxHp) or "-"
        local amount = e.heal and e.effective or e.raw
        local value = (e.heal and "+" or "-") .. U.Short(amount)
        if not e.heal and amount == 0 then
            if e.missType == "MISS" or e.missType == "DODGE" or e.missType == "PARRY" or e.missType == "IMMUNE" then
                value = e.missType
            else
                value = (e.absorbed or 0) > 0 and "Absorb" or (e.blocked or 0) > 0 and "Block" or "Resist"
            end
        end
        local d = U.Entry(list, fmt("-%.2fs  %s", e.t, spell), value, health)
        d.iconId, d.tint = e.id, e.heal and pal.ready or pal.danger
        local flags = ""
        if e.crit then flags = flags .. " · CRIT" end
        if e.overkill and e.overkill > 0 then flags = flags .. " · Overkill " .. Comma(e.overkill) end
        if e.missType and e.missType ~= "" then flags = flags .. " · " .. e.missType end
        local hint = fmt("%s · %s%s\nRaw %s · Effective %s\nHP sampled: %s / %s",
            who, spell, flags, Comma(e.raw), Comma(e.effective), Comma(e.hp or 0), Comma(e.maxHp or 0))
        if (e.absorbed or 0) + (e.blocked or 0) + (e.resisted or 0) > 0 then
            hint = hint .. fmt("\nAbsorbed %s · Blocked %s · Resisted %s", Comma(e.absorbed or 0), Comma(e.blocked or 0), Comma(e.resisted or 0))
        end
        hint = hint .. "\nDefensives: " .. (e.defenses or "none detected")
        d.hint = hint
    end
    local vName = death and (death.victimName or (death.victimKey and m.sources[death.victimKey] and m.sources[death.victimKey].name))
    local title = "Death · pull " .. tostring(death and (death.pull or death.number) or "?")
    if death and death.victimKey and m and m.player and death.victimKey ~= m.player and vName then
        title = title .. " · " .. vName
    end
    if death and death.boss then title = title .. " · " .. death.boss end
    w.headTip = "Hover for source, mitigation, and defensives · Right-click to go back"
    return title, "Last 10s", "Hit / heal", "HP", fmt("%d %s · last 10s", #list, #list == 1 and "event" or "events"), "No incoming events in the last 10s"
end

function R.FindMatchesForRecord(best, key)
    local sessions = Log.GetSessions()
    local matches = {}
    if best.scope == "instance" then
        for i = 1, #sessions do
            local s = sessions[i]
            if s.meter and not s.incomplete and s.kind == best.kind then
                local label = s.zone or "Unknown"
                if s.kind == "trial" then
                    label = (s.trial == 1 and "Trial of the Champion") or (s.trial == 3 and "Trial of the Crusader") or label
                end
                local tier = (s.build and s.build.torment) or 0
                if label == best.name and tier == (best.tier or 0) then
                    local kills, grouped = 0, false
                    for _, p in ipairs(s.meter.pulls or {}) do
                        if p.grouped then grouped = true end
                        for nm, bp in pairs(p.parts or {}) do
                            if nm ~= "" and bp.killed then kills = kills + 1 end
                        end
                    end
                    local mode = grouped and "Group" or "Solo"
                    if mode == (best.mode or "Solo") and (s.kind == "trial" or kills > 0) then
                        local sec = Meter.Seconds(s, s.meter)
                        local dps = sec > 0 and Meter.Personal(s, "effective") / sec or 0
                        matches[#matches + 1] = {rec = s, id = s.id, dps = dps}
                    end
                end
            end
        end
        if #matches == 0 then return 0 end
        local pb = matches[#matches]
        for _, e in ipairs(matches) do
            if e.id == best.run then pb = e; break end
        end
        if #matches == 1 then return 1, nil, pb end
        local other
        for i = #matches, 1, -1 do
            if matches[i] ~= pb then other = matches[i]; break end
        end
        local left, right, lLbl, rLbl
        if pb.id >= other.id then
            left, right, lLbl, rLbl = other, pb, "Prev #" .. other.id, "PB #" .. pb.id
        else
            left, right, lLbl, rLbl = pb, other, "PB #" .. pb.id, "Last #" .. other.id
        end
        return #matches, {
            leftRec = left.rec, rightRec = right.rec,
            leftLabel = lLbl, rightLabel = rLbl,
            title = best.name .. " · " .. lLbl .. " vs " .. rLbl,
        }, pb
    end
    for i = 1, #sessions do
        local s = sessions[i]
        if s.meter then
            for j = 1, #(s.meter.pulls or {}) do
                local p = s.meter.pulls[j]
                for nm, bp in pairs(p.parts or {}) do
                    if nm ~= "" and bp.seconds and bp.seconds > 0 then
                        local same = (bp.match and bp.match == key)
                            or (s.zone == best.zone and bp.name == best.name
                                and (bp.tier or 0) == (best.tier or 0)
                                and (bp.mode or (p.grouped and "Group" or "Solo")) == (best.mode or "Solo"))
                        if same then
                            local dps = Meter.Personal(s, "effective", nil, bp) / bp.seconds
                            matches[#matches + 1] = {rec = s, meter = s.meter, part = bp, pull = p.number, id = s.id, dps = dps}
                        end
                    end
                end
            end
        end
    end
    if #matches == 0 then return 0 end
    local pb = matches[#matches]
    for _, e in ipairs(matches) do
        if e.id == best.run and e.pull == best.pull then pb = e; break end
    end
    if #matches == 1 then return 1, nil, pb end
    local other
    for i = #matches, 1, -1 do
        if matches[i] ~= pb then other = matches[i]; break end
    end
    local left, right, lLbl, rLbl
    if pb.id > other.id or (pb.id == other.id and pb.pull >= other.pull) then
        left, right, lLbl, rLbl = other, pb, "Prev", "PB"
    else
        left, right, lLbl, rLbl = pb, other, "PB", "Last"
    end
    return #matches, {
        old = left.meter, before = left.part,
        afterM = right.meter, after = right.part,
        leftRec = left.rec, rightRec = right.rec,
        leftLabel = lLbl, rightLabel = rLbl,
        title = fmt("%s · #%d.%d vs #%d.%d", best.name, left.id, left.pull, right.id, right.pull),
    }, pb
end

function R.Records(w, list)
    for key, best in pairs(ns.GetCharStore("meterRecords", false) or {}) do
        local isInst = best.scope == "instance"
        local label = isInst
            and fmt("Inst · T%d %s · %s", best.tier or 0, best.mode or "Solo", best.name)
            or fmt("T%d %s · %s", best.tier or 0, best.mode or "Solo", best.name)
        local d = U.Entry(list, label,
            U.FormatDuration(isInst and (best.clearSeconds or best.seconds or 0) or (best.seconds or 0)), U.Short(best.dps or 0))
        local count, pair, single = R.FindMatchesForRecord(best, key)
        local actionHint = count >= 2 and fmt("\nClick for side-by-side comparison (%d saved)", count)
            or count == 1 and "\nClick to inspect PB (1 saved — run again to compare)"
            or "\nSaved record only (run history pruned)"
        if isInst then
            local extra = best.score and (" · Best score: " .. Comma(best.score))
                or (best.bossKills and best.bossKills > 0 and fmt(" · %d %s killed", best.bossKills, best.bossKills == 1 and "boss" or "bosses") or "")
            d.hint = fmt("Instance Personal Best · %s\nFastest clear: %.2fs · Best effective DPS: %s%s%s",
                best.zone or best.name, best.seconds or 0, Comma(best.dps or 0), extra, actionHint)
            d.isPB = true
        else
            d.hint = fmt("Boss Personal Best · %s\nFastest kill: %.2fs · Best effective DPS: %s\nBest melee uptime: %s%s",
                best.zone or "", best.seconds or 0, Comma(best.dps or 0), best.melee and U.Percent(best.melee, 1) or "-", actionHint)
        end
        d.best, d.recordPair, d.recordSingle, d.matchCount = best, pair, single, count
    end
    table.sort(list, function(a, b)
        if (a.best.run or 0) ~= (b.best.run or 0) then return (a.best.run or 0) > (b.best.run or 0) end
        if (a.best.scope == "instance") ~= (b.best.scope == "instance") then return a.best.scope == "instance" end
        return (a.best.pull or 0) > (b.best.pull or 0)
    end)
    w.headTip = "Instance & Boss Personal Bests · Click a row to compare side-by-side"
    return "Personal bests · you + pets", "Instance / Boss", "Fastest", "DPS", fmt("%d %s", #list, #list == 1 and "record" or "records"), "No timed kills or clears yet"
end

function R.RecordDiff(w, list, metric)
    local pair = w.baseline
    if not pair or not pair.leftRec or not pair.rightRec then
        return "Side-by-side", "Comparison", "Left", "Right", "0 rows", "No matching runs in history"
    end
    local ca, cb = pair.leftRec.clearSeconds, pair.rightRec.clearSeconds
    if ca and cb and ca > 0 and cb > 0 then
        local delta = cb - ca
        local tag = delta ~= 0 and fmt("  %+.1fs", delta) or ""
        local d = U.Entry(list, "Clear time" .. tag, U.FormatDuration(ca), U.FormatDuration(cb))
        d.isPB = delta < 0
    end
    U.Compare(w, list, pair.leftRec, pair.rightRec, metric, true)
    w.headTip = "Side-by-side Personal Best vs comparison run · Hover gear/rows for details · Right-click to go back"
    return pair.title, "Metric / build", pair.leftLabel, pair.rightLabel, fmt("%d %s", #list, #list == 1 and "change" or "changes"), "No differences recorded"
end

function R.PairsForRun(w, list, rec, metric)
    local newer = {}
    local sessions = Log.GetSessions()
    for i = #sessions, 1, -1 do
        local old = sessions[i]
        if rec and old.id <= rec.id and old.zone == rec.zone and old.meter then
            for j = #old.meter.pulls, 1, -1 do
                local p = old.meter.pulls[j]
                for _, before in pairs(p.parts) do
                    if before.match and before.seconds > 0 then
                        local current = newer[before.match]
                        if current then
                            local after = current.part
                            local a = Meter.Personal(old, metric, nil, before) / before.seconds
                            local b = Meter.Personal(rec, metric, nil, after) / after.seconds
                            local d = U.Entry(list, before.name .. " · #" .. old.id .. "." .. p.number, U.Short(a), U.Short(b))
                            d.pair = {old = old.meter, before = before, after = after}
                            d.hint = fmt("T%d %s · #%d pull %d vs #%d pull %d\n%.2fs vs %.2fs · click for abilities",
                                before.tier, before.mode, old.id, p.number, rec.id, current.number, before.seconds, after.seconds)
                        elseif rec == old and (not w.focusBoss or w.focusBoss == p or w.focusBoss == before) then
                            newer[before.match] = {part = before, number = p.number}
                        end
                    end
                end
            end
        end
    end
    w.headTip = "Matching kills (same Torment and group mode) · Click a row for abilities"
    return "Matching kills · you + pets", "Boss · baseline", "Old DPS", "New DPS", fmt("%d %s", #list, #list == 1 and "match" or "matches"), "No matching timed kills yet"
end

function R.AbilityDiff(w, list, rec, metric)
    local pair, byId = w.baseline, {}
    local function Load(m, boss, field)
        for _, s in ipairs(Meter.Rows(m, boss, m.player, false, metric)) do
            local d = byId[s.id]
            if not d then
                d = U.Entry(list, s.name)
                d.iconId, d.school, byId[s.id] = s.id, s.school, d
            end
            local dps = boss.seconds > 0 and s[metric] / boss.seconds or 0
            local crit = s.hits > 0 and U.Percent(s.crits, s.hits) or "0.0%"
            local avg = s.hits > 0 and s[metric] / s.hits or 0
            d[field] = fmt("%s DPS · %s crit · %s avg · %d hits", Comma(dps), crit, Comma(avg), s.hits)
            local value = w.diffStat == 1 and U.Short(dps) or w.diffStat == 2 and crit or U.Short(avg)
            if field == "before" then d.left, d.old = value, dps else d.right, d.new = value, dps end
        end
    end
    Load(pair.old, pair.before, "before")
    Load(pair.afterM or (rec and rec.meter), pair.after, "after")
    for _, d in ipairs(list) do
        local delta = (d.new or 0) - (d.old or 0)
        d.value = math.abs(delta)
        d.tint = delta < 0 and S.palette.danger or S.palette.ready
        d.before, d.after = d.before or "Absent", d.after or "Absent"
        d.left, d.right = d.left or "-", d.right or "-"
        local change = not d.new and "Lost" or not d.old and "New" or d.old > 0 and fmt("%+.1f%%", delta * 100 / d.old) or "-"
        d.caption = change .. "  " .. d.name
        d.hint = fmt("#%s · %+.1f DPS", tostring(d.iconId), delta)
    end
    table.sort(list, U.Descending)
    w.headTip = "Click " .. C.diffStats[w.diffStat] .. " to change columns · Right-click to go back"
    return pair.title or pair.after.name, "DPS change", pair.leftLabel or "Before", pair.rightLabel or "After", fmt("%d %s", #list, #list == 1 and "ability" or "abilities"), "No personal hits"
end

-- ---------------------------------------------------------------------------
-- Report to Chat & Copy to Discord
-- ---------------------------------------------------------------------------

local function FormatDeathRecapLines(m, death, maxLines, forDiscord)
    local lines = {}
    local vName = U.StripEscapes(death.victimName or (death.victimKey and m and m.sources[death.victimKey] and m.sources[death.victimKey].name) or "You")
    local where = death.boss and U.StripEscapes(death.boss) or ("Pull " .. tostring(death.pull or death.number))
    lines[1] = fmt("Trashed! — Death Recap: %s (%s)", vName, where)
    if death.defenses and death.defenses ~= "" then
        lines[#lines + 1] = "Defensives at death: " .. U.StripEscapes(death.defenses)
    end
    local limit = math.min(maxLines or (forDiscord and 10 or 5), #death)
    for i = 1, limit do
        local e = death[i]
        local spell = U.StripEscapes(m and m.spells[e.id] and m.spells[e.id].name or "Unknown")
        local src = U.StripEscapes(m and m.sources[e.key] and m.sources[e.key].name or "Unknown")
        local amt = e.heal and ("+" .. U.Short(e.effective)) or ((e.raw or 0) > 0 and ("-" .. U.Short(e.raw)) or (e.missType or "Absorb"))
        local tags = ""
        if e.crit then tags = tags .. " CRIT" end
        if e.overkill and e.overkill > 0 then tags = tags .. " (OK " .. U.Short(e.overkill) .. ")" end
        local line = fmt("-%.2fs %s (%s): %s%s", e.t or 0, spell, src, amt, tags)
        if forDiscord then
            if (e.absorbed or 0) + (e.blocked or 0) + (e.resisted or 0) > 0 then
                line = line .. fmt(" [abs:%s blk:%s res:%s]", U.Short(e.absorbed or 0), U.Short(e.blocked or 0), U.Short(e.resisted or 0))
            end
            if e.maxHp and e.maxHp > 0 then line = line .. " HP:" .. U.Percent(e.hp or 0, e.maxHp) end
        end
        lines[#lines + 1] = forDiscord and line or U.SafeChatLine(line)
    end
    if forDiscord then
        return { "```", table.concat(lines, "\n"), "```" }
    end
    return lines
end

function Meter.BuildReportLines(winState, maxLines, forDiscord)
    local w = winState or S.win1
    if not w then return {} end
    local r = w.rec or U.Current(w)
    if not r then return { "Trashed — No combat data recorded." } end
    local m = r.meter
    local limit = maxLines or (forDiscord and 10 or 5)
    if w.page == "Recap" and w.baseline then
        return FormatDeathRecapLines(m, w.baseline, limit, forDiscord)
    end
    local cfg = S.cfg or {}
    local metric = cfg.meterRaw and "raw" or "effective"
    local view = w.view or C.views[1]
    local part = w.part or m
    local sec = U.Time(w, r, part)
    local tier = r.build and r.build.torment
    local headerZone = U.StripEscapes((tier and ("T" .. tier .. " ") or "") .. (part and part.name or r.zone or "Unknown"))
    local viewLabel = HUD.meterViews[w.metricIndex or 1] or view.column or "Damage"
    if w.page ~= "Live" then viewLabel = w.page end
    local modeTag = (view.field ~= "buffs" and cfg.meterActiveTime ~= false) and "Active" or "Seg"
    local lines = {}
    if view.report == "resources" and w.actor then
        local srcName = (m and m.sources and m.sources[w.actor] and m.sources[w.actor].name) or tostring(w.actor)
        lines[1] = fmt("Trashed · %s (%s): %s (%.2fs)", viewLabel, U.StripEscapes(srcName), headerZone, sec)
    else
        lines[1] = fmt("Trashed — %s: %s (%.2fs%s)", viewLabel, headerZone, sec,
            (forDiscord and (w.page == "Live" and not view.report and not view.buffs) and (" · " .. modeTag)) or "")
    end
    if m and w.page == "Live" and not view.report and not view.buffs then
        local field = U.UseRaidTaken(w, part) and "takenBy" or view.field
        local rows, total = Meter.Rows(m, part, w.actor, cfg.meterSplitPets, metric, w.filter, field)
        local n = math.min(limit, #rows)
        for i = 1, n do
            local d = rows[i]
            local amt = d[metric] or 0
            local share = total > 0 and (amt * 100 / total) or 0
            local name = U.StripEscapes(d.name or "Unknown")
            local rate = U.ActorDisplayRate(field and part and part[field] or part, d.key, amt, sec, cfg.meterActiveTime ~= false and not w.enemy and not view.incoming)
            local line
            if view.heal then
                local absAmt = U.GetAbsorbs(m, part, field, d.key, d.id, cfg.meterSplitPets)
                local rawAmt = d.raw or amt
                local oh = rawAmt > 0 and ((rawAmt - (d.effective or amt)) * 100 / rawAmt) or 0
                if forDiscord then
                    line = fmt("%d. %s — %s (%.1f%%) · %s %s%s · %.1f%% OH", i, name, U.Short(amt), share,
                        sec > 0 and U.Short(rate) or "0", view.rate or "HPS", absAmt > 0 and (" · " .. U.Short(absAmt) .. " abs") or "", oh)
                else
                    line = fmt("%d. %s: %s (%.1f%%, %s %s%s)", i, name, U.Short(amt), share,
                        sec > 0 and U.Short(rate) or "0", view.rate or "HPS", absAmt > 0 and (", " .. U.Short(absAmt) .. " abs") or "")
                end
            else
                local rawAct = (not w.enemy and d.key) and U.RawActiveSeconds(field and part and part[field] or part, d.key) or nil
                local actStr = ""
                if forDiscord and rawAct and rawAct > 0 and sec > 0 then
                    actStr = fmt(" [%.0f%% active]", math.min(100, rawAct * 100 / sec))
                end
                if forDiscord then
                    line = fmt("%d. %s — %s (%.1f%%) · %s %s%s", i, name, U.Short(amt), share,
                        sec > 0 and U.Short(rate) or "0", w.enemy and "DPS" or (view.rate or "DPS"), actStr)
                else
                    line = fmt("%d. %s: %s (%.1f%%, %s %s)", i, name, U.Short(amt), share,
                        sec > 0 and U.Short(rate) or "0", w.enemy and "DPS" or (view.rate or "DPS"))
                end
            end
            lines[#lines + 1] = forDiscord and line or U.SafeChatLine(line)
        end
        if n == 0 then lines[#lines + 1] = "No data recorded." end
    elseif w.lastList and #w.lastList > 0 then
        local n = math.min(limit, #w.lastList)
        for i = 1, n do
            local d = w.lastList[i]
            local name = U.StripEscapes(d.caption or d.name or "Unknown")
            local l = U.StripEscapes(d.left or d.percent or "")
            local rt = U.StripEscapes(d.right or d.duration or "")
            local line = fmt("%d. %s: %s%s", i, name, l, rt ~= "" and (" · " .. rt) or "")
            lines[#lines + 1] = forDiscord and line or U.SafeChatLine(line)
        end
    else
        lines[#lines + 1] = "No rows to report."
    end
    if forDiscord then
        local body = table.concat(lines, "\n")
        return { "```\n" .. body .. "\n```" }
    end
    local cap = math.max(1, math.min(25, math.floor(limit or 5))) + 1
    while #lines > cap do lines[#lines] = nil end
    for i = 1, #lines do lines[i] = U.SafeChatLine(lines[i]) end
    return lines
end

function U.GetJoinedChannels()
    local out = {}
    if not GetChannelList then return out end
    local raw = { GetChannelList() }
    local i = 1
    while i <= #raw do
        local id, name = raw[i], raw[i + 1]
        if type(id) == "number" and type(name) == "string" and name ~= "" then
            out[#out + 1] = { id = id, name = name, label = fmt("%d. %s", id, name), value = "CHANNEL:" .. id }
            if type(raw[i + 2]) == "boolean" then i = i + 3 else i = i + 2 end
        else
            i = i + 1
        end
    end
    return out
end

function W.EnsureCopyModal()
    if S.copyFrame then return S.copyFrame end
    local f = CreateFrame("Frame", "TrashedCopyFrame", UIParent)
    f:SetWidth(520); f:SetHeight(310)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.box = ns.MakeBox(f, 0, "OVERLAY")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -11)
    f.title:SetText("Copy for Discord  (Ctrl+C to copy, Esc to close)")
    ns.SetShadow(f.title)

    f.close = CreateFrame("Button", nil, f)
    f.close:SetWidth(52); f.close:SetHeight(22)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
    f.close.box = ns.MakeBox(f.close, 0, "OVERLAY")
    f.close.label = f.close:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.close.label:SetPoint("CENTER", f.close, "CENTER", 0, 0)
    f.close.label:SetText("Close")
    f.close:SetHighlightTexture(ns.WHITE)
    f.close:GetHighlightTexture():SetVertexColor(1, 1, 1, .1)
    f.close:SetScript("OnClick", function() f:Hide() end)

    local scroll = CreateFrame("ScrollFrame", "TrashedCopyScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -38)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 12)
    f.scroll = scroll

    local eb = CreateFrame("EditBox", "TrashedCopyEditBox", scroll)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(true)
    if eb.SetMaxLetters then eb:SetMaxLetters(0) end
    eb:SetWidth(468); eb:SetHeight(250)
    eb:SetScript("OnEscapePressed", function() f:Hide() end)
    if scroll.SetScrollChild then scroll:SetScrollChild(eb) end
    f.editBox = eb

    tinsert(UISpecialFrames, "TrashedCopyFrame")
    f:Hide()
    S.copyFrame = f
    return f
end

function W.OpenCopyModal(w, limit)
    local f = W.EnsureCopyModal()
    local pal = U.MeterPalette(S.cfg)
    local snap = ns.db and ns.db.pixelSnap
    if (not S.cfg or S.cfg.meterGlassStyle ~= false) and ns.ApplyGlassChrome then
        ns.ApplyGlassChrome(f, f.box, pal, 0.92, snap, 1)
    else
        if ns.HideGlassChrome then ns.HideGlassChrome(f) end
        f.box:Set(pal.base, 0.96, pal.accent, 1, 1, snap)
    end
    f.title:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.title:SetTextColor(unpack(pal.ink))
    f.close.box:Set(pal.button, 0.95, pal.outline, 1, 1, snap)
    f.close.label:SetFont(S.boldFace or ns.UIFont(true), 11, "")
    f.close.label:SetTextColor(unpack(pal.ink))
    f.editBox:SetFont(S.face or ns.UIFont(false), 11, "")
    f.editBox:SetTextColor(unpack(pal.ink))
    local count = limit or (S.cfg and S.cfg.meterReportLines) or 10
    local lines = Meter.BuildReportLines(w, count, true)
    f.editBox:SetText(table.concat(lines, "\n"))
    if f.scroll and f.scroll.UpdateScrollChildRect then f.scroll:UpdateScrollChildRect() end
    f:Show()
    if f.Raise then f:Raise() end
    if f.editBox.HighlightText then f.editBox:HighlightText() end
    if f.editBox.SetFocus then f.editBox:SetFocus() end
end

function W.CancelReportQueue()
    S.reportQueue = nil
    if S.reportFrame then S.reportFrame:SetScript("OnUpdate", nil) end
end

function W.ReportTo(w, channel, target, limit)
    local cfg = S.cfg
    local linesCount = math.max(1, math.min(25, math.floor(limit or (cfg and cfg.meterReportLines) or 5)))
    if type(channel) == "string" and channel:sub(1, 8) == "CHANNEL:" then
        target = tonumber(channel:sub(9))
        channel = "CHANNEL"
    end
    if channel == "DISCORD" then
        W.OpenCopyModal(w, linesCount)
        return
    end
    if channel == "PARTY" then
        if (GetNumPartyMembers and GetNumPartyMembers() or 0) == 0 and (GetNumRaidMembers and GetNumRaidMembers() or 0) == 0 then
            DEFAULT_CHAT_FRAME:AddMessage("Trashed: you are not in a party.")
            return
        end
    elseif channel == "RAID" then
        if (GetNumRaidMembers and GetNumRaidMembers() or 0) == 0 then
            DEFAULT_CHAT_FRAME:AddMessage("Trashed: you are not in a raid.")
            return
        end
    elseif channel == "GUILD" or channel == "OFFICER" then
        if IsInGuild and not IsInGuild() then
            DEFAULT_CHAT_FRAME:AddMessage("Trashed: you are not in a guild.")
            return
        end
    elseif channel == "WHISPER" then
        if type(target) == "string" then target = target:match("^%s*(.-)%s*$") end
        if not target or target == "" then
            if UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")
                and not (UnitIsEnemy and UnitIsEnemy("player", "target")) then
                target = UnitName("target")
            elseif cfg and type(cfg.meterReportWhisper) == "string" and cfg.meterReportWhisper ~= "" then
                target = cfg.meterReportWhisper
            end
        end
        if not target or target == "" then
            DEFAULT_CHAT_FRAME:AddMessage("Trashed: enter or target a player name to whisper.")
            return
        end
        if cfg then cfg.meterReportWhisper = target end
    elseif channel == "CHANNEL" then
        local chId = tonumber(target)
        if not chId or chId <= 0 then
            DEFAULT_CHAT_FRAME:AddMessage("Trashed: invalid custom channel.")
            return
        end
        if GetChannelName then
            local id = GetChannelName(chId)
            if not id or id <= 0 then
                DEFAULT_CHAT_FRAME:AddMessage("Trashed: you are not in channel " .. tostring(chId) .. ".")
                return
            end
            chId = id
        end
        target = chId
    end
    W.CancelReportQueue()
    if not SendChatMessage then return end
    local lines = Meter.BuildReportLines(w, linesCount, false)
    if #lines == 0 then return end
    SendChatMessage(U.SafeChatLine(lines[1]), channel, nil, target)
    if #lines > 1 then
        if not S.reportFrame then S.reportFrame = CreateFrame("Frame") end
        S.reportQueue = { lines = lines, idx = 2, channel = channel, target = target, elapsed = 0 }
        S.reportFrame:SetScript("OnUpdate", function(self, dt)
            local q = S.reportQueue
            if not q or not SendChatMessage then
                S.reportQueue = nil
                self:SetScript("OnUpdate", nil)
                return
            end
            q.elapsed = q.elapsed + (dt or 0)
            if q.elapsed < 0.3 then return end
            q.elapsed = 0
            local line = q.lines[q.idx]
            if line then
                SendChatMessage(U.SafeChatLine(line), q.channel, nil, q.target)
            end
            q.idx = q.idx + 1
            if q.idx > #q.lines then
                S.reportQueue = nil
                self:SetScript("OnUpdate", nil)
            end
        end)
    end
end

function W.SendReport(w, channel)
    return W.ReportTo(w, channel)
end

function W.EnsureReportModal()
    if S.reportModal then return S.reportModal end
    local f = CreateFrame("Frame", "TrashedReportModal", UIParent)
    f:SetWidth(324); f:SetHeight(220)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.box = ns.MakeBox(f, 0, "OVERLAY")
    f.pills = {}
    f.selected = "PARTY"

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    f.title:SetText("Report Meter")
    ns.SetShadow(f.title)

    local function MakeBtn(label, w, h, onClick)
        local b = CreateFrame("Button", nil, f)
        b:SetWidth(w); b:SetHeight(h)
        b.box = ns.MakeBox(b, 0, "OVERLAY")
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.label:SetText(label)
        ns.SetShadow(b.label)
        b:SetHighlightTexture(ns.WHITE)
        b:GetHighlightTexture():SetVertexColor(1, 1, 1, .12)
        b:SetScript("OnClick", onClick)
        return b
    end

    f.close = MakeBtn("×", 22, 20, function() f:Hide() end)
    f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)

    f.whisperLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.whisperLbl:SetText("Whisper:")
    ns.SetShadow(f.whisperLbl)

    local wb = CreateFrame("EditBox", "TrashedReportWhisperBox", f)
    wb:SetWidth(220); wb:SetHeight(22)
    wb:SetAutoFocus(false)
    if wb.SetMaxLetters then wb:SetMaxLetters(48) end
    if wb.SetTextInsets then wb:SetTextInsets(6, 6, 0, 0) end
    wb.box = ns.MakeBox(wb, 0, "OVERLAY")
    wb:SetScript("OnEscapePressed", function() f:Hide() end)
    wb:SetScript("OnEnterPressed", function()
        if f.sendBtn and f.sendBtn.Click then f.sendBtn:Click() end
    end)
    f.whisperBox = wb

    f.linesLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.linesLbl:SetText("Lines:")
    ns.SetShadow(f.linesLbl)

    f.minusBtn = MakeBtn("-", 24, 22, function()
        local cfg = S.cfg
        local v = math.max(1, ((cfg and cfg.meterReportLines) or 5) - 1)
        if cfg then cfg.meterReportLines = v end
        W.RefreshReportModal()
    end)
    f.linesVal = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.linesVal:SetJustifyH("CENTER")
    f.linesVal:SetWidth(32)
    ns.SetShadow(f.linesVal)
    f.plusBtn = MakeBtn("+", 24, 22, function()
        local cfg = S.cfg
        local v = math.min(25, ((cfg and cfg.meterReportLines) or 5) + 1)
        if cfg then cfg.meterReportLines = v end
        W.RefreshReportModal()
    end)

    f.sendBtn = MakeBtn("Send", 96, 24, function()
        local target = f.selected == "WHISPER" and f.whisperBox:GetText() or nil
        local limit = (S.cfg and S.cfg.meterReportLines) or 5
        local win = f.win or S.win1
        f:Hide()
        W.ReportTo(win, f.selected, target, limit)
        if S.cfg and ns.SaveActiveProfile then ns.SaveActiveProfile() end
    end)
    f.cancelBtn = MakeBtn("Cancel", 80, 24, function() f:Hide() end)

    f.MakeBtn = MakeBtn
    tinsert(UISpecialFrames, "TrashedReportModal")
    f:Hide()
    S.reportModal = f
    return f
end

function W.RefreshReportModal()
    local f = S.reportModal
    if not f then return end
    local pal = U.MeterPalette(S.cfg)
    local snap = ns.db and ns.db.pixelSnap
    local cfg = S.cfg
    if (not cfg or cfg.meterGlassStyle ~= false) and ns.ApplyGlassChrome then
        ns.ApplyGlassChrome(f, f.box, pal, 0.94, snap, 1)
    else
        if ns.HideGlassChrome then ns.HideGlassChrome(f) end
        f.box:Set(pal.base, 0.97, pal.accent, 1, 1, snap)
    end
    f.title:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.title:SetTextColor(unpack(pal.ink))
    f.close.box:Set(pal.button, 0.9, pal.outline, 1, 0.5, snap)
    f.close.label:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.close.label:SetTextColor(unpack(pal.ink))

    local items = f.channelItems or C.reportChannels
    local cols, pw, ph, gap = 3, 96, 22, 6
    local startX, startY = 12, 34
    local stillValid = false
    for i, item in ipairs(items) do
        local b = f.pills[i]
        if not b then
            b = f.MakeBtn(item.label, pw, ph, function(self)
                f.selected = self.value
                W.RefreshReportModal()
            end)
            f.pills[i] = b
        end
        b.value = item.value
        if item.value == f.selected then stillValid = true end
        b.label:SetText(item.label)
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        U.Place(b, startX + col * (pw + gap), startY + row * (ph + gap), pw, ph, f)
        local active = f.selected == item.value
        b.box:Set(active and pal.buttonSelected or pal.button, active and 0.95 or 0.85, active and pal.accent or pal.outline, 1, active and 0.95 or 0.35, snap)
        b.label:SetFont(S.face or ns.UIFont(false), 11, "")
        b.label:SetTextColor(unpack(active and pal.accent or pal.ink))
        b:Show()
    end
    for i = #items + 1, #f.pills do f.pills[i]:Hide() end
    if not stillValid and items[1] then f.selected = items[1].value end

    local rows = math.ceil(#items / cols)
    local y = startY + rows * (ph + gap) + 6

    local showWhisper = f.selected == "WHISPER"
    U.Show(f.whisperLbl, showWhisper)
    U.Show(f.whisperBox, showWhisper)
    if showWhisper then
        f.whisperLbl:SetFont(S.face or ns.UIFont(false), 11, "")
        f.whisperLbl:SetTextColor(unpack(pal.muted))
        U.Place(f.whisperLbl, 12, y, 60, 22, f)
        f.whisperBox.box:Set(pal.field, 0.95, pal.outline, 1, 0.65, snap)
        f.whisperBox:SetFont(S.face or ns.UIFont(false), 11, "")
        f.whisperBox:SetTextColor(unpack(pal.ink))
        U.Place(f.whisperBox, 76, y, 236, 22, f)
        y = y + 28
    end

    f.linesLbl:SetFont(S.face or ns.UIFont(false), 11, "")
    f.linesLbl:SetTextColor(unpack(pal.muted))
    U.Place(f.linesLbl, 12, y, 48, 22, f)
    U.Place(f.minusBtn, 76, y, 24, 22, f)
    f.minusBtn.box:Set(pal.button, 0.9, pal.outline, 1, 0.5, snap)
    f.minusBtn.label:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.minusBtn.label:SetTextColor(unpack(pal.ink))
    U.Place(f.linesVal, 102, y, 32, 22, f)
    f.linesVal:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.linesVal:SetTextColor(unpack(pal.accent))
    f.linesVal:SetText(tostring((cfg and cfg.meterReportLines) or 5))
    U.Place(f.plusBtn, 136, y, 24, 22, f)
    f.plusBtn.box:Set(pal.button, 0.9, pal.outline, 1, 0.5, snap)
    f.plusBtn.label:SetFont(S.boldFace or ns.UIFont(true), 12, "")
    f.plusBtn.label:SetTextColor(unpack(pal.ink))
    y = y + 32

    f.sendBtn.label:SetText(f.selected == "DISCORD" and "Copy" or "Send")
    f.sendBtn.label:SetFont(S.boldFace or ns.UIFont(true), 11, "")
    f.sendBtn.label:SetTextColor(unpack(pal.accent))
    f.sendBtn.box:Set(pal.buttonSelected, 0.95, pal.accent, 1, 0.85, snap)
    U.Place(f.sendBtn, 12, y, 104, 24, f)
    f.cancelBtn.label:SetFont(S.face or ns.UIFont(false), 11, "")
    f.cancelBtn.label:SetTextColor(unpack(pal.ink))
    f.cancelBtn.box:Set(pal.button, 0.9, pal.outline, 1, 0.5, snap)
    U.Place(f.cancelBtn, 232, y, 80, 24, f)
    f:SetHeight(y + 34)
end

function W.OpenReportModal(w)
    local f = W.EnsureReportModal()
    f.win = w or S.win1
    local items = {}
    for i = 1, #C.reportChannels do items[i] = C.reportChannels[i] end
    local custom = U.GetJoinedChannels()
    for i = 1, math.min(9, #custom) do items[#items + 1] = custom[i] end
    f.channelItems = items
    local targetName = ""
    if UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")
        and (not UnitIsEnemy or not UnitIsEnemy("player", "target")) then
        targetName = UnitName("target") or ""
    elseif S.cfg and type(S.cfg.meterReportWhisper) == "string" then
        targetName = S.cfg.meterReportWhisper
    end
    f.whisperBox:SetText(targetName)
    W.RefreshReportModal()
    f:Show()
    if f.Raise then f:Raise() end
end

function W.OpenQuickSwitcher(w)
    local f = S.quickSwitcher
    if not f then
        f = CreateFrame("Frame", "TrashedQuickSwitcher", UIParent)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetClampedToScreen(true)
        f:EnableMouse(true)
        f.box = ns.MakeBox(f, 0, "OVERLAY")
        f.items = {}
        f:SetScript("OnUpdate", function(self)
            if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
                local focus = GetMouseFocus and GetMouseFocus()
                if focus ~= self and (not focus or focus:GetParent() ~= self) then self:Hide() end
            end
        end)
        tinsert(UISpecialFrames, "TrashedQuickSwitcher")
        S.quickSwitcher = f
    end
    if f:IsShown() and f.win == w then f:Hide(); return end
    f.win = w
    local pal = U.MeterPalette(S.cfg)
    local snap = ns.db and ns.db.pixelSnap
    if (not S.cfg or S.cfg.meterGlassStyle ~= false) and ns.ApplyGlassChrome then
        ns.ApplyGlassChrome(f, f.box, pal, 0.94, snap, 1)
    else
        if ns.HideGlassChrome then ns.HideGlassChrome(f) end
        f.box:Set(pal.chrome, 0.97, pal.accent, 1, 0.85, snap)
    end
    local entries = {}
    for _, item in ipairs(HUD.MenuItems(S.cfg)) do
        entries[#entries + 1] = { label = item.label, metric = item.value, active = (w.page == "Live" and w.metricIndex == item.value) }
    end
    for _, scope in ipairs(C.quickScopes) do
        entries[#entries + 1] = { label = scope, scope = scope, active = (w.page == scope) }
    end
    local cols, bw, bh, gap = 2, 114, 21, 3
    for i, e in ipairs(entries) do
        local b = f.items[i]
        if not b then
            b = CreateFrame("Button", nil, f)
            b.box = ns.MakeBox(b, 0, "OVERLAY")
            b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.label:SetPoint("LEFT", b, "LEFT", 7, 0)
            b.label:SetPoint("RIGHT", b, "RIGHT", -5, 0)
            b.label:SetJustifyH("LEFT")
            ns.SetShadow(b.label)
            b:SetHighlightTexture(ns.WHITE)
            b:GetHighlightTexture():SetVertexColor(1, 1, 1, .12)
            b:SetScript("OnClick", function(self)
                local targetWin = f.win or S.win1
                local entry = self.entry
                f:Hide()
                if not targetWin or not entry then return end
                if entry.metric then
                    targetWin.metricIndex = entry.metric
                    targetWin.avoidSpell = nil
                    W.Select(targetWin, "Live", targetWin.runOffset and targetWin.pinned)
                elseif entry.scope then
                    W.Navigate(targetWin, entry.scope)
                end
            end)
            f.items[i] = b
        end
        b.entry = e
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        U.Place(b, 6 + col * (bw + gap), 6 + row * (bh + gap), bw, bh, f)
        b.label:SetFont(S.face or ns.UIFont(false), 11, "")
        b.label:SetText(e.label)
        b.label:SetTextColor(unpack(e.active and pal.accent or (e.scope and pal.muted or pal.ink)))
        b.box:Set(e.active and pal.buttonSelected or pal.field, e.active and 0.9 or 0.55, e.active and pal.accent or pal.outline, 1, e.active and 0.8 or 0.15, snap)
        b:Show()
    end
    for i = #entries + 1, #f.items do f.items[i]:Hide() end
    local rows = math.ceil(#entries / cols)
    f:SetWidth(12 + cols * bw + (cols - 1) * gap)
    f:SetHeight(12 + rows * bh + (rows - 1) * gap)
    f:ClearAllPoints()
    if GetCursorPosition and UIParent and UIParent.GetEffectiveScale then
        local cx, cy = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx / sc, cy / sc)
    else
        f:SetPoint("CENTER", w.frame, "CENTER", 0, 0)
    end
    f:Show()
    if f.Raise then f:Raise() end
end

function W.ApplyAutoHide()
    local cfg = S.cfg
    if not cfg then return end
    local mode = cfg.meterAutoHide or 1
    local shouldHide = false
    if not S.preview and mode > 1 then
        local inCombat = (S.win1 and S.win1.inCombat) or (InCombatLockdown and InCombatLockdown()) or (Meter.Recording and Meter.Recording()) or false
        local inGroup = ((GetNumRaidMembers and GetNumRaidMembers() or 0) > 0) or ((GetNumPartyMembers and GetNumPartyMembers() or 0) > 0)
        local inInst = (IsInInstance and select(1, IsInInstance())) and true or false
        shouldHide = (mode == 2 and not inCombat)
            or (mode == 3 and not inGroup)
            or (mode == 4 and not inInst)
            or (mode == 5 and inCombat)
    end
    local hideAlpha = (cfg.meterAutoHideAlpha or 0) / 100
    for _, w in ipairs({ S.win1, S.win2 }) do
        local f = w and w.frame
        if f and f.SetAlpha then
            local hovered = (S.hover and S.hover.win == w)
                or (f.IsMouseOver and f:IsMouseOver())
                or (f.drag and f.drag.IsMouseOver and f.drag:IsMouseOver())
                or false
            f:SetAlpha((shouldHide and not hovered) and hideAlpha or 1)
        end
    end
end

function W.SyncWindow2Segment(noRender)
    local w1, w2, cfg = S.win1, S.win2, S.cfg
    if not w1 or not w2 or not cfg or cfg.meterSyncSegments == false then return end
    local targetSeg
    if w2.page == "Live" then targetSeg = w1.segment else targetSeg = w2.segment end
    local pinnedChanged = w2.pinned ~= w1.pinned
    if pinnedChanged or w2.segment ~= targetSeg then
        w2.pinned = w1.pinned
        if w2.page == "Live" then w2.segment = w1.segment end
        if pinnedChanged and w2.page == "Recap" then
            w2.page = "Deaths"
            w2.baseline = nil
        end
        w2.enemy, w2.actor, w2.avoidSpell, w2.offset = nil, nil, nil, 0
        if not noRender and U.Visible(w2) then W.Render(w2) end
    end
end

-- ---------------------------------------------------------------------------
-- Window Engine (W) — Shared by Window 1 (TrashedFrame) & Window 2 (TrashedFrame2)
-- ---------------------------------------------------------------------------

function W.Select(w, tab, rec, part, key, other, scroll)
    if not rec or tab == "Runs" then w.runOffset = nil end
    w.page, w.pinned, w.segment, w.actor = tab, rec, part, key
    if tab == "Live" then w.enemy, w.baseline = other, nil else w.enemy, w.baseline = nil, other end
    if tab ~= "Boss diff" and tab ~= "AbilityDiff" then w.focusBoss = nil end
    w.auto, w.avoidSpell = false, nil
    w.filter, w.offset = nil, scroll or 0
    W.Render(w)
    if w.id == 1 then W.SyncWindow2Segment() end
end

function W.Back(w)
    ns.ClosePicker(w.frame)
    local p = w.page
    if p == "Recap" then W.Select(w, "Deaths", w.pinned, nil, nil, nil, w.listOffset)
    elseif p == "RecordDiff" then w.fromRecords = nil; W.Select(w, "Records", w.pinned, nil, nil, nil, w.listOffset)
    elseif p == "AbilityDiff" then
        local target = w.fromRecords and "Records" or "Boss diff"
        w.fromRecords = nil
        W.Select(w, target, w.pinned, nil, nil, nil, w.listOffset)
    elseif w.avoidSpell then
        w.avoidSpell, w.offset = nil, w.rankOffset or 0
        W.Render(w)
    elseif w.actor then
        if w.auto then w.suppressed = w.part end
        W.Select(w, "Live", (w.segment or w.runOffset) and w.pinned, w.segment, nil, w.enemy, w.rankOffset)
    elseif w.enemy then W.Select(w, "Live", w.pinned, w.segment, nil, nil, w.enemy.offset)
    elseif w.segment then
        local target = w.fromRecords and "Records" or (w.segment.parts and "Pulls" or "Bosses")
        w.fromRecords = nil
        W.Select(w, target, w.pinned, nil, nil, nil, w.listOffset)
    elseif w.fromRecords then w.fromRecords = nil; W.Select(w, "Records", w.pinned, nil, nil, nil, w.listOffset)
    elseif p == "Diff" then W.Select(w, "Runs", w.pinned, nil, nil, nil, w.listOffset)
    elseif p ~= "Live" then W.Select(w, "Live", w.runOffset and w.pinned)
    elseif w.runOffset then W.Select(w, "Runs", nil, nil, nil, nil, w.runOffset)
    elseif w.pinned then W.Select(w, "Live") end
end

function W.Navigate(w, tab)
    if tab == "Timeline" then
        ns.ClosePicker(w.frame)
        if not S.timeline then S.timeline = ns.CreateTrashedTimeline(U.Short, U.DamageSchool) end
        if S.timeline:IsShown() then S.timeline:Hide()
        else
            local curRec = U.Current(w)
            local wantTab = 1
            if w.view then
                if w.view.report == "resources" then wantTab = 5
                elseif w.view.field == "taken" then wantTab = 2
                elseif w.view.field == "healing" then wantTab = 3
                elseif w.view.field == "received" then wantTab = 4
                end
            end
            S.timeline:Refresh(curRec, w.segment, S.palette, S.cfg.meterRaw, S.face, S.boldFace, S.flags, nil, wantTab)
            S.timeline:Show()
        end
        return
    end
    if tab == "Boss diff" then w.focusBoss, w.diffStat = w.segment, 1 end
    if (tab == "Bosses" or tab == "Compare" and w.view.report) and w.metricIndex ~= 1 then w.metricIndex = 1 end
    if tab == "Live" then
        w.suppressed = nil
        W.Select(w, "Live")
    elseif tab == "Deaths" and not w.pinned then W.Select(w, tab)
    else W.Select(w, tab, U.Current(w)) end
end

function W.Button(w, label, tip, fn)
    local b = CreateFrame("Button", nil, w.frame)
    b.tip, b.win = tip, w
    if label then
        b.label = U.Label(w, b, "CENTER", true)
        b.label:SetAllPoints(b)
        b.caption = label
    end
    b:SetHighlightTexture(ns.WHITE)
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, .09)
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", U.Tooltip)
    b:SetScript("OnLeave", U.Leave)
    b:SetScript("OnHide", U.Leave)
    w.buttons[#w.buttons + 1] = b
    return b
end

function W.ClickRow(b, button)
    local w = b.win
    if button == "RightButton" then
        if IsShiftKeyDown and IsShiftKeyDown() then W.OpenQuickSwitcher(w) else W.Back(w) end
        return
    end
    local d = b.data
    if not d then return end
    if d.avoidSpell then
        w.rankOffset, w.avoidSpell, w.offset = w.offset, d.avoidSpell, 0
        W.Render(w)
    elseif d.best then
        if d.recordPair then
            w.listOffset = w.offset
            w.fromRecords = true
            if d.best.scope == "instance" then
                W.Select(w, "RecordDiff", d.recordPair.rightRec, nil, nil, d.recordPair)
            else
                w.diffStat = 1
                W.Select(w, "AbilityDiff", d.recordPair.rightRec, nil, nil, d.recordPair)
            end
        elseif d.recordSingle then
            w.listOffset = w.offset
            w.fromRecords = true
            W.Select(w, "Live", d.recordSingle.rec, d.recordSingle.part)
        end
    elseif d.death or d.pair then
        w.listOffset = w.offset
        w.fromRecords = nil
        W.Select(w, d.death and "Recap" or "AbilityDiff", w.pinned, nil, nil, d.death or d.pair)
    elseif d.rec then
        if w.page == "Compare" then
            w.listOffset = w.offset
            W.Select(w, "Diff", U.Current(w), nil, nil, d.rec)
        else
            w.runOffset = w.offset
            W.Select(w, "Live", d.rec)
        end
    elseif d.part then
        w.listOffset = w.offset
        W.Select(w, "Live", U.Current(w), d.part)
    elseif d.victim then
        d.offset = w.offset
        W.Select(w, "Live", w.pinned, w.segment, nil, d)
    elseif d.key then
        w.rankOffset = w.offset
        W.Select(w, "Live", w.pinned, w.segment, d.key, w.enemy)
    elseif d.id then W.Back(w) end
end

function W.NewRow(w)
    local b = CreateFrame("Button", nil, w.frame)
    b.win = w
    b.stripe = b:CreateTexture(nil, "BACKGROUND")
    b.stripe:SetAllPoints(b)
    b.stripe:SetTexture(1, 1, 1, .055)
    b.bar = b:CreateTexture(nil, "BORDER")
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -1)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 1)
    b.left, b.amount, b.rate = U.Label(w, b, "LEFT", true), U.Label(w, b, "RIGHT", true), U.Label(w, b, "RIGHT", true)
    b.share = U.Label(w, b, "RIGHT", true)
    b.share:SetPoint("RIGHT", b.amount, "LEFT", -C.SHARE_GAP, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexCoord(.08, .92, .08, .92)
    b.originPip = b:CreateTexture(nil, "OVERLAY")
    b.originPip:Hide()
    b:SetHighlightTexture(ns.WHITE)
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, .1)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", W.ClickRow)
    b:SetScript("OnEnter", U.Tooltip)
    b:SetScript("OnLeave", U.Leave)
    b:SetScript("OnHide", U.Leave)
    w.rows[#w.rows + 1] = b
    return b
end

function W.Position(w)
    local f, cfg = w.frame, S.cfg
    local s = (f.GetScale and f:GetScale()) or 1
    if s <= 0 then s = 1 end
    if w.id == 1 then
        if S.preview then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", TrashedOptions, "TOPRIGHT", 8, 0)
        elseif not ns.ApplyAnchor or not ns.ApplyAnchor("trash_meter", f) then
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", (cfg.meterX or 0) / s, (cfg.meterY or 0) / s)
        end
    else
        if not ns.ApplyAnchor or not ns.ApplyAnchor("trash_meter2", f) then
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", (cfg.meter2X or 398) / s, (cfg.meter2Y or -380) / s)
        end
    end
end

function U.ShortTime(sec)
    if not sec or sec <= 0 then return nil end
    if sec >= 3600 then
        local h = math.floor(sec / 3600)
        local m = math.floor((sec % 3600) / 60)
        return fmt("%d:%02d:%02d", h, m, math.floor(sec % 60))
    elseif sec >= 60 then
        return fmt("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
    elseif sec >= 10 then
        return fmt("%.1fs", sec)
    end
    return fmt("%.2fs", sec)
end

function U.ParseDock(cfg)
    local s = cfg and cfg.meter2Dock
    if type(s) ~= "string" or s == "" then return nil end
    local side, dx, dy = s:match("^(%a+):([%-]?%d+),([%-]?%d+)$")
    dx, dy = tonumber(dx), tonumber(dy)
    if side and dx and dy then return side, dx, dy end
    return nil
end

function U.SaveDock(cfg, side)
    if not cfg then return end
    if not side then cfg.meter2Dock = ""; return end
    local dx = math.floor((cfg.meter2X or 0) - (cfg.meterX or 0) + .5)
    local dy = math.floor((cfg.meter2Y or 0) - (cfg.meterY or 0) + .5)
    cfg.meter2Dock = side .. ":" .. dx .. "," .. dy
end

function U.SnapToSibling(w, x, y, fw, fh)
    local other = w.id == 1 and S.win2 or S.win1
    if not other or not other.frame or not other.frame:IsShown() then return x, y end
    if IsShiftKeyDown and IsShiftKeyDown() then return x, y end
    local of = other.frame
    local ox, oy = of:GetCenter()
    if not ox or not oy then return x, y end
    local os = (of.GetScale and of:GetScale()) or 1
    if os <= 0 then os = 1 end
    ox, oy = ox * os, oy * os
    local ow, oh = of:GetWidth() * os, of:GetHeight() * os
    local SNAP, GAP = 14, 2 * os
    local L, R, T, B = x - fw / 2, x + fw / 2, y + fh / 2, y - fh / 2
    local oL, oR, oT, oB = ox - ow / 2, ox + ow / 2, oy + oh / 2, oy - oh / 2
    local side
    if T >= oB - SNAP and B <= oT + SNAP then
        if math.abs(L - (oR + GAP)) <= SNAP then x, side = oR + GAP + fw / 2, "right"
        elseif math.abs(R - (oL - GAP)) <= SNAP then x, side = oL - GAP - fw / 2, "left" end
        if side then
            if math.abs(T - oT) <= SNAP then y = oT - fh / 2
            elseif math.abs(B - oB) <= SNAP then y = oB + fh / 2 end
        end
    end
    if not side and R >= oL - SNAP and L <= oR + SNAP then
        if math.abs(T - (oB - GAP)) <= SNAP then y, side = oB - GAP - fh / 2, "bottom"
        elseif math.abs(B - (oT + GAP)) <= SNAP then y, side = oT + GAP + fh / 2, "top" end
        if side then
            if math.abs(L - oL) <= SNAP then x = oL + fw / 2
            elseif math.abs(R - oR) <= SNAP then x = oR - fw / 2 end
        end
    end
    return x, y, side, of
end

function U.ShowSnapGuide(target, side)
    if not target or not side then
        if S.snapGuide then S.snapGuide:Hide() end
        return
    end
    local g = S.snapGuide
    if not g then
        g = CreateFrame("Frame", nil, UIParent)
        g:SetFrameStrata("TOOLTIP")
        g.tex = g:CreateTexture(nil, "OVERLAY")
        g.tex:SetAllPoints(g)
        S.snapGuide = g
    end
    local a = (S.palette and S.palette.accent) or {.90, .90, .19}
    g.tex:SetTexture(a[1], a[2], a[3], .9)
    g:ClearAllPoints()
    if side == "right" then
        g:SetPoint("TOPLEFT", target, "TOPRIGHT", 0, 0)
        g:SetPoint("BOTTOMLEFT", target, "BOTTOMRIGHT", 0, 0)
        g:SetWidth(2)
    elseif side == "left" then
        g:SetPoint("TOPRIGHT", target, "TOPLEFT", 0, 0)
        g:SetPoint("BOTTOMRIGHT", target, "BOTTOMLEFT", 0, 0)
        g:SetWidth(2)
    elseif side == "top" then
        g:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 0, 0)
        g:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", 0, 0)
        g:SetHeight(2)
    else
        g:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, 0)
        g:SetPoint("TOPRIGHT", target, "BOTTOMRIGHT", 0, 0)
        g:SetHeight(2)
    end
    g:Show()
end

function U.AnchorDocked(target, anchor, side)
    target:ClearAllPoints()
    local ts = (target.GetScale and target:GetScale()) or 1
    if ts <= 0 then ts = 1 end
    local gap = 2 / ts * ((anchor.GetScale and anchor:GetScale()) or ts)
    if side == "right" then target:SetPoint("TOPLEFT", anchor, "TOPRIGHT", gap, 0)
    elseif side == "left" then target:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -gap, 0)
    elseif side == "bottom" then target:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
    else target:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, gap) end
end

function U.WinWidth(w, cfg)
    return w.sizingW or (w.id == 1 and cfg.meterWidth or (cfg.meter2W or 324))
end

function U.WinRows(w, cfg)
    return w.sizingRows or (w.id == 1 and cfg.meterRows or (cfg.meter2Rows or 5))
end

function U.AttachIcon(b, file, sz)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture(ns.TrashedMedia .. file)
    ic:SetPoint("CENTER")
    ic:SetWidth(sz or 14); ic:SetHeight(sz or 14)
    ic:Hide()
    b.icon = ic
end

function W.CreateWindow(id)
    local w = {
        id = id,
        rows = {},
        buttons = {},
        labels = {},
        page = "Live",
        metricIndex = 1,
        offset = 0,
        byOrigin = false,
        diffStat = 1,
        procSort = "Damage",
        inCombat = not not InCombatLockdown(),
    }
    local name = id == 1 and "TrashedFrame" or "TrashedFrame2"
    local f = CreateFrame("Frame", name, UIParent)
    w.frame = f
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    f.box = ns.MakeBox(f)
    if id == 1 then
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:RegisterEvent("PARTY_MEMBERS_CHANGED")
        f:RegisterEvent("RAID_ROSTER_UPDATE")
        f:RegisterEvent("PLAYER_ENTERING_WORLD")
        f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        f:RegisterEvent("MODIFIER_STATE_CHANGED")
        f:RegisterEvent("PLAYER_TARGET_CHANGED")
        f:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
        f:RegisterEvent("PLAYER_LOGOUT")
        f:SetScript("OnEvent", function(_, event)
            if event == "MODIFIER_STATE_CHANGED" then
                if S.hover and GameTooltip and GameTooltip:IsOwned(S.hover) then
                    U.Tooltip(S.hover)
                end
                return
            end
            if event == "PLAYER_LOGOUT" then
                W.CancelReportQueue()
                return
            end
            if event == "PLAYER_TARGET_CHANGED" or event == "UNIT_THREAT_LIST_UPDATE" then
                for _, win in ipairs({ S.win1, S.win2 }) do
                    if win and win.view and win.view.report == "threat" and U.Visible(win) then
                        W.Render(win)
                    end
                end
                return
            end
            if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
                local inC = event == "PLAYER_REGEN_DISABLED"
                w.inCombat = inC
                if S.win2 then S.win2.inCombat = inC end
                if S.cfg and S.cfg.meterCompact then W.RenderAll() end
            end
            W.ApplyAutoHide()
        end)
    end
    f:SetScript("OnEnter", function() if S.cfg and (S.cfg.meterAutoHide or 1) > 1 then W.ApplyAutoHide() end end)
    f:SetScript("OnLeave", function() if S.cfg and (S.cfg.meterAutoHide or 1) > 1 then W.ApplyAutoHide() end end)
    f:SetScript("OnMouseWheel", function(_, delta) w.offset = w.offset - delta; W.Render(w) end)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then W.OpenQuickSwitcher(w) else W.Back(w) end
        end
    end)
    f:SetScript("OnHide", function(self)
        ns.ClosePicker(self)
        if id == 1 then
            if S.timeline then S.timeline:Hide() end
            W.CancelReportQueue()
        end
        if S.hover and S.hover.win == w then U.Leave(S.hover) end
        w.sizing, w.sizingW, w.sizingRows, w.syncSizing = nil, nil, nil, nil
        self:SetScript("OnSizeChanged", nil)
        if f.drag then f.drag:SetScript("OnUpdate", nil) end
        U.ShowSnapGuide()
        w.animating = nil
        for _, b in ipairs(w.rows) do b.goal = nil end
        if id == 1 then self:SetScript("OnUpdate", nil) end
    end)
    f.drag = CreateFrame("Frame", nil, f)
    f.drag:SetScript("OnEnter", function() if S.cfg and (S.cfg.meterAutoHide or 1) > 1 then W.ApplyAutoHide() end end)
    f.drag:SetScript("OnLeave", function() if S.cfg and (S.cfg.meterAutoHide or 1) > 1 then W.ApplyAutoHide() end end)
    f.grip = W.Button(w, "//", "Drag to resize. The height snaps to whole rows.")
    f.grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
    f.grip.pip = f.grip:CreateTexture(nil, "OVERLAY")
    f.grip.pip:SetPoint("BOTTOMRIGHT", f.grip, "BOTTOMRIGHT", -1, 1)
    f.grip.pip:SetWidth(4); f.grip.pip:SetHeight(4)
    f.grip.pip:SetTexture(1, 1, 1, .45)
    f.grip.pip:Hide()
    local function OnSizing(_, sw, sh)
        if not w.sizing or not S.cfg then return end
        local newW = ns.Normalize(HUD.meterWidth, sw)
        local newRows = ns.Normalize(HUD.meterRows, (sh - w.trim) / w.step)
        if newW == w.sizingW and newRows == w.sizingRows then return end
        w.sizingW, w.sizingRows = newW, newRows
        W.Layout(w)
        W.Render(w)
        local other = id == 1 and S.win2 or S.win1
        local dSide = S.cfg.meterSyncDockSize ~= false and U.ParseDock(S.cfg) or nil
        if dSide and other and other.frame and other.frame:IsShown() then
            other.syncSizing = true
            other.sizingW, other.sizingRows = newW, newRows
            W.Layout(other)
            local attachSide = id == 1 and dSide
                or (dSide == "right" and "left" or dSide == "left" and "right" or dSide == "top" and "bottom" or "top")
            U.AnchorDocked(other.frame, f, attachSide)
            W.Render(other)
        end
    end
    local function OnDragGuide()
        if not f.drag.moving then
            f.drag:SetScript("OnUpdate", nil)
            U.ShowSnapGuide()
            return
        end
        local x, y = f:GetCenter()
        if not x or not y then U.ShowSnapGuide(); return end
        local s = (f.GetScale and f:GetScale()) or 1
        if s <= 0 then s = 1 end
        local xUI, yUI = x * s, y * s
        if id == 1 and S.win2 and S.win2.frame and S.win2.frame:IsShown() then
            local dSide, dx, dy = U.ParseDock(S.cfg)
            if dSide then
                local cx, cy = UIParent:GetCenter()
                local s2 = (S.win2.frame.GetScale and S.win2.frame:GetScale()) or 1
                if s2 <= 0 then s2 = 1 end
                S.win2.frame:ClearAllPoints()
                S.win2.frame:SetPoint("CENTER", UIParent, "CENTER", (xUI - cx + dx) / s2, (yUI - cy + dy) / s2)
                U.ShowSnapGuide()
                return
            end
        end
        local _, _, side, target = U.SnapToSibling(w, xUI, yUI, f:GetWidth() * s, f:GetHeight() * s)
        U.ShowSnapGuide(target, side)
    end
    local function Start(self)
        local cfg = S.cfg
        if not cfg or U.IsLocked(w, cfg) or U.IsClickThrough(w, cfg) or InCombatLockdown() then return end
        self.moving = true
        if self == f.grip then
            w.sizing = true
            w.sizingW, w.sizingRows = U.WinWidth(w, cfg), U.WinRows(w, cfg)
            w.preSizeW, w.preSizeH = f:GetWidth(), f:GetHeight()
            w.preSizeX, w.preSizeY = cfg.meterX or 0, cfg.meterY or 0
            f:SetScript("OnSizeChanged", OnSizing)
            f:StartSizing("BOTTOMRIGHT")
        else
            f.drag:SetScript("OnUpdate", OnDragGuide)
            f:StartMoving()
        end
    end
    local function Stop(self)
        if not self.moving then return end
        self.moving = nil
        w.sizing, w.sizingW, w.sizingRows = nil, nil, nil
        local sib = id == 1 and S.win2 or S.win1
        if sib then sib.syncSizing, sib.sizingW, sib.sizingRows = nil, nil, nil end
        f:SetScript("OnSizeChanged", nil)
        f.drag:SetScript("OnUpdate", nil)
        U.ShowSnapGuide()
        f:StopMovingOrSizing()
        local cfg = S.cfg
        local x, y = f:GetCenter()
        local cx, cy = UIParent:GetCenter()
        local s = (f.GetScale and f:GetScale()) or 1
        if s <= 0 then s = 1 end
        local xUI, yUI = x * s, y * s
        local wKey = id == 1 and "meterWidth" or "meter2W"
        local rKey = id == 1 and "meterRows" or "meter2Rows"
        local xKey = id == 1 and "meterX" or "meter2X"
        local yKey = id == 1 and "meterY" or "meter2Y"
        local anchorId = id == 1 and "trash_meter" or "trash_meter2"
        local dSide, dx, dy = U.ParseDock(cfg)
        if self == f.grip then
            local fw, fh = f:GetWidth(), f:GetHeight()
            cfg[wKey] = ns.Normalize(HUD.meterWidth, fw)
            cfg[rKey] = ns.Normalize(HUD.meterRows, (fh - w.trim) / w.step)
            xUI = xUI + (cfg[wKey] - fw) * s / 2
            yUI = yUI + (fh - w.trim - cfg[rKey] * w.step) * s / 2
            cfg[xKey], cfg[yKey] = math.floor(xUI - cx + .5), math.floor(yUI - cy + .5)
            local syncBoth = dSide and cfg.meterSyncDockSize ~= false and sib and sib.frame and sib.frame:IsShown()
            if syncBoth then
                local newW, newRows = cfg[wKey], cfg[rKey]
                local newH = w.trim + newRows * w.step
                local newWUI, newHUI, gapUI = newW * s, newH * s, 2 * s
                cfg.meterWidth, cfg.meter2W = newW, newW
                cfg.meterRows, cfg.meter2Rows = newRows, newRows
                cfg.meter2Custom = true
                if id == 1 then
                    if dSide == "right" then cfg.meter2X, cfg.meter2Y = math.floor(cfg.meterX + newWUI + gapUI + .5), cfg.meterY
                    elseif dSide == "left" then cfg.meter2X, cfg.meter2Y = math.floor(cfg.meterX - newWUI - gapUI + .5), cfg.meterY
                    elseif dSide == "bottom" then cfg.meter2X, cfg.meter2Y = cfg.meterX, math.floor(cfg.meterY - newHUI - gapUI + .5)
                    else cfg.meter2X, cfg.meter2Y = cfg.meterX, math.floor(cfg.meterY + newHUI + gapUI + .5) end
                else
                    if dSide == "right" then cfg.meterX, cfg.meterY = math.floor(cfg.meter2X - newWUI - gapUI + .5), cfg.meter2Y
                    elseif dSide == "left" then cfg.meterX, cfg.meterY = math.floor(cfg.meter2X + newWUI + gapUI + .5), cfg.meter2Y
                    elseif dSide == "bottom" then cfg.meterX, cfg.meterY = cfg.meter2X, math.floor(cfg.meter2Y + newHUI + gapUI + .5)
                    else cfg.meterX, cfg.meterY = cfg.meter2X, math.floor(cfg.meter2Y - newHUI - gapUI + .5) end
                end
                U.SaveDock(cfg, dSide)
            elseif id == 2 then
                cfg.meter2Custom = true
                if dSide then U.SaveDock(cfg, dSide) end
            elseif dSide and S.win2 and S.win2.frame and S.win2.frame:IsShown() then
                local newH = w.trim + cfg.meterRows * w.step
                local oldW, oldH = w.preSizeW or fw, w.preSizeH or fh
                local oldX, oldY = w.preSizeX or cfg.meterX, w.preSizeY or cfg.meterY
                if dSide == "right" then
                    cfg.meter2X = math.floor((cfg.meter2X or 0) + (cfg.meterX + cfg.meterWidth * s / 2) - (oldX + oldW * s / 2) + .5)
                elseif dSide == "left" then
                    cfg.meter2X = math.floor((cfg.meter2X or 0) + (cfg.meterX - cfg.meterWidth * s / 2) - (oldX - oldW * s / 2) + .5)
                elseif dSide == "bottom" then
                    cfg.meter2Y = math.floor((cfg.meter2Y or 0) + (cfg.meterY - newH * s / 2) - (oldY - oldH * s / 2) + .5)
                elseif dSide == "top" then
                    cfg.meter2Y = math.floor((cfg.meter2Y or 0) + (cfg.meterY + newH * s / 2) - (oldY + oldH * s / 2) + .5)
                end
                U.SaveDock(cfg, dSide)
            end
        elseif id == 1 and dSide and S.win2 and S.win2.frame and S.win2.frame:IsShown() then
            cfg.meterX, cfg.meterY = math.floor(xUI - cx + .5), math.floor(yUI - cy + .5)
            cfg.meter2X, cfg.meter2Y = cfg.meterX + dx, cfg.meterY + dy
            W.Position(S.win2)
        else
            local side
            xUI, yUI, side = U.SnapToSibling(w, xUI, yUI, f:GetWidth() * s, f:GetHeight() * s)
            cfg[xKey], cfg[yKey] = math.floor(xUI - cx + .5), math.floor(yUI - cy + .5)
            if id == 2 then
                cfg.meter2Custom = true
                U.SaveDock(cfg, side)
            elseif side then
                local flip = {right = "left", left = "right", top = "bottom", bottom = "top"}
                U.SaveDock(cfg, flip[side])
            end
        end
        if ns.GetAnchor and ns.GetAnchor(anchorId) then ns.SetAnchor(anchorId, nil) end
        if self == f.grip then Meter.Apply(cfg, ns.db.ebonhold) else W.Position(w) end
        U.SaveSettings()
        if ns.RefreshAnchoredChildren then ns.RefreshAnchoredChildren(anchorId) end
    end
    for _, handle in ipairs({f.drag, f.grip}) do
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", Start)
        handle:SetScript("OnDragStop", Stop)
        handle:HookScript("OnHide", Stop)
    end
    f.title = U.Label(w, f.drag, "LEFT", true)
    f.title:SetPoint("TOPLEFT", f.drag, "TOPLEFT", 0, 0)
    f.title:SetPoint("BOTTOMRIGHT", f.drag, "BOTTOMRIGHT", 0, 0)
    f.hdrTime = U.Label(w, f.drag, "RIGHT")
    f.hdrTime:SetPoint("TOPRIGHT", f.drag, "TOPRIGHT", -2, 0)
    f.hdrTime:SetPoint("BOTTOMRIGHT", f.drag, "BOTTOMRIGHT", -2, 0)
    f.hdrTime:SetWidth(48)
    f.hdrTime:Hide()
    if id == 1 then
        local tabs = {}
        for i, tab in ipairs(C.scopes) do tabs[i] = {label = tab, value = tab} end
        f.metric = ns.MakeDropdownButton(f, nil, 92, function(b)
            U.Leave(b)
            ns.OpenPicker(b, HUD.MenuItems(S.cfg), w.metricIndex, function(i)
                w.metricIndex = i
                if U.SpecialPage(w) then W.Select(w, "Live", w.runOffset and w.pinned) else W.Render(w) end
            end, U.MeterPalette(S.cfg))
        end)
        f.scope = ns.MakeDropdownButton(f, nil, 86, function(b)
            U.Leave(b)
            ns.OpenPicker(b, tabs, b.label:GetText(), function(tab) W.Navigate(w, tab) end, U.MeterPalette(S.cfg))
        end)
        f.scope.baseTip = "Live shows the current or last fight. Runs shows full totals.\nRecords keeps your instance and boss Personal Bests — click any record to compare side-by-side.\nDeaths shows the last 10 seconds. Right-click to go back."
        f.scope.tip = f.scope.baseTip
        U.AttachIcon(f.metric, "IconMetric.tga", 14)
        U.AttachIcon(f.scope, "IconScope.tga", 14)
        for _, b in ipairs({f.metric, f.scope}) do
            b.win = w
            b:SetScript("OnEnter", U.Tooltip)
            b:SetScript("OnLeave", U.Leave)
            b:SetScript("OnHide", U.Leave)
        end
        f.repBtn = W.Button(w, "Rep", "Report to chat / Copy for Discord", function(b)
            U.Leave(b)
            S.reportWin = w
            W.OpenReportModal(w)
        end)
        U.AttachIcon(f.repBtn, "IconReport.tga", 14)
        f.win2Btn = W.Button(w, "+2", "Toggle second meter window", function()
            if not S.cfg then return end
            local opening = not S.cfg.meterSecondWindow
            if opening then
                S.cfg.meter2Locked = false
                S.cfg.meter2ClickThrough = false
            end
            U.Save("meterSecondWindow", opening)
            Meter.Apply(S.cfg, ns.db.ebonhold)
            if ns.RefreshOptions then ns.RefreshOptions() end
        end)
        f.cog = W.Button(w, nil, "Trashed settings · /trashed settings", U.OpenSettings)
        f.cog.icon = f.cog:CreateTexture(nil, "ARTWORK")
        f.cog.icon:SetTexture(ns.TrashedMedia .. "MeterCog.tga")
        f.cog.icon:SetPoint("CENTER")
        f.cog.icon:SetWidth(16); f.cog.icon:SetHeight(16)
        f.header = {f.drag, f.metric, f.scope, f.repBtn, f.win2Btn, f.cog}
    else
        local secondItems = {}
        for i, label in ipairs(HUD.secondViews or {"Damage", "Healing", "Taken", "Deaths", "Utility", "Procs"}) do
            secondItems[i] = { label = label, value = i }
        end
        f.metric = ns.MakeDropdownButton(f, nil, 86, function(b)
            U.Leave(b)
            ns.OpenPicker(b, secondItems, S.cfg.meterSecondView or 2, function(i)
                U.Save("meterSecondView", i)
                w.syncedSecondViewIdx = nil
                W.SyncSecondView(w)
                W.Render(w)
            end, U.MeterPalette(S.cfg))
        end)
        f.metric.win = w
        f.metric.tip = "Choose what the second meter window displays."
        U.AttachIcon(f.metric, "IconMetric.tga", 14)
        f.metric:SetScript("OnEnter", U.Tooltip)
        f.metric:SetScript("OnLeave", U.Leave)
        f.metric:SetScript("OnHide", U.Leave)
        f.repBtn = W.Button(w, "Rep", "Report to chat / Copy for Discord", function(b)
            U.Leave(b)
            S.reportWin = w
            W.OpenReportModal(w)
        end)
        U.AttachIcon(f.repBtn, "IconReport.tga", 14)
        f.lockBtn = W.Button(w, "Lock", "Lock or unlock this window independently", function()
            if not S.cfg then return end
            U.Save("meter2Locked", not S.cfg.meter2Locked)
            W.Layout(w)
            W.Render(w)
        end)
        U.AttachIcon(f.lockBtn, "IconLock.tga", 14)
        f.closeBtn = W.Button(w, "×", "Hide second meter window", function()
            U.Save("meterSecondWindow", false)
            Meter.Apply(S.cfg, ns.db.ebonhold)
        end)
        f.header = {f.drag, f.metric, f.repBtn, f.lockBtn, f.closeBtn}
    end
    f.context = U.Label(w, f, "LEFT", true)
    f.action = W.Button(w, "", "View abilities. Right-click a bar to go back.", function()
        local r = w.rec
        if w.page ~= "Live" or w.actor or w.segment or w.view.buffs or w.view.report or not (r and r.meter) then W.Back(w)
        else
            w.rankOffset = w.offset
            W.Select(w, "Live", w.pinned, nil, w.view.incoming or r.meter.player)
        end
    end)
    f.category = W.Button(w, "", nil, function()
        if f.category.graph then return W.Navigate(w, "Timeline") end
        if w.page == "AbilityDiff" then w.diffStat = w.diffStat % #C.diffStats + 1
        elseif w.view.report == "damageType" then w.byOrigin = not w.byOrigin
        elseif w.view.report == "targets" then w.targetFilter = (w.targetFilter or 1) % #C.targetFilters + 1
        else
            local i = 1
            while C.filters[i] ~= (w.filter or "All") do i = i + 1 end
            i = i % #C.filters + 1
            w.filter = i > 1 and C.filters[i] or nil
            if w.auto and w.id == 1 then U.Save("meterSoloFilter", i) end
        end
        w.offset = 0
        W.Render(w)
    end)
    f.headerRule = f:CreateTexture(nil, "ARTWORK")
    f.headerRule:Hide()
    f.headTip = CreateFrame("Frame", nil, f)
    f.headTip.win = w
    f.headTip:SetScript("OnEnter", U.Tooltip)
    f.headTip:SetScript("OnLeave", U.Leave)
    f.headTip:SetScript("OnHide", U.Leave)
    f.headTip:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then W.OpenQuickSwitcher(w) else W.Back(w) end
        end
    end)
    f.headTip:SetScript("OnMouseWheel", function(_, delta) w.offset = w.offset - delta; W.Render(w) end)
    f.head, f.col1, f.col2 = U.Label(w, f), U.Label(w, f, "RIGHT"), U.Label(w, f, "RIGHT")
    f.footer, f.scroll = U.Label(w, f), U.Label(w, f, "RIGHT")
    f.empty = U.Label(w, f, "CENTER")
    local ctlList = id == 1 and {f.metric, f.scope, f.repBtn, f.win2Btn, f.cog, f.category, f.action}
        or {f.metric, f.repBtn, f.lockBtn, f.closeBtn, f.category, f.action}
    for _, b in ipairs(ctlList) do
        b.isControl = true
        if not b.box then b.box = ns.MakeBox(b) end
    end
    local function SortProcs(b)
        w.procSort, w.offset, w.columns = b.caption, 0, nil
        W.Render(w)
    end
    f.procHeaders = {
        W.Button(w, "Damage", "Rank by damage. The top effect fills the bar.", SortProcs),
        W.Button(w, "Procs", "Rank by activations. ~ means estimated, - means unknown.", SortProcs),
        W.Button(w, "Share", "Rank by share. Bars show the fraction of all your damage, excluding pets.", SortProcs),
    }
    for _, b in ipairs(f.procHeaders) do b.label:SetJustifyH("RIGHT") end
    if ns.RegisterAnchor then
        ns.RegisterAnchor(id == 1 and "trash_meter" or "trash_meter2", f, id == 1 and "Trashed" or "Trashed 2", function() W.Position(w) end)
    end
    return w
end

function W.SyncSecondView(w, noRender)
    if not w or w.id ~= 2 or not S.cfg then return end
    local idx = S.cfg.meterSecondView or 2
    if w.syncedSecondViewIdx ~= idx or not w.secondBasePage then
        local spec = C.secondMap[idx] or C.secondMap[2]
        local newMetric, newPage = spec[1], spec[2]
        w.syncedSecondViewIdx = idx
        w.secondBasePage = newPage
        w.metricIndex = newMetric
        w.view = C.views[newMetric]
        w.pinned, w.segment, w.actor, w.filter, w.enemy, w.baseline, w.offset = nil, nil, nil, nil, nil, nil, 0
        w.page = newPage
    end
    W.SyncWindow2Segment(noRender)
end

function W.Layout(w)
    local f, cfg = w.frame, S.cfg
    local isWin1 = w.id == 1
    local fw = U.WinWidth(w, cfg)
    local n = U.WinRows(w, cfg)
    local size = cfg.meterFontSize
    local h = math.max(cfg.meterRowHeight, size + 5)
    local compact = cfg.meterCompact and w.inCombat
    local header = not compact and cfg.meterHeader
    local context = not compact and cfg.meterContext
    local headings = not compact and cfg.meterHeadings
    local footer = not compact and cfg.meterFooter and (cfg.meterFooterTotal or cfg.meterFooterRate
        or cfg.meterFooterShare or cfg.meterFooterTime)
    local contextY = header and 28 or 3
    local top = contextY + (context and 23 or 0) + (headings and 19 or 0)
    local step = h + cfg.meterRowGap
    local bottom = top + n * step - cfg.meterRowGap
    local foot = footer and C.FOOT or 3
    local locked = U.IsLocked(w, cfg)
    local clickThrough = U.IsClickThrough(w, cfg)
    local mouse = not S.preview and not clickThrough
    w.rowHeight, w.step, w.top, w.compact, w.columns, w.mouse = h, step, top, compact, nil, mouse
    w.trim = top + foot - cfg.meterRowGap
    if not header then ns.ClosePicker(f) end
    for _, widget in ipairs(f.header) do U.Show(widget, header) end
    U.Show(f.headerRule, header)
    U.Show(f.head, headings)
    U.Show(f.headTip, headings)
    f.headTip:EnableMouse(mouse and headings)
    f.headTip:EnableMouseWheel(mouse and headings)
    U.Show(f.context, context)
    U.Show(f.footer, footer)
    U.Show(f.scroll, false) -- Pagination dropped cleanly per user request.
    f:SetMinResize(HUD.meterWidth.min, w.trim + HUD.meterRows.min * step)
    f:SetMaxResize(HUD.meterWidth.max, w.trim + HUD.meterRows.max * step)
    if not w.sizing then
        f:SetWidth(fw); f:SetHeight(bottom + foot)
    end
    f:EnableMouse(mouse)
    f:EnableMouseWheel(mouse)
    f.drag:EnableMouse(mouse and not locked)
    local strata = HUD.strataLevels and HUD.strataLevels[cfg.meterStrata or 2] or "MEDIUM"
    if f.SetFrameStrata and f:GetFrameStrata() ~= strata then f:SetFrameStrata(strata) end
    local scale = (cfg.meterScale or 100) / 100
    local oldScale = (f.GetScale and f:GetScale()) or 1
    if oldScale <= 0 then oldScale = 1 end
    local scaleChanged = f.SetScale and math.abs(oldScale - scale) > 0.001
    if scaleChanged then f:SetScale(scale) end
    if not w.sizing and not w.syncSizing then W.Position(w) end
    if scaleChanged and w.id == 1 then
        local dSide, dx, dy = U.ParseDock(cfg)
        if dSide and dx and dy then
            local ratio = scale / oldScale
            cfg.meter2X = math.floor((cfg.meterX or 0) + dx * ratio + .5)
            cfg.meter2Y = math.floor((cfg.meterY or 0) + dy * ratio + .5)
            U.SaveDock(cfg, dSide)
            if S.win2 and S.win2.frame and S.win2.frame:IsShown() then
                if S.win2.frame.SetScale then S.win2.frame:SetScale(scale) end
                W.Position(S.win2)
            end
        end
    end

    local pal = U.MeterPalette(cfg)
    local font = not ns.cjk and C.fonts[cfg.meterFont]
    S.face, S.boldFace, S.flags = font or ns.UIFont(false), font or ns.UIFont(true), C.outlines[cfg.meterOutline] or ns.FontFlags()
    local slim = fw < 280
    local iconMode = (cfg.meterHeaderStyle or 1) == 1 or slim
    w.slim, w.iconMode = slim, iconMode
    local pixel = ns.Pixel(f, 1)
    local glassOn = cfg.meterGlassStyle ~= false
    w.barTex = ns.ResolveBarTexture and ns.ResolveBarTexture(cfg.meterBarStyle, cfg.meterBarTextureLSM) or (cfg.meterBarStyle == 2 and ns.STOCK_BAR or ns.WHITE)
    local styleSig = fmt("%s:%d:%d:%d:%d:%d:%s:%d:%d:%.4f:%s:%d:%s", S.palSig or "", cfg.meterOpacity, cfg.meterBorder and 1 or 0,
        glassOn and 1 or 0, cfg.meterNumberFormat or 1, iconMode and 1 or 0, S.face or "", size, slim and 2 or (fw < 318 and 1 or 0), pixel, S.flags or "", cfg.meterBarStyle or 1, tostring(cfg.meterBarTextureLSM or ""))
    local styleChanged = w.styleSig ~= styleSig or not w.rowStyleCount or w.rowStyleCount < n
    if styleChanged then
        if glassOn and ns.ApplyGlassChrome then
            ns.ApplyGlassChrome(f, f.box, pal, cfg.meterOpacity / 100, ns.db.pixelSnap, cfg.meterBorder and 1 or 0)
        else
            if ns.HideGlassChrome then ns.HideGlassChrome(f) end
            f.box:Set(pal.sheet, cfg.meterOpacity / 100, pal.outline, cfg.meterBorder and 1 or 0, .88, ns.db.pixelSnap)
        end
    end
    if isWin1 then
        local rx = fw - 4
        if iconMode then
            local bw = slim and 20 or 22
            local by = slim and 5 or 4
            U.Place(f.cog, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.win2Btn, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.repBtn, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.scope, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.metric, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            local isz = slim and 14 or 15
            f.cog.icon:SetWidth(isz); f.cog.icon:SetHeight(isz)
        else
            local cogW, w2W, repW = 22, 22, 26
            local scopeW = fw >= 340 and 78 or (fw >= 312 and 68 or 64)
            local metricW = fw >= 340 and 96 or (fw >= 312 and 86 or 80)
            U.Place(f.cog, rx - cogW, 4, cogW, 22, f); rx = rx - cogW - 2
            U.Place(f.win2Btn, rx - w2W, 4, w2W, 22, f); rx = rx - w2W - 2
            U.Place(f.repBtn, rx - repW, 4, repW, 22, f); rx = rx - repW - 2
            U.Place(f.scope, rx - scopeW, 4, scopeW, 22, f); rx = rx - scopeW - 2
            U.Place(f.metric, rx - metricW, 4, metricW, 22, f); rx = rx - metricW - 2
            f.cog.icon:SetWidth(16); f.cog.icon:SetHeight(16)
        end
        w.hdrDragEnd = rx
        U.Place(f.drag, 8, 1, math.max(16, rx - 8), 28, f)
        if styleChanged then
            f.cog.icon:SetVertexColor(unpack(pal.ink))
            f.metric.icon:SetVertexColor(unpack(pal.accent))
            f.scope.icon:SetVertexColor(unpack(pal.ink))
            f.repBtn.icon:SetVertexColor(unpack(pal.ink))
        end
    else
        local rx = fw - 4
        if iconMode then
            local bw = slim and 20 or 22
            local by = slim and 5 or 4
            U.Place(f.closeBtn, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.lockBtn, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.repBtn, rx - bw, by, bw, bw, f); rx = rx - bw - 2
            U.Place(f.metric, rx - bw, by, bw, bw, f); rx = rx - bw - 2
        else
            local closeW, lockW, repW = 20, 30, 26
            local metricW = fw >= 340 and 90 or 76
            U.Place(f.closeBtn, rx - closeW, 4, closeW, 22, f); rx = rx - closeW - 2
            U.Place(f.lockBtn, rx - lockW, 4, lockW, 22, f); rx = rx - lockW - 2
            U.Place(f.repBtn, rx - repW, 4, repW, 22, f); rx = rx - repW - 2
            U.Place(f.metric, rx - metricW, 4, metricW, 22, f); rx = rx - metricW - 2
        end
        w.hdrDragEnd = rx
        U.Place(f.drag, 8, 1, math.max(16, rx - 8), 28, f)
        if styleChanged then
            f.metric.icon:SetVertexColor(unpack(pal.accent))
            f.repBtn.icon:SetVertexColor(unpack(pal.ink))
        end
    end
    for _, b in ipairs(isWin1 and {f.metric, f.scope, f.repBtn} or {f.metric, f.repBtn, f.lockBtn}) do
        if b.icon then U.Show(b.icon, iconMode) end
        if b.label then U.Show(b.label, not iconMode) end
        if b.arrow then U.Show(b.arrow, not iconMode) end
    end
    if header then
        U.Place(f.headerRule, 6, 27, fw - 12, pixel, f)
        if styleChanged then f.headerRule:SetTexture(pal.outline[1], pal.outline[2], pal.outline[3], 0.22) end
    end
    local actW, catW = slim and 40 or 52, slim and 48 or 58
    U.Place(f.context, 8, contextY, math.max(36, fw - actW - catW - 16), 23, f)
    U.Place(f.category, fw - actW - catW - 4, contextY, catW, 23, f)
    U.Place(f.action, fw - actW - 4, contextY, actW, 23, f)
    local grip = mouse and not locked and not compact
    local right = fw - (grip and 22 or 8)
    w.footerWidth = math.max(20, right - 9)
    U.Place(f.footer, 8, bottom, w.footerWidth, C.FOOT, f)
    U.Place(f.scroll, right - 1, bottom, 1, C.FOOT, f)
    f.grip:SetWidth(footer and 22 or 9); f.grip:SetHeight(footer and C.FOOT or 9)
    U.Show(f.grip.label, footer)
    U.Show(f.grip.pip, not footer and grip)
    if styleChanged and f.grip.pip then
        f.grip.pip:SetTexture(pal.muted[1], pal.muted[2], pal.muted[3], .55)
    end
    U.Show(f.grip, grip)
    U.Place(f.empty, 6, top, fw - 12, bottom - top, f)
    for i = 1, n do
        local b = w.rows[i] or W.NewRow(w)
        b.rowY = math.floor((i - 1) * step / pixel + .5) * pixel
        U.Place(b, 4, top + b.rowY, fw - 8, h, f)
        U.Show(b.stripe, cfg.meterBarStyle == 3 and i % 2 == 0)
        b.bar:SetAlpha(cfg.meterBarOpacity / 100)
        if w.barTex and w.barTex ~= ns.WHITE then b.bar:SetTexture(w.barTex)
        else b.bar:SetVertexColor(1, 1, 1, 1) end
        U.Place(b.icon, 3, 2, h - 4, h - 4, b)
        b.iconShown, b.pipIcon, b.goal = nil, nil, nil
    end
    for _, b in ipairs(w.rows) do b:EnableMouse(mouse) end
    local uiSize = math.min(size, fw < 318 and 11 or 12)
    if styleChanged then
        for _, l in ipairs(w.labels) do
            l:SetFont(l.bold and S.boldFace or S.face, l:GetParent().bar and size or uiSize, S.flags)
            ns.SetShadow(l)
        end
        f.scroll:SetText("")
    end
    for _, b in ipairs(w.buttons) do
        b:EnableMouse(mouse)
        if b.label then U.Paint(b.label, b.caption, pal.ink) end
    end
    local ctlList = isWin1 and {f.metric, f.scope, f.repBtn, f.win2Btn, f.cog, f.category, f.action}
        or {f.metric, f.repBtn, f.lockBtn, f.closeBtn, f.category, f.action}
    for _, b in ipairs(ctlList) do
        b:EnableMouse(mouse)
        if styleChanged then
            U.SetControlBox(b, pal, S.hover == b)
            if b.arrow then
                b.label:SetFont(S.boldFace, uiSize, S.flags)
                b.arrow:SetFont(S.face, uiSize - 1, "")
                b.arrow:SetTextColor(unpack(pal.muted))
            end
        end
    end
    if isWin1 then
        U.Paint(f.win2Btn.label, cfg.meterSecondWindow and "2" or "+2", cfg.meterSecondWindow and pal.accent or pal.ink)
    elseif f.lockBtn then
        local docked = U.ParseDock(cfg) ~= nil
        f.lockBtn.tip = (locked and "Window 2 is locked — click to unlock" or "Window 2 is unlocked — click to lock")
            .. (docked and "\nDocked to Window 1 (moves with Window 1; drag Window 2 away to undock)." or "")
        U.Paint(f.lockBtn.label, "Lock", locked and pal.accent or pal.muted)
        if f.lockBtn.icon then f.lockBtn.icon:SetVertexColor(unpack(locked and pal.accent or pal.muted)) end
    end
    w.styleSig, w.rowStyleCount = styleSig, n
end

function W.ColumnWidth(w, sample, minimum)
    local label = w.rows[1].share
    label:SetText(sample)
    return math.max(minimum, math.ceil(label:GetStringWidth()))
end

function W.Columns(w, mode, durations)
    local f, cfg = w.frame, S.cfg
    local fw = U.WinWidth(w, cfg)
    local procs = not S.preview and w.page == "Live" and w.view.report == "procs"
    local numFmt = cfg.meterNumberFormat or 1
    if w.columns == mode and w.durations == durations and w.procs == procs and w.numFmt == numFmt then return end
    w.columns, w.durations, w.procs, w.numFmt = mode, durations, procs, numFmt
    local h = w.rowHeight
    local slim = fw < 280
    local col = slim and W.ColumnWidth(w, "999.99M", 54) or math.max(62, math.ceil(4.5 * cfg.meterFontSize))
    if numFmt >= 3 then
        local sample = numFmt == 3 and "9,999,999,999" or "9999999999"
        col = math.min(math.floor(fw * 0.34), math.max(col, W.ColumnWidth(w, sample, 82)))
    end
    w.hideShare = fw < 255 and mode == 1 and not durations and not procs
    local share = 0
    local right = (slim and (mode == 3 or mode == 4)) and W.ColumnWidth(w, "100.0%", 40) or col
    if procs then
        share = W.ColumnWidth(w, numFmt >= 3 and "999,999,999" or "999.99M", numFmt >= 3 and 76 or 54) + C.SHARE_GAP
        col = W.ColumnWidth(w, "~99999", 40)
        right = W.ColumnWidth(w, "100.0%", 45)
    elseif (mode == 1 or durations) and not w.hideShare then
        share = W.ColumnWidth(w, durations and "000.00s" or "100.0%", 0) + C.SHARE_GAP
    end
    local gap = mode >= 5 and 0 or right + 6
    local x, y = fw - gap - col - 8, w.top - 19
    w.textWidth = math.max(48, x - share - 13)
    U.Place(f.head, 8, y, w.textWidth + (procs and 0 or share), 19, f)
    local headings = f.head:IsShown()
    U.Show(f.headTip, headings)
    if procs then
        U.Place(f.headTip, 8, y, math.max(1, w.textWidth), 19, f)
    else
        U.Place(f.headTip, 8, y, math.max(1, fw - 16), 19, f)
    end
    U.Show(f.col1, headings and not procs)
    U.Show(f.col2, headings and not procs)
    for _, b in ipairs(f.procHeaders) do
        U.Show(b, headings and procs)
        if procs then U.Paint(b.label, b.caption, w.procSort == b.caption and S.palette.accent or S.palette.ink) end
    end
    if procs then
        U.Place(f.procHeaders[1], x - share, y, share - C.SHARE_GAP, 19, f)
        U.Place(f.procHeaders[2], x, y, col, 19, f)
        U.Place(f.procHeaders[3], fw - right - 8, y, right, 19, f)
    else
        U.Place(f.col1, x, y, col, 19, f)
        U.Place(f.col2, fw - right - 8, y, right, 19, f)
    end
    local n = U.WinRows(w, cfg)
    for i = 1, n do
        local b = w.rows[i]
        U.Place(b.amount, x - 4, 0, col, h, b)
        U.Place(b.rate, fw - right - 12, 0, right, h, b)
        b.iconShown = nil
    end
end

function W.Icon(w, b, id)
    local icon
    if S.cfg.meterIcons and type(id) == "number" then
        icon = b.iconId == id and b.texture or id == 1 and "Interface\\Icons\\INV_Sword_04" or select(3, GetSpellInfo(id))
    end
    local shown = icon ~= nil
    if b.iconShown ~= shown then
        local shift = shown and w.rowHeight - 1 or 0
        U.Place(b.left, 5 + shift, 0, w.textWidth - shift, w.rowHeight, b)
        if shown then b.icon:Show() else b.icon:Hide() end
        b.iconShown = shown
    end
    if shown then
        if icon ~= b.texture then b.icon:SetTexture(icon); b.texture = icon end
        b.iconId = id
    end
end

function W.AmountRow(d, metric, sec)
    d.amount, d.sec = d[metric], sec
    d.left, d.right = U.Short(d.amount), U.Rate(d.amount, sec)
end

function W.PersonalLine(amount, total, sec, rate, extraAbsorb)
    local cfg = S.cfg
    local sp, n = C.summaryParts, 0
    for _, slot in ipairs(HUD.FooterOrder(cfg)) do
        if slot == 1 and cfg.meterFooterTotal then
            n = n + 1; sp[n] = U.Short(amount)
            if extraAbsorb and extraAbsorb > 0 then
                n = n + 1; sp[n] = U.Short(extraAbsorb) .. " abs"
            end
        elseif slot == 2 and cfg.meterFooterRate then
            n = n + 1
            sp[n] = U.Rate(amount, sec) .. (sec > 0 and " " .. rate or "")
        elseif slot == 3 and cfg.meterFooterShare then
            n = n + 1; sp[n] = U.Percent(amount, total)
        elseif slot == 4 and cfg.meterFooterTime then
            n = n + 1; sp[n] = fmt("%.2fs", sec)
        end
    end
    return table.concat(sp, " · ", 1, n)
end

function W.Summary(w, r, metric, sec, part)
    if not w.frame.footer:IsShown() then return end
    local view = w.view
    local tr = not view.field and r.trialResult
    if tr and tr.trial == 1 then
        local gap = tr.score - r.damageTotals.total
        return "Score " .. Comma(tr.score) .. " · gap " .. (gap > 0 and "+" or "") .. Comma(gap)
    end
    if tr and tr.trial == 3 then return fmt("%d waves · score %s", tr.crusaderWaves or tr.wavesCleared, Comma(tr.score)) end
    if not r.meter then return U.HasData(r) and "Log only · personal raw" or "Waiting for damage" end
    local amount = Meter.Personal(r, metric, view.field, part)
    local data = view.field and part[view.field] or part
    local absAmt = view.heal and not view.incoming and U.GetAbsorbs(r.meter, part, view.field, r.meter.player, nil, S.cfg.meterSplitPets) or 0
    return W.PersonalLine(amount, data and data[metric] or 0, sec, view.rate, absAmt)
end

function W.PassiveHover(w)
    local f = w.frame
    if f.IsMouseOver and not f:IsMouseOver() then
        if S.hover and S.hover.win == w then U.Leave(S.hover) end
        return
    end
    local focus = GetMouseFocus and GetMouseFocus()
    local b
    if not focus or focus == WorldFrame or focus == UIParent then
        local x, y = GetCursorPosition()
        local scale = f:GetEffectiveScale()
        x = x / scale - f:GetLeft()
        y = f:GetBottom() + f:GetHeight() - w.top - y / scale
        if x >= 4 and x < f:GetWidth() - 4 and y >= 0 then
            local n = w.id == 1 and S.cfg.meterRows or (S.cfg.meter2Rows or 5)
            for i = n, 1, -1 do
                local row = w.rows[i]
                if row and y >= row.rowY then
                    if y < row.rowY + w.rowHeight then b = row end
                    break
                end
            end
            if b and not b.data then b = nil end
        end
    end
    if S.hover and S.hover ~= b then U.Leave(S.hover) end
    if b and (S.hover ~= b or not GameTooltip:IsOwned(b)) then U.Tooltip(b) end
end

function W.Animate(w, dt)
    if not w or not w.animating then return end
    w.animating = false
    local t = math.min(1, dt / .12)
    for _, b in ipairs(w.rows) do
        if b.goal then
            b.progress = math.min(1, b.progress + t)
            if b.progress == 1 then
                b.bar:SetWidth(b.goal); b.goal = nil
            else
                b.bar:SetWidth(b.goal + (b.start - b.goal) * (1 - b.progress) ^ 2)
                w.animating = true
            end
        end
    end
end

-- Single shared throttled 0.2s update tick driving Window 1 & Window 2.
function W.Tick(_, dt)
    W.Animate(S.win1, dt)
    if S.cfg and S.cfg.meterSecondWindow and S.win2 then W.Animate(S.win2, dt) end
    S.elapsed = S.elapsed + dt
    if S.elapsed < .2 then return end
    S.elapsed = 0
    local w1, w2 = S.win1, S.win2
    local doDirty = S.dirty
    if doDirty or (w1 and w1.live) then W.Render(w1) end
    if w2 and S.cfg and S.cfg.meterSecondWindow and (doDirty or w2.live) then W.Render(w2) end
    if w1 and w1.passive then W.PassiveHover(w1) end
    if w2 and S.cfg and S.cfg.meterSecondWindow and w2.passive then W.PassiveHover(w2) end
    W.SyncTick()
end

function W.SyncTick()
    local w1, w2 = S.win1, S.win2
    if not w1 then return end
    local w2on = w2 and S.cfg and S.cfg.meterSecondWindow and U.Visible(w2)
    local need = w1.live or w1.passive or w1.animating or S.dirty
        or (w2on and (w2.live or w2.passive or w2.animating))
    w1.frame:SetScript("OnUpdate", need and W.Tick or nil)
end

function W.BarColor(w, d, r, display)
    local p, cfg = S.palette, S.cfg
    if d.tint then return d.tint[1], d.tint[2], d.tint[3], .34 end
    if d.color then
        local cr, cg, cb = d.color[1], d.color[2], d.color[3]
        return cr, cg, cb, .86 - .54 * (.25 * cr + .65 * cg + .10 * cb)
    end
    local view = display or w.view
    local c = not (view and view.heal) and cfg.meterSchoolColors and U.DamageSchool(d.school)
    if not c and cfg.meterClassColors then
        local rec = d.rec or r
        local m = rec and rec.meter
        local key = d.key or w.actor
        local source = m and m.sources[key]
        if source and source.owner then key, source = source.owner, m.sources[source.owner] end
        local class = d.class or source and source.classToken
        if not class and rec and rec.build and (d.rec or (m and key == m.player)) then class = rec.build.classToken end
        c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    end
    if c then
        return c.r, c.g, c.b, .86 - .54 * (.25 * c.r + .65 * c.g + .10 * c.b)
    end
    c = display.heal and p.ready or display.incoming and p.danger or p.accent
    return c[1], c[2], c[3], .33
end

function W.SetBar(w, b, width, animate)
    if animate and b.bar:IsShown() and math.abs(b.bar:GetWidth() - width) > .5 then
        if b.goal ~= width then b.start, b.goal, b.progress = b.bar:GetWidth(), width, 0 end
        w.animating = true
    else
        b.goal = nil
        b.bar:SetWidth(width)
    end
    b.bar:Show()
end

function W.Headings(mode, left, right, rate)
    if mode == 2 then right = rate
    elseif mode == 3 then right = "Share"
    elseif mode == 4 then left, right = rate, "Share"
    elseif mode >= 5 then left, right = mode == 5 and left or mode == 6 and rate or "Share", "" end
    return left, right
end

function W.FormatValues(d, mode, total, sec, rateSec)
    local effSec = rateSec or sec
    d.share = total > 0 and d.amount / total * 100 or 0
    local share = fmt("%.1f%%", d.share)
    if mode == 1 then d.percent = share end
    if mode == 4 or mode == 6 then d.left = U.Rate(d.amount, effSec)
    elseif mode == 7 then d.left = share
    else d.left = U.Short(d.amount) end
    if mode <= 2 then d.right = U.Rate(d.amount, effSec)
    elseif mode <= 4 then d.right = share end
    return share
end

function W.DrawRows(w, list, n, start, r, display, peak, smooth)
    local p, cfg = S.palette, S.cfg
    local fw = U.WinWidth(w, cfg)
    w.animating = false
    for i, b in ipairs(w.rows) do
        local d, prev = i <= n and list[start + i] or nil, b.data
        b.data = d
        if d then
            W.Icon(w, b, d.iconId or d.id)
            local oc = d.kind and C.origins[d.kind]
            if oc then
                if b.pipIcon ~= b.iconShown then
                    U.Place(b.originPip, b.iconShown and 1 or 0, 2, 2, w.rowHeight - 4, b)
                    b.pipIcon = b.iconShown
                end
                b.originPip:SetTexture(oc[1], oc[2], oc[3], 1)
                b.originPip:Show()
            else
                b.originPip:Hide()
            end
            local name = d.caption or d.name
            if cfg.meterRanks and (S.preview or w.page == "Live") then name = (start + i) .. ". " .. name end
            U.Paint(b.left, name, d.boss and p.accent or (d.isPB or (d.part and d.part.best)) and p.ready or p.ink)
            local shareTxt = (w.hideShare and not d.procDamage and not d.duration) and ""
                or (d.procDamage and U.Short(d.procDamage) or d.duration or d.percent)
            U.Paint(b.share, shareTxt, p.ink)
            U.Paint(b.amount, d.left, w.page == "Recap" and d.tint or p.ink)
            U.Paint(b.rate, d.right, p.ink)
            local value = d.value or d.amount
            U.Show(b.stripe, (cfg.meterBarStyle == 3 or peak == 0) and i % 2 == 0)
            if peak > 0 and value and value > 0 then
                local same = smooth and prev and prev.name == d.name and prev.key == d.key and prev.id == d.id and prev.caption == d.caption
                W.SetBar(w, b, (fw - 8) * value / peak, same)
                if w.barTex and w.barTex ~= ns.WHITE then b.bar:SetVertexColor(W.BarColor(w, d, r, display))
                else b.bar:SetTexture(W.BarColor(w, d, r, display)) end
            else b.goal = nil; b.bar:Hide() end
            b:Show()
            if S.hover == b and GameTooltip:IsOwned(b) then U.Tooltip(b) end
        else b.goal = nil; b.originPip:Hide(); b:Hide() end
    end
end

function W.RenderPreview(w)
    local f, cfg = w.frame, S.cfg
    local display = w.metricIndex <= 4 and C.views[w.metricIndex] or C.views[1]
    local p, mode, n = S.palette, cfg.meterColumns, cfg.meterRows
    local total, sec, list = 0, 60, {}
    for i = 1, n do
        local class = C.classes[(i - 1) % #C.classes + 1]
        local amount = (4500 - 200 * (i - 1)) * sec
        local name = i == 1 and "Preview" or class .. (i > #C.classes and " 2" or "")
        list[i] = {name = name, class = class:upper():gsub(" ", ""), amount = amount, sec = sec}
        total = total + amount
    end
    for _, d in ipairs(list) do W.FormatValues(d, mode, total, sec) end
    W.Columns(w, mode)
    local left, right = W.Headings(mode, display.column, display.rate, display.rate)
    U.Paint(f.title, "Preview", p.accent)
    if f.hdrTime then
        if w.iconMode then
            f.title:ClearAllPoints()
            f.title:SetPoint("TOPLEFT", f.drag, "TOPLEFT", 0, 0)
            f.title:SetPoint("BOTTOMRIGHT", f.drag, "BOTTOMRIGHT", -46, 0)
            U.Paint(f.hdrTime, "1:00", p.muted)
            f.hdrTime:Show()
        else
            f.title:ClearAllPoints()
            f.title:SetAllPoints(f.drag)
            f.hdrTime:Hide()
        end
    end
    U.Paint(f.metric.label, HUD.meterViews[display == C.views[1] and 1 or w.metricIndex], p.accent)
    U.Paint(f.scope.label, "Sample", p.ink)
    f.context:SetWidth(cfg.meterWidth - 16)
    U.Paint(f.context, "Preview · sample group", p.ink)
    f.action:Hide(); f.category:Hide()
    U.Paint(f.head, display.head .. " · " .. U.Short(total), p.ink)
    f.headTip.tip = "Preview sample · drag header to move"
    U.Paint(f.col1, left, p.ink); U.Paint(f.col2, right, p.ink)
    U.Paint(f.empty, "", p.muted); f.scroll:SetText("")
    if f.footer:IsShown() then U.Paint(f.footer, W.PersonalLine(list[1].amount, total, sec, display.rate), p.ink) end
    W.DrawRows(w, list, n, 0, nil, display, list[1].amount)
    w.live, w.passive = false, false
    W.SyncTick()
end

function W.RenderData(w, r, m, part, list, cfg, p)
    local view = w.view
    local metric = cfg.meterRaw and "raw" or "effective"
    local display = w.enemy and C.views[1] or view
    local title, head, left, right = r and U.Title(r) or "Waiting for combat", display.head, display.column, display.rate
    local foot = ""
    local empty = cfg.meterWorld and "Ready for your next pull" or (_G.ProjectEbonhold and "Dungeons, raids and Trials" or "Dungeons and raids")
    local total, peak, mode = 0, 0, 2
    w.headTip = nil

    if w.page == "Deaths" or w.page == "Recap" then
        title, head, left, right, foot, empty = R.DeathRows(w, list, r)
    elseif w.page == "Records" then
        title, head, left, right, foot, empty = R.Records(w, list)
    elseif w.page == "RecordDiff" then
        title, head, left, right, foot, empty = R.RecordDiff(w, list, metric)
    elseif w.page == "Boss diff" then
        title, head, left, right, foot, empty = R.PairsForRun(w, list, r, metric)
    elseif w.page == "AbilityDiff" then
        title, head, left, right, foot, empty = R.AbilityDiff(w, list, r, metric)
    elseif w.page == "Runs" or w.page == "Compare" then
        title = w.page == "Compare" and r and ("Compare run " .. U.Title(r)) or "Run history"
        head, empty = view.incoming and view.personal or "Personal · includes pets", "No matching recorded runs"
        if view.buffs then head, left, right = "Run", "Buffs", "Combat" end
        if view.report then head, left, right = "Choose a run", "Pulls", "Combat" end
        local logOnly = false
        local sessions = Log.GetSessions()
        for i = #sessions, 1, -1 do
            local s = sessions[i]
            if U.HasData(s, view.field) and (not view.report or s.meter) and (w.page == "Runs" or r and r ~= s and U.HasData(r, view.field)) then
                local d = U.Entry(list, U.Title(s) .. (s.meter and "" or " *"))
                d.rec = s
                if s.best and w.page == "Runs" then
                    d.caption = d.name .. "  [PB]"
                    d.isPB = true
                end
                local basis = metric
                if w.page == "Compare" then
                    d.rating, d.reason = U.MatchRuns(s, r)
                    if not s.meter or not r.meter then basis = "raw" end
                    d.metric = basis
                    if s.kind == r.kind and s.zone == r.zone and s.trial == r.trial then
                        d.caption = "#" .. s.id .. "  " .. (d.rating == 1 and "Similar · " .. d.reason or d.reason)
                    else d.caption = U.Title(s) end
                    d.tint = d.rating == 1 and p.ready or d.rating == 2 and p.warn or p.danger
                end
                if view.report then d.left, d.right = s.meter.count, fmt("%.2fs", U.Time(w, s))
                elseif view.buffs then U.BuffSummary(d, s.meter, U.Time(w, s))
                else
                    d.amount, d.sec = Meter.Personal(s, basis, view.field), U.Time(w, s)
                    d.left, d.right = U.Short(d.amount), U.Rate(d.amount, d.sec)
                end
                if not s.meter then logOnly = true end
            end
        end
        if w.page == "Compare" then
            head, foot = "Pick a baseline", fmt("%d %s", #list, #list == 1 and "run" or "runs")
            w.headTip = "Click a baseline run to compare · Hover for match details · Right-click to go back"
            empty = "Record another run with this metric"
            table.sort(list, function(a, b)
                if a.rating ~= b.rating then return a.rating < b.rating end
                return a.rec.id > b.rec.id
            end)
        else
            foot = fmt("%d %s", #list, #list == 1 and "run" or "runs") .. (logOnly and " · * raw" or "")
            w.headTip = "Click a run to inspect · Right-click to go back"
        end
    elseif w.page == "Diff" then
        if not m or not w.baseline.meter then metric = "raw" end
        w.rating, w.reason = U.MatchRuns(w.baseline, r)
        w.compareMetric = metric
        title = C.ratings[w.rating] .. " · " .. w.reason
        head, left, right = "Whole runs", "Base #" .. w.baseline.id, "Run #" .. r.id
        U.Compare(w, list, w.baseline, r, metric, w.rating == 1)
        local clock = r.kind == "trial" and "elapsed" or "combat"
        if (w.baseline.kind == "trial") ~= (r.kind == "trial") then clock = "mixed clocks" end
        foot = view.buffs and "Buff uptime · combat time" or ((metric == "raw" and "Raw" or "Effective")
            .. (view.incoming and " · to you" or " · you + pets") .. " · " .. clock)
        w.headTip = "Hover a row for before/after details · Right-click to go back"
    elseif w.page == "Bosses" or w.page == "Pulls" then
        head = w.page == "Pulls" and "Pulls" or "Boss damage taken"
        empty = w.page == "Pulls" and "No recorded pulls" or "No identified boss targets"
        if view.buffs then left, right = "Buffs", "Combat" end
        if view.report then head, left, right = "Choose a pull", view.report == "resources" and "Gained" or "Damage", "Combat" end
        if m then
            for i = #m.pulls, 1, -1 do
                local pull = m.pulls[i]
                if w.page == "Pulls" then
                    local data = view.field and pull[view.field] or pull
                    if data then
                        local d = U.Entry(list, pull.number .. "  " .. pull.name)
                        d.part = pull
                        if pull.best then d.caption = d.name .. "  [PB]" end
                        if view.report then
                            local val = view.report == "resources" and (pull.resources and pull.resources.total or 0) or pull[metric]
                            d.left, d.right = U.Short(val), fmt("%.2fs", U.Time(w, r, pull))
                        elseif view.buffs then U.BuffSummary(d, pull, U.Time(w, r, pull))
                        else
                            d.raw, d.effective = data.raw, data.effective
                            W.AmountRow(d, metric, U.Time(w, r, pull))
                            d.duration = Meter.DurationLabel(d.sec)
                        end
                    end
                else
                    for name, bp in pairs(pull.parts) do
                        if name ~= "" then
                            local d = U.Entry(list, pull.number .. "  " .. name)
                            d.part, d.raw, d.effective = bp, bp.raw, bp.effective
                            if bp.best then d.caption = d.name .. "  [PB]" end
                            W.AmountRow(d, metric, U.Time(w, r, bp))
                            d.duration = Meter.DurationLabel(d.sec)
                        end
                    end
                end
            end
            foot = w.page == "Bosses" and fmt("%d %s", #list, #list == 1 and "boss" or "bosses")
                or (m.count == #m.pulls and fmt("%d %s", m.count, m.count == 1 and "pull" or "pulls") or fmt("%d pulls (latest %d)", m.count, #m.pulls))
        end
        w.headTip = w.page == "Bosses" and "Boss targets only (excludes adds) · Click to inspect · Right-click to go back"
            or "Click a pull to inspect · Right-click to go back"
    elseif w.page == "Live" and view.report == "threat" then
        empty = UnitExists and UnitExists("target") and "No threat data for target" or "Target an enemy to see threat"
        foot, peak = R.threat(w, list)
        peak = peak or 0
    elseif r then
        local sec = U.Time(w, r, part)
        if w.segment then
            local pnum = (part and part.number) or w.segment.number
            title = (pnum and ("Pull " .. pnum) or ("#" .. r.id)) .. "  " .. w.segment.name
        elseif part ~= m then
            title = (Meter.Recording() and ("Pull " .. part.number) or "Last") .. " · " .. part.name
        end
        if w.enemy then
            part, title = w.enemy.victim, w.enemy.name
            local stop = part.endT or w.enemy.pull.startT + U.Time(w, r, w.enemy.pull)
            sec = math.max(0, stop - part.startT)
        end
        if display.report then
            empty = "No " .. (HUD.meterViews[w.metricIndex] or "report"):lower() .. " data recorded"
            if part then
                local rHead
                foot, peak, rHead = R[view.report](w, list, m, part, metric, sec)
                if rHead then head = rHead end
                peak = peak or 0
            else foot = "Log only" end
        elseif view.buffs then
            foot = fmt("Combat · %.2fs", sec)
            w.headTip = "Your buff uptime during combat · Right-click to go back"
            if part and part.buffs then
                U.BuffRows(list, m, part, sec)
                peak = sec
                empty = sec > 0 and "No buffs recorded" or "No combat time"
            else
                empty = r.finalized and "Buffs not recorded for this run" or "Waiting for combat"
            end
        elseif view.field and not (part and (part[view.field] or (view.field == "taken" and part.takenBy))) then
            empty = view.field == "healing" and "No healing done" or "No " .. view.personal:lower()
            foot = part and fmt("Combat · %.2fs", sec) or (r.finalized and "No data" or "Recording")
        elseif m then
            empty = part ~= m and not Meter.Recording() and "No damage dealt" or "Waiting for damage"
            local raidTaken = U.UseRaidTaken(w, part)
            local rowField = raidTaken and "takenBy" or view.field
            local rows, rowTotal = Meter.Rows(m, part, w.actor, cfg.meterSplitPets, metric, w.filter, rowField)
            for i = 1, #rows do list[i] = rows[i] end
            total = rowTotal
            peak = list[1] and list[1][metric] or 0
            if w.actor then
                head = w.actor == true and view.personal or (m.sources[w.actor] and m.sources[w.actor].name or "Unknown")
                right, empty = "Share", "No matching abilities"
                w.headTip = "Click a row or right-click to go back · Origin pip: Echo (violet) / Affix (cyan) / Native (steel) / Other (amber)"
            else
                head = (raidTaken and "Raid taken" or display.head) .. " · " .. U.Short(total)
                w.headTip = w.enemy and "Click a player for abilities · Right-click to go back" or "Click a row to drill down · Right-click to go back"
            end
            mode = w.actor and cfg.meterColumns == 1 and 3 or cfg.meterColumns
            left, right = W.Headings(mode, left, right, display.rate)
            local shown = 0
            local useActive = cfg.meterActiveTime ~= false and not w.enemy and not view.incoming
            local rateSeg = rowField and part and part[rowField] or part
            local nameCounts
            if w.actor then
                nameCounts = {}
                for _, d in ipairs(list) do nameCounts[d.name] = (nameCounts[d.name] or 0) + 1 end
            end
            for _, d in ipairs(list) do
                d.amount, d.sec, d.rowField = d[metric], sec, rowField
                shown = shown + d.amount
                local _, effSec = U.ActorDisplayRate(rateSeg, d.key, d.amount, sec, useActive)
                local share = W.FormatValues(d, mode, total, sec, effSec)
                if view.heal and not view.incoming then
                    d.absorbs = U.GetAbsorbs(m, part, rowField, d.key, d.id, cfg.meterSplitPets)
                end
                if w.actor then
                    d.peak = metric == "raw" and d.maxRaw or d.maxEffective
                    d.caption = (nameCounts[d.name] > 1 and type(d.id) == "number") and (d.name .. " #" .. d.id) or d.name
                else
                    local clickTxt = U.IsClickThrough(w, cfg) and "" or (raidTaken and "Click for hits taken · " or "Click for abilities · ")
                    local extra = ""
                    if view.heal and d.absorbs and d.absorbs > 0 then extra = " · " .. U.Short(d.absorbs) .. " abs" end
                    d.hint = clickTxt .. share .. (view.heal and " of healing" or (raidTaken and " of damage taken" or " of damage")) .. extra
                end
            end
            if w.filter then head = fmt("%s · %.1f%%", U.Short(shown), total > 0 and 100 * shown / total or 0) end
            if w.enemy then
                foot = Meter.DurationLabel(sec) .. " · " .. U.Short(total) .. " · " .. U.Rate(total, sec) .. (sec > 0 and " DPS" or "")
            elseif w.segment then
                local data = rowField and part[rowField] or part
                foot = fmt("Selected · %s · %.2fs", U.Short(data[metric]), sec)
            else
                foot = W.Summary(w, r, metric, sec, part)
            end
        elseif U.HasData(r) then
            foot = W.Summary(w, r, metric, sec)
            local amount = r.damageTotals.total
            local d = U.Entry(list, r.build and r.build.name or "You", U.Short(amount), U.Rate(amount, sec))
            d.amount, d.sec, d.hint = amount, sec, "This log has no per-ability data."
        else
            empty = r.kind == "trial" and "Waiting for Trial damage" or "Waiting for the first hit"
        end
    elseif cfg.meterWorld then empty = "Ready for your next pull" end
    return display, title, head, left, right, foot, empty, total, peak, mode
end

function W.Render(w)
    if not w or not U.Visible(w) then return end
    local f, cfg = w.frame, S.cfg
    if w.id == 1 and S.preview then
        if Meter.Recording() or InCombatLockdown() then ns.TrashedProfiles.Finish(false); return end
        return W.RenderPreview(w)
    end
    if w.id == 1 then S.dirty = false end
    if w.compact ~= (cfg.meterCompact and w.inCombat) then W.Layout(w) end
    if w.id == 2 then W.SyncSecondView(w, true) end
    local targetView = C.views[w.metricIndex]
    if not targetView then
        w.metricIndex = HUD.MenuItems(cfg)[1].value
        targetView = C.views[w.metricIndex] or C.views[1]
    end
    local changed = w.view ~= targetView
    if changed then
        w.view, w.actor, w.filter, w.enemy, w.avoidSpell, w.offset = targetView, nil, nil, nil, nil, 0
        if w.page == "Diff" or (w.view.report and w.page == "Compare") or (w.metricIndex ~= 1 and w.page == "Bosses") then
            w.page, w.baseline, w.pinned = "Live", nil, w.runOffset and w.pinned
        end
    end
    local r = U.Current(w)
    local m = r and r.meter
    if not m then
        w.segment, w.actor, w.filter, w.enemy = nil, nil, nil, nil
        if w.page == "Recap" then w.page, w.baseline = "Deaths", nil end
        if w.page == "AbilityDiff" then w.page, w.baseline = "Boss diff", nil end
    end
    if w.split ~= cfg.meterSplitPets then
        w.split = cfg.meterSplitPets
        if w.actor then w.actor, w.filter, w.offset = nil, nil, 0 end
    end
    if changed and w.segment and not w.segment.parts then
        local boss = w.segment
        w.segment = nil
        for _, pull in ipairs(m.pulls) do
            if pull.parts[boss.name] == boss then w.segment = pull; break end
        end
    end
    local part = w.segment or m
    if w.page == "Live" and not w.pinned and m then
        if r.kind ~= "trial" then part = m.pulls[#m.pulls] or m end
        if w.part ~= part then w.actor, w.filter, w.enemy, w.offset = nil, nil, nil, 0 end
    end
    local solo = w.id == 1 and w.page == "Live" and not w.pinned and cfg.meterSolo and w.metricIndex == 1
        and m and m.player and m.pulls[#m.pulls] and not m.pulls[#m.pulls].grouped
    if not solo or w.suppressed ~= part then w.suppressed = nil end
    if solo and not w.suppressed and (not w.actor or w.auto) then
        local selected = cfg.meterSoloFilter > 1 and C.filters[cfg.meterSoloFilter] or nil
        if not w.auto or selected ~= w.filter then w.rankOffset, w.offset = 0, 0 end
        w.actor, w.filter, w.auto = m.player, selected, true
    elseif w.auto then
        w.actor, w.filter, w.offset, w.auto = nil, nil, 0, false
    end
    local smooth = cfg.meterSmooth and w.page == "Live" and Meter.Recording() and not changed
        and part == w.part and w.actor == w.prevActor and w.filter == w.prevFilter and w.raw == cfg.meterRaw
        and w.prevPage == w.page and w.columns ~= nil
    w.rec, w.part, w.prevActor, w.prevFilter, w.raw, w.prevPage = r, part, w.actor, w.filter, cfg.meterRaw, w.page
    if w.page == "Diff" and w.view.buffs and (not m or not w.baseline.meter) then w.page, w.baseline = "Compare", nil end

    local p, list = S.palette, {}
    local display, title, head, left, right, foot, empty, _, peak, mode = W.RenderData(w, r, m, part, list, cfg, p)
    w.lastList = list
    W.Columns(w, mode, (w.page == "Pulls" or w.page == "Bosses") and not w.view.report and not w.view.buffs)
    local tab = w.page == "Diff" and "Runs" or w.page == "Recap" and "Deaths" or w.page == "RecordDiff" and "Records"
        or w.page == "AbilityDiff" and (w.fromRecords and "Records" or "Boss diff") or w.page
    if w.segment then tab = w.segment.parts and "Pulls" or "Bosses"
    elseif tab == "Live" and w.pinned and (w.runOffset or w.pinned.finalized) then tab = "Runs" end
    local metricLabel
    if w.id == 1 then
        metricLabel = U.SpecialPage(w) and "Metric" or HUD.meterViews[w.metricIndex]
        U.Paint(f.metric.label, metricLabel, p.accent)
        U.Paint(f.scope.label, tab, p.ink)
        f.metric.tip = (w.iconMode and ("Metric: " .. metricLabel .. "\n") or "")
            .. (U.SpecialPage(w) and "Choose a metric to return to the meter." or (w.view.tip or ""))
        f.scope.tip = (w.iconMode and ("Scope: " .. tab .. "\n") or "") .. (f.scope.baseTip or "")
    else
        metricLabel = HUD.secondViews and HUD.secondViews[cfg.meterSecondView or 2] or HUD.meterViews[w.metricIndex]
        U.Paint(f.metric.label, metricLabel, p.accent)
        f.metric.tip = (w.iconMode and ("Metric: " .. metricLabel .. "\n") or "") .. "Choose what the second meter window displays."
    end
    local back = w.actor or w.enemy or w.avoidSpell or w.segment or (w.page ~= "Live" and not (w.id == 2 and w.page == w.secondBasePage))
        or (w.pinned and (w.view.buffs or w.view.report or not m))
    local action = back or (m and not w.view.buffs and not w.view.report and w.page == "Live")
    local category
    f.category.graph = false
    if w.page == "AbilityDiff" then
        category, f.category.tip = C.diffStats[w.diffStat], "Cycle DPS, critical hit rate and average hit. Rows are sorted by DPS change."
    elseif w.page == "Live" and w.view.report == "damageType" then
        category, f.category.tip = w.byOrigin and "Origin" or "School", "Switch between damage school and ability origin."
    elseif w.page == "Live" and w.view.report == "targets" then
        category, f.category.tip = C.targetFilters[w.targetFilter or 1], "Cycle All, Skull and Marked targets."
    elseif w.actor and not (U.UseRaidTaken(w, part)) and not w.view.report then
        category, f.category.tip = w.filter or "All", "Cycle All, Echo, Affix, Native and Other. Shares always use all abilities."
    elseif w.id == 1 and w.page == "Live" and m and m.timeline and (not w.view.report or w.view.report == "resources") and not w.view.buffs
        and (not w.segment or w.segment.timelineStart or w.segment.bossStart or not w.segment.parts) then
        f.category.graph = true
        category, f.category.tip = "Timeline", w.view.report == "resources" and "Inspect resource gains over time on bosses and training dummies." or "Inspect damage, healing and procs on bosses and training dummies."
    end
    local wv = w.view
    local pbActive = w.page == "Live" and (not wv or (not wv.field and not wv.buffs and not wv.report))
    local best = pbActive and ((part and part.best) or (part == m and r and r.best))
    local bestAt = pbActive and ((part and part.best and part.bestAt) or (part == m and r and r.best and r.bestAt))
    local nowT = GetTime and GetTime() or 0
    local bestFresh = best and bestAt and (nowT - bestAt) < 12
    if bestFresh then
        if not w.pbFrame then w.pbFrame = CreateFrame("Frame") end
        if w.pbTimerAt ~= bestAt then
            w.pbTimerAt = bestAt
            local expireAt = bestAt + 12.05
            w.pbFrame:SetScript("OnUpdate", function(self)
                if (GetTime and GetTime() or 0) >= expireAt then
                    self:SetScript("OnUpdate", nil)
                    w.pbTimerAt = nil
                    W.Render(w)
                end
            end)
        end
    elseif w.pbFrame and w.pbTimerAt then
        w.pbFrame:SetScript("OnUpdate", nil)
        w.pbTimerAt = nil
    end
    local bestLabel = (part and part.best and part.name) or (r and r.zone) or title
    local fw = U.WinWidth(w, cfg)
    local ctxShown = f.context:IsShown()
    local hdrShown = f.drag:IsShown()
    local actW, catW = w.slim and 40 or 52, w.slim and 48 or 58
    f.context:SetWidth(math.max(36, fw - (category and (actW + catW + 16) or action and (actW + 12) or 16)))
    U.Paint(f.context, best and (bestLabel .. " · " .. best) or title, best and p.ready or p.ink)
    local hdrX = 8
    if action and ctxShown then
        local contextY = hdrShown and 28 or 3
        U.Place(f.action, fw - actW - 4, contextY, actW, 23, f)
        f.action.tip = back and "Go back one level." or "View abilities. Right-click a bar to go back."
        f.action:Show()
        U.Paint(f.action.label, back and "Back" or w.view.incoming and "Spells" or "Me", p.accent)
    elseif back and hdrShown and not w.compact then
        local bw = w.slim and 20 or 40
        U.Place(f.action, hdrX, w.slim and 5 or 4, bw, w.slim and 20 or 22, f)
        f.action.tip = "Go back one level."
        f.action:Show()
        U.Paint(f.action.label, w.slim and "<" or "Back", p.accent)
        hdrX = hdrX + bw + 3
    else f.action:Hide() end
    if category and ctxShown then
        local contextY = hdrShown and 28 or 3
        U.Place(f.category, fw - actW - catW - 4, contextY, catW, 23, f)
        f.category:Show()
        U.Paint(f.category.label, category, p.accent)
    elseif category and hdrShown and not w.compact and f.category.graph and w.id == 1 then
        local tw = w.slim and 20 or 24
        U.Place(f.category, hdrX, w.slim and 5 or 4, tw, w.slim and 20 or 22, f)
        f.category:Show()
        U.Paint(f.category.label, "TL", p.accent)
        hdrX = hdrX + tw + 3
    else f.category:Hide() end
    local remW = (w.hdrDragEnd or 80) - hdrX
    if hdrShown then U.Place(f.drag, hdrX, 1, math.max(12, remW), 28, f) end
    local hdrSec = r and part and Meter.Seconds(r, part) or 0
    local timeStr = (w.iconMode and hdrShown and not U.SpecialPage(w)) and U.ShortTime(hdrSec) or nil
    local showTime = timeStr ~= nil and remW >= 96
    local titleW = showTime and (remW - 46) or remW
    f.title:ClearAllPoints()
    f.title:SetPoint("TOPLEFT", f.drag, "TOPLEFT", 0, 0)
    f.title:SetPoint("BOTTOMRIGHT", f.drag, "BOTTOMRIGHT", showTime and -46 or 0, 0)
    if showTime then
        U.Paint(f.hdrTime, timeStr, p.muted)
        f.hdrTime:Show()
    else
        f.hdrTime:Hide()
    end
    local titleText
    if w.iconMode then
        local baseLabel = U.SpecialPage(w) and tab or metricLabel
        if not U.SpecialPage(w) and w.id == 1 and tab ~= "Live" and titleW >= 110 then
            baseLabel = metricLabel .. " · " .. tab
        end
        if bestFresh and titleW >= 82 then titleText = baseLabel .. " · PB"
        elseif bestFresh and titleW >= 24 and hdrX > 8 then titleText = "PB"
        elseif titleW >= 28 then titleText = baseLabel
        else titleText = "" end
    elseif hdrX == 8 or remW >= 68 then
        titleText = bestFresh and "New best" or (w.id == 1 and "Trashed!" or "Trashed! 2")
    elseif bestFresh and remW >= 24 then
        titleText = "PB"
    else
        titleText = ""
    end
    U.Paint(f.title, titleText, bestFresh and p.ready or p.accent)
    U.Paint(f.head, head, p.ink); U.Paint(f.col1, left, p.ink); U.Paint(f.col2, right, p.ink)
    f.headTip.tip = w.headTip or "Click a row to drill down · Right-click to go back"
    if (w.page ~= "Live" and w.page ~= "Runs") or display.report then
        for _, d in ipairs(list) do peak = math.max(peak, d.value or d.amount or 0) end
    end
    local n = U.WinRows(w, cfg)
    w.offset = math.max(0, math.min(w.offset, #list - n))
    if f.footer:IsShown() then
        f.scroll:SetText("")
        f.footer:SetWidth(w.footerWidth)
        U.Paint(f.footer, foot, p.ink)
    end
    U.Paint(f.empty, #list == 0 and empty or "", p.muted)
    W.DrawRows(w, list, n, w.offset, r, display, peak, smooth)
    if w.id == 1 and S.timeline and S.timeline:IsShown() then
        S.timeline:Refresh(r, w.segment, S.palette, cfg.meterRaw, S.face, S.boldFace, S.flags)
    end
    local isThreat = w.view and w.view.report == "threat" and UnitExists and UnitExists("target")
    w.live = (Meter.Recording() and (not w.pinned or not w.pinned.finalized or w.page == "Runs" or w.page == "Compare")) or (isThreat and true or false)
    w.passive = U.IsClickThrough(w, cfg) and cfg.meterTop > 0 and #list > 0
    W.SyncTick()
end

function W.RenderAll()
    if S.win1 and U.Visible(S.win1) then W.Render(S.win1) end
    if S.win2 and U.Visible(S.win2) then W.Render(S.win2) end
end

function W.StartView(w)
    if not w then return end
    w.pinned, w.segment, w.actor, w.filter, w.baseline, w.runOffset, w.focusBoss, w.enemy, w.avoidSpell = nil, nil, nil, nil, nil, nil, nil, nil, nil
    if w.id == 1 then
        w.page, w.offset = S.startView == (#HUD.menu + 1) and "Deaths" or "Live", 0
        w.metricIndex = C.views[S.startView] and S.startView or HUD.MenuItems(S.cfg)[1].value
    else
        w.secondBasePage = nil
        w.syncedSecondViewIdx = nil
        W.SyncSecondView(w)
    end
    w.suppressed, w.auto = nil, nil
end

-- ---------------------------------------------------------------------------
-- Public Meter API & Slash Command
-- ---------------------------------------------------------------------------

function Meter.Wants(kind)
    return Meter.enabled and (kind == "dungeon" or kind == "raid" or kind == "trial"
        or kind == "open_world" and S.cfg and S.cfg.meterWorld)
end

function Meter.Dirty()
    local w1, w2 = S.win1, S.win2
    local v1 = w1 and U.Visible(w1)
    local v2 = w2 and U.Visible(w2)
    if not v1 and not v2 then return end
    if S.dirty then return end
    local w1Static = w1 and w1.pinned and w1.pinned.finalized and w1.page ~= "Runs" and w1.page ~= "Compare" and w1.page ~= "Records"
    local w2Static = not v2 or (w2.pinned and w2.pinned.finalized and w2.page ~= "Runs" and w2.page ~= "Compare" and w2.page ~= "Records")
    if (not v1 or w1Static) and w2Static then return end
    S.dirty = true
    W.SyncTick()
end

function Meter.Refresh(reset)
    if reset then
        W.StartView(S.win1)
        if S.win2 then W.StartView(S.win2) end
    end
    W.RenderAll()
end

function W.InitSecondWindow(cfg)
    if not cfg or cfg.meter2Custom then return end
    local w1 = cfg.meterWidth or 324
    local s = (cfg.meterScale or 100) / 100
    if s <= 0 then s = 1 end
    local w1UI = w1 * s
    local gapUI = 2 * s
    cfg.meter2W = w1
    cfg.meter2Rows = cfg.meterRows or 6
    if not cfg.meterSecondView then cfg.meterSecondView = 2 end
    local x1, y1 = cfg.meterX or 398, cfg.meterY or -190
    local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1280
    local rightX = math.floor(x1 + w1UI + gapUI + .5)
    local dockSide
    if rightX + w1UI / 2 <= uiW / 2 - 4 then
        cfg.meter2X, dockSide = rightX, "right"
    else
        cfg.meter2X, dockSide = math.floor(x1 - w1UI - gapUI + .5), "left"
    end
    cfg.meter2Y = y1
    U.SaveDock(cfg, dockSide)
end

function Meter.Apply(settings, enabled)
    if S.win1 then ns.ClosePicker(S.win1.frame) end
    if S.win2 then ns.ClosePicker(S.win2.frame) end
    if S.hover then U.Leave(S.hover) end
    if HUD.MigrateDefaults and ns.db and ns.db.ebonholdCfg then
        HUD.MigrateDefaults(ns.db.ebonholdCfg)
    end
    S.cfg = ns.TrashedProfiles.Current()
    S.preview = S.cfg ~= ns.db.ebonholdCfg
    local default = HUD.DefaultView(ns.db.ebonholdCfg)
    if not S.win1 then S.win1 = W.CreateWindow(1) end
    if S.savedSettings ~= ns.db.ebonholdCfg or S.startView ~= default then
        S.savedSettings, S.startView = ns.db.ebonholdCfg, default
        W.StartView(S.win1)
        if S.win2 then W.StartView(S.win2) end
    elseif not S.preview and (not HUD.menu[S.win1.metricIndex] or not S.cfg[HUD.menu[S.win1.metricIndex].key]) then
        S.win1.metricIndex = C.views[default] and default or HUD.MenuItems(S.cfg)[1].value
    end
    Meter.enabled = enabled and settings.meterEnabled
    local rec = Log.GetActiveSession()
    if rec and not Meter.Wants(rec.kind) then Meter.Detach(GetTime()) end
    if not Meter.enabled and not S.preview then Meter.Refresh(true) end
    S.elapsed = 0
    if not U.Visible(S.win1) then
        S.win1.frame:Hide()
    else
        W.Layout(S.win1)
        S.win1.frame:Show()
        W.Render(S.win1)
    end
    if S.cfg.meterSecondWindow and not S.preview and Meter.enabled and S.cfg.meterVisible then
        W.InitSecondWindow(S.cfg)
        if not S.win2 then
            S.win2 = W.CreateWindow(2)
            W.SyncSecondView(S.win2, true)
            W.SyncWindow2Segment(true)
        end
        W.Layout(S.win2)
        S.win2.frame:Show()
        W.Render(S.win2)
    elseif S.win2 then
        S.win2.frame:Hide()
    end
    W.ApplyAutoHide()
    W.SyncTick()
end

function Meter.GetMovers()
    local cfg = S.cfg
    if S.preview or not cfg or not Meter.enabled or not cfg.meterVisible then return {} end
    local movers = {}
    if not cfg.meterLocked and S.win1 and S.win1.frame and S.win1.frame:IsShown() then
        local s1 = setmetatable({}, {
            __index = function(_, k) if k == "x" then return cfg.meterX elseif k == "y" then return cfg.meterY end end,
            __newindex = function(_, k, v)
                if k == "x" or k == "y" then
                    local key = k == "x" and "meterX" or "meterY"
                    local key2 = k == "x" and "meter2X" or "meter2Y"
                    local old = cfg[key] or 0
                    cfg[key] = v
                    local dSide = U.ParseDock(cfg)
                    if dSide then
                        cfg[key2] = (cfg[key2] or 0) + (v - old)
                        if S.win2 then W.Position(S.win2) end
                    end
                end
            end,
        })
        movers[#movers + 1] = { id = "trash_meter", label = "Trashed!", frame = S.win1.frame, settings = s1, apply = function() W.Position(S.win1) end }
    end
    if cfg.meterSecondWindow and not cfg.meter2Locked and S.win2 and S.win2.frame and S.win2.frame:IsShown() then
        local s2 = setmetatable({}, {
            __index = function(_, k) if k == "x" then return cfg.meter2X elseif k == "y" then return cfg.meter2Y end end,
            __newindex = function(_, k, v) if k == "x" then cfg.meter2X = v elseif k == "y" then cfg.meter2Y = v end end,
        })
        movers[#movers + 1] = { id = "trash_meter2", label = "Trashed! 2", frame = S.win2.frame, settings = s2, apply = function() W.Position(S.win2) end }
    end
    return movers
end

SLASH_TRASHED1 = "/trashed"
SlashCmdList.TRASHED = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "help" or cmd == "?" then
        DEFAULT_CHAT_FRAME:AddMessage("|cff73c7ffTrashed!|r commands: /trashed [show|hide|reset|settings|report|win2|lock|lock2|clickthrough|world|raw|pets|solo|compact|active|timeline|bosses|pulls|runs|deaths|records|bossdiff|live|version|help]")
        return
    end
    if cmd == "version" or cmd == "ver" then
        DEFAULT_CHAT_FRAME:AddMessage("|cff73c7ffTrashed!|r v" .. tostring(ns.version or "1.4.1"))
        return
    end
    if cmd == "settings" then U.OpenSettings(); return end
    if S.preview then ns.TrashedProfiles.Finish(false) end
    if not ns.db or not S.cfg then return end
    if not ns.db.ebonhold then
        local hostSlash = "/" .. (ns.hostName or "TrashUI"):lower()
        DEFAULT_CHAT_FRAME:AddMessage(ns.standalone and "Trashed: enable meter first." or ("Trashed: enable Ebonhold in " .. hostSlash .. " first."))
        return
    end
    local cfg, w1 = S.cfg, S.win1
    if cmd == "lock" or cmd == "clickthrough" then
        local key = cmd == "lock" and "meterLocked" or "meterClickThrough"
        U.Toggle(key)
        DEFAULT_CHAT_FRAME:AddMessage("Trashed: " .. cmd .. (cfg[key] and " on." or " off."))
        return
    end
    if not Meter.enabled or cmd == "world" then
        cfg.meterEnabled, cfg.meterVisible = true, true
        if cmd == "world" then cfg.meterWorld = not cfg.meterWorld end
        ns.RequestEbonhold(); U.SaveSettings()
        w1 = S.win1
        if cmd == "world" then DEFAULT_CHAT_FRAME:AddMessage("Trashed: open world " .. (cfg.meterWorld and "on." or "off.")) end
    elseif cmd == "" then U.Toggle("meterVisible"); return end
    if not cfg.meterVisible then U.Toggle("meterVisible") end
    if cmd == "raw" then U.Toggle("meterRaw")
    elseif cmd == "pets" then U.Toggle("meterSplitPets")
    elseif cmd == "solo" then U.Toggle("meterSolo")
    elseif cmd == "compact" then U.Toggle("meterCompact")
    elseif cmd == "active" then U.Toggle("meterActiveTime")
    elseif cmd == "win2" or cmd == "second" then
        if S.cfg and not S.cfg.meterSecondWindow then
            S.cfg.meter2Locked = false
            S.cfg.meter2ClickThrough = false
        end
        U.Toggle("meterSecondWindow")
    elseif cmd == "lock2" then
        if S.cfg then
            U.Save("meter2Locked", not S.cfg.meter2Locked)
            if S.win2 then W.Layout(S.win2); W.Render(S.win2) end
        end
    elseif cmd == "reset" then
        if Meter.ResetLive then Meter.ResetLive() end
        W.RenderAll()
    elseif cmd == "show" then
        U.Save("meterVisible", true)
        Meter.Apply(S.cfg, ns.db.ebonhold)
    elseif cmd == "hide" then
        U.Save("meterVisible", false)
        Meter.Apply(S.cfg, ns.db.ebonhold)
    elseif cmd == "deaths" then W.Navigate(w1, "Deaths")
    elseif cmd == "records" then W.Navigate(w1, "Records")
    elseif cmd == "bossdiff" then W.Navigate(w1, "Boss diff")
    elseif C.commands[cmd] then w1.metricIndex = C.commands[cmd]; W.Select(w1, "Live")
    elseif cmd == "timeline" or cmd == "graph" then W.Navigate(w1, "Timeline")
    elseif cmd == "bosses" then W.Navigate(w1, "Bosses")
    elseif cmd == "pulls" then W.Navigate(w1, "Pulls")
    elseif cmd == "runs" then W.Navigate(w1, "Runs")
    elseif cmd == "live" then W.Navigate(w1, "Live")
    elseif cmd == "report" then if w1 and W.OpenReportModal then W.OpenReportModal(w1) end
    end
end

_G["BINDING_HEADER_TRASHED"] = "Trashed! Combat Analysis"
_G["BINDING_NAME_TRASHED_TOGGLE"] = "Toggle Trashed! Window"
_G["BINDING_NAME_TRASHED_TOGGLE2"] = "Toggle Window 2"
_G["BINDING_NAME_TRASHED_REPORT"] = "Open Report Window"
_G["BINDING_NAME_TRASHED_RESET"] = "Reset Live Pull View"
_G["Trashed_ToggleWindow"] = function()
    if not ns.db or not S.cfg then return end
    if not Meter.enabled then
        S.cfg.meterEnabled, S.cfg.meterVisible = true, true
        ns.RequestEbonhold(); U.SaveSettings()
    else
        U.Toggle("meterVisible")
    end
end
_G["Trashed_ToggleWindow2"] = function()
    if not ns.db or not S.cfg then return end
    if not S.cfg.meterSecondWindow then
        S.cfg.meter2Locked = false
        S.cfg.meter2ClickThrough = false
    end
    U.Toggle("meterSecondWindow")
end
_G["Trashed_OpenReport"] = function()
    if not S.win1 then return end
    W.OpenReportModal(S.win1)
end
_G["Trashed_ResetLive"] = function()
    if Meter.ResetLive then Meter.ResetLive() end
    W.RenderAll()
end
