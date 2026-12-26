-- Paper Plates : réglages possibles (schéma), styles de départ, réparation d'une sauvegarde ou d'un import.
-- Le schéma sert trois fois : bornes, valeurs par défaut manquantes, commandes de l'éditeur.
local _, ns = ...
local A = ns.A

local Styles = {}
ns.Styles = Styles

local type, pairs, ipairs = type, pairs, ipairs

-- { clé enregistrée, libellé (clé de L), fichier } : images et polices du jeu seulement
Styles.TEXTURES = {
    { "flat", "Unie", "Interface\\Buttons\\WHITE8X8" },
    { "classic", "Barre classique", "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill" },
    { "status", "Barre du jeu", "Interface\\TargetingFrame\\UI-StatusBar" },
    { "skills", "Barre de compétence", "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" },
}
Styles.FONTS = {
    { "narrow", "Étroite", "Fonts\\ARIALN.TTF" },
    { "friz", "Classique", "Fonts\\FRIZQT__.TTF" },
    { "morpheus", "Manuscrite", "Fonts\\MORPHEUS.TTF" },
    { "skurri", "Chiffres épais", "Fonts\\SKURRI.TTF" },
}

function Styles:File(list, key)
    for i = 1, #list do
        if list[i][1] == key then return list[i][3] end
    end
    return list[1][3]
end

-- Les styles, dans l'ordre où on les propose. Le premier est celui d'un joueur neuf.
Styles.LIST = {
    { "simple", "Classique", "Barres simples, nom en dessous." },
    { "square", "Carré", "Une case qui se vide de haut en bas." },
    { "column", "Vertical", "Deux colonnes debout : le sort et la vie." },
    { "block", "Bloc", "Une grosse barre, tout est écrit dedans." },
    { "clean", "Net", "Une ligne très fine, le texte au-dessus." },
    { "forge", "Forge", "Un cadre de métal, avec la case du niveau." },
}

Styles.ORDER = { "health", "group", "name", "level", "healthText", "cast", "castName", "power", "auras", "quest", "combo", "aggro",
    "aggroText", "raid", "rank" }
Styles.LABELS = {
    health = "Vie", group = "Groupe du mob", name = "Nom", level = "Niveau", healthText = "Texte de vie", cast = "Sort",
    castName = "Nom du sort", power = "Mana", auras = "Mes débuffs", quest = "Quête", combo = "Points de combo",
    aggro = "Bande d'aggro", aggroText = "Texte d'aggro", raid = "Marque de raid",
    rank = "Élite, rare, boss",
}
-- Texte de vie : un seul choix pour tous les styles (onglet Style)
Styles.LIFE = { { "value", "Chiffre" }, { "percent", "%" }, { "both", "Les deux" } }
-- Les réglages montrés à côté de la plaque en mode Modifier ; le reste est dans « Avancé »
Styles.QUICK = {
    health = { "w", "h", "fw", "fh", "dir" }, group = { "on", "size", "fill" }, name = { "on", "size", "point", "color" },
    level = { "on", "size", "difficulty" }, healthText = { "on", "size", "format", "color" },
    cast = { "on", "place", "w", "color", "locked" }, castName = { "on", "size", "color" }, power = { "on", "place", "w", "color" },
    auras = { "on", "size", "max", "grow", "timer" }, quest = { "on", "size", "progress" }, combo = { "on", "size", "color" },
    aggro = { "on", "w", "h" }, aggroText = { "on", "size" }, raid = { "on", "size", "inner" }, rank = { "on", "size" },
}

-- ---------------------------------------------------------------- schéma

local function keys(list)
    local out = {}
    for i, t in ipairs(list) do out[i] = { t[1], t[2] } end
    return out
end
local function bool(key, label) return { key = key, kind = "bool", label = label } end
local function num(key, label, min, max, step) return { key = key, kind = "number", label = label, min = min, max = max, step = step or 1 } end
local function pick(key, label, choices) return { key = key, kind = "choice", label = label, choices = choices } end
local function color(key, label) return { key = key, kind = "color", label = label } end

local ON = bool("on", "Affiché")
local X, Y = num("x", "Décalage horizontal", -200, 200), num("y", "Décalage vertical", -120, 120)
local POINT = pick("point", "Alignement", { { "LEFT", "Gauche" }, { "CENTER", "Centre" }, { "RIGHT", "Droite" } })
local SIZE = num("size", "Taille du texte", 6, 24)
local LINED = bool("outline", "Contour")
local DIR = pick("dir", "Remplissage", { { "V", "Vertical" }, { "H", "Horizontal" } })
-- Champ utile seulement si un autre a cette valeur : l'éditeur le cache sinon
local function only(field, key, ...)
    field.only = { key, ... }
    return field
end

