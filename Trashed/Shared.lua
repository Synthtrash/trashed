local addonName, ns = ...
ns.addonName = addonName
ns.standalone = addonName ~= "TrashUI" and addonName ~= "TrashHub"
ns.hostName = not ns.standalone and addonName or nil
local tocVer = GetAddOnMetadata and (GetAddOnMetadata(addonName, "Version") or GetAddOnMetadata("Trashed", "Version"))
ns.version = (type(tocVer) == "string" and tocVer ~= "") and tocVer or "1.4.1"
local buildOk = select(4, GetBuildInfo()) == 30300
local hostActive = _G.TrashUITrashedLoaded or _G.TrashHubTrashedLoaded or (_G.SlashCmdList and _G.SlashCmdList.TRASHED)
-- The standalone TOC loads after TrashUI/TrashHub. Only one copy can own the combat stream.
ns.active = buildOk and not hostActive
if not ns.active then
    if hostActive then
        local activeHost = _G.TrashUITrashedLoaded and "TrashUI"
            or (_G.TrashHubTrashedLoaded and "TrashHub" or "another Trashed copy")
        local msg = "Trashed: " .. activeHost .. " is already active; this copy yielded."
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage(msg)
        elseif CreateFrame then
            local f = CreateFrame("Frame")
            f:RegisterEvent("PLAYER_LOGIN")
            f:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_LOGIN")
                if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
                    DEFAULT_CHAT_FRAME:AddMessage(msg)
                end
            end)
        end
    end
    return
end
if not ns.standalone then
    if addonName == "TrashHub" then
        _G["TrashHubTrashedLoaded"] = true
    else
        _G["TrashUITrashedLoaded"] = true
    end
end

local root = "Interface\\AddOns\\" .. addonName .. "\\"
ns.TrashedMedia = root .. (ns.standalone and "Media\\" or "Trashed\\Media\\")
ns.WHITE = "Interface\\Buttons\\WHITE8X8"
ns.STOCK_BAR = "Interface\\TargetingFrame\\UI-StatusBar"
ns.BAR_TEXTURES = {
    ns.WHITE,
    ns.STOCK_BAR,
    "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
    "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill",
    "Interface\\Buttons\\UI-Listbox-Highlight2",
}

local function GetLSM()
    local ls = _G.LibStub
    if not ls then return nil end
    local ok, lsm = pcall(ls, "LibSharedMedia-3.0", true)
    if ok and type(lsm) == "table" then return lsm end
    return nil
end

function ns.ResolveBarTexture(styleIdx, lsmName)
    if type(lsmName) == "string" and lsmName ~= "" then
        local lsm = GetLSM()
        if lsm and type(lsm.Fetch) == "function" then
            local ok, tex = pcall(lsm.Fetch, lsm, "statusbar", lsmName, true)
            if ok and type(tex) == "string" and tex ~= "" then
                return tex, true
            end
        end
    end
    return (styleIdx and ns.BAR_TEXTURES[styleIdx]) or ns.WHITE, false
end

