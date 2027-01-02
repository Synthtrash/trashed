local _, ns = ...
if not ns.active then return end

local EH, Log, Meter = ns.Ebonhold, ns.AutoCombatLog, ns.Trashed

function ns.RequestEbonhold()
    local cfg = ns.db.ebonholdCfg
    Log.SetConfig(cfg, cfg.meterEnabled)
    Meter.Apply(cfg, true)
    if Meter.enabled then
        if not EH.IsEnabled() then
            EH.RegisterTrialsListener("trashed", Log.OnTrialEvent)
            EH.SetEnabled(true)
            EH.Subscribe("trashed", {"zone"}, Log.Sync)
        end
        Log.Sync(EH.GetSnapshot())
    else
        EH.Unsubscribe("trashed")
        EH.UnregisterTrialsListener("trashed")
        Log.OnDisable()
        EH.SetEnabled(false)
    end
    ns.RefreshTrashedOptions()
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        if type(TrashedDB) ~= "table" then TrashedDB = {} end
        if type(TrashedCombatDB) ~= "table" then TrashedCombatDB = {} end
        ns.db = TrashedDB
        ns.db.ebonhold, ns.db.pixelSnap = true, true
        if type(ns.db.ebonholdCfg) ~= "table" then ns.db.ebonholdCfg = {} end
        if ns.TrashedSettings and ns.TrashedSettings.MigrateDefaults then
            ns.TrashedSettings.MigrateDefaults(ns.db.ebonholdCfg)
        end
        ns.FillSettings(ns.db.ebonholdCfg, ns.TrashedSettings.groups)
        ns.RequestEbonhold()
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("UI_SCALE_CHANGED")
    else
        ns.RefreshResolution()
        Meter.Apply(ns.db.ebonholdCfg, true)
        ns.RefreshTrashedOptions()
    end
end)
