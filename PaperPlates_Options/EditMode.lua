-- Paper Plates Options : mode Modifier. On clique et on glisse les parties d'une vraie plaque, hors combat.
-- Tout ce qui se clique ici est à nous, posé sur UIParent et accroché aux parties de la plaque : rien n'est ajouté à une plaque
-- du jeu, aucune valeur d'exemple n'y est écrite, et sa position n'est jamais lue. Fermé : ni événement, ni travail par image.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Plate, Styles = ns.Plate, ns.Styles

local PANEL_W = 316
local SHOW = 1                                   -- exemple n° 1 : sort, débuffs, combo, marque, quête, tout y est
local QUIET = 3                                  -- sans sort : pour régler le nom, que le sort cache
local bar, layer, stage, panel, tag, handles
local active = false
local w, unit                                    -- la plaque réglée ; unit nil : l'exemple
local selected                                   -- partie choisie
local before, profile                            -- le profil tel qu'à l'entrée, pour Annuler

local function Label(key) return L[Styles.LABELS[key]] end

-- ---------------------------------------------------------------- dessin

local function DrawExample()
    if unit then return end
    stage:Draw(A.cfg, selected == "name" and A.cfg.elements.name.under and QUIET or SHOW, true)
end

-- À chaque réglage : l'exemple suit, les poignées aussi
function O.RedrawEdit()
    if not active then return end
    DrawExample()
    handles:Place(w, selected)
end

local function Say(text) bar.hint:SetText(text) end
local function Hint() Say(L["Clique une partie pour la régler, glisse-la pour la déplacer."]) end

local function Refresh()
    if not active then return end
    O.RedrawEdit()
    bar.example:SetLabel(unit and L["Voir un exemple"] or L["Vraie plaque"])
    panel:SetShown(selected ~= nil)
    if not selected then return end
    panel.title:SetText(Label(selected))
    local key = selected
    if not panel.forms[key] then
        local fields = {}
        for i, name in ipairs(Styles.QUICK[key]) do fields[i] = O.FieldOf(key, name) end
        panel.forms[key] = O.Form(panel, fields, function() return A.cfg.elements[key] end, PANEL_W - 24, 1)
        panel.forms[key]:SetPoint("TOPLEFT", 12, -34)
    end
    for k, form in pairs(panel.forms) do form:SetShown(k == key) end
    panel.forms[key]:Refresh()
    panel:SetHeight(34 + panel.forms[key]:GetHeight() + 42)
end

-- Le panneau s'ouvre à côté de la plaque sans la couvrir, puis reste où il est. Pour une vraie plaque on part de la souris :
-- elle est dessus, donc une largeur de plaque plus loin il n'y a plus rien.
local function PlacePanel()
    if panel:IsShown() then return end
    panel:ClearAllPoints()
    if not unit then
        panel:SetPoint("TOPLEFT", stage, "TOPRIGHT", 12, 0)
        return
    end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    x, y = x / scale, y / scale
    local l, _, r = O.Bounds(A.cfg)
    local away = (r - l) * A.cfg.scale * A.cfg.targetScale + 16
    if x + away + PANEL_W < UIParent:GetWidth() then
        panel:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x + away, y)
    else
        panel:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", x - away, y)
    end
end

local function Select(key)
    if key == selected then return end
    O.HidePopups()
    PlacePanel()
    selected = key
    if not unit then stage:Fit(A.cfg, true, true) end
    Refresh()
end

-- ---------------------------------------------------------------- quelle plaque

-- La cible d'abord, sinon la première plaque ennemie à l'écran
local function FindPlate()
    local found, token
    ns.Engine:ForEach(function(u, plate)
        if not found or plate.isTarget then found, token = plate, u end
    end)
    return found, token
end

local function Use(plate, token)
    if w ~= plate then handles:Release() end     -- un glissement en cours se termine sur la plaque quittée
    w, unit = plate or stage.w, token
    stage:SetShown(not token)
    if not token then stage:Fit(A.cfg, true) end     -- une fois : l'exemple ne bouge pas pendant un glissement
    Refresh()
end

-- Notre plaque montre-t-elle toujours le même mob ?
local function Check()
    if active and unit and w.unit ~= unit then
        Use()
        Say(L["Ce mob n'est plus là : voici un exemple."])
    end
end

-- ---------------------------------------------------------------- fermer

local events = CreateFrame("Frame")

local function Stop()
    if not active then return end
    handles:Release()                            -- garde un glissement en cours
    active = false
    events:UnregisterAllEvents()
    O.HidePopups()
    handles:Hide()
    tag:Hide()
    panel:Hide()
    stage:Hide()
    layer:Hide()
    bar:Hide()
    w, unit, selected, before, profile = nil, nil, nil, nil, nil
end
O.StopEdit = Stop

local function Cancel()
    local old, name = before, profile
    Stop()
    if name ~= A.char.profile then return end
    A.db.profiles[name] = old
    A.cfg = old
    A:SettingsChanged()
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        Stop()
        A.Print(L["Combat : le mode Modifier se ferme, tes réglages sont gardés."])
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then      -- la plaque change de taille : ses poignées aussi
        C_Timer.After(0, function() if active then Refresh() end end)
        return
    end
    Check()
    C_Timer.After(0, Check)                      -- le noyau a pu recevoir l'événement après nous
end)

-- ---------------------------------------------------------------- construction