function ns.ListLSMTextures()
    local lsm = GetLSM()
    if not lsm or type(lsm.List) ~= "function" then return {} end
    local ok, list = pcall(lsm.List, lsm, "statusbar")
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for i = 1, #list do
        if type(list[i]) == "string" then
            out[#out + 1] = list[i]
        end
    end
    table.sort(out)
    return out
end
local locale = GetLocale and GetLocale() or "enUS"
ns.cjk = locale == "zhCN" or locale == "zhTW" or locale == "koKR"
local cjkFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
ns.FONT_REGULAR = ns.cjk and cjkFont or (ns.TrashedMedia .. "NotoSans-Regular.ttf")
ns.FONT_BOLD = ns.cjk and cjkFont or (ns.TrashedMedia .. "NotoSans-Bold.ttf")

function ns.Range(key, label, default, min, max, step)
    return {key = key, label = label, kind = "range", default = default, min = min, max = max, step = step or 1}
end

function ns.Check(key, label, default)
    return {key = key, label = label, kind = "check", default = default}
end

function ns.Color(key, label, r, g, b)
    return {key = key, label = label, kind = "color", default = {r, g, b}}
end

function ns.Choice(key, label, default, choices)
    return {key = key, label = label, kind = "choice", default = default, choices = choices}
end

function ns.Text(key, label, default)
    return {key = key, label = label, kind = "text", default = default or ""}
end

-- TrashCore + Ellesmere curated dark themes.
ns.THEMES = {
    {key = "graphite", name = "Graphite", base = {0.090, 0.094, 0.110}, accent = {0.737, 0.647, 0.929}},
    {key = "atlas", name = "Atlas (Ellesmere)", base = {0.090, 0.110, 0.114}, accent = {0.420, 0.851, 0.733}},
    {key = "mocha", name = "Catppuccin Mocha", base = {0.118, 0.118, 0.180}, accent = {0.796, 0.651, 0.969}},
    {key = "hearth", name = "Hearth", base = {0.110, 0.075, 0.063}, accent = {0.910, 0.659, 0.420}, warm = true},
    {key = "orbit", name = "Orbit", base = {0.039, 0.055, 0.153}, accent = {0.369, 0.863, 0.957}},
    {key = "neogrid", name = "Neo Grid", base = {0.063, 0.063, 0.063}, accent = {0.902, 1.000, 0.239}},
}

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end
ns.Clamp = Clamp

local function Lift(rgb, delta)
    return {
        Clamp(rgb[1] + delta, 0.01, 1),
        Clamp(rgb[2] + delta, 0.01, 1),
        Clamp(rgb[3] + delta, 0.01, 1),
    }
end

local function Mix(a, b, t)
    local u = 1 - t
    return {a[1] * u + b[1] * t, a[2] * u + b[2] * t, a[3] * u + b[3] * t}
end

local function Linear(c)
    if c <= 0.03928 then return c / 12.92 end
    return ((c + 0.055) / 1.055) ^ 2.4
end

local function SignalInk(accent)
    local lum = 0.2126 * Linear(accent[1]) + 0.7152 * Linear(accent[2]) + 0.0722 * Linear(accent[3])
    if lum > 0.179 then return {0.06, 0.06, 0.07} end
    return {0.98, 0.98, 0.99}
end

function ns.ThemeByKey(key)
    for _, t in ipairs(ns.THEMES) do
        if t.key == key then return t end
    end
    return ns.THEMES[2] -- Atlas default
end

function ns.Palette(themeKey, accentOverride)
    local t = ns.ThemeByKey(themeKey)
    local base = t.base
    local accent = type(accentOverride) == "table" and accentOverride or t.accent
    local lifted = {
        math.min(0.84, base[1] * 1.18 + 0.33),
        math.min(0.84, base[2] * 1.18 + 0.33),
        math.min(0.84, base[3] * 1.18 + 0.33),
    }
    local outline = Mix(lifted, accent, 0.12)
    local ink = t.warm and {0.95, 0.93, 0.89} or {0.92, 0.91, 0.94}
    local muted = t.warm and {0.73, 0.70, 0.65} or {0.69, 0.68, 0.73}
    return {
        theme = t,
        base = base,
        accent = accent,
        outline = outline,
        ink = ink,
        muted = muted,
        signalInk = SignalInk(accent),
        sidebar = Lift(base, -0.030),
        field = Lift(base, -0.026),
        inset = Lift(base, -0.024),
        toolbar = Lift(base, -0.012),
        sheet = Lift(base, 0.030),
        chrome = Mix(Lift(base, 0.042), accent, 0.051),
        raised = Lift(base, 0.056),
        button = Lift(base, 0.044),
        buttonSelected = Mix(Lift(base, 0.044), accent, 0.14),
        danger = {0.82, 0.24, 0.28},
        ready = {0.46, 0.92, 0.64},
        warn = {0.98, 0.80, 0.44},
    }
end

-- Physical pixel sizing (3.3.5a compatible: parses GetScreenResolutions/GetCurrentResolution).
local physicalHeight = 768
function ns.RefreshResolution()
    if GetScreenResolutions and GetCurrentResolution then
        local idx = GetCurrentResolution()
        local list = { GetScreenResolutions() }
        local res = idx and idx >= 1 and list[idx]
        if type(res) == "string" then
            local _, h = res:match("(%d+)x(%d+)")
            h = tonumber(h)
            if h and h > 0 then physicalHeight = h; return end
        end
    end
    if GetScreenHeight then
        local h = GetScreenHeight()
        if h and h > 0 then physicalHeight = h end
    end
end
ns.RefreshResolution()

function ns.Pixel(frame, px)
    local scale = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
    if not scale or scale <= 0 then
        scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    end
    if physicalHeight <= 0 then return px or 1 end
    return (px or 1) * (768 / physicalHeight) / scale
end

function ns.SetShadow(fs)
    local db = ns.db
    if fs and fs.SetShadowColor and fs.SetShadowOffset then
        if db and db.fontShadow == false then
            fs:SetShadowColor(0, 0, 0, 0)
            fs:SetShadowOffset(0, 0)
        else
            fs:SetShadowColor(0, 0, 0, 0.45)
            fs:SetShadowOffset(0, -1)
        end
    end
end

function ns.FontFlags(fallback)
    local db = ns.db
    if not ns.standalone and db and db.fontOutline then
        return ns.FONT_OUTLINE_FLAGS[db.fontOutline] or "OUTLINE"
    end
    return fallback ~= nil and fallback or "OUTLINE"
end

function ns.UIFont(bold)
    local db = ns.db
    local idx = not ns.standalone and db and db.uiFont or 1
    if idx == 1 then
        return bold and ns.FONT_BOLD or ns.FONT_REGULAR
    end
    return ns.FONT_LIST[idx] or ns.FONT_SEMIBOLD
end

function ns.UIFontSize(delta)
    local db = ns.db
    local base = (db and type(db.uiFontSize) == "number") and db.uiFontSize or 11
    return Clamp(base + (delta or 0), 8, 22)
end

local function IsFiniteNumber(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function RoundInt(v)
    local r = v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5)
    if r == 0 then return 0 end
    return r
end

local TIER_DEFS_SHORT = {
    {1e3, "%.1fk", 10},
    {1e6, "%.1fM", 10},
    {1e9, "%.2fB", 100},
    {1e12, "%.2fT", 100},
    {1e15, "%.2fQ", 100},
}
local TIER_DEFS_MODE1 = {
    {1e3, "%.1fk", 10},
    {1e6, "%.2fM", 100},
    {1e9, "%.2fB", 100},
    {1e12, "%.2fT", 100},
    {1e15, "%.2fQ", 100},
}
local TIER_DEFS_MODE2 = {
    {1e3, "%.0fk", 1},
    {1e6, "%.1fM", 10},
    {1e9, "%.1fB", 10},
    {1e12, "%.1fT", 10},
    {1e15, "%.1fQ", 10},
}

local function FormatTiered(value, tiers)
    local abs = math.abs(value)
    if abs < 1e3 then
        local r = RoundInt(value)
        if math.abs(r) < 1000 then
            return ("%.0f"):format(r)
        end
        return tiers[1][2]:format(r / 1e3)
    end
    local idx = 1
    for i = #tiers, 1, -1 do
        if abs >= tiers[i][1] then
            idx = i
            break
        end
    end
    while idx <= #tiers do
        local tier = tiers[idx]
        local div, fmt, scale = tier[1], tier[2], tier[3]
        local scaled = value / div
        if math.abs(RoundInt(scaled * scale)) < 1000 * scale or idx == #tiers then
            return fmt:format(scaled)
        end
        idx = idx + 1
    end
end

function ns.FormatShort(value)
    if not IsFiniteNumber(value) then return "0" end
    return FormatTiered(value, TIER_DEFS_SHORT)
end

function ns.FormatComma(value)
    if not IsFiniteNumber(value) then return "0" end
    local r = RoundInt(value)
    local sign = r < 0 and "-" or ""
    local s = ("%.0f"):format(math.abs(r))
    return sign .. s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

-- Number format modes: 1 = Short (1.23M, default), 2 = Compact (1.2M),
-- 3 = Full (1,234,567), 4 = Exact (1234567).
function ns.FormatNumber(value, mode)
    if not IsFiniteNumber(value) then return "0" end
    mode = mode or 1
    if mode == 3 then return ns.FormatComma(value) end
    if mode == 4 then return ("%.0f"):format(RoundInt(value)) end
    if mode == 2 then return FormatTiered(value, TIER_DEFS_MODE2) end
    return FormatTiered(value, TIER_DEFS_MODE1)
end

-- Returns cur, max, isOverflow using Project Ebonhold's OverflowHealth API when present.
function ns.GetRealHealth(unit)
    local oh = _G.ProjectEbonhold and _G.ProjectEbonhold.OverflowHealth
    if type(oh) == "table" and type(oh.GetRealHealth) == "function" then
        local ok, rCur, rMax, rOv = pcall(oh.GetRealHealth, oh, unit)
        if ok and type(rCur) == "number" and type(rMax) == "number"
            and rCur == rCur and rMax == rMax and rCur < math.huge and rMax < math.huge
            and rCur >= 0 and rMax > 0 then
            local isOv = (type(rOv) == "boolean" and rOv) or (rCur > 2147483647 or rMax > 2147483647)
            return rCur, rMax, isOv
        end
    end
    local cur = UnitHealth and UnitHealth(unit) or 0
    local max = UnitHealthMax and UnitHealthMax(unit) or 0
    return cur, max, false
end

-- Four non-overlapping border strips + separate fill (Ellesmere / TrashCore pattern).
function ns.MakeBox(frame, pad, edgeLayer)
    pad = pad or 0
    edgeLayer = edgeLayer or "OVERLAY"
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(frame)
    local top = frame:CreateTexture(nil, edgeLayer)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", -pad, pad)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", pad, pad)
    local bottom = frame:CreateTexture(nil, edgeLayer)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -pad, -pad)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", pad, -pad)
    local left = frame:CreateTexture(nil, edgeLayer)
    left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
    local right = frame:CreateTexture(nil, edgeLayer)
    right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
    right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")

    local edges = {top, bottom, left, right}
    return {
        fill = fill,
        edges = edges,
        Set = function(_, rgb, opacity, border, thickness, borderAlpha, pixelSnap)
            fill:SetTexture(rgb[1], rgb[2], rgb[3], opacity)
            local t = thickness or 0
            local size = t > 0 and (pixelSnap and ns.Pixel(frame, t) or t) or 0.01
            top:SetHeight(size)
            bottom:SetHeight(size)
            left:SetWidth(size)
            right:SetWidth(size)
            local alpha = t > 0 and (borderAlpha or 1) or 0
            for _, edge in ipairs(edges) do
                edge:SetTexture(border[1], border[2], border[3], alpha)
            end
        end,
        Show = function()
            fill:Show()
            for _, edge in ipairs(edges) do edge:Show() end
        end,
        Hide = function()
            fill:Hide()
            for _, edge in ipairs(edges) do edge:Hide() end
        end,
    }
