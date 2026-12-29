#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Automated verification for modules/windows-icons/ using ONLY tiny synthetic
# fake files (synthetic PNGs + synthetic valid PE32+ DLL with RT_GROUP_ICON &
# RT_ICON PNG/DIB resources + fake WIM archive built on the fly with 7z).
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd -- "$here/../.." && pwd)"

python3 - "$root" <<'PY'
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

root = Path(sys.argv[1])
wi_dir = root / "modules" / "windows-icons"
importer = wi_dir / "import"
mapping_path = wi_dir / "mapping.json"

# 1. Verify mapping.json contains names/IDs only (no binary/image/audio/cursor files in modules/windows-icons/)
for p in wi_dir.rglob("*"):
    assert p.suffix.lower() not in (".png", ".ico", ".svg", ".jpg", ".jpeg", ".bmp", ".dll", ".mun", ".wim", ".iso", ".wav", ".ogg", ".oga", ".cur", ".ani"), (
        f"forbidden binary/media asset in tracked module dir: {p}"
    )
mapping = json.loads(mapping_path.read_text(encoding="utf-8"))
assert mapping.get("format") == 1
assert "files" in mapping["entries"] and "terminal" in mapping["entries"] and "start-logo" not in mapping["entries"]
assert "message-new-instant" in mapping.get("sounds", {}) and "default" in mapping.get("cursors", {})

# Helper: generate minimal valid RGBA PNG bytes of given size & color
def make_png(size: int, rgba: tuple[int, int, int, int]) -> bytes:
    r, g, b, a = rgba
    row = b"\x00" + bytes((r, g, b, a)) * size
    raw = row * size
    def chunk(tag: bytes, payload: bytes) -> bytes:
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")

