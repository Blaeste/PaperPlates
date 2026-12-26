-- Paper Plates : les éléments d'une plaque. Un objet par élément :
--   Create(w)            crée les cadres (une fois, seulement si l'élément est allumé)
--   Style(w, e, cfg)     place et habille selon les réglages
--   Update(w, unit)      lit le jeu et dessine ; aucune table créée
--   Clear(w)             oublie l'unité précédente
--   Fake(w, i)           valeurs factices (aperçu de l'éditeur)
--   events               événements d'unité qui appellent Update
-- RÈGLE : une valeur secrète va directement au widget ; jamais comparée, jamais gardée, jamais relue.
local _, ns = ...
local A, L = ns.A, ns.L

local E = {}
ns.Elements = E

local Ask, IsSecret = A.Ask, A.IsSecret
local pcall, type, floor, GetTime = pcall, type, math.floor, GetTime
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BLACK = { 0, 0, 0 }

-- ---------------------------------------------------------------- outils

-- plain : ce texte-là sans contour, juste une ombre
local function Font(fs, cfg, size, plain)
    local line = cfg.outline and not plain
    fs:SetFont(ns.Styles:File(ns.Styles.FONTS, cfg.font), size, line and "OUTLINE" or "")
    if line then fs:SetShadowOffset(0, 0) else fs:SetShadowOffset(1, -1) end
end

-- La police est posée AVANT tout SetText (règle du jeu)
local function NewText(parent, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont("Fonts\\ARIALN.TTF", 10, "OUTLINE")
    fs:SetWordWrap(false)
    fs:SetShadowColor(0, 0, 0, 1)
    return fs
end

local function PlaceText(fs, w, e)
    fs:ClearAllPoints()
    fs:SetPoint(e.point, w, "CENTER", e.x, e.y)
    fs:SetJustifyH(e.point)
end

-- Barre avec fond et bord : une texture noire un peu plus grande derrière tient lieu de bordure
local function NewBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:EnableMouse(false)
    bar:SetStatusBarTexture(WHITE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    bar.edge:SetTexture(WHITE)
    bar.edge:SetVertexColor(0, 0, 0, 1)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    bar.bg:SetTexture(WHITE)
    bar.bg:SetAllPoints()
    return bar
end

local function Edge(bar, size)
    bar.edge:ClearAllPoints()
    bar.edge:SetPoint("TOPLEFT", -size, size)
    bar.edge:SetPoint("BOTTOMRIGHT", size, -size)
    bar.edge:SetShown(size > 0)
end

local function Skin(bar, cfg)
    bar:SetStatusBarTexture(ns.Styles:File(ns.Styles.TEXTURES, cfg.texture))
    local bg = cfg.colors.bg
    bar.bg:SetVertexColor(bg[1], bg[2], bg[3], 0.85)
    Edge(bar, cfg.border == "none" and 0 or 1)
end

-- Fond translucide : le bord devient quatre traits, sinon un carré plein derrière se verrait au travers
local function Glass(cfg) return cfg.look.bgAlpha < 1 and not cfg.aggro.edge and cfg.border ~= "classic" end

-- ---------------------------------------------------------------- temps écrit par le jeu

-- Le jeu écrit lui-même le temps restant dans le texte, même secret, sans code à chaque image. nil si ce client ne sait pas.
local ROUND = Enum and Enum.NumericRuleFormatRounding or {}
local DOWN = ROUND.Down or 2
local RULES = {
    cast = { { threshold = 0, format = "%.1f" } },
    aura = {
        { threshold = 0, step = 1, rounding = DOWN, format = "%.0f" },
        { threshold = 60, step = 1, rounding = DOWN, format = "%.0f:%02.0f", components = { { div = 60, step = 1, rounding = DOWN }, { mod = 60, step = 1, rounding = DOWN } } },
        { threshold = 180, step = 1, rounding = DOWN, format = "%.0fm", components = { { div = 60, step = 1, rounding = DOWN } } },
    },
}
local formats, fade = {}, nil

local function Formatter(kind)
    if formats[kind] == nil then
        local f = C_StringUtil.CreateNumericRuleFormatter()
        f:SetBreakpoints(RULES[kind])
        formats[kind] = f
    end
    return formats[kind]
end
-- rouge sous 15 % du temps, orange sous 30 %, puis blanc
local function Fade()
    if not fade then
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, CreateColor(1, 0, 0, 1))
        c:AddPoint(0.15, CreateColor(1, 0.5, 0, 1))
        c:AddPoint(0.30, CreateColor(1, 1, 1, 1))
        fade = c                                  -- seulement si tout a marché
    end
    return fade
end
local function MakeClock(fs, kind)
    local b = C_DurationUtil.CreateDurationTextBinding()
    b:SetFormatter(Formatter(kind))
    b:SetZeroDurationText("")
    b:SetExpiredText("")
    b:SetUpdateInterval(kind == "cast" and 0.1 or 0.2)
    if kind == "aura" then b:SetTextColorCurve(Fade(), Enum.DurationTextBindingProperty.RemainingPercent) end
    b:SetFontString(fs)
    return b
end
local function Clock(fs, kind)
    if not (C_DurationUtil and C_DurationUtil.CreateDurationTextBinding and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local ok, b = pcall(MakeClock, fs, kind)
    return ok and b or nil
end
-- duration nil, ou refusée : plus rien d'écrit
local function SetClock(b, fs, duration)
    if type(duration) ~= "nil" and pcall(b.SetDuration, b, duration) then
        pcall(b.Enable, b)
    else
        pcall(b.Disable, b)
        fs:SetText("")
    end
end

local function Direction(bar, dir) bar:SetOrientation(dir == "V" and "VERTICAL" or "HORIZONTAL") end

-- Barre à part : son fond, son bord noir
local function StyleBar(bar, w, e, cfg)
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    bar:SetSize(e.w, e.h)
    Skin(bar, cfg)
    bar.bg:Show()
end

-- Barre rangée dans la case : la case lui sert de fond et de bord
local function Bare(bar, cfg)
    Skin(bar, cfg)
    bar.bg:Hide()
    bar.edge:Hide()
end

-- ---------------------------------------------------------------- vie

local Health = { key = "health", events = { "UNIT_HEALTH", "UNIT_MAXHEALTH" } }
E.health = Health

-- Étages d'une case, au-dessus de w : bords, alerte secrète, fond, vie et mana, voile du sort. Les textes sont à w.top, ou à
-- w.low pour ceux que la barre de sort recouvre.
local BACK, OVER, BODY, FILL, VEIL, LOW, CAST = 1, 2, 3, 4, 5, 5, 6

local function Layer(parent, w, level)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f:SetFrameLevel(w:GetFrameLevel() + level)
    return f
end
local function Square(f, sub)
    local tex = f:CreateTexture(nil, "BACKGROUND", nil, sub)
    tex:SetTexture(WHITE)
    return tex
end
local function Around(tex, body, size)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", body, "TOPLEFT", -size, size)
    tex:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", size, -size)
end

function Health.Create(w)
    local body = Layer(w, w, BODY)
    local back = Layer(body, w, BACK)
    back:SetAllPoints(body)
    body.back = back
    body.halo, body.outline, body.edge = Square(back, -8), Square(back, -7), Square(back, -6)     -- lueur, cible, aggro
    body.halo:Hide()
    body.bg = Square(body, -8)
    body.bg:SetAllPoints()
    w.body = body
    local bar = CreateFrame("StatusBar", nil, body)
    bar:EnableMouse(false)
    bar:SetFrameLevel(w:GetFrameLevel() + FILL)
    bar:SetStatusBarTexture(WHITE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    w.health = bar
    w.low = Layer(body, w, LOW)                   -- effets (Marks.lua), nom et texte de vie d'un style où le sort les recouvre
    w.low:SetAllPoints(body)
end

-- La vie prend toute la case, moins la colonne du sort et le trait de mana quand ils sont là
local function Fit(w)
    local left, right = w.padL or 0, w.padR or 0
    if w.fitL == left and w.fitR == right then return end
    w.fitL, w.fitR = left, right
    w.health:ClearAllPoints()
    w.health:SetPoint("TOPLEFT", w.body, "TOPLEFT", left, 0)
    w.health:SetPoint("BOTTOMRIGHT", w.body, "BOTTOMRIGHT", -right, 0)
end

-- Un point de l'écran, quelle que soit l'échelle : l'écran fait 768 unités de haut à l'échelle 1
local function Pixel(w)
    local _, _, high = pcall(GetPhysicalScreenSize or error)
    local scale = Ask(w.GetEffectiveScale, w)
    if IsSecret(high) or type(high) ~= "number" or high <= 0 or type(scale) ~= "number" or scale <= 0 then return 1 end
    return 768 / high / scale
end

-- Cadre de métal, dessiné avec des carrés pleins l'un derrière l'autre : trait noir, métal (clair en haut et à gauche),
-- trait noir. Chaque trait fait un nombre entier de points de l'écran. La case du niveau est au bout si le niveau s'y trouve.
local RIM, BOX = 4, 16                            -- épaisseur du cadre et largeur de la case, à l'échelle 1
local METAL, SHINE = { 0.50, 0.40, 0.24 }, { 0.80, 0.68, 0.42 }
-- Bord droit de ce que le cadre entoure, et vrai si la case du niveau y est
local function RimRight(cfg)
    local h, l = cfg.elements.health, cfg.elements.level
    local right = h.x + h.w / 2
    if cfg.border ~= "classic" then return right, false end
    if l.on and l.point == "CENTER" and math.abs(l.y - h.y) <= h.h / 2 and l.x > right and l.x < right + 2 * BOX then return l.x + BOX / 2, true end
    return right, false
end
-- Place du cadre entier : gauche, bas, droite, haut
function Health.Rim(cfg)
    local h, pad = cfg.elements.health, cfg.border == "classic" and RIM or 0
    return h.x - h.w / 2 - pad, h.y - h.h / 2 - pad, RimRight(cfg) + pad, h.y + h.h / 2 + pad
end

local function Metal(w, cfg)
    local body, on = w.body, cfg.border == "classic"
    local m = body.metal
    if not on then
        for _, tex in ipairs(m or {}) do tex:Hide() end
        return
    end
    if not m then
        m = { gen = 0 }                           -- noir, métal, reflet du haut, reflet de gauche, trou de la barre, trou de la case
        for i = 1, 6 do m[i] = Square(body.back, i - 6) end
        for _, i in ipairs({ 1, 5, 6 }) do m[i]:SetVertexColor(0.03, 0.03, 0.03, 1) end
        body.metal = m
    end
    m.size = nil
    for i = 1, 6 do m[i]:Show() end
end

local function Spread(tex, body, l, t, r, b)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", body, "TOPLEFT", l, t)
    tex:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", r, b)
end
local function MetalSize(w)
    local m, p = w.body.metal, Pixel(w)
    if m.size == p then return end
    m.size = p
    local u = math.max(1, floor(1 / p + 0.5)) * p
    local h = w.cfg.elements.health
    local edge, boxed = RimRight(w.cfg)
    local far = edge - h.x - h.w / 2              -- ce qui dépasse la barre à droite : la case
    Spread(m[1], w.body, -4 * u, 4 * u, far + 4 * u, -4 * u)
    Spread(m[2], w.body, -3 * u, 3 * u, far + 3 * u, -3 * u)
    Spread(m[3], w.body, -3 * u, 3 * u, far + 3 * u, 0)
    m[3]:SetPoint("BOTTOMRIGHT", w.body, "TOPRIGHT", far + 3 * u, 2 * u)
    Spread(m[4], w.body, -3 * u, 3 * u, 0, -3 * u)
    m[4]:SetPoint("BOTTOMRIGHT", w.body, "BOTTOMLEFT", -2 * u, -3 * u)
    Spread(m[5], w.body, -u, u, u, -u)
    Spread(m[6], w.body, 0, u, far + u, -u)
    m[6]:SetPoint("TOPLEFT", w.body, "TOPRIGHT", 3 * u, u)
    m[6]:SetShown(boxed)
end
local function MetalColor(w, c)
    local m = w.body.metal
    local base, shine = METAL, SHINE
    if c then
        m[2]:SetVertexColor(c[1] * 0.75, c[2] * 0.75, c[3] * 0.75, 1)
        shine = c
    else
        m[2]:SetVertexColor(base[1], base[2], base[3], 1)
    end
    m[3]:SetVertexColor(shine[1], shine[2], shine[3], 1)
    m[4]:SetVertexColor(shine[1], shine[2], shine[3], 1)
end

-- Largeur d'une colonne rangée dans la case : jamais au point de cacher la vie, quel que soit le réglage
local SIDE_MAX = 12
local function SideWidth(w, e) return math.min(e.w, SIDE_MAX, floor(w.cfg.elements.health.w / 4)) end

function Health.Style(w, e, cfg)
    local body, bar = w.body, w.health
    body:ClearAllPoints()
    body:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    body:SetSize(e.w, e.h)
    body:Show()
    local bg = cfg.colors.bg
    body.bg:SetVertexColor(bg[1], bg[2], bg[3], Glass(cfg) and cfg.look.bgAlpha or 1)      -- opaque si le bord est un carré plein derrière
    bar:SetStatusBarTexture(ns.Styles:File(ns.Styles.TEXTURES, cfg.texture))
    Direction(bar, e.dir)
    w.padL, w.padR, w.fitL = 0, 0, nil
    Fit(w)
    Metal(w, cfg)
    -- bord d'aggro pour un pourcentage SECRET : vide sous le seuil, plein à partir du seuil, sans rien comparer
    if cfg.aggro.edge and not body.over then
        local over = CreateFrame("StatusBar", nil, body)
        over:EnableMouse(false)
        over:SetFrameLevel(w:GetFrameLevel() + OVER)
        over:SetStatusBarTexture(WHITE)
        over:Hide()
        body.over = over
    end
    if body.over then
        body.over:SetMinMaxValues(cfg.aggro.warnAt - 0.5, cfg.aggro.warnAt)
        Around(body.over, body, 2)
    end
    w.barR = nil                                  -- la texture a changé : reposer la couleur
    Health.Border(w)
end

-- Bord : couleur d'aggro si le style le veut, sinon noir. Autour, un contour sur la cible.
-- chaque trait : du coin de la case à un autre, avec ses décalages en points
local SIDES = { { "TOPLEFT", -1, 1, "TOPRIGHT", 1, 0 }, { "BOTTOMLEFT", -1, 0, "BOTTOMRIGHT", 1, -1 },
    { "TOPLEFT", -1, 0, "BOTTOMLEFT", 0, 0 }, { "TOPRIGHT", 0, 0, "BOTTOMRIGHT", 1, 0 } }
local function Lines(w, on)
    local body = w.body
    local list = body.lines
    if not list then
        if not on then return end
        list = {}
        for i = 1, 4 do
            list[i] = body:CreateTexture(nil, "BORDER")
            list[i]:SetTexture(WHITE)
            list[i]:SetVertexColor(0, 0, 0, 0.834)
        end
        body.lines = list
    end
    local p = on and Pixel(w)
    for i = 1, 4 do
        local line, s = list[i], SIDES[i]
        line:SetShown(on)
        if on and list.size ~= p then
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", body, s[1], s[2] * p, s[3] * p)
            line:SetPoint("BOTTOMRIGHT", body, s[4], s[5] * p, s[6] * p)
        end
    end
    if on then list.size = p end
end

function Health.Border(w)
    local cfg, body = w.cfg, w.body
    local glass, corners = Glass(cfg), cfg.look.mark == "corners"
    Lines(w, glass and cfg.border == "thin")
    local edge = cfg.aggro.edge
    local level = edge and w.aggroLevel
    local size = level and 2 or cfg.border == "thin" and (edge and 2 or 1) or 0       -- sans bordure, l'aggro se voit quand même
    local c = level and cfg.aggro.colors[level] or BLACK
    body.edge:SetVertexColor(c[1], c[2], c[3], 1)
    local metal = cfg.border == "classic"         -- le cadre prend la couleur lui-même
    body.edge:SetShown(size > 0 and not glass and not metal)
    Around(body.edge, body, size)
    local t = cfg.colors.target
    body.outline:SetShown(w.isTarget and not corners and not metal)
    if w.isTarget then
        body.outline:SetVertexColor(t[1], t[2], t[3], 1)
        Around(body.outline, body, size + 2)
        Around(body.halo, body, size + 6)
    else
        Around(body.halo, body, size + (metal and 7 or 3))
    end
    if metal then
        MetalSize(w)
        MetalColor(w, level and cfg.aggro.colors[level] or w.isTarget and t or nil)
    end
end

-- r : lecture d'aggro (Threat.lua)
function Health.Threat(w, r)
    local over = w.body.over
    if not over then return end
    if w.cfg.aggro.edge and r.level and r.overlay then
        local c = w.cfg.aggro.colors.warn
        over:SetStatusBarColor(c[1], c[2], c[3])
        over:SetValue(r.value)
        over:Show()
    else
        over:Hide()
    end
end

-- Nombre abrégé : « 1.2M », « 12M », « 123K ». Une décimale au premier palier seulement.
local STEPS = {
    { breakpoint = 1e10, abbreviation = "B", abbreviationIsGlobal = false, significandDivisor = 1e9, fractionDivisor = 1 },
    { breakpoint = 1e9, abbreviation = "B", abbreviationIsGlobal = false, significandDivisor = 1e8, fractionDivisor = 10 },
    { breakpoint = 1e7, abbreviation = "M", abbreviationIsGlobal = false, significandDivisor = 1e6, fractionDivisor = 1 },
    { breakpoint = 1e6, abbreviation = "M", abbreviationIsGlobal = false, significandDivisor = 1e5, fractionDivisor = 10 },
    { breakpoint = 1e4, abbreviation = "K", abbreviationIsGlobal = false, significandDivisor = 1e3, fractionDivisor = 1 },
    { breakpoint = 1e3, abbreviation = "K", abbreviationIsGlobal = false, significandDivisor = 100, fractionDivisor = 10 },
}
-- Paliers qui laissent entier un nombre de `digits` chiffres au plus. Le nombre peut être secret : c'est le jeu qui choisit.
-- Essayés d'abord sur un nombre à nous ; faux si ce client ne les suit pas.
local limits = {}
local function Limit(digits)
    if limits[digits] ~= nil then return limits[digits] end
    local first, list, done = 10 ^ digits, {}, false
    for _, step in ipairs(STEPS) do
        if step.breakpoint >= first then
            list[#list + 1] = step
            done = step.breakpoint == first
        elseif not done then                      -- le palier commence au milieu de celui-ci
            local cut = A.Copy(step)
            cut.breakpoint, done = first, true
            list[#list + 1] = cut
        end
    end
    local options = { breakpointData = list }
    local ok, text = pcall(AbbreviateNumbers or error, first - 1, options)
    limits[digits] = ok and not IsSecret(text) and text == ("%d"):format(first - 1) and options or false
    return limits[digits]
end
-- Texte abrégé si le nombre est trop long pour sa place ; nil : écrire le nombre entier
local function Short(value, digits)
    local options = Limit(digits)
    if options then
        local ok, s = pcall(AbbreviateNumbers, value, options)
        if ok then return s end
    end
    if digits < 7 and AbbreviateNumbers then      -- paliers refusés : ceux du jeu, plutôt qu'un nombre qui dépasse
        local ok, s = pcall(AbbreviateNumbers, value)
        if ok then return s end
    end
end

-- Combien de chiffres tiennent, et comment écrire « les deux » : sur deux lignes, avec une décimale, ou au plus court
-- quand le nom est sur la même ligne.
local function Same(cfg)
    local n, t = cfg.elements.name, cfg.elements.healthText
    return n.on and t.on and n.point == "LEFT" and t.point == "RIGHT" and math.abs(n.y - t.y) < t.size
end
function Health.Room(cfg)
    local e, h = cfg.elements.healthText, cfg.elements.health
    local both = e.format == "both"
    local kind = not both and e.format or e.stacked and "stacked" or Same(cfg) and "short" or "both"
    local fit = floor((h.w - 4) / (e.size * 0.5)) - (kind == "both" and 9 or kind == "short" and 7 or 0)
    return math.max(3, math.min(kind == "short" and 5 or 7, fit)), kind
end
-- Largeur laissée au nom quand la vie est au bout de la même ligne
function Health.NameWidth(cfg)
    local n, t = cfg.elements.name, cfg.elements.healthText
    if not Same(cfg) then return n.w end
    return math.max(20, math.min(n.w, t.x - n.x - ns.Plate.TextSize("healthText", t, cfg) - 3))
end

local function Percent(unit)
    if not UnitHealthPercent then return nil end
    local curve = CurveConstants and CurveConstants.ScaleTo100
    if not curve then return nil end
    local ok, v = pcall(UnitHealthPercent, unit, true, curve)
    if ok then return v end
end

-- « Les deux » : nombre entier, puis nombre abrégé
local LONG = { both = { "%d (%.1f%%)", "%s (%.1f%%)" }, short = { "%d (%.0f%%)", "%s (%.0f%%)" }, stacked = { "%d\n%.0f%%", "%s\n%.0f%%" } }

function Health.Update(w, unit)
    local bar = w.health
    local ok, max = pcall(UnitHealthMax, unit)
    if ok and type(max) ~= "nil" then bar:SetMinMaxValues(0, max) end
    local ok2, now = pcall(UnitHealth, unit)
    if ok2 and type(now) ~= "nil" then bar:SetValue(now) end
    if w.exec then ns.Marks:Execute(w, unit) end
    local text = w.on.healthText and w.healthText
    if not text then return end
    local kind = w.lifeKind
    local both = LONG[kind]
    local pct
    if kind ~= "value" then pct = Percent(unit) end
    local hasP, hasV = type(pct) ~= "nil", false
    if (both or kind == "value") and ok2 then hasV = type(now) ~= "nil" end
    local short
    if hasV then short = Short(now, w.lifeDigits) end                       -- secret accepté
    local whole = type(short) == "nil"
    if hasV and hasP then
        if whole then text:SetFormattedText(both[1], now, pct) else text:SetFormattedText(both[2], short, pct) end
    elseif hasP then text:SetFormattedText(kind == "both" and "(%.1f%%)" or "%.0f%%", pct)
    elseif hasV and whole then text:SetFormattedText("%d", now)
    elseif hasV then text:SetText(short)
    else text:SetText("") end
end

function Health.Clear(w)
    w.health:SetMinMaxValues(0, 1)
    w.health:SetValue(1)
    w.body.halo:Hide()
    if w.body.over then w.body.over:Hide() end
    if w.healthText then w.healthText:SetText("") end
end

local FAKE_HP = { 100, 64, 35, 82, 12 }
function Health.Fake(w, i)
    local v = FAKE_HP[(i - 1) % #FAKE_HP + 1]
    w.health:SetMinMaxValues(0, 100)
    w.health:SetValue(v)
    if w.on.healthText and w.healthText then
        local kind = w.lifeKind
        if kind == "value" then w.healthText:SetText(v * 21)
        elseif kind == "percent" then w.healthText:SetFormattedText("%d%%", v)
        else w.healthText:SetFormattedText(LONG[kind][1], v * 21, v) end
    end
end

-- Dessiné par Health.Update : les deux valeurs changent ensemble
local HealthText = { key = "healthText" }
E.healthText = HealthText
function HealthText.Create(w) w.healthText = NewText(w.top) end
function HealthText.Style(w, e, cfg)
    Font(w.healthText, cfg, e.size)
    PlaceText(w.healthText, w, e)
    w.lifeDigits, w.lifeKind = Health.Room(w.base)               -- la même au repos et en combat
    w.healthText:SetWordWrap(w.lifeKind == "stacked")            -- sinon le jeu garderait une seule ligne
    local under = cfg.elements.name.under         -- sous le voile sombre des autres mobs
    w.healthText:SetParent(under and w.low or w.top)
    w.healthText:SetDrawLayer("OVERLAY", under and 5 or 0)
    w.healthText:SetTextColor(e.color[1], e.color[2], e.color[3])
end

-- ---------------------------------------------------------------- groupe du mob

-- Une icône blanche, seule ou sur un carré de la couleur du mob. Dessinée par Plate:Recolor : elle change avec l'identité.
local Group = { key = "group" }
E.group = Group
local SHEET = "Interface\\AddOns\\PaperPlates\\Media\\groups"
local CELL = { boss = 0, caster = 1, melee = 2, small = 3 }

function Group.Create(w)
    local f = CreateFrame("Frame", nil, w.top)
    f:EnableMouse(false)
    f.outline, f.edge, f.bg = Square(f, -8), Square(f, -7), Square(f, -6)
    f.edge:SetVertexColor(0, 0, 0, 1)
    f.bg:SetAllPoints()
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetTexture(SHEET)
    f.icon:SetPoint("CENTER")
    w.group = f
end
function Group.Style(w, e)
    local f = w.group
    f:ClearAllPoints()
    f:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    f:SetSize(e.size, e.size)
    local icon = e.fill and e.size * 0.75 or e.size
    f.icon:SetSize(icon, icon)
    Around(f.edge, f, 1)
    Around(f.outline, f, 3)
    f.edge:SetShown(e.fill)
    f.bg:SetShown(e.fill)
    f:Show()
end
-- Contour de cible, en même temps que celui de la case
function Group.Border(w)
    local f, t = w.group, w.cfg.colors.target
    f.outline:SetShown(w.isTarget and w.cfg.elements.group.fill)
    f.outline:SetVertexColor(t[1], t[2], t[3], 1)
end
function Group.Draw(w, r, g, b)
    local f, cell = w.group, CELL[w.id.group]
    f.bg:SetVertexColor(r, g, b, 1)
    f.icon:SetShown(cell ~= nil)
    if cell then f.icon:SetTexCoord(cell / 4, (cell + 1) / 4, 0, 1) end
end
function Group.Clear(w) w.group.icon:Hide() end
local FAKE_GROUPS = { "caster", "melee", "boss", "small", "melee" }
function Group.Fake(w, i) w.id.group = FAKE_GROUPS[(i - 1) % 5 + 1] end

-- ---------------------------------------------------------------- nom

local Name = { key = "name", events = { "UNIT_NAME_UPDATE" } }
E.name = Name
function Name.Create(w) w.name = NewText(w.top) end
function Name.Style(w, e, cfg)
    Font(w.name, cfg, e.size, not e.outline)
    PlaceText(w.name, w, e)
    w.name:SetParent(e.under and w.low or w.top)
    w.name:SetDrawLayer("OVERLAY", e.under and 7 or 0)
    w.name:SetWidth(Health.NameWidth(cfg))
    w.name:SetAlpha(e.under and w.on.cast and w.cast:IsShown() and 0 or 1)
    w.name:SetTextColor(e.color[1], e.color[2], e.color[3])
end
function Name.Update(w, unit)
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) ~= "nil" then w.name:SetText(name) else w.name:SetText("") end
end
function Name.Clear(w) w.name:SetText("") end
local FAKE_NAMES = { "Sorcier défias", "Défias en maraude", "Contremaître", "Kobold mineur", "Loup des bois" }
function Name.Fake(w, i) w.name:SetText(L[FAKE_NAMES[(i - 1) % #FAKE_NAMES + 1]]) end

-- ---------------------------------------------------------------- niveau

local Level = { key = "level", events = { "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED" } }
E.level = Level
local SUFFIX = { elite = "+", rareelite = "r+", rare = "r", worldboss = "b" }

function Level.Create(w) w.level = NewText(w.top) end
function Level.Style(w, e, cfg)
    Font(w.level, cfg, e.size, not e.outline)
    PlaceText(w.level, w, e)
    w.level:SetAlpha(e.alpha)
    w.level:SetTextColor(e.color[1], e.color[2], e.color[3])
end
local function DrawLevel(w, level, rank, mine)
    local e = w.cfg.elements.level
    local suffix = e.rank and SUFFIX[rank] or ""
    if level < 0 then w.level:SetFormattedText("??%s", suffix) else w.level:SetFormattedText("%d%s", level, suffix) end
    local r, g, b = e.color[1], e.color[2], e.color[3]
    if e.difficulty and type(mine) == "number" then
        local d = level < 0 and 10 or level - mine
        if d >= 5 then r, g, b = 1, 0.1, 0.1
        elseif d >= 3 then r, g, b = 1, 0.5, 0.25
        elseif d >= -2 then r, g, b = 1, 1, 0
        elseif d >= -(5 + floor(mine / 10)) then r, g, b = 0.25, 0.75, 0.25
        else r, g, b = 0.6, 0.6, 0.6 end
    end
    w.level:SetTextColor(r, g, b)
end
function Level.Update(w, unit)
    local level = Ask(UnitEffectiveLevel or UnitLevel, unit)
    if type(level) ~= "number" then w.level:SetText("") return end
    DrawLevel(w, level, Ask(UnitClassification, unit), Ask(UnitLevel, "player"))
end
function Level.Clear(w) w.level:SetText("") end
local FAKE_RANK = { "elite", "elite", "worldboss", "normal", "elite" }
function Level.Fake(w, i) DrawLevel(w, i == 3 and -1 or 17 + i, FAKE_RANK[(i - 1) % 5 + 1], 20) end

-- ---------------------------------------------------------------- incantation

local Cast = { key = "cast", events = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}, told = true }                                  -- told : Update reçoit aussi le nom de l'événement
E.cast = Cast

function Cast.Create(w)
    local bar = NewBar(w.body)
    bar:Hide()
    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- trait en haut du voile, accroché au remplissage : le jeu le déplace lui-même
    bar.line = bar:CreateTexture(nil, "OVERLAY")
    bar.line:SetTexture(WHITE)
    -- bouclier : visible seulement si le sort ne peut pas être interrompu (la forme aide sans la couleur)
    bar.shield = bar:CreateTexture(nil, "OVERLAY", nil, 2)
    bar.shield:SetTexture("Interface\\CastingBar\\UI-CastingBar-Small-Shield")
    bar.shield:SetTexCoord(0, 36 / 256, 0, 1)
    bar.shield:SetAlpha(0)
    w.cast = bar
end

local VEIL_ALPHA = 0.45

-- Barre collée : sans bord, l'icône et le bouclier à sa hauteur, une étincelle au bout ; le temps, écrit par le jeu
local GUARD, OLDGUARD = "Interface\\GROUPFRAME\\UI-GROUP-MAINTANKICON", "Interface\\CastingBar\\UI-CastingBar-Small-Shield"
local function Trim(bar, e, cfg, tight, fill)
    if tight then
        bar.edge:Hide()
        local bg = cfg.colors.bg
        bar.bg:SetVertexColor(bg[1], bg[2], bg[3], cfg.look.bgAlpha)
        if not bar.spark then
            bar.spark = bar:CreateTexture(nil, "OVERLAY", nil, 1)
            bar.spark:SetTexture("Interface\\AddOns\\PaperPlates\\Media\\spark")
            bar.spark:SetBlendMode("ADD")
            bar.spark:SetVertexColor(1, 1, 1, 0.834)
        end
        bar.spark:ClearAllPoints()
        if fill then bar.spark:SetPoint("CENTER", fill, "RIGHT") end
        bar.spark:SetSize(12, e.h)
    end
    local up = e.dir == "V"
    if bar.spark then bar.spark:SetShown(tight and not up and not bar.over) end
    if bar.tight ~= tight then
        bar.tight = tight
        bar.shield:SetTexture(tight and GUARD or OLDGUARD)
        bar.shield:SetTexCoord(0, tight and 1 or 36 / 256, 0, 1)
        bar.shield:SetDesaturated(tight and true or false)
    end
    local timed = e.place == "bar" and e.time
    if timed and not bar.time then
        bar.time = NewText(bar)
        bar.clock = Clock(bar.time, "cast")
    end
    if bar.time then
        bar.time:ClearAllPoints()
        if up then bar.time:SetPoint("BOTTOM", 0, 2) else bar.time:SetPoint("RIGHT", -2, 0) end
        Font(bar.time, cfg, up and math.max(6, math.min(11, floor(e.w * 0.7))) or math.max(6, math.min(11, e.h + 1)))
        bar.time:SetShown(timed)
    end
end

function Cast.Icon(e) return math.min(e.w, 20) end        -- au bout d'une colonne

function Cast.Style(w, e, cfg)
    local bar, body = w.cast, w.body
    local veil, side = e.place == "veil", e.place == "side"
    local tight = e.place == "bar" and e.tight
    bar:SetFrameLevel(w:GetFrameLevel() + (veil and VEIL or tight and CAST or FILL))
    if veil or side then
        Bare(bar, cfg)
        bar:ClearAllPoints()
        if veil then
            bar:SetAllPoints(w.health)
        else
            bar:SetPoint("TOPLEFT", body, "TOPLEFT")
            bar:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT")
            bar:SetWidth(SideWidth(w, e))
        end
    else
        StyleBar(bar, w, e, cfg)
    end
    local up = side or e.dir == "V"
    Direction(bar, up and "V" or "H")
    local fill = bar:GetStatusBarTexture()
    bar.line:ClearAllPoints()
    bar.line:SetShown(veil and fill ~= nil)
    if veil and fill then
        if up then
            bar.line:SetPoint("TOPLEFT", fill, "TOPLEFT")
            bar.line:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
            bar.line:SetHeight(2)
        else
            bar.line:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
            bar.line:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
            bar.line:SetWidth(2)
        end
    end
    local icon = e.place == "bar" and e.icon
    bar.icon:SetShown(icon)
    bar.icon:ClearAllPoints()
    bar.shield:ClearAllPoints()
    Trim(bar, e, cfg, tight, fill)
    if tight and up then                          -- colonne : l'icône est posée dessus
        bar.icon:SetPoint("BOTTOM", bar, "TOP")
        bar.icon:SetSize(Cast.Icon(e), Cast.Icon(e))
        bar.shield:SetPoint("CENTER", bar, "TOP")
        bar.shield:SetSize(Cast.Icon(e), Cast.Icon(e))
    elseif tight then
        bar.icon:SetPoint("RIGHT", bar, "LEFT")
        bar.icon:SetSize(e.h, e.h)
        bar.shield:SetPoint("CENTER", bar, "LEFT")
        bar.shield:SetSize(e.h * 0.8, e.h)
    elseif e.place == "bar" then
        bar.icon:SetPoint("RIGHT", bar, "LEFT", -2, 0)
        bar.icon:SetSize(e.h + 4, e.h + 4)
        bar.shield:SetPoint("CENTER", bar, "LEFT", -(e.h + 4) / 2 - 2, 0)
        bar.shield:SetSize((e.h + 4) * 2, (e.h + 4) * 3)
    else
        -- dans la case, sans dépasser vers la voisine : au coin, ou à mi-hauteur d'une colonne (le chiffre est en haut)
        bar.shield:SetPoint("CENTER", body, side and "RIGHT" or "TOPRIGHT", -5, side and 0 or -6)
        bar.shield:SetSize(26, 39)
    end
    local alpha = veil and VEIL_ALPHA or tight and 0.96 or 1
    bar.alpha = alpha
    if CreateColor then
        local o, l, c = e.color, e.locked, e.channel
        bar.open, bar.closed = CreateColor(o[1], o[2], o[3], alpha), CreateColor(l[1], l[2], l[3], alpha)
        bar.flow, bar.lineFlow = CreateColor(c[1], c[2], c[3], alpha), CreateColor(c[1], c[2], c[3], 1)
        bar.lineOpen, bar.lineClosed = CreateColor(o[1], o[2], o[3], 1), CreateColor(l[1], l[2], l[3], 1)
    end
end

local function Column(w, on)
    local e = w.cfg.elements.cast
    w.padL = on and e.place == "side" and SideWidth(w, e) + 1 or 0
    Fit(w)
end

local DIRECTION = Enum and Enum.StatusBarTimerDirection or {}
local INSTANT = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate or 0

local function Lock(w, locked, flowing)
    local bar, e = w.cast, w.cfg.elements.cast
    local open, lineOpen, plain = bar.open, bar.lineOpen, e.color
    if flowing then open, lineOpen, plain = bar.flow, bar.lineFlow, e.channel end
    if IsSecret(locked) then
        local tex = bar:GetStatusBarTexture()
        if tex and tex.SetVertexColorFromBoolean and open then
            bar:SetStatusBarColor(1, 1, 1, 1)
            tex:SetVertexColorFromBoolean(locked, bar.closed, open)
            bar.line:SetVertexColorFromBoolean(locked, bar.lineClosed, lineOpen)
        else
            bar:SetStatusBarColor(plain[1], plain[2], plain[3], bar.alpha)
            bar.line:SetVertexColor(plain[1], plain[2], plain[3], 1)
        end
        if bar.shield.SetAlphaFromBoolean then bar.shield:SetAlphaFromBoolean(locked, 1, 0) end
        return
    end
    local c = locked and e.locked or plain
    bar:SetStatusBarColor(c[1], c[2], c[3], bar.alpha)
    bar.line:SetVertexColor(c[1], c[2], c[3], 1)
    bar.shield:SetAlpha(locked and 1 or 0)
end

local function Tick(bar) bar:SetValue(GetTime() * 1000) end

-- Le jeu fait avancer la barre lui-même. S'il refuse : début et fin (même secrets) comme bornes, et l'heure comme valeur,
-- seulement tant que cette barre est à l'écran.
local function Run(bar, getter, unit, direction, from, to)
    bar:SetScript("OnUpdate", nil)
    local ok, duration
    if getter then ok, duration = pcall(getter, unit) end
    if not ok then duration = nil end
    if bar.clock then SetClock(bar.clock, bar.time, duration) end
    if bar.SetTimerDuration then
        if type(duration) ~= "nil" and pcall(bar.SetTimerDuration, bar, duration, INSTANT, direction or 0) then return end
    end
    if type(from) ~= "nil" and type(to) ~= "nil" and pcall(bar.SetMinMaxValues, bar, from, to) then
        Tick(bar)
        bar:SetScript("OnUpdate", Tick)
    else
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
    end
end

local function Calm(bar)                          -- un nouveau sort coupe la fin du précédent
    if not bar.over then return end
    bar.over = nil
    bar.gone:Stop()
    bar.full:Hide()
    bar:SetAlpha(1)
end

-- Le sort prend la place du nom : sans ça, le nom se verrait au travers et sur les côtés
local function Cover(w, on)
    if w.on.name then w.name:SetAlpha(on and w.cfg.elements.name.under and 0 or 1) end
end

local function Stop(w)
    Calm(w.cast)
    w.cast:Hide()
    Cover(w, false)
    if w.on.castName then w.castName:SetText("") end
    Column(w, false)
end

-- Comment le sort finit : réussi (vert, s'efface tout de suite), interrompu ou raté (une seconde, puis s'efface).
-- L'effacement est une animation du jeu.
local ENDS = { done = { 0, 0.67, 0, 0 }, cut = { 0.67, 0.07, 0.07, 1 }, fail = { 0.27, 0.27, 0.27, 1 } }
local WHY = { UNIT_SPELLCAST_INTERRUPTED = "cut", UNIT_SPELLCAST_FAILED = "fail", UNIT_SPELLCAST_STOP = "done", UNIT_SPELLCAST_CHANNEL_STOP = "done" }
local SAID = { cut = "Interrompu", fail = "Raté" }

-- Qui a coupé le sort : son nom, couleur de sa classe (un familier n'en a pas), à la place de « Interrompu » que la barre rouge dit
-- déjà. L'identifiant, le nom et la classe peuvent être secrets : rien n'est lu ni gardé, le jeu les écrit.
local function Author(w, by)
    if type(by) == "nil" or not w.on.castName or not w.cfg.elements.cast.who then return end
    local text, named, name = w.castName, pcall(UnitNameFromGUID, by)
    local ok, _, class, _, _, _, player = pcall(GetPlayerInfoByGUID, by)
    if not ok then class, player = nil, nil end
    if not named or type(name) == "nil" then name = player end
    if type(name) == "nil" then return end
    w.cast.full:SetVertexColor(0.3, 0.02, 0.02, 1)                 -- rouge sombre : les couleurs de classe s'y lisent (vu en jeu)
    local color
    if type(class) ~= "nil" and C_ClassColor then
        ok, color = pcall(C_ClassColor.GetClassColor, class)
        if ok and color then
            local hexed, hex = pcall(color.GenerateHexColor, color)
            if hexed and pcall(text.SetFormattedText, text, "|c%s%s|r", hex, name) then return end
        end
    end
    pcall(text.SetText, text, name)
end

local function End(w, why)
    local bar, c = w.cast, ENDS[why]
    if bar.over and (bar.over == why or why == "done" or bar.over == "cut") then return end
    if not bar.gone then
        bar.gone = bar:CreateAnimationGroup()
        bar.gone.fade = bar.gone:CreateAnimation("Alpha")
        bar.gone.fade:SetFromAlpha(1)
        bar.gone.fade:SetToAlpha(0)
        bar.gone.fade:SetDuration(0.5)
        bar.gone:SetScript("OnFinished", function() Stop(w) end)
        bar.full = bar:CreateTexture(nil, "ARTWORK", nil, 7)       -- couvre la barre : le jeu peut encore la faire avancer dessous
        bar.full:SetAllPoints()
        bar.full:SetTexture(WHITE)
    end
    bar.gone:Stop()
    bar.over = why
    bar:SetScript("OnUpdate", nil)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar:SetStatusBarColor(c[1], c[2], c[3], 1)
    bar.full:SetVertexColor(c[1], c[2], c[3], 1)
    bar.full:Show()
    if bar.clock then SetClock(bar.clock, bar.time, nil) end
    if bar.spark then bar.spark:Hide() end
    bar.shield:SetAlpha(0)
    if SAID[why] and w.on.castName then w.castName:SetText(L[SAID[why]]) end
    bar.gone.fade:SetStartDelay(c[4])
    bar.gone:Play()
end

-- Appelé à chaque événement d'incantation : on redemande au jeu, donc un événement perdu ne laisse rien à l'écran
-- by : qui a coupé le sort, donné par le jeu avec l'événement (nil : personne, ou inconnu)
function Cast.Update(w, unit, event, by)
    local bar = w.cast
    local ok, name, shown, icon, from, to, locked, flowing, _
    if UnitCastingInfo then
        ok, name, shown, icon, from, to, _, _, locked = pcall(UnitCastingInfo, unit)
    end
    if ok and type(name) ~= "nil" then
        Run(bar, UnitCastingDuration, unit, DIRECTION.ElapsedTime, from, to)
    else
        ok = false
        if UnitChannelInfo then ok, name, shown, icon, from, to, _, locked = pcall(UnitChannelInfo, unit) end
        if not ok or type(name) == "nil" then
            local why = WHY[event or false]
            if event == "UNIT_SPELLCAST_CHANNEL_STOP" and type(by) ~= "nil" then why = "cut" end
            if w.cfg.elements.cast.ending and w.cfg.elements.cast.place == "bar" and bar:IsShown() and (why or bar.over) then
                if why then End(w, why) end
                if why == "cut" then Author(w, by) end
            else
                Stop(w)
            end
            return
        end
        flowing = true
        Run(bar, UnitChannelDuration, unit, DIRECTION.RemainingTime or 1, from, to)
    end
    if w.on.castName then
        if type(shown) ~= "nil" then w.castName:SetText(shown) else w.castName:SetText(name) end
    end
    Calm(bar)
    if bar.spark then bar.spark:SetShown(bar.tight and w.cfg.elements.cast.dir == "H") end
    bar.icon:SetTexture(icon)
    Lock(w, locked, flowing)
    bar:Show()
    Cover(w, true)
    Column(w, true)
end
function Cast.Clear(w) Stop(w) end
function Cast.Fake(w, i)
    local bar = w.cast
    if i > 2 then Stop(w) return end              -- exemple 1 : interruptible ; 2 : non
    Calm(bar)
    if bar.clock then pcall(bar.clock.Disable, bar.clock) end
    if bar.time then bar.time:SetText("1.4") end
    bar:SetScript("OnUpdate", nil)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.55)
    if w.on.castName then w.castName:SetText(L[i == 1 and "Soins" or "Trait de l'ombre"]) end
    bar.icon:SetTexture(i == 1 and "Interface\\Icons\\Spell_Holy_Heal" or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    Lock(w, i == 2)
    bar:Show()
    Cover(w, true)
    Column(w, true)
end

-- Le nom du sort, dessiné par Cast. Avec une barre à part, il se place par rapport à elle et la suit.
local CastName = { key = "castName" }
E.castName = CastName
function CastName.Create(w) w.castName = NewText(w.top) end
function CastName.Style(w, e, cfg)
    local text, cast = w.castName, cfg.elements.cast
    text:SetParent(cast.on and cast.place == "bar" and cast.tight and w.cast or w.top)     -- s'efface avec sa barre
    Font(text, cfg, e.size)
    text:ClearAllPoints()
    text:SetPoint(e.point, cast.on and cast.place == "bar" and w.cast or w, "CENTER", e.x, e.y)
    text:SetJustifyH(e.point)
    text:SetWidth(e.w)
    text:SetTextColor(e.color[1], e.color[2], e.color[3])
end
function CastName.Clear(w) w.castName:SetText("") end

-- ---------------------------------------------------------------- mana

local Power = { key = "power", events = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" } }
E.power = Power
function Power.Create(w)
    w.power = NewBar(w.body)
    w.power:Hide()
end
function Power.Style(w, e, cfg)
    local bar = w.power
    bar:SetFrameLevel(w:GetFrameLevel() + VEIL)
    if e.place == "side" then
        Bare(bar, cfg)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", w.body, "TOPRIGHT")
        bar:SetPoint("BOTTOMRIGHT", w.body, "BOTTOMRIGHT")
        bar:SetWidth(SideWidth(w, e))
    else
        StyleBar(bar, w, e, cfg)
    end
    Direction(bar, e.place == "side" and "V" or e.dir)
    bar:SetStatusBarColor(e.color[1], e.color[2], e.color[3])
end
local function ShowPower(w, on)
    local e = w.cfg.elements.power
    w.power:SetShown(on)
    w.padR = on and e.place == "side" and SideWidth(w, e) + 1 or 0
    Fit(w)
end
function Power.Update(w, unit)
    local bar = w.power
    if Ask(UnitPowerType, unit) ~= 0 then ShowPower(w, false) return end
    local ok, max = pcall(UnitPowerMax, unit, 0)
    if not ok or type(max) == "nil" or not IsSecret(max) and max <= 0 then ShowPower(w, false) return end
    local ok2, now = pcall(UnitPower, unit, 0)
    if not ok2 or type(now) == "nil" then ShowPower(w, false) return end
    if IsSecret(max) and not IsSecret(now) and now <= 0 then ShowPower(w, false) return end      -- voir Mobs:HasMana
    bar:SetMinMaxValues(0, max)
    bar:SetValue(now)
    ShowPower(w, true)
end
function Power.Clear(w) ShowPower(w, false) end
function Power.Fake(w, i)
    w.power:SetMinMaxValues(0, 100)
    w.power:SetValue(70)
    ShowPower(w, i == 1 or i == 3)
end

-- ---------------------------------------------------------------- mes débuffs

-- UNIT_AURA passe par la file d'attente du moteur (voir Engine) : jamais lu plus d'une fois par 0,1 s
local Auras = { key = "auras" }
E.auras = Auras
local FILTER = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY"
local MINE, HELD = FILTER .. "|!CROWD_CONTROL", "HARMFUL|CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY"      -- contrôles : à part, de tout le monde
local BUFFS = { "HELPFUL|DISPELLABLE|INCLUDE_NAME_PLATE_ONLY", "HELPFUL|IMPORTANT|!DISPELLABLE|INCLUDE_NAME_PLATE_ONLY" }
local HELD_W, HELD_H = 30, 18
local SORT = Enum and Enum.UnitAuraSortRule and Enum.UnitAuraSortRule.Expiration

function Auras.Create(w)
    w.auras = CreateFrame("Frame", nil, w)
    w.auras:EnableMouse(false)
    w.auras.list = {}
end

local function NewIcon(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetTexture(WHITE)
    f.edge:SetVertexColor(0, 0, 0, 1)
    f.edge:SetPoint("TOPLEFT", -1, 1)
    f.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints()
    f.cd:EnableMouse(false)
    if f.cd.SetDrawEdge then f.cd:SetDrawEdge(false) end
    if f.cd.SetReverse then f.cd:SetReverse(true) end
    f.top = CreateFrame("Frame", nil, f)
    f.top:SetAllPoints()
    f.top:EnableMouse(false)
    f.top:SetFrameLevel(f.cd:GetFrameLevel() + 1)
    f.count = NewText(f.top)
    f.count:SetPoint("BOTTOMRIGHT", 2, -2)
    f:Hide()
    return f
end

local function High(e) return e.wide and floor(e.size * 16 / 26 + 0.5) or e.size end
Auras.High = High

local function Dress(f, e, cfg, held)
    local wide, high = e.wide, held and HELD_H or High(e)
    f:SetSize(held and HELD_W or e.size, high)
    if not f.time then
        f.time = NewText(f.top)
        f.time:SetPoint("CENTER")
        f.clock = Clock(f.time, "aura")
    end
    local own = f.clock ~= nil                    -- notre texte ; sinon celui du jeu, à la taille de l'icône
    if not own and f.cd.GetCountdownFontString then
        local ok, theirs = pcall(f.cd.GetCountdownFontString, f.cd)
        if ok and theirs then pcall(Font, theirs, cfg, math.max(6, floor(high * 0.6 + 0.5))) end
    end
    if f.time then
        Font(f.time, cfg, held and 12 or wide and floor(high * 15 / 16 + 0.5) or math.max(6, floor(high * 0.6 + 0.5)), held)
        f.time:SetShown(own and e.timer)
    end
    if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(own or not e.timer) end
    Font(f.count, cfg, wide and floor(high * 0.625 + 0.5) or math.max(8, floor(e.size * 0.5)))
    local beside = not wide or e.grow == "down" and not held       -- en colonne, le nombre irait sur l'icône du dessus
    if f.wide == wide and f.beside == beside then return end
    f.wide, f.beside = wide, beside
    -- large : bord d'un point à l'intérieur, image coupée en haut et en bas, nombre au-dessus
    local out = wide and 0 or 1
    f.edge:ClearAllPoints()
    f.edge:SetPoint("TOPLEFT", -out, out)
    f.edge:SetPoint("BOTTOMRIGHT", out, -out)
    f.icon:ClearAllPoints()
    f.icon:SetPoint("TOPLEFT", 1 - out, out - 1)
    f.icon:SetPoint("BOTTOMRIGHT", out - 1, 1 - out)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, wide and 0.60 or 0.92)
    f.count:ClearAllPoints()
    if beside then f.count:SetPoint("BOTTOMRIGHT", 2, -2) else f.count:SetPoint("BOTTOM", f, "TOP") end
end

-- Icône n° i, créée au premier besoin
local function Icon(w, i)
    local list = w.auras.list
    local f = list[i]
    if not f then
        f = NewIcon(w.auras)
        list[i] = f
        Dress(f, w.cfg.elements.auras, w.cfg)
    end
    return f
end

-- Place de l'icône i sur n : une ligne (ou une colonne) de `wrap` icônes, puis la suivante, en s'éloignant de la plaque
local function Spot(e, i, n)
    local step, rise = e.size + e.gap, e.wide and High(e) + 12 or e.size + e.gap       -- le nombre tient entre deux rangées larges
    local line, at = floor((i - 1) / e.wrap), (i - 1) % e.wrap
    if e.grow == "down" then return line * step * (e.x < 0 and -1 or 1), -at * (High(e) + e.gap) end
    if e.grow == "right" then return at * step, line * rise end
    if e.grow == "left" then return -at * step, line * rise end
    local here = math.min(e.wrap, n - line * e.wrap)
    return (at - (here - 1) / 2) * step, line * rise
end

Auras.Spot = Spot

-- La place ne dépend que du nombre d'icônes montrées
local function Row(w, n)
    if w.auras.shown == n then return end
    w.auras.shown = n
    local e, list = w.cfg.elements.auras, w.auras.list
    for i = 1, n do
        local x, y = Spot(e, i, n)
        list[i]:ClearAllPoints()
        list[i]:SetPoint("CENTER", w, "CENTER", e.x + x, e.y + y)
        list[i]:Show()
    end
    for i = n + 1, #list do
        list[i].id = nil
        list[i]:Hide()
    end
    ns.Plate:Restack(w)
end

function Auras.Style(w, e, cfg)
    -- le cadre couvre la première ligne : l'éditeur y pose sa poignée
    local n = math.min(e.max, e.wrap)
    local x, y = Spot(e, n, n)
    local long = n * e.size + (n - 1) * e.gap
    w.auras:ClearAllPoints()
    w.auras:SetPoint("CENTER", w, "CENTER", e.x + (e.grow == "center" and 0 or x / 2), e.y + y / 2)
    w.auras:SetSize(e.grow == "down" and e.size or long, e.grow == "down" and n * High(e) + (n - 1) * e.gap or High(e))
    w.auras:SetAlpha(e.alpha)
    w.auras:SetFrameLevel(w:GetFrameLevel() + (cfg.look.mark == "corners" and 9 or 1))       -- devant la lueur de cible
    w.auras.shown = nil
    w.auras:Show()
    for _, f in ipairs(w.auras.list) do Dress(f, e, cfg) end
    local held = w.auras.held
    if e.control and not held then
        held = NewIcon(w.auras)
        held.edge:SetVertexColor(0.8, 0, 0, 1)
        w.auras.held = held
    end
    if held then
        Dress(held, e, cfg, true)
        held:ClearAllPoints()
        held:SetPoint("LEFT", w, "CENTER", Auras.HeldX(cfg), cfg.elements.health.y)
        if not e.control then held:Hide() end
    end
end
-- Bord gauche des contrôles : 6 après la barre (et son cadre), du côté où les débuffs ne sont pas
function Auras.HeldX(cfg)
    local h, a, c = cfg.elements.health, cfg.elements.auras, cfg.elements.cast
    local left, _, right = Health.Rim(cfg)
    local grown = math.max(0, h.fw - h.w) / 2     -- la même place au repos et en combat
    if a.grow == "center" or a.x <= h.x then return right + grown + 6 end
    if c.on and c.place == "bar" and c.dir == "V" then left = math.min(left, c.x - c.w / 2) end
    return left - grown - 6 - HELD_W
end

-- Remplit f avec cet effet ; faux si le jeu ne donne rien
local function Fill(f, unit, id)
    local api = C_UnitAuras
    local plain = not IsSecret(id)
    if not plain or f.id ~= id then
        f.id = nil
        local ok, aura = pcall(api.GetAuraDataByAuraInstanceID, unit, id)
        if not ok or IsSecret(aura) or type(aura) ~= "table" then return false end
        f.icon:SetTexture(aura.icon)
        f.id = plain and id or nil
    end
    local ok, duration
    if api.GetAuraDuration then ok, duration = pcall(api.GetAuraDuration, unit, id) end
    if not ok then duration = nil end
    if type(duration) ~= "nil" and f.cd.SetCooldownFromDurationObject then
        pcall(f.cd.SetCooldownFromDurationObject, f.cd, duration)
    elseif f.cd.Clear then
        f.cd:Clear()
    end
    if f.clock then SetClock(f.clock, f.time, duration) end
    local ok2, count
    if api.GetAuraApplicationDisplayCount then ok2, count = pcall(api.GetAuraApplicationDisplayCount, unit, id, 2) end
    if ok2 and type(count) ~= "nil" then f.count:SetText(count) else f.count:SetText("") end
    return true
end

-- Numéros des effets, ou nil si le jeu refuse
local function Ids(unit, filter, most)
    local ok, ids = pcall(C_UnitAuras.GetUnitAuraInstanceIDs, unit, filter, most, SORT)
    if ok and not IsSecret(ids) and type(ids) == "table" then return ids end
end

local function Add(w, unit, ids, n)
    for i = 1, ids and w.auraMax - n or 0 do
        local id = ids[i]
        if type(id) == "nil" then break end
        if Fill(Icon(w, n + 1), unit, id) then n = n + 1 end
    end
    return n
end

function Auras.Update(w, unit)
    local api = C_UnitAuras
    if not api or not api.GetUnitAuraInstanceIDs then return end
    local e, held, n = w.cfg.elements.auras, w.auras.held, 0
    if e.control then
        local mine = Ids(unit, MINE, w.auraMax)
        n = Add(w, unit, mine or Ids(unit, FILTER, w.auraMax), 0)          -- filtre inconnu de ce client : tout ensemble
        local ids = mine and Ids(unit, HELD, 1)
        held:SetShown(ids and type(ids[1]) ~= "nil" and Fill(held, unit, ids[1]) or false)
    else
        n = Add(w, unit, Ids(unit, FILTER, w.auraMax), 0)
    end
    for i = 1, e.buffs and #BUFFS or 0 do
        if n < w.auraMax then n = Add(w, unit, Ids(unit, BUFFS[i], w.auraMax - n), n) end
    end
    Row(w, n)
end
function Auras.Clear(w)
    Row(w, 0)
    if w.auras.held then
        w.auras.held.id = nil
        w.auras.held:Hide()
    end
end
local FAKE_ICONS = { "Spell_Shadow_ShadowWordPain", "Spell_Fire_Immolation", "Ability_Gouge", "Spell_Nature_CorrosiveBreath",
    "Spell_Shadow_CurseOfTounges", "Ability_Warrior_Sunder", "Spell_Frost_FrostBolt02", "Ability_Rogue_Rupture" }
function Auras.Fake(w)
    local n = math.min(3, w.auraMax or w.cfg.elements.auras.max)
    for i = 1, n do
        local f = Icon(w, i)
        f.icon:SetTexture("Interface\\Icons\\" .. FAKE_ICONS[i])
        f.count:SetText(i == 2 and "3" or "")
        if f.cd.SetCooldown then f.cd:SetCooldown(GetTime() - i, 8 + i * 4) end
        if f.time then
            if f.clock then pcall(f.clock.Disable, f.clock) end
            f.time:SetText(7 + i * 3)
        end
    end
    w.auras.shown = nil
    Row(w, n)
end

-- ---------------------------------------------------------------- quête

local Quest = { key = "quest" }
E.quest = Quest
local LINE = Enum and Enum.TooltipDataLineType or {}
local OBJECTIVE, PLAYER = LINE.QuestObjective or 8, LINE.QuestPlayer or 18

function Quest.Create(w)
    w.quest = CreateFrame("Frame", nil, w.top)
    w.quest:EnableMouse(false)
    -- point d'exclamation doré du jeu : grand, à côté de la barre, lisible de loin
    w.quest.icon = w.quest:CreateTexture(nil, "OVERLAY")
    w.quest.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    w.quest.icon:SetAllPoints()
    w.quest.text = NewText(w.quest)
    w.quest.text:SetPoint("TOP", w.quest, "BOTTOM", 0, 1)
    w.quest:Hide()
end
function Quest.Style(w, e, cfg)
    w.quest:ClearAllPoints()
    w.quest:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    w.quest:SetSize(e.size, e.size)
    Font(w.quest.text, cfg, math.max(8, floor(e.size * 0.55)))
    w.quest.text:SetTextColor(e.color[1], e.color[2], e.color[3])
    w.quest.text:SetShown(e.progress)
end

-- Premier objectif pas fini de l'infobulle du mob, le mien seulement ; nil si illisible
local function Progress(unit)
    local get = C_TooltipInfo and C_TooltipInfo.GetUnit
    if not get then return nil end
    local ok, data = pcall(get, unit)
    if not ok or IsSecret(data) or type(data) ~= "table" then return nil end
    local lines = data.lines
    if IsSecret(lines) or type(lines) ~= "table" then return nil end
    local me, mine = Ask(UnitName, "player"), true
    for i = 1, #lines do
        local line = lines[i]
        local kind, text = line.type, line.leftText
        if not IsSecret(kind) and not IsSecret(text) and type(text) == "string" then
            if kind == PLAYER then
                mine = text == me
            elseif kind == OBJECTIVE and mine then
                local have, need = text:match("(%d+)%s*/%s*(%d+)")
                if have and have ~= need then return have .. "/" .. need end
                local pct = text:match("(%d+)%s*%%")
                if pct and pct ~= "100" then return pct .. "%" end
            end
        end
    end
end

function Quest.Update(w, unit)
    local related = Ask(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, unit)
    if not related then w.quest:Hide() return end
    w.quest.text:SetText(w.cfg.elements.quest.progress and Progress(unit) or "")
    w.quest:Show()
end
function Quest.Clear(w) w.quest:Hide() end
function Quest.Fake(w, i)
    w.quest.text:SetText("3/8")
    w.quest:SetShown(i == 1 or i == 4)
end

-- ---------------------------------------------------------------- points de combo

-- 5 petites barres, la i-ème remplie entre i-1 et i : marche même si le nombre est secret.
-- En jeu, UN seul jeu de barres suit la cible ; l'aperçu a le sien.
local Combo = { key = "combo" }
E.combo = Combo
local MAX_COMBO = 5
local shared

function Combo.Create(w)
    if shared and not w.preview then w.combo = shared return end
    local f = CreateFrame("Frame", nil, w)
    f:EnableMouse(false)
    for i = 1, MAX_COMBO do
        f[i] = NewBar(f)
        f[i]:SetMinMaxValues(i - 1, i)
        f[i]:SetValue(0)
    end
    f:Hide()
    w.combo = f
    if not w.preview then shared = f end
end
function Combo.Style(w, e, cfg)
    local f = w.combo
    if f.gen == w.gen then return end             -- commun à toutes les plaques : habillé une fois par réglage
    f.gen = w.gen
    for i = 1, MAX_COMBO do
        Skin(f[i], cfg)
        f[i]:ClearAllPoints()
        f[i]:SetSize(e.size, e.size)
        f[i]:SetPoint("CENTER", f, "CENTER", (i - (MAX_COMBO + 1) / 2) * (e.size + e.gap), 0)
        f[i]:SetStatusBarColor(e.color[1], e.color[2], e.color[3])
    end
    f:SetSize(MAX_COMBO * e.size + (MAX_COMBO - 1) * e.gap, e.size)
    if w.preview then
        f:ClearAllPoints()
        f:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    end
end

-- Toujours relu pour la cible du moment : pas de compteur gardé, donc rien ne peut se désynchroniser
function Combo.Update(w)
    if not GetComboPoints or not w.combo then return end
    local f, e = w.combo, w.cfg.elements.combo
    local ok, points = pcall(GetComboPoints, "player", "target")
    if not ok or type(points) == "nil" or not IsSecret(points) and points <= 0 then f:Hide() return end
    if f.owner ~= w then
        f.owner = w
        f:SetParent(w)
        f:ClearAllPoints()
        f:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    end
    for i = 1, MAX_COMBO do f[i]:SetValue(points) end
    f:Show()
end
function Combo.Clear(w)
    local f = w.combo
    if f and (w.preview or f.owner == w) then
        f:Hide()
        f.owner = nil
    end
end
function Combo.Fake(w, i)
    for n = 1, MAX_COMBO do w.combo[n]:SetValue(3) end
    w.combo:SetShown(i == 1)                      -- l'exemple qui sert de cible
end

-- ---------------------------------------------------------------- aggro

-- Dessine une « lecture » (Threat.lua). La bande accepte un pourcentage secret : le jeu la remplit.
local Aggro = { key = "aggro" }
E.aggro = Aggro
local RAMP = 0.5                                  -- l'alerte se remplit sur le dernier demi-point avant le seuil

function Aggro.Create(w)
    local bar = NewBar(w)
    bar:SetMinMaxValues(0, 100)
    -- alerte au seuil pour un pourcentage SECRET : vide sous le seuil, pleine à partir du seuil, sans rien comparer
    local over = CreateFrame("StatusBar", nil, bar)
    over:EnableMouse(false)
    over:SetAllPoints(bar)
    over:SetStatusBarTexture(WHITE)
    over:Hide()
    bar.over = over
    bar:Hide()
    w.aggro = bar
end
function Aggro.Style(w, e, cfg)
    StyleBar(w.aggro, w, e, cfg)
    w.aggro.over:SetStatusBarTexture(ns.Styles:File(ns.Styles.TEXTURES, cfg.texture))
    w.aggro.over:SetMinMaxValues(cfg.aggro.warnAt - RAMP, cfg.aggro.warnAt)
end
function Aggro.Draw(w, r)
    local bar = w.aggro
    if not r.level then bar:Hide() return end
    local colors = w.cfg.aggro.colors
    local c = colors[r.level]
    bar:SetStatusBarColor(c[1], c[2], c[3])
    if r.hasValue then bar:SetValue(r.value) else bar:SetValue(100) end
    if r.overlay then
        local warn = colors.warn
        bar.over:SetStatusBarColor(warn[1], warn[2], warn[3])
        bar.over:SetValue(r.value)
        bar.over:Show()
    else
        bar.over:Hide()
    end
    bar:Show()
end
function Aggro.Clear(w) w.aggro:Hide() end

local AggroText = { key = "aggroText" }
E.aggroText = AggroText
function AggroText.Create(w) w.aggroText = NewText(w.top) end
function AggroText.Style(w, e, cfg)
    Font(w.aggroText, cfg, e.size)
    PlaceText(w.aggroText, w, e)
end
local function Word(r)
    if r.level == "loose" then return L["Pas sur le tank"] end
    if r.state == 2 or r.state == 3 then return L["AGGRO"] end
    if r.state == 1 then return L["Haute"] end
    if r.state == 0 then return L["Basse"] end
    return r.level == "other" and "" or "!"
end
function AggroText.Draw(w, r)
    local text = w.aggroText
    if not r.level then text:SetText("") return end
    local c = w.cfg.aggro.colors[r.level]
    text:SetTextColor(c[1], c[2], c[3])
    local lost = r.tank and r.level == "bad"
    if r.hasValue then
        if lost then text:SetFormattedText("%s %.0f%%", L["PERDU"], r.value)
        elseif r.valueKind == "second" then text:SetFormattedText(L["2e %.0f%%"], r.value)
        else text:SetFormattedText("%.0f%%", r.value) end
    else
        text:SetText(lost and L["PERDU"] or Word(r))
    end
end
function AggroText.Clear(w) w.aggroText:SetText("") end

-- ---------------------------------------------------------------- marque de raid

local Raid = { key = "raid" }
E.raid = Raid
function Raid.Create(w)
    w.raid = w.top:CreateTexture(nil, "OVERLAY")
    w.raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    w.raid:Hide()
end
function Raid.Style(w, e, cfg)
    w.raid:ClearAllPoints()
    w.raid:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    w.raid:SetSize(e.size, e.size)
    local inner, h = w.raidInner, cfg.elements.health
    if e.inner and not inner then
        inner = w.low:CreateTexture(nil, "OVERLAY", nil, 7)
        inner:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        inner:SetAlpha(0.4)
        inner:Hide()
        w.raidInner = inner
    end
    if inner then
        local inside = math.max(1, math.min(h.h, 20) - 2)
        inner:ClearAllPoints()
        inner:SetPoint("RIGHT", w.health, "RIGHT", -2, 0)
        inner:SetSize(inside, inside)
        if not e.inner then inner:Hide() end
    end
end
local function Unmark(w)
    w.raid:Hide()
    if w.raidInner then w.raidInner:Hide() end
end
local function Mark(w, index)
    if not w.raid.SetSpriteSheetCell or not pcall(w.raid.SetSpriteSheetCell, w.raid, index, 4, 4) then Unmark(w) return end
    w.raid:Show()
    if w.cfg.elements.raid.inner and pcall(w.raidInner.SetSpriteSheetCell, w.raidInner, index, 4, 4) then w.raidInner:Show() end
end
function Raid.Update(w, unit)
    if not GetRaidTargetIndex then return end
    local ok, index = pcall(GetRaidTargetIndex, unit)      -- toujours secret, ou nil sans marque
    if ok and type(index) ~= "nil" then Mark(w, index) else Unmark(w) end
end
function Raid.Clear(w) Unmark(w) end
function Raid.Fake(w, i) if i == 1 or i == 3 then Mark(w, 8) else Unmark(w) end end

-- ---------------------------------------------------------------- élite, rare, boss

-- Une petite image du jeu à gauche de la barre ; un rare élite en montre deux. La deuxième va vers la gauche.
local Rank = { key = "rank", events = { "UNIT_CLASSIFICATION_CHANGED" } }
E.rank = Rank
local STAR, SKULL = "Interface\\GLUES\\CharacterSelect\\Glues-AddOn-Icons", "Interface\\Scenarios\\ScenarioIcon-Boss"
local RANKS = { elite = { "elite" }, rare = { "rare" }, rareelite = { "elite", "rare" }, worldboss = { "boss" } }

function Rank.Create(w)
    local f = CreateFrame("Frame", nil, w.top)
    f:EnableMouse(false)
    f[1], f[2] = f:CreateTexture(nil, "OVERLAY"), f:CreateTexture(nil, "OVERLAY")
    f[2]:SetPoint("RIGHT", f[1], "LEFT", -1, 0)
    f:Hide()
    w.rank = f
end
function Rank.Style(w, e)
    local f = w.rank
    f:ClearAllPoints()
    f:SetPoint("CENTER", w, "CENTER", e.x, e.y)
    f:SetSize(e.size, e.size)
    f[1]:SetPoint("RIGHT", f)
    f[2]:SetSize(e.size, e.size)
end
local function DrawRank(w, rank)
    local f, list = w.rank, RANKS[rank or false]
    f:SetShown(list ~= nil)
    if not list then return end
    for i = 1, 2 do
        local tex, what = f[i], list[i]
        tex:SetShown(what ~= nil)
        if what == "boss" then
            local size = w.cfg.elements.rank.size * 5 / 6
            tex:SetTexture(SKULL)
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetDesaturated(false)
            tex:SetVertexColor(1, 1, 1)
            tex:SetSize(size, size)
        elseif what then
            tex:SetTexture(STAR)
            tex:SetTexCoord(0.75, 1, 0, 1)
            tex:SetDesaturated(what == "rare")
            if what == "rare" then tex:SetVertexColor(1, 1, 1) else tex:SetVertexColor(1, 0.8, 0) end
            tex:SetSize(w.cfg.elements.rank.size, w.cfg.elements.rank.size)
        end
    end
end
function Rank.Update(w, unit) DrawRank(w, Ask(UnitClassification, unit)) end
function Rank.Clear(w) w.rank:Hide() end
function Rank.Fake(w, i) DrawRank(w, FAKE_RANK[(i - 1) % 5 + 1]) end
