#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Renders the wallpaper. film.py OUT [--form wide,tall] [--hour night,dusk,day,special] [--stills]

An hour may also be a number from 0 (night) over 0.5 (dusk) to 1 (day).
"""
import argparse
import pathlib
import subprocess
import sys

sys.dont_write_bytecode = True
from PIL import Image

from gl import start
from paint import HOURS, Painter

FILM = {"wide": (2560, 1440), "tall": (1200, 1920)}
RATE, LENGTH, STILL = 24, 384, 24  # 16 s, on held drawings of 1/12 s

args = argparse.ArgumentParser()
args.add_argument("out", type=pathlib.Path)
args.add_argument("--form", default="wide,tall")
args.add_argument("--hour", default="night,dusk,day,special")
args.add_argument("--stills", action="store_true")
args = args.parse_args()
args.out.mkdir(parents=True, exist_ok=True)

start()
for form in args.form.split(","):
    painter, size = Painter(form), FILM[form]
    for hour in args.hour.split(","):
        day = HOURS[hour] if hour in HOURS else float(hour)
        picture = painter.film(painter.paint(day, hour == "special"), day, size, hour == "special")
        name = args.out / f"gorge-city-{hour}{'-tall' if form == 'tall' else ''}"
        Image.fromarray(picture(STILL, LENGTH)).save(f"{name}.png")
        if args.stills:
            continue
        coder = subprocess.Popen(
            ["nice", "ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % size, "-r", str(RATE),
             "-i", "-", "-vf", "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p",
             "-c:v", "libx264", "-preset", "slow", "-crf", "15", "-profile:v", "high", "-aq-mode", "3", "-g", "96",
             "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv",
             "-movflags", "+faststart", f"{name}.mp4"], stdin=subprocess.PIPE)
        for n in range(LENGTH):
            coder.stdin.write(picture(n, LENGTH).tobytes())
        coder.stdin.close()
        if coder.wait():
            raise SystemExit(f"{name}: ffmpeg failed")
        print(name, flush=True)
