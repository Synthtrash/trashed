# Trashed! Combat Analysis FAQ

## Why do some proc buff tooltips show no description right after installing?

In WoW 3.3.5a, proc buff sub-spells like Black Magic, Anticipation, Archmage's Mark, and Edward's Insight store their buff text in `AuraDescription` rather than the spell cast description. The client only exposes that text while the buff is active on your character.

**Fix.** Hit a training dummy or do one pull so your procs trigger once. Trashed! captures each buff's live tooltip text the first time it procs on you and caches it across your account (`accountProgress.meterBuffDescs`). After that, hovering those buffs in the Buffs view shows their real description even out of combat.

## How do dungeon and raid personal bests measure clear speed?

- **Fastest clear.** Measures real wall-clock time from your first pull to the final boss kill, including travel, trash, and RP between packs (formatted as `SS.ccs`, `M:SS.cc`, or `H:MM:SS`).
- **Combat time.** Tracked separately so hovering an Instance PB in `Records` shows both total clear speed and pure combat time.
- **Partial-clear protection.** Zoning out with 0 boss kills never records an Instance PB, and a partial run with fewer bosses killed never overwrites a fuller clear's fastest-clear record.

## How do I compare two runs or boss kills side-by-side?

- **In the compact meter.** Open the `Records` scope and click any Boss PB or Instance PB row. With two or more matching kills or runs saved, Trashed! opens a side-by-side diff (`Prev` vs `PB` or `PB` vs `Last`). Boss PBs compare per-ability DPS, crit %, average hit, and hit count; Instance PBs compare clear time, combat time, DPS, gear slots, and Echo changes. With one saved run, clicking opens that PB.
- **In the timeline.** Use the `Compare` dropdown in the header to overlay a similar saved run (for example, another dummy pull or the same boss) directly on the chart. You get damage and DPS deltas, melee uptime diff, and second-by-second cursor comparisons.

## What is Active Time DPS vs Segment DPS?

- **Active Time** (default on under Recording in `/trashed settings`) divides each player's output by the time they were actively dealing damage or healing, merging gaps under 5 seconds. That matches how modern raid meters handle downtime and RP phases.
- **Segment Time** divides by the full fight duration. Hover any player row to see both rates side-by-side.

## How does the second window (`+2`) work?

Click `+2` in the header or run `/trashed win2` to open a second meter window. It defaults to Healing and can be switched independently to Damage, Healing, Taken, Deaths, Utility, or Procs. Window 2 starts unlocked and has its own lock button (`Lock` or `/trashed lock2`), separate from Window 1.

## Can I run standalone Trashed and TrashHub together?

TrashHub already includes the exact same Trashed! Combat Analysis module. If both addons are enabled at the same time, standalone Trashed! detects TrashHub and yields at load time so nothing double-tracks.
