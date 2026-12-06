#!/usr/bin/env python3
"""Draws Resources/AppIcon.icns: the power-tree logo in brand green on a warm paper tile.
The ring is drawn from the logo's measurements so it stays sharp at 1024 px; the tree comes from
Resources/logo-tree.png. Needs Pillow and numpy: pip3 install pillow numpy
"""
import os
import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
N = 1024
SS = 2                                   # supersampling for smooth edges
PAPER = (247, 245, 240, 255)
LINE = (229, 225, 216, 255)
GREEN = (113, 160, 16)
CW, CH, CX, CY, RO, RI, SLOT = 154, 174, 76.5, 97.5, 75.5, 52.5, 27.6

# Tile: Apple's macOS template, an 824 px rounded square centred on a 1024 canvas.
big = N * SS
tile = Image.new("RGBA", (big, big), (0, 0, 0, 0))
d = ImageDraw.Draw(tile)
inset, radius = 100 * SS, 185 * SS
d.rounded_rectangle([inset, inset, big - inset, big - inset], radius=radius, fill=LINE)
d.rounded_rectangle([inset + 2 * SS, inset + 2 * SS, big - inset - 2 * SS, big - inset - 2 * SS],
                    radius=radius - 2 * SS, fill=PAPER)

# Logo box: 600 px tall, centred on the tile.
logo_h = 600 * SS
s = logo_h / CH
logo_w = CW * s
ox, oy = (big - logo_w) / 2, (big - logo_h) / 2

ys, xs = np.mgrid[0:big, 0:big].astype(np.float32) + 0.5
lx, ly = (xs - ox) / s, (ys - oy) / s
dist = np.hypot(lx - CX, ly - CY)
ring = (dist >= RI) & (dist <= RO) & ~((ly < CY) & (np.abs(lx - CX) < SLOT))
ring_layer = np.zeros((big, big, 4), dtype=np.uint8)
ring_layer[ring] = (*GREEN, 255)
tile.alpha_composite(Image.fromarray(ring_layer, "RGBA"))

tree_alpha = Image.open(os.path.join(ROOT, "Resources", "logo-tree.png")).getchannel("A")
tree_alpha = tree_alpha.resize((int(round(logo_w)), int(round(logo_h))), Image.LANCZOS)
tree = Image.new("RGBA", tree_alpha.size, (*GREEN, 0))
tree.putalpha(tree_alpha)
tile.alpha_composite(tree, (int(round(ox)), int(round(oy))))

icon = tile.resize((N, N), Image.LANCZOS)
icon.save(os.path.join(ROOT, "Resources", "AppIcon.png"))
icon.save(os.path.join(ROOT, "Resources", "AppIcon.icns"),
          sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
print("wrote Resources/AppIcon.icns and Resources/AppIcon.png")
