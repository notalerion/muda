#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Mouse pointers: each style has its own, and the user may choose another for it.

    pointers.py list STYLE                 JSON: what there is, with a picture of each, and what the style wears
    pointers.py wear STYLE                 puts on the pointer of the style; fetches or makes it when it is not here. Answers like list
    pointers.py set STYLE THEME SIZE       chooses it for that style ("" as THEME: the style's own again). Answers like list

More words at the end: the pointers the style names itself (tokens.pointer of its profile), the best first.

The choice is in access.json: {"pointers": {style: {"theme", "size"}}, "pointerTheme", "pointerSize"}; the last two are what is worn
now, for the next login (hypr/variables.lua) and for themes/apply.py.
"""
import contextlib, hashlib, io, json, os, re, shutil, struct, subprocess, sys, tempfile
from pathlib import Path

HOME = Path.home()
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "muda/access.json"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "muda/pointers"
HERE = Path(__file__).resolve().parent
ROOTS = [DATA / "icons", HOME / ".icons", DATA / "muda/private/windows-icons/icons", Path("/usr/share/icons")]
PRIVATE = ROOTS[2] / "Muda-Windows-Private/cursors"

SMOOTH = "Muda-Windows-Smooth"
URL = "https://github.com/ful1e5/Bibata_Cursor/releases/download/v2.0.7/%s.tar.xz"
FETCH = {
    "Bibata-Modern-Ice": "a68cae60c4dc706350e194ebc91c5fe48bc7bc9d59e119555834a2a7ee5078ef",
    "Bibata-Modern-Classic": "7d3495864e5bbef02f5e77de760b2905903b63c71495a78ef6306d19a3b556d8",
    "Bibata-Modern-Amber": "58b7ac00ed3cb45acb6b917cb9807a553873f1cca5c91348c4abaebe638e5884",
    "Bibata-Original-Ice": "c96ec7515179cadcefa30f7aefd449830e4e0ab878ee13afbc96aa5906692916",
    "Bibata-Original-Classic": "158b2e7e1b7f6d0eec1af80a93172960dd083b652fef7589575ee984673cc468",
}
# The same ones drawn in lines (hyprcursor, SVG): Hyprland uses these, and they stay sharp when the pointer grows
LINES = "https://github.com/LOSEARDES77/Bibata-Cursor-hyprcursor/releases/download/v1.1/hypr_%s.tar.gz"
LINES_SUM = {
    "Bibata-Modern-Ice": "d5f8124479cd3ab67ab68547aa2313a67cd8da56a8660495f5f547bba3d2d102",
    "Bibata-Modern-Classic": "eb64ccdf80ef6b4db5a5a3e904b2eb7c03975c265933477b2052b319eb704f6e",
    "Bibata-Modern-Amber": "f18dce83675bd92d4e52a2e3550f5794edb15a37f6516491b833a3c3cd0714c9",
    "Bibata-Original-Ice": "71bda135b2c83f519ce7d1a8574c8562f9aa4d9cad551d823539830e9f2407c4",
    "Bibata-Original-Classic": "31802b21b71ced916a63e16b3857a624bd8d32d42a114187799e575f66c2a213",
}
BROUGHT = ("Muda-Fluent", "Muda-Dots")  # in own/, made by make.py: there without a network
NAMES = {SMOOTH: "Windows 11", "Muda-Fluent": "Fluent, blue ring", "Muda-Dots": "Dots, black", "Bibata-Modern-Ice": "Round, white", "Bibata-Modern-Classic": "Round, black", "Bibata-Modern-Amber": "Round, amber",
         "Bibata-Original-Ice": "Sharp, white", "Bibata-Original-Classic": "Sharp, black", "Muda-Windows-Private": "Windows 11, small pixels",
         "breeze_cursors": "Breeze, black", "Breeze_Light": "Breeze, white", "WhiteSur-cursors": "WhiteSur"}
OWN = {"windows": ([SMOOTH, "Muda-Fluent", "Bibata-Modern-Ice"], 32), "nothing": (["Muda-Dots", "Bibata-Modern-Classic"], 24), "": (["Bibata-Modern-Ice"], 24)}
LAST = ["breeze_cursors", "Adwaita"]  # without a network


def read(path):
    """Pictures of an Xcursor file: {size: [(width, height, xhot, yhot, delay, BGRA)]}"""
    d, out = path.read_bytes(), {}
    if d[:4] != b"Xcur":
        return out
    for i in range(struct.unpack_from("<I", d, 12)[0]):
        kind, size, at = struct.unpack_from("<3I", d, 16 + 12 * i)
        if kind == 0xFFFD0002:
            w, h, x, y, delay = struct.unpack_from("<5I", d, at + 16)
            out.setdefault(size, []).append((w, h, x, y, delay, d[at + 36:at + 36 + w * h * 4]))
    return out


def write(path, frames):
    """frames: [(size, width, height, xhot, yhot, delay, BGRA)]"""
    at, toc, body = 16 + 12 * len(frames), b"", b""
    for size, w, h, x, y, delay, pixels in frames:
        toc += struct.pack("<3I", 0xFFFD0002, size, at + len(body))
        body += struct.pack("<9I", 36, 0xFFFD0002, size, 1, w, h, x, y, delay) + pixels
    path.write_bytes(b"Xcur" + struct.pack("<3I", 16, 0x10000, len(frames)) + toc + body)


def picture(frame):
    from PIL import Image
    return Image.frombuffer("RGBa", frame[:2], frame[5], "raw", "BGRa", 0, 1)


def beam():
    """The I of text: Windows draws it by itself, so that no file has it"""
    from PIL import Image, ImageDraw
    big = Image.new("RGBA", (512, 512))
    pen = ImageDraw.Draw(big)
    for grow, ink in ((14, "black"), (0, "white")):
        for x0, y0, x1, y1 in ((118, 40, 142, 296), (84, 30, 176, 50), (84, 286, 176, 306)):
            pen.rectangle((x0 - grow, y0 - grow, x1 + grow, y1 + grow), fill=ink)
    small = big.resize((128, 128), Image.LANCZOS).convert("RGBa")
    return 128, [(128, 128, 32, 42, 0, small.tobytes("raw", "BGRa"))]


def smooth(folder):
    """Windows' own pointers from its large drawings: its small ones are set pixel by pixel, with steps in every line"""
    from PIL import Image, ImageFilter
    (folder / "cursors").mkdir(parents=True)
    links = {}
    for file in sorted(PRIVATE.iterdir()):
        if file.is_symlink():
            links[file.name] = os.readlink(file)
            continue
        sizes = read(file)
        if sizes:
            make(folder, file.name, max(sizes), sizes[max(sizes)], Image, ImageFilter)
    if not (PRIVATE / "text").exists():
        make(folder, "text", *beam(), Image, ImageFilter)
        links |= {"xterm": "text", "ibeam": "text"}
    for name, to in links.items():
        (folder / "cursors" / name).symlink_to(to)


def make(folder, name, big, drawn, Image, ImageFilter):
    out = []
    for size in (24, 28, 32, 40, 48, 64, 80, 96):
        for frame in drawn:
            scale, pad = size / big, max(4, big // 16)
            im = Image.new("RGBa", (frame[0] + 2 * pad, frame[1] + 2 * pad))
            im.paste(picture(frame), (pad, pad))
            if len(drawn) == 1 and name != "text":  # the thin line around it would be lost
                wide = max(1, round(big / 32 * (0.9 if size < 48 else 0.5) / 2))
                edge = im.getchannel("a").filter(ImageFilter.MaxFilter(2 * wide + 1))
                under = Image.merge("RGBA", [Image.new("L", im.size)] * 3 + [edge])
                im = Image.alpha_composite(under, im.convert("RGBA")).convert("RGBa")
            w, h = max(1, round(im.width * scale)), max(1, round(im.height * scale))
            im = im.resize((w, h), Image.LANCZOS)
            box = im.getbbox() or (0, 0, 1, 1)
            hot = [min(max(0, round((frame[2 + k] + pad) * scale) - box[k]), (box[2 + k] - box[k]) - 1) for k in (0, 1)]
            im = im.crop(box)
            out.append((size, im.width, im.height, *hot, frame[4], im.tobytes("raw", "BGRa")))
    write(folder / "cursors" / name, out)


def traced(frame, outline):
    """SVG of one picture: a line round every flat colour of it"""
    from PIL import Image, ImageChops, ImageFilter
    k, pad = 1024 // frame[0], frame[0] // 16  # room around it: some touch the edge
    im = Image.new("RGBa", (frame[0] + 2 * pad, frame[1] + 2 * pad))
    im.paste(picture(frame), (pad, pad))
    colours = {px[1] for px in im.convert("RGBA").getcolors(1 << 16) if px[1][3] > 200 and max(px[1][:3]) - min(px[1][:3]) > 100}
    im = im.resize((im.width * k, im.height * k), Image.LANCZOS).convert("RGBA")
    alpha = im.getchannel("A").point(lambda v: 255 * (v > 127))
    inks = {"#000000": (0, 0, 0), "#ffffff": (255, 255, 255), "#c42b1c": (196, 10, 10), "#0078d7": (32, 128, 224), "#26c6ee": (32, 200, 235)}
    if not colours:
        inks = dict(list(inks.items())[:2])
    table = Image.new("P", (1, 1))
    table.putpalette([v for ink in inks.values() for v in ink] + [0] * (768 - 3 * len(inks)))
    flat = im.convert("RGB").quantize(palette=table, dither=Image.Dither.NONE)

    def path(mask):
        bits = mask.point(lambda v: 0 if v else 255).convert("1")
        svg = subprocess.run(["potrace", "-s", "-t", "500", "-a", "1.1", "-O", "0.6", "-o", "-", "-"], timeout=10, check=True, capture_output=True,
                             input=b"P4 %d %d\n" % bits.size + bits.point(lambda v: 255 - v).tobytes()).stdout.decode()
        return " ".join(re.findall(r'<path d="([^"]*)"', svg))

    parts = {ink: ImageChops.multiply(flat.point([255 * (i == n) for i in range(256)], "L").convert("L"), alpha) for n, ink in enumerate(inks)}
    under = max((ink for ink in ("#000000", "#0078d7") if ink in parts), key=lambda ink: parts[ink].histogram()[255])
    if colours and under != "#000000":  # the ring, perhaps beside an arrow: between black and white there is no blue
        ring = ImageChops.lighter(parts["#0078d7"], parts["#26c6ee"]).filter(ImageFilter.BoxBlur(9)).point(lambda v: 255 * (v > 127))
        parts["#0078d7"], parts["#26c6ee"] = ring, ImageChops.multiply(parts["#26c6ee"], ring)
        alpha, under = ImageChops.subtract(alpha, ring), "#000000"
    # potrace counts in tenths from the bottom left; the picture is 128 on a sheet of 144, seen from 6
    unit = 128 / 10240
    body = f'<path fill="{under}" stroke="{under}" stroke-width="{outline / unit if under == "#000000" else 0:.0f}" stroke-linejoin="round" d="{path(alpha)}"/>'
    for ink, mask in parts.items():
        if ink != under and mask.histogram()[255] > 400:
            body += f'<path fill="{ink}" fill-rule="evenodd" d="{path(mask)}"/>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="6 6 128 128">'
            f'<g transform="translate(0 144) scale({unit} {-unit})">{body}</g></svg>'), [(frame[i] * 128 / frame[0] + 2) / 128 for i in (2, 3)]


def lines(folder):
    """Windows' own pointers as lines, for Hyprland"""
    (folder / "hyprcursors").mkdir()
    also = {}
    for file in PRIVATE.iterdir():
        if file.is_symlink():
            also.setdefault(os.readlink(file), []).append(file.name)
    import zipfile
    drawings = [(f.name, read(f)) for f in sorted(PRIVATE.iterdir()) if not f.is_symlink()]
    if not (PRIVATE / "text").exists():
        drawings.append(("text", dict([beam()])))
    for name, sizes in drawings:
        if not sizes:
            continue
        drawn = sizes[max(sizes)]
        meta = ""
        with zipfile.ZipFile(folder / "hyprcursors" / f"{name}.hlc", "w", zipfile.ZIP_DEFLATED) as pack:
            for i, frame in enumerate(drawn):
                svg, hot = traced(frame, 0 if name == "text" else 3)
                pack.writestr(f"{i:02}.svg", svg)
                meta += f"define_size = 0, {i:02}.svg" + (f", {frame[4]}" if len(drawn) > 1 else "") + "\n"
            for other in also.get(name, ["xterm", "ibeam"] if name == "text" else []):
                meta += f"define_override = {other}\n"
            pack.writestr("meta.hl", f"resize_algorithm = none\nhotspot_x = {hot[0]:.4f}\nhotspot_y = {hot[1]:.4f}\n\n" + meta)
    (folder / "manifest.hl").write_text(f"name = {folder.name}\ndescription = Made on this computer from its own Windows files\nversion = 1\ncursors_directory = hyprcursors\n")


def sharpen(theme, folder):
    """The drawing in lines beside the pictures, where there is one"""
    if (folder / "manifest.hl").exists() or folder.parent != ROOTS[0] or theme not in (SMOOTH, *LINES_SUM):
        return
    try:
        with tempfile.TemporaryDirectory(dir=folder.parent, prefix=".pointer-") as temp:
            new = Path(temp) / theme
            new.mkdir()
            if theme == SMOOTH:
                lines(new)
            else:
                unpack(LINES % theme, LINES_SUM[theme], new)
            shutil.rmtree(folder / "hyprcursors", ignore_errors=True)
            (new / "hyprcursors").rename(folder / "hyprcursors")
            (new / "manifest.hl").rename(folder / "manifest.hl")
    except (OSError, ValueError, ImportError, subprocess.SubprocessError) as e:
        print(f"{theme}: {e}", file=sys.stderr)


def unfold(packed, folder):
    import tarfile
    try:
        with tarfile.open(fileobj=packed) as tar:
            tar.extractall(folder, filter="data")
    except tarfile.TarError as e:
        raise ValueError(str(e)) from e


def unpack(url, right, folder):
    import http.client, urllib.request  # only when something is fetched: `list` and `wear` run at every start
    try:
        with urllib.request.urlopen(url, timeout=30) as answer:
            packed = answer.read(20_000_000)
    except http.client.HTTPException as e:
        raise ValueError(str(e)) from e
    if hashlib.sha256(packed).hexdigest() != right:
        raise ValueError("not the file it should be")
    unfold(io.BytesIO(packed), folder)


def find(theme):
    return next((r / theme for r in ROOTS if (r / theme / "cursors").is_dir()), None) if theme and "/" not in theme else None


def get(theme):
    """Its folder; made or fetched when it is not here"""
    if there := find(theme):
        sharpen(theme, there)
        return there
    home = ROOTS[0]
    try:
        home.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=home, prefix=".pointer-") as temp:
            new = Path(temp) / theme
            if theme == SMOOTH and PRIVATE.is_dir():
                smooth(new)
                (new / "index.theme").write_text("[Icon Theme]\nName=Windows 11\nComment=Made on this computer from its own Windows files\n")
            elif theme in BROUGHT:
                with open(HERE / "own" / f"{theme}.tar.xz", "rb") as packed:
                    unfold(packed, temp)
            elif theme in FETCH:
                unpack(URL % theme, FETCH[theme], temp)
            else:
                return None
            target = home / theme
            if target.is_dir() and not target.is_symlink() and not any(target.iterdir()):
                target.rmdir()
            new.rename(target)
        sharpen(theme, home / theme)
        return home / theme
    except (OSError, ValueError, ImportError) as e:
        print(f"{theme}: {e}", file=sys.stderr)
        return None


