-- Un autre addon de plaques est là : Paper Plates ne touche à rien et le dit une seule fois.
local function asleep(S, name)
    local t = S.Add({ name = "A" })
    S.Combat(true) S.Target(t) S.Advance(1)
    eq(S.W(t), nil) eq(S.GameShown(t), true, "plaque laissée à l'autre") eq(S.UF(t)._parent == S.plates[t], true)
    eq(S.nUpdates, 0) eq(S.Listeners("NAME_PLATE_UNIT_ADDED"), 0, "rien écouté")
    local code, text, blocked = S.ns.Engine:Status() eq(code, "conflict") eq(blocked, true) eq(text:find(name, 1, true) ~= nil, true)
end
local CASES_ = { { "Plater", "Plater" }, { "Platynator", "Platynator" }, { "Kui_Nameplates", "KuiNameplates" }, { "MFNameplates", "MF Nameplates" }, { "MF_NamePlates", "MF Nameplates" }, { "mf-name-plates", "MF Nameplates" } }
for _, c in ipairs(CASES_) do
    Test("veille : " .. c[1], function()
        local db, char
        for login = 1, 3 do
            local S = Sim({ addons = { [c[1]] = true } })
            S.Login(db, char) asleep(S, c[2])
            eq(#S.chat, login == 1 and 1 or 0, "message à la connexion " .. login) if login == 1 then eq(S.ChatHas(c[2]), true) end
            S.Slash("on") S.Slash("tank") S.A:SettingsChanged() eq(S.nUpdates, 0)
            db, char = PaperPlatesDB, PaperPlatesCharDB
        end
        local S = Sim() S.Login(db, char) eq(#S.chat, 0) eq(S.OursShown((S.Add({ name = "A" }))), true, "l'autre est parti")
        db, char = PaperPlatesDB, PaperPlatesCharDB
        S = Sim({ addons = { [c[1]] = true } }) S.Login(db, char) eq(#S.chat, 1, "revenu : redit")
    end)
end
Test("ElvUI : seulement si ses plaques sont allumées", function()
    for _, on in ipairs({ true, false }) do
        local S = Sim({ addons = { ElvUI = true } })
        ElvUI = { { private = { nameplates = { enable = on } } } }
        S.Login()
        if on then asleep(S, "ElvUI") else eq(S.OursShown((S.Add({ name = "A" }))), true) eq(#S.chat, 0) end
    end
    for _, shape in ipairs({ 4, {}, { {} }, { { private = {} } } }) do
        local S = Sim({ addons = { ElvUI = true } }) ElvUI = shape S.Login() eq(S.OursShown((S.Add({ name = "A" }))), true, "ElvUI illisible")
    end
end)
Test("installés mais pas chargés ; noms voisins", function()
    local S = Sim({ addons = { Plater = false, MFNameplates = false, MFTools = true, Plater_Skins = true } })
    S.Login() eq(S.OursShown((S.Add({ name = "A" }))), true) eq(#S.chat, 0)
end)
