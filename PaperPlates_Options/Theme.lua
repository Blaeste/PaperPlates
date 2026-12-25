-- Paper Plates Options : habillage (O.Kit). Version réduite du thème de RateMe (même auteur) : surfaces du jeu lui-même
-- (pierre, cadre de métal, panneaux en creux, boutons, onglets, cases). Image absente du client : repli sombre, jamais d'erreur.
local _, O = ...

local Kit = {}
O.Kit = Kit

local max, min, ceil = math.max, math.min, math.ceil

Kit.FONT = "Fonts\\ARIALN.TTF"
Kit.WHITE = "Interface\\Buttons\\WHITE8X8"
Kit.ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"

local C = {
    well = { 0.043, 0.039, 0.035 }, edge = { 0, 0, 0 }, line = { 0.30, 0.30, 0.30 }, wood = { 0.35, 0.22, 0.10 },
    gold = { 1, 0.82, 0 }, ink = { 1, 1, 1 }, mut = { 0.66, 0.62, 0.58 }, off = { 0.42, 0.40, 0.36 }, warn = { 1, 0.55, 0.25 },
}
Kit.C = C

local function fill(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end

-- lueur au survol ; à appeler APRÈS les SetScript("OnEnter"/"OnLeave") du bouton
local function Glow(b, tex, peak)
    tex:SetAlpha(0)
    b:HookScript("OnEnter", function() if b:IsEnabled() then tex:SetAlpha(peak or 1) end end)
    local function off() tex:SetAlpha(0) end
    b:HookScript("OnLeave", off)
    b:HookScript("OnHide", off)
    b:HookScript("OnDisable", off)
end

-- ---------------------------------------------------------------- textes

function Kit.Text(parent, size, c, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(Kit.FONT, size or 12, "")
    c = c or C.ink
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- paragraphe : largeur fixe, plusieurs lignes
function Kit.Para(parent, size, width, c)
    local fs = Kit.Text(parent, size, c or C.mut)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
    fs:SetJustifyV("TOP")
    return fs
end

-- titre : police des titres du jeu (celle de la langue du client), or
function Kit.Title(parent, size)
    local fs = Kit.Text(parent, size, C.gold)
    fs:SetFont(GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont() or "Fonts\\FRIZQT__.TTF", size or 12, "")
    return fs
end

-- largeur du texte ENTIER : GetStringWidth mesure le texte déjà coupé par sa zone
local function TextWidth(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0
end

-- ---------------------------------------------------------------- morceaux d'images

-- pose le morceau (x1..x2, y1..y2 en fractions de l'atlas) sur tex ; false si l'atlas n'existe pas
local function crop(tex, name, x1, x2, y1, y2)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
    local file = info and (info.file or info.filename)
    if not (file and info.leftTexCoord and info.rightTexCoord and info.topTexCoord and info.bottomTexCoord) then return false end
    local l, t = info.leftTexCoord, info.topTexCoord
    local w, h = info.rightTexCoord - l, info.bottomTexCoord - t
    tex:SetTexture(file)
    tex:SetTexCoord(l + w * (x1 or 0), l + w * (x2 or 1), t + h * (y1 or 0), t + h * (y2 or 1))
    return true
end

-- groupe de textures manipulées ensemble
local Group = {}
Group.__index = Group
function Group:SetAlpha(a) for i = 1, #self do self[i]:SetAlpha(a) end end
function Group:SetShown(v) for i = 1, #self do self[i]:SetShown(v) end end
function Group:Show() self:SetShown(true) end
function Group:Hide() self:SetShown(false) end
function Group:SetVertexColor(...) for i = 1, #self do self[i]:SetVertexColor(...) end end
function Group:SetDesaturated(v) for i = 1, #self do if self[i].SetDesaturated then self[i]:SetDesaturated(v) end end end
function Group:SetBlendMode(m) for i = 1, #self do self[i]:SetBlendMode(m) end end

-- atlas en 9 morceaux : les coins gardent leur taille, bords et centre s'étirent.
-- s = { atlas, x = { gauche, droite }, y = { haut, bas } (zone utile), m, my = marges (fractions), d = marge à l'écran (px) }
local function Nine(frame, s, layer, sub)
    local g = setmetatable({}, Group)
    local x1, x2 = s.x and s.x[1] or 0, s.x and s.x[2] or 1
    local y1, y2 = s.y and s.y[1] or 0, s.y and s.y[2] or 1
    local m, my, d = s.m, s.my or s.m, s.d
    local X, Y = { x1, x1 + m, x2 - m, x2 }, { y1, y1 + my, y2 - my, y2 }
    local function at(c, r)                          -- coin (c, r) de la grille : ancre et décalage
        return (r <= 2 and "TOP" or "BOTTOM") .. (c <= 2 and "LEFT" or "RIGHT"),
            c == 2 and d or c == 3 and -d or 0, r == 2 and -d or r == 3 and d or 0
    end
    for row = 1, 3 do
        for col = 1, 3 do
            local t = frame:CreateTexture(nil, layer, nil, sub or 0)
            g[#g + 1] = t
            if not crop(t, s.atlas, X[col], X[col + 1], Y[row], Y[row + 1]) then
                g:Hide()
                return nil
            end
            local p, px, py = at(col, row)
            t:SetPoint("TOPLEFT", frame, p, px, py)
            p, px, py = at(col + 1, row + 1)
            t:SetPoint("BOTTOMRIGHT", frame, p, px, py)
        end
    end
    return g
end

-- atlas en 3 morceaux (gauche, milieu étiré, droite) ; parts = { { atlas, x1, x2, largeur }, { atlas, x1, x2 }, { ... } }
-- y1 > y2 : image retournée ; inset : place laissée vide en haut du cadre
local function Three(frame, parts, layer, o, y1, y2, inset)
    local g = setmetatable({}, Group)
    o, inset = o or 0, inset or 0
    for i = 1, 3 do
        g[i] = frame:CreateTexture(nil, layer)
        if not crop(g[i], parts[i][1], parts[i][2], parts[i][3], y1, y2) then
            g:Hide()
            return nil
        end
    end
    g[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o - inset)
    g[1]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -o, -o)
    g[1]:SetWidth(parts[1][4])
    g[3]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", o, o - inset)
    g[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    g[3]:SetWidth(parts[3][4])
    g[2]:SetPoint("TOPLEFT", g[1], "TOPRIGHT")
    g[2]:SetPoint("BOTTOMRIGHT", g[3], "BOTTOMLEFT")
    return g
end

-- cadre plein de t pixels autour d'une région
function Kit.Border(frame, c, t, layer)
    t = t or 1
    local e = setmetatable({}, Group)
    for i = 1, 4 do
        e[i] = frame:CreateTexture(nil, layer or "BORDER")
        fill(e[i], c or C.edge)
    end
    e[1]:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", -t, 0)
    e[1]:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", t, 0)
    e[1]:SetHeight(t)
    e[2]:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -t, 0)
    e[2]:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", t, 0)
    e[2]:SetHeight(t)
    e[3]:SetPoint("TOPRIGHT", frame, "TOPLEFT")
    e[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT")
    e[3]:SetWidth(t)
    e[4]:SetPoint("TOPLEFT", frame, "TOPRIGHT")
    e[4]:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT")
    e[4]:SetWidth(t)
    return e
end

-- ---------------------------------------------------------------- surfaces

-- panneau intérieur des listes du jeu : fond sombre, bord gris
function Kit.Panel(frame)
    local base = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    base:SetAllPoints()
    fill(base, C.well)
    Nine(frame, { atlas = "auctionhouse-background-index", m = 0.06, my = 0.08, d = 20 }, "BACKGROUND", -7)
    Kit.Border(frame, C.line)
    return frame
end

-- cadre de métal des fenêtres du jeu ; on ne garde que la partie utile de chaque coin (95 px à l'origine)
local S, BOT, SIDE, LOW, HIGH = 95, 100, 44, 44, 52
local function MetalFrame(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    local ok = true
    local function piece(atlas, x1, x2, y1, y2)
        local t = f:CreateTexture(nil, "BORDER", nil, 1)
        ok = crop(t, atlas, x1, x2, y1, y2) and ok
        return t
    end
    local function corner(atlas, p, x, y, h, x1, x2, y1, y2)
        local t = piece(atlas, x1, x2, y1, y2)
        t:SetSize(SIDE, h)
        t:SetPoint(p, f, p, x, y)
        return t
    end
    local cut = SIDE / S
    local tl = corner("UI-Frame-Metal-CornerTopLeft", "TOPLEFT", -13, 16, HIGH, 0, cut, 0, HIGH / S)
    local tr = corner("UI-Frame-Metal-CornerTopRight", "TOPRIGHT", 4, 16, HIGH, 1 - cut, 1, 0, HIGH / S)
    local bl = corner("UI-Frame-Metal-CornerBottomLeft", "BOTTOMLEFT", -13, -3, LOW, 0, cut, 1 - LOW / BOT, 1)
    local br = corner("UI-Frame-Metal-CornerBottomRight", "BOTTOMRIGHT", 4, -3, LOW, 1 - cut, 1, 1 - LOW / BOT, 1)
    local l = piece("!UI-Frame-Metal-EdgeLeft", 0, cut)
    l:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    l:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    local r = piece("!UI-Frame-Metal-EdgeRight", 1 - cut, 1)
    r:SetPoint("TOPLEFT", tr, "BOTTOMLEFT")
    r:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    local b = piece("_UI-Frame-Metal-EdgeBottom", 0, 1, 1 - LOW / BOT, 1)
    b:SetPoint("TOPLEFT", bl, "TOPRIGHT")
    b:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    -- bandeau du haut : répété, pas étiré (son bois a du grain)
    local width, used = parent:GetWidth() + 17 - 2 * SIDE, 0
    while used < width do
        local part = min(128, width - used)
        local t = piece("_UI-Frame-Metal-EdgeTop", 0, part / 128, 0, HIGH / S)
        t:SetPoint("TOPLEFT", tl, "TOPRIGHT", used, 0)
        t:SetSize(part, HIGH)
        used = used + part
    end
    if not ok then Kit.Border(f, C.wood, 3) end
    return f
end

local function Close(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    local up = b:CreateTexture(nil, "ARTWORK")
    up:SetAllPoints()
    if crop(up, "128-RedButton-Exit") then
        local hl = b:CreateTexture(nil, "OVERLAY")
        hl:SetAllPoints()
        crop(hl, "128-RedButton-Exit")
        hl:SetBlendMode("ADD")
        Glow(b, hl, 0.35)
    else
        local fs = Kit.Text(b, 14, C.gold)
        fs:SetPoint("CENTER")
        fs:SetText("x")
    end
    return b
end

-- Fenêtre complète : pierre, métal, titre doré, croix, déplaçable, dans l'écran, fermée par Échap. Cachée à la création.
function Kit.Window(name, width, height, text, strata)
    local f = CreateFrame("Frame", name, UIParent)
    f:Hide()
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata(strata or "HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
    end)
    local rock = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    rock:SetPoint("TOPLEFT", 2, 0)
    rock:SetPoint("BOTTOMRIGHT", -2, 5)
    rock:SetTexture(Kit.ROCK)
    rock:SetVertexColor(0.62, 0.62, 0.62, 1)
    rock:SetTexCoord(0, min(1, width / 1024), 0, min(1, height / 1024))
    local metal = MetalFrame(f)
    metal:SetFrameLevel(f:GetFrameLevel() + 10)
    f.title = Kit.Title(metal, 12)
    f.title:SetPoint("TOPLEFT", 9, -5)
    f.title:SetText(text)
    local x = Close(metal)
    x:SetPoint("TOPRIGHT", 1, 0)
    x:SetScript("OnClick", function() f:Hide() end)
    if UISpecialFrames then table.insert(UISpecialFrames, name) end
    return f
end

-- filet horizontal
function Kit.Rule(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    t:SetColorTexture(0.45, 0.33, 0.18, 0.7)
    return t
end

-- ---------------------------------------------------------------- boutons

local DARK = { atlas = "common-dropdown-c-button", x = { 0.17, 0.83 }, y = { 0.17, 0.83 }, m = 0.17, d = 6 }
local function redParts(w, state)
    return {
        { "128-RedButton-Left" .. state, 0, 0.96, w },
        { "_128-RedButton-Center" .. state, 0, 1 },
        { "128-RedButton-Right" .. state, 1 - 110 / 292, 1, w },
    }
end

-- bouton du jeu : rouge (red) ou sombre ; b:SetLabel(texte) ; largeur absente : ajustée au texte
function Kit.Button(parent, text, width, height, red)
    local b = CreateFrame("Button", nil, parent)
    height = height or 20
    b:SetSize(width or 40, height)
    local up, hl
    if red then
        local w = (height + 2) * 110 / 128
        up = Three(b, redParts(w, ""), "BACKGROUND", 1)
        hl = up and Three(b, redParts(w, ""), "BORDER", 1)
    else
        up = Nine(b, DARK, "BACKGROUND")
        hl = up and Nine(b, DARK, "BORDER")
    end
    if up then
        hl:SetBlendMode("ADD")
    else
        local back = b:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        fill(back, red and { 0.30, 0.03, 0.02 } or { 0.10, 0.09, 0.08 })
        Kit.Border(b, C.wood)
        hl = b:CreateTexture(nil, "BORDER")
        hl:SetAllPoints()
        fill(hl, C.ink, 0.12)
    end
    local fs = Kit.Text(b, 12, C.gold)
    -- éteint : texte gris
    b:SetScript("OnDisable", function() fs:SetTextColor(C.off[1], C.off[2], C.off[3]) end)
    b:SetScript("OnEnable", function() fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end)
    Glow(b, hl, 0.5)
    fs:SetPoint("LEFT", 5, 0)
    fs:SetPoint("RIGHT", -5, 0)
    fs:SetJustifyH("CENTER")
    b.label = fs
    function b:SetLabel(t) fs:SetText(t) end
    fs:SetText(text or "")
    if not width then b:SetWidth(ceil(TextWidth(fs)) + 22) end
    b:HookScript("OnMouseDown", function() if b:IsEnabled() then fs:SetPoint("LEFT", 6, -1) end end)
    local function release() fs:SetPoint("LEFT", 5, 0) end
    b:HookScript("OnMouseUp", release)
    b:HookScript("OnHide", release)
    -- choisi : fond doré, texte blanc
    function b:SetActive(on)
        if not b.sel then
            b.sel = b:CreateTexture(nil, "BORDER", nil, 1)
            b.sel:SetPoint("TOPLEFT", 1, -1)
            b.sel:SetPoint("BOTTOMRIGHT", -1, 1)
            fill(b.sel, C.gold, 0.28)
        end
        b.sel:SetShown(on)
        local c = on and C.ink or C.gold
        fs:SetTextColor(c[1], c[2], c[3])
    end
    return b
end

-- flèche vers le bas : ce bouton ouvre un menu
function Kit.Arrow(b)
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    t:SetSize(14, 14)
    t:SetPoint("RIGHT", -5, 0)
    t:SetRotation(-math.pi / 2)                  -- l'image du jeu pointe à droite
    t:SetVertexColor(1, 0.82, 0, 1)
end

-- case à cocher du jeu ; le libellé est cliquable
function Kit.Check(parent, label)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(17, 17)
    local back = c:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    if not crop(back, "checkbox-minimal") then
        fill(back, C.well)
        Kit.Border(c, C.wood)
    end
    c:SetCheckedTexture(Kit.WHITE)
    local ck = c:GetCheckedTexture()
    if ck then
        ck:ClearAllPoints()
        if crop(ck, "checkmark-minimal") then
            ck:SetAllPoints()
        else
            ck:SetPoint("TOPLEFT", 4, -4)
            ck:SetPoint("BOTTOMRIGHT", -4, 4)
            ck:SetVertexColor(1, 0.82, 0, 1)
        end
    end
    if label then
        local fs = Kit.Text(c, 12)
        fs:SetPoint("LEFT", c, "RIGHT", 6, 0)
        fs:SetText(label)
        c:SetHitRectInsets(0, -ceil(TextWidth(fs)) - 8, -2, -2)
    end
    local hl = c:CreateTexture(nil, "OVERLAY")
    hl:SetAllPoints()
    fill(hl, C.gold)
    Glow(c, hl, 0.25)
    return c
end

-- onglet du jeu ; b:SetSelected(oui). 8 px transparents en haut (ombre de l'atlas)
local SHADOW, TAB_ON, TAB_OFF = 8, 33, 28
function Kit.Tab(parent, text)
    local b = CreateFrame("Button", nil, parent)
    local fs = Kit.Title(b, 11)
    fs:SetText(text)
    b:SetSize(max(90, ceil(TextWidth(fs)) + 48), TAB_ON)
    b:SetHitRectInsets(4, 8, SHADOW, 0)
    local function parts(a)
        return { { "uiframe-" .. a .. "-left", 0, 1, 35 }, { "_uiframe-" .. a .. "-center", 0, 1 }, { "uiframe-" .. a .. "-right", 0, 1, 37 } }
    end
    local base = Three(b, parts("tab"), "BACKGROUND", 0, 1, 1 - TAB_OFF / 36, TAB_ON - TAB_OFF)
    local sel = base and Three(b, parts("activetab"), "BACKGROUND", 0, 1, 1 - TAB_ON / 42)
    if not sel then
        if base then base:Hide() end
        base = b:CreateTexture(nil, "BACKGROUND")
        base:SetPoint("TOPLEFT", 4, -SHADOW)
        base:SetPoint("BOTTOMRIGHT", -8, 0)
        fill(base, C.well)
        sel = b:CreateTexture(nil, "BACKGROUND")
        sel:SetPoint("TOPLEFT", 4, -SHADOW)
        sel:SetPoint("BOTTOMRIGHT", -8, 0)
        fill(sel, C.wood)
    end
    function b:SetSelected(on)
        sel:SetShown(on)
        base:SetShown(not on)
        fs:SetPoint("CENTER", b, "BOTTOM", -2, ((on and TAB_ON or TAB_OFF) - SHADOW) / 2 - 1)
        local c = on and C.ink or C.gold
        fs:SetTextColor(c[1], c[2], c[3])
    end
    b:SetSelected(false)
    return b
end

-- ---------------------------------------------------------------- saisie

function Kit.Edit(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height or 20)
    box:SetAutoFocus(false)
    box:EnableMouse(true)
    box:SetFont(Kit.FONT, 12, "")
    box:SetTextColor(1, 1, 1)
    box:SetTextInsets(6, 6, 0, 0)
    local a = "auctionhouse-ui-inputfield-"
    if not Three(box, { { a .. "left", 0, 1, 6 }, { a .. "middle", 0, 1 }, { a .. "right", 0, 1, 6 } }, "BACKGROUND", 0, 0, 0.88) then
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        fill(bg, C.well)
        Kit.Border(box, C.wood)
    end
    box:SetScript("OnEscapePressed", box.ClearFocus)
    return box
end

-- curseur horizontal
function Kit.Slider(parent, width, lo, hi, step)
    local s = CreateFrame("Slider", nil, parent)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, 16)
    s:EnableMouse(true)
    local a = "Minimal_SliderBar_"
    if not Three(s, { { a .. "Left", 0, 1, 11 }, { "_" .. a .. "Middle", 0, 1 }, { a .. "Right", 0, 1, 11 } }, "BACKGROUND") then
        local rail = s:CreateTexture(nil, "BACKGROUND")
        rail:SetPoint("LEFT")
        rail:SetPoint("RIGHT")
        rail:SetHeight(4)
        fill(rail, C.line)
    end
    s:SetThumbTexture(Kit.WHITE)
    local thumb = s:GetThumbTexture()
    if thumb then
        if crop(thumb, a .. "Button") then
            thumb:SetSize(18, 17)
        else
            thumb:SetSize(8, 16)
            thumb:SetVertexColor(1, 0.82, 0, 1)
        end
    end
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    return s
end

-- barre de défilement ; sb:SetRange(max)
function Kit.ScrollBar(parent)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetOrientation("VERTICAL")
    sb:EnableMouse(true)
    sb:SetWidth(8)
    local rail = sb:CreateTexture(nil, "BACKGROUND")
    rail:SetAllPoints()
    rail:SetColorTexture(1, 1, 1, 0.08)
    sb:SetThumbTexture(Kit.WHITE)
    local thumb = sb:GetThumbTexture()
    if thumb then
        thumb:SetSize(8, 34)
        thumb:SetVertexColor(0.45, 0.42, 0.38, 1)
    end
    function sb:SetRange(top)
        sb:SetMinMaxValues(0, top)
        sb:SetShown(top > 0)
    end
    sb:SetMinMaxValues(0, 0)
    sb:SetValue(0)
    return sb
end

-- pastille de couleur cliquable ; b:SetColor(r, g, b)
function Kit.Swatch(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 34, height or 16)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    t:SetTexture(Kit.WHITE)
    Kit.Border(b, C.edge, 2, "BACKGROUND")
    Kit.Border(b, C.wood, 1)
    local hl = b:CreateTexture(nil, "OVERLAY")
    hl:SetAllPoints()
    fill(hl, C.ink)
    Glow(b, hl, 0.3)
    function b:SetColor(r, g, bl) t:SetVertexColor(r, g, bl, 1) end
    return b
end

-- ligne de liste : bande alternée, lueur au survol, choisie dorée ; row:SetLights(rang, choisie)
function Kit.Row(row)
    local band, sel, hl = row:CreateTexture(nil, "BACKGROUND"), row:CreateTexture(nil, "BACKGROUND", nil, 1), row:CreateTexture(nil, "BORDER")
    band:SetAllPoints()
    fill(band, C.ink, 0.04)
    sel:SetAllPoints()
    fill(sel, C.gold, 0.22)
    hl:SetAllPoints()
    fill(hl, C.ink, 0.08)
    Glow(row, hl)
    function row:SetLights(i, selected)
        band:SetShown(i % 2 == 1)
        sel:SetShown(selected and true or false)
    end
    return row
end
