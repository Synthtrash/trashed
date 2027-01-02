local _, ns = ...
if not ns.active then return end

local Range, Check, Choice, Color, TextOpt = ns.Range, ns.Check, ns.Choice, ns.Color, ns.Text
local function Metric(key, label, description)
    local option = Check(key, label, true)
    option.description = description
    return option
end

local menu = {
    Metric("meterShowDamage", "Damage", "Damage and DPS by player, pet and ability."),
    Metric("meterShowTaken", "Taken", "Damage you took, by attacker and ability."),
    Metric("meterShowHealing", "Healing", "Healing and HPS by player and spell."),
    Metric("meterShowReceived", "Healed me", "Who healed you and which spells they used."),
    Metric("meterShowBuffs", "Buffs", "How long each of your buffs was active."),
    Metric("meterShowTargets", "Targets", "Boss or add damage by player and ability."),
    Metric("meterShowSurvival", "Survival", "Damage prevented, self-healing and biggest hits."),
    Metric("meterShowUtility", "Utility", "Interrupts, dispels and spell steals by player."),
    Metric("meterShowProcs", "Procs", "Damage and proc counts for Echoes and affixes."),
    Metric("meterShowType", "Damage type", "Your damage by school or ability origin."),
    Metric("meterShowAbsorbs", "Absorbs", "Damage prevented by shields and absorbs."),
    Metric("meterShowOverheal", "Overhealing", "Overhealing done by player and spell."),
    Metric("meterShowDebuffs", "Debuffs", "Debuff uptime on enemies during combat."),
    Metric("meterShowCooldowns", "Cooldowns", "Defensive and raid cooldowns used."),
    Metric("meterShowAvoidable", "Enemy spells", "Enemy abilities and which players got hit."),
    Metric("meterShowThreat", "Threat", "Live threat against your current target."),
    Metric("meterShowResources", "Resources", "Mana, Rage, Energy, Runic Power and Focus gained by player and spell."),
}
local meterViews = {}
for i, option in ipairs(menu) do meterViews[i], option.value = option.label, i end
local soloFilters = {"All", "Echo", "Affix", "Native", "Other"}
local meterColumns = {"Automatic", "Total + rate", "Total + share", "Rate + share", "Total only", "Rate only", "Share only"}
local meterWidth = Range("meterWidth", "Meter width", 324, 180, 600)
local meterRows = Range("meterRows", "Meter rows", 6, 1, 20)