def shown(theme):
    """A picture of four of them, for the choice in Settings"""
    shipped = HERE / "previews" / f"{theme}.png"
    if shipped.exists():
        return str(shipped)
    folder = find(theme)
    if not folder:
        return ""
    out = CACHE / f"{theme}.png"
    if not out.exists():
        try:
            draw(folder, out)
        except (OSError, ValueError, ImportError, struct.error):
            return ""
    return str(out)


def draw(folder, out):
    from PIL import Image
    sheet = Image.new("RGBA", (4 * 56, 56))
    for i, names in enumerate((("default", "left_ptr"), ("pointer", "hand2"), ("text", "xterm"), ("wait", "watch"))):
        file = next((folder / "cursors" / n for n in names if (folder / "cursors" / n).exists()), None)
        sizes = read(file) if file else {}
        if sizes:
            im = picture(sizes[min(sizes, key=lambda s: abs(s - 48))][0]).convert("RGBA")
            im = im.crop(im.getbbox())
            im.thumbnail((48, 48))
            sheet.alpha_composite(im, (i * 56 + (56 - im.width) // 2, (56 - im.height) // 2))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)


def stored():
    try:
        data = json.loads(STATE.read_text())
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def own(style):
    return OWN.get(style, OWN[""])


def chosen(style):
    mine = (stored().get("pointers") or {}).get(style) or {}
    themes, size = own(style)
    return mine.get("theme") or "", int(mine.get("size") or size)


def drawn(theme):
    """Its folder, and whether it has the drawing in lines; None when it is not here"""
    folder = find(theme)
    return folder and (folder, (folder / "manifest.hl").exists())


def worn():
    """Theme and size as the programs are told"""
    try:
        told = subprocess.run(["gsettings", "list-recursively", "org.gnome.desktop.interface"], timeout=5, capture_output=True, text=True).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    values = dict(line.split(" ", 2)[1:] for line in told.splitlines() if line.count(" ") > 1)
    return [values.get("cursor-theme"), values.get("cursor-size")]


def wear(style):
    theme, size = chosen(style)
    kept = stored()
    last = kept.get("pointerTheme")
    before = drawn(last)
    theme = next((t for t in [theme, *own(style)[0], *LAST] if t and get(t)), "")
    if not theme:
        return
    # Hyprland put on the last one by itself (hypr/hyprland/execs.lua)
    if (theme, size) == (last, kept.get("pointerSize")) and before and before == drawn(theme) and worn() == [f"'{theme}'", str(size)]:
        return
    keep(stored() | {"pointerTheme": theme, "pointerSize": size})
    for command in (["hyprctl", "setcursor", theme, str(size)],
                    ["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", theme],
                    ["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size)],
                    ["hyprctl", "eval", f'hl.env("XCURSOR_THEME", {json.dumps(theme)}) hl.env("XCURSOR_SIZE", "{size}")']):
        try:
            subprocess.run(command, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except (OSError, subprocess.TimeoutExpired):
            pass


def keep(data):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=STATE.parent, prefix=".access.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(data))
        os.replace(tmp, STATE)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def everything(style):
    mine, size = chosen(style)
    ids = [SMOOTH] * (PRIVATE.is_dir() or bool(find(SMOOTH))) + [*BROUGHT, *FETCH]
    for root in ROOTS:
        for folder in sorted(root.glob("*/cursors")):
            if folder.parent.name not in ids and folder.parent.name not in ("default", "Muda-Windows-Private-dark"):
                ids.append(folder.parent.name)
    now = mine or next((t for t in own(style)[0] if find(t)), stored().get("pointerTheme", ""))
    return {"style": style, "theme": now, "size": size, "changed": style in (stored().get("pointers") or {}),
            "all": [{"id": i, "name": NAMES.get(i, i.replace("-", " ").replace("_", " ")), "picture": shown(i), "here": i in BROUGHT or bool(find(i))} for i in ids]}


def main():
    what, style, *rest = sys.argv[1:]
    named = rest[2:] if what == "set" else rest
    if named:
        OWN[style] = (named, 24)
    if what == "set":
        data = stored()
        all_ = data.setdefault("pointers", {})
        if rest[0]:
            all_[style] = {"theme": rest[0], "size": max(16, min(128, int(rest[1])))}
        else:
            all_.pop(style, None)
        keep(data)
    if what in ("set", "wear"):
        wear(style)
    if what in ("set", "wear", "list"):
        print(json.dumps(everything(style)))


if __name__ == "__main__":
    main()
