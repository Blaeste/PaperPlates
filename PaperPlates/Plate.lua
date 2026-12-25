-- Paper Plates : une plaque dessinée. La même sert en jeu (Engine) et dans l'aperçu de l'éditeur.
local _, ns = ...
local A = ns.A
local E = ns.Elements

local Plate = {}
ns.Plate = Plate

local Ask = A.Ask
local pairs, ipairs = pairs, ipairs
local min, max, floor = math.min, math.max, math.floor

-- événement d'unité -> élément à redessiner
local BY_EVENT = {}
for _, key in ipairs(ns.Styles.ORDER) do
    for _, event in ipairs(E[key].events or {}) do BY_EVENT[event] = E[key] end
end
Plate.BY_EVENT = BY_EVENT

function Plate:New(parent, preview)
    local w = CreateFrame("Frame", nil, parent)
    w:Hide()
    w:EnableMouse(false)
    w:SetSize(1, 1)
    w.preview = preview or false
    w.on = {}                                     -- éléments allumés
    w.id = {}                                     -- identité du mob (Mobs:Identify)
    w.isTarget = false
    w.top = CreateFrame("Frame", nil, w)          -- textes : devant les barres
    w.top:SetAllPoints()
    w.top:EnableMouse(false)
    w.top:SetFrameLevel(w:GetFrameLevel() + 8)
    w.hit = CreateFrame("Frame", nil, w)          -- ce qui se clique
    w.hit:EnableMouse(false)
    w.stack = CreateFrame("Frame", nil, w)        -- la place que le jeu garde libre en empilant
    w.stack:EnableMouse(false)
    w.stack.fill = w.stack:CreateTexture(nil, "BACKGROUND")   -- invisible : sans contenu, le jeu ignore ce cadre (vu en jeu)
    w.stack.fill:SetColorTexture(0, 0, 0, 0)
    w.stack.fill:SetAllPoints(w.stack)
    return w
end

local TEXT = { name = true, level = true, healthText = true, aggroText = true, castName = true }

-- ---------------------------------------------------------------- place prise

-- Largeur probable d'un texte. On ne mesure jamais le vrai : il peut être secret.
local LETTERS = { name = 17, level = 3, healthText = 4, castName = 11, aggroText = 15 }
Plate.LETTERS = LETTERS
function Plate.TextSize(key, e, cfg)
    if key == "healthText" then
        local digits, kind = E.health.Room(cfg)
        local n = kind == "percent" and 4 or digits + (kind == "both" and 9 or kind == "short" and 7 or 0)
        return n * e.size * 0.5, kind == "stacked" and 2 * e.size + 2 or e.size + 2
    end
    return min(e.w or 999, LETTERS[key] * e.size * 0.52), e.size + 2
end

-- Hors cible, un style compact ne montre ni le nom, ni le nom du sort, et une seule rangée de débuffs
local function Full(cfg, isTarget) return isTarget or not cfg.compact end
local function AuraMax(cfg, isTarget)
    local a = cfg.elements.auras
    return (isTarget or not cfg.compact and not cfg.look.oneRow) and a.max or min(a.max, a.wrap)
end

