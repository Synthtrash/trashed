# Changelog

## 1.3.1 (2026-12-28)

Slim multi-window layouts, magnetic docking, Warcraft Logs-style Timeline upgrades, Details! parity views, high-Ash 32-bit cap handling, and a full 50-fix reliability audit.

### Highlights

- **Monochrome icon header and top-bar timer.** Switched the default header style to compact monochrome icons (metric, scope, report, lock, and settings) with the active view on the left and a muted combat timer beside the icons. You can switch back to text dropdowns (`Text (auto-slim)`) under Layout in `/trashed settings`.
- **Slim side-by-side meters (`180px` minimum width) with live resize reflow.** Lowered the minimum width from `292px` to `180px` with tighter slim columns and automatic `%` share hiding below `255px`. Dragging the `//` handle reflows the header, columns, bars, and row count live while you drag.
- **Magnetic window snapping, docking, synced resizing, and segment sync.** Dragging Window 1 or Window 2 near any edge of the other shows an accent snap guide and snaps flush (`2px` gap; hold `Shift` to bypass). Moving Window 1 carries docked Window 2 in lockstep, first Window 2 spawn mirrors Window 1's width and rows next to it showing Healing, **Resize docked windows together** scales both docked windows simultaneously, and **Sync Window 2 segment** keeps both windows on the same pull.
- **Temporary 12-second PB header flash.** Hitting a new boss or instance PB briefly flashes green `PB` in the header for 12 seconds (via a safe self-detaching frame timer, avoiding WoW 3.3.5a `AnimationGroup:Stop()` `#132` crashes) before returning to your normal metric title.
- **Six new meter views, `Shift+Right-click` Quick Switcher, and keybindings.** Added `Absorbs` (TrinityCore priority and school-masked wards with 3.3.5a break-before-damage ordering), `Overhealing`, `Debuffs`, `Cooldowns`, `Enemy spells` (avoidable damage with victim drilldown), and live `Threat` (properly scaled `/ 100`). Added 12 Window 2 views, `Targets` `All`/`Skull`/`Marked` filter, `Utility` potion totals, `Shift`/`Ctrl`/`Alt` live hover expansion, `Shift+Right-click` Quick Switcher, Window Strata & Scale (`70%` to `150%`), 5 Auto-Hide modes, 6 built-in bar textures plus optional `LibSharedMedia-3.0`, and WoW keybindings (`Bindings.xml`).
- **Configurable paced chat reporting and `TRASHED1:` profile export/import.** Report `1` to `25` lines to Raid, Party, Guild, Say, Whisper, or joined custom channels (`/1..`) with `0.3s` pacing and UTF-8 / escape sanitisation to prevent 3.3.5a chat drops or disconnects. Export and import checksummed `TRASHED1:` profile strings (including Timeline appearance settings) with safe merge behaviour.
- **Warcraft Logs-style Timeline upgrades.** Added Trial of the Champion and Trial of the Crusader timeline recording, full-fight per-ability split and combined curves (`a.sp` + additive `a.spO` for exact Raw vs Effective), Warcraft Logs-style **Buffs** and **Debuffs** interval tabs with coalesced inline timeline bars, click-to-pin translucent overlay bands (up to 4 pinned auras on the DPS graph), full-fight cursor aura readout and 256-cap snapshot fallback, per-hit active buffs and target debuffs on Combat log hover, right-click step-back navigation, intra-pull raidmate `Compare`, and 17 toggleable/reorderable breakdown columns (`Min`, `Glance`, `Casts`, `DPC`, `Cap` added alongside avoidance stats). Removed redundant `<< 1-6 of N >>` table pagination.
- **Quadrillions, 32-bit server cap handling, and `OverflowHealth` reconciliation.** Added `T` (Trillions) and `Q` (Quadrillions) formatting, replaced 32-bit `%d` formatting with `%.0f`, recovered signed `int32` wrapped single hits (`2.15B` to `4.29B`), flagged clamped 32-bit cap hits, and wired Project Ebonhold `OverflowHealth:GetRealHealth` reconciliation with downgrade and max-HP shrink guards.
- **50-fix forensic audit and permanent hard-limitations register.** Fixed `GetCurrentResolution() == 0` custom-resolution load crash, pet-owner Active Time inflation, `meterScale ~= 100%` drag coordinate drift, multi-caster debuff ref-counting, council encounter recognition (`Bosses.lua`), graceful 6 MB SavedVariables degradation tiers, and non-Ebonhold 3.3.5a portability. Added [docs/hard-limitations.md](docs/hard-limitations.md) and CI static guards.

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
