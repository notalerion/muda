#!/usr/bin/env python3
"""Makes the boot menu's look, os/grub/muda/, and the pictures of the disk password, os/plymouth/muda/, out of the Particle-circle-window theme (os/grub/source, GPL-3.0,
github.com/yeyushengfan258/Particle-circle-grub-theme): the same picture without colour, silver to white.
Texts and signs are part of the background, so everything grows together on any screen.
LICENSE and terminus-14.pf2 lie in os/grub/muda, which goes into the image; the source has links to them.
Needs pillow, numpy, grub-mkfont and the Inter font."""
import os, shutil, subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__)); SRC, OUT = HERE + "/source/", HERE + "/muda/"
INTER = "/usr/share/fonts/inter/InterVariable.ttf"
SIZE, WINDOW, CARD = (1920, 1080), (320, 140, 1600, 940), (960, 160, 1580, 920)


def tone(img, stops, greys):
    a = np.asarray(img.convert("RGB"), dtype=np.float32) / 255
    # The colours of the source differ more in blue than in brightness: take the brightest channel in as well.
    light = .5 * a.max(axis=2) + .5 * (a @ np.array([.299, .587, .114], dtype=np.float32))
    v = np.interp(light, stops, greys)
    rng = np.random.default_rng(1)  # a little noise: soft greys show steps otherwise
    return Image.fromarray(np.clip(v + rng.uniform(-.7, .7, v.shape), 0, 255).astype(np.uint8)).convert("RGB")


