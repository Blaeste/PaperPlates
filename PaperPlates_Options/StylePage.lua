-- Paper Plates Options : les styles en image. Onglet « Style », et petite fenêtre du premier lancement.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Styles = ns.Styles

-- Ce qui a été réglé à la main se perd en changeant de style ; le texte de vie et les choix d'aggro restent
function O.Edited() return A:Edited() end

-- Le premier style en grand, à côté d'une place rendue libre ; les autres en petit dessous. onPick() après le choix.
local GAP, FOOT = 12, 74
function O.StyleCards(parent, width, bigH, smallH, onPick)
    local cards = CreateFrame("Frame", nil, parent)
    cards:SetSize(width, bigH + GAP + smallH)
    local list, others = {}, #Styles.LIST - 1
    local bigW, smallW = math.floor((width - GAP) * 0.64), math.floor((width - (others - 1) * GAP) / others)

    for i, s in ipairs(Styles.LIST) do
        local key, big = s[1], i == 1
        local cardW, cardH = big and bigW or smallW, big and bigH or smallH
        local stageH = cardH - (big and 62 or FOOT)
        local card = CreateFrame("Button", nil, cards)
        card:SetSize(cardW, cardH)
        if big then card:SetPoint("TOPLEFT") else card:SetPoint("TOPLEFT", (i - 2) * (smallW + GAP), -bigH - GAP) end
        Kit.Panel(card)
        Kit.Row(card)
        local stage = O.Stage(card, cardW - 2, stageH, big and 1.9 or 1.6)
        stage:SetPoint("TOPLEFT", 1, -1)
        local cfg = O.Calm(Styles:New(key))
        stage:Fit(cfg, false)
        card.edge = Kit.Border(card, Kit.C.gold, 2, "OVERLAY")
        local name = Kit.Title(card, 14)
        name:SetPoint("TOPLEFT", 10, -stageH - 9)
        name:SetText(L[s[2]])
        card.chosen = Kit.Text(card, 12)
        card.chosen:SetPoint("TOPRIGHT", -10, -stageH - 10)
        card.chosen:SetText(L["Choisi"])
        card.note = Kit.Para(card, big and 12 or 11, cardW - 16)
        card.note:SetPoint("TOPLEFT", big and 10 or 8, -stageH - 28)
        card.note:SetHeight(big and 30 or 44)

        function card:Refresh()
            local on = A.cfg.style == key
            cfg.elements.healthText.format = A.cfg.elements.healthText.format
            stage:Draw(cfg, big and 3 or 1, false)          -- en grand : un mob sans sort, sinon son nom serait caché
            self:SetLights(0, on)
            self.edge:SetShown(on)
            self.chosen:SetShown(on)
            local c = self.armed and Kit.C.warn or Kit.C.mut
            self.note:SetTextColor(c[1], c[2], c[3])
            self.note:SetText(self.armed and L["Tes réglages à la main seront effacés. Clique encore."] or L[s[3]])
        end
        local function reset()
            card.armed = false
            card:Refresh()
        end
        card:SetScript("OnClick", function(self)
            local edited = O.Edited()
            if edited and not self.armed then
                self.armed = true
                self:Refresh()
                return
            end
            self.armed = false
            if edited or A.cfg.style ~= key then A:ApplyStyle(key) else A.db.picked = true end
            if onPick then onPick() end
        end)
        card:HookScript("OnLeave", reset)
        card:HookScript("OnHide", function() card.armed = false end)
        list[i] = card
    end

    cards.spare = CreateFrame("Frame", nil, cards)
    cards.spare:SetSize(width - bigW - GAP, bigH)
    cards.spare:SetPoint("TOPRIGHT")
    function cards:Refresh()
        for _, card in ipairs(list) do card:Refresh() end
    end
    return cards
end

-- ---------------------------------------------------------------- onglet

