-- Paper Plates Options : onglet « Aggro » et page « Profils » de « Avancé ».
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local PAGE_W, PAD = O.PAGE_W, O.PAD
local SCHEMA = ns.Styles.SCHEMA

-- ---------------------------------------------------------------- Aggro

local function Pick(fields, ...)
    local out = {}
    for _, key in ipairs({ ... }) do
        for _, f in ipairs(fields) do
            if f.key == key then out[#out + 1] = f end
        end
    end
    return out
end

function O.BUILD.aggro(page)
    local function get() return A.cfg.aggro end
    local label = Kit.Title(page, 14)
    label:SetPoint("TOPLEFT", PAD, -PAD - 6)
    label:SetText(L["Ce personnage est :"])
    local tank = Kit.Button(page, L["Tank"], 150, 28)
    tank:SetPoint("TOPRIGHT", -PAD, -PAD)
    tank:SetScript("OnClick", function() A:SetRole("tank") end)
    local dps = Kit.Button(page, L["DPS ou soigneur"], 150, 28)
    dps:SetPoint("RIGHT", tank, "LEFT", -8, 0)
    dps:SetScript("OnClick", function() A:SetRole("dps") end)
    local status = Kit.Para(page, 12, O.INNER)
    status:SetPoint("TOPLEFT", PAD, -56)
    status:SetHeight(30)
    local rule = Kit.Rule(page)
    rule:SetPoint("TOPLEFT", PAD, -90)
    rule:SetPoint("TOPRIGHT", -PAD, -90)

    -- la quatrième question dépend du rôle
    local forms = {
        dps = O.Form(page, Pick(SCHEMA.aggro, "on", "when", "warnAt", "loose", "healthColor", "edge"), get, 460, 1),
        tank = O.Form(page, Pick(SCHEMA.aggro, "on", "when", "warnAt", "second", "healthColor", "edge"), get, 460, 1),
    }
    for _, form in pairs(forms) do form:SetPoint("TOPLEFT", PAD, -102) end

    local open = false
    local more = Kit.Button(page, "", 150, 22)
    more:SetPoint("TOPLEFT", PAD, -270)
    local block = CreateFrame("Frame", nil, page)
    block:SetPoint("TOPLEFT", PAD, -304)
    block:SetSize(O.INNER, 190)
    local rest = O.Form(block, Pick(SCHEMA.aggro, "where", "targetOnly", "priority", "glow", "glowAt"), get, O.INNER, 2)
    rest:SetPoint("TOPLEFT")
    local line = Kit.Rule(block)
    line:SetPoint("TOPLEFT", 0, -86)
    line:SetPoint("TOPRIGHT", 0, -86)
    local colors = O.Form(block, SCHEMA.aggroColors, function() return A.cfg.aggro.colors end, O.INNER, 3)
    colors:SetPoint("TOPLEFT", 0, -94)
    more:SetScript("OnClick", function()
        open = not open
        page:Refresh()
    end)

    function page:Refresh()
        local role = A:Role()
        dps:SetActive(role == "dps")
        tank:SetActive(role == "tank")
        status:SetText(ns.Engine:AggroStatus())
        for key, form in pairs(forms) do form:SetShown(key == role) end
        forms[role]:Refresh()
        more:SetLabel(open and L["Moins de réglages"] or L["Plus de réglages"])
        block:SetShown(open)
        rest:Refresh()
        colors:Refresh()
    end
end

-- ---------------------------------------------------------------- Profils

function O.SUB.profiles(page)
    local LIST_W = 240
    local list = O.List(page, LIST_W, 17, 25, function(row)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function() A:UseProfile(row.name) end)
    end, function(row, name, i)
        row.name = name
        row.text:SetText(name)
        row:SetLights(i, name == A.char.profile)
    end)
    list:SetPoint("TOPLEFT", PAD, 0)

    local x = PAD + LIST_W + 24
    local width = PAGE_W - x - PAD
    local message = Kit.Para(page, 12, width)
    message:SetPoint("TOPLEFT", x, -236)
    message:SetHeight(44)
    local function say(text, bad)
        local c = bad and Kit.C.warn or Kit.C.gold
        message:SetTextColor(c[1], c[2], c[3])
        message:SetText(text)
    end
    page:SetScript("OnHide", function() message:SetText("") end)

    local function section(y, text)
        local t = Kit.Title(page, 13)
        t:SetPoint("TOPLEFT", x, y)
        t:SetText(text)
        local rule = Kit.Rule(page)
        rule:SetPoint("TOPLEFT", x, y - 20)
        rule:SetPoint("TOPRIGHT", -PAD, y - 20)
    end

    section(0, L["Profil"])
    local edit = Kit.Edit(page, 190, 22)
    edit:SetPoint("TOPLEFT", x, -32)
    edit:SetMaxLetters(40)
    local hint = Kit.Text(edit, 12, Kit.C.off)
    hint:SetPoint("LEFT", 7, 0)
    hint:SetText(L["Nom du nouveau profil"])
    edit:SetScript("OnTextChanged", function() hint:SetShown(edit:GetText() == "") end)
    edit:SetScript("OnEnterPressed", edit.ClearFocus)
    local function create(from)
        local ok, why = A:NewProfile(edit:GetText(), from)
        if not ok then say(why, true) return end
        edit:SetText("")
        edit:ClearFocus()
        say(L["Profil « %s » créé et choisi."]:format(A.char.profile))
    end
    local new = Kit.Button(page, L["Créer"], 90, 22, true)
    new:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    new:SetScript("OnClick", function() create() end)
    local copy = Kit.Button(page, L["Copier l'actuel"], width - 296, 22)
    copy:SetPoint("LEFT", new, "RIGHT", 8, 0)
    copy:SetScript("OnClick", function() create(A.char.profile) end)
    local delete = Kit.Button(page, "", 190, 22)
    delete:SetPoint("TOPLEFT", x, -64)
    O.Confirm(delete, L["Supprimer le profil actuel"], L["Clique encore pour supprimer"], function()
        local name = A.char.profile
        local ok, why = A:DeleteProfile(name)
        say(ok and L["Profil « %s » supprimé."]:format(name) or why, not ok)
    end)

    section(-124, L["Partager"])
    local with = Kit.Check(page, L["Avec mes couleurs de mobs"])
    with:SetPoint("TOPLEFT", x, -158)
    with:SetChecked(true)
    local export = Kit.Button(page, L["Exporter"], 120, 22)
    export:SetPoint("TOPLEFT", x, -188)
    local import = Kit.Button(page, L["Importer"], 120, 22)
    import:SetPoint("LEFT", export, "RIGHT", 8, 0)
    export:SetScript("OnClick", function()
        local text, why = ns.Share:Export(with:GetChecked() and true or false)
        if text then ns.Options:ShowText(L["Profil à partager"], text) else say(why, true) end
    end)
    import:SetScript("OnClick", function()
        O.ShowImport(function(name, added)
            say(L["Profil « %s » ajouté et choisi, %d nouvelle(s) couleur(s) de mobs."]:format(name, added))
        end)
    end)

    function page:Refresh() list:Set(A:Profiles()) end
end
