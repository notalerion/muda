#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# wallpaperfocus.py PICTURE WIDTH/HEIGHT: where a screen of that shape finds what matters in the picture, as WallpaperFit keeps
# it: {"x", "y", "zoom", "aspect"}. What matters is sharp and has colours far from those of the most of the picture.
# New: looked at libvips smartcrop (loses the figure in 4 of 9 pictures) and OpenCV saliency (121 MB); after Cheng et al.,
# Global Contrast based Salient Region Detection, 2011
import json
import os
import sys

os.environ["OPENBLAS_NUM_THREADS"] = "1"  # its threads cost more than they bring
import numpy as np
from PIL import Image, ImageFilter, ImageOps


def contrast(picture):
    bins = np.asarray(picture, int) // 22
    names, place, count = np.unique(bins @ (144, 12, 1), return_inverse=True, return_counts=True)
    place = place.ravel()
    lab = np.asarray(picture.convert("LAB"), float).reshape(-1, 3)
    mean = np.stack([np.bincount(place, lab[:, i]) / count for i in range(3)], 1)
    far = np.sqrt(((mean[:, None] - mean[None]) ** 2).sum(-1)) @ count / count.sum()
    far -= far.min()
    return (far / (far.max() or 1))[place].reshape(bins.shape[:2])


def detail(picture):
    grey = np.asarray(picture.convert("L"), float)
    steps = np.hypot(*np.gradient(grey))
    near = Image.fromarray(np.clip(steps * 4, 0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(6))
    sharp = np.asarray(near, float)
    return sharp / (sharp.max() or 1)


def across(picture, shape):
    seen = contrast(picture) * detail(picture)
    height, width = seen.shape
    part = round(height * shape)
    if part >= width:
        return 0.5
    # heads and summits are at the top of a figure; the figure in the middle of the part, and the middle of the picture when
    # nothing stands out
    held = np.convolve(np.linspace(1, 0.4, height) @ seen, np.hanning(part + 2)[1:-1], "valid")
    off = np.abs(np.linspace(-1, 1, len(held)))
    return float(np.argmax(held * (1 - 0.15 * off)) / (len(held) - 1 or 1))


def main():
    picture = Image.open(sys.argv[1])
    picture.draft("RGB", (400, 400))
    picture = ImageOps.exif_transpose(picture).convert("RGB")
    aspect = picture.width / picture.height
    picture.thumbnail((200, 200))
    print(json.dumps({"x": round(across(picture, float(sys.argv[2])), 3), "y": 0.5, "zoom": 1, "aspect": round(aspect, 4)}))


if __name__ == "__main__":
    main()