end

-- Smoked floating glass chrome: quiet backing, 1px top specular catchlight, soft 3px outer vignette.
-- Cached in a weak-keyed local table so zero fields are written to Blizzard frames.
local glassMeta = setmetatable({}, { __mode = "k" })

local function EnsureGlassMeta(frame)
    local meta = glassMeta[frame]
    if meta then return meta end
    local catchlight = frame:CreateTexture(nil, "OVERLAY")
    catchlight:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    catchlight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    local vTop = frame:CreateTexture(nil, "BACKGROUND")
    local vBottom = frame:CreateTexture(nil, "BACKGROUND")
    local vLeft = frame:CreateTexture(nil, "BACKGROUND")
    local vRight = frame:CreateTexture(nil, "BACKGROUND")
    meta = {
        catchlight = catchlight,
        vignette = { vTop, vBottom, vLeft, vRight },
    }
    glassMeta[frame] = meta
    return meta
end

function ns.ApplyGlassChrome(frame, box, pal, opacity, pixelSnap, borderThickness)
    if not frame or not box or not pal then return end
    local thick = borderThickness
    if thick == nil then thick = 1 end
    box:Set(pal.sheet, opacity or 0.84, pal.outline, thick, 0.20, pixelSnap)
    local meta = EnsureGlassMeta(frame)
    local px1 = pixelSnap and ns.Pixel(frame, 1) or 1
    local px3 = pixelSnap and ns.Pixel(frame, 3) or 3
    meta.catchlight:SetHeight(px1)
    meta.catchlight:SetTexture(1, 1, 1, 0.09)
    meta.catchlight:Show()
    local vTop, vBottom, vLeft, vRight = meta.vignette[1], meta.vignette[2], meta.vignette[3], meta.vignette[4]
    vTop:ClearAllPoints()
    vTop:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -px3, 0)
    vTop:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", px3, 0)
    vTop:SetHeight(px3)
    vBottom:ClearAllPoints()
    vBottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -px3, 0)
    vBottom:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", px3, 0)
    vBottom:SetHeight(px3)
    vLeft:ClearAllPoints()
    vLeft:SetPoint("TOPRIGHT", frame, "TOPLEFT", 0, 0)
    vLeft:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
    vLeft:SetWidth(px3)
    vRight:ClearAllPoints()
    vRight:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
    vRight:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
    vRight:SetWidth(px3)
    for _, strip in ipairs(meta.vignette) do
        strip:SetTexture(0, 0, 0, 0.28)
        strip:Show()
    end
