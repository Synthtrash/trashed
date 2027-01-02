# TrashedAPI (v1)

`Trashed` exposes a read-only global Lua API at `_G.TrashedAPI` so external addons (build evaluators, trackers, WeakAuras) can read combat summaries, Echo/Affix breakdowns, and 64-bit `OverflowHealth` reconciliation without coupling `Trashed` to any framework.

## Integration Rules

- **No hard dependency:** `Trashed` stays standalone. Consuming addons should add `## OptionalDeps: Trashed` in their `.toc` and guard access with `if _G.TrashedAPI then ... end`.
- **Player-only in v1:** Snapshots summarize the local player (including pets, totems, and guardians rolled up under the player, flagged via `isPet`).
- **Read-only snapshots & crash isolation:** Every getter and callback receives a fresh copy of the snapshot table, and callbacks run inside `pcall`.
- **Fire-all, consumer filters:** `PULL_ENDED` fires on every closed pull (including short one-shots and training dummies) so consumers apply their own duration, boss, dummy, solo, or Torment filters.
- **Locale-independent keys:** `Trashed` uses numeric IDs (`mapId`, `bossNpcId`, `bossNpcIds`, `spellId`, `triggerSpellId`) and canonical keys (`encounter`, `"Echo"`, `"Affix"`, `"Native"`, `"Other"`, `"SHAMAN"`, `"raid"`) as the source of truth so snapshots compare cleanly across client languages. Display labels (`name`, `zone`) reflect the local client language; `trigger` is localized via `GetSpellInfo(triggerSpellId)` when `triggerSpellId` is set, otherwise an English fallback label or origin `kind` (see below).

## Methods

```lua
-- Version & state
local apiVersion, addonVersion = TrashedAPI.GetVersion() -- e.g. 1, "1.4.1"
local active = TrashedAPI.IsRecording()                  -- boolean

-- Event subscriptions (owner is a unique string such as "EbonBuilds"; re-registering overwrites)
local ok, err = TrashedAPI.RegisterCallback(owner, event, fn)
local ok = TrashedAPI.UnregisterCallback(owner, event)   -- omit event to remove all for owner

-- Events:
--   "PULL_ENDED"    -> fn(summary)  fired whenever a pull closes
--   "SESSION_ENDED" -> fn(summary)  fired when a dungeon/raid/trial/open-world session finalizes
--   "RESET"         -> fn()         fired when live meter or session history is cleared

-- On-demand queries
local pull = TrashedAPI.GetLastPull()          -- latest closed PullSummary or nil
local live = TrashedAPI.GetCurrentPull()       -- live in-progress PullSummary or nil
local sess = TrashedAPI.GetLastSession()       -- latest finalized SessionSummary or nil
local list = TrashedAPI.GetSessions(limit)     -- newest-first array of SessionSummary tables

-- Spell classification
local kind, triggerName, isPeriodic, triggerSpellId = TrashedAPI.ClassifySpell(spellId, spellName)
-- kind: "Echo" | "Affix" | "Native" | "Other"
-- triggerName: localized spell name via GetSpellInfo(triggerSpellId) when triggerSpellId is set,
--              an English fallback label when triggerSpellId is nil (e.g. "Killing blow"),
--              origin kind ("Echo"/"Affix") for mapped child spells without an explicit parent entry,
--              or nil for direct native spells
-- triggerSpellId: numeric parent trigger spell ID if known, else nil
```

## Snapshot Schema (`PullSummary` / `SessionSummary`)

