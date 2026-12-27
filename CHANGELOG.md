# Changelog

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
