#!/usr/bin/env python3
"""Verify, package, and generate release notes for Trashed! Combat Analysis."""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import zipfile


REPO_ROOT = Path(__file__).resolve().parent.parent
ADDON_DIR = REPO_ROOT / "Trashed"
TOC_PATH = ADDON_DIR / "Trashed.toc"
CHANGELOG_PATH = REPO_ROOT / "CHANGELOG.md"

TOC_VERSION_RE = re.compile(r"^##\s*Version\s*:\s*(.*)$", re.IGNORECASE)
TOC_INTERFACE_RE = re.compile(r"^##\s*Interface\s*:\s*(.*)$", re.IGNORECASE)
SAFE_VERSION_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._+-]*$")
LUAC_LIMITS_RE = re.compile(r"(\d+)\s+slots?,\s+(\d+)\s+upvalues?,\s+(\d+)\s+locals?")
LUAC_FUNC_RE = re.compile(r"^(main|function)\s+<(.+:\d+,\d+)>")
GSET_RE = re.compile(r'^\d+\s+(?:=>\s+)?GSET\s+\d+\s+\d+\s+;\s+"([^"]+)"')
ANIM_GROUP_RE = re.compile(r"\bCreateAnimationGroup\b")
TERNARY_TRAP_RE = re.compile(r"\band\s+(?:nil|false)\s+or\b")

ALLOWED_GLOBALS = frozenset({
    "TrashedAPI",
    "TrashedDB",
    "TrashedCombatDB",
    "TrashUICombatDB",
    "TrashHubCombatDB",
})
ALLOWED_GLOBAL_PREFIXES = (
    "SLASH_TRASHED",
    "SLASH_TRASHUILOG",
    "SLASH_TRASHHUBLOG",
)

REQUIRED_MEDIA = (
    "Media/MeterCog.tga",
    "Media/IconMetric.tga",
    "Media/IconScope.tga",
    "Media/IconReport.tga",
    "Media/IconLock.tga",
    "Media/Trace.tga",
    "Media/NotoSans-Regular.ttf",
    "Media/NotoSans-Bold.ttf",
    "Media/OFL-NotoSans.txt",
)

# WoW 3.3.5a (Lua 5.1) hard compiler limits per function.
MAX_LOCALS = 200
MAX_SLOTS = 250
MAX_UPVALUES = 60

ZIP_EPOCH = (2026, 1, 1, 0, 0, 0)


def parse_toc(toc_path: Path) -> tuple[str | None, str | None, list[str]]:
    """Return (interface, version, ordered_relative_files) from Trashed.toc."""
    interface: str | None = None
    version: str | None = None
    files: list[str] = []
    for raw in toc_path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.lstrip("\ufeff").strip()
        if not line:
            continue
        im = TOC_INTERFACE_RE.match(line)
        if im:
            interface = im.group(1).strip() or None
            continue
        vm = TOC_VERSION_RE.match(line)
        if vm:
            version = vm.group(1).strip() or None
            continue
        if line.startswith("#"):
            continue
        rel = line.replace("\\", "/")
        while rel.startswith("./"):
            rel = rel[2:]
        files.append(rel)
    return interface, version, files


def is_allowed_global(name: str) -> bool:
    if name in ALLOWED_GLOBALS:
        return True
    return any(name.startswith(prefix) for prefix in ALLOWED_GLOBAL_PREFIXES)


def is_excluded(rel_posix: str) -> bool:
    parts = rel_posix.split("/")
    for part in parts:
        low = part.lower()
        if low in (".ds_store", "thumbs.db", "__pycache__") or low.startswith(".git"):
            return True
    last = parts[-1].lower()
    return last.endswith((".bak", ".swp", ".swo")) or last.endswith("~")