-- Toutes les parties : choisir celle qu'on n'arrive pas à cliquer, ou rallumer celle qui est éteinte
local function PartsMenu()
    local items = {}
    for i, key in ipairs(Styles.ORDER) do
        items[i] = { key, A.cfg.elements[key].on and Label(key) or L["Rallumer : %s"]:format(Label(key)) }
    end
    O.Menu(bar.parts, items, selected, function(key)
        local e = A.cfg.elements[key]
        if not e.on then
            e.on = true
            A:SettingsChanged()
        end
        Select(key)
    end)
end

local function Build()
    bar = CreateFrame("Frame", "PaperPlatesEditFrame", UIParent)
    bar:Hide()
    bar:SetSize(560, 74)
    bar:SetPoint("TOP", 0, -24)
    bar:SetFrameStrata("DIALOG")
    bar:EnableMouse(true)
    Kit.Panel(bar)
    local title = Kit.Title(bar, 14)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText(L["Mode Modifier"])
    bar.hint = Kit.Text(bar, 12, Kit.C.mut)
    bar.hint:SetPoint("TOPLEFT", 160, -14)
    bar.hint:SetWidth(386)
    bar.hint:SetJustifyH("RIGHT")
    local done = Kit.Button(bar, L["Terminé"], 130, 24, true)
    done:SetPoint("BOTTOMRIGHT", -14, 10)
    done:SetScript("OnClick", Stop)
    local cancel = Kit.Button(bar, L["Annuler"], 110, 24)
    cancel:SetPoint("RIGHT", done, "LEFT", -8, 0)
    cancel:SetScript("OnClick", Cancel)
    bar.parts = Kit.Button(bar, L["Toutes les parties"], 140, 24)
    bar.parts:SetPoint("BOTTOMLEFT", 14, 10)
    bar.parts:SetScript("OnClick", PartsMenu)
    Kit.Arrow(bar.parts)
    bar.example = Kit.Button(bar, "", 122, 24)
    bar.example:SetPoint("LEFT", bar.parts, "RIGHT", 8, 0)
    bar.example:SetScript("OnClick", function()
        O.HidePopups()
        if unit then
            Use()
            Hint()
            return
        end
        local plate, token = FindPlate()
        if not plate then Say(L["Aucune plaque ennemie à l'écran."]) return end
        Hint()
        Use(plate, token)
    end)
    -- Échap la cache : le mode se ferme, les réglages restent. Interface cachée (Alt+Z) : elle est toujours « montrée ».
    bar:SetScript("OnHide", function() if not bar:IsShown() then Stop() end end)
    if UISpecialFrames then table.insert(UISpecialFrames, "PaperPlatesEditFrame") end

    -- plaque d'exemple, au centre de l'écran
    stage = O.Stage(UIParent, 520, 330, 2.6, 30)
    stage:Hide()
    stage:SetPoint("CENTER", 0, 20)
    stage:SetFrameStrata("MEDIUM")
    Kit.Border(stage, Kit.C.line)

    layer = CreateFrame("Frame", nil, UIParent)
    layer:Hide()
    layer:SetAllPoints()
    layer:SetFrameStrata("HIGH")

    -- nom de la partie survolée
    tag = CreateFrame("Frame", nil, layer)
    tag:Hide()
    tag:SetFrameLevel(layer:GetFrameLevel() + 60)
    Kit.Panel(tag)
    tag.text = Kit.Text(tag, 12)
    tag.text:SetPoint("CENTER")
    -- une taille lue sur un texte accroché à une plaque peut être secrète : on mesure sur un autre, accroché à la barre
    local ruler = Kit.Text(bar, 12)
    ruler:SetPoint("TOPLEFT")
    ruler:SetAlpha(0)
    handles = O.Handles(layer, Select, function(key, h)
        tag:SetShown(key ~= nil)
        if not key then return end
        tag.text:SetText(Label(key))
        ruler:SetText(Label(key))
        tag:SetSize(ruler:GetStringWidth() + 16, 20)
        tag:ClearAllPoints()
        tag:SetPoint("BOTTOM", h, "TOP", 0, 4)
    end, O.Changed, true)

    panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    panel:SetSize(PANEL_W, 200)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    Kit.Panel(panel)
    panel.title = Kit.Title(panel, 14)
    panel.title:SetPoint("TOPLEFT", 12, -10)
    panel.forms = {}
    local all = Kit.Button(panel, L["Tout voir"], PANEL_W - 24, 22)
    all:SetPoint("BOTTOM", 0, 10)
    all:SetScript("OnClick", function() ns.Options:Open("advanced", selected) end)

    A:OnChange(Refresh)
end

-- ---------------------------------------------------------------- ouvrir

function ns.Options:Edit()
    if InCombatLockdown() then A.Print(L["Pas en combat : réessaie juste après."]) return end
    if active then return end
    if not bar then Build() end
    O.CloseWindow()
    O.HideWelcome()
    active, selected = true, nil
    profile, before = A.char.profile, A.Copy(A.cfg)
    layer:Show()
    bar:Show()
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "NAME_PLATE_UNIT_REMOVED", "NAME_PLATE_UNIT_ADDED", "UNIT_FACTION", "UNIT_FLAGS",
        "PLAYER_TARGET_CHANGED" }) do
        events:RegisterEvent(event)
    end
    Hint()
    Use(FindPlate())
end