function O.BUILD.style(page)
    local title = Kit.Title(page, 14)
    title:SetPoint("TOPLEFT", O.PAD, -O.PAD)
    title:SetText(L["Choisis ton style : il s'applique tout de suite."])
    -- texte de vie : un choix pour tous les styles, gardé quand on en change
    local life, last = {}, nil
    for i = #Styles.LIFE, 1, -1 do
        local key, text = Styles.LIFE[i][1], Styles.LIFE[i][2]
        local b = Kit.Button(page, L[text], key == "percent" and 44 or 82, 24)
        if last then b:SetPoint("RIGHT", last, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", -O.PAD, -O.PAD + 5) end
        b:SetScript("OnClick", function()
            A.cfg.elements.healthText.on, A.cfg.elements.healthText.format = true, key
            A:SettingsChanged()
        end)
        life[key], last = b, b
    end
    local label = Kit.Text(page, 13)
    label:SetPoint("RIGHT", last, "LEFT", -10, 0)
    label:SetText(L["Vie :"])
    page.life = life
    local cards = O.StyleCards(page, O.INNER - 2, 226, 186)
    cards:SetPoint("TOPLEFT", O.PAD + 1, -46)
    local side = cards.spare
    local note = Kit.Para(side, 12, side:GetWidth() - 24, Kit.C.ink)
    note:SetPoint("BOTTOM", side, "CENTER", 0, 26)
    note:SetHeight(62)
    note:SetJustifyV("BOTTOM")
    note:SetJustifyH("CENTER")
    local edit = Kit.Button(side, L["Modifier la plaque"], side:GetWidth() - 24, 34, true)
    edit:SetPoint("TOP", side, "CENTER", 0, -26)
    edit:SetScript("OnClick", function() ns.OpenEdit() end)
    -- l'empilement est un réglage du jeu : dit s'il est coupé, changé seulement sur ce clic
    local stack = Kit.Button(side, L["Activer l'empilement"], side:GetWidth() - 24, 26)
    stack:SetPoint("TOP", side, "CENTER", 0, 14)
    stack:SetScript("OnClick", function()
        local ok, why = ns.Blizzard:EnableStacking()
        A.Print(ok and L["Empilement activé : le jeu écarte maintenant les plaques ennemies."] or why)
        page:Refresh()
    end)
    local compact = Kit.Check(side, L["Nom sur la cible seulement"])
    compact:SetPoint("TOPLEFT", edit, "BOTTOMLEFT", 0, -10)
    compact:SetScript("OnClick", function(self)
        A.cfg.compact = self:GetChecked() and true or false
        A:SettingsChanged()
    end)
    function page:Refresh()
        cards:Refresh()
        compact:SetChecked(A.cfg.compact)
        local text = A.cfg.elements.healthText
        for key, b in pairs(life) do b:SetActive(text.on and text.format == key) end
        local off = ns.Blizzard:Stacking() == false
        stack:SetShown(off)
        note:SetText(off and L["Dans le jeu, l'empilement des plaques ennemies est coupé : elles se chevauchent."]
            or L["Ensuite, règle ta plaque directement : clique une partie, ou glisse-la."])
        local c = off and Kit.C.warn or Kit.C.ink
        note:SetTextColor(c[1], c[2], c[3])
    end
end

-- ---------------------------------------------------------------- premier lancement

local welcome
local function BuildWelcome()
    local width, bigH, smallH, top = 660, 190, 176, 66
    welcome = Kit.Window("PaperPlatesWelcomeFrame", width + 34, top + bigH + GAP + smallH + 18, "Paper Plates")
    welcome.line = Kit.Title(welcome, 14)
    welcome.line:SetPoint("TOPLEFT", 17, -38)
    local cards = O.StyleCards(welcome, width, bigH, smallH, function()
        welcome.picked = true
        welcome:Refresh()
    end)
    cards:SetPoint("TOPLEFT", 17, -top)
    local next = CreateFrame("Frame", nil, cards.spare)
    next:SetAllPoints()
    local done = Kit.Text(next, 13)
    done:SetPoint("BOTTOM", next, "CENTER", 0, 34)
    done:SetText(L["C'est fait. Et maintenant ?"])
    local edit = Kit.Button(next, L["Modifier la plaque"], cards.spare:GetWidth() - 16, 30, true)
    edit:SetPoint("CENTER", 0, 6)
    edit:SetScript("OnClick", function() ns.OpenEdit() end)
    local zone = Kit.Button(next, L["Couleurs des mobs d'ici"], cards.spare:GetWidth() - 16, 26)
    zone:SetPoint("TOP", edit, "BOTTOM", 0, -8)
    zone:SetScript("OnClick", function() ns.Options:Open("zone") end)
    function welcome:Refresh()
        next:SetShown(self.picked)
        cards:Refresh()
    end
    A:OnChange(function() if welcome:IsShown() then welcome:Refresh() end end)
end

-- Montrée une fois : la fermer sans choisir garde le style Classique, et on n'en parle plus
function ns.Options:Welcome()
    if not welcome then BuildWelcome() end
    O.CloseWindow()
    A.db.picked = true
    welcome.picked = false
    welcome.line:SetText(A.db.migrated and L["Les styles ont changé. Choisis le tien."] or L["Bienvenue ! Choisis ton style."])
    welcome:Refresh()
    welcome:Show()
end

function O.HideWelcome() if welcome then welcome:Hide() end end