Styles.SCHEMA = {
    global = {
        pick("texture", "Texture des barres", keys(Styles.TEXTURES)),
        pick("font", "Police", keys(Styles.FONTS)),
        bool("outline", "Contour des textes"),
        pick("border", "Bordure", { { "thin", "Fine" }, { "classic", "Cadre de métal" }, { "none", "Aucune" } }),
        num("scale", "Échelle", 0.5, 2, 0.05),
        num("targetScale", "Échelle de la cible", 1, 1.6, 0.05),
        num("otherAlpha", "Opacité des autres plaques", 0.2, 1, 0.05),
        num("offsetY", "Hauteur de la plaque", -60, 60),
        bool("compact", "Nom sur la cible seulement"),
        pick("mobOn", "Couleur du mob sur", { { "health", "La vie" }, { "group", "La case du groupe" } }),
        bool("classColors", "Couleur de classe des joueurs"),
    },
    colors = {
        color("hostile", "Ennemi"), color("neutral", "Neutre"), color("tapped", "Déjà réclamé"),
        color("target", "Bordure de la cible"), color("bg", "Fond des barres"),
    },
    aggro = {
        bool("on", "Aggro activée"),
        pick("when", "Quand", { { "group", "En groupe" }, { "always", "Toujours" } }),
        pick("where", "Où", { { "all", "Partout" }, { "instance", "En instance" } }),
        bool("targetOnly", "Cible seulement"),
        num("warnAt", "Seuil d'alerte (%)", 60, 95),
        bool("loose", "DPS : signaler « pas sur le tank »"),
        bool("second", "Tank : montrer le poursuivant"),
        bool("edge", "Colorer le bord"),
        bool("healthColor", "Colorer la vie"),
        bool("glow", "Lueur en cas de problème"),
        only(pick("glowAt", "Lueur quand", { { "bad", "Il faut agir" }, { "warn", "Ça monte" } }), "glow", true),
        pick("priority", "Couleur prioritaire", { { "aggro", "Alerte d'aggro" }, { "mob", "Couleur du mob" } }),
    },
    aggroColors = {
        color("good", "Tout va bien"), color("warn", "Attention"), color("bad", "Problème"),
        color("other", "Tenu par un autre tank"), color("loose", "Pas sur le tank"),
    },
    -- effets autour de la barre
    look = {
        pick("mark", "Marque de la cible", { { "outline", "Contour" }, { "corners", "Coins et lueur" } }),
        num("shade", "Voile sur les autres mobs", 0, 0.9, 0.05),
        num("hover", "Lumière au survol", 0, 1, 0.05),
        bool("focus", "Hachures sur le focus"),
        bool("execute", "Repère d'exécution (20 %)"),
        num("alpha", "Opacité de la plaque", 0.3, 1, 0.01),
        num("farAlpha", "Opacité hors de portée", 0.2, 1, 0.05),
        num("bgAlpha", "Opacité du fond", 0.2, 1, 0.01),
        bool("small", "Petits mobs plus petits"),
        bool("groups", "Quatre couleurs de mobs"),
        bool("oneRow", "Débuffs : une rangée"),
        bool("fightColors", "Couleurs de combat partout"),
        only(color("idle", "Ennemi pas en combat"), "fightColors", true),
        bool("questColor", "Couleur des mobs de quête"),
        only(color("quest", "Quête, ennemi"), "questColor", true), only(color("questNeutral", "Quête, neutre"), "questColor", true),
    },
    elements = {
        health = { X, Y, num("w", "Largeur", 16, 260), num("h", "Hauteur", 2, 120),
            num("fw", "Largeur combat (0 : non)", 0, 260), num("fh", "Hauteur combat (0 : non)", 0, 120), DIR },
        group = { ON, X, Y, num("size", "Taille", 8, 64), bool("fill", "Fond de la couleur du mob") },
        name = { ON, X, Y, POINT, SIZE, num("w", "Largeur maximale", 40, 260), LINED, bool("under", "Caché pendant un sort"), color("color", "Couleur") },
        level = { ON, X, Y, POINT, SIZE, LINED, num("alpha", "Opacité", 0.2, 1, 0.05), bool("rank", "Rang (+, r, b)"),
            bool("difficulty", "Couleur selon la difficulté"), color("color", "Couleur") },
        healthText = { ON, X, Y, POINT, SIZE,
            pick("format", "Contenu", Styles.LIFE), bool("stacked", "Les deux : sur deux lignes"), color("color", "Couleur") },
        cast = { ON,
            pick("place", "Place", { { "bar", "Barre à part" }, { "veil", "Voile sur la vie" }, { "side", "Colonne à gauche" } }),
            only(num("x", "Décalage horizontal", -200, 200), "place", "bar"), only(num("y", "Décalage vertical", -120, 120), "place", "bar"),
            only(num("w", "Largeur", 2, 260), "place", "bar", "side"), only(num("h", "Hauteur", 2, 120), "place", "bar"),
            only(pick("dir", "Remplissage", DIR.choices), "place", "bar", "veil"), only(bool("icon", "Icône du sort"), "place", "bar"),
            only(num("fh", "Hauteur combat (0 : non)", 0, 120), "place", "bar"),
            only(bool("tight", "Collée, sans bord"), "place", "bar"), only(bool("time", "Temps restant"), "place", "bar"),
            only(bool("ending", "Montrer comment le sort finit"), "place", "bar"),
            only(bool("who", "Nom de qui l'a interrompu"), "ending", true),
            color("color", "Interruptible"), color("channel", "Canalisé"), color("locked", "Non interruptible") },
        castName = { ON, X, Y, POINT, SIZE, num("w", "Largeur maximale", 40, 260), color("color", "Couleur") },
        power = { ON, pick("place", "Place", { { "bar", "Barre à part" }, { "side", "Trait à droite" } }),
            only(num("x", "Décalage horizontal", -200, 200), "place", "bar"), only(num("y", "Décalage vertical", -120, 120), "place", "bar"),
            num("w", "Largeur", 1, 260), only(num("h", "Hauteur", 1, 120), "place", "bar"), only(pick("dir", "Remplissage", DIR.choices), "place", "bar"),
            color("color", "Couleur") },
        auras = { ON, X, Y, num("size", "Taille des icônes", 10, 48), num("max", "Nombre maximum", 1, 8),
            pick("grow", "Direction", { { "center", "Centrée" }, { "right", "Vers la droite" }, { "left", "Vers la gauche" }, { "down", "Vers le bas" } }),
            num("wrap", "Par ligne", 1, 8), num("gap", "Écart", 0, 10), bool("timer", "Temps restant en chiffres"),
            bool("wide", "Icônes larges"), num("alpha", "Opacité", 0.2, 1, 0.05), bool("buffs", "Ses buffs à dissiper"), bool("control", "Contrôles à droite") },
        quest = { ON, X, Y, num("size", "Taille de l'icône", 8, 48), bool("progress", "Avancement"), color("color", "Couleur") },
        combo = { ON, X, Y, num("size", "Taille", 3, 24), num("gap", "Écart", 0, 12), color("color", "Couleur") },
        aggro = { ON, X, Y, num("w", "Largeur", 20, 260), num("h", "Hauteur", 1, 20) },
        aggroText = { ON, X, Y, POINT, SIZE },
        raid = { ON, X, Y, num("size", "Taille", 8, 64), bool("inner", "Rappel dans la barre") },
        rank = { ON, X, Y, num("size", "Taille", 6, 48) },
    },
}