def rounded(box, radius, fill=255):
    m = Image.new("L", (SIZE[0] * 2, SIZE[1] * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle([c * 2 for c in box], radius=radius * 2, fill=fill)
    return m.resize(SIZE, Image.Resampling.LANCZOS)


def silver(mask, box):
    """White that falls off to silver, top left to bottom right."""
    x, y = np.meshgrid(np.linspace(0, 1, SIZE[0]), np.linspace(0, 1, SIZE[1]))
    t = np.clip(((x * SIZE[0] - box[0]) / (box[2] - box[0]) + (y * SIZE[1] - box[1]) / (box[3] - box[1])) / 2, 0, 1)
    g = Image.fromarray(np.interp(t, [0, .45, 1], [255, 238, 150]).astype(np.uint8))
    return Image.merge("RGBA", (g, g, g, mask))


def font(size, weight):
    f = ImageFont.truetype(INTER, size); f.set_variation_by_axes([32 if size > 40 else 14, weight]); return f


def ring(size):
    m = Image.new("L", (size * 8, size * 8), 0); d = ImageDraw.Draw(m); s = size * 8
    d.ellipse((s * .12, s * .12, s * .88, s * .88), fill=255); d.ellipse((s * .27, s * .23, s * .83, s * .79), fill=0)
    m = m.resize((size, size), Image.Resampling.LANCZOS)
    g = Image.fromarray(np.tile(np.linspace(255, 205, size), (size, 1)).T.astype(np.uint8))
    return Image.merge("RGBA", (g, g, g, m))


shutil.rmtree(OUT + "icons", ignore_errors=True); os.makedirs(OUT + "icons")
src = Image.open(SRC + "background.jpg").convert("RGB")
bg = tone(src.filter(ImageFilter.GaussianBlur(6)), [0, .15, .5, 1], [9, 20, 66, 120]).convert("RGBA")
shadow = Image.new("RGBA", SIZE, (0, 0, 0, 0)); shadow.putalpha(rounded((320, 156, 1600, 956), 40, 150).filter(ImageFilter.GaussianBlur(30)))
bg = Image.alpha_composite(bg, shadow)
bg.paste(Image.new("RGB", SIZE, (28, 28, 29)), (0, 0), rounded(WINDOW, 40))
edge = Image.new("RGBA", (SIZE[0] * 2, SIZE[1] * 2), (0, 0, 0, 0))
ImageDraw.Draw(edge).rounded_rectangle([c * 2 for c in WINDOW], radius=80, outline=(255, 255, 255, 34), width=3)
bg = Image.alpha_composite(bg, edge.resize(SIZE, Image.Resampling.LANCZOS))
card = Image.new("RGB", SIZE); card.paste(tone(src.crop(CARD), [0, .12, .4, .75, 1], [6, 12, 66, 178, 250]), CARD[:2])
bg.paste(card, (0, 0), rounded(CARD, 16))

info = Image.new("RGBA", SIZE, (255, 255, 255, 0)); info.putalpha(rounded((1029, 203, 1207, 235), 16)); pen = ImageDraw.Draw(info)
pen.text((1118, 219), "\u2190  Select your system", font=font(15, 500), fill=(20, 20, 21), anchor="mm")
pen.text((1270, 808), "Enter starts, arrows choose", font=font(20, 500), fill=(255, 255, 255), anchor="mm")
word = Image.new("L", SIZE, 0); ImageDraw.Draw(word).text((1270, 500), "muda", font=font(120, 640), fill=255, anchor="mm")
dark = Image.new("RGBA", SIZE, (0, 0, 0, 0)); dark.putalpha(word.filter(ImageFilter.GaussianBlur(26)).point(lambda v: min(255, int(v * 1.5))))
foot = Image.new("L", SIZE, 0); ImageDraw.Draw(foot).rounded_rectangle((1040, 735, 1500, 880), radius=70, fill=170)
soft = Image.new("RGBA", SIZE, (0, 0, 0, 0)); soft.putalpha(foot.filter(ImageFilter.GaussianBlur(40)))
for layer in (dark, soft, silver(word, word.getbbox()), info):
    bg = Image.alpha_composite(bg, layer)
bg.convert("RGB").save(OUT + "background.png", optimize=True)

# The same in pieces for the question of the disk password (os/plymouth): sky and window, for the sign-in (login/muda) too.
SPLASH = HERE + "/../plymouth/muda/"
tone(src.filter(ImageFilter.GaussianBlur(6)), [0, .15, .5, 1], [9, 20, 66, 120]).save(SPLASH + "sky.png", optimize=True)
box = shadow.copy()
flat = Image.new("RGBA", SIZE, (28, 28, 29, 0)); flat.putalpha(rounded(WINDOW, 40)); face = card.convert("RGBA"); face.putalpha(rounded(CARD, 16))
for layer in (flat, edge.resize(SIZE, Image.Resampling.LANCZOS), face, dark, silver(word, word.getbbox())):
    box = Image.alpha_composite(box, layer)
box.crop((240, 60, 1680, 1060)).save(SPLASH + "window.png", optimize=True)
field = Image.new("RGBA", (460 * 4, 52 * 4), (0, 0, 0, 0))
ImageDraw.Draw(field).rounded_rectangle((2, 2, 460 * 4 - 3, 52 * 4 - 3), radius=40, fill=(255, 255, 255, 22), outline=(255, 255, 255, 90), width=5)
field.resize((460, 52), Image.Resampling.LANCZOS).save(SPLASH + "field.png", optimize=True)
dot = Image.new("L", (80, 80), 0); ImageDraw.Draw(dot).ellipse((0, 0, 79, 79), fill=255)
Image.merge("RGBA", (*[Image.new("L", (10, 10), 255)] * 3, dot.resize((10, 10), Image.Resampling.LANCZOS))).save(SPLASH + "dot.png")
for name, width, light in (("track", 460, 40), ("run", 92, 230)):  # the quiet sign that something is going on
    line = Image.new("RGBA", (width * 4, 12), (0, 0, 0, 0))
    ImageDraw.Draw(line).rounded_rectangle((0, 0, width * 4 - 1, 11), radius=6, fill=(255, 255, 255, light))
    line.resize((width, 3), Image.Resampling.LANCZOS).save(SPLASH + name + ".png")

# The sign of the system (LOGO in os/iso/system/etc/os-release)
ring(256).save(HERE + "/../iso/system/usr/share/pixmaps/muda.png", optimize=True)

# The bar on the chosen line: white glass that fades to the right.
parts = {n: Image.open(f"{SRC}select_{n}.png").convert("RGBA").getchannel("A") for n in "wce"}
full, x = sum(p.width for p in parts.values()), 0
for n in "wce":
    a = np.asarray(parts[n], dtype=np.float32); a = a / max(1, a.max())
    ramp = {"w": np.full(parts[n].width, 72.), "c": np.linspace(72, 26, parts[n].width), "e": np.full(parts[n].width, 26.)}[n]
    white = Image.new("L", parts[n].size, 255); Image.merge("RGBA", (white, white, white, Image.fromarray((a * ramp).astype(np.uint8)))).save(f"{OUT}select_{n}.png")

for f in sorted(os.listdir(SRC + "icons")):
    i = Image.open(SRC + "icons/" + f).convert("RGBA"); g = i.convert("RGB").convert("L"); Image.merge("RGBA", (g, g, g, i.getchannel("A"))).save(OUT + "icons/" + f, optimize=True)
ring(32).save(OUT + "icons/muda.png")

static = "/tmp/muda-inter.ttf"
subprocess.run(["fonttools", "varLib.instancer", INTER, "wght=500", "opsz=18", "-o", static, "-q"], check=True)
for size in (18, 15):
    subprocess.run(["grub-mkfont", "-s", str(size), "-n", "Muda", "-r", "0x20-0x7E,0xA0-0x17F,0x2013-0x2026", "-o", f"{OUT}muda-{size}.pf2", static], check=True)
os.remove(static)
open(OUT + "theme.txt", "w").write('''# Muda's boot menu. Made by os/grub/make.py: change it there.
title-text: ""
desktop-image: "background.png"
desktop-color: "#0b0b0c"
terminal-font: "Terminus Regular 14"
terminal-left: "0"
terminal-top: "0"
terminal-width: "100%"
terminal-height: "100%"
terminal-border: "0"

+ boot_menu {
  left = 19%
  top = 19%
  width = 28%
  height = 58%
  item_font = "Muda Regular 18"
  item_color = "#b9b9bc"
  selected_item_color = "#ffffff"
  icon_width = 32
  icon_height = 32
  item_icon_space = 14
  item_height = 48
  item_padding = 3
  item_spacing = 6
  selected_item_pixmap_style = "select_*.png"
  scrollbar = false
}

+ label {
  top = 81%
  left = 19%
  width = 28%
  align = "center"
  id = "__timeout__"
  text = "Starts in %d seconds"
  color = "#8b8b90"
  font = "Muda Regular 15"
}
''')
