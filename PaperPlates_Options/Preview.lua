-- Paper Plates Options : les plaques montrées dans l'éditeur. Toujours une vraie plaque (ns.Plate) avec des valeurs d'exemple.
-- Les poignées (O.Handles) servent à l'aperçu de « Avancé » et au mode Modifier.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Plate, Styles = ns.Plate, ns.Styles

local min, abs = math.min, math.abs
local EXAMPLES = 5
local MOVE = 3                                   -- pixels avant qu'un clic devienne un glissement

local function FieldOf(key, name)
    for _, f in ipairs(Styles.SCHEMA.elements[key]) do
        if f.key == name then return f end
    end
end
O.FieldOf = FieldOf

-- Place et taille servent-elles en ce moment ? Un sort en voile ou en colonne est placé par la case.
local function Movable(key)
    local fx = FieldOf(key, "x")
    return fx ~= nil and O.Useful(fx, A.cfg.elements[key])
end

-- gauche, bas, droite, haut autour du centre de la plaque, à l'échelle 1 (la même mesure qu'en jeu : Plate.lua)
function O.Bounds(cfg) return Plate:Bounds(cfg, true) end

-- Copie sans ce qui n'arrive que parfois (combo, marque, quête), avec tous ses textes : un petit aperçu reste lisible
function O.Calm(cfg)
    local c = A.Copy(cfg)
    c.elements.raid.on, c.elements.combo.on, c.elements.quest.on = false, false, false
    c.compact = false
    return c
end

-- ---------------------------------------------------------------- une plaque dans un cadre

-- stage:Fit(cfg, isTarget, shrink) choisit l'agrandissement (shrink : seulement si la plaque dépasse) ; stage.w = la plaque
function O.Stage(parent, width, height, zoomMax, margin)
    local S = CreateFrame("Frame", nil, parent)
    S:SetSize(width, height)
    if S.SetClipsChildren then S:SetClipsChildren(true) end
    local bg = S:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.17, 0.19, 0.17, 1)
    local zoom = CreateFrame("Frame", nil, S)
    zoom:SetSize(1, 1)
    zoom:SetPoint("CENTER")
    local w = Plate:New(zoom, true)
    w:Show()
    S.w = w

    function S:Fit(cfg, isTarget, shrink)
        local scale = isTarget and cfg.scale * cfg.targetScale or cfg.scale
        local l, b, r, t = O.Bounds(cfg)
        local z = min(zoomMax, (width - 2 * (margin or 12)) / ((r - l) * scale), (height - 16) / ((t - b) * scale))
        if shrink and z >= zoom:GetScale() then return end
        zoom:SetScale(z)
        w:ClearAllPoints()
        w:SetPoint("CENTER", zoom, "CENTER", -(l + r) / 2, -(b + t) / 2)
    end
    -- mob = { name, color, group } : montrer ce mob-là, sans aucun signal d'aggro
    function S:Draw(cfg, i, isTarget, ctx, mob)
        w.fight = isTarget or nil                 -- « Comme cible » : la taille en combat
        w.isTarget = isTarget                     -- avant le reste : le nombre de débuffs en dépend
        Plate:Style(w, cfg)
        Plate:Fake(w, i, ctx, mob and mob.group, mob ~= nil)
        Plate:Highlight(w, isTarget, true)
        if not mob then return end
        if mob.name and w.on.name then w.name:SetText(mob.name) end
        if mob.outside then
            w.id.group, w.fakeMob = mob.group, mob.color
            Plate:Recolor(w)
        end
    end
    return S
end

-- ---------------------------------------------------------------- poignées

local function Empty(w, key)                     -- rien à voir en ce moment : pas de sort, pas de débuff...
    if key == "name" then return not w.name:IsShown() or w.cfg.elements.name.under and w.on.cast and w.cast:IsShown() end
    if key == "castName" then return not w.castName:IsShown() or not (w.on.cast and w.cast:IsShown()) end
    if key == "auras" then return (w.auras.shown or 0) == 0 end
    if key == "aggroText" then return not w.aggroLevel end
    if key == "combo" then return not w.combo:IsShown() or not w.preview and w.combo.owner ~= w end
    if key == "cast" or key == "power" or key == "quest" or key == "aggro" or key == "raid" then return not w[key]:IsShown() end
    return false