local defaultViews = {unpack(meterViews)}
defaultViews[#defaultViews + 1] = "Death logs"
local deaths = {label = "Death logs", value = #defaultViews}

local function ParseOrder(raw, count)
    local out, seen = {}, {}
    if type(raw) == "string" then
        for tok in raw:gmatch("%d+") do
            local n = tonumber(tok)
            if n and n >= 1 and n <= count and not seen[n] then
                seen[n] = true
                out[#out + 1] = n
            end
        end
    end
    for i = 1, count do
        if not seen[i] then out[#out + 1] = i end
    end
    return out
end

local function FormatOrder(list)
    local parts = {}
    for i = 1, #list do parts[i] = tostring(list[i]) end
    return table.concat(parts, ",")
end

local function MetricOrder(cfg)
    return ParseOrder(cfg and cfg.meterMetricOrder, #menu)
end

local function FooterOrder(cfg)
    return ParseOrder(cfg and cfg.meterFooterOrder, 4)
end

local function MenuItems(cfg, includeDeaths)
    local items = {}
    for _, idx in ipairs(MetricOrder(cfg)) do
        local option = menu[idx]
        if option and cfg[option.key] then items[#items + 1] = option end
    end
    if #items == 0 then items[1] = menu[1] end
    if includeDeaths then table.insert(items, math.min(5, #items + 1), deaths) end
    return items
end

-- Keep the saved default intact when switching to a profile that hides it.
local function DefaultView(cfg)
    local index = cfg.meterDefaultView
    if index == deaths.value or (menu[index] and cfg[menu[index].key]) then return index end
    for _, idx in ipairs(MetricOrder(cfg)) do
        local option = menu[idx]
        if option and cfg[option.key] then return idx end
    end
    return 1
end

local function Hidden(option)
    option.hidden = true
    return option
end

local function ProfileOpt(option)
    option.profile = true
    return option
end

local hitDetails = Check("meterTimelineDetails", "Record boss and dummy hits", true)
hitDetails.tooltip = "Keep the latest 4,096 boss and training dummy events per run, including procs and active effects."

local function MigrateDefaults(cfg)
    -- Appending Resources at menu[17] shifts "Death logs" from 17 to 18.
    -- Preserve existing users who chose "Death logs" as their default view.
    if type(cfg) == "table" and cfg.meterShowResources == nil and cfg.meterDefaultView == 17 then
        cfg.meterDefaultView = 18
    end
end

local secondViews = {"Damage", "Healing", "Taken", "Deaths", "Utility", "Procs", "Absorbs", "Overhealing", "Debuffs", "Cooldowns", "Enemy spells", "Threat", "Resources"}
local strataLevels = {"LOW", "MEDIUM", "HIGH", "DIALOG"}

local groups = {
    {label = "Recording", controls = {
        Check("meterEnabled", "Enable meter", true),
        Check("meterVisible", "Show Trashed (/trashed)", true),
        Check("meterWorld", "Record outdoor combat without a log file", true),
        Choice("meterDefaultView", "Default view", 1, defaultViews),
        Check("meterLocked", "Lock position and size", false),
        Check("meterClickThrough", "Click-through", false),
        hitDetails,
        Check("meterActiveTime", "Use active time for DPS", true),
        Range("meterTop", "Top abilities on hover (0 = off)", 5, 0, 10),
        Check("meterSecondWindow", "Show second meter window", false),
        Choice("meterSecondView", "Second window view", 2, secondViews),
        Check("meterSyncSegments", "Sync Window 2 segment with Window 1", true),
        Choice("meterAutoHide", "Auto-hide window", 1, {"Never", "Out of combat", "When solo", "Outside instances", "In combat"}),
        Range("meterAutoHideAlpha", "Hidden opacity (%)", 0, 0, 80, 5),
        Range("meterReportLines", "Chat report lines", 5, 1, 25),
        Hidden(TextOpt("meterReportWhisper", "Last whisper target", "")),
        Check("meterSolo", "Show my damage abilities when solo", false),
        Choice("meterSoloFilter", "Solo ability filter", 1, soloFilters),
        Check("meterRaw", "Include overkill & overheal", false),
        Check("meterSplitPets", "Split pets from owner", false),
        Range("meterX", "Meter X", 398, -2560, 2560),
        Range("meterY", "Meter Y", -190, -900, 900),
        Hidden(Range("meter2X", "Second meter X", 398, -1200, 1200)),
        Hidden(Range("meter2Y", "Second meter Y", -380, -900, 900)),
        Hidden(Range("meter2W", "Second meter width", 324, 180, 600)),
        Hidden(Range("meter2Rows", "Second meter rows", 5, 1, 20)),
        Hidden(Check("meter2Locked", "Lock second meter window", false)),
        Hidden(Check("meter2ClickThrough", "Click-through second meter window", false)),
        Hidden(Check("meter2Custom", "Window 2 custom position/size", false)),
        Hidden(TextOpt("meter2Dock", "Window 2 dock offset", "")),
        Hidden(ProfileOpt(Range("timelineOpacity", "Timeline glass opacity", 90, 55, 95))),
        Hidden(ProfileOpt(Range("timelineChartMode", "Timeline chart mode", 1, 1, 2))),
        Hidden(ProfileOpt(Range("timelineBottomMode", "Timeline bottom mode", 1, 1, 2))),
        Hidden(ProfileOpt(Range("timelineCurveStyle", "Timeline curve style", 1, 1, 3))),
        Hidden(ProfileOpt(Range("timelineGranularity", "Timeline granularity", 1, 1, 4))),
        Hidden(ProfileOpt(Check("timelineAutoFreeze", "Auto-freeze timeline on hover", false))),
        Hidden(ProfileOpt(Check("timelineAbbreviate", "Abbreviate timeline amounts", true))),
        Hidden(ProfileOpt(Check("timelineGridlines", "Show timeline gridlines", true))),
        Hidden(ProfileOpt(Check("timelineLaneUptime", "Show uptime lane", true))),
        Hidden(ProfileOpt(Check("timelineLaneBurst", "Show burst lane", true))),
        Hidden(ProfileOpt(Check("timelineLaneNearDeath", "Show near-death lane", true))),
        Hidden(ProfileOpt(Check("timelineLaneDeath", "Show death lane", true))),
        Hidden(ProfileOpt(Check("timelineLaneCDs", "Show major CDs lane", true))),
        Hidden(ProfileOpt(TextOpt("timelineCols", "Timeline report columns", "2,3,4,5,6,7,8"))),
    }},
    {label = "Layout", visual = true, controls = {
        meterWidth, meterRows,
        Range("meterRowHeight", "Meter row height", 21, 16, 36),
        Range("meterRowGap", "Gap between rows", 0, 0, 6),
        Choice("meterStrata", "Window strata", 2, {"Low", "Medium", "High", "Dialog"}),
        Range("meterScale", "Window scale (%)", 100, 70, 150, 5),
        Choice("meterColumns", "Player and ability columns", 1, meterColumns),
        Check("meterHeader", "Show meter header", true),
        Choice("meterHeaderStyle", "Header controls", 1, {"Icons", "Text (auto-slim)"}),
        Check("meterSyncDockSize", "Resize docked windows together", true),
        Check("meterHeadings", "Show section headings", true),
        Check("meterContext", "Show context information", true),
        Check("meterRanks", "Show row numbers", false),
        Check("meterIcons", "Show ability icons", true),
        Check("meterSmooth", "Smooth live bar changes", true),
        Check("meterCompact", "Bars only during combat", false),
    }},
    {label = "Appearance", visual = true, controls = {
        Choice("meterTheme", "Color theme", 1, {"Follow UI", "Graphite", "Atlas", "Mocha", "Hearth", "Orbit", "Neo Grid", "Custom"}),
        Color("meterAccent", "Accent", 0.737, 0.647, 0.929),
        Color("meterBackground", "Background", 0.090, 0.094, 0.110),
        Color("meterText", "Text", 0.94, 0.95, 0.98),
        Choice("meterFont", "Font", 1, {"Follow UI", "Friz Quadrata", "Arial Narrow", "Morpheus", "Skurri"}),
        Choice("meterOutline", "Text outline", 1, {"Follow UI", "None", "Outline", "Thick outline"}),
        Choice("meterBarStyle", "Bar style", 1, {"Flat", "Blizzard", "Striped", "Smooth", "Glass", "Minimal"}),
        Hidden(TextOpt("meterBarTextureLSM", "Custom LSM bar texture", "")),
        Choice("meterNumberFormat", "Number format", 1, {"Short (1.23M)", "Compact (1.2M)", "Full (1,234,567)", "Exact (1234567)"}),
        Range("meterFontSize", "Meter text size", 12, 10, 16),
        Range("meterOpacity", "Meter background opacity (%)", 91, 0, 100),
        Range("meterBarOpacity", "Bar opacity (%)", 100, 0, 100),
        Check("meterBorder", "Show meter border", true),
        Check("meterClassColors", "Class-coloured bars", true),
        Check("meterSchoolColors", "School-coloured bars", true),
        Check("meterGlassStyle", "Smoked floating glass chrome", true),
    }},
    {label = "Personal summary", visual = true, controls = {
        Check("meterFooter", "Show bottom summary", true),
        Check("meterFooterTotal", "Your total", true),
        Check("meterFooterRate", "Your rate", true),
        Check("meterFooterShare", "Group share", false),
        Check("meterFooterTime", "Combat time", true),
        Hidden(TextOpt("meterFooterOrder", "Summary order", "1,2,3,4")),
    }},
    {label = "Metric menu", visual = true, controls = (function()
        local list = {}
        for i = 1, #menu do list[i] = menu[i] end
        list[#list + 1] = Hidden(TextOpt("meterMetricOrder", "Metric menu order", "1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17"))
        return list
    end)()},
}

ns.TrashedSettings = {
    meterViews = meterViews,
    secondViews = secondViews,
    strataLevels = strataLevels,
    menu = menu,
    MenuItems = MenuItems,
    MetricOrder = MetricOrder,
    FooterOrder = FooterOrder,
    FormatOrder = FormatOrder,
    DefaultView = DefaultView,
    MigrateDefaults = MigrateDefaults,
    soloFilters = soloFilters,
    meterWidth = meterWidth,
    meterRows = meterRows,
    groups = groups,
}
