-- Paper Plates Options : la fenêtre, ses quatre onglets, et « Avancé » (éléments, général ; les profils sont dans Pages.lua).
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Styles = ns.Styles
local SCHEMA = Styles.SCHEMA

local W, PAGE_W, PAGE_H, PAD = 760, 736, 490, 16
local TOP, BOTTOM, ALERT = 58, 12, 26            -- place des onglets, marge du bas, bandeau « l'addon ne montre rien »
O.PAGE_W, O.PAGE_H, O.PAD = PAGE_W, PAGE_H, PAD
O.INNER = PAGE_W - 2 * PAD

-- Chaque page : fonction(cadre) qui la construit et lui donne page:Refresh(). Construite au premier affichage.
local BUILD, SUB = {}, {}
O.BUILD, O.SUB = BUILD, SUB
local TABS = { { "style", "Style" }, { "zone", "Zone" }, { "aggro", "Aggro" }, { "advanced", "Avancé" } }

-- Plusieurs pages dans le même cadre, une seule visible
function O.Pages(parent, build)
    local P, pages = {}, {}
    function P:Show(key)
        if not pages[key] then
            local page = CreateFrame("Frame", nil, parent)
            page:Hide()                          -- pour que son OnShow parte quand elle est prête
            page:SetAllPoints()
            build[key](page)
            pages[key] = page
        end
        self.current = key
        for k, page in pairs(pages) do
            if k ~= key then page:Hide() end
        end
        pages[key]:Refresh()
        pages[key]:Show()
    end
    function P:Page() return pages[self.current] end
    return P
end

local window, tabs, pages, alert

-- Redessine seulement l'aperçu : appelé à chaque pas d'un curseur
function O.Redraw()
    local page = window and window:IsShown() and pages:Page()
    if page and page.Redraw then page:Redraw() end
    if O.RedrawEdit then O.RedrawEdit() end
end

-- ---------------------------------------------------------------- Avancé

local SUBTABS = { { "elements", "Éléments" }, { "effects", "Effets" }, { "global", "Général" }, { "profiles", "Profils" } }
local element = Styles.ORDER[1]                  -- élément choisi
local parts                                      -- les trois pages de « Avancé »
local wanted = "elements"

