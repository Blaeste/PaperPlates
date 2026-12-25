-- Paper Plates Options : fenêtre de texte, pour copier (diagnostic, export) ou coller (import).
local _, O = ...
local ns = PaperPlates_API.ns
local L = ns.L
local Kit = O.Kit

local W, H = 560, 380
local win

local function Build()
    win = Kit.Window("PaperPlatesTextFrame", W, H, "", "DIALOG")
    local panel = Kit.Panel(CreateFrame("Frame", nil, win))
    panel:SetPoint("TOPLEFT", 12, -30)
    panel:SetPoint("BOTTOMRIGHT", -12, 52)
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -18, 8)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFont(Kit.FONT, 12, "")
    box:SetTextColor(1, 1, 1)
    box:SetWidth(W - 24 - 26)
    box:SetScript("OnEscapePressed", function() win:Hide() end)
    scroll:SetScrollChild(box)
    -- cliquer n'importe où dans le cadre donne la main au texte
    panel:EnableMouse(true)
    panel:SetScript("OnMouseDown", function() box:SetFocus() end)

    local bar = Kit.ScrollBar(panel)
    bar:SetPoint("TOPRIGHT", -4, -4)
    bar:SetPoint("BOTTOMRIGHT", -4, 4)
    bar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
    scroll:SetScript("OnScrollRangeChanged", function(_, _, range)
        range = range or 0
        bar:SetRange(range)
        if bar:GetValue() > range then bar:SetValue(range) end
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) bar:SetValue(bar:GetValue() - delta * 40) end)

    local note = Kit.Para(win, 12, W - 220)
    note:SetPoint("BOTTOMLEFT", 14, 12)
    note:SetHeight(32)
    note:SetJustifyV("MIDDLE")
    local go = Kit.Button(win, "", 170, 22, true)
    go:SetPoint("BOTTOMRIGHT", -14, 16)
    go:SetScript("OnClick", function() win.onGo() end)

    box:SetScript("OnTextChanged", function(_, user)
        if not user then return end
        if win.fixed then                        -- texte à copier : il ne se modifie pas
            box:SetText(win.fixed)
            box:HighlightText()
        else
            win.onEdit()
        end
    end)
    win:SetScript("OnHide", function()            -- ne pas garder un long texte en mémoire
        win.fixed, win.onGo, win.onEdit = nil, nil, nil
        box:SetText("")
    end)
    win.box, win.bar, win.go = box, bar, go
    function win:Say(text, bad)
        local c = bad and Kit.C.warn or Kit.C.mut
        note:SetTextColor(c[1], c[2], c[3])
        note:SetText(text)
    end
end

local function Open(title, text)
    if not win then Build() end
    win:Hide()
    win.title:SetText(title)
    win.box:SetText(text)
    win.bar:SetValue(0)
    win:Show()
    win.box:SetFocus()
end

local function ShowText(title, text)
    text = tostring(text or "")
    Open(title or "", text)
    win.fixed = text
    win.go:Hide()
    win:Say(L["Ctrl+C pour copier, Échap pour fermer."])
    win.box:HighlightText()
end

-- Coller, vérifier, puis confirmer : rien ne change avant le dernier clic. done(nom, couleurs ajoutées)
function O.ShowImport(done)
    Open(L["Importer un profil"], "")
    local found
    local function again()
        found = nil
        win.go:SetLabel(L["Vérifier"])
        win:Say(L["Colle ici le texte (Ctrl+V), puis clique sur Vérifier."])
    end
    win.onEdit = again
    function win.onGo()
        if found then
            local ok, name, added = ns.Share:Apply(found)
            if not ok then win:Say(name, true) return end
            win:Hide()
            done(name, added)
            return
        end
        local result, why = ns.Share:Import(win.box:GetText())
        if not result then win:Say(why, true) return end
        found = result
        win.go:SetLabel(L["Ajouter ce profil"])
        win:Say(L["Profil « %s », %d couleur(s) de mobs. Il s'ajoute aux tiens, rien n'est effacé."]:format(result.name, result.count))
    end
    again()
    win.go:Show()
end

ns.Options = { ShowText = function(_, title, text) ShowText(title, text) end }
