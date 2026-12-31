# Trashed! Hard Limitations, Engineering Invariants & Audit Postmortem

Last updated: 2026-12-28
Applies to: `wow-addons/TrashUI/Trashed/` (and standalone `Synthtrash/Trashed` releases).

Read this document before changing any combat math, CLEU parsing, SavedVariables persistence, Timeline rendering, or 3.3.5a UI code in `Trashed!`. Every rule here came from either a real WoW 3.3.5a (build 12340) crash/limit, a real Project Ebonhold live raid/Trial failure, or the 2026-12-28 5-auditor Helium + Neon forensic audit.

---

## 1. Hard Platform, Engine & Server Limitations (Non-Negotiable)

### 1.1 WoW 3.3.5a (Build 12340) C++ Engine
- **Never use `CreateAnimationGroup():Stop()` as a timer.** Calling `:Stop()` on an untargeted `CreateAnimation("Animation")` group hard-crashes `Wow.exe` with `ERROR #132 (0xC0000005)` at `0x0049B130` (null dereference at `0x00000008`). Use a self-detaching helper `CreateFrame("Frame")` `OnUpdate` timer (`w.pbFrame`) instead. Static check must remain at 0 matches for `CreateAnimationGroup`.
- **`GetCurrentResolution()` can return `0` or `-1` on Linux/Wine/windowed/ultrawide clients.** In Lua 5.1, `0` is truthy, so `idx and select(idx, GetScreenResolutions())` throws `index out of range` and aborts file load. Always index via table `{ GetScreenResolutions() }` and check `idx and idx >= 1`.
- **`SetScale(s)` uses frame-local coordinates, not `UIParent` coordinates.** `f:GetCenter()` and `SetPoint("CENTER", UIParent, "CENTER", x, y)` are in `f`'s scaled space (`UIParent / s`), whereas `UIParent:GetCenter()` is in `UIParent` space. Persist window coordinates in `UIParent` units (`fx * s - cx_ui`) and apply via `off / s` so `scale == 1.0` stays identical and `scale ~= 1.0` never teleports on drag/resize/snap.
- **`UnitDetailedThreatSituation` returns `threatvalue` at 100x scale.** Always divide `threatvalue` by `100` before formatting or display.
- **`InCombatLockdown()` returns `false` inside `PLAYER_REGEN_DISABLED`.** Lockdown engages immediately after the event fires. Track explicit `w.inCombat` state on `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED` rather than relying solely on `InCombatLockdown()`.
- **Chat protocol limits (`SendChatMessage`).** Bursting multiple `SendChatMessage` calls in a single frame triggers server anti-spam drops, mutes, or disconnects on 3.3.5a servers. Sending unmatched `|`, control characters (`%c`), or a multi-byte UTF-8 character split mid-codepoint (`<= 255` bytes) can disconnect the client. Always send line 1 immediately and queue lines `2..N` via `OnUpdate` (`~0.3s` pacing), strip bare `|` and `%c`, and truncate at UTF-8 codepoint boundaries (`<= 247` bytes).
- **ScrollFrame dynamic height.** After resizing a `ScrollFrame` scroll child dynamically, call `scroll:UpdateScrollChildRect()` so 3.3.5a updates its cached scroll range.
- **NotoSans & CJK glyphs.** Use only ASCII and NotoSans-safe glyphs (`·`, `×`, `^`, `v`, `>=`, `<=`, `>`) in UI strings (no em/en dashes `–`/`—` in WoW FontStrings). For CJK locales (`zhCN`, `zhTW`, `koKR`), fall back to `STANDARD_TEXT_FONT`, never `ARIALN.TTF`.

### 1.2 Lua 5.1 Compiler & 32-bit `Wow.exe` Numeric Limits
- **Hard compiler ceilings per function/chunk:** `<= 200` active locals, `<= 250` stack slots, `<= 60` upvalues, and `0` unexpected global writes (`GSET`). Enforce via `luac5.1 -p -l` and `python3 tools/trashbugs.py check`.
- **Never write `cond and nil or fallback` (or `cond and false or fallback`).** Because `nil` and `false` are falsy in Lua, that ternary always evaluates to `fallback`. Use an explicit `if ... then ... else ... end`.
- **32-bit MSVC `string.format` traps (`%d`, `%u`, `%x`).** On 32-bit Windows `Wow.exe`, `%d` overflows above `2,147,483,647` (`2^31 - 1`) and `%08x` can saturate `>= 2^31` to `80000000`. Always format large numbers with `%.0f` and format 32-bit hex hashes as two 16-bit halves: `("%04x%04x"):format(math.floor(h / 65536), h % 65536)`.
- **IEEE-754 double integer precision (`2^53 = 9,007,199,254,740,992`).** Multiplying a 32-bit hash directly by FNV prime `16777619` reaches `7.21e16 > 2^53` and loses low bits. Always use the exact split multiply `(h * 403 + (h % 256) * 16777216) % 4294967296` (max intermediate `1.735e12 << 2^53`).
- **Negative rounding & `NaN`/`inf` in formatters.** Never use `math.floor(v + (v >= 0 and 0.5 or -0.5))` (it shifts every negative number down by 1, turning `-1.0` into `-2`). Use `v >= 0 and math.floor(v + 0.5) or math.ceil(v - 0.5)`, normalize `-0` to `0`, guard `v ~= v` (`NaN`) and `±math.huge`, and promote tier boundaries cleanly (`999.95M -> 1.0B`).

