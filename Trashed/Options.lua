local _, ns = ...
if not ns.active then return end

local HUD, Profiles, Meter = ns.TrashedSettings, ns.TrashedProfiles, ns.Trashed
local groups = HUD.groups
local frame, palette, active, selected, pending
local ROW, WIDTH = 28, 382
local FRAME_W, FRAME_H, RAIL_W, HEADER_H, PREVIEW_W = 808, 476, 146, 40, 246
local themeBoxes, themeTexts, themeDropdowns, themeDividers = {}, {}, {}, {}
local preview
local RaiseFrame

local PREVIEW_ROWS = {
    { name = "Magma Power", amtVal = 3073474304, dpsVal = 83140000, share = 1.00, origin = {0.74, 0.56, 1.00}, school = {1.00, 0.34, 0.06}, class = {0.00, 0.44, 0.87} },
    { name = "Lava Lash (Molten Gust)", amtVal = 684458169, dpsVal = 18510000, share = 0.22, origin = {0.35, 0.84, 0.96}, school = {1.00, 0.34, 0.06}, class = {0.00, 0.44, 0.87} },
    { name = "Stormbreak", amtVal = 681538694, dpsVal = 18440000, share = 0.22, origin = {0.58, 0.64, 0.72}, school = {0.20, 0.82, 0.32}, class = {0.00, 0.44, 0.87} },
    { name = "Stormfang", amtVal = 282571653, dpsVal = 7640000, share = 0.09, origin = {0.58, 0.64, 0.72}, school = {0.70, 0.76, 0.84}, class = {0.00, 0.44, 0.87} },
}
local SPARK_POINTS = { 0.28, 0.36, 0.44, 0.52, 0.78, 0.96, 0.88, 0.74, 0.58, 0.46, 0.38, 0.31 }
local THEME_NAMES = { "Follow UI", "Graphite", "Atlas", "Mocha", "Hearth", "Orbit", "Neo Grid", "Custom" }
local BAR_STYLE_NAMES = { "Flat", "Blizzard", "Striped" }
local CURVE_STYLE_NAMES = { "Crisp 2px", "Bold 3px", "Soft Fill" }
local NUM_FMT_NAMES = { "Short", "Compact", "Full", "Exact" }

local function ApplyBoxState(entry, hovered)
    local border = entry.borderRole and palette[entry.borderRole] or palette.outline
    local alpha = hovered and (entry.hoverAlpha or .45) or (entry.restAlpha or 0)
    local thick = entry.thickness
    if thick == nil then thick = 1 end
    entry.box:Set(palette[entry.role], entry.opacity or .99, border, thick, alpha, ns.db.pixelSnap)
end

local function RoleColor(role, pal)
    pal = pal or palette
    local c = pal[role]
    if role == "muted" and c and pal.ink then
        return c[1] * 0.52 + pal.ink[1] * 0.48, c[2] * 0.52 + pal.ink[2] * 0.48, c[3] * 0.52 + pal.ink[3] * 0.48
    end
    return c[1], c[2], c[3]
end

local function ApplyFrameChrome(cfg)
    if not frame or not frame.box then return end
    cfg = cfg or Profiles.Current()
    local snap = ns.db and ns.db.pixelSnap
    if cfg and cfg.meterGlassStyle ~= false then
        ns.ApplyGlassChrome(frame, frame.box, palette, 0.94, snap, 1)
    else
        ns.HideGlassChrome(frame)
        frame.box:Set(palette.base, 0.99, palette.outline, 1, 0.25, snap)
    end
end

local function PaintPill(control, checked, hovered)
    if not control or not control.box or not control.knob then return end
    local snap = ns.db and ns.db.pixelSnap
    local acc = palette.accent
    if checked then
        control.box:Set(acc, hovered and 0.56 or 0.42, acc, 1, hovered and 0.90 or 0.70, snap)
        control.knob:ClearAllPoints()
        control.knob:SetPoint("RIGHT", control, "RIGHT", -2, 0)
        control.knob:SetTexture(0.98, 0.98, 0.99, 0.96)
    else
        control.box:Set(palette.field, hovered and 0.95 or 0.85, palette.outline, 1, hovered and 0.48 or 0.24, snap)
        control.knob:ClearAllPoints()
        control.knob:SetPoint("LEFT", control, "LEFT", 2, 0)
        control.knob:SetTexture(palette.muted[1], palette.muted[2], palette.muted[3], hovered and 0.96 or 0.82)
    end
end

local function PreviewPalette(cfg)
    if not cfg or cfg.meterTheme == 1 then return ns.GetPalette() end
    local theme = ns.THEMES[cfg.meterTheme - 1]
    if theme then return ns.Palette(theme.key) end
    local p = ns.Palette("graphite", cfg.meterAccent)
    if type(cfg.meterBackground) == "table" then p.sheet = cfg.meterBackground end
    if type(cfg.meterText) == "table" then p.ink = cfg.meterText end
    return p
end

local function SameRGB(a, b)
    return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

local function SamePalette(a, b)
    return a and b and a.theme == b.theme
        and SameRGB(a.base, b.base)
        and SameRGB(a.accent, b.accent)
        and SameRGB(a.ink, b.ink)
        and SameRGB(a.muted, b.muted)
        and SameRGB(a.sheet, b.sheet)
end

local function ApplyPalette()
    ApplyFrameChrome()
    for _, entry in ipairs(themeBoxes) do
        ApplyBoxState(entry, entry.hovered)
    end
    for _, entry in ipairs(themeDropdowns) do
        ApplyBoxState(entry, entry.hovered)
    end
    for _, entry in ipairs(themeDividers) do
        entry.tex:SetTexture(palette.outline[1], palette.outline[2], palette.outline[3], entry.alpha)
    end
    for _, entry in ipairs(themeTexts) do
        entry.widget:SetTextColor(RoleColor(entry.role))
    end
    if frame and frame.nav then
        for j, b in ipairs(frame.nav) do
            local on = j == active
            b.box:Set(on and palette.buttonSelected or palette.sidebar, on and 0.85 or 0, palette.accent, 0, 0, ns.db.pixelSnap)
            if b.accentBar then
                b.accentBar:SetTexture(unpack(palette.accent))
                if on then b.accentBar:Show() else b.accentBar:Hide() end
            end
            b.label:SetTextColor(unpack(on and palette.accent or palette.ink))
        end
    end
end