-- n absent : tout ce qui peut s'afficher. n donné : la place à garder libre avec n débuffs montrés, sans les petites images
-- posées à côté de la barre (marque, quête, rang, contrôle) : rares, elles écarteraient toutes les plaques pour rien.
local COMBO = { ROGUE = true, DRUID = true }
local function HasCombo()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and not A.IsSecret(class) and COMBO[class] or false
end
local function Extent(self, cfg, isTarget, n)
    local e, full = cfg.elements, Full(cfg, isTarget)
    local l, b, r, t = 0, 0, 0, 0
    local function add(x, y, w, h)
        l, r, b, t = min(l, x - w / 2), max(r, x + w / 2), min(b, y - h / 2), max(t, y + h / 2)
    end
    local h = e.health
    local L, B, R, T = E.health.Rim(cfg)                 -- la barre, et son cadre s'il y en a un
    add((L + R) / 2, (B + T) / 2, R - L, T - B)
    if cfg.look.mark == "corners" then
        if isTarget then add((L + R) / 2, (B + T) / 2, R - L + 8, T - B + 2 * ns.Marks.GLOW) else add(h.x, h.y, h.w + 2, h.h + 2) end
    end
    if cfg.aggro.glow and cfg.aggro.glowAt == "warn" then add((L + R) / 2, (B + T) / 2, R - L + 6, T - B + 8) end
    local pad = (cfg.aggro.edge and 2 or 1) + (cfg.aggro.glow and cfg.aggro.glowAt == "bad" and (isTarget and 6 or 3) or isTarget and 2 or 0)
    add(h.x, h.y, h.w + 2 * pad, h.h + 2 * pad)
    for key in pairs(LETTERS) do
        local v = e[key]
        if v.on and (full or key ~= "name" and key ~= "castName") then
            local w, high = self.TextSize(key, v, cfg)
            w = v.w or w                          -- nom long : toute la largeur permise
            local x, y = v.x, v.y
            if key == "castName" and e.cast.on and e.cast.place == "bar" then x, y = x + e.cast.x, y + e.cast.y end
            add(v.point == "LEFT" and x + w / 2 or v.point == "RIGHT" and x - w / 2 or x, y, w, high)
        end
    end
    for i = 1, 3 do
        local v = e[i == 1 and "cast" or i == 2 and "power" or "aggro"]
        if v.on and (v.place or "bar") == "bar" then
            add(v.x, v.y, v.w + (v.tight and 12 or 2), v.h + 2)      -- 12 : l'étincelle, au bout
            if v.tight and v.dir == "V" then add(v.x, v.y + v.h / 2 + E.cast.Icon(v) / 2, E.cast.Icon(v), E.cast.Icon(v))
            elseif v.tight then
                add(v.x - v.w / 2 - v.h / 2, v.y, v.h, v.h)
            elseif v.icon ~= nil then add(v.x - v.w / 2 - v.h / 2 - 4, v.y, v.h + 4, v.h + 4) end     -- icône ou bouclier
        end
    end
    local g, q, m = e.group, e.quest, e.raid
    if g.on then
        local size = g.size + (g.fill and (isTarget and 6 or 2) or 0)
        add(g.x, g.y, size, size)
    end
    if m.on and not n then add(m.x, m.y, m.size, m.size) end
    if e.rank.on and not n then add(e.rank.x - (e.rank.size + 1) / 2, e.rank.y, 2 * e.rank.size + 1, e.rank.size) end      -- deux images au plus
    if q.on and not n then
        add(q.x, q.y, q.size, q.size)
        local text = max(8, floor(q.size * 0.55))
        if q.progress then add(q.x, q.y - q.size / 2 - text / 2, 5 * text * 0.52, text + 2) end
    end
    if e.combo.on and isTarget and (not n or HasCombo()) then add(e.combo.x, e.combo.y, 5 * e.combo.size + 4 * e.combo.gap + 2, e.combo.size + 2) end
    local a = e.auras
    if a.on then
        local most, high = min(n or 99, AuraMax(cfg, isTarget)), E.auras.High(a)
        for i = 1, most do
            local x, y = E.auras.Spot(a, i, most)
            if a.wide and a.grow ~= "down" then add(a.x + x, a.y + y + 6, a.size, high + 12)      -- le nombre est au-dessus
            else add(a.x + x, a.y + y, a.size + 4, high + 4) end            -- le bord, et le nombre qui dépasse un peu
        end
        if a.control and not n then add(E.auras.HeldX(cfg) + 15, h.y + 5, 30, 28) end
    end
    return l, b, r, t
end

-- Tout ce qui peut s'afficher sur cette plaque, montré ou non en ce moment : la place ne change pas quand un sort ou un
-- débuff arrive, ni quand le mob entre en combat et change de taille. Gauche, bas, droite, haut autour du centre, à
-- l'échelle 1. Les points de combo ne vont que sur la cible.
function Plate:Bounds(cfg, isTarget, n)
    local l, b, r, t = Extent(self, cfg, isTarget, n)
    local fight = ns.Styles:Sized(cfg, true)
    if fight == cfg then return l, b, r, t end
    local L, B, R, T = Extent(self, fight, isTarget, n)
    return min(l, L), min(b, B), max(r, R), max(t, T)
end

local function Cover(f, w, l, b, r, t)
    f:ClearAllPoints()
    f:SetPoint("CENTER", w, "CENTER", (l + r) / 2, (b + t) / 2)
    f:SetSize(r - l, t - b)
end