# Helper: generate a 32-bit BGRA ICO DIB (legacy non-PNG icon resource)
def make_dib32(size: int, bgra: tuple[int, int, int, int]) -> bytes:
    hdr = struct.pack("<IiiHHIIiiII", 40, size, size * 2, 1, 32, 0, size * size * 4, 0, 0, 0, 0)
    pixels = bytes(bgra) * (size * size)
    mask_stride = ((size + 31) // 32) * 4
    mask = b"\x00" * (mask_stride * size)
    return hdr + pixels + mask

# Helper: generate a 1-bit monochrome DIB + AND mask (classic Windows beam/cross cursor)
def make_dib1(size: int) -> bytes:
    hdr = struct.pack("<IiiHHIIiiII", 40, size, size * 2, 1, 1, 0, 0, 0, 0, 2, 0)
    palette = bytes((0, 0, 0, 0, 255, 255, 255, 0))
    stride = ((size + 31) // 32) * 4
    xor_bits = b"\xff" * (stride * size)
    # Alternate opaque/transparent columns via AND mask
    and_bits = b"\xaa" * (stride * size)
    return hdr + palette + xor_bits + and_bits

# Helper: generate a Windows .cur file wrapping a DIB
def make_cur(size: int, dib: bytes, xhot: int = 0, yhot: int = 0) -> bytes:
    hdr = struct.pack("<HHH", 0, 2, 1)
    bw = size if size < 256 else 0
    entry = struct.pack("<BBBBHHII", bw, bw, 0, 0, xhot, yhot, len(dib), 22)
    return hdr + entry + dib

# Helper: generate a 2-frame Windows .ani (RIFF ACON) cursor
def make_ani(frame1: bytes, frame2: bytes, jiffies: int = 6) -> bytes:
    def riff_chunk(tag: bytes, payload: bytes) -> bytes:
        pad = b"\x00" if (len(payload) & 1) else b""
        return tag + struct.pack("<I", len(payload)) + payload + pad
    anih = struct.pack("<9I", 36, 2, 2, 0, 0, 0, 1, jiffies, 1)
    rate = struct.pack("<2I", jiffies, jiffies * 2)
    fram = b"fram" + riff_chunk(b"icon", frame1) + riff_chunk(b"icon", frame2)
    body = b"ACON" + riff_chunk(b"anih", anih) + riff_chunk(b"rate", rate) + riff_chunk(b"LIST", fram)
    return b"RIFF" + struct.pack("<I", len(body)) + body

# Helper: generate minimal valid RIFF/WAVE PCM bytes
def make_wav(samples: int = 16) -> bytes:
    data = b"\x00\x00" * samples
    fmt = struct.pack("<HHIIHH", 1, 1, 8000, 16000, 2, 16)
    body = b"WAVEfmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", len(data)) + data
    return b"RIFF" + struct.pack("<I", len(body)) + body

# Helper: build a minimal synthetically valid PE32+ file with a .rsrc section
# containing RT_ICON (3) and RT_GROUP_ICON (14) entries.
def make_synthetic_pe(groups: dict[int, list[tuple[int, bytes]]]) -> bytes:
    rsrc_rva = 0x1000
    rsrc_raw_ptr = 0x200

    # Assign sequential RT_ICON IDs
    rt_icons: list[tuple[int, bytes]] = []
    rt_groups: list[tuple[int, bytes]] = []
    next_icon_id = 1
    for gid, imgs in sorted(groups.items()):
        gbuf = bytearray(struct.pack("<HHH", 0, 1, len(imgs)))
        for sz, blob in imgs:
            iid = next_icon_id
            next_icon_id += 1
            rt_icons.append((iid, blob))
            bw = sz if sz < 256 else 0
            gbuf.extend(struct.pack("<BBBBHHIH", bw, bw, 0, 0, 1, 32, len(blob), iid))
        rt_groups.append((gid, bytes(gbuf)))

    # Build .rsrc section layout:
    # root dir (2 entries: type 3, type 14)
    # -> type dirs (len(rt_icons), len(rt_groups))
    # -> lang dirs (1 entry each)
    # -> data entry descriptors (16 bytes each)
    # -> raw payload blobs
    buf = bytearray()

    def alloc(n: int) -> int:
        off = len(buf)
        buf.extend(b"\x00" * n)
        return off

    def write_dir(off: int, items: list[tuple[int, bool, int]]) -> None:
        struct.pack_into("<IIHHHH", buf, off, 0, 0, 0, 0, 0, len(items))
        p = off + 16
        for key, is_dir, target in items:
            val = (0x80000000 | target) if is_dir else target
            struct.pack_into("<II", buf, p, key, val)
            p += 8

    root_off = alloc(16 + 2 * 8)
    icon_type_off = alloc(16 + len(rt_icons) * 8)
    grp_type_off = alloc(16 + len(rt_groups) * 8)
    write_dir(root_off, [(3, True, icon_type_off), (14, True, grp_type_off)])

    def populate_type(type_off: int, entries: list[tuple[int, bytes]]) -> None:
        name_items = []
        for eid, blob in entries:
            lang_off = alloc(16 + 8)
            leaf_off = alloc(16)
            blob_off = alloc(len(blob))
            buf[blob_off : blob_off + len(blob)] = blob
            struct.pack_into("<IIII", buf, leaf_off, rsrc_rva + blob_off, len(blob), 0, 0)
            write_dir(lang_off, [(1033, False, leaf_off)])
            name_items.append((eid, True, lang_off))
        write_dir(type_off, name_items)

    populate_type(icon_type_off, rt_icons)
    populate_type(grp_type_off, rt_groups)

    rsrc_bytes = bytes(buf)
    rsrc_raw_size = ((len(rsrc_bytes) + 511) // 512) * 512
    rsrc_padded = rsrc_bytes + b"\x00" * (rsrc_raw_size - len(rsrc_bytes))

    # Build DOS + PE32+ headers (fits in 0x200 bytes)
    hdr = bytearray(rsrc_raw_ptr)
    hdr[0:2] = b"MZ"
    pe_off = 0x80
    struct.pack_into("<I", hdr, 60, pe_off)
    hdr[pe_off : pe_off + 4] = b"PE\x00\x00"
    opt_size = 240  # standard PE32+ optional header size
    struct.pack_into("<HHIIIHH", hdr, pe_off + 4, 0x8664, 1, 0, 0, 0, opt_size, 0x2022)
    opt_off = pe_off + 24
    struct.pack_into("<H", hdr, opt_off, 0x20B)  # PE32+
    struct.pack_into("<I", hdr, opt_off + 108, 16)  # NumberOfRvaAndSizes
    # DataDirectory[2] = Resource Table (offset 112 + 16 = 128)
    struct.pack_into("<II", hdr, opt_off + 128, rsrc_rva, len(rsrc_bytes))
    # Section table: .rsrc
    sec_off = opt_off + opt_size
    hdr[sec_off : sec_off + 8] = b".rsrc\x00\x00\x00"
    struct.pack_into("<IIII", hdr, sec_off + 8, len(rsrc_bytes), rsrc_rva, rsrc_raw_size, rsrc_raw_ptr)
    return bytes(hdr) + rsrc_padded

def run_imp(*args, expect_ok=True):
    proc = subprocess.run(
        [sys.executable, str(importer), *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if expect_ok and proc.returncode != 0:
        raise AssertionError(f"import {args} failed ({proc.returncode}): {proc.stderr}\n{proc.stdout}")
    return proc

with tempfile.TemporaryDirectory(prefix="muda-wi-test-") as td:
    base = Path(td)
    win_src = base / "fake-windows"
    dest_dir = base / "private-out"

    # Build synthetic Windows tree (PE DLL/EXE + UWP PNGs dark/light + Start logo)
    (win_src / "Windows" / "SystemResources").mkdir(parents=True)
    (win_src / "Windows" / "System32").mkdir(parents=True)
    (win_src / "Program Files" / "WindowsApps" / "Microsoft.WindowsCalculator_11.0").mkdir(parents=True)
    (win_src / "Program Files" / "WindowsApps" / "Microsoft.WindowsNotepad_11.0").mkdir(parents=True)
    (win_src / "Windows" / "SystemApps" / "MicrosoftWindows.Client.Core_1000").mkdir(parents=True)

    # Synthetic imageres.dll.mun with PNGs + a 32-bit DIB icon (group 3 = folder, 109 = computer, 162 = explorer, 174 = zip, 5323 = terminal)
    imageres_pe = make_synthetic_pe({
        3: [(16, make_dib32(16, (0, 200, 255, 255))), (32, make_png(32, (255, 200, 0, 255))), (48, make_png(48, (255, 200, 0, 255)))],
        109: [(24, make_png(24, (40, 120, 220, 255))), (48, make_png(48, (40, 120, 220, 255)))],
        162: [(16, make_png(16, (250, 190, 40, 255))), (24, make_png(24, (250, 190, 40, 255))), (32, make_png(32, (250, 190, 40, 255))), (48, make_png(48, (250, 190, 40, 255)))],
        174: [(24, make_png(24, (200, 160, 40, 255)))],
        5323: [(16, make_png(16, (30, 30, 30, 255))), (24, make_png(24, (30, 30, 30, 255))), (32, make_png(32, (30, 30, 30, 255)))],
    })
    (win_src / "Windows" / "SystemResources" / "imageres.dll.mun").write_bytes(imageres_pe)

    taskmgr_pe = make_synthetic_pe({
        107: [(16, make_png(16, (0, 160, 240, 255))), (24, make_png(24, (0, 160, 240, 255))), (48, make_png(48, (0, 160, 240, 255)))],
    })
    (win_src / "Windows" / "System32" / "Taskmgr.exe").write_bytes(taskmgr_pe)

    # Synthetic UWP dark/light icons (distinct pixel colors to prove polarity separation!)
    calc_dir = win_src / "Program Files" / "WindowsApps" / "Microsoft.WindowsCalculator_11.0"
    for sz in (16, 24, 32, 48):
        (calc_dir / f"CalculatorAppList.targetsize-{sz}_altform-unplated.png").write_bytes(make_png(sz, (20, 140, 255, 255)))
        (calc_dir / f"CalculatorAppList.targetsize-{sz}_altform-lightunplated.png").write_bytes(make_png(sz, (10, 90, 200, 255)))

    note_dir = win_src / "Program Files" / "WindowsApps" / "Microsoft.WindowsNotepad_11.0"
    for sz in (16, 24, 32, 48):
        (note_dir / f"NotepadAppList.targetsize-{sz}_altform-unplated.png").write_bytes(make_png(sz, (80, 180, 255, 255)))

    start_dir = win_src / "Windows" / "SystemApps" / "MicrosoftWindows.Client.Core_1000"
    for sz in (24, 32):
        (start_dir / f"StartButton.targetsize-{sz}_altform-unplated.png").write_bytes(make_png(sz, (96, 205, 255, 255)))
        (start_dir / f"StartButton.targetsize-{sz}_altform-lightunplated.png").write_bytes(make_png(sz, (0, 103, 192, 255)))

    # Synthetic Windows Media sounds (valid WAVs + one corrupt non-WAV that must be skipped)
    media_dir = win_src / "Windows" / "Media"
    media_dir.mkdir(parents=True)
    (media_dir / "Windows Notify System Generic.wav").write_bytes(make_wav(32))
    (media_dir / "Windows Critical Stop.wav").write_bytes(make_wav(24))
    (media_dir / "Windows Hardware Insert.wav").write_bytes(b"NOT-A-VALID-WAV-FILE")

    # Synthetic Windows Cursors (32-bit white Aero .cur used for both light & dark per Win11, 1-bit monochrome .cur, 2-frame .ani)
    cur_dir = win_src / "Windows" / "Cursors"
    cur_dir.mkdir(parents=True)
    (cur_dir / "aero_arrow.cur").write_bytes(make_cur(24, make_dib32(24, (255, 255, 255, 255)), xhot=2, yhot=3))
    (cur_dir / "beam_r.cur").write_bytes(make_cur(16, make_dib1(16), xhot=8, yhot=8))
    (cur_dir / "aero_busy.ani").write_bytes(
        make_ani(
            make_cur(24, make_dib32(24, (240, 120, 0, 255)), xhot=12, yhot=12),
            make_cur(24, make_dib32(24, (0, 120, 240, 255)), xhot=12, yhot=12),
            jiffies=6,
        )
    )

    # 2. Import from mounted directory
    res = json.loads(run_imp(str(win_src), "--dest", str(dest_dir), "--json").stdout)
    assert res["matchedRoles"] >= 8, res
    assert res["matchedSounds"] == 2, f"expected 2 valid sounds (skipping corrupt wav): {res}"
    assert res["matchedCursorsLight"] == 3 and res["matchedCursorsDark"] == 3, res

    dark_theme = dest_dir / "icons" / "Muda-Windows-Private-dark"
    light_theme = dest_dir / "icons" / "Muda-Windows-Private"
    sound_theme = dest_dir / "sounds" / "Muda-Windows-Private"
    assert (dark_theme / "index.theme").is_file()
    assert (light_theme / "index.theme").is_file()
    assert "Inherits=Win11-dark," in (dark_theme / "index.theme").read_text(encoding="utf-8")
    assert "Inherits=Win11," in (light_theme / "index.theme").read_text(encoding="utf-8")

    # Verify freedesktop sound theme + aliases + corrupt WAV skipped
    assert (sound_theme / "index.theme").is_file()
    assert "Inherits=freedesktop" in (sound_theme / "index.theme").read_text(encoding="utf-8")
    assert (sound_theme / "stereo" / "message-new-instant.wav").read_bytes().startswith(b"RIFF")
    bell_alias = sound_theme / "stereo" / "bell.wav"
    assert bell_alias.is_symlink() and os.readlink(bell_alias) == "message-new-instant.wav"
    assert (sound_theme / "stereo" / "dialog-error.wav").is_file()
    assert not (sound_theme / "stereo" / "device-added.wav").exists(), "corrupt wav must be skipped"

    # Verify Xcursor binary headers, hotspots, white Aero pointers in both light & dark, 1-bit DIB, and 2-frame .ani
    light_def = (light_theme / "cursors" / "default").read_bytes()
    dark_def = (dark_theme / "cursors" / "default").read_bytes()
    assert light_def.startswith(b"Xcur") and dark_def.startswith(b"Xcur")
    assert light_def == dark_def, "Windows 11 keeps white Aero pointers in both light and dark modes"
    _hsz, _ct, _sub, _ver, cw, ch, cx, cy, _cd = struct.unpack_from("<IIIIIIIII", light_def, 16 + 12)
    assert (cw, ch, cx, cy) == (24, 24, 2, 3), (cw, ch, cx, cy)
    lp_alias = light_theme / "cursors" / "left_ptr"
    assert lp_alias.is_symlink() and os.readlink(lp_alias) == "default"
    text_cur = (light_theme / "cursors" / "text").read_bytes()
    assert text_cur.startswith(b"Xcur")
    wait_cur = (light_theme / "cursors" / "wait").read_bytes()
    assert wait_cur.startswith(b"Xcur")
    _, _, ani_ntoc = struct.unpack_from("<III", wait_cur, 4)
    assert ani_ntoc == 2, f"expected 2 animated frames in Xcursor, got {ani_ntoc}"

    # Verify dark vs light polarity actually preserved distinct PNG bytes
    calc_dark = (dark_theme / "24x24" / "apps" / "accessories-calculator.png").read_bytes()
    calc_light = (light_theme / "24x24" / "apps" / "accessories-calculator.png").read_bytes()
    assert calc_dark != calc_light, "dark and light UWP variants must stay distinct"

    # Verify DIB-converted 16x16 folder icon is valid PNG
    folder_16 = (dark_theme / "16x16" / "places" / "folder.png").read_bytes()
    assert folder_16.startswith(b"\x89PNG\r\n\x1a\n")

    # Verify alias symlinks
    dolphin_alias = dark_theme / "24x24" / "apps" / "org.kde.dolphin.png"
    assert dolphin_alias.is_symlink() and os.readlink(dolphin_alias) == "system-file-manager.png"
    assert (dark_theme / "24x24" / "apps" / "utilities-system-monitor.png").is_file()
    # The picture of that name in the package is Windows Update, so the free start logo stays
    assert not (dark_theme / "24x24" / "places" / "start-here.png").exists()

    # 3. Verify status command
    st = json.loads(run_imp("status", "--dest", str(dest_dir), "--json").stdout)
    assert st["installed"] is True and st["soundTheme"] is True and st["cursorTheme"] is True, st

    # 4. Verify 7z WIM archive import if 7z is available
    seven_z = shutil.which("7z") or shutil.which("7zz")
    if seven_z:
        wim_path = base / "fake-install.wim"
        proc = subprocess.run(
            [seven_z, "a", "-twim", str(wim_path), "."],
            cwd=str(win_src),
            capture_output=True,
            text=True,
            check=False,
        )
        assert proc.returncode == 0, f"7z -twim failed: {proc.stderr}"
        wim_dest = base / "private-wim-out"
        res_wim = json.loads(run_imp(str(wim_path), "--dest", str(wim_dest), "--json").stdout)
        assert res_wim["matchedRoles"] >= 8 and res_wim["matchedSounds"] == 2 and res_wim["matchedCursorsLight"] == 3, res_wim
        assert (wim_dest / "icons" / "Muda-Windows-Private-dark" / "24x24" / "apps" / "system-file-manager.png").is_file()
        assert (wim_dest / "icons" / "Muda-Windows-Private" / "24x24" / "apps" / "accessories-calculator.png").is_file()
        assert (wim_dest / "icons" / "Muda-Windows-Private" / "cursors" / "default").read_bytes().startswith(b"Xcur")
        assert (wim_dest / "sounds" / "Muda-Windows-Private" / "stereo" / "message-new-instant.wav").is_file()
        run_imp("remove", "--dest", str(wim_dest))
        assert not wim_dest.exists()

    # 5. Safety & graceful fallback tests
    # Refuse writing inside repo
    bad_repo = run_imp(str(win_src), "--dest", str(root / "build" / "should-not-write"), expect_ok=False)
    assert bad_repo.returncode != 0
    assert not (root / "build" / "should-not-write").exists()

    # Refuse writing inside ANY arbitrary git repository (even outside REPO_ROOT)
    fake_git = base / "some-git-repo"
    (fake_git / ".git").mkdir(parents=True)
    bad_git = run_imp(str(win_src), "--dest", str(fake_git / "nested" / "icons-out"), expect_ok=False)
    assert bad_git.returncode != 0, "must refuse --dest below any .git directory"
    assert not (fake_git / "nested").exists()

    # Free-space precheck unit check (fails cleanly when required bytes exceed disk free space)
    import importlib.machinery, importlib.util
    loader = importlib.machinery.SourceFileLoader("muda_winicons_import", str(importer))
    spec = importlib.util.spec_from_loader("muda_winicons_import", loader)
    assert spec and spec.loader
    imp_mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(imp_mod)
    try:
        imp_mod.ensure_free_space(base, 10**18)
        raise AssertionError("ensure_free_space must fail for impossibly large archive")
    except RuntimeError as exc:
        assert "insufficient disk space" in str(exc)

    # Verify .ani seq length cap rejects hostile oversized sequences
    f1 = make_cur(16, make_dib32(16, (255, 255, 255, 255)))
    huge_seq = struct.pack("<300I", *([0] * 300))
    anih_big = struct.pack("<9I", 36, 1, 300, 0, 0, 0, 1, 6, 1)
    fram_big = b"fram" + b"icon" + struct.pack("<I", len(f1)) + f1 + (b"\x00" if len(f1) & 1 else b"")
    body_big = (
        b"ACON"
        + b"anih" + struct.pack("<I", len(anih_big)) + anih_big
        + b"seq " + struct.pack("<I", len(huge_seq)) + huge_seq
        + b"LIST" + struct.pack("<I", len(fram_big)) + fram_big
    )
    assert imp_mod.parse_ani_frames(b"RIFF" + struct.pack("<I", len(body_big)) + body_big) == []

    # Settings pictures: found inside the .pri by content, whatever comes before or after them;
    # a cut-off PNG at the end and a picture nobody asked for are left out
    import hashlib
    wanted, other = make_png(40, (0, 120, 212, 255)), make_png(40, (9, 9, 9, 255))
    pri_src = base / "pri_src"
    pri = pri_src / "Windows/SystemResources/Windows.UI.SettingsAppThreshold/Windows.UI.SettingsAppThreshold.pri"
    pri.parent.mkdir(parents=True)
    pri.write_bytes(b"mrm_pri2junk" + other + b"\0\1" + wanted + b"x" + wanted[:-6])
    pri_map = dict(mapping, settingsPictures=dict(mapping["settingsPictures"], sha256={
        "nav/home-40.png": hashlib.sha256(wanted).hexdigest(), "nav/system-40.png": "0" * 64}))
    map_file = base / "pri.json"
    map_file.write_text(json.dumps(pri_map), encoding="utf-8")
    pri_dest = base / "pri_dest"
    got = json.loads(run_imp(str(pri_src), "--dest", str(pri_dest), "--mapping", str(map_file), "--json").stdout)
    assert got["matchedSettingsPictures"] == 1 and got["missingSettingsPictures"] == ["nav/system-40.png"], got
    assert (pri_dest / "settings/nav/home-40.png").read_bytes() == wanted
    assert len(list((pri_dest / "settings").rglob("*.png"))) == 1
    pri_map["settingsPictures"]["sha256"] = {"../../escape.png": "0" * 64}
    map_file.write_text(json.dumps(pri_map), encoding="utf-8")
    assert run_imp(str(pri_src), "--dest", str(pri_dest), "--mapping", str(map_file), expect_ok=False).returncode != 0

    # Missing source keeps existing theme intact
    bad_src = run_imp(str(base / "missing.iso"), "--dest", str(dest_dir), expect_ok=False)
    assert bad_src.returncode != 0
    assert (dark_theme / "index.theme").is_file(), "failed import must never damage existing theme"

    # Refuse remove on unmanaged directory
    unmanaged = base / "unmanaged"
    unmanaged.mkdir()
    (unmanaged / "keep.txt").write_text("do not delete", encoding="utf-8")
    bad_rm = run_imp("remove", "--dest", str(unmanaged), expect_ok=False)
    assert bad_rm.returncode != 0
    assert (unmanaged / "keep.txt").is_file()

    # Remove deletes ONLY dest_dir, leaving sibling files untouched
    sibling = base / "sibling.txt"
    sibling.write_text("keep", encoding="utf-8")
    run_imp("remove", "--dest", str(dest_dir))
    assert not dest_dir.exists()
    assert sibling.is_file()

    # Status when absent -> exit 0, installed: false (free icons/cursors/sounds fallback)
    st_off = json.loads(run_imp("status", "--dest", str(dest_dir), "--json").stdout)
    assert st_off["installed"] is False and st_off["soundTheme"] is False and st_off["cursorTheme"] is False, st_off

print("PASS: modules/windows-icons synthetic PE/UWP/sounds/cursors/WIM/safety suite")
PY