-- ---------------------------------------------------------------- styles de départ

-- when "always" : les réglages d'aujourd'hui ; absent : ceux d'avant la 0.4 (le Classique avait déjà les nouveaux)
local function Aggro(when)
    local now = when ~= nil
    return {
        on = true, when = when or "group", where = "all", targetOnly = false, warnAt = 80, loose = not now, second = true,
        edge = false, healthColor = true, glow = true, glowAt = now and "warn" or "bad", priority = "aggro",
        colors = now and {
            good = { 0.42, 0.42, 0.84 }, warn = { 0.84, 0.67, 0 }, bad = { 0.84, 0.09, 0 }, other = { 0.61, 0.77, 0.84 }, loose = { 0.75, 0.40, 1 },
        } or {
            good = { 0.25, 0.68, 0.35 }, warn = { 0.94, 0.65, 0.12 }, bad = { 1, 0.23, 0.19 },
            other = { 0.35, 0.60, 1 }, loose = { 0.75, 0.40, 1 },
        },
    }
end

local WHITE, GOLD, SPELL, STEEL, MANA = { 1, 1, 1 }, { 1, 0.82, 0 }, { 1, 0.80, 0.27 }, { 0.62, 0.68, 0.78 }, { 0.35, 0.71, 1 }

-- Tout ce que les styles ont en commun : barres simples, serrées, sur fond translucide, plus grandes quand le mob se bat.
-- Chaque style change ensuite la forme et les places. Les couleurs sont celles qu'on voit.
local function Base(style)
    return {
        style = style, texture = "flat", font = "narrow", outline = true, border = "thin", mobOn = "health",
        scale = 1, targetScale = 1.15, otherAlpha = 1, offsetY = 0, compact = false, classColors = true,
        colors = {
            hostile = { 0.77, 0.11, 0.06 }, neutral = { 0.78, 0.67, 0.22 }, tapped = { 0.76, 0.76, 0.76 }, target = WHITE, bg = { 0.08, 0.08, 0.08 },
        },
        look = {
            mark = "corners", shade = 0.6, hover = 0.3, focus = true, execute = true, alpha = 0.81, farAlpha = 0.65, bgAlpha = 0.89,
            small = true, groups = false, oneRow = true, fightColors = true, idle = { 0.42, 0, 0 },
            questColor = true, quest = { 0.84, 0.31, 0 }, questNeutral = { 0.84, 0.54, 0 },
        },
        elements = {
            health = { on = true, x = 0, y = 0, w = 112, h = 12, fw = 120, fh = 16, dir = "H" },
            group = { on = false, x = -66, y = 0, size = 14, fill = false },
            name = { on = true, x = 0, y = 0, point = "CENTER", size = 11, w = 150, outline = false, under = false, color = WHITE },
            level = { on = true, x = 0, y = 0, point = "RIGHT", size = 8, outline = false, alpha = 0.7, rank = false, difficulty = true, color = GOLD },
            healthText = { on = true, x = 0, y = 0, point = "CENTER", size = 9, format = "value", stacked = false, color = { 0.9, 0.9, 0.9 } },
            cast = { on = true, place = "bar", x = 0, y = 0, w = 112, h = 10, dir = "H", icon = true, fh = 14,
                tight = true, time = true, ending = true, who = true, color = { 0.67, 0.47, 0 }, channel = { 0, 0.67, 0 }, locked = { 0.33, 0.33, 0.33 } },
            castName = { on = true, x = 0, y = 0, point = "CENTER", size = 12, w = 120, color = WHITE },
            power = { on = false, place = "bar", x = 0, y = 0, w = 100, h = 4, dir = "H", color = MANA },
            auras = { on = true, x = 0, y = 0, size = 26, max = 8, grow = "center", wrap = 4, gap = 1, timer = true,
                wide = true, alpha = 0.85, buffs = true, control = true },
            quest = { on = false, x = 66, y = 0, size = 12, progress = true, color = GOLD },
            combo = { on = false, x = 0, y = -30, size = 7, gap = 3, color = { 1, 0.80, 0.15 } },
            aggro = { on = false, x = 0, y = 9, w = 112, h = 3 },
            aggroText = { on = false, x = 62, y = 0, point = "LEFT", size = 11 },
            raid = { on = true, x = 0, y = 0, size = 22, inner = false },
            rank = { on = true, x = 0, y = 0, size = 12 },
        },
        aggro = Aggro("always"),
    }
