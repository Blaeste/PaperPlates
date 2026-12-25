-- Paper Plates Options : commandes construites à partir du schéma des réglages, menus, listes, choix de couleur.
-- Chaque commande LIT la vraie valeur (Refresh) et écrit dans le profil actif du moment : rien n'est gardé de côté.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit

local floor = math.floor

-- ---------------------------------------------------------------- appliquer un changement

local WAIT = 0.1                                 -- les vraies plaques : au plus toutes les 0,1 s, et toujours à la fin
local last, pending = 0, false

local function Push()
    pending = false
    last = GetTime()
    A:SettingsChanged()
end

-- À appeler après chaque réglage modifié ici : aperçu tout de suite, jeu juste après
function O.Changed()
    O.Redraw()
    if pending then return end
    local wait = WAIT - (GetTime() - last)
    if wait <= 0 then Push() return end
    pending = true
    C_Timer.After(wait, Push)
end

-- ---------------------------------------------------------------- petits volets (menu, palette de secours)

-- Un voile invisible sur tout l'écran : un clic à côté ferme le volet
local function NewPopup()
    local shade = CreateFrame("Button", nil, UIParent)
    shade:Hide()
    shade:SetFrameStrata("FULLSCREEN_DIALOG")
    shade:SetAllPoints(UIParent)
    shade:SetScript("OnClick", shade.Hide)
    shade.box = CreateFrame("Frame", nil, shade)
    shade.box:EnableMouse(true)
    shade.box:SetClampedToScreen(true)
    Kit.Panel(shade.box)
    return shade
end

local ITEM, ITEMS = 20, 16                       -- au-delà de 16 lignes, le menu défile
local menu

local function DrawMenu()
    local from = floor(menu.bar:GetValue() + 0.5)
    for i, row in ipairs(menu.rows) do
        local item = menu.items[from + i]
        row:SetShown(item ~= nil)
        if item then
            row.value = item[1]
            row.text:SetText(item[2])
            row:SetLights(from + i, item[1] == menu.current)
        end
    end
end

local function BuildMenu()
    menu = NewPopup()
    menu.rows = {}
    menu.bar = Kit.ScrollBar(menu.box)
    menu.bar:SetPoint("TOPRIGHT", -3, -3)
    menu.bar:SetPoint("BOTTOMRIGHT", -3, 3)
    menu.bar:SetValueStep(1)
    for i = 1, ITEMS do
        local row = Kit.Row(CreateFrame("Button", nil, menu.box))
        row:SetHeight(ITEM)
        row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * ITEM)
        row:SetPoint("RIGHT", -13, 0)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 6, 0)
        row.text:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function(self)
            menu:Hide()
            menu.onPick(self.value)
        end)
        menu.rows[i] = row
    end
    menu.bar:SetScript("OnValueChanged", DrawMenu)
    menu.box:EnableMouseWheel(true)
    menu.box:SetScript("OnMouseWheel", function(_, delta) menu.bar:SetValue(menu.bar:GetValue() - delta * 3) end)
end