end

function ns.HideGlassChrome(frame)
    local meta = frame and glassMeta[frame]
    if not meta then return end
    meta.catchlight:Hide()
    for _, strip in ipairs(meta.vignette) do
        strip:Hide()
    end
end

-- Shared HUD picker for the attachment inspector and Trashed.
do
    local picker
    local MAX_ROWS, ROW_H = 10, 22

    function ns.ClosePicker(parent)
        if picker and picker.trigger and (not parent or picker.trigger:GetParent() == parent) then picker:Hide() end
    end

    local function RefreshRows()
        local pal = picker.palette or ns.GetPalette()
        local total = #picker.items
        local visible = math.min(total, MAX_ROWS)
        picker.offset = ns.Clamp(picker.offset, 0, total - visible)
        for i, row in ipairs(picker.rows) do
            local item = picker.items[i + picker.offset]
            row.item = item
            if item then
                local selected = item.value == picker.selectedVal
                row.label:SetFont(ns.UIFont(false), ns.UIFontSize(-1), "")
                row.label:SetText(item.label)
                row.label:SetTextColor(unpack(selected and pal.accent or pal.ink))
                row.bg:SetTexture(pal.accent[1], pal.accent[2], pal.accent[3], selected and .22 or 0)
                row:Show()
            else row:Hide() end
        end
        if total > MAX_ROWS then
            picker.footer:SetText(("Scroll (%d-%d of %d)"):format(picker.offset + 1, picker.offset + visible, total))
            picker.footer:SetTextColor(unpack(pal.muted))
            picker.footer:Show()
        else picker.footer:Hide() end
        picker:SetHeight(visible * ROW_H + (total > MAX_ROWS and 26 or 8))
    end

    local function CreatePicker()
        picker = CreateFrame("Frame", addonName .. "Picker", UIParent)
        picker:SetFrameStrata("FULLSCREEN_DIALOG")
        picker:SetClampedToScreen(true)
        picker:EnableMouse(true)
        picker:EnableMouseWheel(true)
        picker.box = ns.MakeBox(picker)
        picker.rows = {}
        for i = 1, MAX_ROWS do
            local row = CreateFrame("Button", nil, picker)
            row:SetHeight(ROW_H)
            row:SetPoint("TOPLEFT", picker, "TOPLEFT", 4, -4 - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -4, -4 - (i - 1) * ROW_H)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints(row)
            row:SetHighlightTexture(ns.WHITE)
            row:GetHighlightTexture():SetVertexColor(1, 1, 1, .12)
            row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
            row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            row.label:SetJustifyH("LEFT")
            ns.SetShadow(row.label)
            row:SetScript("OnClick", function(self)
                local item, cb = self.item, picker.onPick
                picker:Hide()
                cb(item.value, item)
            end)
            picker.rows[i] = row
        end
        picker.footer = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        picker.footer:SetPoint("BOTTOM", picker, "BOTTOM", 0, 5)
        picker.footer:SetFont(ns.UIFont(false), ns.UIFontSize(-2), "")
        picker:SetScript("OnMouseWheel", function(self, delta)
            self.offset = self.offset - delta * 2
            RefreshRows()
        end)
        picker:Hide()
        picker:SetScript("OnHide", function(self)
            if self.trigger and self.trigger.arrow then self.trigger.arrow:SetText("v") end
            self.trigger, self.items, self.onPick, self.palette = nil, nil, nil, nil
        end)
        picker:SetScript("OnUpdate", function(self)
            if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
                local focus = GetMouseFocus()
                if focus ~= self.trigger and focus ~= self and (not focus or focus:GetParent() ~= self) then self:Hide() end
            end
        end)
        tinsert(UISpecialFrames, picker:GetName())
    end

    function ns.OpenPicker(button, items, selected, onPick, paletteOverride)
        if not picker then CreatePicker() end
        if picker:IsShown() then
            local same = picker.trigger == button
            picker:Hide()
            if same then return end
        end
        picker.trigger, picker.items, picker.selectedVal, picker.onPick, picker.palette = button, items, selected, onPick, paletteOverride
        picker.offset = 0
        for i = MAX_ROWS + 1, #items do
            if items[i].value == selected then picker.offset = i - MAX_ROWS; break end
        end
        picker:SetWidth(math.max(button:GetWidth(), 150))
        picker:SetFrameLevel(button:GetFrameLevel() + 12)
        local pal = picker.palette or ns.GetPalette()
        picker.box:Set(pal.chrome, .98, pal.accent, 1, .9, ns.db and ns.db.pixelSnap)
        RefreshRows()
        picker:ClearAllPoints()
        local bottom = button and button.GetBottom and button:GetBottom() or 0
        if bottom > picker:GetHeight() + 4 then
            picker:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
        else
            picker:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 2)
        end
        if button.arrow then button.arrow:SetText("^") end
        picker:Show()
    end