end

-- parent : à nous, jamais une plaque. onSelect(clé), onHover(clé ou nil, poignée), onMove() pendant le glissement.
-- ghosts : montrer aussi, en creux, les parties vides. Aucune position n'est lue : une plaque du jeu peut la cacher.
function O.Handles(parent, onSelect, onHover, onMove, ghosts)
    local H = { list = {} }
    local plate                                  -- la plaque tenue

    -- Échelle de la plaque ; secrète ou absente : celle qu'on lui a donnée nous-mêmes
    local function Scale(frame)
        local s = A.Ask(frame.GetEffectiveScale, frame)
        return type(s) == "number" and s > 0 and s or UIParent:GetEffectiveScale()
    end

    local function Release(h)
        if not h.drag then return end
        local moved = h.drag.moved
        h.drag = nil
        h:SetScript("OnUpdate", nil)
        if moved then A:SettingsChanged() end
    end
    function H:Release() for _, h in pairs(self.list) do Release(h) end end

    -- x, y du réglage sont dans l'échelle de la plaque : on divise le chemin de la souris par cette échelle
    local function Drag(h)
        local d, e = h.drag, A.cfg.elements[h.key]
        local mx, my = GetCursorPosition()
        mx, my = mx - d.mx, my - d.my
        if not d.moved and abs(mx) < MOVE and abs(my) < MOVE then return end
        d.moved = true
        local x, y = O.Snap(h.fx, d.x + mx / d.scale), O.Snap(h.fy, d.y + my / d.scale)
        if x == e.x and y == e.y then return end
        e.x, e.y = x, y
        onMove()
    end

    for i, key in ipairs(Styles.ORDER) do
        local h = CreateFrame("Button", nil, parent)
        h:SetFrameLevel(parent:GetFrameLevel() + 30 + i)      -- la vie (première) dessous, les petits dessus
        h.key, h.fx, h.fy = key, FieldOf(key, "x"), FieldOf(key, "y")
        h.ghost = h:CreateTexture(nil, "BACKGROUND")
        h.ghost:SetAllPoints()
        h.ghost:SetColorTexture(1, 0.82, 0, 0.14)
        local hover = h:CreateTexture(nil, "OVERLAY")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 0.82, 0, 0.22)
        hover:Hide()
        h.edge = Kit.Border(h, Kit.C.gold, 1, "OVERLAY")
        h:SetScript("OnEnter", function()
            hover:Show()
            onHover(key, h)
        end)
        h:SetScript("OnLeave", function()
            hover:Hide()
            onHover(nil)
        end)
        h:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" or not plate then return end
            onSelect(key)
            if not Movable(key) then return end
            local e, mx, my = A.cfg.elements[key], GetCursorPosition()
            h.drag = { mx = mx, my = my, x = e.x, y = e.y, scale = Scale(plate) }
            h:SetScript("OnUpdate", Drag)
        end)
        h:SetScript("OnMouseUp", Release)
        h:SetScript("OnHide", function()
            hover:Hide()
            Release(h)
        end)
        h:Hide()
        H.list[key] = h
    end

    -- Accroche chaque poignée à sa partie. selected : clé entourée
    function H:Place(w, selected)
        plate = w
        local ratio = Scale(w) / Scale(parent)
        for key, h in pairs(self.list) do
            local region, e = Plate:Region(w, key), w.cfg.elements[key]
            h:ClearAllPoints()
            if region then
                if Plate.LETTERS[key] then             -- un texte peut être vide, ou bien plus étroit que sa place
                    local tw, th = Plate.TextSize(key, e, w.cfg)
                    h:SetPoint(e.point, region, e.point, 0, 0)
                    h:SetSize(tw * ratio + 4, th * ratio)
                elseif key == "combo" then       -- en jeu, les points de combo sont partagés : rangés sur une autre plaque
                    h:SetPoint("CENTER", w, "CENTER", e.x * ratio, e.y * ratio)
                    h:SetSize((5 * e.size + 4 * e.gap) * ratio + 4, e.size * ratio + 4)
                elseif key == "cast" and e.place == "veil" then      -- le voile couvre la vie : on lui laisse le haut
                    h:SetPoint("TOPLEFT", region, "TOPLEFT")
                    h:SetPoint("TOPRIGHT", region, "TOPRIGHT")
                    h:SetHeight(w.cfg.elements.health.h * ratio * 0.25)
                else
                    h:SetPoint("TOPLEFT", region, "TOPLEFT", -2, 2)
                    h:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 2, -2)
                end
                local empty = ghosts and Empty(w, key)
                h.ghost:SetShown(empty)
                h.edge:SetShown(key == selected or empty)
                h.edge:SetAlpha(key == selected and 1 or 0.35)
            end
            h:SetShown(region ~= nil)
        end
    end
    function H:Hide()
        for _, h in pairs(self.list) do h:Hide() end
        plate = nil
    end
    return H