-- items = { { valeur, texte }, ... }
function O.Menu(anchor, items, current, onPick)
    if not menu then BuildMenu() end
    menu.items, menu.current, menu.onPick = items, current, onPick
    menu.bar:SetRange(math.max(0, #items - ITEMS))
    menu.bar:SetValue(0)
    DrawMenu()
    menu.box:SetSize(math.max(150, anchor:GetWidth()), math.min(#items, ITEMS) * ITEM + 6)
    menu.box:ClearAllPoints()
    menu.box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

-- ---------------------------------------------------------------- couleurs

O.PALETTE = {
    { 0.85, 0.65, 0.13 }, { 0.24, 0.55, 0.85 }, { 0.79, 0.33, 0.23 }, { 0.49, 0.51, 0.55 },
    { 0.61, 0.35, 0.78 }, { 0.18, 0.65, 0.55 }, { 0.84, 0.35, 0.60 }, { 0.91, 0.89, 0.85 },
}
local SWATCH_H, SWATCH_GAP = 24, 8

local function Near(a, b) return math.abs(a - b) < 0.01 end

-- Une rangée de 8 pastilles ; onPick(r, g, b). grid:Mark(couleur ou nil) entoure celle qui est choisie
function O.PaletteGrid(parent, width, onPick)
    local grid = CreateFrame("Frame", nil, parent)
    local n = #O.PALETTE
    local w = floor((width - (n - 1) * SWATCH_GAP) / n)
    grid:SetSize(width, SWATCH_H)
    local marks = {}
    for i, c in ipairs(O.PALETTE) do
        local b = Kit.Swatch(grid, w, SWATCH_H)
        b:SetPoint("LEFT", (i - 1) * (w + SWATCH_GAP), 0)
        b:SetColor(c[1], c[2], c[3])
        b:SetScript("OnClick", function() onPick(c[1], c[2], c[3]) end)
        marks[i] = Kit.Border(b, Kit.C.gold, 2, "OVERLAY")
        marks[i]:Hide()
    end
    function grid:Mark(color)
        for i, c in ipairs(O.PALETTE) do
            marks[i]:SetShown(color ~= nil and Near(c[1], color[1]) and Near(c[2], color[2]) and Near(c[3], color[3]))
        end
    end
    return grid
end

function O.HasPicker() return ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow and true or false end

-- Sélecteur du jeu. fn(r, g, b) à chaque mouvement ; Annuler : cancel(), ou fn avec la couleur de départ
function O.GamePicker(r, g, b, fn, cancel)
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r, g = g, b = b, hasOpacity = false,
        swatchFunc = function() fn(ColorPickerFrame:GetColorRGB()) end,
        cancelFunc = cancel or function() fn(r, g, b) end,
    })
end

-- Choix d'une couleur de mob : palette, « Autre couleur », et un bouton pour l'enlever.
-- box:Set(clé, couleur|nil, propre, libellé) : `propre` = il y a quelque chose à enlever. La clé revient dans onPick(clé, r, g, b)
-- et onClear(clé) : le sélecteur du jeu peut rester ouvert pendant que le joueur choisit un autre mob.
function O.ColorBox(parent, width, onPick, onClear)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(width, SWATCH_H + 10 + 22)
    local key, color, own
    local grid = O.PaletteGrid(box, width, function(r, g, b) onPick(key, r, g, b) end)
    grid:SetPoint("TOPLEFT")
    local half = floor((width - SWATCH_GAP) / 2)
    local other = Kit.Button(box, L["Autre couleur"], half, 22)
    other:SetPoint("BOTTOMLEFT")
    other:SetShown(O.HasPicker())
    other:SetScript("OnClick", function()
        local at, before, had = key, color or O.PALETTE[1], own
        O.GamePicker(before[1], before[2], before[3], function(r, g, b) onPick(at, r, g, b) end, function()
            if had then onPick(at, before[1], before[2], before[3]) else onClear(at) end
        end)
    end)
    local clear = Kit.Button(box, "", half, 22)
    clear:SetPoint("BOTTOMRIGHT")
    clear:SetScript("OnClick", function() onClear(key) end)
    function box:Set(k, c, mine, label)
        key, color, own = k, c, mine
        grid:Mark(c)
        clear:SetLabel(label)
        clear:SetEnabled(mine and true or false)
    end
    return box
end

local palette
-- Dans l'éditeur : sélecteur du jeu, sinon la palette seule
function O.PickColor(anchor, r, g, b, fn)
    if O.HasPicker() then O.GamePicker(r, g, b, fn) return end
    if not palette then
        palette = NewPopup()
        local grid = O.PaletteGrid(palette.box, 312, function(...)
            palette:Hide()
            palette.onPick(...)
        end)
        grid:SetPoint("CENTER")
        palette.box:SetSize(grid:GetWidth() + 20, grid:GetHeight() + 20)
    end
    palette.onPick = fn
    palette.box:ClearAllPoints()
    palette.box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    palette:Show()
end

function O.HidePopups()
    if menu then menu:Hide() end
    if palette then palette:Hide() end
end

-- ---------------------------------------------------------------- une commande par type de champ

local KIND = {}

-- Libellé à gauche ; renvoie où commence la commande. Toutes les commandes d'une colonne sont alignées.
local function Label(row, field)
    local width = row:GetWidth()
    local x = floor(width * (width < 320 and 0.54 or 0.46))
    local fs = Kit.Text(row, 12)
    fs:SetPoint("LEFT")
    fs:SetWidth(x - 6)
    fs:SetText(L[field.label])
    return x
end

function KIND.bool(row, field, get)
    local x = Label(row, field)
    local c = Kit.Check(row)
    c:SetPoint("LEFT", x, 0)
    c:SetHitRectInsets(-x, -4, -4, -4)           -- le libellé se clique aussi
    c:SetScript("OnClick", function(self)
        get()[field.key] = self:GetChecked() and true or false
        O.Changed()
    end)
    function row:Refresh() c:SetChecked(get()[field.key]) end
end

-- Valeur rangée sur un cran, dans les bornes ; nil si ce n'est pas un nombre
function O.Snap(field, v)
    if type(v) ~= "number" or v ~= v then return nil end
    v = math.max(field.min, math.min(field.max, v))
    v = floor(v / field.step + 0.5) * field.step
    return floor(v * 100 + 0.5) / 100
end

function KIND.number(row, field, get)
    local x = Label(row, field)
    local edit = Kit.Edit(row, 44, 18)
    edit:SetPoint("RIGHT")
    edit:SetJustifyH("CENTER")
    local slider = Kit.Slider(row, row:GetWidth() - x - 52, field.min, field.max, field.step)
    slider:SetPoint("LEFT", x, 0)
    local format, busy = field.step < 1 and "%.2f" or "%d", false

    local function show()
        busy = true
        slider:SetValue(get()[field.key])
        busy = false
        if not edit:HasFocus() then edit:SetText(format:format(get()[field.key])) end
    end
    local function set(v)
        v = O.Snap(field, v)
        if v and v ~= get()[field.key] then
            get()[field.key] = v
            O.Changed()
        end
        show()
    end
    slider:SetScript("OnValueChanged", function(_, v) if not busy then set(v) end end)
    edit:SetScript("OnEnterPressed", edit.ClearFocus)
    edit:SetScript("OnEscapePressed", function()
        edit:SetText(format:format(get()[field.key]))
        edit:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function()
        set(tonumber((edit:GetText():gsub(",", "."))))
        edit:SetText(format:format(get()[field.key]))
    end)
    row.Refresh = show
end

function KIND.choice(row, field, get)
    local x = Label(row, field)
    local items = {}
    for i, c in ipairs(field.choices) do items[i] = { c[1], L[c[2]] } end
    local b = Kit.Button(row, "", row:GetWidth() - x, 20)
    b:SetPoint("LEFT", x, 0)
    Kit.Arrow(b)
    b:SetScript("OnClick", function()
        O.Menu(b, items, get()[field.key], function(v)
            get()[field.key] = v
            O.Changed()
        end)
    end)
    function row:Refresh()
        for _, c in ipairs(items) do
            if c[1] == get()[field.key] then b:SetLabel(c[2]) end
        end
    end
end

function KIND.color(row, field, get)
    local x = Label(row, field)
    local b = Kit.Swatch(row)
    b:SetPoint("LEFT", x, 0)
    function row:Refresh()
        local c = get()[field.key]
        b:SetColor(c[1], c[2], c[3])
    end
    b:SetScript("OnClick", function()
        local cfg, c = A.cfg, get()[field.key]
        O.PickColor(b, c[1], c[2], c[3], function(r, g, bl)
            if A.cfg ~= cfg then return end       -- le sélecteur est resté ouvert pendant un changement de profil
            get()[field.key] = { r, g, bl }
            O.Changed()
        end)
    end)
end

-- Champ utile en ce moment ? Avec « Voile sur la vie », la place et la taille du sort ne servent pas.
function O.Useful(field, values)
    local only = field.only
    if not only then return true end
    for i = 2, #only do
        if values[only[1]] == only[i] then return true end
    end
    return false
end

-- Formulaire : une ligne par champ utile, en colonnes. get() -> la table qui contient ces champs.
-- Refresh relit les valeurs et refait la mise en page si un champ apparaît ou disparaît.
local ROW, GAP = 26, 24
function O.Form(parent, fields, get, width, cols)
    local form = CreateFrame("Frame", nil, parent)
    local w = floor((width - (cols - 1) * GAP) / cols)
    local rows = {}
    for i, field in ipairs(fields) do
        local row = CreateFrame("Frame", nil, form)
        row:SetSize(w, ROW)
        KIND[field.kind](row, field, get)
        rows[i] = row
    end
    function form:Refresh()
        local values, shown = get(), {}
        for i, field in ipairs(fields) do
            local useful = O.Useful(field, values)
            rows[i]:SetShown(useful)
            if useful then shown[#shown + 1] = rows[i] end
        end
        local lines = math.max(1, math.ceil(#shown / cols))
        form:SetSize(width, lines * ROW)
        for i, row in ipairs(shown) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", floor((i - 1) / lines) * (w + GAP), -((i - 1) % lines) * ROW)
            row:Refresh()
        end
    end
    form:Refresh()
    return form
end

-- ---------------------------------------------------------------- liste défilante

-- make(ligne) prépare une ligne vide ; fill(ligne, donnée, rang) la remplit. list:Set(données, lignes visibles : au plus `count`)
function O.List(parent, width, count, height, make, fill)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(width, count * height + 6)
    Kit.Panel(list)
    local data, rows, most = {}, {}, count
    local bar = Kit.ScrollBar(list)
    bar:SetPoint("TOPRIGHT", -3, -3)
    bar:SetPoint("BOTTOMRIGHT", -3, 3)
    bar:SetValueStep(1)
    for i = 1, count do
        local row = Kit.Row(CreateFrame("Button", nil, list))
        row:SetSize(width - 18, height)
        row:SetPoint("TOPLEFT", 3, -3 - (i - 1) * height)
        make(row)
        rows[i] = row
    end
    local function draw()
        local from = floor(bar:GetValue() + 0.5)
        for i = 1, most do
            local item = i <= count and data[from + i] or nil
            rows[i]:SetShown(item ~= nil)
            if item ~= nil then fill(rows[i], item, from + i) end
        end
    end
    bar:SetScript("OnValueChanged", draw)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) bar:SetValue(bar:GetValue() - delta * 3) end)
    function list:Set(items, lines)
        data = items
        count = math.min(most, lines or most)
        list:SetHeight(count * height + 6)
        local top = math.max(0, #items - count)
        bar:SetRange(top)
        if bar:GetValue() > top then bar:SetValue(top) end
        draw()
    end
    return list
end

-- ---------------------------------------------------------------- confirmation dans le bouton lui-même

-- Premier clic : le bouton demande. Second clic : fn(). La souris qui s'en va annule.
function O.Confirm(b, text, ask, fn)
    local armed = false
    local function reset()
        armed = false
        b:SetLabel(text)
    end
    b:SetScript("OnClick", function()
        if armed then
            reset()
            fn()
        else
            armed = true
            b:SetLabel(ask)
        end
    end)
    b:HookScript("OnLeave", reset)
    b:HookScript("OnHide", reset)
    reset()
end
