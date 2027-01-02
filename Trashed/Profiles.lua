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

local function CopyLook(target, source, includeProfile, preserveMissing)
    for _, group in ipairs(ns.TrashedSettings.groups) do
        if group.visual or includeProfile then
            for _, option in ipairs(group.controls) do
                if group.visual or option.profile then
                    if not (preserveMissing and source[option.key] == nil and target[option.key] ~= nil) then
                        target[option.key] = ns.Normalize(option, source[option.key])
                    end
                end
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
    -- Only visual and profile-flagged fields are editable. Position and recording stay with the real meter.
    draft = setmetatable({}, {__index = owner})
    CopyLook(draft, owner, true)
    Refresh()
end

function Profiles.Finish(accept)
    if not Profiles.Previewing() then return end
    if accept then CopyLook(owner, draft, true) end
    draft, owner = nil, nil
    Refresh()
end

local function Apply(look, includeProfile, preserveMissing)
    CopyLook(Profiles.Current(), look, includeProfile, preserveMissing)
    Refresh()
end

function Profiles.ApplyPreset(name)
    for _, preset in ipairs(presets) do
        if preset[1] == name then
            Apply(preset[2], false)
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
    local store = Store()
    if store then
        for name, look in pairs(store) do
            if type(name) == "string" and type(look) == "table" then list[#list + 1] = {label = name, value = name} end
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

function Profiles.Save(name, overwrite)
    if type(name) ~= "string" then return false, "Enter a profile name." end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 40 or name:find("[|%c]") then return false, "Use a short name without control codes or |." end
    local store = Store()
    if not store then return false, "Profile storage is unavailable." end
    if store[name] and not overwrite then return false, "That name exists. Use Update to replace it." end
    local look = {}
    CopyLook(look, Profiles.Current(), true)
    store[name] = look
    return true, "Saved " .. name .. "."
end

function Profiles.Load(name)
    local store = Store()
    local look = store and store[name]
    if type(look) ~= "table" then return false, "Choose a saved profile first." end
    Apply(look, true, true)
    return true, (draft and "Previewing " or "Loaded ") .. name .. "."
end

function Profiles.Delete(name)
    local store = Store()
    if not store or not store[name] then return false, "Choose a saved profile first." end
    store[name] = nil
    return true, "Deleted " .. name .. "."
end

-- Pure Lua 5.1 32-bit FNV-1a checksum (exact within IEEE-754 53-bit mantissa; no bit32/bit dependency).
local function ByteXor(a, b)
    local res, mult = 0, 1
    for _ = 1, 8 do
        local ab = a % 2
        local bb = b % 2
        if ab ~= bb then res = res + mult end
        a = (a - ab) * 0.5
        b = (b - bb) * 0.5
        mult = mult * 2
    end
    return res
end

local function Fnv1a32(str)
    local h = 2166136261 -- 0x811c9dc5
    for i = 1, #str do
        local lo = h % 256
        h = (h - lo) + ByteXor(lo, str:byte(i))
        -- 16777619 == 2^24 + 403; max intermediate sum < 2^41 << 2^53.
        h = (h * 403 + (h % 256) * 16777216) % 4294967296
    end
    return h
end

local function FormatFnv1a32(str)
    local h = Fnv1a32(str)
    return ("%04x%04x"):format(math.floor(h / 65536), h % 65536)
end

local function EscapeValue(str)
    return (str:gsub("[;=%%|%c]", function(c)
        return ("%%%02X"):format(c:byte())
    end))
end

local function UnescapeValue(str)
    return (str:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

local function FormatExportNumber(val)
    if val == math.floor(val) then
        return ("%.0f"):format(val)
    end
    return ("%.4g"):format(val)
end

local function ProfileOptions()
    local map, keys = {}, {}
    for _, group in ipairs(ns.TrashedSettings.groups) do
        for _, option in ipairs(group.controls) do
            if (group.visual or option.profile) and not map[option.key] then
                map[option.key] = option
                keys[#keys + 1] = option.key
            end
        end
    end
    table.sort(keys)
    return map, keys
end

function Profiles.Export()
    local cur = Profiles.Current()
    local map, keys = ProfileOptions()
    local parts = {}
    for i = 1, #keys do
        local k = keys[i]
        local option = map[k]
        local val = ns.Normalize(option, cur[k])
        local enc
        if option.kind == "check" then
            enc = val and "1" or "0"
        elseif option.kind == "color" then
            enc = ("%.4g,%.4g,%.4g"):format(val[1], val[2], val[3])
        elseif option.kind == "text" then
            enc = EscapeValue(val)
        else
            enc = FormatExportNumber(val)
        end
        parts[i] = k .. "=" .. enc
    end
    local payload = table.concat(parts, ";")
    return ("TRASHED1:%s:%s"):format(FormatFnv1a32(payload), payload)
end

function Profiles.Import(raw)
    if type(raw) ~= "string" then
        return false, "Paste a TRASHED1 profile string first."
    end
    if #raw > 16384 then
        return false, "Profile string is too large."
    end
    local trimmed = raw:match("^%s*(.-)%s*$")
    local hex, payload = trimmed:match("^TRASHED1:(%x+):(.*)$")
    if not hex or #hex ~= 8 then
        return false, "Invalid profile string (expected TRASHED1 format)."
    end
    local expected = FormatFnv1a32(payload)
    if hex:lower() ~= expected then
        return false, "Profile string checksum mismatch."
    end
    local map, keys = ProfileOptions()
    local parsed = {}
    local recognized = 0
    if payload ~= "" then
        for entry in (payload .. ";"):gmatch("([^;]*);") do
            if entry ~= "" then
                local k, v = entry:match("^([^=]+)=(.*)$")
                if not k then
                    return false, "Malformed entry in profile string."
                end
                local option = map[k]
                if option then
                    local decoded
                    if option.kind == "check" then
                        if v == "1" or v == "true" then
                            decoded = true
                        elseif v == "0" or v == "false" then
                            decoded = false
                        else
                            return false, "Invalid toggle value for " .. k .. "."
                        end
                    elseif option.kind == "color" then
                        local r, g, b = v:match("^([^,]+),([^,]+),([^,]+)$")
                        r, g, b = tonumber(r), tonumber(g), tonumber(b)
                        if not (r and g and b and r == r and g == g and b == b) then
                            return false, "Invalid color value for " .. k .. "."
                        end
                        decoded = {r, g, b}
                    elseif option.kind == "text" then
                        decoded = UnescapeValue(v):gsub("[|%c]", "")
                    else
                        local n = tonumber(v)
                        if not n or n ~= n then
                            return false, "Invalid numeric value for " .. k .. "."
                        end
                        decoded = n
                    end
                    parsed[k] = ns.Normalize(option, decoded)
                    recognized = recognized + 1
                end
            end
        end
    end
    if recognized == 0 then
        return false, "No recognized visual settings found in profile string."
    end
    local cur = Profiles.Current()
    local merged = {}
    for i = 1, #keys do
        local k = keys[i]
        if parsed[k] ~= nil then
            merged[k] = parsed[k]
        else
            merged[k] = cur[k]
        end
    end
    Apply(merged, true)
    return true, (draft and "Previewing " or "Imported ") .. "profile (" .. recognized .. " settings)."
end