end

local function Put(e, x, y) e.x, e.y = x, y end

local BUILD = {}

function BUILD.simple()
    local c = Base("simple")
    local e = c.elements
    e.name.under = true
    Put(e.name, 0, -11.5)                         -- juste sous la barre : un sort prend sa place
    Put(e.level, 56, 11)
    Put(e.cast, 0, -11)
    Put(e.power, 0, -8)
    Put(e.auras, 0, 19)
    e.raid.inner = true
    Put(e.raid, -82, 0)
    Put(e.rank, -64, 0)
    return c
end

-- La case entière est la vie, de haut en bas ; le sort est une petite barre dessous
function BUILD.square()
    local c = Base("square")
    local e = c.elements
    c.targetScale, c.offsetY, c.compact = 1.3, 10, true
    e.health.w, e.health.h, e.health.fw, e.health.fh, e.health.dir = 40, 40, 44, 44, "V"
    e.healthText.size, e.healthText.stacked = 12, true
    Put(e.group, 0, 12)
    e.name.w, e.name.under = 120, true
    Put(e.name, 0, -26)
    Put(e.level, 20, 26)
    Put(e.rank, -6, 26)
    e.cast.w, e.cast.fh = 40, 0
    Put(e.cast, 0, -25)
    e.castName.size = 11
    Put(e.castName, 0, -13)
    e.power.place, e.power.w = "side", 4
    -- à gauche, l'une sous l'autre : au-dessus, elles écarteraient toutes les plaques
    e.auras.grow, e.auras.wrap, e.auras.max = "down", 3, 6
    Put(e.auras, -35, 21)
    e.raid.size = 20
    Put(e.raid, 34, -6)
    Put(e.quest, 33, 22)
    Put(e.combo, 0, -52)
    Put(e.aggro, 0, 22)
    e.aggro.w = 40
    Put(e.aggroText, 26, 14)
    return c
end

-- La même idée en hauteur : le sort monte dans sa propre colonne, à gauche de la vie
function BUILD.column()
    local c = Base("column")
    local e = c.elements
    c.targetScale, c.offsetY, c.compact = 1.3, 12, true
    e.health.w, e.health.h, e.health.fw, e.health.fh, e.health.dir = 28, 48, 32, 52, "V"
    e.healthText.stacked = true
    Put(e.group, 0, 15)
    e.name.w, e.name.under = 120, true
    Put(e.name, 0, -30)
    Put(e.level, 14, 30)
    e.rank.size = 10
    Put(e.rank, 0, 30)
    e.cast.w, e.cast.h, e.cast.fh, e.cast.dir = 12, 48, 0, "V"
    Put(e.cast, -20, 0)
    e.castName.size = 11
    Put(e.castName, 20, -30)
    e.power.place, e.power.w = "side", 4
    e.auras.grow, e.auras.wrap, e.auras.max = "down", 3, 6
    Put(e.auras, 29, 17)
    e.raid.size = 18
    Put(e.raid, -37, -13)
    Put(e.quest, -38, 20)
    Put(e.combo, 0, -43)
    Put(e.aggro, 0, 26)
    e.aggro.w = 28
    Put(e.aggroText, 44, -20)
    return c
end

-- Une grosse barre : nom et niveau en haut, vie en bas, tout dedans. Rien ne disparaît pendant un sort.
function BUILD.block()
    local c = Base("block")
    local e = c.elements
    e.health.w, e.health.h, e.health.fw, e.health.fh = 118, 26, 124, 30
    Put(e.group, -69, 0)
    e.name.point, e.name.w = "LEFT", 92
    Put(e.name, -55, 6)
    e.level.size = 9
    Put(e.level, 55, 7)
    e.healthText.point, e.healthText.size = "RIGHT", 11
    Put(e.healthText, 55, -6)
    e.cast.w, e.cast.h = 118, 11
    Put(e.cast, 0, -18.5)
    e.power.w = 118
    Put(e.power, 0, -15)
    Put(e.auras, 0, 26)
    Put(e.quest, 72, 0)
    Put(e.combo, 0, -38)
    Put(e.raid, -87, 0)
    Put(e.rank, -67, 0)
    Put(e.aggro, 0, 16)
    e.aggro.w = 118
    Put(e.aggroText, 66, 0)
    return c
end

-- Une ligne très fine : elle cache le moins possible le combat. Niveau, nom et vie sur une seule ligne au-dessus.
function BUILD.clean()
    local c = Base("clean")
    local e = c.elements
    e.health.w, e.health.h, e.health.fw, e.health.fh = 130, 6, 136, 8
    Put(e.group, -73, 0)
    e.level.point = "LEFT"
    Put(e.level, -65, 9)
    e.name.point, e.name.w = "LEFT", 100
    Put(e.name, -54, 9)
    e.healthText.point, e.healthText.size = "RIGHT", 10
    Put(e.healthText, 65, 9)
    e.cast.w, e.cast.fh = 130, 12
    Put(e.cast, 0, -8)
    e.castName.size = 11
    e.power.w, e.power.h = 130, 2
    Put(e.power, 0, -5)
    Put(e.auras, 0, 27)
    Put(e.quest, 78, 0)
    Put(e.combo, 0, -26)
    Put(e.raid, -93, 0)
    Put(e.rank, -73, 3)
    Put(e.aggro, 0, 5)
    e.aggro.w = 130
    Put(e.aggroText, 72, 0)
    return c