-- w.hit, ce qui se clique : la case, le carré du groupe et la ligne du nom si elle est montrée. Le nom compte en hauteur
-- seulement : un nom long prendrait les clics des plaques voisines.
-- w.stack, ce que le jeu garde libre autour : la barre, ses textes, le sort, et les débuffs montrés en ce moment (n).
local HIT, GAP = 4, 2
local function Measure(cfg, isTarget, n)
    local l, b, r, t = Plate:Bounds(cfg, isTarget, n)
    local h, g, name = cfg.elements.health, cfg.elements.group, ns.Styles:Sized(cfg, true).elements.name
    local wide, high = max(h.w, h.fw), max(h.h, h.fh)         -- la même au repos et en combat
    local left, right, top, bottom = h.x - wide / 2, h.x + wide / 2, h.y + high / 2, h.y - high / 2
    if g.on and g.fill then
        left, right = min(left, g.x - g.size / 2), max(right, g.x + g.size / 2)
        top, bottom = max(top, g.y + g.size / 2), min(bottom, g.y - g.size / 2)
    end
    if name.on and Full(cfg, isTarget) then top, bottom = max(top, name.y + name.size / 2), min(bottom, name.y - name.size / 2) end
    left, bottom, right, top = left - HIT, bottom - HIT, right + HIT, top + HIT
    return { left, bottom, right, top, min(l - GAP, left), min(b - GAP, bottom), max(r + GAP, right), max(t + GAP, top) }
end

-- Toutes les plaques en jeu partagent les mêmes tailles (cible ou non, nombre de débuffs) : mesurées une fois par réglage, rien à créer ensuite
local sizes, sizesGen = {}, nil
local function Areas(w)
    local m
    if w.preview then
        m = Measure(w.base, w.isTarget)
    else
        if sizesGen ~= w.gen then
            sizesGen, sizes[true], sizes[false] = w.gen, {}, {}
            for n = 0, AuraMax(w.base, true) do sizes[true][n] = Measure(w.base, true, n) end
            for n = 0, AuraMax(w.base, false) do sizes[false][n] = Measure(w.base, false, n) end
        end
        m = sizes[w.isTarget][min(w.on.auras and w.auras.shown or 0, w.auraMax)]
    end
    local old = w.area
    if old == m then return false end
    w.area = m
    -- la zone cliquable ne dépend pas des débuffs : on n'y touche que si elle change
    if not old or old[1] ~= m[1] or old[2] ~= m[2] or old[3] ~= m[3] or old[4] ~= m[4] then Cover(w.hit, w, m[1], m[2], m[3], m[4]) end
    Cover(w.stack, w, m[5], m[6], m[7], m[8])
    return true
end

-- Le nombre de débuffs montrés a changé : la place à garder libre aussi
function Plate:Restack(w)
    if w.preview or w.sizedGen ~= w.gen or w.sizedFor ~= w.isTarget then return end      -- Compact va mesurer
    if Areas(w) and w.unit and w.plate then ns.Blizzard:Stack(w.plate, w.stack) end
end

-- Montre ou range ce qui est réservé à la cible, puis remesure ; rien à faire tant que ni la cible ni les réglages ne changent
local function Compact(w)
    local cfg = w.cfg
    local full = Full(cfg, w.isTarget) and true or false
    if w.sizedGen == w.gen and w.sizedFor == w.isTarget then return end
    w.sizedGen, w.sizedFor = w.gen, w.isTarget
    if w.on.name then w.name:SetShown(full) end
    if w.on.castName then w.castName:SetShown(full) end
    w.auraMax = AuraMax(cfg, w.isTarget)
    Areas(w)
end

-- Les tailles possibles (au repos ou en combat, trois sortes de mobs), calculées une fois par réglage
local sized, sizedGen = {}, nil
function Plate:Sized(cfg, gen, fight, kind)
    if not gen then return ns.Styles:Sized(cfg, fight, kind) end
    if sizedGen ~= gen then sizedGen, sized[true], sized[false] = gen, {}, {} end
    local list = sized[fight and true or false]
    kind = kind or "plain"
    if not list[kind] then list[kind] = ns.Styles:Sized(cfg, fight, kind) end
    return list[kind]
end

-- Le mob entre en combat ou en sort : une seule fois, jamais à chaque image. w.fight nil = le jeu ne le dit pas.
function Plate:Fight(w, fight)
    if w.fight == fight then return end
    w.fight = fight
    if self:Sized(w.base, w.gen, fight, w.kind) ~= w.cfg then
        if w.combo and w.combo.owner == w then w.combo.owner = nil end       -- les points de combo se replacent aussi
        self:Style(w, w.base, w.gen)
        self:Refresh(w)
    end
    ns.Marks:Shade(w)