function BUILD.advanced(page)
    local area = CreateFrame("Frame", nil, page)
    area:SetPoint("TOPLEFT", 0, -46)
    area:SetPoint("BOTTOMRIGHT")
    parts = O.Pages(area, SUB)
    local buttons = {}
    for i, t in ipairs(SUBTABS) do
        local b = Kit.Button(page, L[t[2]], 110, 22)
        b:SetPoint("TOPLEFT", PAD + (i - 1) * 116, -12)
        b:SetScript("OnClick", function()
            O.HidePopups()
            wanted = t[1]
            page:Refresh()
        end)
        buttons[t[1]] = b
    end
    -- pour tout le compte, pas pour le profil : à part des réglages de la plaque
    local map = Kit.Check(page, L["Bouton de la minimap"])
    map:SetPoint("TOPLEFT", PAD + #SUBTABS * 116 + 16, -15)
    map:SetScript("OnClick", function(self) ns.Minimap:Set(self:GetChecked()) end)
    function page:Refresh()
        map:SetChecked(A.db.minimap)
        for key, b in pairs(buttons) do b:SetActive(key == wanted) end
        parts:Show(wanted)
    end
    function page:Redraw()
        local sub = parts:Page()
        if sub.Redraw then sub:Redraw() end
    end
end

local LIST_W, LIST_ROW, STAGE = 162, 30, 178

function SUB.elements(page)
    local side = CreateFrame("Frame", nil, page)
    side:SetPoint("TOPLEFT", PAD, 0)
    side:SetSize(LIST_W, #Styles.ORDER * LIST_ROW)
    Kit.Panel(side)
    local preview
    local function select(key)
        element = key
        preview:Select(key)
        page:Refresh()
    end
    local rows = {}
    for i, key in ipairs(Styles.ORDER) do
        local row = Kit.Row(CreateFrame("Button", nil, side))
        row:SetSize(LIST_W, LIST_ROW)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * LIST_ROW)
        row:SetScript("OnClick", function() select(key) end)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 32, 0)
        row.text:SetWidth(LIST_W - 38)
        row.text:SetText(L[Styles.LABELS[key]])
        row.check = Kit.Check(row)
        row.check:SetPoint("LEFT", 8, 0)
        if O.FieldOf(key, "on") then
            row.check:SetScript("OnClick", function(self)
                A.cfg.elements[key].on = self:GetChecked() and true or false
                O.Changed()
            end)
        else                                     -- la vie porte le reste : toujours là
            row.check:Disable()
            row.check:SetAlpha(0.45)
        end
        rows[key] = row
    end

    local x = PAD + LIST_W + 16
    local width = PAGE_W - x - PAD
    preview = O.NewPreview(page, width, STAGE, select)
    preview:SetPoint("TOPLEFT", x, 0)
    -- au-dessus des poignées : une partie qui dépasse ne prend pas les clics des réglages
    local body = CreateFrame("Frame", nil, page)
    body:SetPoint("TOPLEFT", x, -STAGE - 12)
    body:SetPoint("BOTTOMRIGHT", -PAD, 12)
    body:SetFrameLevel(page:GetFrameLevel() + 80)
    local title = Kit.Title(body, 14)
    title:SetPoint("TOPLEFT")
    local rule = Kit.Rule(body)
    rule:SetPoint("TOPLEFT", 0, -20)
    rule:SetPoint("TOPRIGHT", 0, -20)
    local forms = {}

    function page:Redraw() preview:Redraw() end
    function page:Refresh()
        preview:Redraw()
        preview:Select(element)
        for i, key in ipairs(Styles.ORDER) do
            local on, row = A.cfg.elements[key].on, rows[key]
            row:SetLights(i, key == element)
            row.check:SetChecked(on)
            local c = on and Kit.C.ink or Kit.C.off
            row.text:SetTextColor(c[1], c[2], c[3])
        end
        title:SetText(L[Styles.LABELS[element]])
        if not forms[element] then
            local key = element
            forms[key] = O.Form(body, SCHEMA.elements[key], function() return A.cfg.elements[key] end, width, 2)
            forms[key]:SetPoint("TOPLEFT", 0, -28)
        end
        for key, form in pairs(forms) do form:SetShown(key == element) end
        forms[element]:Refresh()
    end
end

-- Les réglages généraux, plus la portée des plaques : celle-là appartient au jeu, elle n'est pas dans le profil.
-- Mesuré en jeu le 26/12/2026 : Forever accepte d'écrire 60, mais ne montre pas plus de plaques qu'à 41.
local RANGE = { key = "distance", label = "Portée des plaques (jeu)", kind = "number", min = 20, max = 41, step = 1 }
local General = setmetatable({}, {
    __index = function(_, key)
        if key == RANGE.key then return math.min(ns.Blizzard:Distance() or RANGE.min, RANGE.max) end
        return A.cfg[key]
    end,
    __newindex = function(_, key, value)
        if key == RANGE.key then ns.Blizzard:SetDistance(value) else A.cfg[key] = value end
    end,
})
local function GeneralFields()
    local fields = {}
    for i, field in ipairs(SCHEMA.global) do fields[i] = field end
    if ns.Blizzard:Distance() then fields[#fields + 1] = RANGE end
    return fields
end

function SUB.global(page)
    local preview = O.NewPreview(page, O.INNER, STAGE)
    preview:SetPoint("TOPLEFT", PAD, 0)
    local form = O.Form(page, GeneralFields(), function() return General end, O.INNER, 2)
    form:SetPoint("TOPLEFT", PAD, -STAGE - 14)
    local rule = Kit.Rule(page)
    rule:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -8)
    rule:SetPoint("TOPRIGHT", form, "BOTTOMRIGHT", 0, -8)
    local colors = O.Form(page, SCHEMA.colors, function() return A.cfg.colors end, O.INNER, 3)
    colors:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -16)
    function page:Redraw() preview:Redraw() end
    function page:Refresh()
        preview:Redraw()
        form:Refresh()
        colors:Refresh()
    end
