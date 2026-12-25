-- Démarrage, base vide ou abîmée, profils, styles.
local function one(S)
    local t = S.Add({ name = "Kobold", npc = 40, hp = 50 })
    eq(S.OursShown(t), true, "notre plaque") eq(S.GameShown(t), false, "plaque du jeu")
    eq(S.Text(S.W(t).name), "Kobold", "nom")
    return t
end

Test("première connexion, base vide", function()
    local S = Sim({ locale = "enUS", firstRun = true, fresh = true, fakeOptions = true })
    S.Login()
    eq(table.concat(S.A:Profiles(), ","), "Default", "profil créé")
    eq(PaperPlatesCharDB.role, "dps") eq(PaperPlatesCharDB.profile, "Default") eq(PaperPlatesDB.version, 5) eq(S.A.cfg.style, "simple", "style d'un joueur neuf")
    eq(PaperPlatesDB.picked, false)
    eq(#S.chat, 0, "rien écrit dans la discussion")
    one(S)
    S.Advance(1)
end)

Test("accueil : une fois, 4 s après la connexion, jamais en combat ni en veille", function()
    local S = Sim({ firstRun = true, fakeOptions = true })
    S.Login() S.Advance(3) eq(S.asked, nil, "pas tout de suite")
    S.Combat(true) S.Advance(6) eq(S.asked, nil, "pas en combat")
    S.Combat(false) S.Advance(5) eq(#S.asked, 1) eq(S.asked[1][1], "Welcome") S.Advance(20) eq(#S.asked, 1, "une seule fois")
    S.A:ApplyStyle("block") eq(PaperPlatesDB.picked, true)
    local db, char = PaperPlatesDB, PaperPlatesCharDB
    S = Sim({ firstRun = true, fakeOptions = true }) S.Login(db, char) S.Advance(10) eq(S.asked, nil, "style choisi : plus d'accueil") eq(S.A.cfg.style, "block")
    S = Sim({ firstRun = true, fakeOptions = true }) S.Login() S.Advance(1) S.A:ApplyStyle("forge") S.Advance(10) eq(S.asked, nil, "choisi avant")
    S = Sim({ firstRun = true, fakeOptions = true, addons = { Plater = true } }) S.Login() S.Advance(10) eq(S.asked, nil, "en veille")
end)

Test("plaques déjà là au moment du /reload", function()
    local S = Sim()
    S.Load()
    local a, b = S.Add({ name = "A" }), S.Add({ name = "Garde", friend = true })
    S.target = S.units[a]
    S.Fire("ADDON_LOADED", "PaperPlates") S.Fire("PLAYER_LOGIN") S.Fire("PLAYER_ENTERING_WORLD") S.Advance(0.1)
    eq(S.OursShown(a), true) eq(S.W(b), nil) eq(S.GameShown(b), true, "allié")
    eq(S.W(a).isTarget, true, "cible déjà choisie")
end)

-- Une base absurde doit donner des réglages complets et bornés, et une plaque qui se dessine
local nan = 0 / 0
local ABSURD = {
    ["tout faux"] = { 12, "texte" },
    ["champs faux"] = { { profiles = 3, mobs = "x", lang = {}, told = 5, enabled = "oui", hide = 7, diag = "x" }, { profile = {}, role = 4 } },
    ["profils cassés"] = { { profiles = { Default = "x", [3] = {}, Bon = { scale = nan, elements = { health = 4, name = { size = 1e30, x = "a" } },
        aggro = "x", colors = { hostile = { 1, "b" }, bg = { -4, 9, 0.5 } } } }, mobs = { world = { n1 = { 1, 2 } }, [4] = {} } }, { profile = "Parti" } },
    ["cfg à l'envers"] = { { profiles = { Default = { elements = { "a", "b" }, aggro = { colors = 1, warnAt = -5, when = {} }, style = {}, font = 4,
        texture = false, border = nan, offsetY = math.huge } } }, { profile = nan } },
}
for name, dbs in pairs(ABSURD) do
    Test("base abîmée : " .. name, function()
        local S = Sim({ fakeOptions = true })
        S.Login(dbs[1], dbs[2])
        local cfg = S.A.cfg
        eq(type(cfg.elements.name.size), "number") eq(cfg.elements.name.size <= 24 and cfg.elements.name.size >= 6, true, "taille bornée")
        eq(cfg.scale == cfg.scale and cfg.scale >= 0.5 and cfg.scale <= 2, true, "échelle bornée")
        eq(cfg.aggro.warnAt >= 60, true) eq(S.A:Role(), "dps")
        eq(PaperPlatesDB.profiles[PaperPlatesCharDB.profile] == cfg, true, "le profil actif est celui de la base")
        one(S)
        S.Combat(true) S.Advance(1)
        S.Slash("diag show") S.Slash("status")
    end)
end

local function same(a, b, path)
    if type(a) ~= "table" then eq(a, b, path) return end
    if type(b) ~= "table" then error(path .. " : table attendue") end
    for k, v in pairs(a) do same(v, b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(path .. " : clé en trop " .. tostring(k)) end end
end

Test("Styles:Repair : un style neuf ressort identique, l'absurde ressort complet", function()
    local S = Sim()
    S.Login()
    local St = S.ns.Styles
    eq(#St.LIST, 6)
    for i, style in ipairs(S.STYLES) do
        eq(St.LIST[i][1], style, "ordre")
        local new = St:New(style)
        local got = St:Repair(new)
        same(new, got, style)
        eq(got ~= new, true, "copie")
    end
    for _, src in ipairs({ 1, "x", true, function() end, {}, { elements = { health = { on = false, w = -1, h = 1e9 } } }, { inconnu = 1 },
        { elements = { inconnu = {}, auras = { max = 2.5 } } } }) do
        local got = St:Repair(src)
        eq(got.elements.health.on, true, "la vie reste allumée")
        eq(got.inconnu, nil) eq(got.elements.inconnu, nil)
        eq(got.elements.health.w >= 16 and got.elements.health.h <= 120, true, "bornes")
        same(St:Repair(got), got, "stable")
    end
    eq(St:Repair(nil).style, "simple")
end)

local function Loop(style) local t = { style = style } t.elements = t t.colors = t t.aggro = t return t end
Test("Styles:Repair : table qui se contient elle-même, style connu", function()
    local S = Sim() S.Login() same(S.ns.Styles:Repair(Loop("square")), S.ns.Styles:Old("square"), "boucle")
end)
Test("Styles:Repair déborde la pile sur une table qui se contient elle-même quand le style est ancien ou inconnu", function()
    local S = Sim() S.Login() S.ns.Styles:Repair(Loop("modern"))
end)

Test("nombre d'icônes à virgule dans un import", function()
    local S = Sim()
    S.Login({ profiles = { Default = { style = "clean", elements = { auras = { max = 2.5 } } } } })
    local t = S.Add({ name = "A", auras = { { id = 1, icon = 5 }, { id = 2, icon = 6 }, { id = 3, icon = 7 } } })
    eq(S.Visible(S.W(t).auras.list[2]), true)
    eq(S.W(t).auras.list[3] == nil or not S.Visible(S.W(t).auras.list[3]), true, "deux au plus")
end)

Test("profils : créer, changer, supprimer", function()
    local S = Sim()
    S.Login()
    local A = S.A
    local t, changes = one(S), 0
    A:OnChange(function() changes = changes + 1 end)
    eq(A:NewProfile("  Donjon  ", "Default"), true) eq(PaperPlatesCharDB.profile, "Donjon", "espaces retirés")
    S.Target(t) A.cfg.targetScale = 1 A:SettingsChanged() changes = 1        -- la cible montre son nom
    A.cfg.elements.name.on = false A.cfg.scale = 1.5
    A:SettingsChanged()
    eq(S.Visible(S.W(t).name), false, "nom éteint") eq(S.W(t):GetScale(), 1.5)
    eq(changes, 2, "l'éditeur est prévenu")
    A:UseProfile("Default")
    eq(S.Visible(S.W(t).name), true, "l'autre profil n'a pas bougé") eq(S.Text(S.W(t).name), "Kobold") eq(S.W(t):GetScale(), 1.4)
    eq(A:UseProfile("Absent"), false) eq(PaperPlatesCharDB.profile, "Default")
    eq((A:NewProfile("Donjon")), false, "nom pris") eq((A:NewProfile("   ")), false) eq((A:NewProfile(("x"):rep(41))), false) eq((A:NewProfile(nil)), false)
    A:UseProfile("Donjon")
    eq(A:DeleteProfile("Donjon"), true) eq(PaperPlatesCharDB.profile, "Default", "retour au profil restant")
    eq(S.W(t):GetScale(), 1.4, "redessiné")
    local ok, why = A:DeleteProfile("Default")
    eq(ok, false) eq(type(why), "string") eq((A:DeleteProfile("Absent")), false)
end)

Test("changer de style : l'apparence change, l'aggro du joueur reste", function()
    local S = Sim()
    S.Login()
    S.A:ApplyStyle("clean")
    local t = one(S)
    local w = S.W(t)
    S.A.cfg.aggro.warnAt, S.A.cfg.aggro.loose, S.A.cfg.aggro.colors.bad = 70, false, { 0, 1, 1 }
    eq(w.body.metal, nil, "pas de cadre")
    eq(w.healthText._shown, true)
    S.A:ApplyStyle("forge")
    eq(S.A.cfg.aggro.warnAt, 70, "l'aggro du joueur reste") eq(S.A.cfg.style, "forge")
    eq(S.A.cfg.aggro.loose, false) eq(S.RGB(S.A.cfg.aggro.colors.bad), "0.00 1.00 1.00")
    eq(S.Visible(w.body.metal[1]), true, "cadre") eq(S.Visible(w.healthText), true)
    eq(S.Reveal((w.health:GetWidth())), 112)
    S.A:ApplyStyle("clean")
    eq(S.Visible(w.body.metal[1]), false) eq(S.Visible(w.healthText), true) eq(S.Text(w.healthText), "50%", "le choix % suit")
    eq(PaperPlatesDB.profiles.Default == S.A.cfg, true, "enregistré")
    S.A:ApplyStyle("nimporte") eq(S.A.cfg.style, "simple", "style inconnu")
    eq(S.A.cfg.aggro.edge, false, "le bord vient avec le style") eq(S.A.cfg.aggro.healthColor, true) eq(S.A.cfg.aggro.glowAt, "warn")
    S.A:ApplyStyle("square") eq(S.A.cfg.aggro.edge, false) eq(S.A.cfg.aggro.healthColor, true) eq(S.A.cfg.aggro.warnAt, 70)
end)

Test("tous les réglages du schéma, un par un, aux bornes", function()
    local S = Sim()
    S.Login()
    local A, St = S.A, S.ns.Styles
    local t = S.Add({ name = "A", hp = 40, mana = 10, quest = true, mark = 3, cast = { name = "Soin" }, auras = { { id = 1, icon = 5, stacks = 3 } } })
    S.Target(t) S.combo = 3 S.Fire("COMBO_TARGET_CHANGED")
    local n = 0
    local function try(fields, dst)
        for _, f in ipairs(fields) do
            local old = dst[f.key]
            local values = f.kind == "bool" and { not old } or f.kind == "number" and { f.min, f.max } or f.kind == "color" and { { 0, 1, 0 } } or {}
            for _, c in ipairs(f.choices or {}) do values[#values + 1] = c[1] end
            for _, v in ipairs(values) do dst[f.key] = v; A:SettingsChanged(); S.Advance(0.1); n = n + 1 end
            dst[f.key] = old
        end
    end
    try(St.SCHEMA.global, A.cfg) try(St.SCHEMA.colors, A.cfg.colors) try(St.SCHEMA.aggro, A.cfg.aggro) try(St.SCHEMA.aggroColors, A.cfg.aggro.colors)
    for key, fields in pairs(St.SCHEMA.elements) do try(fields, A.cfg.elements[key]) end
    eq(n > 120, true, "réglages essayés")
    A:SettingsChanged()
    eq(S.OursShown(t), true) eq(S.Text(S.W(t).name), "A")
end)

Test("langue choisie par le joueur", function()
    local S = Sim({ locale = "frFR" })
    S.Login({ lang = "en" })
    eq(S.ns.L["Nom"], "Name") eq(S.ns.L["clé absente"], "clé absente")
    S.missingL = {}
    S = Sim({ locale = "deDE" })
    S.Login()
    eq(S.ns.L["Nom"], "Name")
end)