end

-- Le Classique dans un cadre de métal, avec la case du niveau au bout ; nom au-dessus
function BUILD.forge()
    local c = Base("forge")
    local e = c.elements
    c.border, c.colors.target = "classic", GOLD
    Put(e.group, -68, 0)
    e.name.color = { 1, 0.91, 0.69 }
    Put(e.name, 0, 17)
    e.level.point, e.level.size, e.level.outline, e.level.alpha = "CENTER", 10, true, 1
    Put(e.level, 68, 0)
    Put(e.cast, 0, -15)
    Put(e.power, 0, -12)
    Put(e.auras, 0, 34)
    Put(e.quest, 88, 0)
    Put(e.combo, 0, -34)
    e.raid.inner = true
    Put(e.raid, -88, 0)
    Put(e.rank, -68, 0)
    Put(e.aggro, 0, 11)
    Put(e.aggroText, 84, 0)
    return c
end

function Styles:New(style)
    local c = A.Copy((BUILD[style] or BUILD.simple)())
    local cast = c.elements.cast
    cast.channel = cast.channel or A.Copy(cast.color)
    return c
end

-- ---------------------------------------------------------------- tailles

-- La même apparence pour un mob qui se bat (fight) ou un petit mob (kind = "minor" ou "pet") : la barre change de taille, et ce
-- qui l'entoure s'écarte d'autant. Rend cfg lui-même quand rien ne change. À garder : ne pas appeler à chaque dessin.
local SMALL = { minor = { 0.9, 0.95 }, pet = { 0.95, 0.95 } }
function Styles:Sized(cfg, fight, kind)
    local h, c = cfg.elements.health, cfg.elements.cast
    local small = cfg.look.small and SMALL[kind]
    local w = (fight and h.fw > 0 and h.fw or h.w) * (small and small[1] or 1)
    local high = (fight and h.fh > 0 and h.fh or h.h) * (small and small[2] or 1)
    local castH = fight and c.fh > 0 and c.fh or c.h
    if w == h.w and high == h.h and castH == c.h then return cfg end
    local out = {}
    for key, value in pairs(cfg) do out[key] = value end
    out.elements = {}
    for key, e in pairs(cfg.elements) do
        local copy = {}
        for field, value in pairs(e) do copy[field] = value end
        out.elements[key] = copy
    end
    local dx, dy = (w - h.w) / 2, (high - h.h) / 2
    local top, bottom, quarter = h.y + h.h / 2, h.y - h.h / 2, h.w / 4
    local tall = c.place == "bar" and c.dir == "V"          -- sort en colonne : il grandit comme la vie
    local castLow = c.y - c.h / 2                 -- ce qui est sous la barre de sort descend avec elle
    for key, e in pairs(out.elements) do
        if key == "health" then
            e.w, e.h = w, high
        elseif key == "castName" and c.place == "bar" and c.on then
            if tall then
                e.x = e.x - (c.x > h.x + quarter and dx or c.x < h.x - quarter and -dx or 0)
                if c.y + e.y <= bottom then e.y = e.y - dy end
            elseif e.x > quarter then e.x = e.x + dx elseif e.x < -quarter then e.x = e.x - dx end
        else
            if key ~= "raid" then
                if e.x > h.x + quarter then e.x = e.x + dx elseif e.x < h.x - quarter then e.x = e.x - dx end
            end
            if key == "cast" and e.y < bottom then
                e.y = e.y + e.h / 2 - dy - castH / 2
            elseif e.y >= top then
                e.y = e.y + dy
            elseif e.y <= bottom then
                e.y = e.y - dy - (c.on and c.place == "bar" and not tall and e.y <= castLow and castH - c.h or 0)
            end
            if (key == "cast" or key == "power" or key == "aggro") and (e.place or "bar") == "bar" and not (key == "cast" and tall) then e.w = e.w * w / h.w end
        end
    end
    out.elements.cast.h = tall and c.h * high / h.h or castH
    return out
end

-- ---------------------------------------------------------------- avant la 0.4.0

-- Les réglages d'origine de la 0.3.0 : ils disent ce que le joueur a changé, et complètent une vieille sauvegarde
local function OldBase(style)
    return {
        style = style, texture = "flat", font = "narrow", outline = true, border = "thin", mobOn = "health",
        scale = 1, targetScale = 1.2, otherAlpha = 0.85, offsetY = 0, compact = false, classColors = true,
        colors = {
            hostile = { 0.62, 0.17, 0.25 }, neutral = { 0.85, 0.70, 0.20 }, tapped = { 0.50, 0.50, 0.50 },
            target = WHITE, bg = { 0.055, 0.06, 0.07 },
        },
        look = {
            mark = "outline", shade = 0, hover = 0, focus = false, execute = false, alpha = 1, farAlpha = 1, bgAlpha = 1, small = false, groups = true,
            oneRow = false, fightColors = false, idle = { 0.42, 0, 0 }, questColor = false, quest = { 0.84, 0.31, 0 }, questNeutral = { 0.84, 0.54, 0 },
        },
        elements = {
            health = { on = true, x = 0, y = 0, w = 140, h = 17, fw = 0, fh = 0, dir = "H" },
            group = { on = true, x = 0, y = 0, size = 18, fill = false },
            name = { on = true, x = 0, y = 0, point = "LEFT", size = 11, w = 90, outline = true, under = false, color = WHITE },
            level = { on = false, x = 0, y = 0, point = "LEFT", size = 11, outline = true, alpha = 1, rank = true, difficulty = true, color = GOLD },
            healthText = { on = true, x = 0, y = 0, point = "RIGHT", size = 11, format = "percent", stacked = false, color = WHITE },
            cast = { on = true, place = "bar", x = 0, y = 0, w = 140, h = 12, dir = "H", icon = true, fh = 0,
                tight = false, time = false, ending = false, who = true, color = { 0.85, 0.60, 0.11 }, locked = STEEL },
            castName = { on = true, x = 0, y = 0, point = "LEFT", size = 10, w = 120, color = WHITE },
            power = { on = true, place = "bar", x = 0, y = 0, w = 140, h = 3, dir = "H", color = MANA },
            auras = { on = true, x = 0, y = 0, size = 18, max = 5, grow = "right", wrap = 8, gap = 3, timer = true,
                wide = false, alpha = 1, buffs = false, control = false },
            quest = { on = true, x = 0, y = 0, size = 18, progress = true, color = GOLD },
            combo = { on = true, x = 0, y = 0, size = 7, gap = 3, color = { 1, 0.80, 0.15 } },
            aggro = { on = false, x = 0, y = 0, w = 140, h = 3 },
            aggroText = { on = false, x = 0, y = 0, point = "LEFT", size = 11 },
            raid = { on = true, x = 0, y = 0, size = 20, inner = false },
            rank = { on = false, x = 0, y = 0, size = 12 },
        },
        aggro = Aggro(),
    }
