"""Dessine PaperPlates/Media/groups.tga : couronne (boss), flamme (mana), épée (sans mana), bête (petit mob). Blanc sur transparent.
Usage : python tools/make_icons.py"""
import os
from PIL import Image, ImageDraw

S, K = 64, 8                                      # taille d'une icône, suréchantillonnage
N = S * K
W, CLEAR = 255, 0


def crown(d):
    d.polygon([(8, 20), (20, 32), (32, 12), (44, 32), (56, 20), (51, 46), (13, 46)], fill=W)
    d.rounded_rectangle((13, 49, 51, 54), 2, fill=W)
    for x, y in ((8, 18), (32, 10), (56, 18)):
        d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=W)


def flame(d):
    d.polygon([(34, 5), (44, 20), (52, 34), (50, 47), (42, 56), (32, 59), (22, 56), (14, 47), (13, 35), (19, 24), (24, 33), (30, 20)], fill=W)
    d.polygon([(33, 32), (41, 44), (38, 52), (32, 54), (26, 52), (24, 45)], fill=CLEAR)


def sword(d):
    d.polygon([(56, 8), (54, 20), (29, 45), (19, 35), (44, 10)], fill=W)
    d.polygon([(12, 34), (17, 29), (35, 47), (30, 52)], fill=W)
    d.polygon([(16, 41), (23, 48), (14, 57), (7, 50)], fill=W)


def beast(d):
    d.ellipse((20, 22, 44, 56), fill=W)
    d.ellipse((24, 9, 40, 25), fill=W)
    for y, dy in ((28, -7), (38, 0), (47, 8)):
        d.line([(22, y), (8, y + dy)], fill=W, width=4)
        d.line([(42, y), (56, y + dy)], fill=W, width=4)
    d.rectangle((30.7, 27, 33.3, 52), fill=CLEAR)


class Scaled:
    """Coordonnées sur 64, dessin sur 512."""
    def __init__(self, d): self.d = d
    def polygon(self, p, fill): self.d.polygon([(x * K, y * K) for x, y in p], fill=fill)
    def ellipse(self, b, fill): self.d.ellipse([v * K for v in b], fill=fill)
    def rectangle(self, b, fill): self.d.rectangle([v * K for v in b], fill=fill)
    def rounded_rectangle(self, b, r, fill): self.d.rounded_rectangle([v * K for v in b], r * K, fill=fill)
    def line(self, p, fill, width): self.d.line([(x * K, y * K) for x, y in p], fill=fill, width=width * K, joint="curve")


sheet = Image.new("RGBA", (S * 4, S), (255, 255, 255, 0))
for i, draw in enumerate((crown, flame, sword, beast)):
    mask = Image.new("L", (N, N), 0)
    draw(Scaled(ImageDraw.Draw(mask)))
    cell = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    cell.putalpha(mask.resize((S, S), Image.LANCZOS))
    sheet.paste(cell, (i * S, 0))
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "PaperPlates", "Media", "groups.tga")
sheet.save(out)
print(out, os.path.getsize(out))
