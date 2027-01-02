# Changelog

## 1.5.0 (2027-01-02)

Read-only `_G.TrashedAPI` v1 for external addons, ID-first multi-language support with a drop-in French (`frFR`) pack, and combat Resource Gains tracking across the meter, Timeline, and API.

### Highlights

- **Combat Resource Gains (`Resources` meter view & Timeline channel #5).** Tracks Mana, Rage, Energy, Runic Power, Focus, and Runes gained during active pulls and boss fights (`SPELL_ENERGIZE`, `SPELL_PERIODIC_ENERGIZE`, `SPELL_LEECH`, `SPELL_PERIODIC_LEECH`) with player rankings, click-to-drill-down per-spell/power-type breakdowns colored by WoW power type, `/trashed resources` (`mana`, `power`), Window 2 support, and a dedicated **Resource gains** Timeline channel where clicking `Targets` (`Mana`, `Rage`, `Energy`, `Runic Power`) filters both the curve and timestamped Combat log. Includes safe migration for existing `"Death logs"` default-view users and Tier B SavedVariables budget degradation.
- **ID-first localization & French (`frFR`) support.** Added `Trashed/Locale.lua` (74 WotLK/TBC/Classic `Map.dbc` IDs, 541 boss/council NPC IDs across 441 encounters, `0xF130`/`0xF150` GUID parsing, spell IDs resolved via `GetSpellInfo(id)`, and compiled 3.3.5a `GlobalStrings` tooltip filters) and `Trashed/Locales/frFR.lua`. Fixes non-English boss & record detection (Gundrak, Halls of Stone, Pit of Saron vehicle bosses, councils), Timeline Major CDs, Echo source classification (`Open Wounds`, `Double Strike`, and `PerkDatabase` localized lookups), weapon imbues, training dummies, shields, and self-healing cached buff descriptions (`"7 secondes restantes"`). Adding new languages requires only dropping a data pack in `Trashed/Locales/<code>.lua`.
- **Standalone `_G.TrashedAPI` v1 (`docs/API.md`).** Read-only pull/session snapshots and `PULL_ENDED` / `SESSION_ENDED` / `RESET` callbacks for external addons (`OptionalDeps: Trashed`) with `pcall` + deep-copy isolation, logged DPS + solo `OverflowHealth` `realDps`, locale-independent `mapId` / `bossNpcId` / `bossNpcIds` / `encounter` / `triggerSpellId`, and additive `resources` breakdowns.

## 1.4.1 (2026-12-31)

Expanded class burst tracking, encounter and waystone aliases, Options version display, and new `/trashed` slash commands.

### Highlights

- **Expanded 3.3.5a class burst tracking & Ebonhold procs.** Added missing burst cooldown IDs across Mage, Paladin, Rogue, Warrior, Warlock, Druid, Hunter, Priest, and Death Knight (including all `Starfall` ranks, `Combustion` cast + aura, `Metamorphosis` cast + aura, and additional Ebonhold proc trigger mappings).
- **Encounter and waystone aliases.** Added missing Classic, TBC, and WotLK multi-boss encounter aliases (`Bosses.lua`) alongside dungeon and raid waystone aliases (`Ebonhold.lua`).
- **Options version label & slash commands.** Added the addon version next to the title in `/trashed settings` and wired `/trashed help`, `/trashed report`, and `/trashed version`.
- **Standalone cleanup.** Removed outdated standalone FAQ notes and hardened single-copy load guards.

## 1.4.0 (2026-12-28)

Details! parity views, Warcraft Logs-style Timeline Buffs and Debuffs interval bars with click-to-pin graph bands, `OverflowHealth` reconciliation, paced chat reporting, `TRASHED1:` profile sharing, and a 50-fix reliability audit.

### Highlights

- **Warcraft Logs-style Timeline Buffs and Debuffs interval tabs.** Added `Buffs` and `Debuffs` tabs alongside `Sources | Targets | Abilities | Combat log` + `Split`, showing sortable visible-window `Uptime %`, `Apps`, and coalesced inline miniature timeline bars synced with a vertical cursor hairline.
- **Click-to-pin aura overlay bands & full-fight cursor readout.** Left-click any aura row to pin up to 4 translucent vertical highlight bands behind the DPS curves (persisting across zoom, pan, and tab switches; right-click clears). Scrubbing the graph lists active buffs and target debuffs in the headline and top marker strip tooltip, drives full-fight purple `Major CDs` markers from `buffSpans`, and resolves hit `Details` active auras even past the 256-combo snapshot cap.
- **Trial timeline recording & full-fight per-ability curves.** Enabled Timeline and hit-trace recording for Trial of the Champion and Trial of the Crusader, added full-fight split and combined per-ability curves (`a.sp` + additive `a.spO` for exact Raw vs Effective), per-hit active buffs and target debuffs on Combat log hover, right-click step-back navigation, intra-pull raidmate `Compare`, and 5 new breakdown columns (`Min`, `Glance`, `Casts`, `DPC`, `Cap`).
- **Six new meter views, `Shift+Right-click` Quick Switcher, and keybindings.** Added `Absorbs` (TrinityCore priority, school-masked wards, 3.3.5a break-before-damage ordering, Sacred Shield `53601` blocklist), `Overhealing`, `Debuffs`, `Cooldowns`, `Enemy spells` (avoidable damage with victim drilldown), and live `Threat` (scaled `/ 100`). Added 12 Window 2 views, **Sync Window 2 segment**, `Targets` `All`/`Skull`/`Marked` filter, `Utility` potion totals, `Shift`/`Ctrl`/`Alt` live hover expansion, `Shift+Right-click` Quick Switcher, Window Strata & Scale (`70%` to `150%`), 5 Auto-Hide modes, 6 built-in bar textures plus optional `LibSharedMedia-3.0`, and WoW keybindings (`Bindings.xml`).
- **Configurable paced chat reporting & `TRASHED1:` profile export/import.** Report `1` to `25` lines to Raid, Party, Guild, Say, Whisper, or custom channels (`/1..`) with `0.3s` pacing and UTF-8 / escape sanitisation. Export and import checksummed `TRASHED1:` profile strings (including Timeline appearance settings) with safe merge behaviour.
- **Quadrillions, 32-bit server cap flagging & `OverflowHealth` reconciliation.** Added `Q` (Quadrillions) formatting, clamped 32-bit server-cap hit flagging, and Project Ebonhold `OverflowHealth:GetRealHealth` reconciliation with downgrade and max-HP shrink guards.
- **WoW 3.3.5a `#132` crash fix, 50-fix audit & CI guards.** Replaced the `AnimationGroup:Stop()` PB timer with a self-detaching frame timer (fixing `#132` access-violation crashes), fixed `GetCurrentResolution() == 0` load crashes, pet-owner Active Time, `meterScale ~= 100%` drag drift, multi-caster debuff ref-counting, council boss recognition (`Bosses.lua`), sparse-series hover nil arithmetic (`UnderCursor`), graceful 6 MB SavedVariables degradation tiers (including `buffSpans`/`debuffSpans`), and non-Ebonhold 3.3.5a portability. Added [docs/hard-limitations.md](docs/hard-limitations.md) and CI static guards.

## 1.3.1 (2026-12-28)

Slim multi-window layouts, magnetic docking, reorderable Timeline columns, and high-Ash large-number fixes.

### Highlights

- **Monochrome icon header and top-bar timer.** Switched the default header style to compact monochrome icons (metric, scope, report, lock, and settings) with the active view on the left and a muted combat timer beside the icons. You can switch back to text dropdowns (`Text (auto-slim)`) under Layout in `/trashed settings`.
- **Slim side-by-side meters (`180px` minimum width) with live resize reflow.** Lowered the minimum width from `292px` to `180px` with tighter slim columns and automatic `%` share hiding below `255px`. Dragging the `//` handle now reflows the header, columns, bars, and row count live while you drag.
- **Magnetic window snapping, docking, and synced resizing.** Dragging Window 1 or Window 2 near any edge of the other shows an accent snap guide and snaps flush (`2px` gap; hold `Shift` to bypass). Moving Window 1 carries docked Window 2 in lockstep, first Window 2 spawn mirrors Window 1's width and rows next to it showing Healing, and **Resize docked windows together** (default on under Layout) scales both docked windows simultaneously.
- **Temporary 12-second PB header flash.** Hitting a new boss or instance PB briefly flashes green `PB` in the header for 12 seconds before returning to your normal metric title.
- **Configurable and reorderable Timeline breakdown columns.** Open `Cfg` in the Timeline to toggle any of 12 columns (`Amount`, `Share`, `DPS`, `Hits`, `Crit %`, `Avg`, `Max`, `Miss`, `Parry`, `Dodge`, `Block`, `Resist`). Right-click any column header or `Cfg` pill to move it left, `Shift` + right-click to move it right, or click `Reset` for default order. Removed redundant `<< 1-6 of N >>` table pagination and widened `Uptime` and `Near-death` legend labels.
- **Trillions formatting and 32-bit overflow protection.** Added `T` (Trillions) formatting, replaced 32-bit `%d` formatting with `%.0f` so `Full` and `Exact` numbers never overflow past `2.14B` in 32-bit `Wow.exe`, and added signed `int32` wraparound recovery for single hits between `2.14B` and `4.29B`.

## 1.3.0 (2026-12-27)

Initial public standalone release of Trashed! Combat Analysis for WoW 3.3.5a and Project Ebonhold.

### Highlights

- **Smoked glass UI and live settings preview.** Reworked the compact meter, second window, copy popup, timeline, and `/trashed settings` panel with higher-contrast smoked glass chrome, toggle switches, live meter preview, and sheared line-graph sparkline preview.
- **Custom metric order and number formats.** Reorder the metric menu and personal summary footer from settings, and choose between Short (`1.23M`), Compact (`1.2M`), Full (`1,234,567`), or Exact (`1234567`) numbers.
- **Dungeon and raid clear-speed PBs.** Tracks wall-clock clear times (first pull to final boss kill) alongside active combat time, guarded against 0-boss aborts and partial clears overwriting fuller runs.
- **Click-to-compare Records.** Click any Boss PB or Instance PB row in `Records` to inspect or open an instant side-by-side diff (`Prev` vs `PB` or `PB` vs `Last`).
- **Timeline comparison overlay.** Pick a similar saved pull (training dummy, Trial, or boss) from the `Compare` dropdown to overlay a ghost curve with damage, DPS, and melee uptime deltas.
- **Avoidance and mitigation tracking.** Records outgoing and incoming parries, dodges, misses, blocks, resists, immunes, deflects, and evades with colour-coded hit-log results, ability tooltip breakdowns, and a clickable `Avoided` filter pill in the Timeline.
- **Auto-learned proc buff tooltips.** Captures real live `AuraDescription` tooltip text once per buff ID when procs trigger on your character and caches it across your account.
- **Independent second window.** Window 2 (`+2` / `/trashed win2`) starts unlocked and keeps its own lock state separate from Window 1.