end


local OLD = {}

-- La case entière est la vie ; le sort monte dessus ; la mana est un trait à droite ; le bord est l'aggro
function OLD.square()
    local c = OldBase("square")
    local e = c.elements
    c.targetScale, c.offsetY, c.compact = 1.4, 10, true
    c.aggro.healthColor, c.aggro.edge = false, true
    e.health.w, e.health.h, e.health.dir = 46, 46, "V"
    Put(e.group, 0, 8)
    e.healthText.point, e.healthText.size = "CENTER", 13
    Put(e.healthText, 0, -11)
    e.name.point, e.name.w = "CENTER", 120
    Put(e.name, 0, -33)
    e.level.point = "CENTER"
    Put(e.level, 0, 32)
    e.cast.place, e.cast.dir, e.cast.color = "veil", "V", SPELL
    e.castName.point, e.castName.color = "CENTER", SPELL
    Put(e.castName, 0, -45)
    e.power.place, e.power.w = "side", 5
    e.auras.size, e.auras.gap, e.auras.grow, e.auras.wrap = 15, 2, "down", 3
    Put(e.auras, -36, 17)
    -- à droite de la case, l'une sous l'autre : au-dessus, elles écarteraient toutes les plaques
    e.quest.size, e.raid.size = 16, 18
    Put(e.quest, 38, -7)
    Put(e.combo, 0, 32)
    Put(e.raid, 38, 14)
    Put(e.aggroText, 28, -14)
    Put(e.aggro, 0, -26)
    e.aggro.w = 46
    return c
end

-- La même idée en hauteur : sort, vie, mana
function OLD.column()
    local c = OldBase("column")
    local e = c.elements
    c.targetScale, c.offsetY, c.compact = 1.4, 12, true
    c.aggro.healthColor, c.aggro.edge = false, true
    e.health.w, e.health.h, e.health.dir = 26, 58, "V"
    e.group.size = 14
    Put(e.group, 0, -19)
    e.healthText.point, e.healthText.size = "CENTER", 10
    Put(e.healthText, 0, 21)
    e.name.point, e.name.w = "CENTER", 120
    Put(e.name, 0, -39)
    e.level.point = "LEFT"
    Put(e.level, 18, -28)
    e.cast.place, e.cast.w, e.cast.dir, e.cast.color = "side", 5, "V", SPELL
    e.castName.point, e.castName.color = "CENTER", SPELL
    Put(e.castName, 0, -51)
    e.power.place, e.power.w = "side", 5
    e.auras.size, e.auras.gap, e.auras.grow, e.auras.wrap = 17, 2, "down", 3
    Put(e.auras, 28, 19)
    e.quest.size, e.raid.size = 16, 18
    Put(e.quest, -28, -7)
    Put(e.combo, 0, 38)
    Put(e.raid, -28, 14)
    Put(e.aggroText, 18, -14)
    Put(e.aggro, 0, -32)
    e.aggro.w = 26
    return c
end

-- Un carré de la couleur du groupe, une barre de la couleur de l'aggro
function OLD.block()
    local c = OldBase("block")
    local e = c.elements
    c.mobOn = "group"
    c.aggro.edge = true                           -- un pourcentage secret ne peut prévenir que par le bord
    e.health.w, e.health.h = 118, 20
    Put(e.health, 11, 0)
    e.group.size, e.group.fill = 20, true
    Put(e.group, -59, 0)
    Put(e.name, -44, 0)
    e.name.w = 86
    e.level.point = "RIGHT"
    Put(e.level, 68, 17)
    Put(e.healthText, 66, 0)
    e.cast.w = 118
    Put(e.cast, 11, -18)
    Put(e.castName, -54, 0)
    e.power.w, e.power.h = 118, 2
    Put(e.power, 11, -9)
    Put(e.auras, -60, 22)
    Put(e.quest, 82, 0)
    Put(e.combo, 11, -31)
    Put(e.raid, 58, 22)                           -- au bout de la rangée de débuffs
    Put(e.aggroText, 74, 0)
    Put(e.aggro, 11, 13)
    e.aggro.w = 118
    return c