```lua
{
    apiVersion   = 1,
    kind         = "pull",            -- "pull" | "session"
    sessionId    = 14,
    pullNumber   = 3,                 -- nil when kind == "session"
    pullCount    = 1,                 -- total pulls when kind == "session"
    name         = "Patchwerk",       -- boss/mob name (pull) or zone/trial name (session)
    zone         = "Naxxramas",
    mapId        = 533,               -- WotLK 3.3.5a Map.dbc ID or nil
    bossNpcId    = 16028,             -- primary boss NPC entry ID (first of bossNpcIds) or nil
    bossNpcIds   = { 16028 },         -- deduped boss NPC entry IDs (pull or across session pulls) or nil
    encounter    = "patchwerk",       -- canonical folded encounter key (pulls only) or nil
    instanceType = "raid",            -- "open_world" | "party" | "raid" | "trial"
    isBoss       = true,
    isDummy      = false,
    torment      = 4,                 -- integer tier (0 = Normal, 1+ = Torment) or nil
    groupSize    = 1,                 -- 1 = solo, >1 = party/raid
    duration     = 42.60,             -- fight seconds
    activeTime   = 41.20,             -- player active seconds
    endedAt      = 1798769000,        -- Unix epoch seconds

    player = {
        name             = "Player",
        classToken       = "SHAMAN",
        level            = 80,
        avgIlvl          = 232.4,
        damageRaw        = 18420000,
        damageEffective  = 17950000,
        dps              = 421361,    -- logged effective / duration
        activeDps        = 435680,    -- logged effective / activeTime
        realDps          = 450704,    -- OverflowHealth dropped / duration (ONLY when groupSize == 1; nil in groups)
        realActiveDps    = 466019,    -- OverflowHealth dropped / activeTime (ONLY when groupSize == 1; nil in groups)
        healingEffective = 412000,
        hps              = 9671,
        deaths           = 0,
        capHits          = 2,         -- int32/uint32 cap hits detected in CLEU
    },

    -- 64-bit OverflowHealth real-HP reconciliation (nil if no HP drop or cap hits recorded)
    realHp = {
        scope         = "solo",       -- "solo" | "group" (total enemy HP dropped across the fight)
        dropped       = 19200000,
        healed        = 0,
        logged        = 17950000,
        excess        = 1250000,
        overflow      = true,
        capHits       = 2,
        realDps       = 450704,       -- dropped / duration
        realActiveDps = 466019,       -- dropped / activeTime
    },

    -- Pre-rolled totals by origin (player damage only)
    byOrigin = {
        Echo   = { raw = 9200000, effective = 9000000, share = 0.501, dps = 211268, activeDps = 218447 },
        Affix  = { raw = 1100000, effective = 1050000, share = 0.058, dps = 24648,  activeDps = 25485 },
        Native = { raw = 8120000, effective = 7900000, share = 0.440, dps = 185446, activeDps = 191748 },
        Other  = { raw = 0,       effective = 0,       share = 0,     dps = 0,      activeDps = 0 },
    },

    -- Player's per-spell breakdown keyed by numeric spellId (pets/totems rolled in with isPet = true)
    spells = {
        [1063079] = {
            id             = 1063079,
            name           = "Stormfang",
            kind           = "Echo",           -- "Echo" | "Affix" | "Native" | "Other"
            trigger        = "Windfury Attack",-- GetSpellInfo(triggerSpellId) when set (localized); else English fallback label (e.g. "Killing blow"), origin kind ("Echo"/"Affix") for mapped children without an explicit parent, or nil for direct native spells
            triggerSpellId = 25504,            -- numeric parent trigger spell ID if known, else nil
            isPeriodic     = false,
            isPet      = false,
            raw        = 3200000,
            effective  = 3150000,
            share      = 0.175,            -- fraction of player damageEffective (0..1)
            dps        = 73944,
            hits       = 142,
            crits      = 58,
            casts      = 0,
            maxHit     = 48200,
            capHits    = 0,
        },
    },

    -- Local player's own combat resource gains (excluding pets), keyed by numeric WoW powerType (nil if no gains recorded)
    -- Power type keys: 0 = Mana, 1 = Rage, 2 = Focus, 3 = Energy, 5 = Runes, 6 = Runic Power
    resources = {
        total = 18450,
        byPower = {
            [0] = {
                name    = "Mana",
                total   = 18450,
                perSec  = 433,            -- total / duration
                ticks   = 42,
                maxGain = 1450,
                spells = {
                    [57669] = {
                        id      = 57669,
                        name    = "Replenishment",
                        total   = 12400,
                        share   = 0.672,  -- fraction of this powerType total (0..1)
                        perSec  = 291,    -- total / duration
                        ticks   = 28,
                        maxGain = 480,
                        from    = "Ally", -- nil for self-cast gains, ally's name for a single external caster, or "Multiple" if multiple sources granted that spell
                    },
                },
            },
        },
    },

    -- Active build snapshot captured by Trashed (nil if unavailable)
    build = {
        classToken      = "SHAMAN",
        talentsSummary  = "0/53/18",
        echoes          = { [200608] = 3, [1063079] = 2 }, -- spellId -> stack count
        uniqueEchoes    = 18,
        totalEchoStacks = 31,
        masteryPct      = 24.5,
        versatilityPct  = 11.2,
    },
}
```

## Usage Examples

### 1. `.toc` declaration (consumer addon)

```text
## OptionalDeps: Trashed
```

### 2. Pull-ended Echo performance collector

```lua
local function OnPullEnded(pull)
    if pull.isDummy or pull.duration < 10 then return end
    if pull.player.damageEffective <= 0 then return end

    -- Prefer 64-bit solo realActiveDps when OverflowHealth triggered, else logged activeDps
    local effectiveDps = pull.player.realActiveDps or pull.player.activeDps
    local echoShare = pull.byOrigin.Echo.share

    local echoResults = {}
    for spellId, s in pairs(pull.spells) do
        if s.kind == "Echo" and s.effective > 0 then
            echoResults[spellId] = {
                dps     = s.dps,
                share   = s.share,
                hits    = s.hits,
                stacks  = pull.build and pull.build.echoes[spellId] or nil,
                trigger = s.trigger,
            }
        end
    end

    -- Consume { class = pull.player.classToken, torment = pull.torment,
    --           dps = effectiveDps, echoShare = echoShare, echoes = echoResults }
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local api = _G.TrashedAPI
    if not api then return end
    local major = api.GetVersion()
    if major ~= 1 then return end

    api.RegisterCallback("MyAddon", "PULL_ENDED", OnPullEnded)
end)
```

### 3. On-demand query & spell classification

```lua
local api = _G.TrashedAPI
if api then
    local last = api.GetLastPull()
    if last then
        print(string.format(
            "%s (%.1fs): %.0f active DPS (Echoes %.1f%%)",
            last.name, last.duration, last.player.activeDps, last.byOrigin.Echo.share * 100
        ))
    end

    local kind, trigger, isPeriodic, triggerSpellId = api.ClassifySpell(1063079)
    -- "Echo", "Windfury Attack", false, 25504
end
```