end

-- cfg : les réglages du joueur (w.base) ; w.cfg est la version à la taille de ce mob
function Plate:Style(w, cfg, gen)
    w.base = cfg
    w.cfg = self:Sized(cfg, gen, w.fight, w.kind)
    cfg = w.cfg
    w.gen = gen or (w.gen or 0) + 1
    w.sizedGen = nil                              -- les textes vont être remontrés : remesurer
    for _, key in ipairs(ns.Styles.ORDER) do
        local el, e = E[key], cfg.elements[key]
        if e.on then
            if not w[key] then el.Create(w) end
            w.on[key] = true
            el.Style(w, e, cfg)
            if TEXT[key] then w[key]:Show() end
        elseif w.on[key] then
            w.on[key] = nil
            if el.Clear then el.Clear(w) end
            if w[key].Hide and w[key] ~= w.combo then w[key]:Hide() end
        end
    end
    ns.Marks:Style(w, cfg)
    self:Highlight(w, w.isTarget, w.dimmed)
end

-- Not My Aggro dessine sa bande dans la strate de la plaque du jeu : quand c'est lui qui montre l'aggro, on y reste,
-- sinon notre plaque de cible passerait devant sa bande.
Plate.lift = true
local function Strata(w, isTarget)
    if Plate.lift then return isTarget and "LOW" or "BACKGROUND" end
    local s = w.plate and w.plate:GetFrameStrata()
    return type(s) == "string" and not A.IsSecret(s) and s or "BACKGROUND"
end

-- Cible : plus grande, bordure de couleur, devant les autres. Les autres pâlissent s'il y a une cible.
function Plate:Highlight(w, isTarget, hasTarget)
    local cfg = w.cfg
    w.isTarget = isTarget
    Compact(w)
    w:SetScale(isTarget and cfg.scale * cfg.targetScale or cfg.scale)
    w.dimmed = hasTarget
    self:Fade(w)
    if not w.preview then w:SetFrameStrata(Strata(w, isTarget)) end
    E.health.Border(w)
    if w.on.group then E.group.Border(w) end
    ns.Marks:Target(w)
    ns.Marks:Shade(w)
end

-- Opacité : hors de portée, sinon celle du style, un peu moins si une autre plaque est la cible
function Plate:Fade(w)
    local cfg = w.cfg
    w:SetAlpha(w.far and cfg.look.farAlpha or cfg.look.alpha * ((w.isTarget or not w.dimmed) and 1 or cfg.otherAlpha))
end

function Plate:Clear(w)
    for _, key in ipairs(ns.Styles.ORDER) do
        if w.on[key] and E[key].Clear then E[key].Clear(w) end
    end
    ns.Marks:Clear(w)
    w.aggroLevel, w.aggroTank = nil, nil
    w.barR, w.groupR, w.paint = nil, nil, nil
end

-- ---------------------------------------------------------------- couleur de la barre de vie (ARCHITECTURE §5)

local URGENT = { bad = true, warn = true, loose = true }

-- Vrai pendant mon combat, quand l'aggro peut se montrer (Engine)
Plate.fighting = false

local function Reaction(w)
    local cfg, unit = w.cfg, w.unit
    local look = cfg.look
    if w.preview then return cfg.colors.hostile end
    if Ask(UnitIsPlayer, unit) then
        if cfg.classColors then
            local ok, _, class = pcall(UnitClass, unit)
            if ok and not A.IsSecret(class) and class then
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                if c then return nil, c.r, c.g, c.b end
            end
        end
        return cfg.colors.hostile
    end
    if Ask(UnitIsTapDenied, unit) then return cfg.colors.tapped end
    local reaction = Ask(UnitReaction, unit, "player")
    local neutral = type(reaction) == "number" and reaction >= 4
    if Plate.fighting and look.fightColors then
        if w.fight then return cfg.aggro.colors.good end              -- il se bat, mais pas contre moi
        if w.fight == false and not neutral and not w.questing then return look.idle end
    end
    if w.questing and look.questColor then return neutral and look.questNeutral or look.quest end
    return neutral and cfg.colors.neutral or cfg.colors.hostile