end

-- Niveau, nom et vie dans une seule barre
function OLD.clean()
    local c = OldBase("clean")
    local e = c.elements
    c.targetScale = 1.25
    c.colors.target = { 1, 0.83, 0.30 }
    e.group.on = false
    Put(e.group, -82, 0)
    e.level.on = true
    Put(e.level, -66, 0)
    Put(e.name, -44, 0)
    e.name.w = 78
    e.healthText.format = "percent"
    Put(e.healthText, 66, 0)
    Put(e.cast, 0, -16)
    Put(e.castName, -66, 0)
    e.power.h = 2
    Put(e.power, 0, -7.5)
    Put(e.auras, -61, 24)
    Put(e.quest, 84, 0)
    Put(e.combo, 0, -29)
    Put(e.raid, 58, 24)
    e.aggro.on = true
    Put(e.aggro, 0, 13)                           -- au-dessus du contour de cible
    Put(e.aggroText, 74, 0)
    return c
end

-- La bordure du jeu d'origine, avec sa case de niveau
function OLD.forge()
    local c = OldBase("forge")
    local e = c.elements
    c.texture, c.font, c.border = "classic", "friz", "classic"
    c.targetScale = 1.15
    c.colors.target, c.colors.bg = GOLD, { 0, 0, 0 }
    c.colors.hostile, c.colors.neutral = { 0.90, 0.10, 0.08 }, { 1, 0.85, 0.10 }
    e.health.w, e.health.h = 112, 11
    e.group.size = 14
    Put(e.group, -66, 0)
    e.name.point, e.name.size, e.name.w, e.name.color = "CENTER", 12, 160, { 1, 0.91, 0.69 }
    Put(e.name, 0, 16)
    e.level.on, e.level.point, e.level.size = true, "CENTER", 10
    Put(e.level, 66, 0)
    e.healthText.on, e.healthText.point, e.healthText.size, e.healthText.format = false, "CENTER", 9, "percent"
    e.cast.w, e.cast.h = 112, 10
    Put(e.cast, 0, -18)
    e.castName.size = 9
    Put(e.castName, -53, 0)
    e.power.w = 104
    Put(e.power, 0, -8)
    e.auras.grow = "center"
    Put(e.auras, 0, 34)
    Put(e.quest, -82, 0)
    Put(e.combo, 0, -30)
    Put(e.raid, 66, 34)
    e.aggro.on = true
    Put(e.aggro, 0, 8)
    e.aggro.w = 104
    Put(e.aggroText, 80, 0)
    return c
end

function Styles:Old(style)
    if OLD[style] then
        local c = A.Copy(OLD[style]())
        c.elements.cast.channel = c.elements.cast.channel or A.Copy(c.elements.cast.color)
        c.old = true
        return c
    end
    local c = self:New(style)
    c.elements.healthText.format = "both"
    c.old = true
    return c
end

local function Same(a, b)
    if type(a) == "number" and type(b) == "number" then return a - b < 1e-6 and b - a < 1e-6 end
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(b) do
        if not Same(a[key], value) then return false end
    end
    return true
end
Styles.Same = Same

