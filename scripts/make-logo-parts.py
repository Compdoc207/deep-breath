#!/usr/bin/env python3
"""Splits Resources/logo.png into the tree (Resources/logo-tree.png, 4x, smoothed edges).
The outer ring is drawn as a vector in the app (LogoGeometry in Theme.swift), using the measurements below.
Needs Pillow: pip3 install pillow
"""
import math, os, sys
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
src = Image.open(os.path.join(ROOT, "Resources", "logo.png")).convert("RGBA")
W, H = src.size
CX, CY, R_OUT, R_IN, SLOT = 76.5, 97.5, 75.5, 52.5, 27.6   # measured from the 154 x 174 logo

tree = Image.new("RGBA", (W, H), (0, 0, 0, 0))
for y in range(H):
    for x in range(W):
        r, g, b, a = src.getpixel((x, y))
        if a == 0:
            continue
        px, py = x + 0.5, y + 0.5
        d = math.hypot(px - CX, py - CY)
        in_slot = py < CY and abs(px - CX) < SLOT
        if (R_IN - 1.5) <= d <= (R_OUT + 1.5) and not in_slot:
            continue  # ring pixel
        tree.putpixel((x, y), (r, g, b, a))

# Upscale 4x and re-sharpen the alpha so the edges stay crisp when the tree is drawn large.
S = 4
alpha = tree.getchannel("A").resize((W * S, H * S), Image.BICUBIC).filter(ImageFilter.GaussianBlur(1.2))
alpha = alpha.point(lambda v: max(0, min(255, int((v - 128) * 3 + 128))))
out = Image.new("RGBA", (W * S, H * S), (113, 160, 16, 0))
out.putalpha(alpha)
out.save(os.path.join(ROOT, "Resources", "logo-tree.png"))
print("wrote Resources/logo-tree.png", out.size)