### 1.3 CLEU 32-Bit Limits, Server Caps & `OverflowHealth` (Project Ebonhold)
- **Single-hit CLEU > `4,294,967,295` (`2^32 - 1`) cannot be recovered from CLEU alone.** 3.3.5a CLEU carries 32-bit integers:
  - `[CAP_INT32, 2,147,483,647]` and `[CAP_UINT32, 4,294,967,295]` are clamped cap hits (`Extra.IsCapHit`).
  - Negative signed wraps (`2,147,483,648..4,294,967,295`) are **recovered** via `+ 4294967296` and must **not** be flagged as clamped cap hits.
  - Hits `>= 4,294,967,296` wrap past `0` indistinguishably from smaller positive hits; true totals above `2^32 - 1` per hit can only be reconciled via `OverflowHealth` 64-bit HP deltas or server-side Trial scores.
- **CLEU negative sentinels and negative `resisted`.** On 3.3.5a, `overkill = -1` means non-killing blow, `resisted` can be a small negative number (spell vulnerability, e.g. `-500`), and `overhealing`/`blocked`/`absorbed` can emit `-1`. Never blindly unwrap `-1` or small negative `resisted` by `+ 2^32`. Clamp `-1 -> 0` on auxiliary fields and unwrap `resisted` only for deep wrap (`<= -1000000`).
- **`SPELL_MISSED` / `SPELL_PERIODIC_MISSED` / `RANGE_MISSED` / `DAMAGE_SHIELD_MISSED` arg layout.** `a11` is `spellSchool`, `a12` is `missType`, `a13` is `amountMissed`. Never leak `amountMissed` into `excess` (overkill), and always pass `school = tonumber(a11)`. On `ENVIRONMENTAL_MISSED`, `a11` is `amountMissed` and there is no school bitmask (`school = nil`).
- **`OverflowHealth:GetRealHealth(unit)` boundaries.** Only works on active unit tokens (`target`, `focus`, `boss1..boss4`), may return `nil` transiently, and returns 2 values without guaranteeing a 3rd overflow boolean:
  - Never downgrade an `entry.overflow == true` tracker to 32-bit `UnitHealth` (prevents 50B+ phantom drops).
  - Compute `isOverflow` from explicit 3rd bool or `(rCur > 2147483647 or rMax > 2147483647)`.
  - Ignore friendly units (`UnitIsFriend` / `not UnitCanAttack`), clamp `entry.last` when `maxHp` shrinks, exclude `enemyAbsorb` from `realHp[dest].logged`, and expire `Extra.lastKnownHp` across sessions/resets (`<= 2s` freshness).

### 1.4 TrinityCore 3.3.5a Shield Attribution Limits
- **Break-before-damage ordering.** TrinityCore emits `SPELL_AURA_REMOVED` *before* the breaking `*_DAMAGE`/`*_MISSED` event. Soft-remove broken shields (`e.removedAt = now`, `<= 0.15s` grace window) and immediately `table.remove` the soft-removed entry upon its **first** matching absorb so a second hit `0.1s` later cannot double-credit it.
- **School overlap safety.** Unknown incoming school (`a == nil` or `0`) must match **only** all-school wildcard shields (`b == 0`), never school-specific wards (Fire/Frost/Shadow Ward) or Savage Defense.
- **Non-absorb same-named buffs.** Paladin Sacred Shield 30s buff (`53601`) shares a name with the 6s absorb proc (`58597`). Block `53601` explicitly and restrict `Catalog.shieldNames` name fallback to `not spellId or spellId == 0 or spellId >= 100000`.
- **Single hit breaking 2 shields (hard 3.3.5a limit).** Stock 3.3.5a CLEU lacks per-shield `SPELL_ABSORBED` split amounts; a single hit that breaks two shields credits the highest-priority matching shield only.