end

function ns.MakeDropdownButton(parent, name, w, click)
    local b = CreateFrame("Button", name, parent)
    b:SetWidth(w); b:SetHeight(22)
    b.box = ns.MakeBox(b)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", b, "LEFT", 7, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -18, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetFont(ns.UIFont(false), ns.UIFontSize(-1), "")
    ns.SetShadow(b.label)
    b.arrow = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.arrow:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    b.arrow:SetFont(ns.UIFont(false), ns.UIFontSize(-2), "")
    b.arrow:SetText("v")
    ns.SetShadow(b.arrow)
    b:SetHighlightTexture(ns.WHITE)
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, .12)
    b:SetScript("OnClick", click)
    return b
end

local function Number(value, fallback)
    if type(value) == "number" and value == value then return value end
    return fallback
end

ns.Number = Number

function ns.Normalize(option, value, fallback)
    if fallback == nil then fallback = option.default end
    if option.kind == "check" then
        if type(value) == "boolean" then return value end
        return fallback
    elseif option.kind == "color" then
        if type(value) ~= "table" then value = fallback end
        return {
            Clamp(Number(value[1], fallback[1]), 0, 1),
            Clamp(Number(value[2], fallback[2]), 0, 1),
            Clamp(Number(value[3], fallback[3]), 0, 1),
        }
    elseif option.kind == "choice" then
        return math.floor(Clamp(Number(value, fallback), 1, #option.choices) + 0.5)
    elseif option.kind == "text" then
        return type(value) == "string" and value or fallback
    end
    local low, high, step = option.min, option.max, option.step
    local offset = Clamp(Number(value, fallback), low, high) - low
    local result = Clamp(low + math.floor(offset / step + 0.5) * step, low, high)
    if step < 1 then result = tonumber(("%.4f"):format(result)) end
    if result == 0 then result = 0 end
    return result
end

function ns.FillSettings(settings, groups, overrides, reset, pageKey)
    for _, group in ipairs(groups) do
        if not group.pageKey or not pageKey or group.pageKey == pageKey then
            for _, option in ipairs(group.controls) do
                if not option.cvar then
                    local value
                    if not reset then value = settings[option.key] end
                    settings[option.key] = ns.Normalize(option, value, overrides and overrides[option.key])
                end
            end
        end
    end
end

function ns.GetPalette()
    local db = ns.db
    if not db then return ns.Palette("atlas") end
    if ns.standalone then
        local cfg = db.ebonholdCfg
        local mt = cfg and cfg.meterTheme
        if type(mt) == "number" then
            if mt == 1 then return ns.Palette("atlas") end
            local theme = ns.THEMES[mt - 1]
            if theme then return ns.Palette(theme.key) end
            if mt == 8 then
                local p = ns.Palette("graphite", cfg.meterAccent)
                if type(cfg.meterBackground) == "table" then p.sheet = cfg.meterBackground end
                if type(cfg.meterText) == "table" then p.ink = cfg.meterText end
                return p
            end
        elseif type(mt) == "string" then
            return ns.Palette(mt)
        end
        return ns.Palette("atlas")
    end
    return ns.Palette(db.theme, db.customAccent and db.accentColor or nil)
end

local function IsConfirmedIdentityPart(val)
    if type(val) ~= "string" then return false end
    local trimmed = val:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then return false end
    if ns.Locale and ns.Locale.IsUnknownSentinel then
        return not ns.Locale.IsUnknownSentinel(trimmed)
    end
    local low = trimmed:lower()
    if low == "unknown" or low == "unknown entity" then return false end
    return true
end

function ns.GetRealmKey()
    local realm = GetRealmName and GetRealmName() or nil
    if not IsConfirmedIdentityPart(realm) then return nil end
    return realm:gsub("^%s+", ""):gsub("%s+$", "")
end

function ns.GetCharIdentity()
    local realm = ns.GetRealmKey()
    local name = UnitName and UnitName("player") or nil
    if not realm or not IsConfirmedIdentityPart(name) then return nil end
    return realm .. " - " .. name:gsub("^%s+", ""):gsub("%s+$", "")
end

-- Realm + character progress store (strictly outside PROFILE_KEYS; survives profile copy/delete/restore/switch).
function ns.GetCharStore(bucket, create)
    local db = ns.db
    if not db then return nil end
    local id = ns.GetCharIdentity()
    if not id then return nil end
    if type(db.charProgress) ~= "table" then
        if not create then return nil end
        db.charProgress = {}
    end
    local rec = db.charProgress[id]
    if type(rec) ~= "table" then
        if not create then return nil end
        rec = {}
        db.charProgress[id] = rec
    end
    if bucket == nil then return rec end
    local sub = rec[bucket]
    if type(sub) ~= "table" then
        if not create then return nil end
        sub = {}
        rec[bucket] = sub
    end
    return sub
end

-- Account-wide store (outside PROFILE_KEYS; shared across all characters and realms on the account).
function ns.GetAccountStore(bucket, create)
    local db = ns.db
    if not db then return nil end
    if type(db.accountProgress) ~= "table" then
        if not create then return nil end
        db.accountProgress = {}
    end
    if bucket == nil then return db.accountProgress end
    local sub = db.accountProgress[bucket]
    if type(sub) ~= "table" then
        if not create then return nil end
        sub = {}
        db.accountProgress[bucket] = sub
    end
    return sub
end
