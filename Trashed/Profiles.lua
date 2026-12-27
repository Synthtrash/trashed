local _, ns = ...
if not ns.active then return end

local Profiles = {}
ns.TrashedProfiles = Profiles

-- Presets override visual defaults, never the previous look or the recording rules.
local presets = {
    {"Original", {}},
    {"Compact", {meterWidth = 292, meterRows = 5, meterRowHeight = 17, meterFontSize = 11,
        meterContext = false, meterHeadings = false, meterColumns = 2, meterFooterTime = false,
        meterFooterTotal = false, meterTheme = 3}},
    {"Raid roster", {meterWidth = 402, meterRows = 12, meterRowHeight = 19, meterRanks = true,
        meterBarStyle = 3, meterTheme = 2, meterFooterShare = true, meterFont = 3}},
    {"Glass", {meterTheme = 6, meterOpacity = 18, meterBarOpacity = 70, meterBorder = false,
        meterRowGap = 2, meterHeadings = false, meterOutline = 3, meterClassColors = false}},
    {"Bars only", {meterWidth = 306, meterRows = 4, meterRowHeight = 20, meterOpacity = 0,
        meterBorder = false, meterHeader = false, meterContext = false, meterHeadings = false,
        meterFooter = false, meterColumns = 6, meterRanks = true, meterOutline = 3}},
    {"Classic", {meterTheme = 5, meterWidth = 354, meterRowHeight = 23, meterRows = 7,
        meterBarStyle = 2, meterFont = 2, meterOutline = 3, meterRanks = true, meterRowGap = 1}},
    {"High contrast", {meterTheme = 7, meterWidth = 442, meterRows = 5, meterRowHeight = 29,
        meterFontSize = 16, meterRowGap = 2, meterOutline = 4, meterBarOpacity = 55,
        meterOpacity = 100, meterColumns = 2, meterClassColors = false, meterSchoolColors = false}},
    {"Mocha", {meterTheme = 4, meterWidth = 372, meterRows = 5, meterRowHeight = 25,
        meterRowGap = 3, meterBarStyle = 3, meterClassColors = false, meterColumns = 4,
        meterFooterShare = true, meterFooterTime = false}},
}
local items = {}
for i, preset in ipairs(presets) do items[i] = {label = preset[1], value = preset[1]} end

function Profiles.Presets() return items end

local function CopyLook(target, source)
    for _, group in ipairs(ns.TrashedSettings.groups) do
        if group.visual then
            for _, option in ipairs(group.controls) do
                target[option.key] = ns.Normalize(option, source[option.key])
            end
        end
    end
end

local draft, owner

function Profiles.Current()
    if owner ~= ns.db.ebonholdCfg then draft, owner = nil, nil end
    return draft or ns.db.ebonholdCfg
end

function Profiles.Previewing()
    return Profiles.Current() ~= ns.db.ebonholdCfg
end

local function Refresh()
    if not draft and ns.SaveActiveProfile then ns.SaveActiveProfile() end
    ns.Trashed.Apply(ns.db.ebonholdCfg, ns.db.ebonhold)
    ns.RefreshTrashedOptions()
end

function Profiles.Begin()
    if InCombatLockdown() or ns.Trashed.Recording() or Profiles.Previewing() then return end
    owner = ns.db.ebonholdCfg
    -- Only the visual fields are editable. Position and recording stay with the real meter.
    draft = setmetatable({}, {__index = owner})
    CopyLook(draft, owner)
    Refresh()
end

function Profiles.Finish(accept)
    if not Profiles.Previewing() then return end
    if accept then CopyLook(owner, draft) end
    draft, owner = nil, nil
    Refresh()
end

local function Apply(look)
    CopyLook(Profiles.Current(), look)
    Refresh()
end

function Profiles.ApplyPreset(name)
    for _, preset in ipairs(presets) do
        if preset[1] == name then
            Apply(preset[2])
            return true, name .. (draft and " preview. Apply to keep it." or " applied. Customize it or save a copy.")
        end
    end
    return false, "Choose a preset first."
end

local function Store()
    return ns.GetAccountStore("trashedProfiles", true)
end

function Profiles.Names()
    local list = {}
    for name, look in pairs(Store()) do
        if type(name) == "string" and type(look) == "table" then list[#list + 1] = {label = name, value = name} end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

function Profiles.Save(name, overwrite)
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 40 or name:find("[|%c]") then return false, "Use a short name without control codes or |." end
    local store = Store()
    if store[name] and not overwrite then return false, "That name exists. Use Update to replace it." end
    local look = {}
    CopyLook(look, Profiles.Current())
    store[name] = look
    return true, "Saved " .. name .. "."
end

function Profiles.Load(name)
    local look = Store()[name]
    if type(look) ~= "table" then return false, "Choose a saved profile first." end
    Apply(look)
    return true, (draft and "Previewing " or "Loaded ") .. name .. "."
end

function Profiles.Delete(name)
    local store = Store()
    if not store[name] then return false, "Choose a saved profile first." end
    store[name] = nil
    return true, "Deleted " .. name .. "."
end
