"""Dessine chaque style tel que le code le place : charge l'addon dans le faux client, montre des plaques d'exemple, lit la géométrie.
Usage : python tools/render.py [dossier] -> <style>.png, styles.png et foule_<style>.png (8 mobs serrés : NOTRE simulation de
l'empilement, pas celle du jeu). Polices et textures du jeu : remplacées par des ressemblantes."""
import importlib, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
sys.path.insert(0, ROOT + "/tools")
from run_tests import PRELUDE

ZOOM, W, H = 3, 420, 190                          # une cellule, en unités du jeu
FONTS = "C:/Windows/Fonts/"
# w -> la liste de ce qui se voit, à plat : place autour de (1000, 500), couleur, étage
WALK = r'''
local function Flat(S, w, cx, cy)
        local list, order = {}, 0
        local R = S.Reveal
        local function add(o, level, layer, sub, l, b, r, t, more)
            order = order + 1
            local a = S.EffectiveAlpha(o) * (R(more.a) or 1)
            if a <= 0 or not l then return end
            local e = { level = level, layer = layer, sub = sub, order = order, l = l - cx, b = b - cy, r = r - cx, t = t - cy, alpha = a, add = o._SetBlendMode == "ADD" }
            for k, v in pairs(more) do e[k] = v end
            list[#list + 1] = e
        end
        local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
        local function walk(f)
            if not f._shown then return end
            for _, x in ipairs(f._regions) do
                if x._shown and x ~= f._bar then
                    local l, b, r, t = S.Rect(x)
                    if x._kind == "FontString" then
                        local s = S.Text(x)
                        if s ~= "" then order = order + 1e4 add(x, f._level, LAYER[x._layer or "ARTWORK"] or 3, x._sub or 0, l, b, r, t, { text = s, w = x._SetWordWrap == false and (x._w or 0) > 0 and x._w * S.EffectiveScale(x) or nil, size = (x._size or 10) * S.EffectiveScale(x),
                            font = x._font, justify = x._justify or "CENTER", line = x._flags == "OUTLINE", r1 = R(x._tr or 1), g1 = R(x._tg or 1), b1 = R(x._tb or 1), a = x._ta or 1 }) end
                    elseif x._kind == "Texture" then
                        add(x, f._level, LAYER[x._layer or "ARTWORK"] or 3, x._sub or 0, l, b, r, t,
                            { tex = tostring(R(x._tex) or ""), coord = x._coord, r1 = R(x._r), g1 = R(x._g), b1 = R(x._b), a = x._a })
                    end
                end
            end
            if f._kind == "StatusBar" and f._bar then
                local l, b, r, t = S.Rect(f)
                if l then
                    local part = S.Fill(f)
                    if f._SetOrientation == "VERTICAL" then t = b + (t - b) * part else r = l + (r - l) * part end
                    if part > 0 then add(f, f._level, 3, -9, l, b, r, t, { tex = "bar:" .. tostring(f._bar._tex), r1 = R(f._bar._r), g1 = R(f._bar._g), b1 = R(f._bar._b), a = f._bar._a }) end
                end
            end
            for _, k in ipairs(f._kids) do walk(k) end
        end
        walk(w)
        local l, b, r, t = S.Rect(w.stack)
        list.box = { l - cx, b - cy, r - cx, t - cy }
        return list
end
'''
LUA = r'''
return function(style, lang, count, life, hp)
    local S = Sim({ locale = lang })
    S.Login({ picked = true })
    S.A:ApplyStyle(style)
    if life then S.A.cfg.elements.healthText.format = life end
    local ns, out = S.ns, {}
    for i = 1, count do
        local root = CreateFrame("Frame", nil, UIParent)
        root:SetSize(1, 1)
        root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 1000, 500)
        local w = ns.Plate:New(root, true)
        w:SetPoint("CENTER", root, "CENTER", 0, 0)
        ns.Plate:Style(w, S.A.cfg)
        ns.Plate:Fake(w, i)
        ns.Plate:Highlight(w, i == 1, i ~= 1)
        if hp then w.unit = S.Add({ name = "Boss", hp = hp, maxHp = hp }) ns.Elements.health.Update(w, w.unit) w.unit = nil end
        w:Show()
        out[i] = Flat(S, w, 1000, 500)
    end
    if S.errors[1] then error(S.errors[1]) end
    return out
end
'''