### 1.5 SavedVariables 6 MB Budget & Non-Ebonhold Portability
- **6 MB `SAVE_BUDGET` and `MAX_EVENTS = 4096`.** Never wipe `rec.meter = nil` when a 0-pull summary fits (`left = space` before the pull loop). When trimming oversized sessions in `Fits()`, degrade gracefully in strict order:
  1. `TrimBulkyShaman` debug arrays
  2. Trim `trace` to newest `2,000` hits
  3. Drop `trace` (`nil`)
  4. Strip per-spell bin maps (`a.sp`/`a.spO`/`a.spR`) from `timeline` bins
  5. Drop verbose per-pull auxiliary maps (`enemyCasts`, `cdEvents`, `groupBuffs`, `enemySpells`, `debuffs`, `realHp`, `buffSpans`, `debuffSpans`)
  6. Drop `timeline`
  7. Trim oldest `pulls`
  8. Wipe `meter` only if even the bare summary cannot fit
- **Per-spell timeline bin math (`a.sp` + `a.spO`).** Never store raw damage conditionally only when `raw ~= effective` (it loses full hits and 100% overkill hits). Store effective in `a.sp[id]` and additive overkill/overheal delta (`raw - effective`) in `a.spO[id]` so `Compact()` merges both linearly and Raw mode is exact (`eff + delta`).
- **Standalone folder names & non-Ebonhold servers.** Detect standalone via `addonName ~= "TrashUI" and addonName ~= "TrashHub"` (handles renamed folders like `Trashed-main`). Gate all Ebonhold-only aura scans, spellbook scans, and `IsSpellKnown` checks in `ReadSnapshot` on `type(_G.ProjectEbonhold) == "table"` (`ExtractionService` and `AAM0x9` are already O(1)-gated by their own global/prefix and shared with `TrashUI` modules).

---

## 2. Audit Findings & Anti-Regression Checklist (2026-12-28)

Keep these invariants intact whenever refactoring:
1. **Active Time for pet owners:** Direct player damage/healing must update `TouchActive` (and `ActorActiveSeconds` takes `max(a.sec, actor.activeSec)`) so pet uptime never collapses owner Active Time.
2. **Multi-caster debuffs & pull cleanup:** Key `Extra.destDebuffs` per `(spellId, caster)` ref-count, clear `destDebuffs`/`debuffCache` in `CloseAuras`, cap GUIDs at 128, and handle `SPELL_AURA_BROKEN` / `SPELL_AURA_BROKEN_SPELL` and `REMOVED_DOSE` reaching `0`.
3. **Trial pull continuity:** Keep active Trials (`TRIAL_PHASE_RUNNING`) as one continuous pull across wave gaps and pass `trial` to `Engage` even if a Trial boss swings first. Only update `best.clearSeconds` on completed speed trials (`trial == 3`).
4. **Council boss aliases (`Bosses.lua`):** Always keep `members` (encounter recognition) separate from `any`/`all` (kill completion) so Phase 1 deaths never mark multi-phase encounters killed.
5. **Pet & source bounds:** Include `owner` in `MAX_PETS` overflow keys (`"pet:<owner>:<name>"`); collapse pet `takenBy`/`receivedBy` under owner; cap `"from:"` enemies and `run.spells`.
6. **Timeline contracts:** Keep 6 Warcraft Logs tabs (`Sources | Targets | Abilities | Combat log | Buffs | Debuffs` + `Split`), no `Raid` tab, no `<< >>` pagination on breakdown or aura tables; render pinned aura overlay bands on `"BORDER"` (above `"BACKGROUND"` plot fill, below `"ARTWORK"` curves) with `T.CoalesceBars` capping textures; keep `buffSpans`/`debuffSpans` session-relative (`<= 64` auras, `<= 128` pairs per aura); handle `effects == 0` / `debuffs == 0` via span fallback or `"Snapshot limit reached (256)"` (and never close CDs on `0`); keep `FoldPullReport` `Targets` tab-aware; keep `Summary only` + `Split` falling back cleanly to table mode; keep `MarkerTip` X-throttled and `burstWindows` nil-guarded.
7. **Window 2 contracts:** Keep docked Window 1 drag/sync-resize working when `meter2Locked == true` (locked Window 2 only blocks independent moves); keep `W.SyncWindow2Segment` free of `and nil or`; keep `W.SyncSecondView` tracking `syncedSecondViewIdx` so Quick Switcher sticks; attach Auto-Hide hover handlers to `f.drag` without disabling mouse input.
8. **Profile contracts:** Merge `TRASHED1:` imports onto `Profiles.Current()` instead of wiping omitted keys; cap import length (`16384`) and strip `[|%c]`; include `timeline*` visual settings in Profile Save/Load/Export/Import while keeping meter presets meter-only.
