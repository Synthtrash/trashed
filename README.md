<p align="center">
  <img src="docs/images/banner.jpg" alt="Trashed! Combat Analysis for WoW 3.3.5a" width="100%">
</p>

<p align="center">
  A combat meter, timeline analyser, and personal best tracker for WoW 3.3.5a and Project Ebonhold.
</p>

Old 3.3.5a meters tell you who topped the fight, then stop there. Trashed! is built so you can actually figure out why a pull felt good or went sideways. You get live DPS, healing, absorbs, raid-wide death recaps, wall-clock clear times, side-by-side run comparisons, and a second-by-second timeline, without dragging down your framerate on that potato of yours.

## Install

1. Download the latest `Trashed-X.X.X.zip` from [Releases](https://github.com/Synthtrash/Trashed/releases).
2. Extract it into your `Interface/AddOns/` folder so the path looks like `Interface/AddOns/Trashed/Trashed.toc`.
3. Restart the game or run `/reload`.
4. Type `/trashed settings` to tweak the layout, or click the gear icon in the meter header.

If you downloaded the repository source instead of a release zip, copy the inner `Trashed/` folder into `Interface/AddOns/`.

## What it tracks

![Compact live damage meter](docs/images/meter.png)

- **Damage, healing, and shields.** Live player, pet, and spell breakdowns with both Active Time DPS (merges downtime gaps under 5 seconds, enabled by default) and Segment DPS. Hover any player to see both numbers together. Healing tracks overheal percentages and shield absorbs.
- **Taken and raid-wide death recaps.** Records incoming damage and death logs for everyone in your party or raid, not just yourself, so you can see the exact hit sequence that flattened someone (and whether they stood in it again).
- **Buffs and procs.** Tracks active buff uptime and learns live proc descriptions (such as Black Magic, Anticipation, and Archmage's Mark) the first time they trigger on your character.
- **Avoidance and mitigation.** Logs outgoing and incoming parries, dodges, misses, blocks, resists, immunes, deflects, and evades without skewing your DPS maths, so you know when to blame expertise instead of RNG.
- **Dungeon, raid, and boss personal bests.** Tracks your fastest boss kills and real wall-clock dungeon or raid clear times from first pull to final boss kill. Partial clears and 0-boss zone-outs never overwrite a fuller run's PB, so no cheesing the timer.

## Timeline and comparisons

Click `TL` in the meter header or run `/trashed timeline` to open the full fight graph.

![Interactive combat timeline and ability breakdown](docs/images/timeline.jpg)

- **Line graph and compact HUD.** Switch between the full smoked-glass timeline (`Lines`) and a 295px compact `HUD` mode. Toggle curve styles (`2px`, `3px`, `Fill`), time granularity, gridlines, and 5 marker lanes (`Uptime`, `Burst`, `Near-death`, `Death`, and `Major CDs`) from the `Cfg` popover.
- **Compare similar runs.** Pick any saved pull on the same boss or training dummy from the `Compare` dropdown to overlay a ghost curve at `t = 0`. The header shows your damage, DPS, and melee uptime delta, and hovering the graph gives second-by-second deltas.
- **Avoided hits and configurable columns.** The hit log highlights parries, dodges, misses, and partial blocks or resists. Click the `Avoided` pill on the uptime row to jump straight to every swing the boss laughed off, or open `Cfg` to toggle and reorder `Miss`, `Parry`, `Dodge`, `Block`, and `Resist` columns right in the breakdown table (right-click any header to slide it left, `Shift` + right-click to slide it right).
- **Click-to-diff Records.** Open the `Records` scope in the compact meter and click any Boss PB or Instance PB row. With two or more matching kills or runs saved, Trashed! opens a side-by-side comparison (`Prev` vs `PB` or `PB` vs `Last`). Boss PBs compare per-ability DPS, crit %, average hit, and hit count; Instance PBs compare clear time, combat time, DPS, gear slots, and Echoes.

## Layout and multi-window

![Trashed settings panel with live meter and timeline sparkline preview](docs/images/settings.jpg)

- **Second window (`+2`) with magnetic docking.** Click `+2` in the header or run `/trashed win2` to open a second meter that mirrors Window 1's width and rows and docks right beside it showing Healing. Snap the two windows together on any side (hold `Shift` to bypass), drag Window 1 to move both as one, and resize both together live down to `180px` for slim side-by-side meters.
- **Compact icon header and top-bar timer.** Uses clean monochrome header icons with your active view and combat timer along the top bar by default, or switch to `Text (auto-slim)` under Layout in `/trashed settings`.
- **Report and copy.** Click `Rep` to post summaries to chat or open a clean copy box for Discord, ready for flexing or gentle raid-lead intervention.
- **Custom menus and numbers.** Reorder metrics and footer stats in `/trashed settings`, and switch number formatting between Short (`1.23M`), Compact (`1.2M`), Full (`1,234,567`), and Exact (`1234567`).
- **Smoked glass UI.** Built on a clean dark chrome with subtle top catchlight, live meter and line-graph previews in settings, and full colour and profile customisation.

## Built for low CPU overhead - That's right, even your potato!

Trashed! does no idle `OnUpdate` polling when you are out of combat. Palettes, styles, and buff descriptions are cached once, irrelevant combat log noise gets binned immediately, and heavy timeline maths only runs when you open the graph.

## Slash commands

| Command                                                     | Action                                                                                          |
| ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `/trashed`                                                  | Toggle meter visibility                                                                         |
| `/trashed settings`                                         | Open settings with live preview                                                                 |
| `/trashed timeline`                                         | Open the combat timeline (`/trashed graph` also works)                                          |
| `/trashed win2`                                             | Toggle the second meter window                                                                  |
| `/trashed lock` / `/trashed lock2`                          | Lock or unlock Window 1 / Window 2                                                              |
| `/trashed clickthrough`                                     | Toggle mouse click-through on Window 1                                                          |
| `/trashed active`                                           | Toggle Active Time DPS vs Segment DPS                                                           |
| `/trashed records`                                          | Open Personal Bests and side-by-side diffs                                                      |
| `/trashed deaths`                                           | Open raid-wide death recaps                                                                     |
| `/trashed runs` / `/trashed pulls` / `/trashed bosses`      | Jump to run, pull, or boss history                                                              |
| `/trashed world`                                            | Toggle open-world recording                                                                     |
| `/trashed solo` / `/trashed pets` / `/trashed compact`      | Toggle solo filter, pet splitting, or compact rows                                              |
| `/trashed raw`                                              | Toggle raw output (include overkill and overheal)                                               |
| `/trashed damage` / `healing` / `taken` / `buffs` / `procs` | Jump straight to a metric view (`received`, `targets`, `survival`, `utility`, `type` also work) |

## Addon API

External addons can consume combat summaries, Echo/Affix breakdowns, and `OverflowHealth` reconciliation via `_G.TrashedAPI` without any hard dependency. See [docs/API.md](docs/API.md) for the v1 schema and integration examples.

## FAQ

See [docs/FAQ.md](docs/FAQ.md) for common questions, including why Ebonhold proc tooltips populate after your first pull and how wall-clock clear PBs work.

## Licence

Code is released under the [MIT License](LICENSE). Bundled Noto Sans fonts are licensed under the SIL Open Font License (`Trashed/Media/OFL-NotoSans.txt`).