end

-- ---------------------------------------------------------------- aperçu de « Avancé »

-- onSelect(clé) : élément cliqué ; absent : on regarde seulement
function O.NewPreview(parent, width, height, onSelect)
    local P = O.Stage(parent, width, height, 1.7, 130)
    local w = P.w
    local example, target, selected = 1, true, nil
    local fitted, fittedStyle, fittedTarget      -- agrandissement gardé tant que le profil et le style sont les mêmes : il ne bouge
    local handles                                -- pas pendant un glissement

    function P:Redraw()
        local cfg = A.cfg
        if fitted ~= cfg or fittedStyle ~= cfg.style or fittedTarget ~= target then
            fitted, fittedStyle, fittedTarget = cfg, cfg.style, target
            self:Fit(cfg, true)
        end
        self:Draw(cfg, example, target)
        if handles then handles:Place(w, selected) end
    end
    P:SetScript("OnShow", function() fitted = nil end)
    function P:Select(key)
        selected = key
        self.name:SetText(L[Styles.LABELS[key]])
        if key == "name" and example < 3 and A.cfg.elements.name.under then      -- un sort cache le nom : un exemple sans sort
            example = 3
            self.label()
            self:Redraw()
        end
        handles:Place(w, selected)
    end

    local top = CreateFrame("Frame", nil, P)
    top:SetAllPoints()
    top:SetFrameLevel(P:GetFrameLevel() + 50)
    local nextOne = Kit.Button(top, "", 104, 20)
    nextOne:SetPoint("TOPLEFT", 8, -8)
    local function label() nextOne:SetLabel(L["Exemple %d / %d"]:format(example, EXAMPLES)) end
    nextOne:SetScript("OnClick", function()
        example = example % EXAMPLES + 1
        label()
        P:Redraw()
    end)
    P.label = label
    label()
    local asTarget = Kit.Check(top, L["Comme cible"])
    asTarget:SetPoint("TOPLEFT", 9, -36)
    asTarget:SetChecked(target)
    asTarget:SetScript("OnClick", function(self)
        target = self:GetChecked() and true or false
        P:Redraw()
    end)
    if not onSelect then return P end

    P.name = Kit.Title(top, 12)
    P.name:SetPoint("TOPRIGHT", -8, -10)
    P.name:SetWidth(118)
    P.name:SetJustifyH("RIGHT")
    local help = Kit.Para(top, 11, 118)
    help:SetPoint("TOPRIGHT", -8, -28)
    help:SetHeight(44)
    help:SetJustifyH("RIGHT")
    help:SetText(L["Clique une partie pour la choisir, glisse-la pour la déplacer."])
    handles = O.Handles(P, onSelect, function(key)
        key = key or selected
        P.name:SetText(key and L[Styles.LABELS[key]] or "")
    end, function() P:Redraw() end)
    return P
end
