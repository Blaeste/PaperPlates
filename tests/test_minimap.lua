-- Bouton de la minimap : clics, infobulle, glisser, cacher, MiniDock.
local function button() return rawget(_G, "PaperPlatesMinimapButton") end
local function run(b, event, ...) b:GetScript(event)(b, ...) end
local function has(S, text) for _, t in ipairs(S.tip) do if tostring(t):find(text, 1, true) then return true end end return false end

Test("bouton : nom, taille et image que MiniDock reconnaît", function()
    local S = Sim() S.Login() local b = button()
    eq(b:GetName(), "PaperPlatesMinimapButton") eq(b:GetParent(), Minimap) eq(b:IsObjectType("Button"), true) eq(S.Visible(b), true)
    eq(b:GetWidth(), 31) eq(b.icon._tex, "Interface\\AddOns\\PaperPlates\\LogoRound")
end)

Test("clics : fenêtre et onglet Zone ; le menu des addons fait pareil", function()
    for _, start in ipairs({ "bouton", "menu" }) do
        local S = Sim({ locale = "frFR", fakeOptions = true }) S.Login() S.Step(0.1)
        local function click(which) if start == "bouton" then S.UserClick(button(), which) else PaperPlates_OnCompartmentClick("PaperPlates", which) end end
        click("LeftButton") eq(S.asked[1][1], "Toggle") click("RightButton") eq(S.asked[2][1], "Open") eq(S.asked[2][2], "zone")
    end
end)

Test("infobulle : mode d'aggro en cours, ou pourquoi rien ne s'affiche", function()
    local S = Sim({ locale = "frFR" }) S.Login() S.A.cfg.aggro.when, S.A.cfg.aggro.where = "always", "always" local b = button()
    S.A:SetRole("tank") run(b, "OnEnter") eq(has(S, S.ns.Engine:AggroStatus()), true) local tank = S.ns.Engine:AggroStatus()
    S.A:SetRole("dps") run(b, "OnEnter") eq(has(S, S.ns.Engine:AggroStatus()), true) eq(tank ~= S.ns.Engine:AggroStatus(), true)
    S.A:SetEnabled(false) run(b, "OnEnter") eq(has(S, "désactivé"), true) run(b, "OnLeave") eq(GameTooltip:IsShown(), false)
end)

Test("glisser : suit la souris, place gardée à la reconnexion ; rien ne tourne après", function()
    local S = Sim() S.Login() local b = button()
    run(b, "OnDragStart") S.mouseX, S.mouseY = 1800 * Minimap:GetEffectiveScale(), 1500 * Minimap:GetEffectiveScale() run(b, "OnUpdate", 0.01)
    local x, y = b:GetCenter() eq(math.abs(x - 1800) < 0.01, true) eq(math.abs(y - 1070) < 0.01, true, "au-dessus") eq(math.floor(PaperPlatesDB.minimapAngle + 0.5), 90)
    run(b, "OnDragStop") eq(b:GetScript("OnUpdate"), nil)
    run(b, "OnDragStart") S.ns.Minimap:Set(false) eq(b:GetScript("OnUpdate"), nil, "caché pendant un glisser") S.ns.Minimap:Set(true)
    local db, char = PaperPlatesDB, PaperPlatesCharDB S = Sim() S.Login(db, char) x, y = button():GetCenter() eq(math.abs(y - 1070) < 0.01, true)
end)

Test("cacher : commande, case dans Avancé, reconnexion sans bouton ; angle abîmé réparé", function()
    local S = Sim({ locale = "frFR" }) S.Login() S.allowMissing.GetRealZoneText = true
    S.Slash("minimap") eq(S.Visible(button()), false) eq(S.ChatHas("caché"), true) S.Slash("minimap") eq(S.Visible(button()), true)
    S.ns.OpenEditor() S.ns.Options:Open("advanced") local check
    for _, b in ipairs(S.Buttons(PaperPlatesOptionsFrame)) do for _, r in ipairs({ b:GetRegions() }) do if S.Text(r) == "Bouton de la minimap" then check = b end end end
    eq(check:GetChecked() and true, true) S.UserClick(check) eq(S.Visible(button()), false) eq(PaperPlatesDB.minimap, false)
    local db, char = PaperPlatesDB, PaperPlatesCharDB
    for _, bad in ipairs({ 0 / 0, math.huge, "x", -3 }) do
        db.minimap, db.minimapAngle = false, bad S = Sim() S.Login(db, char) eq(button(), nil, "pas créé") eq(db.minimapAngle, 215) S.ns.Minimap:Set(true) eq(S.Visible(button()), true)
    end
end)

Test("client sans minimap : aucune erreur", function()
    local S = Sim() S.allowMissing.Minimap = true Minimap = nil S.Login() S.Slash("minimap") eq(button(), nil) eq(S.errors[1], nil)
end)