end

function Plate:Recolor(w)
    local cfg = w.cfg
    local a, level = cfg.aggro, w.aggroLevel
    local aggro = level and a.healthColor and a.colors[level] or nil
    local mob = w.paint or w.fakeMob or not w.preview and ns.Mobs:ColorOf(w.id) or nil
    local split = cfg.mobOn == "group" and w.on.group       -- le carré porte le mob, la vie porte l'aggro
    local own = not split and mob or nil
    local c, r, g, b
    if cfg.look.fightColors and not w.preview and Ask(UnitIsTapDenied, w.unit) then
        c = cfg.colors.tapped
    elseif aggro and URGENT[level] and not (own and a.priority == "mob") then
        c = aggro
    elseif own then
        c = own
    elseif aggro and (w.aggroTank or split or cfg.look.fightColors) then
        c = aggro
    else
        c, r, g, b = Reaction(w)
    end
    if c then r, g, b = c[1], c[2], c[3] end
    if r ~= w.barR or g ~= w.barG or b ~= w.barB then
        w.barR, w.barG, w.barB = r, g, b
        w.health:SetStatusBarColor(r, g, b)
    end
    if w.on.group then
        if mob then r, g, b = mob[1], mob[2], mob[3] end
        if r ~= w.groupR or g ~= w.groupG or b ~= w.groupB or w.id.group ~= w.groupKey then
            w.groupR, w.groupG, w.groupB, w.groupKey = r, g, b, w.id.group
            E.group.Draw(w, r, g, b)
        end
    end
end

-- r : lecture de Threat.lua (table partagée, ne pas la garder)
function Plate:DrawAggro(w, r)
    if w.on.aggro then E.aggro.Draw(w, r) end
    if w.on.aggroText then E.aggroText.Draw(w, r) end
    if w.cfg.aggro.edge then E.health.Threat(w, r) end
    if w.aggroLevel == r.level and w.aggroTank == r.tank and w.barR then return end
    w.aggroLevel, w.aggroTank = r.level, r.tank
    local halo, a = w.body.halo, w.cfg.aggro
    if a.edge then E.health.Border(w) end
    -- lueur : seulement quand il faut agir tout de suite
    local early = a.glowAt == "warn"
    ns.Marks:Glow(w, a.glow and early and r.level == "warn")
    if a.glow and not early and (r.level == "bad" or r.level == "loose") then
        local c = a.colors[r.level]
        halo:SetVertexColor(c[1], c[2], c[3], 0.45)
        halo:Show()
    else
        halo:Hide()
    end
    self:Recolor(w)
end

-- ---------------------------------------------------------------- jeu

function Plate:Refresh(w)
    local unit = w.unit
    for _, key in ipairs(ns.Styles.ORDER) do
        local el = E[key]
        if w.on[key] and el.Update and (key ~= "combo" or w.isTarget) then el.Update(w, unit) end
    end
    self:Recolor(w)
end

-- ---------------------------------------------------------------- aperçu

local fake = {}
-- ctx : lieu dont on montre les couleurs de groupe ("default" si absent). group : forcer un groupe (page Zone).
-- quiet : sans signal d'aggro, pour que la couleur du mob se voie
function Plate:Fake(w, i, ctx, group, quiet)
    E.group.Fake(w, i)
    if group then w.id.group = group end
    local color, _, plain = ns.Mobs:GroupColor(ctx or "default", w.id.group, w.cfg.look)
    w.fakeMob = not plain and color or nil
    for _, key in ipairs(ns.Styles.ORDER) do
        if w.on[key] and E[key].Fake and key ~= "group" then E[key].Fake(w, i) end
    end
    w.barR, w.groupR = nil, nil
    self:DrawAggro(w, ns.Threat:Fake(i, fake))
    if quiet or not w.cfg.aggro.on then
        w.aggroLevel = nil
        E.health.Border(w)
        w.body.halo:Hide()
        ns.Marks:Glow(w, false)
        if w.body.over then w.body.over:Hide() end
        if w.on.aggro then E.aggro.Clear(w) end
        if w.on.aggroText then E.aggroText.Clear(w) end
    end
    self:Recolor(w)
end

-- Région à l'écran d'un élément allumé (l'éditeur y pose ses poignées)
function Plate:Region(w, key)
    if key == "health" then return w.body end
    return w.on[key] and w[key] or nil
end