local function Divider(parent, alpha)
    local tex = parent:CreateTexture(nil, "OVERLAY")
    tex:SetTexture(palette.outline[1], palette.outline[2], palette.outline[3], alpha or 0.16)
    themeDividers[#themeDividers + 1] = { tex = tex, alpha = alpha or 0.16 }
    return tex
end

local function Text(parent, text, size, role, bold, skipTrack)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(ns.UIFont(bold), size, ns.FontFlags())
    ns.SetShadow(label)
    label:SetTextColor(RoleColor(role))
    label:SetText(text)
    if not skipTrack then
        themeTexts[#themeTexts + 1] = {widget = label, role = role}
    end
    return label
end

local function Box(parent, role, borderRole, skipTrack, restAlpha, hoverAlpha, thickness, opacity)
    local box = ns.MakeBox(parent)
    local entry = {
        box = box, role = role, borderRole = borderRole,
        restAlpha = restAlpha == nil and 0 or restAlpha,
        hoverAlpha = hoverAlpha == nil and .45 or hoverAlpha,
        thickness = thickness == nil and 1 or thickness,
        opacity = opacity == nil and .99 or opacity,
    }
    ApplyBoxState(entry, false)
    if not skipTrack then
        themeBoxes[#themeBoxes + 1] = entry
    end
    return box, entry
end

local function Button(parent, text, w, fn, skipHover)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(w); b:SetHeight(23)
    local box, entry = Box(b, "button", nil, skipHover, 0, .45, 1, 1)
    b.box, b.boxEntry = box, entry
    b.label = Text(b, text, 11, "ink", true)
    b.label:SetPoint("CENTER")
    b:SetHighlightTexture(ns.WHITE)
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, .06)
    b:SetScript("OnClick", fn)
    if not skipHover then
        b:SetScript("OnEnter", function() entry.hovered = true; ApplyBoxState(entry, true) end)
        b:SetScript("OnLeave", function() entry.hovered = false; ApplyBoxState(entry, false) end)
    end
    return b
end

local function Input(parent, width, limit)
    local input = CreateFrame("EditBox", nil, parent)
    input:SetWidth(width); input:SetHeight(21)
    input:SetAutoFocus(false); input:SetMaxLetters(limit)
    input:SetTextInsets(5, 5, 0, 0)
    input:SetFont(ns.UIFont(false), 11, "")
    input:SetTextColor(unpack(palette.ink))
    input:SetText("")
    local box, entry = Box(input, "field", nil, false, .18, .45, 1, 0.92)
    input.box, input.boxEntry = box, entry
    themeTexts[#themeTexts + 1] = {widget = input, role = "ink"}
    input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    input:SetScript("OnEnter", function() entry.hovered = true; ApplyBoxState(entry, true) end)
    input:SetScript("OnLeave", function(self)
        entry.hovered = self:HasFocus()
        ApplyBoxState(entry, entry.hovered)
    end)
    input:SetScript("OnEditFocusGained", function() entry.hovered = true; ApplyBoxState(entry, true) end)
    input:SetScript("OnEditFocusLost", function() entry.hovered = false; ApplyBoxState(entry, false) end)
    return input
end

local function Dropdown(parent, width, fn)
    local b = ns.MakeDropdownButton(parent, nil, width, fn)
    local entry = {box = b.box, role = "field", restAlpha = 0.14, hoverAlpha = .45, thickness = 1, opacity = 0.92}
    ApplyBoxState(entry, false)
    b.boxEntry = entry
    b.label:SetFont(ns.UIFont(false), 10, "")
    b.label:SetTextColor(unpack(palette.ink))
    b.arrow:SetTextColor(unpack(palette.accent))
    themeDropdowns[#themeDropdowns + 1] = entry
    themeTexts[#themeTexts + 1] = {widget = b.label, role = "ink"}
    themeTexts[#themeTexts + 1] = {widget = b.arrow, role = "accent"}
    b:SetScript("OnEnter", function() entry.hovered = true; ApplyBoxState(entry, true) end)
    b:SetScript("OnLeave", function() entry.hovered = false; ApplyBoxState(entry, false) end)
    return b
end

local function Commit(option, value)
    local cfg, key = Profiles.Current(), option.key
    value = ns.Normalize(option, value)
    if cfg[key] == value then return end
    if option.description and not value and #HUD.MenuItems(cfg) == 1 then
        frame.tip:SetText("Keep at least one metric visible.")
        return
    end
    cfg[key] = value
    if (key == "meterX" or key == "meterY") and ns.GetAnchor and ns.GetAnchor("trash_meter") then
        ns.SetAnchor("trash_meter", nil)
    end
    if not Profiles.Previewing() and ns.SaveActiveProfile then ns.SaveActiveProfile() end
    if key == "meterEnabled" or key == "meterWorld" then
        ns.RequestEbonhold()
    else
        Meter.Apply(cfg, ns.db.ebonhold)
        ns.RefreshTrashedOptions()
    end
end

local pickerBacking, pickerHooked
local function PickColor(option)
    local cfg, picker = Profiles.Current(), ColorPickerFrame
    local previous, theme = cfg[option.key], cfg.meterTheme
    picker:Hide()
    picker.func, picker.cancelFunc, picker.opacityFunc = nil, nil, nil
    picker.hasOpacity = false
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    if picker.Raise then picker:Raise() end
    if not pickerBacking and picker.CreateTexture then
        pickerBacking = picker:CreateTexture(nil, "BACKGROUND")
        pickerBacking:SetPoint("TOPLEFT", picker, "TOPLEFT", 10, -10)
        pickerBacking:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -10, 10)
        pickerBacking:SetTexture(0.05, 0.06, 0.08, 0.98)
    end
    if pickerBacking then pickerBacking:Show() end
    if not pickerHooked and picker.HookScript then
        pickerHooked = true
        picker:HookScript("OnHide", function()
            if pickerBacking then pickerBacking:Hide() end
        end)
    end
    picker:SetColorRGB(unpack(previous))
    picker.func = function()
        if cfg ~= Profiles.Current() then return end
        cfg.meterTheme = 8
        Commit(option, {picker:GetColorRGB()})
    end
    picker.cancelFunc = function()
        if cfg ~= Profiles.Current() then return end
        cfg.meterTheme = theme
        Commit(option, previous)
        ns.RefreshTrashedOptions()
    end
    frame.pick, frame.draftPick = picker.func, Profiles.Previewing()
    picker:Show()
end

local function Row(page, option, i, x, width, paired, reorder)
    local key, kind = option.key, option.kind
    local parent = page.body or page
    local row = CreateFrame(kind == "check" and "Button" or "Frame", nil, parent)
    width = width or WIDTH
    local height = option.description and 32 or ROW
    row:SetWidth(width); row:SetHeight(height)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, -(i - 1) * height)
    local tint = row:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints(row); tint:SetTexture(1, 1, 1, .038)
    if i % 2 ~= 0 then tint:Hide() end
    row.tint = tint
    local labelSize = (kind == "check" and paired) and 10 or 11
    local label = Text(row, option.label, labelSize, "ink")
    label:SetPoint("LEFT", row, "LEFT", kind == "check" and 38 or 7, 0)
    label:SetWidth(width - (kind == "check" and (reorder and 84 or 42) or (kind == "choice" and 164 or 126)))
    label:SetJustifyH("LEFT")
    if option.description then
        label:SetWidth(90)
        local note = Text(row, option.description, 10, "muted")
        note:SetPoint("LEFT", row, "LEFT", 132, 0)
        note:SetWidth(width - (reorder and 178 or 142)); note:SetJustifyH("LEFT")
    end
    if reorder then
        local function MoveBtn(glyph, dx, dir)
            local b = CreateFrame("Button", nil, row)
            b:SetWidth(18); b:SetHeight(18)
            b:SetPoint("RIGHT", row, "RIGHT", dx, 0)
            local box, entry = Box(b, "button", nil, false, 0, .42, 1, .92)
            b.box, b.boxEntry = box, entry
            b.label = Text(b, glyph, 9, "muted", true)
            b.label:SetPoint("CENTER")
            b:SetHighlightTexture(ns.WHITE)
            b:GetHighlightTexture():SetVertexColor(1, 1, 1, .08)
            b:SetScript("OnEnter", function() entry.hovered = true; ApplyBoxState(entry, true) end)
            b:SetScript("OnLeave", function() entry.hovered = false; ApplyBoxState(entry, false) end)
            b:SetScript("OnClick", function()
                local cfg = Profiles.Current()
                local list = reorder.getOrder(cfg)
                local pos
                for k = 1, #list do if list[k] == reorder.id then pos = k; break end end
                local dst = pos and (pos + dir)
                if not dst or dst < 1 or dst > #list then return end
                list[pos], list[dst] = list[dst], list[pos]
                Commit(reorder.option, HUD.FormatOrder(list))
            end)
            return b
        end
        row.downBtn = MoveBtn("v", -4, 1)
        row.upBtn = MoveBtn("^", -24, -1)
        page.orderRows[reorder.id] = row
    end
    local control
    if kind == "check" then
        row:SetScript("OnClick", function() Commit(option, not Profiles.Current()[key]) end)
        row:SetHighlightTexture(ns.WHITE)
        row:GetHighlightTexture():SetVertexColor(1, 1, 1, .055)
        control = CreateFrame("Frame", nil, row)
        control:SetWidth(26); control:SetHeight(13)
        control:SetPoint("LEFT", row, "LEFT", 6, 0)
        control.box = Box(control, "field", nil, true, .24, .48, 1, .85)
        control.knob = control:CreateTexture(nil, "OVERLAY")
        control.knob:SetWidth(9); control.knob:SetHeight(9)
        control.knob:SetPoint("LEFT", control, "LEFT", 2, 0)
        control.knob:SetTexture(palette.muted[1], palette.muted[2], palette.muted[3], 0.85)
    elseif kind == "choice" then
        local items = {}
        if key ~= "meterDefaultView" then
            for j, name in ipairs(option.choices) do items[j] = {label = name, value = j} end
        end
        control = Dropdown(row, 148, function(b)
            local cfg = Profiles.Current()
            if key == "meterDefaultView" then items = HUD.MenuItems(cfg, true) end
            ns.OpenPicker(b, items, key == "meterDefaultView" and HUD.DefaultView(cfg) or cfg[key], function(value) Commit(option, value) end, palette)
        end)
    else
        control = Input(row, 54, 7)
        control:SetJustifyH("CENTER")
        control:SetScript("OnEscapePressed", function(self)
            self:SetText(tostring(Profiles.Current()[key])); self:ClearFocus()
        end)
        control:SetScript("OnEditFocusLost", function(self)
            local value = tonumber(self:GetText())
            if value then Commit(option, value) end
            self:SetText(tostring(Profiles.Current()[key]))
        end)
        control:EnableMouseWheel(true)
        control:SetScript("OnMouseWheel", function(_, delta) Commit(option, Profiles.Current()[key] + delta * option.step) end)
        local bounds = Text(row, option.min .. "–" .. option.max, 9, "muted")
        bounds:SetPoint("RIGHT", control, "LEFT", -7, 0)
    end
    if kind ~= "check" then control:SetPoint("RIGHT", row, "RIGHT", -6, 0) end
    if kind == "check" or option.tooltip then
        row:SetScript("OnEnter", function(self)
            if kind == "check" and control then
                PaintPill(control, control.checked, true)
            end
            if option.tooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(option.tooltip, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        local function Clear(self)
            if kind == "check" and control then
                PaintPill(control, control.checked, false)
            end
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
        row:SetScript("OnLeave", Clear)
        row:SetScript("OnHide", Clear)
    end
    page[key] = control
end

local function Message(_, text)
    frame.profiles.message:SetText(text)
end

local function Confirm(action)
    if not selected then return Message(false, "Choose a saved profile first.") end
    local page = frame.profiles
    if pending ~= action then
        pending = action
        page.message:SetText(action .. " '" .. selected .. "'? Click " .. action .. " again to confirm.")
        return
    end
    pending = nil
    if action == "Update" then
        Message(Profiles.Save(selected, true))
    else
        Message(Profiles.Delete(selected))
        selected = nil
        page.saved.label:SetText("Choose a saved profile")
        page.name:SetText("")
    end
end

local function ProfilePage(page)
    frame.profiles = page
    local function Line(text, y, heading)
        local label = Text(page, text, heading and 12 or 10, heading and "accent" or "muted", heading)
        label:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -y)
        label:SetWidth(WIDTH - 12); label:SetJustifyH("LEFT")
        return label
    end
    Line("Start from a preset", 6, true)
    Line("Choose a look to apply it. Saved profiles stay unchanged.", 27)
    local preset = Dropdown(page, 196, function(b)
        ns.OpenPicker(b, Profiles.Presets(), nil, function(value)
            pending = nil
            Message(Profiles.ApplyPreset(value))
            b.label:SetText(value)
            ns.RefreshTrashedOptions()
        end, palette)
    end)
    preset:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -50)
    preset.label:SetText("Choose a preset")
    Line("Save the current look", 98, true)
    Line("Name your copy. Recording, position and combat history are separate.", 120)
    page.name = Input(page, 196, 40)
    page.name:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -148)
    page.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local save = Button(page, "Save as new", 112, function()
        local name = page.name:GetText():match("^%s*(.-)%s*$")
        local ok, msg = Profiles.Save(name)
        if ok then selected = name; page.saved.label:SetText(name) end
        pending = nil
        Message(ok, msg)
    end)
    save:SetPoint("LEFT", page.name, "RIGHT", 8, 0)
    Line("Saved profiles", 196, true)
    page.saved = Dropdown(page, 196, function(b)
        local names = Profiles.Names()
        if #names == 0 then return Message(false, "No saved profiles yet. Save a look above first.") end
        ns.OpenPicker(b, names, selected, function(value)
            pending, selected = nil, value
            b.label:SetText(value); page.name:SetText(value)
            page.message:SetText("")
        end, palette)
    end)
    page.saved:SetPoint("TOPLEFT", page, "TOPLEFT", 6, -222)
    page.saved.label:SetText("Choose a saved profile")
    local load = Button(page, "Load", 92, function()
        pending = nil
        Message(Profiles.Load(selected))
        ns.RefreshTrashedOptions()
    end)
    load:SetPoint("TOPLEFT", page.saved, "BOTTOMLEFT", 0, -12)
    local update = Button(page, "Update", 98, function() Confirm("Update") end)
    update:SetPoint("LEFT", load, "RIGHT", 8, 0)
    local delete = Button(page, "Delete", 92, function() Confirm("Delete") end)
    delete:SetPoint("LEFT", update, "RIGHT", 8, 0)
    page.message = Line("", 300)
end

local function BuildPreviewPane(header)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetWidth(PREVIEW_W)
    pane:SetHeight(370)
    pane:SetPoint("TOPLEFT", header, "BOTTOMLEFT", RAIL_W + 8 + WIDTH + 18, -8)

    local heading = Text(pane, "LIVE PREVIEW", 10, "muted", true)
    heading:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -2)

    -- Live Smoked Glass Mini Meter Preview Card
    local card = CreateFrame("Frame", nil, pane)
    card:SetWidth(244); card:SetHeight(140)
    card:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -18)
    card.box = ns.MakeBox(card)

    local mHeader = CreateFrame("Frame", nil, card)
    mHeader:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    mHeader:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
    mHeader:SetHeight(22)
    local mTitle = Text(mHeader, "Trashed! · Damage · Live", 10, "ink", true, true)
    mTitle:SetPoint("LEFT", mHeader, "LEFT", 8, 0)
    local mHeadRule = mHeader:CreateTexture(nil, "OVERLAY")
    mHeadRule:SetPoint("BOTTOMLEFT", mHeader, "BOTTOMLEFT", 6, 0)
    mHeadRule:SetPoint("BOTTOMRIGHT", mHeader, "BOTTOMRIGHT", -6, 0)
    mHeadRule:SetHeight(1)

    local rows = {}
    for i = 1, #PREVIEW_ROWS do
        local row = CreateFrame("Frame", nil, card)
        row:SetWidth(232); row:SetHeight(21)
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -26 - (i - 1) * 23)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(row)
        bg:SetTexture(0, 0, 0, 0.28)
        local bar = row:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        bar:SetTexture(ns.WHITE)
        local stripe = row:CreateTexture(nil, "BORDER")
        stripe:SetAllPoints(row)
        stripe:SetTexture(1, 1, 1, 0.055)
        stripe:Hide()
        local pip = row:CreateTexture(nil, "OVERLAY")
        pip:SetWidth(2)
        pip:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        pip:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        local d = PREVIEW_ROWS[i]
        pip:SetTexture(d.origin[1], d.origin[2], d.origin[3], 0.95)
        local name = Text(row, d.name, 10, "ink", false, true)
        name:SetPoint("LEFT", row, "LEFT", 6, 0)
        name:SetWidth(134); name:SetJustifyH("LEFT")
        local dps = Text(row, "", 9, "muted", false, true)
        dps:SetPoint("RIGHT", row, "RIGHT", -3, 0)
        dps:SetJustifyH("RIGHT")
        local amt = Text(row, "", 10, "ink", true, true)
        amt:SetPoint("RIGHT", dps, "LEFT", -6, 0)
        amt:SetJustifyH("RIGHT")
        rows[i] = { frame = row, bg = bg, bar = bar, stripe = stripe, pip = pip, name = name, amt = amt, dps = dps }
    end

    local mFooter = CreateFrame("Frame", nil, card)
    mFooter:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
    mFooter:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, 0)
    mFooter:SetHeight(20)
    local mFootRule = mFooter:CreateTexture(nil, "OVERLAY")
    mFootRule:SetPoint("TOPLEFT", mFooter, "TOPLEFT", 6, 0)
    mFootRule:SetPoint("TOPRIGHT", mFooter, "TOPRIGHT", -6, 0)
    mFootRule:SetHeight(1)
    local mFootText = Text(mFooter, "5.53B · 149.7M DPS · 36.97s", 10, "muted", false, true)
    mFootText:SetPoint("CENTER", mFooter, "CENTER", 0, 0)

    -- Window 2 badge pill (shown when meterSecondWindow is ON)
    local badge = CreateFrame("Frame", nil, pane)
    badge:SetWidth(244); badge:SetHeight(22)
    badge:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -164)
    badge.box = ns.MakeBox(badge)
    badge.label = Text(badge, "Window 2: Healing", 10, "accent", true, true)
    badge.label:SetPoint("CENTER", badge, "CENTER", 0, 0)
    badge:Hide()

    local compactNote = Text(pane, "Compact mode: bars only in combat", 10, "muted", false, true)
    compactNote:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -168)
    compactNote:Hide()

    -- Live Mini DPS Sparkline Preview Card
    local sparkLabel = Text(pane, "TIMELINE SPARKLINE", 10, "muted", true)
    sparkLabel:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -196)

    local spark = CreateFrame("Frame", nil, pane)
    spark:SetWidth(244); spark:SetHeight(82)
    spark:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -212)
    spark.box = ns.MakeBox(spark)

    local sparkReadout = Text(spark, "Peak 1.32B · 85.4% uptime", 10, "muted", false, true)
    sparkReadout:SetPoint("TOPLEFT", spark, "TOPLEFT", 8, -6)

    local plotX, plotY, plotW, plotH = 8, 24, 228, 50
    local midGrid = spark:CreateTexture(nil, "BACKGROUND")
    midGrid:SetPoint("TOPLEFT", spark, "TOPLEFT", plotX, -plotY - plotH * 0.5)
    midGrid:SetWidth(plotW); midGrid:SetHeight(1)
    midGrid:SetTexture(1, 1, 1, 0.08)

    local baseGrid = spark:CreateTexture(nil, "BACKGROUND")
    baseGrid:SetPoint("TOPLEFT", spark, "TOPLEFT", plotX, -plotY - plotH)
    baseGrid:SetWidth(plotW); baseGrid:SetHeight(1)
    baseGrid:SetTexture(1, 1, 1, 0.14)

    -- Cyan shaded Burst highlight band covering points 5..8
    local nPts = #SPARK_POINTS
    local dx = plotW / (nPts - 1)
    local burstBand = spark:CreateTexture(nil, "BORDER")
    burstBand:SetPoint("BOTTOMLEFT", spark, "TOPLEFT", plotX + 4 * dx, -(plotY + plotH))
    burstBand:SetWidth(3 * dx)
    burstBand:SetHeight(plotH)
    burstBand:SetTexture(0.28, 0.82, 0.96, 0.13)

    local sparkPlot = CreateFrame("Frame", nil, spark)
    sparkPlot:SetPoint("TOPLEFT", spark, "TOPLEFT", plotX, -plotY)
    sparkPlot:SetWidth(plotW); sparkPlot:SetHeight(plotH)

    local lines, subLines, fills = {}, {}, {}
    for i = 1, nPts - 1 do
        local line = sparkPlot:CreateTexture(nil, "OVERLAY")
        line:SetTexture(ns.TrashedMedia .. "Trace.tga")
        lines[i] = line
        local sub = sparkPlot:CreateTexture(nil, "ARTWORK")
        sub:SetTexture(ns.TrashedMedia .. "Trace.tga")
        subLines[i] = sub
        local fill = sparkPlot:CreateTexture(nil, "BORDER")
        fill:Hide()
        fills[i] = fill
    end

    -- Quiet live config summary below sparkline
    local summary1 = Text(pane, "", 10, "muted", false, true)
    summary1:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -304)
    local summary2 = Text(pane, "", 10, "muted", false, true)
    summary2:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -320)
    local summary3 = Text(pane, "", 10, "muted", false, true)
    summary3:SetPoint("TOPLEFT", pane, "TOPLEFT", 2, -336)

    preview = {
        pane = pane,
        card = card,
        mHeader = mHeader,
        mTitle = mTitle,
        mHeadRule = mHeadRule,
        rows = rows,
        mFooter = mFooter,
        mFootRule = mFootRule,
        mFootText = mFootText,
        badge = badge,
        compactNote = compactNote,
        spark = spark,
        sparkPlot = sparkPlot,
        plotW = plotW,
        plotH = plotH,
        sparkReadout = sparkReadout,
        midGrid = midGrid,
        baseGrid = baseGrid,
        burstBand = burstBand,
        lines = lines,
        subLines = subLines,
        fills = fills,
        summary1 = summary1,
        summary2 = summary2,
        summary3 = summary3,
    }
