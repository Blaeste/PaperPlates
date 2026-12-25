"""Dessine les effets du style Classique, dans PaperPlates/Media : glow (lueurs de cible et d'aggro), corner (coins de cible), spark (bout du sort), stripes (focus),
cut (repère d'exécution). Tout est calculé ici ; aucune image d'un autre addon.
Usage : python tools/make_marks.py"""
import math, os
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "PaperPlates", "Media")


def make(name, w, h, pixel):
    im = Image.new("RGBA", (w, h))
    for y in range(h):
        for x in range(w):
            r, g, b, a = pixel((x + .5) / w, (y + .5) / h)
            im.putpixel((x, y), tuple(round(255 * max(0, min(1, v))) for v in (r, g, b, a)))
    path = f"{OUT}/{name}.tga"
    im.save(path)
    print(path, os.path.getsize(path))


def soft(t): return t * t * (3 - 2 * t) if 0 < t < 1 else float(t >= 1)


def glow(x, y):
    """Le bas touche la barre : 20 % au contact, le plus fort à 1,5 point, plus rien à 5 (sur 14 de haut)."""
    d = (1 - y) * 14
    v = .2 + .8 * soft(d / 1.5) if d < 1.5 else 1 - soft((d - 1.5) / 3.5)
    return 1, 1, 1, v * soft(min(x, 1 - x) / .2)


def spark(x, y):
    d = abs(x - .5) * 2
    return 1, 1, 1, max(0, 1 - d / .4) ** 1.3 * soft(min(y, 1 - y) / .15) * .8


def stripes(x, y):
    """Bandes « / » : 3,2 périodes en largeur, pleines et vides égales, inclinées de 6 % de la largeur."""
    t = (x + y * .0625) * 3.2 % 1
    return 1, 1, 1, soft((.25 - abs(t - .5)) / .04 + .5)


def cut(x, y):
    d = abs(x - .5) * 2
    line = max(0, 1 - d / .12)
    halo = max(0, 1 - d) ** 2 * .5
    return .5 + .5 * line, .7 + .3 * line, 1, max(line, halo)


def corner(x, y):
    """Équerre en haut à gauche, bouts en biseau, claire dehors et plus sombre dedans, sur un fin liseré noir."""
    near, far = min(x, y), max(x, y)
    arm = soft((.86 - far - near * .8) / .05 + .5)
    ink, edge = soft((.17 - near) / .04 + .5) * soft((near - .035) / .03 + .5), soft((.23 - near) / .04 + .5)
    v = .95 - 1.6 * max(0, near - .04)
    return v * ink, (v + .01) * ink, (v + .04) * ink, arm * max(ink, edge * .8)


make("corner", 32, 32, corner)
make("glow", 128, 32, glow)
make("spark", 32, 32, spark)
make("stripes", 256, 32, stripes)
make("cut", 32, 32, cut)
