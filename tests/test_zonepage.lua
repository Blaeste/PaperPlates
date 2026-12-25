-- L'onglet Zone : groupes en donjon, mobs par nom dehors. Avec une fausse liste, puis avec le vrai Zone.lua, sans Questie.
local names = { [36] = "The Deadmines", [389] = "Ragefire Chasm" }
local function start(fake, opt, db)
    opt = opt or {}
    opt.locale = opt.locale or "enUS"
    local S = Sim(opt)
    GetRealZoneText = function(id) if not id then return "Westfall" end return names[id] or "" end
    for _, k in ipairs({ "GetLibQuestieDB", "UNKNOWNOBJECT", "RETRIEVING_DATA", "UnitFactionGroup", "debugprofilestop", "C_Map" }) do S.allowMissing[k] = true end
    local real = S.LoadFile
    S.LoadFile = function(rel, ns)
        if rel:find("^PaperPlates_Options") then S.O = ns end
        return real(rel, ns)
    end
    S.Login(db)
    S.mouseX, S.mouseY = 900, 500
    S.Slash("") S.Slash("")                       -- charge l'éditeur
    if fake then
        S.loads, S.cancels = {}, 0
        S.O.Zone.Load = function(_, ctx, map, fn) S.loads[#S.loads + 1] = { ctx = ctx, map = map, fn = fn } end
        S.O.Zone.Cancel = function() S.cancels = S.cancels + 1 end
    end
    return S
end
local function lists(more)
    local t = { groups = { boss = {}, caster = {}, melee = {}, small = {} }, unsure = {}, mobs = {}, source = { installed = true } }
    for k, v in pairs(more or {}) do t[k] = v end
    return t
end
local function win() return PaperPlatesOptionsFrame end
local function button(S, text)
    for _, b in ipairs(S.Buttons(win())) do
        if b.label and S.Text(b.label) == S.ns.L[text] then return b end
    end
end
local function press(S, text) S.UserClick(button(S, text) or error("bouton introuvable : " .. text, 2)) end
local function row(S, key, value)
    for _, b in ipairs(S.Buttons(win())) do if rawget(b, key) == value then return b end end
end
local function mobRow(S, id)
    for _, b in ipairs(S.Buttons(win())) do if rawget(b, "mob") and b.mob.id == id then return b end end
end
local function shows(S, text)
    local hit = false
    local function walk(f)
        if not f._shown then return end
        for _, x in ipairs(f._regions) do if x._kind == "FontString" and x._shown and S.Text(x):find(text, 1, true) then hit = true end end
        for _, k in ipairs(f._kids) do walk(k) end
    end
    walk(win())
    return hit
end
local function pickPlace(S, text)
    S.UserClick(row(S, "label", S.where) or error("lieu"))
    for _ = 1, 20 do                              -- la liste est longue : on la fait défiler
        local box
        for _, f in ipairs(S.frames) do
            if rawget(f, "value") ~= nil and S.Visible(f) then
                if S.Text(f.text) == text then S.UserClick(f) return end
                box = f._parent
            end
        end
        S.Script(box, "OnMouseWheel", -1)
    end
    error("lieu introuvable : " .. text, 2)
end
local function findWhere(S, text)
    for _, b in ipairs(S.Buttons(win())) do if b.label and S.Text(b.label) == text then S.where = b.label return true end end
end

Test("donjon : attente, groupes, couleur aussitôt sur la plaque, retour à la couleur commune", function()
    local S = start(true)
    S.Place("party", 36, "Les Mortemines")
    local t = S.Add({ name = "Mage", rank = "elite", level = 19, mana = 50 })
    S.Slash("zone")
    eq(#S.loads, 1) eq(S.loads[1].ctx, "i36") eq(S.loads[1].map, nil)
    eq(shows(S, "Getting the list ready"), true, "attente")
    S.loads[1].fn(lists({ groups = { boss = { { id = 1, name = "Edwin" } }, caster = { { id = 2, name = "Defias Wizard", min = 18, max = 19, rank = "elite" } }, melee = {}, small = {} } }))
    eq(shows(S, "Edwin"), true) eq(shows(S, "18-19+"), false, "liste du groupe choisi seulement")
    eq(row(S, "key", "unsure"), nil, "pas de groupe « pas sûr » vide")
    S.UserClick(row(S, "key", "caster"))
    eq(shows(S, "18-19+"), true)
    local before = S.Color(S.W(t).health)
    press(S, "Autre couleur") S.PickColor(0.1, 0.9, 0.3)
    eq(PaperPlatesDB.groups.i36.caster[2], 0.9, "pour ce donjon")
    eq(PaperPlatesDB.groups.default, nil)
    eq(S.Color(S.W(t).health) ~= before, true, "la vraie plaque change")
    press(S, "Couleur commune")
    eq(PaperPlatesDB.groups.i36, nil) eq(S.Color(S.W(t).health), before)
    eq(button(S, "Couleur commune")._enabled, false, "plus rien à enlever")
end)

Test("pour tous les donjons : se voit aussi ici, puis couleur d'origine", function()
    local S = start(true, nil, { groups = { i36 = { boss = { 0, 0, 1 } }, i389 = { boss = { 0, 1, 1 } } } })
    S.Place("party", 36, "Les Mortemines")
    local t = S.Add({ name = "Chef", rank = "worldboss", level = 20 })
    S.Slash("zone") S.loads[1].fn(lists())
    press(S, "Pour tous les donjons")
    press(S, "Autre couleur") S.PickColor(1, 0, 0)
    eq(PaperPlatesDB.groups.default.boss[1], 1) eq(PaperPlatesDB.groups.i36, nil, "la couleur propre ne la cache pas")
    eq(PaperPlatesDB.groups.i389.boss[2], 1, "les autres donjons gardent la leur")
    eq((S.ns.Mobs:GroupColor("i36", "boss"))[1], 1)
    eq(S.W(t).barR, 1)
    press(S, "Couleur d'origine")
    eq(PaperPlatesDB.groups.default, nil)
end)

Test("groupe pas sûr : 40 noms, une explication, pas de couleur", function()
    local S = start(true)
    S.Place("party", 2970, "Nouveau donjon")
    S.Slash("zone")
    local unsure = {}
    for i = 1, 40 do unsure[i] = { id = i, name = "Garde " .. i, rank = "elite" } end
    S.loads[1].fn(lists({ unsure = unsure }))
    S.UserClick(row(S, "key", "unsure"))
    eq(shows(S, "Nothing to set"), true) eq(button(S, "Autre couleur"), nil) eq(button(S, "Pour ce donjon"), nil)
    S.UserClick(row(S, "key", "small"))
    eq(button(S, "Pour ce donjon") ~= nil, true)
end)

Test("dehors : chercher, colorer tous les numéros d'un nom, enlever", function()
    local S = start(true)
    S.map = 1436
    S.Place("none", nil, nil)
    local a = S.Add({ name = "Kobold", npc = 41 })
    S.Slash("zone")
    eq(S.loads[1].ctx, "world") eq(S.loads[1].map, S.ns.Mobs:MapID())
    S.loads[1].fn(lists({ mobs = { { id = 40, ids = { 40, 41 }, name = "Kobold", min = 5, max = 7, rank = "normal", mana = false }, { id = 50, name = "Wolf" } } }))
    eq(button(S, "Autre couleur"), nil, "rien de choisi")
    local search
    for _, f in ipairs(S.frames) do if f._kind == "EditBox" and S.Visible(f) then search = f end end
    S.UserType(search, "wOl") eq(mobRow(S, 40), nil) eq(mobRow(S, 50) ~= nil, true)
    S.UserType(search, "zz") eq(shows(S, "No mob with that name"), true)
    S.UserType(search, "")
    S.UserClick(mobRow(S, 40))
    press(S, "Autre couleur") S.PickColor(0.2, 0.3, 0.9)
    local w = PaperPlatesDB.mobs.world
    eq(w.n40[3], 0.9) eq(w.n41[3], 0.9, "les deux numéros") eq(w.n40.name, "Kobold") eq(w.n40.level, 7) eq(w.n40.zone, "Westfall")
    eq(S.W(a).barB, 0.9, "la vraie plaque")
    S.UserClick(mobRow(S, 50)) S.UserClick(mobRow(S, 40))
    press(S, "Enlever la couleur")
    eq(PaperPlatesDB.mobs.world, nil)
end)

Test("le sélecteur reste ouvert pendant qu'on choisit un autre mob : la couleur va au premier", function()
    local S = start(true)
    S.Slash("zone")
    S.loads[1].fn(lists({ mobs = { { id = 40, name = "Kobold" }, { id = 50, name = "Wolf" } } }))
    S.UserClick(mobRow(S, 40)) press(S, "Autre couleur")
    S.UserClick(mobRow(S, 50))
    S.PickColor(0, 0, 1)
    eq(PaperPlatesDB.mobs.world.n40[3], 1) eq(PaperPlatesDB.mobs.world.n50, nil)
end)

Test("préparer un donjon depuis dehors ; noms du jeu ; mes mobs colorés", function()
    local S = start(true, nil, { mobs = { world = { n7 = { 1, 0, 0, name = "Hogger", level = 11, rank = "elite" } } } })
    S.Slash("zone")
    S.loads[1].fn(lists())
    eq(findWhere(S, "Here: Westfall"), true)
    pickPlace(S, "The Deadmines")
    eq(S.loads[2].ctx, "i36") eq(button(S, "Pour ce donjon") ~= nil, true)
    S.loads[1].fn(lists({ mobs = { { id = 1, name = "Trop tard" } } }))
    eq(shows(S, "Trop tard"), false, "ancienne réponse ignorée")
    S.loads[2].fn(lists({ source = { installed = false } }))
    eq(shows(S, "Install Questie"), true)
    press(S, "Autre couleur") S.PickColor(0, 1, 0)
    eq(PaperPlatesDB.groups.i36.boss[2], 1, "avant d'y entrer")
    pickPlace(S, "Dungeon #43")
    pickPlace(S, "All my colored mobs")
    eq(mobRow(S, 7) ~= nil, true)
    S.UserClick(mobRow(S, 7)) press(S, "Enlever la couleur")
    eq(PaperPlatesDB.mobs.world, nil)
end)

Test("fermer annule le travail, changer de zone recharge, et rien n'écoute une fois fermé", function()
    local S = start(true)
    S.Slash("zone")
    local n = S.cancels
    S.Place("party", 36, "Les Mortemines") S.Advance(0.2)
    eq(S.loads[#S.loads].ctx, "i36", "la page suit le joueur")
    win():Hide()
    eq(S.cancels > n, true, "annulé")
    n = #S.loads
    S.Place("none", nil, nil) S.Advance(0.2)
    eq(#S.loads, n, "fermée : plus rien")
    S.Slash("zone")
    eq(S.loads[#S.loads].ctx, "world")
end)

Test("la touche : son nom, ou comment la choisir", function()
    local S = start(true)
    S.binding = "F6"
    S.Slash("zone") S.loads[1].fn(lists())
    eq(shows(S, "F6 key: opens"), true)
    S.binding = nil
    S.Slash("") S.Place("party", 36, "Les Mortemines") S.Slash("")
    eq(shows(S, "/pp mob colors a single mob"), true)
end)

for _, lang in ipairs({ "frFR", "enUS" }) do
    Test("avec le vrai Zone.lua, sans Questie, " .. lang, function()
        local S = start(false, { locale = lang }, { seen = { [1436] = { [40] = { name = "Kobold", level = 7, rank = "normal" } } } })
        S.map = 1436
        S.Place("none", nil, nil)
        S.Slash("zone") S.Advance(3)
        eq(shows(S, "Questie"), true)
        if S.ns.Mobs:MapID() == 1436 then eq(mobRow(S, 40) ~= nil, true, "mob appris") end
        S.Slash("") S.Place("party", 36, "Les Mortemines") S.Slash("") S.Advance(3)
        eq(shows(S, "VanCleef"), true, "nos faits")
        S.Slash("")
        S.Advance(0.5) S.ResetCounters() S.Advance(1)
        eq(S.nUpdates, 0)
    end)
end

Test("sans GetRealZoneText : le nom donné par le noyau", function()
    local S = start(true)
    GetRealZoneText = nil S.allowMissing.GetRealZoneText = true
    S.Slash("zone")
    eq(findWhere(S, "Here: Outdoors"), true)
end)

Test("recherche : accents et majuscules", function()
    local S = start(true)
    S.Slash("zone")
    S.loads[#S.loads].fn(lists({ mobs = { { id = 5, name = "Écorcheur" }, { id = 6, name = "Loup" } } }))
    local box
    for _, f in ipairs(S.frames) do if f._kind == "EditBox" and S.Visible(f) then box = box or f end end
    S.UserType(box, "écorch")
    eq(mobRow(S, 5) ~= nil and S.Visible(mobRow(S, 5)), true, "trouvé") eq(shows(S, "Loup"), false, "écarté")
end)

Test("Questie est là mais ne connaît rien ici : on ne propose pas de l'installer", function()
    for installed, want in pairs({ [true] = false, [false] = true }) do
        local S = start(true)
        S.Slash("zone")
        S.loads[#S.loads].fn(lists({ source = { installed = installed, questie = false } }))
        eq(shows(S, "Questie"), want)
    end
end)