end

local function RefreshPreview(cfg)
    if not preview then return end
    local mpal = PreviewPalette(cfg)
    local snap = ns.db and ns.db.pixelSnap
    local glass = cfg.meterGlassStyle ~= false
    local mOpacity = ns.Clamp((cfg.meterOpacity or 91) / 100, 0, 1)
    local borderT = cfg.meterBorder ~= false and 1 or 0
    local barOpacity = ns.Clamp((cfg.meterBarOpacity or 100) / 100, 0, 1)
    local barStyle = cfg.meterBarStyle or 1
    local compact = cfg.meterCompact and true or false
    local showHeader = not compact and cfg.meterHeader ~= false
    local showFooter = not compact and cfg.meterFooter ~= false
    local useActive = cfg.meterActiveTime ~= false

    if glass then
        ns.ApplyGlassChrome(preview.card, preview.card.box, mpal, mOpacity, snap, borderT)
    else
        ns.HideGlassChrome(preview.card)
        preview.card.box:Set(mpal.sheet, mOpacity, mpal.outline, borderT, 0.88, snap)
    end

    if showHeader then
        preview.mHeader:Show()
        preview.mTitle:SetTextColor(unpack(mpal.ink))
        preview.mHeadRule:SetTexture(mpal.outline[1], mpal.outline[2], mpal.outline[3], 0.20)
    else
        preview.mHeader:Hide()
    end

    local startY = showHeader and 26 or 12
    local rowStep = compact and 28 or 23
    local rowH = compact and 24 or 21
    local barTex = barStyle == 2 and ns.STOCK_BAR or ns.WHITE
    local numFmt = cfg.meterNumberFormat or 1
    local fullNums = numFmt >= 3
    for i, r in ipairs(preview.rows) do
        local d = PREVIEW_ROWS[i]
        r.frame:ClearAllPoints()
        r.frame:SetPoint("TOPLEFT", preview.card, "TOPLEFT", 6, -startY - (i - 1) * rowStep)
        r.frame:SetHeight(rowH)
        local c = cfg.meterSchoolColors ~= false and d.school
            or (cfg.meterClassColors ~= false and d.class)
            or nil
        local cr, cg, cb, baseAlpha
        if c then
            cr, cg, cb = c[1], c[2], c[3]
            baseAlpha = 0.86 - 0.54 * (0.25 * cr + 0.65 * cg + 0.10 * cb)
        else
            cr, cg, cb = mpal.accent[1], mpal.accent[2], mpal.accent[3]
            baseAlpha = 0.34
        end
        r.bar:SetTexture(barTex)
        r.bar:SetVertexColor(cr, cg, cb, baseAlpha * barOpacity)
        r.bar:SetWidth(math.max(8, math.floor(232 * d.share + 0.5)))
        if barStyle == 3 and i % 2 == 0 then r.stripe:Show() else r.stripe:Hide() end
        r.name:SetWidth(fullNums and 108 or 134)
        r.amt:SetText(ns.FormatNumber(d.amtVal, numFmt))
        r.dps:SetText(fullNums and "" or ns.FormatNumber(d.dpsVal, numFmt))
        r.name:SetTextColor(unpack(mpal.ink))
        r.amt:SetTextColor(unpack(mpal.ink))
        r.dps:SetTextColor(RoleColor("muted", mpal))
    end

    if showFooter then
        preview.mFooter:Show()
        preview.mFootRule:SetTexture(mpal.outline[1], mpal.outline[2], mpal.outline[3], 0.22)
        preview.mFootText:SetTextColor(RoleColor("muted", mpal))
        local fp = {}
        for _, slot in ipairs(HUD.FooterOrder(cfg)) do
            if slot == 1 and cfg.meterFooterTotal ~= false then fp[#fp + 1] = ns.FormatNumber(5533261521, numFmt)
            elseif slot == 2 and cfg.meterFooterRate ~= false then fp[#fp + 1] = ns.FormatNumber(useActive and 149680000 or 138330000, numFmt) .. " DPS"
            elseif slot == 3 and cfg.meterFooterShare then fp[#fp + 1] = "100.0%"
            elseif slot == 4 and cfg.meterFooterTime ~= false then fp[#fp + 1] = useActive and "36.97s" or "40.00s" end
        end
        preview.mFootText:SetText(#fp > 0 and table.concat(fp, " · ") or "Footer hidden")
    else
        preview.mFooter:Hide()
    end

    local cardH = showHeader and (showFooter and 140 or 122) or (compact and 132 or (showFooter and 126 or 108))
    preview.card:SetHeight(cardH)

    if cfg.meterSecondWindow then
        local viewName = HUD.secondViews[cfg.meterSecondView or 2] or "Healing"
        preview.badge.label:SetText("Window 2: " .. viewName)
        preview.badge.label:SetTextColor(unpack(mpal.accent))
        preview.badge.box:Set(mpal.accent, 0.14, mpal.accent, 1, 0.40, snap)
        preview.badge:Show()
        preview.compactNote:Hide()
    else
        preview.badge:Hide()
        if compact then preview.compactNote:Show() else preview.compactNote:Hide() end
    end

    -- Sparkline preview
    local tOpacity = ns.Clamp((cfg.timelineOpacity or 90) / 100, 0.55, 0.95)
    if glass then
        ns.ApplyGlassChrome(preview.spark, preview.spark.box, mpal, tOpacity, snap, 1)
    else
        ns.HideGlassChrome(preview.spark)
        preview.spark.box:Set(mpal.sheet, tOpacity, mpal.outline, 1, 0.25, snap)
    end
    preview.sparkReadout:SetText("Peak " .. ns.FormatNumber(1320000000, numFmt) .. " · 85.4% uptime")
    preview.sparkReadout:SetTextColor(RoleColor("muted", mpal))
    if cfg.timelineGridlines ~= false then
        preview.midGrid:Show(); preview.baseGrid:Show()
    else
        preview.midGrid:Hide(); preview.baseGrid:Hide()
    end
    local curveStyle = cfg.timelineCurveStyle or 1
    local acc = mpal.accent
    local thick = curveStyle == 2
    local pad = thick and 3 or 2
    local denom = thick and 341 or 512
    local plot, pw, ph = preview.sparkPlot, preview.plotW, preview.plotH
    local nPts = #SPARK_POINTS
    local dx = pw / (nPts - 1)
    local function DrawSeg(tex, x, y1, y2, r, g, b, a)
        local dy = y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        local top = math.max(0, math.min(y1, y2) - pad)
        local bottom = math.min(ph, math.max(y1, y2) + pad)
        if len == 0 or bottom <= top then tex:Hide(); return end
        local k = dx / len / denom
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", plot, "TOPLEFT", x, -top)
        tex:SetWidth(dx); tex:SetHeight(bottom - top)
        tex:SetTexCoord(0, .5 + (top - y1) * k, 0, .5 + (bottom - y1) * k, 1, .5 + (top - y2) * k, 1, .5 + (bottom - y2) * k)
        tex:SetVertexColor(r, g, b, a)
        tex:Show()
    end
    for i = 1, nPts - 1 do
        local x = (i - 1) * dx
        local v1, v2 = SPARK_POINTS[i], SPARK_POINTS[i + 1]
        local y1 = ph - math.max(2, v1 * (ph - 4))
        local y2 = ph - math.max(2, v2 * (ph - 4))
        DrawSeg(preview.lines[i], x, y1, y2, acc[1], acc[2], acc[3], 0.96)
        local sy1 = ph - math.max(2, (v1 * 0.48 + 0.06) * (ph - 4))
        local sy2 = ph - math.max(2, (v2 * 0.48 + 0.06) * (ph - 4))
        DrawSeg(preview.subLines[i], x, sy1, sy2, 1.00, 0.56, 0.24, 0.65)
        local fill = preview.fills[i]
        if curveStyle == 3 then
            local fy = (y1 + y2) * 0.5
            fill:ClearAllPoints()
            fill:SetPoint("TOPLEFT", plot, "TOPLEFT", x, -fy)
            fill:SetWidth(dx); fill:SetHeight(math.max(1, ph - fy))
            fill:SetTexture(acc[1], acc[2], acc[3], 0.16)
            fill:Show()
        else
            fill:Hide()
        end
    end

    local themeName = THEME_NAMES[cfg.meterTheme or 1] or "Follow UI"
    local barName = BAR_STYLE_NAMES[barStyle] or "Flat"
    local curveName = CURVE_STYLE_NAMES[curveStyle] or "Crisp 2px"
    preview.summary1:SetText("Theme: " .. themeName .. " · " .. (glass and "Glass" or "Solid"))
    preview.summary2:SetText("BG " .. (cfg.meterOpacity or 91) .. "% · Bars " .. (cfg.meterBarOpacity or 100) .. "% · " .. barName)
    preview.summary3:SetText("Nums: " .. (NUM_FMT_NAMES[numFmt] or "Short") .. " · " .. curveName .. " · TL " .. (cfg.timelineOpacity or 90) .. "%")
end

local function CloseColor()
    if frame.pick and ColorPickerFrame.func == frame.pick then ColorPickerFrame:Hide() end
    frame.pick, frame.draftPick = nil, nil
end

function ns.RefreshTrashedOptions()
    if not frame or not frame:IsShown() then return end
    local cfg, previewing = Profiles.Current(), Profiles.Previewing()
    local nextPal = ns.GetPalette()
    if not SamePalette(palette, nextPal) then
        palette = nextPal
        ApplyPalette()
    else
        ApplyFrameChrome(cfg)
    end
    if frame.draftPick and not previewing then CloseColor() end
    local page, group = frame.pages[active], groups[active]
    frame.status:SetText(previewing and "Preview  /  sample bars"
        or not ns.db.ebonhold and (ns.standalone and "Enable Trashed meter" or "Enable Ebonhold in TrashHub")
        or not cfg.meterEnabled and "Recording off" or not cfg.meterVisible and "Meter hidden" or "/trashed settings")
    frame.nav[1]:EnableMouse(not previewing)
    frame.nav[1]:SetAlpha(previewing and .45 or 1)
    if previewing then
        frame.preview:Hide(); frame.apply:Show(); frame.discard:Show()
        frame.tip:SetText("Close or enter combat to discard.")
    else
        frame.preview:Show(); frame.apply:Hide(); frame.discard:Hide()
        local busy = InCombatLockdown() or Meter.Recording()
        frame.preview:EnableMouse(not busy)
        frame.preview:SetAlpha(busy and .45 or 1)
        frame.tip:SetText(busy and "Preview available after combat." or "Preview a look before applying it.")
    end
    if group then
        if page.customColors then
            local show = cfg.meterTheme == 8
            if show then page.customColors:Show() else page.customColors:Hide() end
            page.body:ClearAllPoints()
            page.body:SetPoint("TOPLEFT", page, "TOPLEFT", 0, show and -2 * ROW or -ROW)
        end
        if page.orderRows and page.getOrder then
            local list = page.getOrder(cfg)
            local baseY, rowH = page.orderOffsetY or 0, page.orderRowH or ROW
            for pos, id in ipairs(list) do
                local r = page.orderRows[id]
                if r then
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(baseY + (pos - 1) * rowH))
                    if r.tint then
                        if (pos + (page.orderStartIdx or 0)) % 2 == 0 then r.tint:Show() else r.tint:Hide() end
                    end
                    if r.upBtn then
                        r.upBtn:EnableMouse(pos > 1)
                        r.upBtn:SetAlpha(pos > 1 and 1 or 0.28)
                    end
                    if r.downBtn then
                        r.downBtn:EnableMouse(pos < #list)
                        r.downBtn:SetAlpha(pos < #list and 1 or 0.28)
                    end
                end
            end
        end
        for _, option in ipairs(group.controls) do
            local control = page[option.key]
            if control and not option.hidden then
                local value = cfg[option.key]
                if option.key == "meterDefaultView" then value = HUD.DefaultView(cfg) end
                if option.kind == "check" then
                    control.checked = value and true or false
                    PaintPill(control, control.checked, false)
                elseif option.kind == "choice" then control.label:SetText(option.choices[value])
                elseif option.kind == "color" then control.swatch:SetTexture(unpack(value))
                else control:SetText(tostring(value)) end
            end
        end
    end
    RefreshPreview(cfg)
end

local function Select(i)
    ns.ClosePicker()
    active, pending = i, nil
    for j, b in ipairs(frame.nav) do
        local on = j == i
        b.box:Set(on and palette.buttonSelected or palette.sidebar, on and 0.85 or 0, palette.accent, 0, 0, ns.db.pixelSnap)
        if b.accentBar then
            b.accentBar:SetTexture(unpack(palette.accent))
            if on then b.accentBar:Show() else b.accentBar:Hide() end
        end
        b.label:SetTextColor(unpack(on and palette.accent or palette.ink))
        if on then frame.pages[j]:Show() else frame.pages[j]:Hide() end
    end
    frame.profiles.message:SetText("")
    ns.RefreshTrashedOptions()
end

RaiseFrame = function()
    if frame and frame.Raise then frame:Raise() end
end

local function Create()
    palette = ns.GetPalette()
    frame = CreateFrame("Frame", "TrashedOptions", UIParent)
    frame:Hide()
    frame:SetWidth(FRAME_W); frame:SetHeight(FRAME_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", -40, 26)
    frame:SetFrameStrata("DIALOG"); frame:SetFrameLevel(10)
    frame:SetToplevel(true); frame:SetClampedToScreen(true)
    frame:SetMovable(true); frame:EnableMouse(true)
    frame:SetScript("OnMouseDown", RaiseFrame)
    frame.box = Box(frame, "base", nil, true, .25, .25, 1, .88)
    ApplyFrameChrome()
    frame.nav, frame.pages = {}, {}
    tinsert(UISpecialFrames, "TrashedOptions")

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT"); header:SetPoint("TOPRIGHT", frame, "TOPRIGHT")
    header:SetHeight(HEADER_H); header:EnableMouse(true); header:RegisterForDrag("LeftButton")
    header.box = Box(header, "chrome", nil, false, 0, 0, 0, 0.72)
    local headerDiv = Divider(header, 0.16)
    headerDiv:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT"); headerDiv:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT")
    headerDiv:SetHeight(1)
    header:SetScript("OnMouseDown", RaiseFrame)
    header:SetScript("OnDragStart", function() RaiseFrame(); frame:StartMoving() end)
    header:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    local title = Text(header, "Trashed! Combat Analysis", 15, "accent", true)
    title:SetPoint("LEFT", header, "LEFT", 14, 0)
    local close = Button(header, "×", 25, function() frame:Hide() end)
    close:SetPoint("RIGHT", header, "RIGHT", -10, 0)
    frame.status = Text(header, "", 10, "muted")
    frame.status:SetPoint("RIGHT", close, "LEFT", -12, 0)

    local rail = CreateFrame("Frame", nil, frame)
    rail:SetWidth(RAIL_W); rail:SetPoint("TOPLEFT", header, "BOTTOMLEFT"); rail:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
    rail.box = Box(rail, "sidebar", nil, false, 0, 0, 0, 0.72)
    local railDiv = Divider(rail, 0.16)
    railDiv:SetPoint("TOPRIGHT", rail, "TOPRIGHT"); railDiv:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT")
    railDiv:SetWidth(1)

    local previewDiv = Divider(frame, 0.16)
    previewDiv:SetPoint("TOPLEFT", header, "BOTTOMLEFT", RAIL_W + 8 + WIDTH + 8, 0)
    previewDiv:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", RAIL_W + 8 + WIDTH + 8, 42)
    previewDiv:SetWidth(1)

    local footerDiv = Divider(frame, 0.14)
    footerDiv:SetPoint("BOTTOMLEFT", rail, "BOTTOMRIGHT", 0, 42)
    footerDiv:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 42)
    footerDiv:SetHeight(1)

    for i = 1, #groups + 1 do
        local group = groups[i]
        local nav = Button(rail, group and group.label or "Profiles", 132, function() Select(i) end, true)
        nav:SetHeight(29); nav:SetPoint("TOPLEFT", rail, "TOPLEFT", 7, -10 - (i - 1) * 33)
        nav.label:SetFont(ns.UIFont(true), 11, ns.FontFlags())
        nav.label:ClearAllPoints(); nav.label:SetPoint("LEFT", nav, "LEFT", 10, 0)
        nav.accentBar = nav:CreateTexture(nil, "OVERLAY")
        nav.accentBar:SetPoint("TOPLEFT", nav, "TOPLEFT", 0, 0)
        nav.accentBar:SetPoint("BOTTOMLEFT", nav, "BOTTOMLEFT", 0, 0)
        nav.accentBar:SetWidth(2)
        nav.accentBar:SetTexture(unpack(palette.accent))
        nav.accentBar:Hide()
        local page = CreateFrame("Frame", nil, frame)
        page:SetWidth(WIDTH); page:SetHeight(384)
        page:SetPoint("TOPLEFT", rail, "TOPRIGHT", 8, -8)
        frame.nav[i], frame.pages[i] = nav, page
        if group then
            local isMetricMenu = group.label == "Metric menu"
            local isFooterGroup = group.label == "Personal summary"
            local orderOpt
            if isMetricMenu or isFooterGroup then
                for _, opt in ipairs(group.controls) do
                    if opt.key == "meterMetricOrder" or opt.key == "meterFooterOrder" then orderOpt = opt; break end
                end
                page.orderRows = {}
                page.getOrder = isMetricMenu and HUD.MetricOrder or HUD.FooterOrder
                page.orderOffsetY = isFooterGroup and ROW or 0
                page.orderRowH = isMetricMenu and 32 or ROW
                page.orderStartIdx = isFooterGroup and 1 or 0
            end
            if isMetricMenu then
                local help = Text(page, "Use ^ / v to reorder. Hiding a metric only removes it from the menu.", 10, "muted")
                help:SetPoint("TOPLEFT", page, "TOPLEFT", 7, -338)
                help:SetWidth(WIDTH - 14); help:SetJustifyH("LEFT")
            elseif isFooterGroup then
                local help = Text(page, "Use ^ / v to reorder the bottom summary readout.", 10, "muted")
                help:SetPoint("TOPLEFT", page, "TOPLEFT", 7, -156)
                help:SetWidth(WIDTH - 14); help:SetJustifyH("LEFT")
            end
            local j, row = 1, 1
            while j <= #group.controls do
                local option = group.controls[j]
                if option.hidden then
                    j = j + 1
                else
                    local nextOption = group.controls[j + 1]
                    if nextOption and nextOption.hidden then nextOption = nil end
                    if option.kind == "color" then
                        local colors = CreateFrame("Frame", nil, page)
                        colors:SetWidth(WIDTH); colors:SetHeight(ROW)
                        colors:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -ROW)
                        page.customColors = colors
                        for k = 0, 2 do
                            local color = group.controls[j + k]
                            local b = Button(colors, color.label, 120, function() PickColor(color) end)
                            b:SetPoint("LEFT", colors, "LEFT", 4 + k * 126, 0)
                            b.swatch = b:CreateTexture(nil, "ARTWORK")
                            b.swatch:SetWidth(20); b.swatch:SetHeight(12)
                            b.swatch:SetPoint("LEFT", b, "LEFT", 6, 0)
                            b.label:SetFont(ns.UIFont(true), 10, ns.FontFlags())
                            b.label:ClearAllPoints(); b.label:SetPoint("LEFT", b.swatch, "RIGHT", 5, 0)
                            page[color.key] = b
                        end
                        page.body = CreateFrame("Frame", nil, page)
                        page.body:SetWidth(WIDTH); page.body:SetHeight(ROW * (#group.controls - j - 2))
                        j, row = j + 3, 1
                    elseif isMetricMenu and orderOpt then
                        Row(page, option, row, nil, nil, false, {id = option.value, option = orderOpt, getOrder = HUD.MetricOrder})
                        j, row = j + 1, row + 1
                    elseif isFooterGroup and orderOpt and j >= 2 and j <= 5 then
                        Row(page, option, row, nil, nil, false, {id = j - 1, option = orderOpt, getOrder = HUD.FooterOrder})
                        j, row = j + 1, row + 1
                    elseif option.kind == "check" and not option.description and not isFooterGroup and nextOption and nextOption.kind == "check"
                        and #option.label <= 27 and #nextOption.label <= 27 then
                        Row(page, option, row, 0, 188, true)
                        Row(page, nextOption, row, 194, 188, true)
                        j, row = j + 2, row + 1
                    else
                        Row(page, option, row)
                        j, row = j + 1, row + 1
                    end
                end
            end
        else ProfilePage(page) end
    end

    BuildPreviewPane(header)

    frame.tip = Text(frame, "", 10, "muted")
    frame.tip:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", RAIL_W + 14, 15)
    local function EndPreview(accept)
        ns.ClosePicker()
        CloseColor()
        pending = nil
        frame.profiles.message:SetText("")
        Profiles.Finish(accept)
        ns.RefreshTrashedOptions()
    end
    frame.preview = Button(frame, "Preview", 94, function()
        Select(active == 1 and 2 or active)
        Profiles.Begin()
    end)
    frame.preview:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 10)
    frame.apply = Button(frame, "Apply", 84, function() EndPreview(true) end)
    frame.apply:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 10)
    frame.discard = Button(frame, "Discard", 84, function() EndPreview(false) end)
    frame.discard:SetPoint("RIGHT", frame.apply, "LEFT", -8, 0)
    local reset = Button(rail, "Reset appearance", 132, function()
        pending = nil
        Message(Profiles.ApplyPreset("Original"))
    end)
    reset:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 7, 10)
    reset.label:SetFont(ns.UIFont(true), 10, ns.FontFlags())
    frame:SetScript("OnShow", function(self)
        if self.Raise then self:Raise() end
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
    end)
    frame:SetScript("OnHide", function(self)
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        EndPreview(false)
    end)
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" and Profiles.Previewing() then EndPreview(false) end
        ns.RefreshTrashedOptions()
    end)
end

function ns.OpenTrashedOptions()
    if not frame then Create() end
    local nextPal = ns.GetPalette()
    if not SamePalette(palette, nextPal) then
        palette = nextPal
        ApplyPalette()
    end
    Select(active or 1)
    frame:Show()
    ns.RefreshTrashedOptions()
end
