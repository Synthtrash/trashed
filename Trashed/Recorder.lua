-- Combat session recorder. Loaded after host services and Trashed.
local addonName, ns = ...
if not ns or not ns.active then return end
local EH = ns.Ebonhold

-- Isolated lexical scope (keeps top-level locals well below Lua 5.1's 200 limit).
local AutoCombatLog = {}
ns.AutoCombatLog = AutoCombatLog
local config, active, lastSnap = nil, false, nil

;(function()
    local MAX_LOG_SESSIONS = 50
    local SAVE_BUDGET = 6 * 1024 * 1024
    local MAX_TARGET_ENTRIES = 40
    local MAX_TARGET_CHANGES = 120
    local MAX_STAT_CHANGES = 200
    local MAX_BURST_WINDOWS = 60
    local MAX_AURA_EVENTS = 160
    local MAX_CAP_WINDOWS = 40
    local MAX_CD_SAMPLES = 25
    local MAX_IMBUE_EVENTS = 40
    local MAX_WOLVES = 80
    local MAX_PROC_WINDOWS = 80
    local MAX_LASH_CHAINS = 300
    local MAX_STORMFANG_EVENTS = 80
    local STAT_THROTTLE_SEC = 0.25
    local LOG_FLUSH_GRACE_SEC = 1.5
    local BUILD_HYDRATE_DELAYS = { 2.0, 5.0, 10.0 }
    local NEAR_DEATH_PCT = 25
    local NEAR_DEATH_RESET_PCT = 40
    local WOLF_DEFAULT_DURATION = 45
    local WOLF_SERVER_CAP = 6
    local WOLF_INACTIVE_SEC = 5.0
    local WOLF_FINALIZE_SILENT_SEC = 4.0
    local LASH_MAGMA_WINDOW_MS = 25
    local WF_LASH_WINDOW_MS = 25
    local WF_BURST_CLUSTER_MS = 50
    local MW_STORMCHARGE_WINDOW_MS = 25

    local TRIAL_PHASE_NONE = 0
    local TRIAL_PHASE_ENTERING = 1
    local TRIAL_PHASE_PREP = 2
    local TRIAL_PHASE_RUNNING = 3
    local TRIAL_PHASE_RESULT = 4
    local TRIAL_NAMES = {
        [1] = "Trial of the Champion",
        [3] = "Trial of the Crusader",
    }
    local TRIAL_REASONS = {
        [0] = "time",
        [1] = "death",
        [2] = "abandon",
    }

    local SHAMAN_TRACKED_CDS = {
        "Flame Shock", "Stormstrike", "Lava Lash", "Earth Shock",
        "Feral Spirit", "Shamanistic Rage", "Fire Elemental Totem",
        "Heroism", "Bloodlust",
    }
    local SHAMAN_TRACKED_CD_SET = {}
    for _, nm in ipairs(SHAMAN_TRACKED_CDS) do SHAMAN_TRACKED_CD_SET[nm:lower()] = nm end

    local KNOWN_IMBUES = {
        { pat = "windfury", canon = "Windfury Weapon" },
        { pat = "flametongue", canon = "Flametongue Weapon" },
        { pat = "frostbrand", canon = "Frostbrand Weapon" },
        { pat = "earthliving", canon = "Earthliving Weapon" },
        { pat = "rockbiter", canon = "Rockbiter Weapon" },
        { pat = "deadly poison", canon = "Deadly Poison" },
        { pat = "instant poison", canon = "Instant Poison" },
        { pat = "wound poison", canon = "Wound Poison" },
        { pat = "crippling poison", canon = "Crippling Poison" },
        { pat = "mind%-numbing poison", canon = "Mind-numbing Poison" },
        { pat = "anesthetic poison", canon = "Anesthetic Poison" },
        { pat = "sharpening stone", canon = "Sharpening Stone" },
        { pat = "weightstone", canon = "Weightstone" },
        { pat = "wizard oil", canon = "Wizard Oil" },
        { pat = "mana oil", canon = "Mana Oil" },
    }

    local BURST_SPELL_IDS = {
        [32182] = "Heroism",
        [2825]  = "Bloodlust",
        [30823] = "Shamanistic Rage",
        [51533] = "Feral Spirit",
        [16166] = "Elemental Mastery",
        [64701] = "Elemental Mastery",
        [26297] = "Berserking",
        [20572] = "Blood Fury",
        [33697] = "Blood Fury",
        [33702] = "Blood Fury",
        [54758] = "Hyperspeed Acceleration",
        [12472] = "Icy Veins",
        [12042] = "Arcane Power",
        [11129] = "Combustion",
        [28682] = "Combustion",
        [31884] = "Avenging Wrath",
        [13750] = "Adrenaline Rush",
        [51713] = "Shadow Dance",
        [12292] = "Death Wish",
        [1719]  = "Recklessness",
        [47241] = "Metamorphosis",
        [59672] = "Metamorphosis",
        [50334] = "Berserk",
        [48505] = "Starfall",
        [53199] = "Starfall",
        [53200] = "Starfall",
        [53201] = "Starfall",
        [3045]  = "Rapid Fire",
        [19574] = "Bestial Wrath",
        [10060] = "Power Infusion",
        [49016] = "Hysteria",
        [51271] = "Unbreakable Armor",
        [1061908] = "Echoed Fury",
    }
    local BURST_NAMES = {
        ["heroism"] = true, ["bloodlust"] = true, ["shamanistic rage"] = true,
        ["berserking"] = true, ["blood fury"] = true, ["hyperspeed acceleration"] = true,
        ["elemental mastery"] = true, ["icy veins"] = true, ["arcane power"] = true,
        ["combustion"] = true, ["avenging wrath"] = true, ["adrenaline rush"] = true,
        ["shadow dance"] = true, ["death wish"] = true, ["recklessness"] = true,
        ["metamorphosis"] = true, ["berserk"] = true, ["starfall"] = true,
        ["rapid fire"] = true, ["bestial wrath"] = true, ["power infusion"] = true,
        ["hysteria"] = true, ["unbreakable armor"] = true, ["echoed fury"] = true,
    }

    function AutoCombatLog.SetConfig(settings, isEnabled)
        config, active = settings, isEnabled == true
    end

    local autoLogOwned = false
    local autoLogLastZone = nil
    local activeLogSession = nil
    local lastFinalizedTrialSession = nil
    local previousPersistentBuild = nil
    local previousBuildSessionId = nil
    local pendingNotes = {}
    local sessionCounter = 0
    local scanTip = nil
    local logEventFrame = nil
    local runtime = nil
    local history, historyKey, oversizedId = {}
    local trialExitGuardZone = nil
    local trialExitGuardUntil = 0
    local deferredLogStopAt = nil
    local deferredLogStopReason = nil
    local HydrateIncompleteBuild, BuildNeedsHydration, RequestMissingEbonholdBuildData -- forward decls

    local function HasFlag(flags, mask)
        if type(flags) ~= "number" then return false end
        if bit and bit.band then return bit.band(flags, mask) ~= 0 end
        return math.floor((flags % (mask * 2)) / mask) >= 1
    end

    local function Round2(v)
        if type(v) ~= "number" then return nil end
        return math.floor(v * 100 + 0.5) / 100
    end

    local function Round3(v)
        if type(v) ~= "number" then return nil end
        return math.floor(v * 1000 + 0.5) / 1000
    end

    local function UnwrapInt32(v)
        local n = tonumber(v)
        if n and n < 0 then return n + 4294967296 end
        return n
    end

    local function LogNowEpoch()
        if type(time) == "function" then return time() end
        return math.floor(GetTime and GetTime() or 0)
    end

    local function LogNowClock()
        return (type(GetTime) == "function" and GetTime()) or LogNowEpoch()
    end

    local cleuCache = { lower = {}, lowerN = 0, stampSec = -1, stampStr = "", snapAt = -1, snap = nil }
    local cleuExtra = {}
    function cleuCache.UnwrapAux(v, isResisted)
        local n = tonumber(v)
        if not n then return nil end
        if n == -1 then return 0 end
        if isResisted then
            if n <= -1000000 then return n + 4294967296 end
            return n
        end
        if n < 0 then return n + 4294967296 end
        return n
    end
    function cleuCache.Lower(s)
        if type(s) ~= "string" then return "" end
        local v = cleuCache.lower[s]
        if v then return v end
        if cleuCache.lowerN >= 500 then cleuCache.lower, cleuCache.lowerN = {}, 0 end
        v = s:lower()
        cleuCache.lower[s] = v
        cleuCache.lowerN = cleuCache.lowerN + 1
        return v
    end

    local function FormatCombatLogStamp(epoch)
        if epoch == cleuCache.stampSec then return cleuCache.stampStr end
        if type(date) ~= "function" then return tostring(epoch or 0) end
        local ok, s = pcall(date, "%m/%d %H:%M:%S", epoch)
        if ok and type(s) == "string" then
            s = (s:gsub("^0", ""):gsub("/0", "/"))
            cleuCache.stampSec, cleuCache.stampStr = epoch, s
            return s
        end
        return tostring(epoch or 0)
    end

    local function FormatIsoUtc(epoch)
        if type(date) ~= "function" then return tostring(epoch or 0) end
        local ok, s = pcall(date, "!%Y-%m-%dT%H:%M:%SZ", epoch)
        return (ok and type(s) == "string") and s or tostring(epoch or 0)
    end

    local function AddCoverageFlag(cov, bucket, flag)
        if not cov or not flag then return end
        cov[bucket] = cov[bucket] or {}
        for _, ex in ipairs(cov[bucket]) do
            if ex == flag then return end
        end
        cov[bucket][#cov[bucket] + 1] = flag
    end

    local function RemoveCoverageFlag(cov, bucket, flag)
        if not cov or type(cov[bucket]) ~= "table" or not flag then return end
        local list = cov[bucket]
        for i = #list, 1, -1 do
            if list[i] == flag then table.remove(list, i) end
        end
    end

    local function MarkIncomplete(rec, reason)
        if not rec or not reason then return end
        rec.incomplete = true
        rec.incompleteReasons = rec.incompleteReasons or {}
        for _, ex in ipairs(rec.incompleteReasons) do
            if ex == reason then return end
        end
        rec.incompleteReasons[#rec.incompleteReasons + 1] = reason
    end

    -- Keep the live list out of both SavedVariables files. Only publish a bounded
    -- list after the last pull has closed, even when the overlay is disabled.
    local function LoadHistory()
        if historyKey or not ns.db then return end
        historyKey = ns.GetCharIdentity()
        if not historyKey then return end
        local combatDB
        if ns.standalone then
            combatDB = TrashedCombatDB
        elseif addonName == "TrashHub" then
            combatDB = TrashHubCombatDB
        else
            combatDB = (type(TrashUICombatDB) == "table" and TrashUICombatDB[historyKey] ~= nil) and TrashUICombatDB or TrashHubCombatDB
        end
        local st = type(combatDB) == "table" and combatDB[historyKey]
            or ns.GetCharStore("combatLogSessions")
        if type(st) ~= "table" or type(st.sessions) ~= "table" then return end
        sessionCounter = math.max(sessionCounter, st.lastId or 0)
        oversizedId = st.oversizedId
        local builds = type(st.builds) == "table" and st.builds or nil
        for _, s in ipairs(st.sessions) do
            if type(s) == "table" then
                if type(s.build) ~= "table" and s.buildId and builds and type(builds[s.buildId]) == "table" then
                    s.build = builds[s.buildId]
                end
                history[#history + 1] = s
                if type(s.id) == "number" then sessionCounter = math.max(sessionCounter, s.id) end
                if s.finalized == false then
                    s.finalized = true
                    MarkIncomplete(s, "disconnect_or_crash")
                end
                if type(s.build) == "table" then
                    previousPersistentBuild, previousBuildSessionId = s.build, s.id
                end
            end
        end
    end

    local function RememberSession(rec)
        history[#history + 1] = rec
        while #history > MAX_LOG_SESSIONS do
            local last = ns.Trashed.LatestRun(history)
            table.remove(history, last == history[1] and 2 or 1)
        end
    end

    -- WoW serializes shared values at every occurrence. Allow for quoted byte
    -- escapes, numeric keys/array comments, indentation and closing lines.
    local function Remaining(t, bytes, depth)
        if depth > 48 then return -1 end
        for k, v in pairs(t) do
            bytes = bytes - depth - 14 - (type(k) == "string" and 4 * #k or 32)
            if type(v) == "table" then
                bytes = Remaining(v, bytes - depth - 6, depth + 1)
            elseif type(v) == "string" then
                bytes = bytes - 4 * #v
            else
                bytes = bytes - 26
            end
            if bytes < 0 then return -1 end
        end
        return bytes
    end

    local function EmptyWorld(rec)
        if rec.kind ~= "open_world" or (rec.notes and rec.notes[1]) then return false end
        local m, farm = rec.meter, rec.farming
        local delta = farm and farm.delta
        return not (m and (m.count > 0 or m.taken))
            and not (rec.damageTotals and rec.damageTotals.total > 0)
            and not (farm and farm.pullCount > 0)
            and not (delta and ((delta.ashes or 0) ~= 0 or (delta.shards or 0) ~= 0 or (delta.gaze or 0) ~= 0))
    end

    local BUILD_SKIP_KEYS = {
        capturedAtEpoch = true,
        capturedAtIso = true,
        capturedAtLog = true,
        stats = true,
        expirationMs = true,
    }

    local function HashBuildValue(v, h, depth)
        if depth > 12 then return h end
        local tv = type(v)
        if tv == "table" then
            local keys = {}
            for k in pairs(v) do
                if not (depth == 0 and BUILD_SKIP_KEYS[k]) and k ~= "expirationMs" then
                    keys[#keys + 1] = k
                end
            end
            table.sort(keys, function(a, b)
                local ta, tb = type(a), type(b)
                if ta ~= tb then return ta < tb end
                return a < b
            end)
            h = ((h * 403 + (h % 256) * 16777216) + 91) % 4294967296
            for i = 1, #keys do
                local k = keys[i]
                h = HashBuildValue(k, h, depth + 1)
                h = HashBuildValue(v[k], h, depth + 1)
            end
            h = ((h * 403 + (h % 256) * 16777216) + 93) % 4294967296
            return h
        end
        local s = tv == "string" and v or tostring(v)
        h = ((h * 403 + (h % 256) * 16777216) + #s) % 4294967296
        for i = 1, #s do
            h = ((h * 403 + (h % 256) * 16777216) + s:byte(i)) % 4294967296
        end
        return h
    end

    local function BuildDigest(b)
        if type(b) ~= "table" then return nil end
        local h = HashBuildValue(b, 2166136261, 0)
        return string.format("b%04x%04x", math.floor(h / 65536), h % 65536)
    end

    local function CloneShallow(src)
        local out = {}
        for k, v in pairs(src) do out[k] = v end
        return out
    end

    local function TrimBulkyShaman(rec)
        local sh = rec and rec.shaman
        if type(sh) ~= "table" then return false end
        local trimmed = false
        if sh.lashChains and #sh.lashChains > 0 then
            sh.lashChains = {}
            trimmed = true
        end
        if sh.auraEvents and #sh.auraEvents > 0 then
            sh.auraEvents = {}
            trimmed = true
        end
        if sh.stormfang and sh.stormfang.events and #sh.stormfang.events > 0 then
            sh.stormfang.events = {}
            trimmed = true
        end
        return trimmed
    end

    local function SaveHistory()
        LoadHistory()
        if not historyKey then return end
        local bytes = SAVE_BUDGET - 1024
        local newest = history[#history]
        local last = ns.Trashed.LatestRun(history) or newest

        -- Deduplicate build snapshots into builds[digest] while keeping newest.build inline.
        local digests = {}
        local digestCounts = {}
        for i = 1, #history do
            local rec = history[i]
            if type(rec.build) == "table" then
                local d = BuildDigest(rec.build)
                digests[rec] = d
                digestCounts[d] = (digestCounts[d] or 0) + 1
            end
        end
        local builds = {}
        local savedByRec = {}
        for i = 1, #history do
            local rec = history[i]
            local d = digests[rec]
            if d and rec ~= newest and (digestCounts[d] or 0) >= 2 then
                if not builds[d] then builds[d] = rec.build end
                local copyRec = CloneShallow(rec)
                copyRec.build = nil
                copyRec.buildId = d
                savedByRec[rec] = copyRec
            else
                savedByRec[rec] = rec
            end
        end

        local countedBuilds = {}
        local function Recount(srec, bid)
            local l = Remaining(srec, bytes - 64, 4)
            if l >= 0 and bid and not countedBuilds[bid] and builds[bid] then
                l = Remaining(builds[bid], l - 32, 3)
            end
            return l
        end
        local function StripTimelineSpellMaps(tl)
            if type(tl) ~= "table" then return nil, false end
            local changed = false
            local out = CloneShallow(tl)
            for idx, bin in ipairs(tl) do
                if type(bin) == "table" then
                    local bcopy
                    for k, v in pairs(bin) do
                        if type(v) == "table" and (v.sp ~= nil or v.spO ~= nil or v.spR ~= nil) then
                            if not bcopy then bcopy = CloneShallow(bin) end
                            local vc = CloneShallow(v)
                            vc.sp, vc.spO, vc.spR = nil, nil, nil
                            bcopy[k] = vc
                            changed = true
                        end
                    end
                    if bcopy then out[idx] = bcopy end
                end
            end
            return out, changed
        end
        local function StripAuxMaps(m)
            local changed = false
            local mc = CloneShallow(m)
            local keys = { "enemyCasts", "cdEvents", "groupBuffs", "enemySpells", "debuffs", "realHp", "buffSpans", "debuffSpans", "resources" }
            for i = 1, #keys do
                local k = keys[i]
                if mc[k] ~= nil then mc[k] = nil; changed = true end
            end
            if type(mc.pulls) == "table" then
                local pc = {}
                local pullChanged = false
                for idx = 1, #mc.pulls do
                    local p = mc.pulls[idx]
                    if type(p) == "table" then
                        local hasAux = false
                        for i = 1, #keys do
                            if p[keys[i]] ~= nil then hasAux = true; break end
                        end
                        if hasAux then
                            local cp = CloneShallow(p)
                            for i = 1, #keys do cp[keys[i]] = nil end
                            pc[idx] = cp
                            pullChanged = true
                        else
                            pc[idx] = p
                        end
                    else
                        pc[idx] = p
                    end
                end
                if pullChanged then mc.pulls = pc; changed = true end
            end
            return mc, changed
        end
        local function Fits(rec)
            local srec = savedByRec[rec]
            if rec ~= newest and rec ~= last and srec.shaman then
                local c = CloneShallow(srec)
                c.shaman = CloneShallow(srec.shaman)
                if srec.shaman.stormfang then c.shaman.stormfang = CloneShallow(srec.shaman.stormfang) end
                if TrimBulkyShaman(c) then srec = c; savedByRec[rec] = c end
            end
            local bid = srec.buildId
            local left = Recount(srec, bid)
            if left < 0 and srec.shaman then
                -- Trim bulky shaman debug arrays BEFORE sacrificing hit traces!
                local c = CloneShallow(srec)
                c.shaman = CloneShallow(srec.shaman)
                if srec.shaman.stormfang then c.shaman.stormfang = CloneShallow(srec.shaman.stormfang) end
                if TrimBulkyShaman(c) then
                    srec = c
                    savedByRec[rec] = c
                    left = Recount(srec, bid)
                end
            end
            if left < 0 and srec.meter and srec.meter.trace then
                -- Keep newest 2,000 trace hits before dropping trace completely.
                local tr = srec.meter.trace
                local tn = #tr
                if tn > 2000 then
                    local trimmedTr = { first = 1, lost = tr.lost, effects = tr.effects, debuffs = tr.debuffs }
                    local first = tr.first or 1
                    local skip = tn - 2000
                    for j = skip, tn - 1 do
                        local ev = tr[(first - 1 + j) % tn + 1]
                        if ev then
                            if not trimmedTr.lost then trimmedTr.lost = ev.pull end
                            trimmedTr[#trimmedTr + 1] = ev
                        end
                    end
                    srec = CloneShallow(srec)
                    srec.meter = CloneShallow(srec.meter)
                    srec.meter.trace = trimmedTr
                    savedByRec[rec] = srec
                    left = Recount(srec, bid)
                end
                if left < 0 then
                    -- Preserve run totals and compact graphs before exact hit evidence.
                    srec = CloneShallow(srec)
                    srec.meter = CloneShallow(srec.meter)
                    srec.meter.trace = nil
                    savedByRec[rec] = srec
                    left = Recount(srec, bid)
                end
            end
            -- Tier A: strip per-spell bin maps (sp, spO, spR) from timeline bins.
            if left < 0 and srec.meter and srec.meter.timeline then
                local strippedTl, changed = StripTimelineSpellMaps(srec.meter.timeline)
                if changed then
                    srec = CloneShallow(srec)
                    srec.meter = CloneShallow(srec.meter)
                    srec.meter.timeline = strippedTl
                    savedByRec[rec] = srec
                    left = Recount(srec, bid)
                end
            end
            -- Tier B: strip verbose auxiliary maps from meter and its pulls.
            if left < 0 and srec.meter then
                local strippedM, changed = StripAuxMaps(srec.meter)
                if changed then
                    srec = CloneShallow(srec)
                    srec.meter = strippedM
                    savedByRec[rec] = srec
                    left = Recount(srec, bid)
                end
            end
            -- Tier C: drop timeline before trimming pulls or wiping meter.
            if left < 0 and srec.meter and srec.meter.timeline then
                srec = CloneShallow(srec)
                srec.meter = CloneShallow(srec.meter)
                srec.meter.timeline = nil
                savedByRec[rec] = srec
                left = Recount(srec, bid)
            end
            if left < 0 and srec.meter and #srec.meter.pulls > 1 and (rec == last or rec == newest) then
                -- A raid with many adds can outgrow the save budget. Keep whole-run
                -- totals and the newest complete pulls before falling back to log-only.
                local pulls = srec.meter.pulls
                srec = CloneShallow(srec)
                srec.meter = CloneShallow(srec.meter)
                srec.meter.pulls = {}
                local space = Remaining(srec, bytes - 64, 4)
                if space >= 0 and bid and not countedBuilds[bid] and builds[bid] then
                    space = Remaining(builds[bid], space - 32, 3)
                end
                if space >= 0 then left = space end
                local first = #pulls + 1
                for j = #pulls, 1, -1 do
                    space = Remaining(pulls[j], space - 64, 7)
                    if space < 0 then break end
                    first, left = j, space
                end
                for j = first, #pulls do srec.meter.pulls[j - first + 1] = pulls[j] end
                savedByRec[rec] = srec
            end
            if left < 0 and (rec == last or rec == newest) then
                oversizedId = rec.id
                if rec.meter then
                    rec.meter = nil -- existing log-only format keeps the build, score and damage totals
                    srec.meter = nil
                    left = Recount(srec, bid)
                end
            end
            if left < 0 then return false end
            if bid and builds[bid] then countedBuilds[bid] = true end
            bytes = left
            return true
        end

        -- Account for deduplicated build dictionary up front (only digests actually kept are emitted below).
        local keepLast = last and Fits(last)
        local kept = {}
        local full = false
        for i = #history, 1, -1 do
            local rec, keep = history[i]
            if rec == last then
                keep = keepLast
            elseif not full and (rec == newest or not EmptyWorld(rec)) then
                keep = Fits(rec)
                full = not keep and rec ~= newest
            end
            if keep then
                kept[rec] = true
            else
                table.remove(history, i)
            end
        end
        local savedSessions = {}
        local usedBuilds = {}
        for i = 1, #history do
            local rec = history[i]
            local srec = savedByRec[rec]
            savedSessions[#savedSessions + 1] = srec
            if srec.buildId and builds[srec.buildId] then
                usedBuilds[srec.buildId] = builds[srec.buildId]
            end
        end
        local combatDB
        if ns.standalone then
            if type(TrashedCombatDB) ~= "table" then TrashedCombatDB = {} end
            combatDB = TrashedCombatDB
        elseif addonName == "TrashHub" then
            if type(TrashHubCombatDB) ~= "table" then TrashHubCombatDB = {} end
            combatDB = TrashHubCombatDB
        else
            if type(TrashUICombatDB) ~= "table" then TrashUICombatDB = {} end
            combatDB = TrashUICombatDB
        end
        local entry = { sessions = savedSessions, lastId = sessionCounter, oversizedId = oversizedId }
        if next(usedBuilds) ~= nil then entry.builds = usedBuilds end
        combatDB[historyKey] = entry
        -- WoW can only write the logged-in character's file. Migrate alts on their own logout.
        local char = ns.db.charProgress and ns.db.charProgress[historyKey]
        if char then char.combatLogSessions = nil end
    end

    local function SafeNum(fn, ...)
        if type(fn) ~= "function" then return nil end
        local ok, v = pcall(fn, ...)
        if ok and type(v) == "number" then return v end
        return nil
    end

    local function EnsureLogScanTip()
        if scanTip then return scanTip end
        if type(CreateFrame) ~= "function" then return nil end
        local ok, tip = pcall(CreateFrame, "GameTooltip", (addonName or "TrashUI") .. "CombatLogScanTip", nil, "GameTooltipTemplate")
        if ok and tip then
            if tip.SetOwner and WorldFrame then pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") end
            scanTip = tip
        end
        return scanTip
    end

    local function MatchKnownImbueText(txt)
        if type(txt) ~= "string" or txt == "" then return nil end
        if ns.Locale and ns.Locale.MatchKnownImbueText then
            return ns.Locale.MatchKnownImbueText(txt)
        end
        local low = txt:lower()
        for _, entry in ipairs(KNOWN_IMBUES) do
            if low:find(entry.pat) then
                return entry.canon, (txt:gsub("%s*%([^)]*%)$", ""):gsub("^%s+", ""):gsub("%s+$", ""))
            end
        end
        return nil
    end

    local function ScanWeaponImbueLabel(slotId)
        local tip = EnsureLogScanTip()
        if not tip or not tip.SetInventoryItem then return nil, nil end
        if tip.SetOwner and WorldFrame then tip:SetOwner(WorldFrame, "ANCHOR_NONE") end
        if tip.ClearLines then tip:ClearLines() end
        local ok = pcall(tip.SetInventoryItem, tip, "player", slotId)
        if not ok then return nil, nil end
        local n = (tip.NumLines and tip:NumLines()) or 0
        local timedFallback, greenFallback = nil, nil
        for i = 2, n do
            local fs = _G[(addonName or "TrashUI") .. "CombatLogScanTipTextLeft" .. i]
            local txt = fs and fs.GetText and fs:GetText()
            if type(txt) == "string" and txt ~= "" then
                -- 1) Explicit match against known Shaman imbues / poisons / stones / oils (works with or without duration!)
                local canon, rawClean = MatchKnownImbueText(txt)
                if canon then
                    return canon, rawClean
                end
                -- 2) Classic WoW 3.3.5a temporary enchant tooltip lines: "Windfury Weapon (58 min)" / "(58 min.)" / "(45 sec)"
                local lbl, durText = txt:match("^(.+)%s+%((%d+%s+[^%d/%)]+)%)$")
                if lbl and lbl ~= "" and durText then
                    local dLow = durText:lower()
                    if not dLow:find("%", 1, true) and not dLow:find("charge", 1, true) then
                        local skip = false
                        if ns.Locale and ns.Locale.IsItemNonImbueLine then
                            skip = ns.Locale.IsItemNonImbueLine(lbl)
                        else
                            skip = lbl:lower():find("^durability") ~= nil
                        end
                        if not skip then
                            timedFallback = timedFallback or lbl
                        end
                    end
                end
                -- 3) Bright-green temporary enchant line without timer (Ebonhold permanent/no-timer imbues)
                if not greenFallback and fs.GetTextColor then
                    local okC, r, g, b = pcall(fs.GetTextColor, fs)
                    if okC and type(r) == "number" and type(g) == "number" and type(b) == "number"
                        and r <= 0.15 and g >= 0.88 and b <= 0.15 then
                        local skip = false
                        if ns.Locale and ns.Locale.IsItemNonImbueLine then
                            skip = ns.Locale.IsItemNonImbueLine(txt)
                        else
                            local low = txt:lower()
                            skip = low:find("^equip:") or low:find("^use:") or low:find("^set:")
                                or low:find("^chance on hit:") or low:find("^%+")
                                or low:find("^socket bonus:") or low:find("^durability")
                        end
                        if not skip then
                            greenFallback = txt
                        end
                    end
                end
            end
        end
        local best = timedFallback or greenFallback
        return best, best
    end

    local function CaptureWeaponImbues(cov)
        if type(GetWeaponEnchantInfo) ~= "function" then
            AddCoverageFlag(cov, "unavailable", "GetWeaponEnchantInfo")
            return { available = false }
        end
        local ok, hasMH, mhExp, mhCharges, hasOH, ohExp, ohCharges = pcall(GetWeaponEnchantInfo)
        if not ok then
            AddCoverageFlag(cov, "unavailable", "GetWeaponEnchantInfo")
            return { available = false }
        end
        local mhActive = (hasMH == 1 or hasMH == true)
        local ohActive = (hasOH == 1 or hasOH == true)
        local mhExpNum = mhActive and (tonumber(mhExp) or 0) or 0
        local ohExpNum = ohActive and (tonumber(ohExp) or 0) or 0
        local mhLabel, mhRaw = nil, nil
        local ohLabel, ohRaw = nil, nil
        if mhActive then mhLabel, mhRaw = ScanWeaponImbueLabel(16) end
        if ohActive then ohLabel, ohRaw = ScanWeaponImbueLabel(17) end
        -- Fallback to last cast imbue memory if tooltip did not expose a label
        if mhActive and not mhLabel and runtime and runtime.sh and runtime.sh.lastCastImbues then
            mhLabel = runtime.sh.lastCastImbues.mainHand
        end
        if ohActive and not ohLabel and runtime and runtime.sh and runtime.sh.lastCastImbues then
            ohLabel = runtime.sh.lastCastImbues.offHand
        end
        if mhActive and not mhLabel then
            AddCoverageFlag(cov, "unverified", "mainHand_imbue_label_unreadable")
        end
        if ohActive and not ohLabel then
            AddCoverageFlag(cov, "unverified", "offHand_imbue_label_unreadable")
        end
        return {
            available = true,
            mainHand = {
                active = mhActive,
                expirationMs = mhExpNum,
                permanentOrNoTimer = mhActive and mhExpNum == 0 or false,
                charges = mhActive and (tonumber(mhCharges) or 0) or 0,
                label = mhLabel,
                rawLabel = mhRaw,
                labelSource = mhRaw and "tooltip" or (mhLabel and "cast_history" or nil),
            },
            offHand = {
                active = ohActive,
                expirationMs = ohExpNum,
                permanentOrNoTimer = ohActive and ohExpNum == 0 or false,
                charges = ohActive and (tonumber(ohCharges) or 0) or 0,
                label = ohLabel,
                rawLabel = ohRaw,
                labelSource = ohRaw and "tooltip" or (ohLabel and "cast_history" or nil),
            },
        }
    end

    local function CaptureWeaponMetrics(cov)
        local out = {}
        if type(UnitAttackSpeed) == "function" then
            local ok, mh, oh = pcall(UnitAttackSpeed, "player")
            if ok then
                out.mainSpeed = Round2(mh)
                out.offSpeed = Round2(oh)
            end
        else
            AddCoverageFlag(cov, "unavailable", "UnitAttackSpeed")
        end
        if type(UnitDamage) == "function" then
            local ok, lo, hi, offLo, offHi, pos, neg, pct = pcall(UnitDamage, "player")
            if ok then
                out.mainMin = Round2(lo)
                out.mainMax = Round2(hi)
                out.offMin = Round2(offLo)
                out.offMax = Round2(offHi)
                out.physBonusPos = Round2(pos)
                out.physBonusNeg = Round2(neg)
                out.damageModPct = Round2(pct)
            end
        else
            AddCoverageFlag(cov, "unavailable", "UnitDamage")
        end
        if type(UnitRangedDamage) == "function" then
            local ok, rSpd, rLo, rHi = pcall(UnitRangedDamage, "player")
            if ok and type(rSpd) == "number" and rSpd > 0 then
                out.rangedSpeed = Round2(rSpd)
                out.rangedMin = Round2(rLo)
                out.rangedMax = Round2(rHi)
            end
        end
        return out
    end

    local function CaptureCurrentBuffs(cov)
        if type(UnitBuff) ~= "function" then
            AddCoverageFlag(cov, "unavailable", "UnitBuff")
            return {}
        end
        local now = LogNowClock()
        local buffs = {}
        for i = 1, 40 do
            local name, _, _, count, _, duration, expires, caster, _, _, spellId = UnitBuff("player", i)
            if not name then break end
            local rem = (type(expires) == "number" and expires > 0) and math.max(0, Round2(expires - now)) or nil
            buffs[#buffs + 1] = {
                name = name,
                spellId = spellId,
                stacks = tonumber(count) or 0,
                duration = tonumber(duration) or 0,
                remainingSec = rem,
                caster = caster,
            }
        end
        return buffs
    end

    local function CaptureTargetInfo()
        if type(UnitExists) ~= "function" or not UnitExists("target") then return nil end
        local guid = type(UnitGUID) == "function" and UnitGUID("target") or nil
        local name = type(UnitName) == "function" and UnitName("target") or nil
        local level = type(UnitLevel) == "function" and UnitLevel("target") or nil
        local creatureType = type(UnitCreatureType) == "function" and UnitCreatureType("target") or nil
        local classification = type(UnitClassification) == "function" and UnitClassification("target") or nil
        local hostile = type(UnitCanAttack) == "function" and (UnitCanAttack("player", "target") and true or false) or nil
        return {
            guid = guid,
            name = name,
            level = level,
            creatureType = creatureType,
            classification = classification,
            hostile = hostile,
        }
    end

    local function ParseItemLinkFields(link)
        if type(link) ~= "string" or link == "" then return nil end
        local itemStr = link:match("item:([%-%d:]+)")
        if not itemStr then return nil end
        local parts = {}
        for tok in (itemStr .. ":"):gmatch("([^:]*):") do
            parts[#parts + 1] = tonumber(tok) or 0
        end
        local gems = {}
        for i = 3, 6 do
            if parts[i] and parts[i] > 0 then gems[#gems + 1] = parts[i] end
        end
        return {
            itemId = parts[1] or 0,
            enchantId = parts[2] or 0,
            gems = gems,
            randomProp = (parts[7] and parts[7] > 0) and parts[7] or nil,
        }
    end

    local function CaptureEquippedGear(cov)
        local gear = {}
        local ilvlSum, ilvlCount = 0, 0
        if not GetInventoryItemLink then
            AddCoverageFlag(cov, "unavailable", "GetInventoryItemLink")
            return gear, 0
        end
        local svc = type(_G.ExtractionService) == "table" and _G.ExtractionService or nil
        local byEnchant = svc and type(svc.affixByEnchant) == "table" and svc.affixByEnchant or nil
        for slot = 1, 19 do
            local link = GetInventoryItemLink("player", slot)
            if type(link) == "string" and link ~= "" then
                local parsed = ParseItemLinkFields(link)
                local name, _, quality, iLvl
                if GetItemInfo then
                    name, _, quality, iLvl = GetItemInfo(link)
                end
                local affixId = (EH and EH.ExtractRandomPropFromLink and EH.ExtractRandomPropFromLink(link))
                    or (parsed and parsed.randomProp) or nil
                local affixRec = (affixId and byEnchant) and byEnchant[affixId] or nil
                local entry = {
                    slot = slot,
                    itemId = parsed and parsed.itemId or tonumber(link:match("item:(%d+)")),
                    name = name or link:match("%[(.-)%]") or ("Item " .. tostring(parsed and parsed.itemId or 0)),
                    quality = quality,
                    iLvl = iLvl,
                    enchantId = parsed and parsed.enchantId or 0,
                    gems = parsed and parsed.gems or {},
                    link = link,
                }
                if affixId then
                    entry.affixId = affixId
                    if affixRec then
                        entry.affixName = affixRec.familyName or affixRec.name
                        entry.affixRank = affixRec.rank
                    end
                end
                gear[#gear + 1] = entry
                if slot ~= 4 and slot ~= 19 and type(iLvl) == "number" and iLvl > 0 then
                    ilvlSum = ilvlSum + iLvl
                    ilvlCount = ilvlCount + 1
                end
            end
        end
        local avgIlvl = ilvlCount > 0 and math.floor((ilvlSum / ilvlCount) * 10 + 0.5) / 10 or 0
        return gear, avgIlvl
    end

    local function CapturePlayerStats(cov)
        local stats = {}
        if type(UnitStat) == "function" then
            local keys = { "strength", "agility", "stamina", "intellect", "spirit" }
            for i, k in ipairs(keys) do
                local ok, base, eff = pcall(UnitStat, "player", i)
                if ok and type(eff or base) == "number" then
                    stats[k] = eff or base
                end
            end
        end
        if type(ns.GetRealHealth) == "function" then
            local _, rMax = ns.GetRealHealth("player")
            if type(rMax) == "number" and rMax > 0 then stats.healthMax = rMax end
        end
        if not stats.healthMax then stats.healthMax = SafeNum(UnitHealthMax, "player") end
        stats.powerMax = SafeNum(UnitManaMax, "player") or SafeNum(UnitPowerMax, "player")
        if type(UnitPowerType) == "function" then
            local ok, pType, pToken = pcall(UnitPowerType, "player")
            if ok then stats.powerType = pToken or pType end
        end
        if type(UnitArmor) == "function" then
            local ok, base, eff = pcall(UnitArmor, "player")
            if ok then stats.armor = eff or base end
        end
        if type(UnitAttackPower) == "function" then
            local ok, base, pos, neg = pcall(UnitAttackPower, "player")
            if ok and type(base) == "number" then
                stats.attackPower = base + (pos or 0) + (neg or 0)
            end
        end
        if type(UnitRangedAttackPower) == "function" then
            local ok, base, pos, neg = pcall(UnitRangedAttackPower, "player")
            if ok and type(base) == "number" then
                stats.rangedAttackPower = base + (pos or 0) + (neg or 0)
            end
        end
        stats.meleeCrit = Round2(SafeNum(GetCritChance))
        stats.rangedCrit = Round2(SafeNum(GetRangedCritChance))
        stats.expertise = SafeNum(GetExpertise)
        if type(GetSpellBonusDamage) == "function" then
            local bestSP, bestSchool = 0, 2
            for school = 2, 7 do
                local sp = SafeNum(GetSpellBonusDamage, school)
                if sp and sp > bestSP then bestSP, bestSchool = sp, school end
            end
            stats.spellPower = bestSP
            stats.spellCrit = Round2(SafeNum(GetSpellCritChance, bestSchool))
        end
        stats.healingPower = SafeNum(GetSpellBonusHealing)
        if type(GetManaRegen) == "function" then
            local ok, base, casting = pcall(GetManaRegen)
            if ok then
                stats.mp5Base = type(base) == "number" and math.floor(base * 5 + 0.5) or nil
                stats.mp5Casting = type(casting) == "number" and math.floor(casting * 5 + 0.5) or nil
            end
        end
        if type(GetCombatRating) == "function" then
            local versRating = SafeNum(GetCombatRating, _G.CR_DEFENSE_SKILL or 2)
            local mastRating = SafeNum(GetCombatRating, _G.CR_CRIT_TAKEN_SPELL or 17)
            if mastRating == nil then mastRating = SafeNum(GetCombatRating, 15) end
            stats.defenseRating = versRating
            stats.versatilityRating = versRating
            if type(versRating) == "number" then
                local vPct = versRating > 0 and (20 * versRating / (versRating + 1060)) or 0
                stats.versatilityPct = Round2(vPct)
                stats.versatilityDmgTakenPct = Round2(vPct / 2)
            end
            stats.resilienceRating = SafeNum(GetCombatRating, 15)
            stats.masteryRating = mastRating
            if type(mastRating) == "number" then
                local mPct = mastRating > 0 and (25 * mastRating / (mastRating + 1060)) or 0
                stats.masteryPct = Round2(mPct)
            end
            stats.meleeHitRating = SafeNum(GetCombatRating, 6)
            stats.rangedHitRating = SafeNum(GetCombatRating, 7)
            stats.spellHitRating = SafeNum(GetCombatRating, 8)
            stats.meleeHasteRating = SafeNum(GetCombatRating, 18)
            stats.rangedHasteRating = SafeNum(GetCombatRating, 19)
            stats.spellHasteRating = SafeNum(GetCombatRating, 20)
            stats.armorPenRating = SafeNum(GetCombatRating, 25)
        else
            AddCoverageFlag(cov, "unavailable", "GetCombatRating")
        end
        stats.dodge = Round2(SafeNum(GetDodgeChance))
        stats.parry = Round2(SafeNum(GetParryChance))
        stats.block = Round2(SafeNum(GetBlockChance))
        return stats
    end

    local function CaptureTalentsAndGlyphs(cov)
        local group = (type(GetActiveTalentGroup) == "function" and GetActiveTalentGroup()) or 1
        local tabs = {}
        local summaryParts = {}
        if type(GetNumTalentTabs) == "function" and type(GetTalentTabInfo) == "function" then
            local numTabs = GetNumTalentTabs() or 0
            for t = 1, numTabs do
                local tName, _, points = GetTalentTabInfo(t, false, false, group)
                local pts = tonumber(points) or 0
                summaryParts[#summaryParts + 1] = tostring(pts)
                local picked = {}
                if type(GetNumTalents) == "function" and type(GetTalentInfo) == "function" then
                    local numTal = GetNumTalents(t) or 0
                    for idx = 1, numTal do
                        local name, _, tier, col, rank, maxRank = GetTalentInfo(t, idx, false, false, group)
                        if name and type(rank) == "number" and rank > 0 then
                            picked[#picked + 1] = {
                                name = name,
                                tier = tier,
                                column = col,
                                rank = rank,
                                maxRank = maxRank,
                            }
                        end
                    end
                end
                tabs[#tabs + 1] = {
                    index = t,
                    name = tName or ("Tree " .. t),
                    points = pts,
                    talents = picked,
                }
            end
        else
            AddCoverageFlag(cov, "unavailable", "GetNumTalentTabs")
        end
        local glyphs = {}
        local glyphStatus = {
            available = false,
            status = "unavailable",
            socketCount = 0,
            enabledSockets = 0,
            filledSockets = 0,
            emptySockets = 0,
            sockets = {},
        }
        if type(GetNumGlyphSockets) == "function" and type(GetGlyphSocketInfo) == "function" then
            local okN, n = pcall(GetNumGlyphSockets)
            n = (okN and tonumber(n)) or 0
            glyphStatus.socketCount = n
            if n > 0 then
                glyphStatus.available = true
                for i = 1, n do
                    local okG, enabled, glyphType, spellId, icon = pcall(GetGlyphSocketInfo, i, group)
                    if not okG or (enabled == nil and glyphType == nil and spellId == nil) then
                        local okG1, e1, gt1, s1, ic1 = pcall(GetGlyphSocketInfo, i)
                        if okG1 then enabled, glyphType, spellId, icon = e1, gt1, s1, ic1 end
                    end
                    local isEnabled = (enabled == 1 or enabled == true)
                    local sid = (type(spellId) == "number" and spellId > 0) and spellId or nil
                    local gName = nil
                    if not sid and type(GetGlyphLink) == "function" then
                        local okL, glink = pcall(GetGlyphLink, i, group)
                        if okL and type(glink) == "string" and glink ~= "" then
                            local linkId = tonumber(glink:match("glyph:%d+:(%d+)") or glink:match("spell:(%d+)"))
                            if linkId and linkId > 0 then sid = linkId end
                            gName = glink:match("%[(.-)%]")
                        end
                    end
                    if sid and not gName then
                        gName = (GetSpellInfo and GetSpellInfo(sid)) or ("Spell " .. sid)
                    end
                    local kindLbl = (glyphType == 1 and "major") or (glyphType == 2 and "minor") or nil
                    if isEnabled then
                        glyphStatus.enabledSockets = glyphStatus.enabledSockets + 1
                        if sid then
                            glyphStatus.filledSockets = glyphStatus.filledSockets + 1
                            glyphs[#glyphs + 1] = { slot = i, glyphType = glyphType, kind = kindLbl, spellId = sid, name = gName }
                        else
                            glyphStatus.emptySockets = glyphStatus.emptySockets + 1
                        end
                    end
                    glyphStatus.sockets[i] = {
                        slot = i,
                        enabled = isEnabled,
                        glyphType = glyphType,
                        kind = kindLbl,
                        spellId = sid,
                        name = gName,
                        empty = isEnabled and (sid == nil) or false,
                    }
                end
                if glyphStatus.filledSockets > 0 then
                    glyphStatus.status = "populated"
                elseif glyphStatus.enabledSockets > 0 then
                    glyphStatus.status = "all_empty"
                else
                    glyphStatus.status = "all_disabled"
                    local lvl = type(UnitLevel) == "function" and UnitLevel("player") or 0
                    if type(lvl) == "number" and lvl >= 15 then
                        AddCoverageFlag(cov, "unverified", "glyph_sockets_all_disabled")
                    end
                end
            else
                AddCoverageFlag(cov, "unavailable", "GlyphSockets")
            end
        else
            AddCoverageFlag(cov, "unavailable", "GlyphSockets")
        end
        return {
            activeGroup = group,
            summary = table.concat(summaryParts, "/"),
            tabs = tabs,
            glyphs = glyphs,
            glyphStatus = glyphStatus,
        }
    end

    local function CaptureSkillTreeAndClassTree(cov)
        local eh = _G.ProjectEbonhold
        local skillTree = { available = false, nodes = {}, totalNodes = 0, totalRanks = 0 }
        local stSvc = type(eh) == "table" and type(eh.SkillTree) == "table" and eh.SkillTree or nil
        local validatedRanks = EH.GetValidatedSkillTreeRanks()
        local passiveLoadout, isPersistedCache = EH.GetCachedSkillTreeLoadout()
        local loadoutRanks = (passiveLoadout and type(passiveLoadout.selected) == "table"
            and type(passiveLoadout.selected.nodeRanks) == "table"
            and next(passiveLoadout.selected.nodeRanks) ~= nil) and passiveLoadout.selected.nodeRanks or nil

        local rawRanks, source = nil, nil
        if validatedRanks then
            rawRanks = validatedRanks
            source = "RebuildBridge.ValidatedRanks"
            if loadoutRanks and not isPersistedCache then
                local vCnt, lCnt = 0, 0
                for _, rk in pairs(validatedRanks) do if (tonumber(rk) or 0) > 0 then vCnt = vCnt + 1 end end
                for _, rk in pairs(loadoutRanks) do if (tonumber(rk) or 0) > 0 then lCnt = lCnt + 1 end end
                if vCnt ~= lCnt then
                    AddCoverageFlag(cov, "inconsistent", "skillTree_validated_vs_loadout_mismatch")
                end
            end
        elseif loadoutRanks then
            rawRanks = loadoutRanks
            source = isPersistedCache and "SEND_LOADOUTS_cached" or (passiveLoadout.source or "SEND_LOADOUTS")
            if isPersistedCache then
                skillTree.cachedAcrossReload = true
                AddCoverageFlag(cov, "unverified", "skillTree_cached_across_reload")
            end
        else
            local it = stSvc and type(stSvc.InfiniteTiers) == "table" and stSvc.InfiniteTiers or nil
            if it and type(it.ownedRanks) == "table" and next(it.ownedRanks) ~= nil then
                rawRanks = it.ownedRanks
                source = "InfiniteTiers.ownedRanks_account_max"
                AddCoverageFlag(cov, "unverified", "skillTree_from_account_max_ranks")
            end
        end

        if type(rawRanks) == "table" then
            skillTree.available = true
            skillTree.source = source
            for nid, rk in pairs(rawRanks) do
                local rNum = tonumber(rk) or 0
                if rNum > 0 then
                    skillTree.nodes[nid] = rNum
                    skillTree.totalNodes = skillTree.totalNodes + 1
                    skillTree.totalRanks = skillTree.totalRanks + rNum
                end
            end
            if passiveLoadout then
                skillTree.loadoutId = passiveLoadout.selectedLoadoutId
                skillTree.loadoutName = passiveLoadout.selected and passiveLoadout.selected.name or nil
                skillTree.totalCommittedAsh = passiveLoadout.totalCommittedSoulPoints
                skillTree.spendableAsh = passiveLoadout.spendableSoulPoints
                skillTree.lifetimeAshes = passiveLoadout.lifetimeSoulAshes
                skillTree.pools = passiveLoadout.pools
            end
            local it = stSvc and type(stSvc.InfiniteTiers) == "table" and stSvc.InfiniteTiers or nil
            if it and type(it.lifetimeAshes) == "number" and not skillTree.lifetimeAshes then
                skillTree.lifetimeAshes = it.lifetimeAshes
            end
            if type(eh) == "table" and type(eh.totalCommittedSoulAshes) == "number" and not skillTree.totalCommittedAsh then
                skillTree.totalCommittedAsh = eh.totalCommittedSoulAshes
            end
        else
            AddCoverageFlag(cov, "unavailable", "SkillTree")
        end

        local classTree = { available = false, loaded = false, ownedCount = 0, ownedNodes = {} }
        local ct = type(eh) == "table" and type(eh.ClassTree) == "table" and eh.ClassTree or nil
        if ct then
            classTree.available = true
            classTree.loaded = ct.loaded == true
            if type(ct.owned) == "table" then
                for nid, flag in pairs(ct.owned) do
                    if flag then classTree.ownedNodes[#classTree.ownedNodes + 1] = nid end
                end
                table.sort(classTree.ownedNodes)
                classTree.ownedCount = #classTree.ownedNodes
            end
            local tr = type(eh.Trials) == "table" and eh.Trials or nil
            local myClassId = (tr and type(tr.MyClassId) == "function") and SafeNum(tr.MyClassId) or nil
            if myClassId and myClassId > 0 then
                classTree.classId = myClassId
                if type(ct.ashes) == "table" then classTree.ashes = ct.ashes[myClassId] end
                if type(ct.Level) == "function" then classTree.level = SafeNum(ct.Level, myClassId) end
                if type(ct.OwnedCount) == "function" then
                    local c = SafeNum(ct.OwnedCount, myClassId)
                    if c then classTree.classOwnedCount = c end
                end
            end
            if not classTree.loaded then
                AddCoverageFlag(cov, "unverified", "ClassTree_not_loaded")
            end
        else
            AddCoverageFlag(cov, "unavailable", "ClassTree")
        end
        return skillTree, classTree
    end

    local function CaptureActiveEchoes(cov)
        local eh = _G.ProjectEbonhold
        local raw = nil
        local rawLocked = nil
        local maxPerm = nil
        local activeSlot = nil
        if type(eh) == "table" then
            local svc = type(eh.PerkService) == "table" and eh.PerkService or nil
            if svc and type(svc.GetGrantedPerks) == "function" then
                local ok, res = pcall(svc.GetGrantedPerks)
                if ok and type(res) == "table" then raw = res end
            end
            if svc and type(svc.GetLockedPerks) == "function" then
                local ok, res = pcall(svc.GetLockedPerks)
                if ok and type(res) == "table" then rawLocked = res end
            end
            if svc and type(svc.GetMaximumPermanentEchoes) == "function" then
                local ok, mx = pcall(svc.GetMaximumPermanentEchoes)
                if ok and type(mx) == "number" then maxPerm = mx end
            end
            if svc and type(svc.GetServerActiveSlot) == "function" then
                local ok, sl = pcall(svc.GetServerActiveSlot)
                if ok and type(sl) == "number" and sl > 0 then activeSlot = sl end
            end
            if type(eh.Perks) == "table" then
                if not raw and type(eh.Perks.grantedPerks) == "table" then raw = eh.Perks.grantedPerks end
                if not rawLocked and type(eh.Perks.lockedPerks) == "table" then rawLocked = eh.Perks.lockedPerks end
                if maxPerm == nil and type(eh.Perks.maximumPermanentEchoes) == "number" then
                    maxPerm = eh.Perks.maximumPermanentEchoes
                end
            end
        end
        if not raw then
            AddCoverageFlag(cov, "unavailable", "PerkService.GetGrantedPerks")
        end
        local bySpell = {}
        local permanentList = {}
        local function addPerk(p, fallbackName, isPermanent)
            if type(p) ~= "table" then return end
            local sid = tonumber(p.spellId or p.id) or 0
            local nm = (type(p.name) == "string" and p.name ~= "" and p.name)
                or (sid > 0 and GetSpellInfo and GetSpellInfo(sid))
                or (type(fallbackName) == "string" and fallbackName ~= "" and fallbackName)
                or (sid > 0 and ("Echo " .. sid) or nil)
            if not nm then return end
            local key = sid > 0 and ("id:" .. sid) or ("nm:" .. nm:lower())
            local rec = bySpell[key]
            local addStacks = tonumber(p.stack or p.stacks) or 1
            if not rec then
                rec = {
                    spellId = sid > 0 and sid or nil,
                    name = nm,
                    stacks = addStacks,
                    runStacks = isPermanent and 0 or addStacks,
                    permanentStacks = isPermanent and addStacks or 0,
                    permanent = isPermanent == true,
                    maxStack = tonumber(p.maxStack),
                    quality = tonumber(p.quality),
                }
                bySpell[key] = rec
            else
                rec.stacks = rec.stacks + addStacks
                if isPermanent then
                    rec.permanent = true
                    rec.permanentStacks = (rec.permanentStacks or 0) + addStacks
                else
                    rec.runStacks = (rec.runStacks or 0) + addStacks
                end
                if p.quality and (not rec.quality or p.quality > rec.quality) then
                    rec.quality = p.quality
                end
            end
            if isPermanent then
                permanentList[#permanentList + 1] = {
                    spellId = sid > 0 and sid or nil,
                    name = nm,
                    stacks = addStacks,
                    quality = tonumber(p.quality),
                }
            end
        end
        if type(raw) == "table" then
            for k, v in pairs(raw) do
                if type(v) == "table" then
                    if v.spellId or v.id then
                        addPerk(v, type(k) == "string" and k or nil, false)
                    else
                        for _, sub in ipairs(v) do
                            addPerk(sub, type(k) == "string" and k or nil, false)
                        end
                    end
                end
            end
        end
        if type(rawLocked) == "table" then
            for k, v in pairs(rawLocked) do
                if type(v) == "table" then
                    if v.spellId or v.id then
                        addPerk(v, type(k) == "string" and k or nil, true)
                    else
                        for _, sub in ipairs(v) do
                            addPerk(sub, type(k) == "string" and k or nil, true)
                        end
                    end
                end
            end
        end
        local list = {}
        local totalStacks = 0
        for _, rec in pairs(bySpell) do
            list[#list + 1] = rec
            totalStacks = totalStacks + (rec.stacks or 1)
        end
        table.sort(list, function(a, b)
            if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
            return (a.spellId or 0) < (b.spellId or 0)
        end)
        if type(maxPerm) == "number" and maxPerm > 0 and #permanentList > maxPerm then
            AddCoverageFlag(cov, "inconsistent", "permanent_echoes_exceed_max")
        end
        return {
            list = list,
            permanentList = permanentList,
            permanentCount = #permanentList,
            maximumPermanentEchoes = maxPerm,
            uniqueCount = #list,
            totalStacks = totalStacks,
            activeLoadoutSlot = activeSlot,
        }
    end

    local function CaptureRuntimeContext(cov)
        local now = LogNowEpoch()
        return {
            capturedAtEpoch = now,
            capturedAtLog = FormatCombatLogStamp(now),
            buffs = CaptureCurrentBuffs(cov),
            weaponImbues = CaptureWeaponImbues(cov),
            weapons = CaptureWeaponMetrics(cov),
            target = CaptureTargetInfo(),
        }
    end

    -- Persistent build signature & diff (explicitly IGNORES transient buffs, dynamic stats, and imbue timers)
    local function BuildCategorySignature(b)
        if type(b) ~= "table" then return {} end
        local sig = {}
        -- Gear: slot -> itemId, enchantId, gems, affixId
        local gParts = {}
        if type(b.gear) == "table" then
            local sorted = {}
            for _, g in ipairs(b.gear) do sorted[#sorted + 1] = g end
            table.sort(sorted, function(a, c) return (a.slot or 0) < (c.slot or 0) end)
            for _, g in ipairs(sorted) do
                local gems = type(g.gems) == "table" and table.concat(g.gems, ",") or ""
                gParts[#gParts + 1] = string.format("%d:%d:%d:%s:%d",
                    g.slot or 0, g.itemId or 0, g.enchantId or 0, gems, g.affixId or 0)
            end
        end
        sig.gear = table.concat(gParts, ";")

        -- Talents & glyphs
        local tParts = {}
        if type(b.talents) == "table" then
            tParts[#tParts + 1] = "g=" .. tostring(b.talents.activeGroup or 1) .. ":" .. tostring(b.talents.summary or "")
            if type(b.talents.tabs) == "table" then
                for _, tab in ipairs(b.talents.tabs) do
                    if type(tab.talents) == "table" then
                        for _, tal in ipairs(tab.talents) do
                            tParts[#tParts + 1] = string.format("%d.%d.%d=%d", tab.index or 0, tal.tier or 0, tal.column or 0, tal.rank or 0)
                        end
                    end
                end
            end
            if type(b.talents.glyphs) == "table" then
                for _, gl in ipairs(b.talents.glyphs) do
                    tParts[#tParts + 1] = "gl" .. tostring(gl.slot or 0) .. "=" .. tostring(gl.spellId or 0)
                end
            end
        end
        sig.talents = table.concat(tParts, ";")

        -- Active Echoes
        local eParts = {}
        if type(b.echoes) == "table" and type(b.echoes.list) == "table" then
            for _, ec in ipairs(b.echoes.list) do
                eParts[#eParts + 1] = string.format("%s:%d:%d", tostring(ec.spellId or ec.name or ""), ec.stacks or 1, ec.quality or 0)
            end
        end
        sig.echoes = table.concat(eParts, ";")

        -- Skill Tree
        local stParts = {}
        if type(b.skillTree) == "table" and b.skillTree.available and type(b.skillTree.nodes) == "table" then
            local keys = {}
            for k in pairs(b.skillTree.nodes) do keys[#keys + 1] = k end
            table.sort(keys)
            for _, k in ipairs(keys) do
                stParts[#stParts + 1] = tostring(k) .. "=" .. tostring(b.skillTree.nodes[k])
            end
        end
        sig.skillTree = table.concat(stParts, ";")

        -- Class Tree
        local ctParts = {}
        if type(b.classTree) == "table" and b.classTree.available and type(b.classTree.ownedNodes) == "table" then
            for _, nid in ipairs(b.classTree.ownedNodes) do ctParts[#ctParts + 1] = tostring(nid) end
        end
        sig.classTree = table.concat(ctParts, ",")

        -- Weapon imbue choice (active + label only; IGNORES remaining expirationMs!)
        local wi = b.weaponImbues
        if type(wi) == "table" and wi.available then
            sig.weaponImbues = string.format("mh=%s:%s|oh=%s:%s",
                wi.mainHand and wi.mainHand.active and "1" or "0",
                tostring(wi.mainHand and wi.mainHand.label or ""),
                wi.offHand and wi.offHand.active and "1" or "0",
                tostring(wi.offHand and wi.offHand.label or ""))
        else
            sig.weaponImbues = ""
        end
        return sig
    end

    local function ComputeBuildDiff(prevBuild, curBuild, prevSessionId)
        if type(prevBuild) ~= "table" or type(curBuild) ~= "table" then
            return { changed = false, firstRecorded = true, categories = {}, summary = "initial" }
        end
        local s1 = BuildCategorySignature(prevBuild)
        local s2 = BuildCategorySignature(curBuild)
        local cats = {}
        local changedList = {}
        for _, k in ipairs({ "gear", "talents", "echoes", "skillTree", "classTree", "weaponImbues" }) do
            if s1[k] ~= s2[k] then
                cats[k] = true
                changedList[#changedList + 1] = k
            end
        end
        return {
            changed = #changedList > 0,
            comparedToSessionId = prevSessionId,
            categories = cats,
            changedList = changedList,
            summary = #changedList > 0 and table.concat(changedList, ",") or "unchanged",
        }
    end

    function AutoCombatLog.CaptureBuildSnapshot(snap, covOut)
        local now = LogNowEpoch()
        local cov = covOut or {}
        local className, classToken
        if type(UnitClass) == "function" then
            className, classToken = UnitClass("player")
        end
        local gear, avgIlvl = CaptureEquippedGear(cov)
        local stats = CapturePlayerStats(cov)
        local talents = CaptureTalentsAndGlyphs(cov)
        local echoes = CaptureActiveEchoes(cov)
        local skillTree, classTree = CaptureSkillTreeAndClassTree(cov)
        local weaponImbues = CaptureWeaponImbues(cov)
        local weapons = CaptureWeaponMetrics(cov)
        local s = snap or (EH and EH.GetSnapshot and EH.GetSnapshot()) or lastSnap
        local level = (UnitLevel and UnitLevel("player")) or (s and s.level) or nil
        -- Consistency checks on captured build data
        if type(level) == "number" and level >= 10 and talents and (talents.summary == "" or talents.summary == "0/0/0") then
            AddCoverageFlag(cov, "inconsistent", "talents_zero_at_level")
        end
        if type(level) == "number" and level >= 20 and (#gear < 5 or (avgIlvl or 0) <= 0) then
            AddCoverageFlag(cov, "inconsistent", "gear_incomplete")
        end
        if type(_G.ProjectEbonhold) == "table" and type(_G.ProjectEbonhold.PerkService) == "table"
            and echoes and echoes.uniqueCount == 0 then
            AddCoverageFlag(cov, "unverified", "echoes_empty")
        end
        local permanentUpgrades = {
            classTreeOwnedCount = classTree and classTree.ownedCount or 0,
            classTreeLevel = classTree and classTree.level or nil,
            classTreeAshes = classTree and classTree.ashes or nil,
            skillTreeTotalNodes = skillTree and skillTree.totalNodes or 0,
            skillTreeTotalRanks = skillTree and skillTree.totalRanks or 0,
            skillTreeCommittedAsh = skillTree and skillTree.totalCommittedAsh or nil,
            skillTreeLifetimeAshes = skillTree and skillTree.lifetimeAshes or nil,
            skillTreePools = skillTree and skillTree.pools or nil,
            permanentEchoCount = echoes and echoes.permanentCount or 0,
            maximumPermanentEchoes = echoes and echoes.maximumPermanentEchoes or nil,
        }
        return {
            capturedAtEpoch = now,
            capturedAtIso = FormatIsoUtc(now),
            capturedAtLog = FormatCombatLogStamp(now),
            name = (UnitName and UnitName("player")) or "Player",
            realm = (GetRealmName and GetRealmName()) or "",
            classToken = classToken,
            className = className,
            level = level,
            torment = s and s.torment or nil,
            avgIlvl = avgIlvl,
            gear = gear,
            stats = stats,
            weapons = weapons,
            weaponImbues = weaponImbues,
            talents = talents,
            echoes = echoes,
            skillTree = skillTree,
            classTree = classTree,
            permanentUpgrades = permanentUpgrades,
        }
    end

    -- Native server-fact farming snapshot (NEVER projected payouts!)
    local function CaptureNativeRunFacts(snap)
        local eh = _G.ProjectEbonhold
        local out = {
            ashes = nil,
            shards = nil,
            gaze = nil,
            gazeCap = nil,
            gazeKnown = false,
            torment = nil,
            tormentKnown = false,
            instanceTorment = nil,
            modifiers = {},
        }
        if type(eh) == "table" then
            if type(eh.PlayerRunService) == "table" and type(eh.PlayerRunService.GetCurrentData) == "function" then
                local ok, d = pcall(eh.PlayerRunService.GetCurrentData)
                if ok and type(d) == "table" then
                    if type(d.soulPoints) == "number" then out.ashes = d.soulPoints end
                    if type(d.soulShards) == "number" then out.shards = d.soulShards end
                end
            end
            if type(eh.Reaper) == "table" and eh.Reaper.received == true then
                out.gazeKnown = true
                out.gaze = tonumber(eh.Reaper.gauge)
                out.gazeCap = tonumber(eh.Reaper.cap)
                out.gazeEnabled = eh.Reaper.enabled ~= false
                if eh.Reaper.pact then out.modifiers.pact = eh.Reaper.pact end
            end
            if type(eh.HardmodeService) == "table" then
                local hm = eh.HardmodeService
                local known = type(hm.IsDifficultyKnown) == "function" and (pcall(hm.IsDifficultyKnown))
                if known then
                    local okK, valK = pcall(hm.IsDifficultyKnown)
                    if okK and valK == true and type(hm.GetEffectiveDifficulty) == "function" then
                        local okE, eff = pcall(hm.GetEffectiveDifficulty)
                        if okE and type(eff) == "number" then
                            out.tormentKnown = true
                            out.effectiveTier = eff
                            out.torment = (EH and EH.NormalizeTormentTier) and EH.NormalizeTormentTier(eff) or math.max(0, eff - 1)
                            if type(hm.GetRewardsForDifficulty) == "function" then
                                local okR, rw = pcall(hm.GetRewardsForDifficulty, eff)
                                if okR and type(rw) == "table" then
                                    out.modifiers.soulAshMultiplier = rw.soul_ash_multiplier
                                    out.modifiers.extraLootChance = rw.extra_loot_chance
                                    out.modifiers.goldMultiplier = rw.gold_multiplier
                                end
                            end
                        end
                    end
                end
                if type(hm.GetInstanceDifficulty) == "function" then
                    local okI, instD = pcall(hm.GetInstanceDifficulty)
                    if okI and type(instD) == "number" then out.instanceTorment = instD end
                end
            end
        end
        local s = snap or (EH and EH.GetSnapshot and EH.GetSnapshot()) or lastSnap
        if type(s) == "table" then
            if out.ashes == nil and type(s.ashes) == "number" then out.ashes = s.ashes end
            if out.shards == nil and type(s.shards) == "number" then out.shards = s.shards end
            if not out.gazeKnown and s.gazeKnown and type(s.gauge) == "number" then
                out.gazeKnown = true
                out.gaze = s.gauge
                out.gazeCap = s.cap
            end
            if not out.tormentKnown and s.tormentKnown and type(s.torment) == "number" then
                out.tormentKnown = true
                out.torment = s.torment
            end
            if s.reprieveActive then out.modifiers.reprieveActive = true end
            if s.soulTetherActive then out.modifiers.soulTetherActive = true end
            if type(s.contract) == "table" then
                out.modifiers.contractKind = s.contract.kind
                out.modifiers.contractBonus = s.contract.bonus
                out.modifiers.contractZone = s.contract.zone
            end
        end
        return out
    end

    -- Target tracking (deduplicated static metadata + bounded switch timeline)
    local function RecordTargetObservation(rec, info)
        if not rec or not info or not info.guid then return end
        rec.targets = rec.targets or {}
        if not rec.targets[info.guid] then
            local count = 0
            for _ in pairs(rec.targets) do count = count + 1 end
            if count < MAX_TARGET_ENTRIES then
                rec.targets[info.guid] = {
                    guid = info.guid,
                    name = info.name,
                    level = info.level,
                    creatureType = info.creatureType,
                    classification = info.classification,
                    hostile = info.hostile,
                }
            end
        end
        if runtime and runtime.lastTargetGuid ~= info.guid then
            runtime.lastTargetGuid = info.guid
            rec.targetChanges = rec.targetChanges or {}
            if #rec.targetChanges < MAX_TARGET_CHANGES then
                local nowE = LogNowEpoch()
                rec.targetChanges[#rec.targetChanges + 1] = {
                    t = Round2(LogNowClock() - (runtime.sessionStartClock or LogNowClock())),
                    epoch = nowE,
                    logTime = FormatCombatLogStamp(nowE),
                    guid = info.guid,
                    name = info.name,
                }
            end
        end
    end

    -- Meaningful stat delta & burst window capture (event-driven, throttled, no snapshot duplication)
    local function ReadStatScalars()
        local out = {}
        if type(UnitAttackPower) == "function" then
            local ok, base, pos, neg = pcall(UnitAttackPower, "player")
            if ok and type(base) == "number" then out.ap = base + (pos or 0) + (neg or 0) end
        end
        if type(GetSpellBonusDamage) == "function" then
            local best = 0
            for s = 2, 7 do
                local v = SafeNum(GetSpellBonusDamage, s)
                if v and v > best then best = v end
            end
            out.sp = best
        end
        out.meleeCrit = Round2(SafeNum(GetCritChance))
        out.spellCrit = Round2(SafeNum(GetSpellCritChance, 2))
        if type(GetCombatRating) == "function" then
            out.meleeHaste = SafeNum(GetCombatRating, 18)
            out.spellHaste = SafeNum(GetCombatRating, 20)
            out.mastery = SafeNum(GetCombatRating, _G.CR_CRIT_TAKEN_SPELL or 17)
            out.versatility = SafeNum(GetCombatRating, _G.CR_DEFENSE_SKILL or 2)
        end
        if type(UnitAttackSpeed) == "function" then
            local ok, mh, oh = pcall(UnitAttackSpeed, "player")
            if ok then
                out.mainSpeed = Round2(mh)
                out.offSpeed = Round2(oh)
            end
        end
        return out
    end

    local STAT_THRESHOLDS = {
        ap = 50, sp = 25, meleeCrit = 0.5, spellCrit = 0.5,
        meleeHaste = 25, spellHaste = 25, mainSpeed = 0.05, offSpeed = 0.05,
        mastery = 10, versatility = 10,
    }

    local EnsureDeferredTick -- forward decl

    local function CheckMeaningfulStatChange(force)
        local rec = activeLogSession
        if not rec or not runtime then return end
        local nowC = LogNowClock()
        if not force and runtime.lastStatCheckClock and (nowC - runtime.lastStatCheckClock) < STAT_THROTTLE_SEC then
            runtime.pendingStatCheck = true
            runtime.pendingStatCheckAt = runtime.lastStatCheckClock + STAT_THROTTLE_SEC
            if EnsureDeferredTick then EnsureDeferredTick() end
            return
        end
        runtime.pendingStatCheck = false
        runtime.pendingStatCheckAt = nil
        runtime.lastStatCheckClock = nowC
        local cur = ReadStatScalars()
        local prev = runtime.lastStatScalars
        if not prev then
            runtime.lastStatScalars = cur
            return
        end
        local delta = nil
        for k, thr in pairs(STAT_THRESHOLDS) do
            local a, b = prev[k], cur[k]
            if type(a) == "number" and type(b) == "number" and math.abs(b - a) >= thr then
                delta = delta or {}
                delta[k] = { from = a, to = b }
                -- Update ONLY changed keys so sub-threshold drifts on other keys accumulate accurately!
                prev[k] = b
            elseif a == nil and type(b) == "number" then
                prev[k] = b
            end
        end
        if delta then
            rec.statChanges = rec.statChanges or {}
            if #rec.statChanges < MAX_STAT_CHANGES then
                local nowE = LogNowEpoch()
                rec.statChanges[#rec.statChanges + 1] = {
                    t = Round2(nowC - (runtime.sessionStartClock or nowC)),
                    epoch = nowE,
                    logTime = FormatCombatLogStamp(nowE),
                    changes = delta,
                }
            end
        end
    end

    -- Enhancement Shaman state initializer & helpers -------------------------
    local function NewCorrBucket()
        return {
            hits = 0, crits = 0, misses = 0, missTypes = {},
            totalDamage = 0, critDamage = 0, seenSpellIds = {},
            nearLavaLashHits = 0, nearLavaLashCrits = 0, nearLavaLashMisses = 0,
        }
    end

    local function InitShamanTracker(rec, imbues)
        local sh = {
            auraEvents = {},
            auraSummary = { flameShock = { applies = 0, refreshes = 0, removes = 0 }, stormstrike = { applies = 0, refreshes = 0, removes = 0 } },
            debuffUptime = {
                flameShock = { totalUptimeSec = 0, targetCount = 0, targets = {} },
                stormstrike = { totalUptimeSec = 0, targetCount = 0, targets = {} },
            },
            maelstrom = {
                stacksGained = 0, stacksSpent = 0, overflowProcs = 0,
                productiveOvercapProcs = 0, potentiallyWastedProcs = 0,
                timesReachedCap = 0, timeAtCapSec = 0, capWindows = {},
                fiveStackSpendsBySpell = {},
            },
            stormcharge = { applies = 0, doseGains = 0, maxStacksReached = 0, removes = 0, maxObservedStacks = 0 },
            skyfall = { hits = 0, crits = 0, misses = 0, totalDamage = 0, critDamage = 0 },
            lightningBolt = { casts = 0, castsAt5Stacks = 0, castsUnder5Stacks = 0, hits = 0, crits = 0, misses = 0, totalDamage = 0, critDamage = 0 },
            cooldownUsage = {},
            imbueEvents = {},
            wolves = {
                serverCap = WOLF_SERVER_CAP,
                totalSummoned = 0,
                peakConcurrent = 0,
                activeAtEnd = 0,
                inferredDespawns = 0,
                replacedCount = 0,
                ghostPackExtensions = 0,
                list = {},
            },
            stormfang = {
                hits = 0, crits = 0, misses = 0, missTypes = {},
                totalDamage = 0, critDamage = 0,
                byActiveWolfCount = {},
                markedPrey = { playerApplied = 0, playerRefreshes = 0, maxPlayerStacks = 0, targetApplied = 0, targetRemoved = 0, hitsWhileMarked = 0, missesWhileMarked = 0, hitsUnmarked = 0 },
                events = {},
            },
            windfuryProcs = {
                swingHits = 0, swingMisses = 0, totalWhiteSwings = 0,
                specialMeleeHits = 0,
                wfProcBursts = 0, wfTotalAttacks = 0,
                wfHits = 0, wfCrits = 0, wfMisses = 0,
                procsPerSwingHit = 0, procsPerWhiteSwing = 0,
            },
            procWindows = {},
            correlation = {
                windfury = NewCorrBucket(),
                moltenGust = NewCorrBucket(),
                lavaLash = NewCorrBucket(),
                magmaPower = NewCorrBucket(),
                lashMagmaPairs = { total = 0, totalMagmaHits = 0, secondaryHits = 0, secondaryDamage = 0, fromDirectLash = 0, fromMoltenGust = 0, orphanMagma = 0, lashWithoutMagma = 0, ambiguous = 0, within3ms = 0 },
                wfMoltenGustPairs = { total = 0, ambiguous = 0, maxDtMs = 0 },
            },
            lashChains = {},
            lashChainsDropped = 0,
        }
        if type(imbues) == "table" and imbues.available then
            local nowE = LogNowEpoch()
            local stamp = FormatCombatLogStamp(nowE)
            if not (imbues.mainHand and imbues.mainHand.active) then
                sh.imbueEvents[#sh.imbueEvents + 1] = { t = 0, logTime = stamp, hand = "mainHand", ev = "missing_at_start" }
            end
            if not (imbues.offHand and imbues.offHand.active) then
                sh.imbueEvents[#sh.imbueEvents + 1] = { t = 0, logTime = stamp, hand = "offHand", ev = "missing_at_start" }
            end
        end
        rec.shaman = sh
        runtime.sh = {
            mwStacks = 0,
            mwCapStartClock = nil,
            pendingMwRefreshTs = nil,
            lastStormchargeAdvanceTs = nil,
            stormchargeAdvanceConsumed = false,
            stormchargeStacks = 0,
            lastCastSpellName = nil,
            lastCastSpellTs = nil,
            lastImbues = imbues,
            lastCastImbues = {},
            observedImbueProcs = { windfury = 0, flametongue = 0 },
            cdReadyAt = {},
            lastLavaLashClock = nil,
            wolvesByGuid = {},
            wolfOrder = {},
            summonWaves = {},
            lastSummonWaveT = nil,
            openProcs = {},
            openDebuffs = { flameShock = {}, stormstrike = {} },
            markedTargets = {},
            markedPreyStacks = 0,
            recentWf = {},
            recentLashChains = {},
            recentUnmatchedMagma = {},
            lastWfBurstTs = nil,
        }
    end

    local function FlushPendingMwRefresh(forceAll, curTs)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh then return end
        local rsh = runtime.sh
        if rsh.pendingMwRefreshTs then
            local dtMs = (curTs and rsh.pendingMwRefreshTs) and ((curTs - rsh.pendingMwRefreshTs) * 1000) or 9999
            if forceAll or dtMs > MW_STORMCHARGE_WINDOW_MS then
                activeLogSession.shaman.maelstrom.potentiallyWastedProcs = (activeLogSession.shaman.maelstrom.potentiallyWastedProcs or 0) + 1
                rsh.pendingMwRefreshTs = nil
            end
        end
    end

    local function CloseMaelstromCap(nowC)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh then return end
        local rsh = runtime.sh
        if rsh.mwCapStartClock then
            local dur = math.max(0, nowC - rsh.mwCapStartClock)
            local mw = activeLogSession.shaman.maelstrom
            mw.timeAtCapSec = Round2((mw.timeAtCapSec or 0) + dur)
            if #mw.capWindows < MAX_CAP_WINDOWS then
                mw.capWindows[#mw.capWindows + 1] = {
                    startT = Round2(rsh.mwCapStartClock - (runtime.sessionStartClock or nowC)),
                    endT = Round2(nowC - (runtime.sessionStartClock or nowC)),
                    durSec = Round2(dur),
                }
            end
            rsh.mwCapStartClock = nil
        end
    end

    local function UpdateMaelstromStacks(newStacks, isRefresh, nowC, evTs)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh then return end
        local rsh = runtime.sh
        local mw = activeLogSession.shaman.maelstrom
        local prev = rsh.mwStacks or 0
        if newStacks > prev then
            mw.stacksGained = mw.stacksGained + (newStacks - prev)
        elseif newStacks < prev then
            local spent = prev - newStacks
            mw.stacksSpent = mw.stacksSpent + spent
            if prev >= 5 and newStacks == 0 and rsh.lastCastSpellName and evTs and rsh.lastCastSpellTs
                and math.abs(evTs - rsh.lastCastSpellTs) <= 0.15 then
                local spKey = rsh.lastCastSpellName
                mw.fiveStackSpendsBySpell[spKey] = (mw.fiveStackSpendsBySpell[spKey] or 0) + 1
            end
        elseif isRefresh and newStacks >= 5 then
            mw.overflowProcs = mw.overflowProcs + 1
            local ts = evTs or nowC
            -- Check if Stormcharge (1063021) or Skyfall (1063023) just fired within 25ms BEFORE this refresh
            if rsh.lastStormchargeAdvanceTs and not rsh.stormchargeAdvanceConsumed
                and math.abs(ts - rsh.lastStormchargeAdvanceTs) * 1000 <= MW_STORMCHARGE_WINDOW_MS then
                mw.productiveOvercapProcs = (mw.productiveOvercapProcs or 0) + 1
                rsh.stormchargeAdvanceConsumed = true
            else
                -- Hold briefly in case Stormcharge/Skyfall arrives right after this refresh (same ms)
                FlushPendingMwRefresh(true, ts)
                rsh.pendingMwRefreshTs = ts
            end
        end
        if prev < 5 and newStacks >= 5 then
            mw.timesReachedCap = mw.timesReachedCap + 1
            rsh.mwCapStartClock = nowC
        elseif prev >= 5 and newStacks < 5 then
            CloseMaelstromCap(nowC)
        end
        rsh.mwStacks = newStacks
    end

    local function NoteStormchargeOrSkyfall(ts)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh then return end
        local rsh = runtime.sh
        if rsh.pendingMwRefreshTs and math.abs(ts - rsh.pendingMwRefreshTs) * 1000 <= MW_STORMCHARGE_WINDOW_MS then
            activeLogSession.shaman.maelstrom.productiveOvercapProcs = (activeLogSession.shaman.maelstrom.productiveOvercapProcs or 0) + 1
            rsh.pendingMwRefreshTs = nil
            rsh.lastStormchargeAdvanceTs = ts
            rsh.stormchargeAdvanceConsumed = true
        else
            rsh.lastStormchargeAdvanceTs = ts
            rsh.stormchargeAdvanceConsumed = false
        end
    end

    -- Debuff uptime tracking per target (Flame Shock & Stormstrike)
    local function TrackDebuffUptime(key, evKind, dstGUID, dstName, relT)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh or not dstGUID then return end
        local uRoot = activeLogSession.shaman.debuffUptime[key]
        local openMap = runtime.sh.openDebuffs[key]
        if not uRoot or not openMap then return end
        local tRec = uRoot.targets[dstGUID]
        if not tRec then
            if (uRoot.targetCount or 0) >= 50 then
                uRoot.targetsDropped = (uRoot.targetsDropped or 0) + 1
                return
            end
            tRec = { name = dstName or dstGUID, uptimeSec = 0, applies = 0, refreshes = 0, removes = 0, activeAtEnd = false, firstApplyT = relT }
            uRoot.targets[dstGUID] = tRec
            uRoot.targetCount = (uRoot.targetCount or 0) + 1
        end
        if evKind == "apply" then
            tRec.applies = tRec.applies + 1
            if not openMap[dstGUID] then openMap[dstGUID] = relT end
        elseif evKind == "refresh" then
            tRec.refreshes = tRec.refreshes + 1
            if not openMap[dstGUID] then openMap[dstGUID] = relT end
        elseif evKind == "remove" then
            tRec.removes = tRec.removes + 1
            if openMap[dstGUID] then
                local dur = math.max(0, relT - openMap[dstGUID])
                tRec.uptimeSec = Round2((tRec.uptimeSec or 0) + dur)
                uRoot.totalUptimeSec = Round2((uRoot.totalUptimeSec or 0) + dur)
                tRec.lastEndT = relT
                openMap[dstGUID] = nil
            end
        end
    end

    local function CloseDebuffsForTarget(dstGUID, relT, isSessionEnd)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh then return end
        for _, key in ipairs({ "flameShock", "stormstrike" }) do
            local openMap = runtime.sh.openDebuffs[key]
            local uRoot = activeLogSession.shaman.debuffUptime[key]
            if openMap and uRoot then
                if dstGUID then
                    if openMap[dstGUID] then
                        local dur = math.max(0, relT - openMap[dstGUID])
                        local tRec = uRoot.targets[dstGUID]
                        if tRec then
                            tRec.uptimeSec = Round2((tRec.uptimeSec or 0) + dur)
                            tRec.lastEndT = relT
                        end
                        uRoot.totalUptimeSec = Round2((uRoot.totalUptimeSec or 0) + dur)
                        openMap[dstGUID] = nil
                    end
                else
                    for g, stT in pairs(openMap) do
                        local dur = math.max(0, relT - stT)
                        local tRec = uRoot.targets[g]
                        if tRec then
                            tRec.uptimeSec = Round2((tRec.uptimeSec or 0) + dur)
                            tRec.lastEndT = relT
                            if isSessionEnd then tRec.activeAtEnd = true end
                        end
                        uRoot.totalUptimeSec = Round2((uRoot.totalUptimeSec or 0) + dur)
                        openMap[g] = nil
                    end
                end
            end
        end
    end

    -- Wolf GUID activity & 6-wolf cap helpers (splits reused wolf GUIDs at each SPELL_SUMMON!)
    local function GetActiveWolfGuids(relT)
        if not runtime or not runtime.sh then return {} end
        local rsh = runtime.sh
        local live = {}
        for _, w in ipairs(rsh.wolfOrder) do
            if not w._dead and not w._evicted and not w._closed then
                local lastSeen = w.lastActiveT or w.summonedAtT or 0
                if (relT - lastSeen) <= WOLF_INACTIVE_SEC then
                    live[#live + 1] = w
                end
            end
        end
        if #live > WOLF_SERVER_CAP then
            table.sort(live, function(a, b)
                local la = a.lastActiveT or a.summonedAtT or 0
                local lb = b.lastActiveT or b.summonedAtT or 0
                if la ~= lb then return la > lb end
                return (a.summonedAtT or 0) > (b.summonedAtT or 0)
            end)
            while #live > WOLF_SERVER_CAP do
                local victim = table.remove(live)
                victim._evicted = true
                if not victim.despawnedAtT then
                    victim.despawnedAtT = victim.lastActiveT or victim.summonedAtT
                    victim.despawnedAtLog = victim.lastActiveLog or victim.summonedAtLog
                    victim.despawnReason = "inferred_cap_replaced"
                    victim.despawnInferred = true
                end
            end
        end
        local guids = {}
        for _, w in ipairs(live) do guids[#guids + 1] = w.guid end
        return guids
    end

    local function RegisterWolfGuid(dstGUID, dstName, relT, stamp, observedSummon)
        if not activeLogSession or not activeLogSession.shaman or not runtime or not runtime.sh or not dstGUID then return nil end
        local rsh = runtime.sh
        local sh = activeLogSession.shaman
        local existing = rsh.wolvesByGuid[dstGUID]
        local reusedGuid = false
        if existing then
            -- Ebonhold reuses Spirit Wolf GUIDs across summons! On a new SPELL_SUMMON (>0.5s after prior summon),
            -- split the lifetime by closing the prior incarnation and creating a fresh wolf instance.
            if observedSummon and (relT - (existing.summonedAtT or 0)) > 0.5 then
                existing._closed = true
                if not existing._dead and not existing.despawnedAtT then
                    existing.despawnedAtT = existing.lastActiveT or existing.summonedAtT
                    existing.despawnedAtLog = existing.lastActiveLog or existing.summonedAtLog
                    existing.despawnReason = "inferred_guid_reused"
                    existing.despawnInferred = true
                end
                reusedGuid = true
            else
                return existing
            end
        end
        local waveIdx = #rsh.summonWaves
        if observedSummon then
            if not rsh.lastSummonWaveT or (relT - rsh.lastSummonWaveT) > 0.5 then
                waveIdx = waveIdx + 1
                rsh.summonWaves[waveIdx] = relT
                rsh.lastSummonWaveT = relT
            end
        end
        -- Reap clearly inactive wolves before enforcing cap
        for _, ow in ipairs(rsh.wolfOrder) do
            if not ow._dead and not ow._evicted and not ow._closed then
                local lastSeen = ow.lastActiveT or ow.summonedAtT or 0
                if (relT - lastSeen) >= WOLF_INACTIVE_SEC then
                    ow._evicted = true
                    if not ow.despawnedAtT then
                        ow.despawnedAtT = ow.lastActiveT or ow.summonedAtT
                        ow.despawnedAtLog = ow.lastActiveLog or ow.summonedAtLog
                        ow.despawnReason = "inferred_inactive"
                        ow.despawnInferred = true
                    end
                end
            end
        end
        local instId = #rsh.wolfOrder + 1
        local w = {
            instanceId = instId,
            guid = dstGUID,
            reusedGuid = reusedGuid or nil,
            name = dstName or "Spirit Wolf",
            summonWave = waveIdx > 0 and waveIdx or nil,
            summonObserved = observedSummon == true,
            summonedAtT = relT,
            summonedAtLog = stamp,
            firstActiveT = nil,
            lastActiveT = relT,
            lastActiveLog = stamp,
            swings = 0,
            hits = 0,
            misses = 0,
            damage = 0,
            heals = 0,
            stormfangMisses = 0,
            durationExtended = false,
            extensionCount = 0,
            despawnInferred = false,
        }
        rsh.wolvesByGuid[dstGUID] = w
        rsh.wolfOrder[instId] = w
        sh.wolves.totalSummoned = sh.wolves.totalSummoned + 1
        if #sh.wolves.list < MAX_WOLVES then
            sh.wolves.list[#sh.wolves.list + 1] = w
        end
        -- Enforce 6-wolf server cap on live set
        local liveGuids = GetActiveWolfGuids(relT)
        if #liveGuids > (sh.wolves.peakConcurrent or 0) then
            sh.wolves.peakConcurrent = #liveGuids
        end
        return w
    end

    local function FinalizeWolfTimeline(rec, relT)
        if not rec or not rec.shaman or not runtime or not runtime.sh then return end
        local rsh = runtime.sh
        local wRoot = rec.shaman.wolves
        local intervals = {}
        local inferredCount, replacedCount, activeEndCount, reusedCount = 0, 0, 0, 0
        for _, w in ipairs(rsh.wolfOrder) do
            local stT = w.summonedAtT or 0
            local lastAct = w.lastActiveT or stT
            if (lastAct - stT) > WOLF_DEFAULT_DURATION then
                w.durationExtended = true
            end
            if w.reusedGuid then reusedCount = reusedCount + 1 end
            local endT
            if w._dead and w.despawnedAtT then
                endT = w.despawnedAtT
                w.despawnInferred = false
            elseif w._closed and w.despawnedAtT then
                endT = w.despawnedAtT
                w.despawnInferred = true
                inferredCount = inferredCount + 1
                replacedCount = replacedCount + 1
            elseif (relT - lastAct) >= WOLF_FINALIZE_SILENT_SEC then
                endT = lastAct
                w.despawnedAtT = lastAct
                w.despawnedAtLog = w.lastActiveLog or w.summonedAtLog
                w.despawnInferred = true
                -- Determine whether a subsequent Feral Spirit summon wave replaced this wolf
                local replacedByWave = false
                for wi, waveT in ipairs(rsh.summonWaves) do
                    if (not w.summonWave or wi > w.summonWave) and waveT >= (lastAct - 0.5) and waveT <= (lastAct + 3.0) then
                        replacedByWave = true
                        break
                    end
                end
                if replacedByWave then
                    w.despawnReason = "inferred_replaced_on_summon"
                    replacedCount = replacedCount + 1
                elseif w.despawnReason == "inferred_cap_replaced" then
                    replacedCount = replacedCount + 1
                elseif (lastAct - stT) >= (WOLF_DEFAULT_DURATION - 3) then
                    w.despawnReason = w.durationExtended and "inferred_extended_timeout" or "inferred_timeout"
                else
                    w.despawnReason = "inferred_inactive"
                end
                inferredCount = inferredCount + 1
            else
                endT = relT
                w.activeAtEnd = true
                w.despawnedAtT = nil
                w.despawnReason = "active_at_end"
                w.despawnInferred = false
                activeEndCount = activeEndCount + 1
            end
            w.activeDurationSec = Round2(math.max(0, endT - stT))
            -- Strip internal transient fields before persisting
            w._dead = nil
            w._evicted = nil
            w._closed = nil
            intervals[#intervals + 1] = { st = stT, en = math.max(stT + 0.01, endT) }
        end
        -- Exact sweep-line peak concurrency over observed activity intervals
        local pts = {}
        for _, iv in ipairs(intervals) do
            pts[#pts + 1] = { t = iv.st, d = 1 }
            pts[#pts + 1] = { t = iv.en, d = -1 }
        end
        table.sort(pts, function(a, b)
            if a.t ~= b.t then return a.t < b.t end
            -- Process departures before arrivals at identical timestamp so replacements don't double-count
            return a.d < b.d
        end)
        local curC, peakC = 0, 0
        for _, p in ipairs(pts) do
            curC = curC + p.d
            if curC > peakC then peakC = curC end
        end
        wRoot.peakConcurrent = peakC
        wRoot.activeAtEnd = activeEndCount
        wRoot.inferredDespawns = inferredCount
        wRoot.replacedCount = replacedCount
        wRoot.reusedGuidSplits = reusedCount
        if inferredCount > 0 then
            AddCoverageFlag(rec.coverage, "unverified", "spirit_wolf_despawns_inferred")
        end
        if peakC > WOLF_SERVER_CAP then
            AddCoverageFlag(rec.coverage, "inconsistent", "wolf_concurrency_exceeded_server_cap")
        end
    end

    local function CheckImbueChanges()
        local rec = activeLogSession
        if not rec or not rec.shaman or not runtime or not runtime.sh then return end
        if type(GetWeaponEnchantInfo) ~= "function" then return end
        local ok, hasMH, mhExp, _, hasOH, ohExp = pcall(GetWeaponEnchantInfo)
        if not ok then return end
        local cur = {
            mainHand = { active = (hasMH == 1 or hasMH == true), expirationMs = tonumber(mhExp) or 0 },
            offHand = { active = (hasOH == 1 or hasOH == true), expirationMs = tonumber(ohExp) or 0 },
        }
        local prev = runtime.sh.lastImbues
        if type(prev) == "table" and prev.available ~= false then
            local nowC = LogNowClock()
            local nowE = LogNowEpoch()
            local relT = Round2(nowC - (runtime.sessionStartClock or nowC))
            local stamp = FormatCombatLogStamp(nowE)
            for _, hand in ipairs({ "mainHand", "offHand" }) do
                local pH = prev[hand]
                local cH = cur[hand]
                if pH then
                    if pH.active and not cH.active then
                        if #rec.shaman.imbueEvents < MAX_IMBUE_EVENTS then
                            rec.shaman.imbueEvents[#rec.shaman.imbueEvents + 1] = {
                                t = relT, epoch = nowE, logTime = stamp, hand = hand, ev = "expired",
                                label = pH.label,
                            }
                        end
                    elseif (not pH.active and cH.active) or (cH.active and pH.active and (cH.expirationMs - (pH.expirationMs or 0)) > 60000) then
                        local lbl = ScanWeaponImbueLabel(hand == "mainHand" and 16 or 17)
                        cH.label = lbl
                        if #rec.shaman.imbueEvents < MAX_IMBUE_EVENTS then
                            rec.shaman.imbueEvents[#rec.shaman.imbueEvents + 1] = {
                                t = relT, epoch = nowE, logTime = stamp, hand = hand, ev = "applied",
                                label = lbl, expirationMs = cH.expirationMs,
                            }
                        end
                    else
                        cH.label = pH.label
                    end
                end
            end
        end
        cur.available = true
        runtime.sh.lastImbues = cur
    end

    local function SyncPlayerAuraWindows()
        local rec = activeLogSession
        if not rec or not runtime or type(UnitBuff) ~= "function" then return end
        local nowC = LogNowClock()
        local nowE = LogNowEpoch()
        local relT = Round2(nowC - (runtime.sessionStartClock or nowC))
        local stamp = FormatCombatLogStamp(nowE)
        local seenKeys = {}
        local activeBuffNames = {}
        local mwFound = nil
        local burstChanged = false
        local buffEnds, buffNames, seenBuffIds
        if ns.Trashed.Wants(rec.kind) then
            buffEnds, buffNames = ns.Trashed.ScanBuffs(nowC)
            seenBuffIds = {}
        end

        for i = 1, 40 do
            local name, _, _, count, _, duration, expires, _, _, _, spellId = UnitBuff("player", i)
            if not name then break end
            if buffEnds then
                local id = spellId or name
                seenBuffIds[id] = math.max(seenBuffIds[id] or 1, tonumber(count) or 1)
                buffNames[id] = name
                if type(id) == "number" and ns.Trashed.CaptureBuffDesc then ns.Trashed.CaptureBuffDesc(id, i) end
                -- Multiple casters and stacks of the same buff cover one interval.
                local expVal = (expires and expires > 0) and expires or math.huge
                local prevExp = buffEnds[id]
                if not prevExp or expVal > prevExp then buffEnds[id] = expVal end
            end
            local low = name:lower()
            local isMw = (spellId == 53817) or (low == "maelstrom weapon")
            if isMw then
                mwFound = tonumber(count) or 1
            end
            local isBurst = (ns.Locale and ns.Locale.IsBurstSpell(spellId, name)) or (spellId and BURST_SPELL_IDS[spellId] ~= nil) or BURST_NAMES[low] == true
            local isTempProc = isBurst or (type(duration) == "number" and duration > 0 and duration <= 60 and not isMw)
            if isTempProc or spellId == 1063021 or spellId == 201454 or spellId == 1063025 then
                local stacksN = tonumber(count) or 0
                activeBuffNames[#activeBuffNames + 1] = (stacksN > 1) and (name .. "x" .. stacksN) or name
            end
            if isTempProc then
                local key = spellId and ("id:" .. spellId) or ("nm:" .. low)
                seenKeys[key] = true
                if isBurst then
                    runtime.openBursts = runtime.openBursts or {}
                    if not runtime.openBursts[key] then
                        burstChanged = true
                        rec.burstWindows = rec.burstWindows or {}
                        if #rec.burstWindows < MAX_BURST_WINDOWS then
                            local w = { name = name, spellId = spellId, startT = relT, startLog = stamp, statsAtStart = ReadStatScalars() }
                            rec.burstWindows[#rec.burstWindows + 1] = w
                            runtime.openBursts[key] = w
                        end
                    end
                end
                if rec.shaman and runtime.sh then
                    local open = runtime.sh.openProcs[key]
                    if not open then
                        if #rec.shaman.procWindows < MAX_PROC_WINDOWS then
                            local w = {
                                name = name, spellId = spellId, startT = relT, startLog = stamp,
                                duration = Round2(duration), stacks = tonumber(count) or 0,
                            }
                            rec.shaman.procWindows[#rec.shaman.procWindows + 1] = w
                            runtime.sh.openProcs[key] = w
                        end
                    elseif (tonumber(count) or 0) > (open.stacks or 0) then
                        open.stacks = tonumber(count) or 0
                    end
                end
            end
        end
        if buffEnds and ns.Trashed.EndBuffScan then
            ns.Trashed.EndBuffScan(seenBuffIds, nowC)
        end
        runtime.activeBuffList = activeBuffNames

        -- Close ended burst windows
        if runtime.openBursts then
            for key, w in pairs(runtime.openBursts) do
                if not seenKeys[key] then
                    burstChanged = true
                    w.endT = relT
                    w.endLog = stamp
                    runtime.openBursts[key] = nil
                end
            end
        end
        if rec.shaman and runtime.sh then
            for key, w in pairs(runtime.sh.openProcs) do
                if not seenKeys[key] then
                    w.endT = relT
                    w.endLog = stamp
                    runtime.sh.openProcs[key] = nil
                end
            end
            -- Ground-truth MW sync if UNIT_AURA differs from CLEU
            if mwFound ~= nil and mwFound ~= runtime.sh.mwStacks then
                UpdateMaelstromStacks(mwFound, false, nowC, nowC)
            elseif mwFound == nil and (runtime.sh.mwStacks or 0) > 0 then
                UpdateMaelstromStacks(0, false, nowC, nowC)
            end
        end
        if burstChanged then
            CheckMeaningfulStatChange(true)
        end
    end

    local buffSyncHooked = false
    local function EnsureMeterBuffSync()
        if not buffSyncHooked and ns.Trashed and ns.Trashed.SetBuffSync then
            buffSyncHooked = true
            ns.Trashed.SetBuffSync(SyncPlayerAuraWindows)
        end
    end

    local function UpdateShamanCooldownReadiness()
        local rec = activeLogSession
        if not rec or not rec.shaman or not runtime or not runtime.sh or type(GetSpellCooldown) ~= "function" then return end
        local nowC = LogNowClock()
        local sh = rec.shaman
        local rsh = runtime.sh
        local useLocale = (ns.Locale and ns.Locale.SHAMAN_SPELLS) ~= nil
        local list = useLocale and ns.Locale.SHAMAN_SPELLS or SHAMAN_TRACKED_CDS
        for _, entry in ipairs(list) do
            local canon, queryName
            if useLocale then
                if entry.tracked then
                    canon = entry.canon
                    queryName = ns.Locale.ShamanSpellLocalName(entry)
                end
            else
                canon = entry
                queryName = entry
            end
            if canon and queryName then
                local ok, st, dur, en = pcall(GetSpellCooldown, queryName)
                if ok and type(st) == "number" and type(dur) == "number" and en ~= 0 then
                    local prevReady = rsh.cdReadyAt[canon]
                    if st == 0 or dur <= 1.5 then
                        -- Cooldown reset to ready (e.g. proc/echo reset while previously on CD!)
                        if prevReady and prevReady > (nowC + 0.15) then
                            rsh.cdReadyAt[canon] = nowC
                            local cu = sh.cooldownUsage[canon]
                            if not cu then
                                cu = { casts = 0, measuredCasts = 0, totalDelaySec = 0, maxDelaySec = 0, cdResets = 0, cdReductions = 0, samples = {} }
                                sh.cooldownUsage[canon] = cu
                            end
                            cu.cdResets = (cu.cdResets or 0) + 1
                        end
                    elseif st > 0 and dur > 1.5 then
                        local readyAt = st + dur
                        if readyAt > nowC then
                            if prevReady and readyAt < (prevReady - 0.15) then
                                local cu = sh.cooldownUsage[canon]
                                if not cu then
                                    cu = { casts = 0, measuredCasts = 0, totalDelaySec = 0, maxDelaySec = 0, cdResets = 0, cdReductions = 0, samples = {} }
                                    sh.cooldownUsage[canon] = cu
                                end
                                cu.cdReductions = (cu.cdReductions or 0) + 1
                                rsh.cdReadyAt[canon] = readyAt
                            elseif not prevReady or readyAt > prevReady then
                                rsh.cdReadyAt[canon] = readyAt
                            end
                        end
                    end
                end
            end
        end
    end

    local function ClassifyCorrBucket(spellId, spellName)
        if spellId == 1063079 then return "moltenGust" end
        if spellId == 60103 then return "lavaLash" end
        if spellId == 92006 then return "magmaPower" end
        if spellId == 25504 or spellId == 33750 or (type(spellName) == "string" and spellName:lower():find("windfury", 1, true)) then
            return "windfury"
        end
        if type(spellName) == "string" then
            local low = spellName:lower()
            if low == "molten gust" or low:find("molten gust", 1, true) then return "moltenGust" end
            if low == "lava lash" then return "lavaLash" end
            if low == "magma power" then return "magmaPower" end
        end
        return nil
    end

    local function CaptureChainStateSnapshot()
        local nowC = LogNowClock()
        local sc = cleuCache.snap
        if not sc or (nowC - cleuCache.snapAt) >= 0.25 then
            sc = ReadStatScalars()
            cleuCache.snap = sc
            cleuCache.snapAt = nowC
        end
        local buffsCopy = {}
        if runtime and type(runtime.activeBuffList) == "table" then
            for i = 1, math.min(16, #runtime.activeBuffList) do
                buffsCopy[i] = runtime.activeBuffList[i]
            end
        end
        return sc.ap, sc.sp, sc.mainSpeed, sc.offSpeed, buffsCopy
    end

    local function PruneRecentBuffer(buf, curTs, maxAgeSec)
        local cut = curTs - maxAgeSec
        while #buf > 0 and (buf[1].ts or 0) < cut do
            table.remove(buf, 1)
        end
    end

    local function EmitOrphanMagma(sh, um)
        local pm = sh.correlation.lashMagmaPairs
        pm.orphanMagma = pm.orphanMagma + 1
        if #sh.lashChains < MAX_LASH_CHAINS then
            local ap, sp, mhSpd, ohSpd, buffs = CaptureChainStateSnapshot()
            sh.lashChains[#sh.lashChains + 1] = {
                t = um.relT,
                ts = Round3(um.ts),
                logTime = um.logTime,
                source = "orphan_magma_power",
                spellId = 92006,
                targetGuid = um.targetGuid,
                targetName = um.targetName,
                damage = um.damage,
                crit = um.crit,
                missed = um.missed,
                missType = um.missType,
                ambiguous = true,
                ap = ap, sp = sp, mainSpeed = mhSpd, offSpeed = ohSpd, activeBuffs = buffs,
            }
        else
            sh.lashChainsDropped = (sh.lashChainsDropped or 0) + 1
        end
    end

    local function FlushAgedUnmatchedMagma(sh, rsh, curTs, maxAgeSec)
        if not sh or not rsh or not rsh.recentUnmatchedMagma then return end
        local cut = curTs - maxAgeSec
        while #rsh.recentUnmatchedMagma > 0 and (rsh.recentUnmatchedMagma[1].ts or 0) < cut do
            local um = table.remove(rsh.recentUnmatchedMagma, 1)
            EmitOrphanMagma(sh, um)
        end
    end

    local function AttachMagmaHitToChain(sh, chain, sourceKind, hitRec)
        local pm = sh.correlation.lashMagmaPairs
        local wasEmpty = (#chain.magmaHits == 0)
        chain.magmaHits[#chain.magmaHits + 1] = hitRec
        chain.magmaHitCount = #chain.magmaHits
        chain.magmaTotalDamage = (chain.magmaTotalDamage or 0) + (hitRec.damage or 0)
        -- Keep chain.magma pointing to primary-target hit (or first hit if only secondary targets hit)
        if not chain.magma or (hitRec.isPrimaryTarget and not chain.magma.isPrimaryTarget) then
            chain.magma = hitRec
        end
        pm.totalMagmaHits = (pm.totalMagmaHits or 0) + 1
        if wasEmpty then
            pm.total = pm.total + 1
            if sourceKind == "molten_gust" then pm.fromMoltenGust = pm.fromMoltenGust + 1
            else pm.fromDirectLash = pm.fromDirectLash + 1 end
        else
            pm.secondaryHits = (pm.secondaryHits or 0) + 1
            pm.secondaryDamage = (pm.secondaryDamage or 0) + (hitRec.damage or 0)
        end
        if hitRec.ambiguous then pm.ambiguous = pm.ambiguous + 1 end
        if math.abs(hitRec.dtMs or 999) <= 3 then pm.within3ms = pm.within3ms + 1 end
    end

    local function RecordLashChainFromLand(sh, rsh, sourceKind, spellId, dstGUID, dstName, ts, relT, stamp, amt, isCrit, isMiss, missType)
        local ap, sp, mhSpd, ohSpd, buffs = CaptureChainStateSnapshot()
        PruneRecentBuffer(rsh.recentWf, ts, 0.06)
        local wfCount, wfDmg, wfCrits, wfMisses, wfMinDt = 0, 0, 0, 0, nil
        for _, wf in ipairs(rsh.recentWf) do
            local dtMs = math.floor((ts - wf.ts) * 1000 + 0.5)
            if dtMs >= 0 and dtMs <= WF_LASH_WINDOW_MS and (not dstGUID or not wf.targetGuid or wf.targetGuid == dstGUID) then
                wfCount = wfCount + 1
                wfDmg = wfDmg + (wf.damage or 0)
                if wf.crit then wfCrits = wfCrits + 1 end
                if wf.missed then wfMisses = wfMisses + 1 end
                if wfMinDt == nil or dtMs < wfMinDt then wfMinDt = dtMs end
            end
        end
        local wfLink = nil
        if wfCount > 0 then
            wfLink = {
                count = wfCount,
                dtMs = wfMinDt,
                damage = wfDmg,
                crits = wfCrits,
                misses = wfMisses,
                ambiguous = wfCount > 1,
            }
            if sourceKind == "molten_gust" then
                local p = sh.correlation.wfMoltenGustPairs
                p.total = p.total + 1
                if wfCount > 1 then p.ambiguous = p.ambiguous + 1 end
                if wfMinDt > (p.maxDtMs or 0) then p.maxDtMs = wfMinDt end
            end
        end
        local chain = {
            t = relT,
            ts = Round3(ts),
            logTime = stamp,
            source = sourceKind,
            spellId = spellId,
            targetGuid = dstGUID,
            targetName = dstName,
            damage = amt,
            crit = isCrit == true,
            missed = isMiss == true,
            missType = missType,
            wf = wfLink,
            magma = nil,
            magmaHits = {},
            magmaHitCount = 0,
            magmaTotalDamage = 0,
            ap = ap,
            sp = sp,
            mainSpeed = mhSpd,
            offSpeed = ohSpd,
            activeBuffs = buffs,
        }
        if #sh.lashChains < MAX_LASH_CHAINS then
            sh.lashChains[#sh.lashChains + 1] = chain
        else
            sh.lashChainsDropped = (sh.lashChainsDropped or 0) + 1
        end
        rsh.recentLashChains[#rsh.recentLashChains + 1] = { ts = ts, targetGuid = dstGUID, chain = chain, source = sourceKind }
        PruneRecentBuffer(rsh.recentLashChains, ts, 0.08)

        -- Attach any out-of-order Magma Power hits that landed within window right before this Lash
        FlushAgedUnmatchedMagma(sh, rsh, ts, 0.05)
        for i = #rsh.recentUnmatchedMagma, 1, -1 do
            local um = rsh.recentUnmatchedMagma[i]
            local dtMs = math.floor((ts - um.ts) * 1000 + 0.5)
            if dtMs >= 0 and dtMs <= LASH_MAGMA_WINDOW_MS then
                AttachMagmaHitToChain(sh, chain, sourceKind, {
                    spellId = 92006,
                    dtMs = -dtMs,
                    damage = um.damage,
                    crit = um.crit,
                    missed = um.missed,
                    missType = um.missType,
                    targetGuid = um.targetGuid,
                    targetName = um.targetName,
                    isPrimaryTarget = (not dstGUID or not um.targetGuid or um.targetGuid == dstGUID),
                    ambiguous = false,
                })
                table.remove(rsh.recentUnmatchedMagma, i)
            end
        end
        return chain
    end

    local function LinkMagmaPowerToLash(sh, rsh, dstGUID, dstName, ts, relT, stamp, amt, isCrit, isMiss, missType)
        PruneRecentBuffer(rsh.recentLashChains, ts, 0.08)
        FlushAgedUnmatchedMagma(sh, rsh, ts, 0.05)
        -- Magma Power (92006) is an AoE cleave that hits primary + secondary targets from a SINGLE Lash!
        -- Therefore NEVER skip chains that already have a Magma hit — attach all cleave hits to chain.magmaHits.
        local cands = {}
        for _, entry in ipairs(rsh.recentLashChains) do
            local dtMs = math.floor((ts - entry.ts) * 1000 + 0.5)
            if dtMs >= 0 and dtMs <= LASH_MAGMA_WINDOW_MS then
                local sameT = (not dstGUID or not entry.targetGuid or entry.targetGuid == dstGUID)
                cands[#cands + 1] = { entry = entry, dtMs = dtMs, sameT = sameT }
            end
        end
        if #cands > 0 then
            -- If multiple distinct Lash chains landed in window, prefer same-target chain without a primary Magma hit,
            -- otherwise nearest in time (preserving ambiguity flag when >1 distinct Lash chains overlap!).
            local distinctCount = #cands
            local sameList = {}
            for _, c in ipairs(cands) do if c.sameT then sameList[#sameList + 1] = c end end
            local pool = (#sameList > 0) and sameList or cands
            table.sort(pool, function(a, b)
                if a.dtMs ~= b.dtMs then return a.dtMs < b.dtMs end
                return (#a.entry.chain.magmaHits) < (#b.entry.chain.magmaHits)
            end)
            local best = pool[1]
            local isAmb = distinctCount > 1
            AttachMagmaHitToChain(sh, best.entry.chain, best.entry.source, {
                spellId = 92006,
                dtMs = best.dtMs,
                damage = amt,
                crit = isCrit == true,
                missed = isMiss == true,
                missType = missType,
                targetGuid = dstGUID,
                targetName = dstName,
                isPrimaryTarget = best.sameT,
                ambiguous = isAmb,
                candidateCount = isAmb and distinctCount or nil,
            })
        else
            rsh.recentUnmatchedMagma[#rsh.recentUnmatchedMagma + 1] = {
                ts = ts, relT = relT, logTime = stamp, targetGuid = dstGUID, targetName = dstName,
                damage = amt, crit = isCrit == true, missed = isMiss == true, missType = missType,
            }
        end
    end

    local function FlushOrphanMagma(sh, rsh)
        if not sh or not rsh then return end
        for _, um in ipairs(rsh.recentUnmatchedMagma or {}) do
            EmitOrphanMagma(sh, um)
        end
        rsh.recentUnmatchedMagma = {}
        local unmatchedLash = 0
        for _, ch in ipairs(sh.lashChains) do
            if (ch.source == "lava_lash" or ch.source == "molten_gust") and (ch.magmaHitCount or 0) == 0 then
                unmatchedLash = unmatchedLash + 1
            end
        end
        sh.correlation.lashMagmaPairs.lashWithoutMagma = unmatchedLash
    end

    local function TouchTargetSpan(dstGUID, dstName, relT, died)
        if not runtime or not dstGUID then return end
        runtime.targetSpans = runtime.targetSpans or {}
        local sp = runtime.targetSpans[dstGUID]
        if not sp then
            if (runtime.targetSpanCount or 0) >= 80 then return end
            sp = { name = dstName or dstGUID, firstSeenT = relT, lastSeenT = relT, diedAtT = nil }
            runtime.targetSpans[dstGUID] = sp
            runtime.targetSpanCount = (runtime.targetSpanCount or 0) + 1
        else
            if relT < sp.firstSeenT then sp.firstSeenT = relT end
            if relT > sp.lastSeenT then sp.lastSeenT = relT end
            if dstName and not sp.name then sp.name = dstName end
        end
        if died and not sp.diedAtT then
            sp.diedAtT = relT
        end
    end

    local function HandleCombatLogEvent(...)
        local tsArg, subEvent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20 = ...

        -- Fast classification before any clock/date/Round2 work.
        local dmgAmt = nil
        if subEvent == "SWING_DAMAGE" then
            dmgAmt = tonumber(a9) or 0
        elseif subEvent == "SPELL_DAMAGE" or subEvent == "SPELL_PERIODIC_DAMAGE"
            or subEvent == "RANGE_DAMAGE" or subEvent == "DAMAGE_SHIELD" or subEvent == "DAMAGE_SPLIT" then
            dmgAmt = tonumber(a12) or 0
        end
        -- Recover signed 32-bit integer wraparound if a single hit exceeds 2,147,483,647.
        if dmgAmt and dmgAmt < 0 then dmgAmt = dmgAmt + 4294967296 end
        if not activeLogSession then
            -- The opening hit can arrive before PLAYER_REGEN_DISABLED. Ignore bystanders.
            if not dmgAmt or dmgAmt <= 0 then return end
            local me = UnitGUID and UnitGUID("player")
            local affiliated = srcFlags and srcFlags % 8 ~= 0 and
                (HasFlag(srcFlags, 0x400) or HasFlag(srcFlags, 0x1000) or HasFlag(srcFlags, 0x2000))
            if not (me and (srcGUID == me or dstGUID == me) or affiliated) then return end
            AutoCombatLog.Sync(lastSnap, true)
        end
        local rec = activeLogSession
        if not rec or not runtime then return end
        local healing = subEvent == "SPELL_HEAL" or subEvent == "SPELL_PERIODIC_HEAL"
        local environmental = subEvent == "ENVIRONMENTAL_DAMAGE"
        local amount = dmgAmt or (healing and tonumber(a12)) or (environmental and tonumber(a10))
        if amount and amount < 0 then amount = amount + 4294967296 end
        if amount and rec.kind == "trial" and rec.phase ~= TRIAL_PHASE_RUNNING and not runtime.cutoffReached then return end

        local summon = subEvent == "SPELL_SUMMON" or subEvent == "SPELL_CREATE"
        local ready = rec.kind ~= "trial" or rec.phase == TRIAL_PHASE_RUNNING
        local utility = subEvent == "SPELL_INTERRUPT" or subEvent == "SPELL_DISPEL" or subEvent == "SPELL_STOLEN"
        local deathEv = subEvent == "UNIT_DIED" or subEvent == "UNIT_DESTROYED"
        local playerGUID = runtime.playerGUID or (type(UnitGUID) == "function" and UnitGUID("player")) or nil
        if playerGUID then runtime.playerGUID = playerGUID end
        local fromFriendlySrc = srcGUID ~= nil and ((playerGUID and srcGUID == playerGUID) or (srcFlags and srcFlags % 8 ~= 0))
        local toFriendlyDst = dstGUID ~= nil and ((playerGUID and dstGUID == playerGUID) or (dstFlags and dstFlags % 8 ~= 0))
        local isAura = subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" or subEvent == "SPELL_AURA_REMOVED"
            or subEvent == "SPELL_AURA_APPLIED_DOSE" or subEvent == "SPELL_AURA_REMOVED_DOSE"
            or subEvent == "SPELL_AURA_BROKEN" or subEvent == "SPELL_AURA_BROKEN_SPELL"
        local isShieldAura = isAura and toFriendlyDst and ready and not runtime.cutoffReached
        local wantAura = isAura and ready and not runtime.cutoffReached and ns.Trashed.Aura ~= nil and (fromFriendlySrc or toFriendlyDst)
        local isCastSuccess = subEvent == "SPELL_CAST_SUCCESS"
        local isResource = (subEvent == "SPELL_ENERGIZE" or subEvent == "SPELL_PERIODIC_ENERGIZE"
            or subEvent == "SPELL_LEECH" or subEvent == "SPELL_PERIODIC_LEECH")
            and (fromFriendlySrc or toFriendlyDst)
        local wantCast = isCastSuccess and ready and not runtime.cutoffReached and ns.Trashed.Cast ~= nil and (
            fromFriendlySrc
            or (srcFlags and HasFlag(srcFlags, 0x40) and HasFlag(srcFlags, 0x800)
                and (runtime.combatStartClock ~= nil or toFriendlyDst or (rec.kind == "trial" and rec.phase == TRIAL_PHASE_RUNNING)))
        )
        local isMissEvent = subEvent == "SWING_MISSED" or subEvent == "SPELL_MISSED" or subEvent == "SPELL_PERIODIC_MISSED"
            or subEvent == "RANGE_MISSED" or subEvent == "DAMAGE_SHIELD_MISSED" or subEvent == "ENVIRONMENTAL_MISSED"
        local missed = playerGUID and srcGUID == playerGUID and (subEvent == "SWING_MISSED" or subEvent == "SPELL_MISSED"
            or subEvent == "RANGE_MISSED" or subEvent == "SPELL_PERIODIC_MISSED")
        local resisted, blocked, absorbed, missType
        if not healing and (dmgAmt or environmental or isMissEvent or subEvent == "SPELL_ABSORBED") then
            if subEvent == "SWING_DAMAGE" then resisted, blocked, absorbed = cleuCache.UnwrapAux(a12, true), cleuCache.UnwrapAux(a13), cleuCache.UnwrapAux(a14)
            elseif environmental then resisted, blocked, absorbed = cleuCache.UnwrapAux(a13, true), cleuCache.UnwrapAux(a14), cleuCache.UnwrapAux(a15)
            elseif dmgAmt then resisted, blocked, absorbed = cleuCache.UnwrapAux(a15, true), cleuCache.UnwrapAux(a16), cleuCache.UnwrapAux(a17)
            -- WoD+ SPELL_ABSORBED does not exist on stock 3.3.5a; kept as a harmless fallback for custom servers.
            elseif subEvent == "SPELL_ABSORBED" then absorbed = cleuCache.UnwrapAux(a14) or cleuCache.UnwrapAux(a12)
            elseif isMissEvent then
                local reason, amtMissed = a12, a13
                if subEvent == "SWING_MISSED" then reason, amtMissed = a9, a10
                elseif subEvent == "ENVIRONMENTAL_MISSED" then reason, amtMissed = a10, a11 end
                missType = reason
                if reason == "ABSORB" then absorbed = cleuCache.UnwrapAux(amtMissed)
                elseif reason == "BLOCK" then blocked = cleuCache.UnwrapAux(amtMissed)
                elseif reason == "RESIST" then resisted = cleuCache.UnwrapAux(amtMissed, true) end
            end
        end
        local toFriendlyMiss = toFriendlyDst and (missType == "MISS" or missType == "DODGE" or missType == "PARRY"
            or missType == "IMMUNE" or missType == "DEFLECT" or missType == "EVADE" or missType == "BLOCK" or missType == "RESIST")
        local prevented = not amount and (absorbed or blocked or resisted or toFriendlyMiss)
        local isProcSig = ready and not runtime.cutoffReached and playerGUID and srcGUID == playerGUID
            and (isCastSuccess or (a12 == "DEBUFF" and (subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH")))
            and type(a9) == "number" and a9 >= 100000
        -- Fast-return when nothing cares about this CLEU event (avoids date()/FormatCombatLogStamp()/Round2()).
        if not amount and not summon and not missed and not prevented and not utility and not deathEv
            and not isProcSig and not isShieldAura and not wantCast and not wantAura and not isResource
            and not (rec.shaman and runtime.sh) then
            return
        end
        if runtime.cutoffReached and not dmgAmt then return end

        local nowC = LogNowClock()
        local ts = (type(tsArg) == "number" and tsArg > 0) and tsArg or nowC
        local relT, stamp

        local wantMeter = ns.Trashed.Wants(rec.kind)
        if wantMeter and ready and not runtime.cutoffReached then
            if isShieldAura and ns.Trashed.ShieldAura then
                ns.Trashed.ShieldAura(nowC, subEvent, srcGUID, srcName, srcFlags, dstGUID, a9, a10)
            end
            if wantAura then
                ns.Trashed.Aura(rec, nowC, subEvent, playerGUID, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a9, a10, a12, runtime.sessionStartClock, a13)
            end
            if wantCast then
                ns.Trashed.Cast(rec, nowC, playerGUID, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a9, a10, runtime.sessionStartClock)
            end
            if isResource and ns.Trashed.Resource then
                local resAmt = (subEvent == "SPELL_LEECH" or subEvent == "SPELL_PERIODIC_LEECH")
                    and (tonumber(a14) or 0) or (tonumber(a12) or 0)
                if resAmt <= -1000000 then resAmt = resAmt + 4294967296 end
                local resPower = tonumber(a13)
                if resAmt > 0 and resPower ~= nil then
                    ns.Trashed.Resource(rec, nowC, playerGUID, subEvent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a9, a10, resAmt, resPower, runtime.sessionStartClock)
                end
            end
            if healing and not toFriendlyDst and ns.Trashed.EnemyHeal and amount and amount > 0 then
                ns.Trashed.EnemyHeal(nowC, dstGUID, amount)
            end
        end
        if isResource then return end
        local metered = not runtime.cutoffReached and (summon or ready and (amount or missed or prevented or utility
            or deathEv)) and wantMeter
        local personal
        if metered then
            if subEvent == "UNIT_DIED" and dstGUID and ((playerGUID and dstGUID == playerGUID) or (dstFlags and dstFlags % 8 ~= 0 and HasFlag(dstFlags, 0x400))) then
                ns.Trashed.Death(rec, nowC, dstGUID, dstName, dstFlags)
            end
            local id, spell, excess, crit, school = a9, a10, a13, a18
            if subEvent == "SWING_DAMAGE" then
                id, spell, excess, crit, school = 1, "Melee", a10, a15, tonumber(a11) or 1
                cleuExtra.glancing = (a16 == true or a16 == 1)
                cleuExtra.crushing = (a17 == true or a17 == 1)
            elseif subEvent == "SWING_MISSED" then
                id, spell, excess, crit, school = 1, "Melee", nil, nil, 1
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            elseif environmental then
                spell, excess, crit, school = a9, a11, a16, tonumber(a12)
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            elseif subEvent == "ENVIRONMENTAL_MISSED" then
                spell, excess, crit, school = a9, nil, nil, nil
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            elseif isMissEvent then
                excess, crit, school = nil, nil, tonumber(a11)
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            elseif healing then
                crit, school, absorbed = a15, tonumber(a11), cleuCache.UnwrapAux(a14)
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            elseif dmgAmt then
                -- The damage school can differ from the casting school.
                school = tonumber(a14)
                if not school or school == 0 then school = tonumber(a11) end
                cleuExtra.glancing = (a19 == true or a19 == 1)
                cleuExtra.crushing = (a20 == true or a20 == 1)
            else
                cleuExtra.glancing, cleuExtra.crushing = nil, nil
            end
            personal = ns.Trashed.Event(rec, nowC, runtime.combatStartClock, playerGUID, subEvent,
                srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, id, spell, amount, excess, crit, healing, school,
                runtime.sessionStartClock, ts, resisted, blocked, absorbed, utility and a12, utility and a13, runtime.lastStatScalars, missType, cleuExtra)
        elseif isProcSig and wantMeter then
            ns.Trashed.ProcSignal(a9, a10, ts, isCastSuccess and "casts" or "auras", nowC - runtime.sessionStartClock)
        end
        if dmgAmt and dmgAmt > 0 and rec.damageTotals then
            local fromPlayerDmg = (playerGUID ~= nil and srcGUID == playerGUID)
            if not metered then
                local wolves = runtime.sh and runtime.sh.wolvesByGuid
                local owned = (wolves and wolves[srcGUID]) or (HasFlag(srcFlags, 0x0001)
                    and (HasFlag(srcFlags, 0x1000) or HasFlag(srcFlags, 0x2000) or HasFlag(srcFlags, 0x0800)))
                personal = (fromPlayerDmg or owned) and srcGUID ~= dstGUID and dstGUID ~= playerGUID
                    and not (wolves and wolves[dstGUID]) and not HasFlag(dstFlags, 0x0010)
            end
            if personal then
                local dt = rec.damageTotals
                if runtime.cutoffReached then
                    dt.postCutoffTotal = dt.postCutoffTotal + dmgAmt
                    dt.postCutoffEvents = dt.postCutoffEvents + 1
                else
                    relT = relT or Round2(nowC - (runtime.sessionStartClock or nowC))
                    stamp = stamp or FormatCombatLogStamp(LogNowEpoch())
                    dt.total = dt.total + dmgAmt
                    if fromPlayerDmg then dt.player = dt.player + dmgAmt
                    else dt.petAndGuardian = dt.petAndGuardian + dmgAmt end
                    dt.events = dt.events + 1
                    if not dt.firstDamageT then
                        dt.firstDamageT = relT
                        dt.firstDamageLog = stamp
                    end
                    dt.lastDamageT = relT
                    dt.lastDamageLog = stamp
                    TouchTargetSpan(dstGUID, dstName, relT, false)
                end
            end
        end

        -- Freeze Trial telemetry after server RESULT cutoff (post-timer events never pollute Trial metrics!)
        if runtime.cutoffReached then return end

        -- 1) Solo farming survivability accumulation (destGUID == playerGUID)
        if rec.farming and playerGUID and dstGUID == playerGUID then
            local surv = rec.farming.survivability
            if dmgAmt or environmental then
                surv.damageTaken = surv.damageTaken + (amount or 0)
                local absFarm = a17
                if subEvent == "SWING_DAMAGE" then absFarm = a14
                elseif environmental then absFarm = a15 end
                surv.absorbed = surv.absorbed + (cleuCache.UnwrapAux(absFarm) or 0)
            -- WoD+ SPELL_ABSORBED fallback for custom servers.
            elseif subEvent == "SPELL_ABSORBED" then
                surv.absorbed = surv.absorbed + (cleuCache.UnwrapAux(a14) or cleuCache.UnwrapAux(a12) or 0)
            elseif healing then
                local over = math.min(amount or 0, math.max(0, cleuCache.UnwrapAux(a13) or 0))
                surv.healingReceived = surv.healingReceived + (amount or 0) - over
                surv.overhealing = surv.overhealing + over
                surv.absorbed = surv.absorbed + (cleuCache.UnwrapAux(a14) or 0)
            end
        end

        -- 2) Enhancement Shaman telemetry (lightweight, bounded, no full raw log duplication)
        local sh = rec.shaman
        local rsh = runtime.sh
        if not sh or not rsh then return end
        local fromPlayer = (playerGUID ~= nil and srcGUID == playerGUID)
        local wolfRec = srcGUID and rsh.wolvesByGuid[srcGUID] or nil
        -- Early fast-return for irrelevant raid events not involving player, wolves, or tracked Shaman debuffs/targets.
        if not fromPlayer and not (playerGUID and dstGUID == playerGUID) and not wolfRec then
            local relevant = false
            if isAura then
                if a9 == 49233 or a9 == 17364 or a9 == 201453 or a9 == 201454 then
                    relevant = true
                elseif ns.Locale and (ns.Locale.IsShamanSpell("Flame Shock", a9, a10) or ns.Locale.IsShamanSpell("Stormstrike", a9, a10)) then
                    relevant = true
                elseif type(a10) == "string" then
                    local lowA = cleuCache.Lower(a10)
                    relevant = (lowA == "marked prey") or (not ns.Locale and (lowA == "flame shock" or lowA == "stormstrike"))
                end
            elseif deathEv then
                relevant = dstGUID ~= nil and (rsh.wolvesByGuid[dstGUID] ~= nil or rsh.markedTargets[dstGUID] ~= nil
                    or (runtime.targetSpans and runtime.targetSpans[dstGUID] ~= nil))
            elseif subEvent == "SWING_DAMAGE" or subEvent == "SWING_MISSED" then
                relevant = (ns.Locale and ns.Locale.IsSpiritWolf(srcGUID, srcName))
                    or (type(srcName) == "string" and cleuCache.Lower(srcName):find("spirit wolf", 1, true) ~= nil)
            end
            if not relevant then return end
        end
        relT = relT or Round2(nowC - (runtime.sessionStartClock or nowC))
        stamp = stamp or FormatCombatLogStamp(LogNowEpoch())

        -- Resolve any pending MW refresh > 25ms old before handling current event
        FlushPendingMwRefresh(false, ts)

        -- Track wolf GUID liveness & activity (also catch any wolf acting before summon was seen)
        if not fromPlayer and not wolfRec and srcGUID
            and ((ns.Locale and ns.Locale.IsSpiritWolf(srcGUID, srcName))
                or (type(srcName) == "string" and cleuCache.Lower(srcName):find("spirit wolf", 1, true)))
            and (not srcFlags or HasFlag(srcFlags, 0x0001) or HasFlag(srcFlags, 0x1000)) then
            wolfRec = RegisterWolfGuid(srcGUID, srcName, relT, stamp, false)
        end
        if wolfRec then
            if not wolfRec.firstActiveT then wolfRec.firstActiveT = relT end
            wolfRec.lastActiveT = relT
            wolfRec.lastActiveLog = stamp
            if wolfRec._evicted then
                wolfRec._evicted = nil
                wolfRec.despawnedAtT = nil
                wolfRec.despawnReason = nil
                wolfRec.despawnInferred = false
            end
            if subEvent == "SWING_DAMAGE" then
                wolfRec.swings = wolfRec.swings + 1
                wolfRec.hits = wolfRec.hits + 1
                wolfRec.damage = wolfRec.damage + (dmgAmt or 0)
            elseif subEvent == "SWING_MISSED" then
                wolfRec.swings = wolfRec.swings + 1
                wolfRec.misses = wolfRec.misses + 1
            elseif subEvent == "SPELL_HEAL" and a9 == 58879 then
                wolfRec.heals = wolfRec.heals + 1
            end
        end

        -- Player white swing counts (denominator for Windfury proc rate)
        if fromPlayer and (subEvent == "SWING_DAMAGE" or subEvent == "SWING_MISSED") then
            local wfP = sh.windfuryProcs
            wfP.totalWhiteSwings = wfP.totalWhiteSwings + 1
            if subEvent == "SWING_DAMAGE" then wfP.swingHits = wfP.swingHits + 1
            else wfP.swingMisses = wfP.swingMisses + 1 end
        end

        -- Aura tracking: Flame Shock, Stormstrike, Maelstrom Weapon, Stormcharge, Feral Spirit (Ghost Pack), Marked Prey
        if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" or subEvent == "SPELL_AURA_REMOVED" then
            local spellId, spellName = a9, a10
            local isFS = (spellId == 49233)
            local isSS = (not isFS) and (spellId == 17364)
            local low
            if not isFS and not isSS and spellId ~= 53817 and spellId ~= 1063021 and spellId ~= 1063071 and spellId ~= 201453 and spellId ~= 201454 then
                if ns.Locale then
                    isFS = ns.Locale.IsShamanSpell("Flame Shock", spellId, spellName)
                    if not isFS then
                        isSS = ns.Locale.IsShamanSpell("Stormstrike", spellId, spellName)
                    end
                end
                if not isFS and not isSS then
                    low = cleuCache.Lower(spellName)
                    isFS = (low == "flame shock")
                    isSS = (low == "stormstrike")
                end
            end
            if isFS or isSS then
                local key = isFS and "flameShock" or "stormstrike"
                local evKind = (subEvent == "SPELL_AURA_APPLIED" and "apply")
                    or (subEvent == "SPELL_AURA_REFRESH" and "refresh")
                    or "remove"
                local sum = sh.auraSummary[key]
                if evKind == "apply" then sum.applies = sum.applies + 1
                elseif evKind == "refresh" then sum.refreshes = sum.refreshes + 1
                else sum.removes = sum.removes + 1 end
                TrackDebuffUptime(key, evKind, dstGUID, dstName, relT)
                TouchTargetSpan(dstGUID, dstName, relT, false)
                if #sh.auraEvents < MAX_AURA_EVENTS then
                    sh.auraEvents[#sh.auraEvents + 1] = {
                        t = relT, logTime = stamp, spellId = spellId, spell = spellName,
                        ev = evKind, srcGuid = srcGUID, srcName = srcName,
                        dstGuid = dstGUID, dstName = dstName,
                    }
                end
            elseif playerGUID and dstGUID == playerGUID and (spellId == 53817 or (low == "maelstrom weapon")) then
                if subEvent == "SPELL_AURA_APPLIED" then
                    UpdateMaelstromStacks(1, false, nowC, ts)
                elseif subEvent == "SPELL_AURA_REFRESH" then
                    UpdateMaelstromStacks(math.max(1, rsh.mwStacks or 1), true, nowC, ts)
                elseif subEvent == "SPELL_AURA_REMOVED" then
                    UpdateMaelstromStacks(0, false, nowC, ts)
                end
            elseif playerGUID and dstGUID == playerGUID and (spellId == 1063021 or (low == "stormcharge")) then
                local sc = sh.stormcharge
                if subEvent == "SPELL_AURA_APPLIED" then
                    sc.applies = sc.applies + 1
                    rsh.stormchargeStacks = 1
                    if 1 > sc.maxObservedStacks then sc.maxObservedStacks = 1 end
                    NoteStormchargeOrSkyfall(ts)
                elseif subEvent == "SPELL_AURA_REFRESH" then
                    NoteStormchargeOrSkyfall(ts)
                elseif subEvent == "SPELL_AURA_REMOVED" then
                    sc.removes = sc.removes + 1
                    rsh.stormchargeStacks = 0
                end
            elseif playerGUID and dstGUID == playerGUID and (spellId == 1063071 or (subEvent == "SPELL_AURA_REFRESH" and spellId ~= 201453 and spellId ~= 201454 and (low == "feral spirit" or (ns.Locale and ns.Locale.IsShamanSpell("Feral Spirit", spellId, spellName))))) then
                if subEvent == "SPELL_AURA_REFRESH" then
                    sh.wolves.ghostPackExtensions = (sh.wolves.ghostPackExtensions or 0) + 1
                    for _, g in ipairs(GetActiveWolfGuids(relT)) do
                        local w = rsh.wolvesByGuid[g]
                        if w then
                            w.durationExtended = true
                            w.extensionCount = (w.extensionCount or 0) + 1
                        end
                    end
                end
            elseif spellId == 201453 or spellId == 201454 or (low == "marked prey") then
                local mp = sh.stormfang.markedPrey
                if playerGUID and dstGUID == playerGUID then
                    if subEvent == "SPELL_AURA_APPLIED" then
                        mp.playerApplied = mp.playerApplied + 1
                        rsh.markedPreyStacks = 1
                        if 1 > mp.maxPlayerStacks then mp.maxPlayerStacks = 1 end
                    elseif subEvent == "SPELL_AURA_REFRESH" then
                        mp.playerRefreshes = mp.playerRefreshes + 1
                    elseif subEvent == "SPELL_AURA_REMOVED" then
                        rsh.markedPreyStacks = 0
                    end
                elseif dstGUID then
                    if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" then
                        if subEvent == "SPELL_AURA_APPLIED" then mp.targetApplied = mp.targetApplied + 1 end
                        rsh.markedTargets[dstGUID] = true
                    elseif subEvent == "SPELL_AURA_REMOVED" then
                        mp.targetRemoved = mp.targetRemoved + 1
                        rsh.markedTargets[dstGUID] = nil
                    end
                end
            end
        elseif (subEvent == "SPELL_AURA_APPLIED_DOSE" or subEvent == "SPELL_AURA_REMOVED_DOSE")
            and playerGUID and dstGUID == playerGUID then
            local spellId, spellName, stacks = a9, a10, tonumber(a13) or 0
            local low = cleuCache.Lower(spellName)
            if spellId == 53817 or low == "maelstrom weapon" then
                UpdateMaelstromStacks(stacks, subEvent == "SPELL_AURA_APPLIED_DOSE", nowC, ts)
            elseif spellId == 1063021 or low == "stormcharge" then
                local sc = sh.stormcharge
                if subEvent == "SPELL_AURA_APPLIED_DOSE" then
                    sc.doseGains = sc.doseGains + 1
                    if stacks >= 5 then sc.maxStacksReached = sc.maxStacksReached + 1 end
                    NoteStormchargeOrSkyfall(ts)
                end
                rsh.stormchargeStacks = stacks
                if stacks > sc.maxObservedStacks then sc.maxObservedStacks = stacks end
            elseif spellId == 201454 or low == "marked prey" then
                rsh.markedPreyStacks = stacks
                if stacks > sh.stormfang.markedPrey.maxPlayerStacks then
                    sh.stormfang.markedPrey.maxPlayerStacks = stacks
                end
            end
        elseif subEvent == "SPELL_CAST_SUCCESS" and fromPlayer then
            local spellId, spellName = a9, a10
            local low, canon
            rsh.lastCastSpellName = spellName
            rsh.lastCastSpellTs = ts
            if spellId == 60103 then
                rsh.lastLavaLashClock = nowC
                canon = "Lava Lash"
            elseif spellId == 49238 then
                local lb = sh.lightningBolt
                lb.casts = lb.casts + 1
                if (rsh.mwStacks or 0) >= 5 then lb.castsAt5Stacks = lb.castsAt5Stacks + 1
                else lb.castsUnder5Stacks = lb.castsUnder5Stacks + 1 end
            else
                if spellId == 49233 then canon = "Flame Shock"
                elseif spellId == 17364 then canon = "Stormstrike"
                elseif spellId == 49231 then canon = "Earth Shock"
                elseif spellId == 51533 then canon = "Feral Spirit"
                elseif spellId == 30823 then canon = "Shamanistic Rage"
                elseif spellId == 2894 then canon = "Fire Elemental Totem"
                elseif spellId == 32182 then canon = "Heroism"
                elseif spellId == 2825 then canon = "Bloodlust"
                else
                    low = cleuCache.Lower(spellName)
                    if (ns.Locale and ns.Locale.IsShamanSpell("Lava Lash", spellId, spellName)) or low == "lava lash" then
                        rsh.lastLavaLashClock = nowC
                    elseif (ns.Locale and ns.Locale.IsShamanSpell("Lightning Bolt", spellId, spellName)) or low == "lightning bolt" then
                        local lb = sh.lightningBolt
                        lb.casts = lb.casts + 1
                        if (rsh.mwStacks or 0) >= 5 then lb.castsAt5Stacks = lb.castsAt5Stacks + 1
                        else lb.castsUnder5Stacks = lb.castsUnder5Stacks + 1 end
                    else
                        local imbueCanon = nil
                        if ns.Locale and ns.Locale.ImbueFromSpell then
                            imbueCanon = ns.Locale.ImbueFromSpell(spellId, spellName)
                        elseif low == "windfury weapon" or low == "flametongue weapon" or low == "frostbrand weapon"
                            or low == "earthliving weapon" or low == "rockbiter weapon" then
                            imbueCanon = MatchKnownImbueText(spellName)
                        end
                        if imbueCanon then
                            if not rsh.lastCastImbues.mainHand then rsh.lastCastImbues.mainHand = imbueCanon
                            else rsh.lastCastImbues.offHand = imbueCanon end
                        end
                    end
                    canon = (ns.Locale and ns.Locale.ShamanTrackedCanon(spellId, spellName)) or SHAMAN_TRACKED_CD_SET[low]
                end
            end
            if canon then
                local cu = sh.cooldownUsage[canon]
                if not cu then
                    cu = { casts = 0, measuredCasts = 0, totalDelaySec = 0, maxDelaySec = 0, cdResets = 0, cdReductions = 0, samples = {} }
                    sh.cooldownUsage[canon] = cu
                end
                cu.casts = cu.casts + 1
                local readyAt = rsh.cdReadyAt[canon]
                if readyAt then
                    local delay = math.max(0, Round2(nowC - readyAt))
                    cu.measuredCasts = cu.measuredCasts + 1
                    cu.totalDelaySec = Round2((cu.totalDelaySec or 0) + delay)
                    if delay > (cu.maxDelaySec or 0) then cu.maxDelaySec = delay end
                    if #cu.samples < MAX_CD_SAMPLES then
                        cu.samples[#cu.samples + 1] = { t = relT, delaySec = delay }
                    end
                    rsh.cdReadyAt[canon] = nil
                end
            end
        elseif subEvent == "SPELL_SUMMON" and fromPlayer then
            local spellId, spellName = a9, a10
            local lowS = cleuCache.Lower(spellName)
            local lowD = cleuCache.Lower(dstName)
            if spellId == 51533 or (ns.Locale and (ns.Locale.IsShamanSpell("Feral Spirit", spellId, spellName) or ns.Locale.IsSpiritWolf(dstGUID, dstName)))
                or lowS:find("feral spirit", 1, true) or lowD:find("spirit wolf", 1, true) then
                RegisterWolfGuid(dstGUID, dstName, relT, stamp, true)
            end
        elseif (subEvent == "UNIT_DIED" or subEvent == "UNIT_DESTROYED") and dstGUID then
            TouchTargetSpan(dstGUID, dstName, relT, true)
            CloseDebuffsForTarget(dstGUID, relT, false)
            rsh.markedTargets[dstGUID] = nil
            local w = rsh.wolvesByGuid[dstGUID]
            if w and not w._dead then
                w._dead = true
                w.despawnedAtT = relT
                w.despawnedAtLog = stamp
                w.despawnReason = subEvent == "UNIT_DIED" and "died" or "destroyed"
                w.despawnInferred = false
            end
        elseif subEvent == "SPELL_DAMAGE" or subEvent == "SPELL_MISSED" then
            local spellId, spellName = a9, a10
            local low = cleuCache.Lower(spellName)
            local isDamage = (subEvent == "SPELL_DAMAGE")
            local amt = isDamage and (dmgAmt or 0) or 0
            local isCrit = isDamage and (a18 == 1 or a18 == true) or false
            local missType = (not isDamage) and tostring(a12 or "MISS") or nil

            -- Stormfang (1063056): hits come from player, misses can come from Spirit Wolf GUID!
            if (spellId == 1063056 or low == "stormfang") and (fromPlayer or wolfRec ~= nil) then
                local sf = sh.stormfang
                local activeGuids = GetActiveWolfGuids(relT)
                local wCnt = #activeGuids
                local wKey = tostring(wCnt)
                local wBucket = sf.byActiveWolfCount[wKey]
                if not wBucket then
                    wBucket = { hits = 0, crits = 0, misses = 0, damage = 0 }
                    sf.byActiveWolfCount[wKey] = wBucket
                end
                local targetMarked = (dstGUID and rsh.markedTargets[dstGUID] == true) or false
                local pMarkStacks = rsh.markedPreyStacks or 0
                local anyMark = targetMarked or (pMarkStacks > 0)
                if isDamage then
                    sf.hits = sf.hits + 1
                    sf.totalDamage = sf.totalDamage + amt
                    wBucket.hits = wBucket.hits + 1
                    wBucket.damage = wBucket.damage + amt
                    if isCrit then
                        sf.crits = sf.crits + 1
                        sf.critDamage = sf.critDamage + amt
                        wBucket.crits = wBucket.crits + 1
                    end
                    if anyMark then sf.markedPrey.hitsWhileMarked = sf.markedPrey.hitsWhileMarked + 1
                    else sf.markedPrey.hitsUnmarked = sf.markedPrey.hitsUnmarked + 1 end
                else
                    sf.misses = sf.misses + 1
                    sf.missTypes[missType] = (sf.missTypes[missType] or 0) + 1
                    wBucket.misses = wBucket.misses + 1
                    if anyMark then sf.markedPrey.missesWhileMarked = sf.markedPrey.missesWhileMarked + 1 end
                    if wolfRec then wolfRec.stormfangMisses = wolfRec.stormfangMisses + 1 end
                end
                if #sf.events < MAX_STORMFANG_EVENTS then
                    sf.events[#sf.events + 1] = {
                        t = relT, ts = Round3(ts), logTime = stamp,
                        srcGuid = srcGUID, isWolfSrc = wolfRec ~= nil,
                        targetGuid = dstGUID,
                        damage = amt, crit = isCrit, missed = not isDamage, missType = missType,
                        activeWolfCount = wCnt, activeWolfGuids = activeGuids,
                        targetMarked = targetMarked, playerMarkStacks = pMarkStacks,
                    }
                end
            elseif fromPlayer then
                -- Track Flametongue Attack (10444) for imbue corroboration
                if spellId == 10444 or low == "flametongue attack" then
                    rsh.observedImbueProcs.flametongue = (rsh.observedImbueProcs.flametongue or 0) + 1
                -- Track special melee strikes (Stormstrike / Rolling Thunder / Lava Lash)
                elseif isDamage and (spellId == 32175 or spellId == 32176 or spellId == 1063087 or spellId == 1063088 or spellId == 60103) then
                    sh.windfuryProcs.specialMeleeHits = sh.windfuryProcs.specialMeleeHits + 1
                -- Skyfall (1063023)
                elseif spellId == 1063023 or low == "skyfall" then
                    local sk = sh.skyfall
                    if isDamage then
                        sk.hits = sk.hits + 1
                        sk.totalDamage = sk.totalDamage + amt
                        if isCrit then sk.crits = sk.crits + 1; sk.critDamage = sk.critDamage + amt end
                        NoteStormchargeOrSkyfall(ts)
                    else
                        sk.misses = sk.misses + 1
                    end
                -- Lightning Bolt (49238)
                elseif spellId == 49238
                    or (spellId ~= 25504 and spellId ~= 33750 and spellId ~= 60103 and spellId ~= 1063079 and spellId ~= 92006
                        and spellId ~= 49233 and spellId ~= 49231 and spellId ~= 32175 and spellId ~= 32176
                        and ((ns.Locale and ns.Locale.IsShamanSpell("Lightning Bolt", spellId, spellName)) or low == "lightning bolt")) then
                    local lb = sh.lightningBolt
                    if isDamage then
                        lb.hits = lb.hits + 1
                        lb.totalDamage = lb.totalDamage + amt
                        if isCrit then lb.crits = lb.crits + 1; lb.critDamage = lb.critDamage + amt end
                    else
                        lb.misses = lb.misses + 1
                    end
                end
                -- Correlation: Windfury (25504), Molten Gust (1063079), Lava Lash (60103), Magma Power (92006)
                local bucketKey = ClassifyCorrBucket(spellId, spellName)
                if bucketKey then
                    local b = sh.correlation[bucketKey]
                    if spellId then b.seenSpellIds[spellId] = true end
                    local nearLL = (rsh.lastLavaLashClock ~= nil) and ((nowC - rsh.lastLavaLashClock) <= 1.0)
                    if isDamage then
                        b.hits = b.hits + 1
                        b.totalDamage = b.totalDamage + amt
                        if isCrit then
                            b.crits = b.crits + 1
                            b.critDamage = b.critDamage + amt
                        end
                        if nearLL then
                            b.nearLavaLashHits = b.nearLavaLashHits + 1
                            if isCrit then b.nearLavaLashCrits = b.nearLavaLashCrits + 1 end
                        end
                    else
                        b.misses = b.misses + 1
                        b.missTypes[missType] = (b.missTypes[missType] or 0) + 1
                        if nearLL then b.nearLavaLashMisses = b.nearLavaLashMisses + 1 end
                    end

                    -- Landed event chain correlation (millisecond-accurate, preserves ambiguity!)
                    if bucketKey == "windfury" then
                        rsh.observedImbueProcs.windfury = (rsh.observedImbueProcs.windfury or 0) + 1
                        local wfP = sh.windfuryProcs
                        wfP.wfTotalAttacks = wfP.wfTotalAttacks + 1
                        if isDamage then
                            wfP.wfHits = wfP.wfHits + 1
                            if isCrit then wfP.wfCrits = wfP.wfCrits + 1 end
                        else
                            wfP.wfMisses = wfP.wfMisses + 1
                        end
                        if not rsh.lastWfBurstTs or ((ts - rsh.lastWfBurstTs) * 1000) > WF_BURST_CLUSTER_MS then
                            wfP.wfProcBursts = wfP.wfProcBursts + 1
                        end
                        rsh.lastWfBurstTs = ts
                        rsh.recentWf[#rsh.recentWf + 1] = {
                            ts = ts, targetGuid = dstGUID, damage = amt, crit = isCrit, missed = not isDamage, missType = missType,
                        }
                        PruneRecentBuffer(rsh.recentWf, ts, 0.06)
                    elseif bucketKey == "lavaLash" then
                        RecordLashChainFromLand(sh, rsh, "lava_lash", spellId, dstGUID, dstName, ts, relT, stamp, amt, isCrit, not isDamage, missType)
                    elseif bucketKey == "moltenGust" then
                        RecordLashChainFromLand(sh, rsh, "molten_gust", spellId, dstGUID, dstName, ts, relT, stamp, amt, isCrit, not isDamage, missType)
                    elseif bucketKey == "magmaPower" then
                        LinkMagmaPowerToLash(sh, rsh, dstGUID, dstName, ts, relT, stamp, amt, isCrit, not isDamage, missType)
                    end
                end
            end
        end
    end

    local PARTY_TARGET_UNITS = { "party1target", "party2target", "party3target", "party4target" }
    local RAID_TARGET_UNITS = {}
    for i = 1, 40 do RAID_TARGET_UNITS[i] = "raid" .. i .. "target" end

    local function CheckRaidMarkUnit(unit)
        local mark = GetRaidTargetIndex(unit)
        if mark then
            local guid = UnitGUID(unit)
            if guid then ns.Trashed.SetRaidMark(guid, mark) end
        end
    end

    local function ScanRaidMarks()
        if not ns.Trashed.SetRaidMark or type(GetRaidTargetIndex) ~= "function" or type(UnitGUID) ~= "function" then return end
        CheckRaidMarkUnit("target")
        CheckRaidMarkUnit("focus")
        local nRaid = type(GetNumRaidMembers) == "function" and GetNumRaidMembers() or 0
        if nRaid > 0 then
            if nRaid > 40 then nRaid = 40 end
            for i = 1, nRaid do
                CheckRaidMarkUnit(RAID_TARGET_UNITS[i])
            end
        else
            local nParty = type(GetNumPartyMembers) == "function" and GetNumPartyMembers() or 0
            if nParty > 4 then nParty = 4 end
            for i = 1, nParty do
                CheckRaidMarkUnit(PARTY_TARGET_UNITS[i])
            end
        end
    end

    local function ForwardUnitHealth(rec, unit)
        if not rec or not runtime or runtime.cutoffReached then return end
        if not ns.Trashed.Wants(rec.kind) or not ns.Trashed.UnitHealth then return end
        if type(UnitGUID) ~= "function" then return end
        local guid = UnitGUID(unit)
        if not guid then return end
        if (UnitIsFriend and UnitIsFriend("player", unit)) or (UnitCanAttack and not UnitCanAttack("player", unit)) then return end
        local cur, max, isOverflow
        if type(ns.GetRealHealth) == "function" then
            cur, max, isOverflow = ns.GetRealHealth(unit)
        else
            local oh = _G.ProjectEbonhold and _G.ProjectEbonhold.OverflowHealth
            if type(oh) == "table" and type(oh.GetRealHealth) == "function" then
                local ok, rCur, rMax, rOv = pcall(oh.GetRealHealth, oh, unit)
                if ok and type(rCur) == "number" and type(rMax) == "number" and rMax > 0 then
                    cur, max, isOverflow = rCur, rMax, (rOv == nil) and true or rOv
                end
            end
            if not cur and type(UnitHealth) == "function" and type(UnitHealthMax) == "function" then
                cur, max, isOverflow = UnitHealth(unit), UnitHealthMax(unit), false
            end
        end
        if type(cur) == "number" and type(max) == "number" and max > 0 then
            ns.Trashed.UnitHealth(LogNowClock(), guid, cur, max, isOverflow)
        end
    end

    local SESSION_EVENTS = {
        "COMBAT_LOG_EVENT_UNFILTERED",
        "PARTY_MEMBERS_CHANGED",
        "RAID_ROSTER_UPDATE",
        "UNIT_PET",
        "PLAYER_TARGET_CHANGED",
        "PLAYER_FOCUS_CHANGED",
        "RAID_TARGET_UPDATE",
        "UNIT_AURA",
        "UNIT_STATS",
        "UNIT_ATTACK_POWER",
        "UNIT_SPELL_HASTE",
        "UNIT_ATTACK_SPEED",
        "COMBAT_RATING_UPDATE",
        "PLAYER_EQUIPMENT_CHANGED",
        "SPELL_UPDATE_COOLDOWN",
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        "PLAYER_DEAD",
        "UNIT_HEALTH",
    }

    local function AnnounceCombatLog(msg)
        if ns.standalone then return end
        if config and config.autoLogAnnounce == false then return end
        if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
            DEFAULT_CHAT_FRAME:AddMessage("|cff73c7ff" .. (ns.hostName or "TrashUI") .. ":|r " .. msg)
        end
    end

    local function ExecuteDeferredLogStop()
        deferredLogStopAt = nil
        local reason = deferredLogStopReason
        deferredLogStopReason = nil
        if autoLogOwned and type(LoggingCombat) == "function" and LoggingCombat() then
            LoggingCombat(false)
            autoLogOwned = false
            autoLogLastZone = nil
            AnnounceCombatLog("Combat logging stopped" .. (reason and (" (" .. reason .. ").") or "."))
        end
    end

    local function CancelDeferredLogStop()
        deferredLogStopAt = nil
        deferredLogStopReason = nil
    end

    local function OnDeferredTick()
        local nowC = LogNowClock()
        local keepTicking = false
        if runtime and runtime.pendingStatCheck then
            if not runtime.pendingStatCheckAt or nowC >= runtime.pendingStatCheckAt then
                CheckMeaningfulStatChange(true)
            else
                keepTicking = true
            end
        end
        if runtime and runtime.pendingBuildHydrateAt then
            if nowC >= runtime.pendingBuildHydrateAt then
                local rec = activeLogSession
                if HydrateIncompleteBuild and rec then
                    HydrateIncompleteBuild(rec)
                end
                local attempt = (runtime.buildHydrateAttempt or 1)
                if rec and BuildNeedsHydration(rec.build) and attempt < #BUILD_HYDRATE_DELAYS then
                    runtime.buildHydrateAttempt = attempt + 1
                    runtime.pendingBuildHydrateAt = nowC + BUILD_HYDRATE_DELAYS[attempt + 1]
                    RequestMissingEbonholdBuildData(rec.build)
                    keepTicking = true
                else
                    runtime.pendingBuildHydrateAt = nil
                end
            else
                keepTicking = true
            end
        end
        if deferredLogStopAt then
            if nowC >= deferredLogStopAt then
                ExecuteDeferredLogStop()
            else
                keepTicking = true
            end
        end
        if not keepTicking and logEventFrame and logEventFrame.SetScript then
            logEventFrame:SetScript("OnUpdate", nil)
        end
    end

    EnsureDeferredTick = function()
        if logEventFrame and logEventFrame.SetScript then
            logEventFrame:SetScript("OnUpdate", OnDeferredTick)
        end
    end

    function AutoCombatLog.FlushPendingTimers()
        if runtime and runtime.pendingStatCheck then CheckMeaningfulStatChange(true) end
        if runtime and runtime.pendingBuildHydrateAt then
            runtime.pendingBuildHydrateAt = nil
            if HydrateIncompleteBuild and activeLogSession then
                HydrateIncompleteBuild(activeLogSession)
            end
        end
        if deferredLogStopAt then ExecuteDeferredLogStop() end
        if logEventFrame and logEventFrame.SetScript then logEventFrame:SetScript("OnUpdate", nil) end
    end

    local function SetSessionEventsActive(on)
        if not logEventFrame then
            logEventFrame = CreateFrame("Frame")
            logEventFrame:RegisterEvent("PLAYER_LOGOUT")
            logEventFrame:SetScript("OnEvent", function(_, event, ...)
                if event == "PLAYER_LOGOUT" then
                    if activeLogSession and not activeLogSession.finalized then
                        MarkIncomplete(activeLogSession, "reload_or_logout")
                        AutoCombatLog._FinalizeForLogout()
                    end
                    CancelDeferredLogStop()
                    SaveHistory()
                    return
                end
                if not activeLogSession then
                    if event == "COMBAT_LOG_EVENT_UNFILTERED" then return HandleCombatLogEvent(...) end
                    if event == "PLAYER_REGEN_DISABLED" then AutoCombatLog.Sync(lastSnap, true) end
                end
                local rec = activeLogSession
                if not rec or not runtime then return end
                if type(LoggingCombat) == "function" and autoLogOwned and not LoggingCombat() then
                    MarkIncomplete(rec, "combat_log_interrupted")
                end
                if event == "COMBAT_LOG_EVENT_UNFILTERED" then
                    HandleCombatLogEvent(...)
                elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" or event == "UNIT_PET" then
                    ns.Trashed.Roster()
                elseif event == "PLAYER_TARGET_CHANGED" then
                    RecordTargetObservation(rec, CaptureTargetInfo())
                    ScanRaidMarks()
                    ForwardUnitHealth(rec, "target")
                elseif event == "PLAYER_FOCUS_CHANGED" then
                    if ns.Trashed.SetRaidMark and type(GetRaidTargetIndex) == "function" and type(UnitGUID) == "function" then
                        CheckRaidMarkUnit("focus")
                    end
                    ForwardUnitHealth(rec, "focus")
                elseif event == "RAID_TARGET_UPDATE" then
                    ScanRaidMarks()
                elseif event == "UNIT_AURA" then
                    local unit = ...
                    if unit == "player" then
                        SyncPlayerAuraWindows()
                        CheckImbueChanges()
                        CheckMeaningfulStatChange(false)
                    end
                elseif event == "UNIT_STATS" or event == "UNIT_ATTACK_POWER"
                    or event == "UNIT_SPELL_HASTE" or event == "UNIT_ATTACK_SPEED" then
                    local unit = ...
                    if not unit or unit == "player" then
                        CheckMeaningfulStatChange(false)
                    end
                elseif event == "COMBAT_RATING_UPDATE" or event == "PLAYER_EQUIPMENT_CHANGED" then
                    CheckMeaningfulStatChange(false)
                    CheckImbueChanges()
                elseif event == "SPELL_UPDATE_COOLDOWN" then
                    UpdateShamanCooldownReadiness()
                elseif event == "PLAYER_REGEN_DISABLED" then
                    local nowC = LogNowClock()
                    if not runtime.combatStartClock then
                        runtime.combatStartClock = nowC
                        if ns.Trashed.Wants(rec.kind) and (rec.kind ~= "trial" or rec.phase == TRIAL_PHASE_RUNNING) then
                            ns.Trashed.Enter(nowC)
                        end
                        if rec.farming then
                            rec.farming.pullCount = (rec.farming.pullCount or 0) + 1
                        end
                    end
                    if HydrateIncompleteBuild then HydrateIncompleteBuild(rec) end
                    CheckImbueChanges()
                elseif event == "PLAYER_REGEN_ENABLED" then
                    if ns.Trashed.enabled and not (rec.kind == "trial" and rec.phase == TRIAL_PHASE_RUNNING) then
                        ns.Trashed.ClosePull(LogNowClock())
                    end
                    if runtime.combatStartClock then
                        local dur = math.max(0, LogNowClock() - runtime.combatStartClock)
                        runtime.combatStartClock = nil
                        if rec.farming then
                            rec.farming.combatTimeSec = Round2((rec.farming.combatTimeSec or 0) + dur)
                        end
                    end
                    runtime.nearDeathActive = false
                elseif event == "PLAYER_DEAD" then
                    if not runtime.cutoffReached and ns.Trashed.Wants(rec.kind) then
                        ns.Trashed.Death(rec, LogNowClock())
                    end
                    if rec.farming then
                        local surv = rec.farming.survivability
                        local nowE = LogNowEpoch()
                        surv.deaths = surv.deaths + 1
                        if #surv.deathEvents < 30 then
                            surv.deathEvents[#surv.deathEvents + 1] = {
                                t = Round2(LogNowClock() - (runtime.sessionStartClock or LogNowClock())),
                                epoch = nowE,
                                logTime = FormatCombatLogStamp(nowE),
                            }
                        end
                        if rec.meter and rec.meter.timeline then ns.Trashed.Dirty() end
                    end
                elseif event == "UNIT_HEALTH" then
                    local unit = ...
                    if unit == "target" or unit == "focus"
                        or unit == "boss1" or unit == "boss2" or unit == "boss3" or unit == "boss4" then
                        ForwardUnitHealth(rec, unit)
                    elseif unit == "player" and rec.farming then
                        local hp, hpMax
                        if type(ns.GetRealHealth) == "function" then
                            hp, hpMax = ns.GetRealHealth("player")
                        end
                        if (type(hp) ~= "number" or type(hpMax) ~= "number" or hpMax <= 0)
                            and type(UnitHealth) == "function" and type(UnitHealthMax) == "function" then
                            hp, hpMax = UnitHealth("player"), UnitHealthMax("player")
                        end
                        if type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
                            local pct = Round2((hp / hpMax) * 100)
                            local surv = rec.farming.survivability
                            if not surv.minHpPct or pct < surv.minHpPct then surv.minHpPct = pct end
                            if runtime.combatStartClock and hp > 0 and pct <= NEAR_DEATH_PCT and not runtime.nearDeathActive then
                                runtime.nearDeathActive = true
                                surv.nearDeaths = surv.nearDeaths + 1
                                if #surv.nearDeathEvents < 30 then
                                    local nowE = LogNowEpoch()
                                    surv.nearDeathEvents[#surv.nearDeathEvents + 1] = {
                                        t = Round2(LogNowClock() - (runtime.sessionStartClock or LogNowClock())),
                                        epoch = nowE,
                                        logTime = FormatCombatLogStamp(nowE),
                                        hpPct = pct,
                                    }
                                end
                            elseif pct >= NEAR_DEATH_RESET_PCT then
                                runtime.nearDeathActive = false
                            end
                        end
                    end
                end
            end)
        end
        for _, ev in ipairs(SESSION_EVENTS) do
            if on then logEventFrame:RegisterEvent(ev)
            else logEventFrame:UnregisterEvent(ev) end
        end
        if not on and not deferredLogStopAt and logEventFrame.SetScript then
            logEventFrame:SetScript("OnUpdate", nil)
        end
    end

    -- A login with no tracked combat must still migrate and bound old history.
    SetSessionEventsActive(false)

    local function ReadLogZone(snap)
        local instType, zoneName, diffIdx, diffName, maxPlayers = "none", nil, nil, nil, nil
        if GetInstanceInfo then
            local ok, n, t, dIdx, dName, maxP = pcall(GetInstanceInfo)
            if ok and type(t) == "string" and t ~= "" then
                instType = t
                zoneName = (type(n) == "string" and n ~= "") and n or nil
                diffIdx = type(dIdx) == "number" and dIdx or nil
                diffName = (type(dName) == "string" and dName ~= "") and dName or nil
                maxPlayers = type(maxP) == "number" and maxP or nil
            end
        end
        if instType == "none" then
            local ok, inI, t
            if IsInInstance then ok, inI, t = pcall(IsInInstance) end
            if ok then
                if inI and type(t) == "string" and t ~= "" then instType = t end
            elseif snap and snap.inInstance and type(snap.instanceType) == "string" then
                instType = snap.instanceType
            end
        end
        if not zoneName then
            zoneName = (GetRealZoneText and GetRealZoneText())
                or (GetZoneText and GetZoneText())
                or (snap and snap.zone)
                or "World"
        end
        return instType, zoneName, diffIdx, diffName, maxPlayers
    end

    local function ShouldLogInstanceType(instType, cfg)
        if not cfg or cfg.autoCombatLog ~= true then return false end
        if instType == "party" then return cfg.autoLogDungeons ~= false end
        if instType == "raid" then return cfg.autoLogRaids ~= false end
        if instType == "pvp" or instType == "arena" then return cfg.autoLogPvP == true end
        if instType == "none" then return cfg.autoLogOpenWorld == true end
        return false
    end

    local function IsTrialZoneName(zoneName)
        if type(zoneName) ~= "string" or zoneName == "" then return false end
        if ns.Locale and ns.Locale.IsTrialMap(nil, zoneName) then return true end
        local low = zoneName:lower()
        for _, nm in pairs(TRIAL_NAMES) do
            if type(nm) == "string" and nm:lower() == low then return true end
        end
        local eh = _G.ProjectEbonhold
        local tr = type(eh) == "table" and type(eh.Trials) == "table" and eh.Trials or nil
        if tr and type(tr.NAMES) == "table" then
            for _, nm in pairs(tr.NAMES) do
                if type(nm) == "string" and nm:lower() == low then return true end
            end
        end
        return false
    end

    local function PrunePhantomTrialDungeonStub(trialZone)
        local cur = activeLogSession
        if not cur or cur.kind == "trial" then return false end
        if not IsTrialZoneName(cur.zone) and cur.zone ~= trialZone then return false end
        local dmg = cur.damageTotals and cur.damageTotals.total or 0
        local dmgTaken = (cur.farming and cur.farming.survivability and cur.farming.survivability.damageTaken) or 0
        local age = runtime and (LogNowClock() - (runtime.sessionStartClock or LogNowClock())) or 999
        if dmg > 0 or dmgTaken > 0 or (cur.meter and cur.meter.count > 0) or age > 15 then return false end
        ns.Trashed.Detach(LogNowClock())
        -- Remove this zero-combat phantom dungeon stub from persisted history & restore prior build baseline!
        local prevB = runtime and runtime.prevBuildBeforeSession or nil
        local prevId = runtime and runtime.prevSessionIdBeforeSession or nil
        if history[#history] == cur then table.remove(history) end
        if sessionCounter == cur.id and sessionCounter > 0 then
            sessionCounter = sessionCounter - 1
        end
        previousPersistentBuild = prevB
        previousBuildSessionId = prevId
        SetSessionEventsActive(false)
        activeLogSession = nil
        runtime = nil
        return true
    end

    RequestMissingEbonholdBuildData = function(build)
        if not build.skillTree or not build.skillTree.available or build.skillTree.cachedAcrossReload then
            EH.RequestSkillTreeLoadouts(false)
        end
        EH.RequestClassTree()
    end

    BuildNeedsHydration = function(build)
        if type(build) ~= "table" then return false end
        local eh = _G.ProjectEbonhold
        if type(eh) == "table" then
            if build.echoes and (build.echoes.uniqueCount or 0) == 0 and (type(eh.PerkService) == "table" or type(eh.Perks) == "table") then
                return true
            end
            if build.classTree and (not build.classTree.loaded or (build.classTree.ownedCount or 0) == 0) and type(eh.ClassTree) == "table" then
                return true
            end
            if build.skillTree and (not build.skillTree.available or build.skillTree.cachedAcrossReload) then
                return true
            end
        end
        if type(build.level) == "number" and build.level >= 10 and build.talents
            and (build.talents.summary == "" or build.talents.summary == "0/0/0") then
            return true
        end
        return false
    end

    HydrateIncompleteBuild = function(rec)
        if not rec or type(rec.build) ~= "table" then return false end
        local b = rec.build
        local cov = rec.coverage or { unavailable = {}, unverified = {}, inconsistent = {} }
        rec.coverage = cov
        local hydrated = false

        -- 1) Echoes (run + locked permanent echoes often finish loading ~0.5-1.5s after /reload)
        if not b.echoes or (b.echoes.uniqueCount or 0) == 0 then
            local tmpCov = { unavailable = {}, unverified = {}, inconsistent = {} }
            local freshE = CaptureActiveEchoes(tmpCov)
            if freshE and (freshE.uniqueCount or 0) > 0 then
                b.echoes = freshE
                RemoveCoverageFlag(cov, "unverified", "echoes_empty")
                RemoveCoverageFlag(cov, "unavailable", "PerkService.GetGrantedPerks")
                for _, f in ipairs(tmpCov.inconsistent or {}) do AddCoverageFlag(cov, "inconsistent", f) end
                hydrated = true
            end
        end

        -- 2) Soul Ash Skill Tree & Class Tree (populated once RequestLoadoutFromServer / ClassTree.Request replies)
        local needST = (not b.skillTree or not b.skillTree.available or b.skillTree.cachedAcrossReload)
        local needCT = (not b.classTree or not b.classTree.loaded or (b.classTree.ownedCount or 0) == 0)
        if needST or needCT then
            local tmpCov = { unavailable = {}, unverified = {}, inconsistent = {} }
            local freshST, freshCT = CaptureSkillTreeAndClassTree(tmpCov)
            if needST and freshST and freshST.available and (not freshST.cachedAcrossReload or not b.skillTree or not b.skillTree.available) then
                b.skillTree = freshST
                RemoveCoverageFlag(cov, "unavailable", "SkillTree")
                if not freshST.cachedAcrossReload then
                    RemoveCoverageFlag(cov, "unverified", "skillTree_cached_across_reload")
                end
                for _, f in ipairs(tmpCov.inconsistent or {}) do AddCoverageFlag(cov, "inconsistent", f) end
                hydrated = true
            end
            if needCT and freshCT and freshCT.available and (freshCT.loaded or (freshCT.ownedCount or 0) > (b.classTree and b.classTree.ownedCount or 0)) then
                b.classTree = freshCT
                RemoveCoverageFlag(cov, "unavailable", "ClassTree")
                if freshCT.loaded then RemoveCoverageFlag(cov, "unverified", "ClassTree_not_loaded") end
                hydrated = true
            end
        end

        -- 3) Talents & Glyphs (in case zone-in / reload fired before talent info was ready)
        if type(b.level) == "number" and b.level >= 10 and b.talents
            and (b.talents.summary == "" or b.talents.summary == "0/0/0") then
            local tmpCov = { unavailable = {}, unverified = {}, inconsistent = {} }
            local freshT = CaptureTalentsAndGlyphs(tmpCov)
            if freshT and freshT.summary ~= "" and freshT.summary ~= "0/0/0" then
                b.talents = freshT
                RemoveCoverageFlag(cov, "inconsistent", "talents_zero_at_level")
                hydrated = true
            end
        end

        if hydrated then
            b.permanentUpgrades = {
                classTreeOwnedCount = b.classTree and b.classTree.ownedCount or 0,
                classTreeLevel = b.classTree and b.classTree.level or nil,
                classTreeAshes = b.classTree and b.classTree.ashes or nil,
                skillTreeTotalNodes = b.skillTree and b.skillTree.totalNodes or 0,
                skillTreeTotalRanks = b.skillTree and b.skillTree.totalRanks or 0,
                skillTreeCommittedAsh = b.skillTree and b.skillTree.totalCommittedAsh or nil,
                skillTreeLifetimeAshes = b.skillTree and b.skillTree.lifetimeAshes or nil,
                skillTreePools = b.skillTree and b.skillTree.pools or nil,
                permanentEchoCount = b.echoes and b.echoes.permanentCount or 0,
                maximumPermanentEchoes = b.echoes and b.echoes.maximumPermanentEchoes or nil,
            }
            if activeLogSession == rec then
                previousPersistentBuild = b
                if runtime then
                    rec.buildDiff = ComputeBuildDiff(runtime.prevBuildBeforeSession, b, runtime.prevSessionIdBeforeSession)
                end
            end
        end
        return hydrated
    end

    if EH and EH.RegisterSkillTreeListener then
        EH.RegisterSkillTreeListener("auto_combat_log", function()
            if activeLogSession and not activeLogSession.finalized then
                HydrateIncompleteBuild(activeLogSession)
                if runtime and not BuildNeedsHydration(activeLogSession.build) then
                    runtime.pendingBuildHydrateAt = nil
                end
            end
        end)
    end

    local function BeginLogSession(kind, zoneName, extra)
        LoadHistory()
        CancelDeferredLogStop()
        sessionCounter = sessionCounter + 1
        local nowE = LogNowEpoch()
        local nowC = LogNowClock()
        local cov = { unavailable = {}, unverified = {}, inconsistent = {} }
        local build = AutoCombatLog.CaptureBuildSnapshot(lastSnap, cov)
        local startCtx = CaptureRuntimeContext(cov)
        local prevBuildSnap = previousPersistentBuild
        local prevSessId = previousBuildSessionId
        local diff = ComputeBuildDiff(prevBuildSnap, build, prevSessId)
        previousPersistentBuild = build
        previousBuildSessionId = sessionCounter

        local mapId = ns.Locale and ns.Locale.ResolveMapId(zoneName) or nil
        local rec = {
            id = sessionCounter,
            schemaVersion = 3,
            kind = kind,
            zone = zoneName or "Instance",
            mapId = mapId,
            -- Top-level aliases kept for backwards compatibility; clientTime & serverFacts stay distinct!
            startedAtEpoch = nowE,
            startedAtIso = FormatIsoUtc(nowE),
            startedAtLog = FormatCombatLogStamp(nowE),
            clientTime = {
                startedEpoch = nowE,
                startedIso = FormatIsoUtc(nowE),
                startedLog = FormatCombatLogStamp(nowE),
            },
            serverFacts = {},
            build = build,
            buildDiff = diff,
            startContext = startCtx,
            targets = {},
            targetChanges = {},
            statChanges = {},
            burstWindows = {},
            damageTotals = {
                total = 0,
                player = 0,
                petAndGuardian = 0,
                events = 0,
                firstDamageT = nil,
                firstDamageLog = nil,
                lastDamageT = nil,
                lastDamageLog = nil,
                postCutoffTotal = 0,
                postCutoffEvents = 0,
            },
            notes = {},
            coverage = cov,
            outcome = "in_progress",
            earlyTermination = nil,
            recordingComplete = true,
            incomplete = false,
            incompleteReasons = {},
            finalized = false,
        }
        if #pendingNotes > 0 then
            for _, n in ipairs(pendingNotes) do rec.notes[#rec.notes + 1] = n end
            pendingNotes = {}
        end
        if type(extra) == "table" then
            for k, v in pairs(extra) do rec[k] = v end
        end

        runtime = {
            sessionStartClock = nowC,
            playerGUID = type(UnitGUID) == "function" and UnitGUID("player") or nil,
            lastTargetGuid = nil,
            lastStatCheckClock = nowC,
            lastStatScalars = ReadStatScalars(),
            pendingStatCheck = false,
            pendingStatCheckAt = nil,
            pendingBuildHydrateAt = nil,
            targetSpans = {},
            activeBuffList = {},
            cutoffReached = false,
            combatStartClock = (type(UnitAffectingCombat) == "function" and UnitAffectingCombat("player")) and nowC or nil,
            nearDeathActive = false,
            openBursts = {},
            prevBuildBeforeSession = prevBuildSnap,
            prevSessionIdBeforeSession = prevSessId,
        }

        if startCtx.target then
            RecordTargetObservation(rec, startCtx.target)
        end

        -- Solo farming / dungeon native metrics
        if kind == "dungeon" or kind == "raid" or kind == "open_world" then
            local nativeStart = CaptureNativeRunFacts(lastSnap)
            rec.serverFacts.runStart = nativeStart
            rec.farming = {
                startRun = nativeStart,
                endRun = nil,
                delta = nil,
                combatTimeSec = 0,
                downtimeSec = 0,
                pullCount = runtime.combatStartClock and 1 or 0,
                survivability = {
                    damageTaken = 0,
                    absorbed = 0,
                    healingReceived = 0,
                    overhealing = 0,
                    deaths = 0,
                    deathEvents = {},
                    nearDeaths = 0,
                    nearDeathEvents = {},
                    minHpPct = nil,
                },
            }
        end

        -- Enhancement Shaman tracker (lightweight counters & missing context only)
        if build.classToken == "SHAMAN" then
            InitShamanTracker(rec, startCtx.weaponImbues)
        end

        activeLogSession = rec
        RememberSession(rec)
        ns.Trashed.Refresh()
        EnsureMeterBuffSync()
        SetSessionEventsActive(true)
        if runtime.combatStartClock and kind ~= "trial" and ns.Trashed.Wants(kind) then ns.Trashed.Enter(nowC) end
        SyncPlayerAuraWindows()
        -- If Ebonhold services (Echoes / ClassTree / SkillTree) were still unloaded at zone-in / reload,
        -- politely request read-only SkillTree/ClassTree sync and schedule a one-shot hydration check.
        if BuildNeedsHydration(build) then
            RequestMissingEbonholdBuildData(build)
            runtime.buildHydrateAttempt = 1
            runtime.pendingBuildHydrateAt = nowC + BUILD_HYDRATE_DELAYS[1]
            EnsureDeferredTick()
        end
        return rec
    end

    local function ReconcileTrialDamage(rec)
        if not rec or not rec.damageTotals or not rec.trialResult then return end
        local tr = rec.trialResult
        local dt = rec.damageTotals
        if tr.trial == 1 and type(tr.score) == "number" and tr.score > 0 then
            rec.reconciliation = {
                serverScore = tr.score,
                inMemoryTotal = dt.total,
                inMemoryPlayer = dt.player,
                inMemoryPetAndGuardian = dt.petAndGuardian,
                deltaVsServer = tr.score - dt.total,
                inMemoryEvents = dt.events,
                firstDamageLog = dt.firstDamageLog,
                lastDamageLog = dt.lastDamageLog,
                serverResultLog = rec.postTimerCutoffLog or rec.runEndLog,
                postCutoffTotal = dt.postCutoffTotal,
                postCutoffEvents = dt.postCutoffEvents,
                logFlushGraceSec = LOG_FLUSH_GRACE_SEC,
            }
        end
    end

    local function FinalizeActiveSession(reason, stopLog)
        local rec = activeLogSession
        if rec and not rec.finalized then
            local nowE = LogNowEpoch()
            local nowC = LogNowClock()
            local relT = runtime and Round2(nowC - (runtime.sessionStartClock or nowC)) or 0
            local stamp = FormatCombatLogStamp(nowE)

            ns.Trashed.Detach(nowC)
            -- Flush any deferred stat check & hydrate any Ebonhold build sections that finished loading
            if runtime and runtime.pendingStatCheck then
                CheckMeaningfulStatChange(true)
            end
            HydrateIncompleteBuild(rec)

            if runtime and runtime.combatStartClock and rec.farming then
                rec.farming.combatTimeSec = Round2((rec.farming.combatTimeSec or 0) + math.max(0, nowC - runtime.combatStartClock))
                runtime.combatStartClock = nil
                rec.farming.inCombatAtEnd = true
            end
            if rec.farming then
                local nativeEnd = CaptureNativeRunFacts(lastSnap)
                rec.farming.endRun = nativeEnd
                rec.serverFacts.runEnd = nativeEnd
                local sr = rec.farming.startRun or {}
                rec.farming.delta = {
                    ashes = (type(sr.ashes) == "number" and type(nativeEnd.ashes) == "number") and (nativeEnd.ashes - sr.ashes) or nil,
                    shards = (type(sr.shards) == "number" and type(nativeEnd.shards) == "number") and (nativeEnd.shards - sr.shards) or nil,
                    gaze = (sr.gazeKnown and nativeEnd.gazeKnown and type(sr.gaze) == "number" and type(nativeEnd.gaze) == "number")
                        and (nativeEnd.gaze - sr.gaze) or nil,
                }
                local totalDur = math.max(0, nowE - (rec.startedAtEpoch or nowE))
                rec.farming.durationSec = totalDur
                rec.farming.downtimeSec = Round2(math.max(0, totalDur - (rec.farming.combatTimeSec or 0)))
            end

            -- Close open bursts, procs, MW cap, debuff uptimes, wolf sweep-line, and combat-inferred imbues
            if runtime and runtime.openBursts then
                for _, w in pairs(runtime.openBursts) do
                    w.endT = relT
                    w.endLog = stamp
                end
            end
            if rec.shaman and runtime and runtime.sh then
                local rsh = runtime.sh
                FlushPendingMwRefresh(true, nowC)
                CloseMaelstromCap(nowC)
                CloseDebuffsForTarget(nil, relT, true)
                FlushOrphanMagma(rec.shaman, rsh)
                FinalizeWolfTimeline(rec, relT)
                for _, w in pairs(rsh.openProcs) do
                    w.endT = relT
                    w.endLog = stamp
                end

                -- Debuff uptime percentages against each individual target/boss active duration
                -- (with sessionUptimePct retained separately for raid/session-wide comparison).
                local fightSec = nil
                if rec.trialResult and type(rec.trialResult.elapsedMs) == "number" and rec.trialResult.elapsedMs > 0 then
                    fightSec = rec.trialResult.elapsedMs / 1000
                elseif rec.farming and type(rec.farming.combatTimeSec) == "number" and rec.farming.combatTimeSec > 0 then
                    fightSec = rec.farming.combatTimeSec
                elseif relT > 0 then
                    fightSec = relT
                end
                local spans = runtime and runtime.targetSpans or {}
                for _, key in ipairs({ "flameShock", "stormstrike" }) do
                    local uRoot = rec.shaman.debuffUptime[key]
                    if uRoot then
                        local singleTrialTarget = (rec.kind == "trial" and uRoot.targetCount == 1 and fightSec and fightSec > 0)
                        for g, tRec in pairs(uRoot.targets) do
                            local sp = spans[g]
                            local targetDur = nil
                            if singleTrialTarget then
                                targetDur = fightSec
                            elseif sp then
                                local endT = sp.diedAtT or sp.lastSeenT or relT
                                targetDur = math.max(tRec.uptimeSec or 0, math.max(0, endT - (sp.firstSeenT or 0)))
                            end
                            if (not targetDur or targetDur <= 0) and tRec.firstApplyT then
                                targetDur = math.max(tRec.uptimeSec or 0, math.max(0, (tRec.lastEndT or relT) - tRec.firstApplyT))
                            end
                            if targetDur and targetDur > 0 then
                                tRec.targetDurationSec = Round2(targetDur)
                                tRec.uptimePct = Round2(math.min(100, ((tRec.uptimeSec or 0) / targetDur) * 100))
                            end
                            if fightSec and fightSec > 0 then
                                tRec.sessionUptimePct = Round2(math.min(100, ((tRec.uptimeSec or 0) / fightSec) * 100))
                            end
                        end
                    end
                end

                -- Windfury proc frequency per eligible swing
                local wfP = rec.shaman.windfuryProcs
                if wfP then
                    if wfP.swingHits > 0 then
                        wfP.procsPerSwingHit = Round3(wfP.wfProcBursts / wfP.swingHits)
                    end
                    if wfP.totalWhiteSwings > 0 then
                        wfP.procsPerWhiteSwing = Round3(wfP.wfProcBursts / wfP.totalWhiteSwings)
                    end
                    if wfP.totalWhiteSwings > 0 or wfP.wfTotalAttacks > 0 then
                        AddCoverageFlag(rec.coverage, "unverified", "windfury_mh_vs_oh_swing_undistinguished_in_cleu")
                    end
                end

                -- Combat-proc imbue corroboration when tooltip label was unreadable
                local obs = rsh.observedImbueProcs
                local imbues = rec.build and rec.build.weaponImbues or nil
                if obs and imbues and imbues.available then
                    local hasWfProc = (obs.windfury or 0) > 0
                    local hasFtProc = (obs.flametongue or 0) > 0
                    rec.shaman.observedImbueProcs = { windfury = obs.windfury or 0, flametongue = obs.flametongue or 0 }
                    if imbues.mainHand and imbues.mainHand.active and not imbues.mainHand.label then
                        if hasWfProc and not hasFtProc then
                            imbues.mainHand.inferredLabel = "Windfury Weapon"
                            imbues.mainHand.labelSource = "combat_inferred"
                        elseif hasWfProc and hasFtProc and imbues.offHand and imbues.offHand.active and not imbues.offHand.label then
                            imbues.mainHand.inferredLabel = "Windfury Weapon"
                            imbues.mainHand.labelSource = "combat_inferred_dual_wield"
                            imbues.offHand.inferredLabel = "Flametongue Weapon"
                            imbues.offHand.labelSource = "combat_inferred_dual_wield"
                        elseif hasFtProc and not hasWfProc then
                            imbues.mainHand.inferredLabel = "Flametongue Weapon"
                            imbues.mainHand.labelSource = "combat_inferred"
                        end
                    elseif imbues.offHand and imbues.offHand.active and not imbues.offHand.label then
                        if hasFtProc then
                            imbues.offHand.inferredLabel = "Flametongue Weapon"
                            imbues.offHand.labelSource = "combat_inferred"
                        elseif hasWfProc then
                            imbues.offHand.inferredLabel = "Windfury Weapon"
                            imbues.offHand.labelSource = "combat_inferred"
                        end
                    end
                end

                local corr = rec.shaman.correlation
                if corr.moltenGust.hits == 0 and corr.moltenGust.misses == 0 then
                    AddCoverageFlag(rec.coverage, "unverified", "molten_gust_1063079_not_observed")
                end
                if corr.magmaPower.hits == 0 and corr.magmaPower.misses == 0 then
                    AddCoverageFlag(rec.coverage, "unverified", "magma_power_92006_not_observed")
                end
            end

            ReconcileTrialDamage(rec)

            rec.endedAtEpoch = nowE
            rec.endedAtIso = FormatIsoUtc(nowE)
            rec.endedAtLog = stamp
            if rec.clientTime then
                rec.clientTime.endedEpoch = nowE
                rec.clientTime.endedIso = FormatIsoUtc(nowE)
                rec.clientTime.endedLog = stamp
            end
            rec.endReason = reason or rec.endReason
            rec.recordingComplete = not (rec.incomplete == true)
            if rec.outcome == "in_progress" then
                rec.outcome = rec.incomplete and "interrupted" or "completed"
            end
            if ns.Trashed and ns.Trashed.RecordInstanceBest then
                ns.Trashed.RecordInstanceBest(rec)
            end
            rec.finalized = true
            if rec.kind == "trial" then
                lastFinalizedTrialSession = rec
            end
        end
        SetSessionEventsActive(false)
        activeLogSession = nil
        runtime = nil
        ns.Trashed.Refresh()
        if rec and rec.finalized and ns.OnApiSessionEnded then
            ns.OnApiSessionEnded(rec)
        end
        if stopLog == "deferred" and autoLogOwned and type(LoggingCombat) == "function" and LoggingCombat() then
            deferredLogStopAt = LogNowClock() + LOG_FLUSH_GRACE_SEC
            deferredLogStopReason = reason
            EnsureDeferredTick()
        elseif stopLog == true and autoLogOwned and type(LoggingCombat) == "function" and LoggingCombat() then
            CancelDeferredLogStop()
            LoggingCombat(false)
            autoLogOwned = false
            autoLogLastZone = nil
            AnnounceCombatLog("Combat logging stopped" .. (reason and (" (" .. reason .. ").") or "."))
        end
        return rec
    end

    function AutoCombatLog._FinalizeForLogout()
        FinalizeActiveSession("reload_or_logout", false)
    end

    local function ResolveTrialName(trialId, tr)
        if type(tr) == "table" and type(tr.NAMES) == "table" and tr.NAMES[trialId] then
            return tr.NAMES[trialId]
        end
        return TRIAL_NAMES[trialId] or ("Trial #" .. tostring(trialId or 0))
    end

    local function ApplyTrialResultToSession(rec, res, tr)
        if not rec or type(res) ~= "table" then return end
        local nowE = LogNowEpoch()
        local nowC = LogNowClock()
        local stamp = FormatCombatLogStamp(nowE)
        if runtime and activeLogSession == rec then
            runtime.cutoffReached = true
        end
        local trialId = tonumber(res.trial) or rec.trial or 0
        local startWave = tonumber(res.startWave) or rec.startWave or 1
        local reasonCode = tonumber(res.reason) or 0
        local score = tonumber(res.score) or 0
        local cWaves, cDs
        if trialId == 3 then
            if type(tr) == "table" and type(tr.DecodeCrusader) == "function" then
                local ok, w, ds = pcall(tr.DecodeCrusader, score)
                if ok then cWaves, cDs = w, ds end
            elseif score > 0 then
                cWaves = math.floor(score / 100000000)
                cDs = 99999999 - (score % 100000000)
            end
        end
        rec.postTimerCutoffEpoch = rec.postTimerCutoffEpoch or nowE
        rec.postTimerCutoffLog = rec.postTimerCutoffLog or stamp
        rec.postTimerCutoffClock = rec.postTimerCutoffClock or nowC
        rec.runEndEpoch = rec.runEndEpoch or nowE
        rec.runEndLog = rec.runEndLog or stamp
        if rec.clientTime then
            rec.clientTime.postTimerCutoffEpoch = rec.postTimerCutoffEpoch
            rec.clientTime.postTimerCutoffLog = rec.postTimerCutoffLog
            rec.clientTime.runEndEpoch = rec.runEndEpoch
            rec.clientTime.runEndLog = rec.runEndLog
        end
        local trFacts = {
            trial = trialId,
            score = score,
            rank = tonumber(res.rank) or 0,
            total = tonumber(res.total) or 0,
            topPct = tonumber(res.topPct) or 100,
            personalBest = res.personalBest == true,
            previousBest = tonumber(res.previousBest) or 0,
            reasonCode = reasonCode,
            reason = TRIAL_REASONS[reasonCode] or tostring(reasonCode),
            elapsedMs = tonumber(res.elapsedMs) or rec.lastElapsedMs or 0,
            wavesCleared = tonumber(res.wavesCleared) or cWaves or rec.wavesCleared or 0,
            crusaderWaves = cWaves,
            crusaderElapsedDs = cDs,
            teamSize = tonumber(res.teamSize) or rec.teamSize or 1,
            startWave = startWave,
            isPractice = startWave > 1,
        }
        rec.trialResult = trFacts
        rec.serverFacts = rec.serverFacts or {}
        rec.serverFacts.trial = trFacts
        rec.elapsedMs = trFacts.elapsedMs
        rec.score = score
        -- Distinguish early death / abandon (valid complete recording!) from recording failures (rec.incomplete).
        if reasonCode == 1 then
            rec.outcome = "early_death"
            rec.earlyTermination = "trial_death"
        elseif reasonCode == 2 then
            rec.outcome = "abandoned"
            rec.earlyTermination = "trial_abandoned"
        else
            rec.outcome = "completed"
            rec.earlyTermination = nil
        end
        ReconcileTrialDamage(rec)
        ns.Trashed.Refresh()
    end

    local function FileLoggingEnabled()
        return not ns.standalone and active and config and config.autoCombatLog == true and type(LoggingCombat) == "function"
    end

    function AutoCombatLog.OnTrialEvent(eventName, payload)
        local cfg = config
        local wantLog = FileLoggingEnabled() and cfg.autoLogTrials ~= false
        if not wantLog and not ns.Trashed.enabled then
            if activeLogSession and activeLogSession.kind == "trial" then FinalizeActiveSession("Trial recording disabled", true) end
            return false
        end
        local _, tr = EH.GetTrialState()
        if not tr and type(_G.ProjectEbonhold) == "table" then
            tr = _G.ProjectEbonhold.Trials
        end

        if eventName == "result" and type(payload) == "table" then
            -- RESULT packets lack an attempt number. A retry can already be in PREP
            -- when the previous attempt's score arrives. Never stop the new run for it.
            local previous = lastFinalizedTrialSession
            local tid = tonumber(payload.trial)
            if previous and previous.trial == tid and activeLogSession and
                (activeLogSession.kind ~= "trial" or activeLogSession.trial ~= tid
                    or activeLogSession.phase ~= TRIAL_PHASE_RUNNING
                    or (previous.phase == TRIAL_PHASE_RESULT and not previous.trialResult
                        and previous.score == tonumber(payload.score) and previous.lastElapsedMs == tonumber(payload.elapsedMs))) then
                ApplyTrialResultToSession(previous, payload, tr)
                return true
            end
            local target = (activeLogSession and activeLogSession.kind == "trial") and activeLogSession or previous
            if not target then
                local tid = tonumber(payload.trial) or 0
                local tName = ResolveTrialName(tid, tr)
                PrunePhantomTrialDungeonStub(tName)
                target = BeginLogSession("trial", tName, {
                    trial = tid,
                    trialName = tName,
                    attempt = 1,
                    phase = TRIAL_PHASE_RESULT,
                })
                MarkIncomplete(target, "missing_running_start")
            end
            trialExitGuardZone = target.zone or ResolveTrialName(tonumber(payload.trial) or target.trial or 0, tr)
            trialExitGuardUntil = LogNowClock() + 15.0
            ApplyTrialResultToSession(target, payload, tr)
            if activeLogSession == target then
                local lbl = (target.trialName or "Trial") .. " · Attempt #" .. tostring(target.attempt or 1)
                    .. " ended (" .. (target.trialResult and target.trialResult.reason or "result") .. ")"
                FinalizeActiveSession(lbl, "deferred")
            elseif autoLogOwned and LoggingCombat() and not deferredLogStopAt then
                deferredLogStopAt = LogNowClock() + LOG_FLUSH_GRACE_SEC
                deferredLogStopReason = "Trial ended — post-timer excluded"
                EnsureDeferredTick()
            end
            return true
        end

        if eventName == "state" then
            local st = type(payload) == "table" and payload or nil
            local trialId = st and (tonumber(st.trial) or 0) or 0
            local phase = st and (tonumber(st.phase) or 0) or TRIAL_PHASE_NONE
            if not st or trialId <= 0 or phase <= TRIAL_PHASE_NONE then
                local guardZ = nil
                if activeLogSession and activeLogSession.kind == "trial" then
                    guardZ = activeLogSession.zone
                    if activeLogSession.phase == TRIAL_PHASE_RUNNING then
                        MarkIncomplete(activeLogSession, "left_trial_mid_run")
                    end
                    FinalizeActiveSession("left Trial", cfg.autoLogStopOutside ~= false)
                elseif lastFinalizedTrialSession then
                    guardZ = lastFinalizedTrialSession.zone
                end
                if guardZ then
                    trialExitGuardZone = guardZ
                    trialExitGuardUntil = LogNowClock() + 15.0
                end
                lastFinalizedTrialSession = nil
                return AutoCombatLog.Sync(lastSnap)
            end

            local attempt = tonumber(st.attempt) or 1
            local trialName = ResolveTrialName(trialId, tr)
            local startWave = tonumber(st.startWave) or 1
            local elapsedMs = tonumber(st.elapsedMs) or 0

            if phase == TRIAL_PHASE_RESULT then
                if activeLogSession and activeLogSession.kind == "trial"
                    and (activeLogSession.trial ~= trialId or (attempt > 0 and activeLogSession.attempt ~= attempt)) then
                    return false
                end
                trialExitGuardZone = trialName
                trialExitGuardUntil = LogNowClock() + 15.0
                if activeLogSession and activeLogSession.kind == "trial" then
                    local nowE = LogNowEpoch()
                    local nowC = LogNowClock()
                    local stamp = FormatCombatLogStamp(nowE)
                    if runtime then runtime.cutoffReached = true end
                    activeLogSession.phase = TRIAL_PHASE_RESULT
                    activeLogSession.runEndEpoch = activeLogSession.runEndEpoch or nowE
                    activeLogSession.runEndLog = activeLogSession.runEndLog or stamp
                    activeLogSession.postTimerCutoffEpoch = activeLogSession.postTimerCutoffEpoch or nowE
                    activeLogSession.postTimerCutoffLog = activeLogSession.postTimerCutoffLog or stamp
                    activeLogSession.postTimerCutoffClock = activeLogSession.postTimerCutoffClock or nowC
                    if activeLogSession.clientTime then
                        activeLogSession.clientTime.runEndEpoch = activeLogSession.runEndEpoch
                        activeLogSession.clientTime.runEndLog = activeLogSession.runEndLog
                        activeLogSession.clientTime.postTimerCutoffEpoch = activeLogSession.postTimerCutoffEpoch
                        activeLogSession.clientTime.postTimerCutoffLog = activeLogSession.postTimerCutoffLog
                    end
                    activeLogSession.lastElapsedMs = elapsedMs
                    activeLogSession.score = tonumber(st.score) or activeLogSession.score
                    FinalizeActiveSession(trialName .. " · Attempt #" .. attempt .. " finished", "deferred")
                elseif autoLogOwned and LoggingCombat() and not deferredLogStopAt then
                    deferredLogStopAt = LogNowClock() + LOG_FLUSH_GRACE_SEC
                    deferredLogStopReason = "Trial finished — post-timer excluded"
                    EnsureDeferredTick()
                end
                return true
            end

            if phase == TRIAL_PHASE_ENTERING or phase == TRIAL_PHASE_PREP or phase == TRIAL_PHASE_RUNNING then
                -- Clear any post-Trial exit guard since a new/active Trial attempt is underway
                trialExitGuardZone = nil
                trialExitGuardUntil = 0
                CancelDeferredLogStop()
                PrunePhantomTrialDungeonStub(trialName)
                if not wantLog and autoLogOwned and cfg.autoLogStopOutside ~= false then
                    if LoggingCombat() then LoggingCombat(false) end
                    autoLogOwned, autoLogLastZone = false, nil
                end

                local cur = activeLogSession
                local needNewAttempt = (not cur)
                    or (cur.kind ~= "trial")
                    or (cur.trial ~= trialId)
                    or (attempt > 0 and cur.attempt ~= attempt)
                    or (cur.phase == TRIAL_PHASE_RUNNING and phase == TRIAL_PHASE_PREP)
                    or (cur.phase == TRIAL_PHASE_RUNNING and phase == TRIAL_PHASE_RUNNING and (cur.lastElapsedMs or 0) > 2000 and elapsedMs < 1000)

                if needNewAttempt then
                    if cur then
                        if cur.kind == "trial" and cur.phase == TRIAL_PHASE_RUNNING then
                            MarkIncomplete(cur, "restarted_mid_run")
                        end
                        FinalizeActiveSession("new Trial attempt", false)
                    end
                    if wantLog then
                        if autoLogOwned and LoggingCombat() then LoggingCombat(false) end
                        if not LoggingCombat() then
                            LoggingCombat(true)
                            autoLogOwned = true
                            autoLogLastZone = trialName
                            AnnounceCombatLog("Combat logging started (" .. trialName .. " · Attempt #" .. attempt .. ").")
                        end
                    end
                    cur = BeginLogSession("trial", trialName, {
                        trial = trialId,
                        trialName = trialName,
                        attempt = attempt,
                        phase = phase,
                        startWave = startWave,
                        isPractice = startWave > 1,
                        teamSize = tonumber(st.teamSize) or 1,
                        errors = tonumber(st.errors) or 0,
                        maxErrors = tonumber(st.maxErrors) or 0,
                        wave = tonumber(st.wave) or 0,
                        wavesCleared = tonumber(st.wavesCleared) or 0,
                        lastElapsedMs = elapsedMs,
                        lastRemainingMs = tonumber(st.remainingMs) or 0,
                        score = tonumber(st.score) or 0,
                    })
                    if phase == TRIAL_PHASE_RUNNING and elapsedMs > 2000 then
                        MarkIncomplete(cur, "mid_run_start")
                    end
                end

                cur.phase = phase
                cur.lastElapsedMs = elapsedMs
                cur.lastRemainingMs = tonumber(st.remainingMs) or cur.lastRemainingMs
                cur.score = tonumber(st.score) or cur.score
                cur.errors = tonumber(st.errors) or cur.errors
                cur.maxErrors = tonumber(st.maxErrors) or cur.maxErrors
                cur.wave = tonumber(st.wave) or cur.wave
                cur.wavesCleared = tonumber(st.wavesCleared) or cur.wavesCleared
                cur.teamSize = tonumber(st.teamSize) or cur.teamSize

                -- Capture exact native Trial RUNNING start + refresh buffs/imbues/weapons/build at actual RUNNING!
                if phase == TRIAL_PHASE_RUNNING and not cur.runStartEpoch then
                    local nowE = LogNowEpoch()
                    local stamp = FormatCombatLogStamp(nowE)
                    cur.runStartEpoch = nowE
                    cur.runStartIso = FormatIsoUtc(nowE)
                    cur.runStartLog = stamp
                    cur.runStartGetTime = LogNowClock()
                    cur.runStartElapsedMs = elapsedMs
                    if ns.Trashed.Wants("trial") then ns.Trashed.Enter(cur.runStartGetTime) end
                    if cur.clientTime then
                        cur.clientTime.runStartEpoch = nowE
                        cur.clientTime.runStartIso = cur.runStartIso
                        cur.clientTime.runStartLog = stamp
                    end
                    cur.runningContext = CaptureRuntimeContext(cur.coverage)
                    -- Re-capture build at actual RUNNING in case player swapped gear/imbues/talents during PREP
                    local freshBuild = AutoCombatLog.CaptureBuildSnapshot(lastSnap, cur.coverage)
                    cur.build = freshBuild
                    previousPersistentBuild = freshBuild
                    if runtime then
                        cur.buildDiff = ComputeBuildDiff(runtime.prevBuildBeforeSession, freshBuild, runtime.prevSessionIdBeforeSession)
                    end
                    if cur.runningContext.target then
                        RecordTargetObservation(cur, cur.runningContext.target)
                    end
                    if cur.shaman and runtime and runtime.sh then
                        runtime.sh.lastImbues = cur.runningContext.weaponImbues
                    end
                    if runtime then
                        runtime.lastStatScalars = ReadStatScalars()
                        runtime.lastStatCheckClock = LogNowClock()
                        runtime.pendingStatCheck = false
                        runtime.pendingStatCheckAt = nil
                    end
                    if wantLog and not LoggingCombat() then
                        LoggingCombat(true)
                        autoLogOwned = true
                        autoLogLastZone = trialName
                    end
                end
                return true
            end
        end
        return false
    end

    function AutoCombatLog.Sync(snap, startCombat)
        lastSnap = snap or lastSnap
        LoadHistory()
        local cfg = config
        if not cfg then return false end

        -- Explicit Ebonhold Trials check takes priority over standard dungeon/raid instance detection!
        local trialSt = EH and EH.GetTrialState and EH.GetTrialState() or nil
        if trialSt and (tonumber(trialSt.trial) or 0) > 0 and (tonumber(trialSt.phase) or 0) >= 1 then
            return AutoCombatLog.OnTrialEvent("state", trialSt)
        end

        local instType, zoneName, diffIdx, diffName, maxPlayers = ReadLogZone(snap)
        -- Prevent post-Trial phantom dungeon session while still inside the Trial arena zone!
        if trialExitGuardZone then
            if zoneName ~= trialExitGuardZone or LogNowClock() > (trialExitGuardUntil or 0) then
                trialExitGuardZone = nil
                trialExitGuardUntil = 0
            elseif IsTrialZoneName(zoneName) and (instType == "party" or instType == "raid") then
                return false
            end
        end
        -- While a deferred post-Trial log flush is ticking in a Trial zone, do not spawn a dungeon session!
        if deferredLogStopAt and IsTrialZoneName(zoneName) then
            return false
        end

        local wantLog = FileLoggingEnabled() and ShouldLogInstanceType(instType, cfg)
        local isLogging = type(LoggingCombat) == "function" and LoggingCombat()
        local sessionKind = (instType == "party" and "dungeon")
            or (instType == "raid" and "raid")
            or ((instType == "pvp" or instType == "arena") and "pvp")
            or "open_world"
        local wantMeter = ns.Trashed.Wants(sessionKind)

        -- File recording and the in-memory collector have independent lifetimes. In
        -- particular, never merge two entries just because the file stayed open.
        local cur = activeLogSession
        if cur and cur.kind == "manual" and not wantLog and not wantMeter and isLogging then return false end
        if cur and (cur.kind ~= sessionKind or cur.zone ~= zoneName or not (wantLog or wantMeter)) then
            FinalizeActiveSession("left tracked content", false)
        end
        local toggled = false
        if wantLog and not isLogging then
            LoggingCombat(true)
            autoLogOwned, autoLogLastZone, toggled = true, zoneName, true
            AnnounceCombatLog("Combat logging started (" .. zoneName .. ").")
        elseif wantLog and autoLogOwned then
            autoLogLastZone = zoneName
        elseif not wantLog and autoLogOwned and cfg.autoLogStopOutside ~= false then
            if isLogging then LoggingCombat(false); toggled = true end
            autoLogOwned, autoLogLastZone = false, nil
            if toggled then AnnounceCombatLog("Combat logging stopped (left tracked content).") end
        end
        if not activeLogSession then
            if sessionKind == "open_world" and wantMeter and not wantLog and startCombat ~= true then
                -- Wait for combat instead of creating a run for every zone crossed.
                logEventFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
                logEventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
            elseif wantLog or wantMeter then
                BeginLogSession(sessionKind, zoneName, {
                    instType = instType,
                    instanceDiff = diffIdx,
                    difficultyName = diffName,
                    raidSize = maxPlayers,
                })
            else
                SetSessionEventsActive(false)
            end
        end
        return toggled
    end

    function AutoCombatLog.AddNote(text, targetLast)
        local trimmed = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
        if trimmed == "" then return false, "Usage: /thlog note <text>" end
        local nowE = LogNowEpoch()
        local entry = {
            text = trimmed,
            epoch = nowE,
            logTime = FormatCombatLogStamp(nowE),
        }
        if not targetLast and activeLogSession then
            activeLogSession.notes = activeLogSession.notes or {}
            activeLogSession.notes[#activeLogSession.notes + 1] = entry
            return true, "Tagged active session #" .. tostring(activeLogSession.id) .. ": " .. trimmed
        end
        if targetLast then
            local sessions = AutoCombatLog.GetSessions()
            local last = sessions[#sessions]
            if last then
                last.notes = last.notes or {}
                last.notes[#last.notes + 1] = entry
                return true, "Tagged last session #" .. tostring(last.id) .. ": " .. trimmed
            end
        end
        pendingNotes[#pendingNotes + 1] = entry
        return true, "Queued note for next session: " .. trimmed
    end

    function AutoCombatLog.OnDisable()
        FinalizeActiveSession("disabled", true)
        SetSessionEventsActive(false)
        lastFinalizedTrialSession = nil
    end

    function AutoCombatLog.GetSessions()
        LoadHistory()
        return history
    end

    function AutoCombatLog.GetActiveSession()
        return activeLogSession
    end

    function AutoCombatLog.ClearSessions()
        LoadHistory()
        history, oversizedId = { activeLogSession }, nil
        lastFinalizedTrialSession = nil
        previousPersistentBuild = activeLogSession and activeLogSession.build
        previousBuildSessionId = activeLogSession and activeLogSession.id
        pendingNotes = {}
        ns.Trashed.Refresh(true)
        if ns.OnApiReset then ns.OnApiReset("sessions") end
        return true
    end

    function AutoCombatLog.GetStatus()
        local sessions = AutoCombatLog.GetSessions()
        return {
            logging = (type(LoggingCombat) == "function" and LoggingCombat()) and true or false,
            autoOwned = autoLogOwned,
            enabled = config and config.autoCombatLog == true or false,
            zone = autoLogLastZone,
            activeSession = activeLogSession,
            sessionCount = #sessions,
            oversizedId = oversizedId,
            pendingNotes = #pendingNotes,
        }
    end

    if not ns.standalone then
    SLASH_TRASHUILOG1 = "/thlog"
    SLASH_TRASHUILOG2 = "/tuilog"
    local function ManualLogging(on)
        CancelDeferredLogStop()
        LoggingCombat(on)
        autoLogOwned, autoLogLastZone = false, nil
        if on then
            local _, zone = ReadLogZone(lastSnap)
            if not activeLogSession then BeginLogSession("manual", zone) end
            AnnounceCombatLog("Combat logging started manually (" .. zone .. ").")
        else
            if activeLogSession and not ns.Trashed.Wants(activeLogSession.kind) then
                FinalizeActiveSession("manual stop", false)
            end
            AnnounceCombatLog("Combat logging stopped.")
        end
    end

    SlashCmdList.TRASHUILOG = function(msg)
        local raw = type(msg) == "string" and msg:gsub("^%s+", ""):gsub("%s+$", "") or ""
        local low = raw:lower()
        if low:match("^note%s+last%s+") then
            local body = raw:match("^[Nn][Oo][Tt][Ee]%s+[Ll][Aa][Ss][Tt]%s+(.+)$")
            local _, out = AutoCombatLog.AddNote(body, true)
            AnnounceCombatLog(out)
            return
        elseif low:match("^note") then
            local body = raw:match("^[Nn][Oo][Tt][Ee]%s+(.+)$")
            local _, out = AutoCombatLog.AddNote(body, false)
            AnnounceCombatLog(out)
            return
        end
        if type(LoggingCombat) ~= "function" then return end
        if low == "on" or low == "start" then
            ManualLogging(true)
        elseif low == "off" or low == "stop" then
            ManualLogging(false)
        elseif low == "auto" then
            if config then
                config.autoCombatLog = not (config.autoCombatLog == true)
                if ns.SaveActiveProfile then ns.SaveActiveProfile() end
                if ns.RefreshOptions then ns.RefreshOptions(true) end
                AnnounceCombatLog("Auto combat logging " .. (config.autoCombatLog and "enabled." or "disabled."))
                AutoCombatLog.Sync(lastSnap)
            end
        elseif low == "snap" or low == "snapshot" then
            local b = AutoCombatLog.CaptureBuildSnapshot(lastSnap)
            AnnounceCombatLog(string.format("Build snapshot: %s Lv%s · avg iLvl %.1f · talents %s · %d Echoes (%d stacks) · Mastery %.1f%% · Vers %.1f%%",
                tostring(b.className or b.classToken or "?"), tostring(b.level or "?"),
                b.avgIlvl or 0, (b.talents and b.talents.summary ~= "" and b.talents.summary or "--"),
                b.echoes and b.echoes.uniqueCount or 0, b.echoes and b.echoes.totalStacks or 0,
                b.stats and b.stats.masteryPct or 0, b.stats and b.stats.versatilityPct or 0))
        elseif low == "status" then
            local st = AutoCombatLog.GetStatus()
            AnnounceCombatLog(string.format("Combat log: %s · auto=%s · sessions=%d%s%s",
                st.logging and "ON" or "OFF", st.enabled and "ON" or "OFF", st.sessionCount or 0,
                st.zone and (" · zone=" .. st.zone) or "",
                st.oversizedId and (" · #" .. st.oversizedId .. " exceeded the save limit; detail unavailable") or ""))
        elseif low == "clear" then
            AutoCombatLog.ClearSessions()
            AnnounceCombatLog("Cleared saved combat log session history.")
        else
            ManualLogging(not LoggingCombat())
        end
    end
    end
end)()