# Images du jeu unies ou presque ; les autres sont soit vues en jeu avec le style Classique (dessinées ci-dessous), soit inconnues
PLAIN = ("white8x8", "ui-targetingframe-barfill", "ui-statusbar", "character-skills-bar")
UNKNOWN = set()


def plain(e):
    return {(k.decode() if isinstance(k, bytes) else k): (v.decode("utf-8") if isinstance(v, bytes) else v) for k, v in e.items()}


def font(path, size):
    name = str(path or "").lower()
    file = "times.ttf" if "friz" in name else "arialnb.ttf" if "arialn" in name else "arialbd.ttf"
    for f in (file, "ARIALNB.TTF", "arial.ttf"):
        try:
            return ImageFont.truetype(FONTS + f, max(6, round(size * ZOOM)))
        except OSError:
            pass
    return ImageFont.load_default()


def draw(im, items, cx, cy):
    items = sorted((plain(e) for k, e in items.items() if isinstance(k, int)), key=lambda e: (e["level"], e["layer"], e["sub"], e["order"]))
    for e in items:
        box = [cx + e["l"] * ZOOM, cy - e["t"] * ZOOM, cx + e["r"] * ZOOM, cy - e["b"] * ZOOM]
        rgba = tuple(max(0, min(255, round(e[k] * 255))) for k in ("r1", "g1", "b1")) + (round(255 * min(1, e["alpha"])),)
        layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        if "text" in e:
            f = font(e["font"], e["size"])
            s = e["text"]
            if e.get("w") and "\n" not in s:     # le jeu coupe un texte trop long pour sa largeur
                while len(s) > 1 and f.getlength(s) > e["w"] * ZOOM:
                    s = s[:-4] + "..." if s.endswith("...") else s[:-3] + "..."
            x = {"LEFT": box[0], "RIGHT": box[2]}.get(e["justify"], (box[0] + box[2]) / 2)
            d.text((x, (box[1] + box[3]) / 2), s, rgba, f, {"LEFT": "lm", "RIGHT": "rm"}.get(e["justify"], "mm"), stroke_width=2 if e.get("line") else 0, stroke_fill=(0, 0, 0, rgba[3]), align="center")
            if not e.get("line"):                 # ombre d'un point, en bas à droite
                under = Image.new("RGBA", im.size, (0, 0, 0, 0))
                ImageDraw.Draw(under).text((x + ZOOM, (box[1] + box[3]) / 2 + ZOOM), s, (0, 0, 0, rgba[3]), f, {"LEFT": "lm", "RIGHT": "rm"}.get(e["justify"], "mm"))
                im.alpha_composite(under)
        else:
            tex = e.get("tex", "").lower()
            b = [round(v) for v in box]
            if b[2] <= b[0] or b[3] <= b[1]:
                continue
            size = (b[2] - b[0], b[3] - b[1])
            if "media\\" in tex and "groups" not in tex:
                art = Image.open(ROOT + "/PaperPlates/Media/" + tex.split("\\")[-1] + ".tga").convert("RGBA")
                c = [v for _, v in sorted(e["coord"].items())] if e.get("coord") else [0, 1, 0, 1]
                if c[0] > c[1]:
                    art = art.transpose(Image.FLIP_LEFT_RIGHT)
                if c[2] > c[3]:
                    art = art.transpose(Image.FLIP_TOP_BOTTOM)
                art = art.resize(size, Image.LANCZOS)
                bands = [ch.point(lambda v, m=m: round(v * m / 255)) for ch, m in zip(art.split(), rgba)]
                layer.paste(Image.merge("RGBA", bands), (b[0], b[1]))
            elif "addons\\paperplates\\logo" in tex:
                art = Image.open(ROOT + "/PaperPlates/Logo" + ("Round" if "round" in tex else "") + ".tga").convert("RGBA").resize(size, Image.LANCZOS)
                layer.paste(art, (b[0], b[1]))
            elif "maintank" in tex:
                d.polygon([(b[0], b[1]), (b[2], b[1]), (b[2], b[1] + size[1] * .6), ((b[0] + b[2]) / 2, b[3]), (b[0], b[1] + size[1] * .6)], fill=(200, 200, 200, rgba[3]), outline=(40, 40, 40, rgba[3]))
            elif "glues-addon" in tex or "scenarioicon" in tex:
                d.regular_polygon(((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, size[0] / 2), 5, fill=rgba, outline=(40, 30, 0, 255))
            elif "media\\groups" in tex:
                sheet = Image.open(ROOT + "/PaperPlates/Media/groups.tga")
                c = [v for _, v in sorted(e["coord"].items())]
                cell = sheet.crop((round(c[0] * 256), 0, round(c[1] * 256), 64)).resize(size, Image.LANCZOS)
                layer.paste(cell, (b[0], b[1]), cell)
            elif "icons\\" in tex or tex.isdigit():
                d.rectangle(b, fill=(70, 60, 110, 255), outline=(20, 20, 20, 255))
                d.ellipse([b[0] + size[0] * .25, b[1] + size[1] * .25, b[2] - size[0] * .25, b[3] - size[1] * .25], fill=(170, 140, 230, 255))
            elif "raidtarget" in tex or "raid" in tex:
                d.regular_polygon(((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, size[0] / 2), 4, rotation=45, fill=(190, 80, 220, 255), outline=(0, 0, 0, 255))
            elif tex.startswith("interface") and not any(k in tex for k in PLAIN):
                UNKNOWN.add(tex)                  # image du jeu jamais mesurée : on ne l'invente pas, on la montre barrée
                d.rectangle(b, fill=(255, 0, 255, 90), outline=(255, 0, 255, 255), width=2)
                for x in range(b[0] - size[1], b[2], 12):
                    d.line([max(x, b[0]), b[3] - max(0, b[0] - x), min(x + size[1], b[2]), b[1] + max(0, x + size[1] - b[2])], fill=(255, 0, 255, 255), width=2)
            else:
                d.rectangle([b[0], b[1], b[2] - 1, b[3] - 1], fill=rgba)
        if e.get("add"):                          # lumière : s'ajoute à ce qui est dessous
            a = layer.getchannel("A")
            light = Image.merge("RGB", [ImageChops.multiply(ch, a) for ch in layer.split()[:3]])
            im.paste(ImageChops.add(im.convert("RGB"), light).convert("RGBA"))
        else:
            im.alpha_composite(layer)


# Pieds de 8 mobs au même endroit (unités du jeu) ; le premier est la cible
FEET = [(0, 0), (22, 6), (-30, 4), (48, 12), (-8, 16), (-52, 14), (30, 22), (6, 28)]


def stack(plates):
    """Règle simple : du mob le plus bas au plus haut, chaque plaque monte jusqu'à ce que sa place soit libre."""
    done, spots = [], []
    for (x, y), items in zip(FEET, plates):
        l, b, r, t = [items["box"][i] for i in (1, 2, 3, 4)]
        moved = True
        while moved:
            moved = False
            for L, B, R, T in done:
                if x + l < R and x + r > L and y + b < T - 0.01 and y + t > B:
                    y, moved = T - b, True
        done.append((x + l, y + b, x + r, y + t))
        spots.append((x, y))
    return spots, done


def crowd(make, style, lang, out):
    plates = [items for _, items in sorted(make(style, lang, 8).items())]
    spots, boxes = stack(plates)
    low, high = min(b[1] for b in boxes), max(b[3] for b in boxes)
    w, h = 420 * ZOOM, round((high - low + 60) * ZOOM)
    im = Image.new("RGBA", (w, h), (58, 66, 50, 255))
    d = ImageDraw.Draw(im)
    at = lambda x, y: (w / 2 + x * ZOOM, h - (y - low + 10) * ZOOM)
    for b in boxes:
        d.rectangle([*at(b[0], b[3]), *at(b[2], b[1])], outline=(90, 100, 80, 255), width=2)
    for (x, y), items in reversed(list(zip(spots, plates))):
        cx, cy = at(x, y)
        draw(im, items, round(cx), round(cy))
    d = ImageDraw.Draw(im)
    note = "Notre simulation de l'empilement, pas celle du jeu. Cadre fin : la place réservée."
    d.text((w / 2, 20 * ZOOM), note, (235, 225, 200, 255), font("", 9), "mm")
    d.text((w / 2, 36 * ZOOM), f"8 mobs, hauteur {round(high - low)} sur 768", (235, 225, 200, 255), font("", 9), "mm")
    im.save(f"{out}/foule_{style}.png")


def life(make, lang, out):
    """Les trois textes de vie dans chaque style, avec un petit nombre, six chiffres et sept chiffres."""
    names = {"simple": "Classique", "square": "Carré", "column": "Vertical", "block": "Bloc", "clean": "Net", "forge": "Forge"}
    cw, ch = 175 * ZOOM, 125 * ZOOM
    im = Image.new("RGBA", (cw * 9, ch * 6 + 60), (58, 66, 50, 255))
    for row, (style, name) in enumerate(names.items()):
        for k, kind in enumerate(("value", "percent", "both")):
            for n, hp in enumerate((2100, 345678, 1234567)):
                items = make(style, lang, 5, kind, hp)[5]
                draw(im, items, round((k * 3 + n + .5) * cw), round((row + .5) * ch) + 90)
        ImageDraw.Draw(im).text((12, row * ch + 90), name, (255, 209, 0, 255), font("", 12))
    d = ImageDraw.Draw(im)
    for k, title in enumerate(("Chiffre", "%", "Les deux")):
        d.text(((k * 3 + 1.5) * cw, 30), title + " (2 100, 345 678 et 1 234 567 points de vie)", (235, 225, 200, 255), font("", 10), "mm")
        d.line([k * 3 * cw, 0, k * 3 * cw, im.height], fill=(120, 130, 105, 255), width=2)
    im.save(f"{out}/vie.png")


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else ROOT
    lang = sys.argv[2] if len(sys.argv) > 2 else "frFR"
    os.makedirs(out, exist_ok=True)
    L = importlib.import_module("lupa.luajit21").LuaRuntime(unpack_returned_tuples=True)
    L.execute(PRELUDE, ROOT, "luajit21")

    make, sheets = L.execute(WALK + LUA), []
    for style in ("simple", "square", "column", "block", "clean", "forge"):
        im = Image.new("RGBA", (W * 5 * ZOOM // 2 + 120, H * ZOOM), (58, 66, 50, 255))
        for i, items in make(style, lang, 5).items():
            draw(im, items, round((i - 0.5) * W * ZOOM / 2) + 70, H * ZOOM // 2 + 40)
        im.save(f"{out}/{style}.png")
        sheets.append(im)
        crowd(make, style, lang, out)
    whole = Image.new("RGBA", (sheets[0].width, sheets[0].height * 6 + 50), (20, 20, 20, 255))
    for i, im in enumerate(sheets):
        whole.paste(im, (0, i * (im.height + 10)))
    whole.save(f"{out}/styles.png")
    life(make, lang, out)
    print("écrit :", out)
    print("images du jeu jamais mesurées, montrées barrées :", ", ".join(sorted(UNKNOWN)) or "aucune")


if __name__ == "__main__":
    main()