end

function SUB.effects(page)
    local preview = O.NewPreview(page, O.INNER, STAGE)
    preview:SetPoint("TOPLEFT", PAD, 0)
    local form = O.Form(page, SCHEMA.look, function() return A.cfg.look end, O.INNER, 2)
    form:SetPoint("TOPLEFT", PAD, -STAGE - 14)
    function page:Redraw() preview:Redraw() end
    function page:Refresh()
        preview:Redraw()
        form:Refresh()
    end
end

-- ---------------------------------------------------------------- fenêtre

local function RefreshAlert()
    local _, text, blocked = ns.Engine:Status()
    alert.text:SetText(text)
    alert:SetShown(blocked and true or false)
    window:SetHeight(TOP + PAGE_H + BOTTOM + (blocked and ALERT or 0))
end

local function Refresh()
    RefreshAlert()
    pages:Page():Refresh()
end

local function ShowTab(key)
    O.HidePopups()
    for k, tab in pairs(tabs) do tab:SetSelected(k == key) end
    pages:Show(key)
end

local function Build()
    window = Kit.Window("PaperPlatesOptionsFrame", W, TOP + PAGE_H + BOTTOM, "Paper Plates " .. A.VERSION)
    local logo = window.title:GetParent():CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\PaperPlates\\Logo")
    logo:SetSize(16, 16)
    logo:SetPoint("LEFT", window.title, "RIGHT", 6, 0)
    local panel = Kit.Panel(CreateFrame("Frame", nil, window))
    panel:SetPoint("TOPLEFT", (W - PAGE_W) / 2, -TOP)
    panel:SetSize(PAGE_W, PAGE_H)
    pages, tabs = O.Pages(panel, BUILD), {}
    local x = 4
    for _, t in ipairs(TABS) do
        local tab = Kit.Tab(window, L[t[2]])
        tab:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", x, 0)
        tab:SetScript("OnClick", function() ShowTab(t[1]) end)
        x = x + tab:GetWidth() - 8
        tabs[t[1]] = tab
    end

    -- pourquoi l'addon ne montre rien (autre addon de plaques, désactivé...)
    alert = CreateFrame("Frame", nil, window)
    alert:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -6)
    alert:SetSize(PAGE_W, ALERT - 4)
    local red = alert:CreateTexture(nil, "BACKGROUND")
    red:SetAllPoints()
    red:SetColorTexture(0.35, 0.05, 0.03, 0.95)
    alert.text = Kit.Text(alert, 12)
    alert.text:SetPoint("LEFT", 8, 0)
    alert.text:SetPoint("RIGHT", -8, 0)
    alert.text:SetJustifyH("CENTER")

    window:SetScript("OnShow", RefreshAlert)
    window:SetScript("OnHide", O.HidePopups)
    A:OnChange(function() if window:IsShown() then Refresh() end end)
end

-- key : "style", "zone", "aggro" ou "advanced" ; part : clé d'élément à montrer dans « Avancé »
function ns.Options:Open(key, part)
    if O.StopEdit then O.StopEdit() end
    if O.HideWelcome then O.HideWelcome() end
    if not window then Build() end
    if part then element, wanted = part, "elements" end
    ShowTab(BUILD[key] and key or "style")
    window:Show()
end

function O.CloseWindow() if window then window:Hide() end end

-- En donjon, on vient surtout pour les couleurs des mobs d'ici
function ns.Options:Toggle()
    if window and window:IsShown() then window:Hide() return end
    local _, _, inside = ns.Mobs:Context()
    self:Open(inside and "zone" or "style")
end