local PLACE = { x = true, y = true, w = true, h = true, fw = true, fh = true, dir = true, point = true, grow = true, wrap = true, place = true }
-- Un profil complet de la 0.3 au nouveau dessin. Deuxième retour : vrai si le joueur y avait changé quelque chose.
-- Ce qu'il a changé est gardé. S'il a déplacé ou redimensionné une partie, toute sa disposition reste : elles vont ensemble.
-- chosen : le texte de vie est un choix du joueur (vu par Repair : la conversion peut le rendre égal à l'origine).
function Styles:Update(cfg, chosen)
    local new, old = self:New(cfg.style), self:Old(cfg.style)
    if not OLD[cfg.style] then cfg.old = nil return cfg, false end
    if Same(cfg, old) and not chosen then return new, false end
    local function keep(mine, was, out)
        for key, value in pairs(was) do
            if key ~= "elements" and not Same(mine[key], value) then
                if key == "aggro" or key == "colors" or key == "look" then keep(mine[key], value, out[key]) else out[key] = A.Copy(mine[key]) end
            end
        end
    end
    keep(cfg, old, new)
    local moved = false
    for key, e in pairs(old.elements) do
        for field, value in pairs(e) do
            if (PLACE[field] or key == "auras" and field == "size") and not Same(cfg.elements[key][field], value) then moved = true end
        end
    end
    for key, e in pairs(old.elements) do
        local mine, out = cfg.elements[key], new.elements[key]
        for field, value in pairs(e) do
            local follows = type(value) == "table" or field == "format" or key == "group" and field == "on"        -- couleurs, texte de vie, icône
            if not Same(mine[field], value) or moved and not follows then out[field] = A.Copy(mine[field]) end
        end
        if key == "group" and not Same(mine, e) then out.on = mine.on end                     -- icône réglée à la main : elle reste
    end
    if chosen then new.elements.healthText.format = cfg.elements.healthText.format end
    return new, true
end

-- ---------------------------------------------------------------- de la 0.2.0

-- Places d'origine de la 0.2.0 qui ont changé. Seules celles que le joueur n'a pas touchées suivent.
local MOVED = {
    square = { quest = { x = 38, y = 8, size = 18 }, raid = { x = 0, y = 46, size = 20 } },
    column = {
        health = { x = 0, y = 0, w = 26, h = 66 }, group = { x = 0, y = -22, size = 15 }, healthText = { x = 0, y = 42, size = 12 },
        name = { x = 0, y = -43 }, castName = { x = 0, y = -55 }, auras = { x = 27, y = 24, size = 17, gap = 3 },
        quest = { x = -27, y = 8, size = 18 }, combo = { x = 0, y = 54 }, raid = { x = 0, y = 68, size = 20 }, aggro = { x = 0, y = -36 },
    },
    block = { raid = { x = 0, y = 42 } }, clean = { raid = { x = 0, y = 44 } }, forge = { raid = { x = 0, y = 54 } },
}
local ALONE = { quest = true, raid = true, auras = true }      -- à côté de la case : chacune pour soi
function Styles:Move(cfg)
    local list = type(cfg.elements) == "table" and MOVED[cfg.style]
    if not list then return end
    local function untouched(key)
        local e = cfg.elements[key]
        if type(e) ~= "table" then return false end
        for field, value in pairs(list[key]) do
            if e[field] ~= value then return false end
        end
        return true
    end
    -- autour de la case, ces parties vont ensemble : une seule retouchée, et toutes gardent leur ancienne place
    local whole = true
    for key in pairs(list) do
        if not ALONE[key] and not untouched(key) then whole = false end
    end
    local new = self:Old(cfg.style)
    for key, old in pairs(list) do
        if ALONE[key] and untouched(key) or not ALONE[key] and whole then
            for field in pairs(old) do cfg.elements[key][field] = new.elements[key][field] end
        end
    end
end

-- ---------------------------------------------------------------- réparation

local function Finite(v) return type(v) == "number" and v == v and v > -1e9 and v < 1e9 end

local function Color(v, def)
    if type(v) == "table" and Finite(v[1]) and Finite(v[2]) and Finite(v[3]) then
        local out = {}
        for i = 1, 3 do out[i] = v[i] < 0 and 0 or v[i] > 1 and 1 or v[i] end
        return out
    end
    return { def[1], def[2], def[3] }
end
Styles.Color = Color

local function Value(field, v, def)
    if field.kind == "color" then return Color(v, def) end
    if field.kind == "bool" then
        if type(v) == "boolean" then return v end
    elseif field.kind == "number" then
        if Finite(v) then return v < field.min and field.min or v > field.max and field.max or v end
    else
        for i = 1, #field.choices do
            if field.choices[i][1] == v then return v end
        end
    end
    return def
end

local function Fill(fields, src, def)
    if type(src) ~= "table" then src = {} end
    local out = {}
    for i = 1, #fields do
        local key = fields[i].key
        out[key] = Value(fields[i], src[key], def[key])
    end
    return out
end

local FIRST = Aggro()                              -- ce que le joueur n'a jamais changé suit le nouveau style

local LIFE = { plain = "percent", full = "both" }                      -- choix d'avant la 0.4
local FIRST_LIFE = { simple = "full", square = "plain", column = "plain", block = "plain", clean = "percent", forge = "percent" }

-- Toujours un cfg complet, dans les bornes, sans clé inconnue. L'entrée n'est pas modifiée.
-- old : la sauvegarde vient d'avant la 0.4 (sinon, cela se voit à ce qui lui manque). cfg.old garde cette origine.
-- Deuxième retour : le joueur avait-il changé le texte de vie d'avant la 0.4 ?
function Styles:Repair(src, old)
    if type(src) ~= "table" then src = {} end
    if not BUILD[src.style] then                 -- 0.1.0, ou rien : apparence neuve, seuils et choix d'aggro gardés
        local aggro = {}
        for key, value in pairs(type(src.aggro) == "table" and src.aggro or {}) do
            if value ~= FIRST[key] then aggro[key] = value end
        end
        aggro.healthColor, aggro.edge, aggro.glow, aggro.colors = nil, nil, nil, nil
        src, old = { style = src.style == "classic" and "forge" or "simple", aggro = aggro }, false
    end
    local style = src.style
    -- une sauvegarde ou un texte d'avant la 0.4 se complète avec les réglages de son temps
    local before = old or src.old == true or type(src.elements) == "table" and (type(src.look) ~= "table" or src.look.groups == nil)
    local def, S = before and self:Old(style) or self:New(style), self.SCHEMA
    local out = Fill(S.global, src, def)
    out.style, out.old = style, before and true or nil
    out.colors = Fill(S.colors, src.colors, def.colors)
    out.look = Fill(S.look, src.look, def.look)
    out.aggro = Fill(S.aggro, src.aggro, def.aggro)
    out.aggro.colors = Fill(S.aggroColors, type(src.aggro) == "table" and src.aggro.colors or nil, def.aggro.colors)
    out.elements = {}
    local elements = type(src.elements) == "table" and src.elements or {}
    for _, key in ipairs(self.ORDER) do
        local mine = elements[key]
        if key == "cast" and type(mine) == "table" and type(mine.channel) ~= "table" and type(mine.color) == "table" then
            def.elements.cast.channel = Color(mine.color, def.elements.cast.color)         -- avant la 0.3 : une seule couleur
        end
        out.elements[key] = Fill(S.elements[key], mine, def.elements[key])
        if key == "healthText" and type(mine) == "table" and LIFE[mine.format or false] then out.elements[key].format = LIFE[mine.format] end
    end
    out.elements.health.on = true            -- la case de vie porte le reste
    local life = type(elements.healthText) == "table" and elements.healthText.format
    return out, old and (LIFE[life or false] or life == "percent" or life == "value") and life ~= FIRST_LIFE[style] or false
end
