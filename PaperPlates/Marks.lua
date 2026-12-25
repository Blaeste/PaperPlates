-- Paper Plates : les effets autour de la barre (cfg.look) : marque de la cible, voile sombre, survol, focus, seuil
-- d'exécution, lueur d'aggro. Rien n'est créé tant que le réglage est coupé ; rien ne tourne en boucle.
local _, ns = ...
local A = ns.A

local M = {}
ns.Marks = M

local Ask = A.Ask
local pcall, type = pcall, type
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\PaperPlates\\Media\\"

-- w.low : au-dessus de la vie, sous la barre de sort. Le nom et le texte de vie s'y rangent aussi.
local function New(w, key, layer, sub, file, blend)
    local tex = w.low[key]
    if not tex then
        tex = w.low:CreateTexture(nil, layer, nil, sub)
        tex:SetTexture(file)
        if blend then tex:SetBlendMode(blend) end
        tex:Hide()
        w.low[key] = tex
    end
    return tex
end
local function Off(w, key) if w.low[key] then w.low[key]:Hide() end end

-- ---------------------------------------------------------------- cible

-- Une seule équerre, dessinée par tools/make_marks.py pour le coin en haut à gauche, retournée pour les trois autres : { x, y } = sens
local CORNERS = { TOPLEFT = { -1, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { -1, -1 }, BOTTOMRIGHT = { 1, -1 } }
local OUT = 3                                     -- l'équerre dépasse de la barre
local BLUE, GLOW = { 0.15, 0.60, 1, 0.8 }, 14
local AMBER, HOT = { 1, 0.76, 0.22, 1 }, 10       -- alerte d'aggro : la même lueur, plus basse et dorée
M.GLOW = GLOW

-- Taille d'un coin : la hauteur de la barre, sans devenir énorme sur une case ni invisible sur une ligne
function M.Corner(h) return math.max(10, math.min(16, h)) end

local function Rim(w) return w.cfg.border == "classic" and w.body.metal[1] or w.health end      -- autour du cadre s'il y en a un

-- Une lueur au-dessus de la barre et son reflet au-dessous
local function Halo(w, above, below, sub, color, high)
    local rim = Rim(w)
    for key, up in pairs({ [above] = true, [below] = false }) do
        local tex = New(w, key, "OVERLAY", sub, MEDIA .. "glow", "ADD")
        local mine, its = up and "BOTTOM" or "TOP", up and "TOP" or "BOTTOM"
        tex:SetVertexColor(color[1], color[2], color[3], color[4])
        tex:SetTexCoord(0, 1, up and 0 or 1, up and 1 or 0)
        tex:SetHeight(high)
        tex:ClearAllPoints()
        tex:SetPoint(mine .. "LEFT", rim, its .. "LEFT")
        tex:SetPoint(mine .. "RIGHT", rim, its .. "RIGHT")
    end
end

local function StyleTarget(w, high)
    local size, bar, rim = M.Corner(high), w.health, Rim(w)
    for point, way in pairs(CORNERS) do
        local x, y = way[1], way[2]
        local tex = New(w, point, "OVERLAY", 7, MEDIA .. "corner")
        tex:SetTexCoord(x < 0 and 0 or 1, x < 0 and 1 or 0, y > 0 and 0 or 1, y > 0 and 1 or 0)
        tex:ClearAllPoints()
        tex:SetPoint(point, rim, point, x * OUT, y * OUT)
        tex:SetSize(size, size)
    end
    Halo(w, "up", "down", 6, BLUE, GLOW)
    local light = New(w, "light", "ARTWORK", 0, WHITE, "ADD")
    light:SetVertexColor(1, 1, 1, 0.07)
    light:SetAllPoints(bar)
end

function M:Target(w)
    if not w.low.up then return end
    local on = w.isTarget and w.cfg.look.mark == "corners"
    w.low.up:SetShown(on)
    w.low.down:SetShown(on)
    w.low.light:SetShown(on)
    for point in pairs(CORNERS) do w.low[point]:SetShown(on) end
end

-- Un mob qui se bat et n'est pas la cible s'assombrit, même sans cible
function M:Shade(w)
    if w.low.shade then w.low.shade:SetShown(w.fight and not w.isTarget and w.cfg.look.shade > 0) end
end

-- ---------------------------------------------------------------- survol, focus, aggro

function M:Hover(w, on)
    if w.low.hover then w.low.hover:SetShown(on and w.cfg.look.hover > 0) end
end
function M:Focus(w, on)
    if w.low.stripes then w.low.stripes:SetShown(on and w.cfg.look.focus) end
end

-- Alerte d'aggro
function M:Glow(w, on)
    if w.low.hot then
        w.low.hot:SetShown(on)
        w.low.hot2:SetShown(on)
    end
end

-- ---------------------------------------------------------------- exécution

-- La vie est secrète : une courbe du jeu la change en opacité (visible sous 20 %, sinon rien), sans que nous la lisions
local LIMIT, FAINT = 0.2, 0.3
local FINISHERS = { WARRIOR = 5308, PALADIN = 24275, HUNTER = 53351, PRIEST = 32379, WARLOCK = true }
local STEP = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step or 1
local curve
local function Curve()
    if curve == nil then
        curve = false
        local make = C_CurveUtil and C_CurveUtil.CreateCurve
        local ok, c = pcall(make or error)
        if ok and c and pcall(c.SetType, c, STEP) and pcall(c.AddPoint, c, 0, FAINT)
            and pcall(c.AddPoint, c, LIMIT, 0) then curve = c end
    end
    return curve or nil
end
local function Finisher()
    local ok, _, class = pcall(UnitClass, "player")
    local spell = ok and not A.IsSecret(class) and FINISHERS[class or false]
    if type(spell) ~= "number" then return spell end
    return Ask(C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook, spell) == true
end

local finisher                                    -- lu une fois, puis quand les sorts changent
-- Rend vrai s'il faut rhabiller les plaques
function M:SpellsChanged()
    local new = Finisher() or false
    local changed = finisher ~= nil and new ~= finisher
    finisher = new
    return changed and A.cfg.look.execute
end

function M:Execute(w, unit)
    if not w.exec then return end
    local ok, alpha = pcall(UnitHealthPercent, unit, true, curve)
    if not ok or type(alpha) == "nil" then alpha = 0 end
    w.exec.veil:SetAlpha(alpha)
    w.exec.line:SetAlpha(alpha)
end

local function StyleExecute(w, e)
    local x = w.parts                             -- gardé entre deux réglages ; w.exec : seulement s'il sert
    w.exec = nil
    if finisher == nil then finisher = Finisher() or false end
    if not w.preview and finisher and w.cfg.look.execute and UnitHealthPercent and Curve() then
        if not x then
            x = {}
            x.veil = w.body:CreateTexture(nil, "ARTWORK", nil, -8)       -- sous le remplissage
            x.veil:SetTexture(WHITE)
            x.veil:SetVertexColor(0.3, 0.3, 0.3, 1)
            x.line = w.low:CreateTexture(nil, "ARTWORK", nil, 3)
            x.line:SetBlendMode("ADD")
            w.parts = x
        end
        x.line:ClearAllPoints()
        x.veil:ClearAllPoints()
        x.veil:SetPoint("BOTTOMLEFT", w.health, "BOTTOMLEFT")
        if e.dir == "V" then                      -- case qui se vide de haut en bas : un trait couché
            x.veil:SetPoint("TOPRIGHT", w.health, "BOTTOMRIGHT", 0, e.h * LIMIT)
            x.line:SetTexture(WHITE)
            x.line:SetPoint("CENTER", w.health, "BOTTOM", 0, e.h * LIMIT)
            x.line:SetSize(e.w, 2)
        else
            x.veil:SetPoint("TOPRIGHT", w.health, "TOPLEFT", e.w * LIMIT, 0)
            x.line:SetTexture(MEDIA .. "cut")
            x.line:SetPoint("CENTER", w.health, "LEFT", e.w * LIMIT, 0)
            x.line:SetSize(M.Corner(e.h), e.h)
        end
        w.exec = x
    end
    if x then
        x.veil:SetAlpha(0)
        x.line:SetAlpha(0)
    end
end

-- ---------------------------------------------------------------- habillage

function M:Style(w, cfg)
    local look, e = cfg.look, cfg.elements.health
    if look.mark == "corners" then StyleTarget(w, e.h) end
    if look.shade > 0 then
        local tex = New(w, "shade", "OVERLAY", 6, WHITE)
        tex:SetVertexColor(0, 0, 0, look.shade)
        tex:SetAllPoints(w.health)
    end
    if look.hover > 0 then
        local tex = New(w, "hover", "ARTWORK", 1, WHITE, "ADD")
        tex:SetVertexColor(0.84, 0.84, 0.84, look.hover)
        tex:SetAllPoints(w.health)
    end
    if look.focus then
        local tex = New(w, "stripes", "ARTWORK", 2, MEDIA .. "stripes")
        tex:SetVertexColor(0, 0, 0, 0.5)
        tex:SetAllPoints(w.health)
    else
        Off(w, "stripes")
    end
    if cfg.aggro.glow and cfg.aggro.glowAt == "warn" then Halo(w, "hot", "hot2", 5, AMBER, HOT) else self:Glow(w, false) end
    StyleExecute(w, e)
end

function M:Clear(w)
    self:Hover(w, false)
    self:Focus(w, false)
    self:Glow(w, false)
    if w.low.shade then w.low.shade:Hide() end
end