def run_check() -> tuple[str, list[str]]:
    """Run TOC, Lua 5.1 syntax/limit, and LuaJIT GSET checks. Return (version, errors)."""
    errors: list[str] = []

    if not ADDON_DIR.is_dir():
        return "", [f"Missing addon directory: {ADDON_DIR}"]
    if not TOC_PATH.is_file():
        return "", [f"Missing manifest: {TOC_PATH}"]

    interface, version, toc_files = parse_toc(TOC_PATH)
    if interface != "30300":
        errors.append(f"Expected '## Interface: 30300' in Trashed.toc, found {interface!r}")
    if not version or not SAFE_VERSION_RE.match(version):
        errors.append(f"Invalid or missing '## Version:' in Trashed.toc: {version!r}")

    disk_files: list[str] = []
    for path in sorted(ADDON_DIR.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ADDON_DIR).as_posix()
        if not is_excluded(rel):
            disk_files.append(rel)
    disk_lower = {f.lower() for f in disk_files}
    toc_lower = {f.lower() for f in toc_files}

    for entry in toc_files:
        if entry.lower() not in disk_lower:
            errors.append(f"Trashed.toc lists missing file: {entry}")

    for rel in disk_files:
        if rel.lower().endswith(".lua") and rel.lower() not in toc_lower:
            errors.append(f"Unlisted Lua file in Trashed/: {rel}")

    for media in REQUIRED_MEDIA:
        if media.lower() not in disk_lower:
            errors.append(f"Missing required media asset: Trashed/{media}")

    lua_files = [ADDON_DIR / f for f in toc_files if f.lower().endswith(".lua") and (ADDON_DIR / f).is_file()]
    max_seen = {"locals": 0, "slots": 0, "upvalues": 0}

    for lua_file in lua_files:
        rel = lua_file.relative_to(REPO_ROOT).as_posix()

        # 1. Lua 5.1 syntax + function limits check.
        proc = subprocess.run(
            ["luac5.1", "-l", "-p", str(lua_file)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        if proc.returncode != 0:
            errors.append(f"{rel}: luac5.1 failed:\n{proc.stderr.strip()}")
        else:
            cur_func = rel
            for line in proc.stdout.splitlines():
                fm = LUAC_FUNC_RE.match(line.strip())
                if fm:
                    cur_func = f"{fm.group(1)} <{fm.group(2)}>"
                    continue
                lm = LUAC_LIMITS_RE.search(line)
                if lm:
                    slots, upvalues, locals_count = (int(lm.group(1)), int(lm.group(2)), int(lm.group(3)))
                    max_seen["slots"] = max(max_seen["slots"], slots)
                    max_seen["upvalues"] = max(max_seen["upvalues"], upvalues)
                    max_seen["locals"] = max(max_seen["locals"], locals_count)
                    if locals_count > MAX_LOCALS:
                        errors.append(f"{rel} ({cur_func}): locals {locals_count} > {MAX_LOCALS}")
                    if slots > MAX_SLOTS:
                        errors.append(f"{rel} ({cur_func}): slots {slots} > {MAX_SLOTS}")
                    if upvalues > MAX_UPVALUES:
                        errors.append(f"{rel} ({cur_func}): upvalues {upvalues} > {MAX_UPVALUES}")

        # 2. Single-file LuaJIT bytecode check for accidental global writes (GSET).
        jit = subprocess.run(
            ["luajit", "-bl", str(lua_file)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        if jit.returncode != 0:
            errors.append(f"{rel}: luajit -bl failed:\n{jit.stderr.strip()}")
        else:
            for line in jit.stdout.splitlines():
                gm = GSET_RE.match(line.strip())
                if gm:
                    sym = gm.group(1)
                    if not is_allowed_global(sym):
                        errors.append(f"{rel}: accidental global write (GSET) to {sym!r}")

        # 3. Static hard-limitation invariants (WoW 3.3.5a #132 crash & Lua 5.1 ternary traps).
        src_text = lua_file.read_text(encoding="utf-8", errors="replace")
        if ANIM_GROUP_RE.search(src_text):
            errors.append(f"{rel}: forbidden CreateAnimationGroup usage (WoW 3.3.5a #132 crash)")
        if TERNARY_TRAP_RE.search(src_text):
            errors.append(f"{rel}: forbidden Lua 5.1 'and nil/false or' ternary trap")

    if not errors:
        print(
            f"Trashed v{version}: {len(lua_files)} Lua files OK "
            f"(peak locals {max_seen['locals']}/{MAX_LOCALS}, "
            f"slots {max_seen['slots']}/{MAX_SLOTS}, "
            f"upvalues {max_seen['upvalues']}/{MAX_UPVALUES}, 0 unexpected GSET)"
        )
    return version or "", errors


def build_package(out_dir: Path) -> int:
    version, errors = run_check()
    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    out_dir.mkdir(parents=True, exist_ok=True)
    zip_name = f"Trashed-{version}.zip"
    zip_path = out_dir / zip_name
    sha_path = out_dir / f"{zip_name}.sha256"

    files: list[tuple[str, Path]] = []
    for path in sorted(ADDON_DIR.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ADDON_DIR).as_posix()
        if is_excluded(rel):
            continue
        files.append((rel, path))

    dir_set: set[str] = {"Trashed"}
    for rel, _ in files:
        parent = PurePosixPath(rel).parent
        while str(parent) != ".":
            dir_set.add(f"Trashed/{parent.as_posix()}")
            parent = parent.parent

    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for d in sorted(dir_set):
            zi = zipfile.ZipInfo(d + "/", date_time=ZIP_EPOCH)
            zi.create_system = 3
            zi.external_attr = (0o40755 << 16) | 0x10
            zf.writestr(zi, b"")
        for rel, path in files:
            zi = zipfile.ZipInfo(f"Trashed/{rel}", date_time=ZIP_EPOCH)
            zi.create_system = 3
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.external_attr = 0o100644 << 16
            zf.writestr(zi, path.read_bytes(), compresslevel=9)

    digest = hashlib.sha256(zip_path.read_bytes()).hexdigest()
    sha_path.write_text(f"{digest}  {zip_name}\n", encoding="utf-8")

    # Verify archive integrity.
    with zipfile.ZipFile(zip_path, "r") as zf:
        bad = zf.testzip()
        if bad is not None:
            print(f"ERROR: corrupted entry in archive: {bad}", file=sys.stderr)
            return 1
        names = set(zf.namelist())
        if "Trashed/Trashed.toc" not in names:
            print("ERROR: Trashed/Trashed.toc missing from packaged zip", file=sys.stderr)
            return 1

    print(f"Built {zip_path} ({zip_path.stat().st_size} bytes, sha256 {digest[:12]}...)")
    print(f"Wrote {sha_path}")
    return 0


def read_valid_version() -> str | None:
    if not TOC_PATH.is_file():
        print(f"ERROR: missing manifest: {TOC_PATH}", file=sys.stderr)
        return None
    _, version, _ = parse_toc(TOC_PATH)
    if not version or not SAFE_VERSION_RE.match(version) or version.startswith(("v", "V")):
        print(f"ERROR: invalid or missing '## Version:' in Trashed.toc: {version!r}", file=sys.stderr)
        return None
    return version


def extract_notes(out_path: Path | None) -> int:
    version = read_valid_version()
    if not version:
        return 1

    section_lines: list[str] = []
    if CHANGELOG_PATH.is_file():
        lines = CHANGELOG_PATH.read_text(encoding="utf-8").splitlines()
        in_section = False
        in_fence = False
        header_re = re.compile(rf"^##\s+{re.escape(version)}(?:\s|$)")
        for line in lines:
            if line.strip().startswith("```"):
                in_fence = not in_fence
            if not in_fence and line.startswith("## "):
                if in_section:
                    break
                if header_re.match(line):
                    in_section = True
                    continue
            elif in_section:
                section_lines.append(line)

    body = "\n".join(section_lines).strip()
    install_block = (
        f"## Install\n\n"
        f"1. Download `Trashed-{version}.zip` below.\n"
        f"2. Extract it into `Interface/AddOns/` so the path is `Interface/AddOns/Trashed/Trashed.toc`.\n"
        f"3. `/reload` in-game and run `/trashed settings` to customise.\n"
    )
    notes = f"{install_block}\n{body}\n" if body else install_block

    if out_path:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(notes, encoding="utf-8")
    else:
        print(notes, end="")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("check", help="Validate TOC, Lua 5.1 syntax/limits, and global writes")
    sub.add_parser("version", help="Print the version string from Trashed/Trashed.toc")
    p_pkg = sub.add_parser("package", help="Build Trashed-<version>.zip and .sha256")
    p_pkg.add_argument("--out", type=Path, default=REPO_ROOT / "dist", help="Output directory")
    p_notes = sub.add_parser("notes", help="Extract release notes for the current version")
    p_notes.add_argument("--out", type=Path, default=None, help="Write notes to file instead of stdout")

    args = parser.parse_args()
    if args.cmd == "version":
        version = read_valid_version()
        if not version:
            return 1
        print(version)
        return 0
    if args.cmd == "check":
        _, errors = run_check()
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1 if errors else 0
    if args.cmd == "package":
        return build_package(args.out)
    if args.cmd == "notes":
        return extract_notes(args.out)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
