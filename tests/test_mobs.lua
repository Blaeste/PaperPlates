-- Couleurs de mobs : en donjon par groupe (boss, élite à mana, élite sans mana, petit), dehors par numéro.
local BLUE, GREEN = "0.00 0.00 1.00", "0.00 1.00 0.00"
local HOSTILE
local function start(opt, db, style)
    opt = opt or {} opt.fakeOptions = true
    local S = Sim(opt) S.Login(db) S.Old(style or "clean")
    HOSTILE = S.RGB(S.A.cfg.colors.hostile)
    return S
end
local function dungeon(opt, db, style) local S = start(opt, db, style) S.Place("party", 36, "Mortemines") return S end
local function color(S, t) return S.Color(S.W(t).health) end
local function of(S, group, ctx) return S.RGB((S.ns.Mobs:GroupColor(ctx or "i36", group))) end
local function group(S, m) local t = S.Add(m) local g, c = S.W(t).id.group, color(S, t) S.Remove(t) return g, c end
-- ce mob est du groupe, et peint de sa couleur
local function is(S, m, want, why)
    local g, c = group(S, m)
    eq(g, want, why) eq(c, want and of(S, want) or HOSTILE, (why or "") .. " couleur")
end

-- ---------------------------------------------------------------- groupes

Test("donjon : les quatre groupes", function()
    for _, opt in ipairs({ {}, { noSecrets = true } }) do
        local S = dungeon(opt)
        local seen = {}
        for _, g in ipairs(S.ns.Mobs.GROUPS) do local c = of(S, g[1]) eq(seen[c], nil, "couleurs différentes") eq(c ~= HOSTILE or g[1] == "melee", true) seen[c] = true end
        is(S, { name = "A", level = 22, rank = "elite", boss = true, mana = 5 }, "boss", "UnitIsBossMob")
        is(S, { name = "A", level = 22, rank = "worldboss" }, "boss", "worldboss")
        is(S, { name = "A", level = -1, rank = "elite" }, "boss", "niveau ??")
        is(S, { name = "A", level = 20, rank = "elite", mana = 5 }, "caster", "élite à mana")
        is(S, { name = "A", level = 20, rank = "rareelite", mana = 5 }, "caster", "rare élite à mana")
        is(S, { name = "A", level = 20, rank = "elite" }, "melee", "élite sans mana")
        is(S, { name = "A", level = 20, rank = "elite", powerType = 0 }, "melee", "type mana mais aucune mana")
        for _, rank in ipairs({ "normal", "rare", "minus", "trivial" }) do is(S, { name = "A", level = 20, rank = rank, mana = rank == "rare" and 5 or nil }, "small", rank) end
        is(S, { name = "A", level = 20, rank = "nouveau" }, nil, "rang inconnu")
    end
end)

Test("même mob à trois niveaux : même couleur ; deux mobs du même groupe aussi", function()
    local S = dungeon()
    S.ns.Mobs:SetGroup("i36", "caster", 0, 0, 1)
    for level = 17, 19 do
        local g, c = group(S, { name = "Mage", npc = 1, level = level, rank = "elite", mana = 9 }) eq(g, "caster") eq(c, BLUE, "niveau " .. level)
    end
    local _, c = group(S, { name = "Autre", npc = 2, level = 21, rank = "elite", mana = 1 }) eq(c, BLUE)
end)

Test("boss1 à boss5 : un simple élite devient boss à l'engagement, y compris arrivé après, et pas son remplaçant", function()
    for n = 1, 5 do
        local S = dungeon()
        local m = { name = "Chef", level = 21, rank = "elite" }
        local t, other = S.Add(m), S.Add({ name = "Garde", level = 20, rank = "elite" })
        eq(color(S, t), of(S, "melee"), "avant le combat : simple élite (limite connue)")
        S.Combat(true) S.bosses[n] = m S.Fire("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
        eq(color(S, t), of(S, "boss"), "boss" .. n) eq(color(S, other), of(S, "melee"), "pas les autres")
        S.UnitEvent(t, "UNIT_LEVEL") S.UnitEvent(t, "UNIT_NAME_UPDATE") eq(color(S, t), of(S, "boss"), "relu : toujours boss")
        S.Old("clean") eq(color(S, t), of(S, "boss"), "réglage changé")
        local plate = S.plates[t]
        S.Remove(t)
        local small = S.Add({ name = "Petit", level = 20, rank = "elite" }, { plate = plate }) S.UnitEvent(small, "UNIT_LEVEL") eq(color(S, small), of(S, "melee"), "plaque reprise par un autre")
        t = S.Add(m) eq(color(S, t), of(S, "boss"), "revenu à l'écran pendant le combat")
        S.bosses = {} S.Remove(t) t = S.Add(m) eq(color(S, t), of(S, "melee"), "rencontre finie")
    end
end)

Test("boss déjà engagé au /reload", function()
    local S = Sim() S.Load()
    local m = { name = "Chef", level = 21, rank = "elite" }
    S.place, S.instance, S.zone, S.combat, S.bosses = "party", 36, "Mortemines", true, { m }
    local t = S.Add(m)
    S.Fire("ADDON_LOADED", "PaperPlates") S.Fire("PLAYER_LOGIN") S.Fire("PLAYER_ENTERING_WORLD") S.Advance(0.1)
    eq(S.W(t).id.group, "boss")
end)

Test("engagement du boss pendant que l'addon est coupé : après /pp on, le boss reste une simple élite", function()
    local S = dungeon()
    local m = { name = "Chef", level = 21, rank = "elite" }
    local t = S.Add(m)
    S.Slash("off") S.bosses[1] = m S.Fire("INSTANCE_ENCOUNTER_ENGAGE_UNIT") S.Slash("on") S.Advance(0.1)
    eq(S.W(t).id.group, "boss")
end)

Test("rang, niveau ou mana secrets : pas de groupe inventé", function()
    local elite = { name = "A", level = 20, rank = "elite", mana = 5 }
    is(dungeon({ secretAPI = { UnitClassification = true } }), elite, nil, "rang secret")
    is(dungeon({ secretAPI = { UnitPowerType = true } }), elite, nil, "type de ressource secret")
    is(dungeon({ secretAPI = { UnitPowerType = true } }), { name = "B", rank = "normal" }, "small", "petit : la mana ne compte pas")
    is(dungeon({ secretAPI = { UnitLevel = true } }), elite, "caster", "niveau secret : le rang suffit")
    is(dungeon({ secretAPI = { UnitIsBossMob = true } }), elite, "caster")
    is(dungeon({ secretAPI = { UnitClassification = true, UnitLevel = true, UnitIsBossMob = true } }), elite, nil, "tout secret")
    is(dungeon({ absent = { UnitClassification = true } }), elite, nil, "fonction absente")
end)

Test("un mob change de rang ou perd sa mana : le groupe suit", function()
    local S = dungeon()
    local m = { name = "A", level = 20, rank = "elite", mana = 5 }
    local t = S.Add(m) eq(color(S, t), of(S, "caster"))
    m.powerType = 1 S.UnitEvent(t, "UNIT_DISPLAYPOWER") eq(color(S, t), of(S, "melee"), "plus de mana")
    m.rank = "normal" S.UnitEvent(t, "UNIT_CLASSIFICATION_CHANGED") eq(color(S, t), of(S, "small"))
    m.level = -1 S.UnitEvent(t, "UNIT_LEVEL") eq(color(S, t), of(S, "boss"))
end)

Test("couleur propre à un donjon, commune aux autres, retour", function()
    local S = dungeon()
    local M = S.ns.Mobs
    local mage = { name = "Mage", level = 20, rank = "elite", mana = 5 }
    local first = of(S, "caster")
    local t = S.Add(mage)
    M:SetGroup("i36", "caster", 0, 0, 1) eq(color(S, t), BLUE, "tout de suite") eq(select(2, M:GroupColor("i36", "caster")), true) eq(select(2, M:GroupColor("i43", "caster")), false)
    M:SetGroup("default", "caster", 0, 1, 0) eq(color(S, t), BLUE, "le donjon garde la sienne") eq(S.RGB(M:GroupColor("i43", "caster")), GREEN)
    S.Remove(t) S.Place("party", 43, "Lamentations") t = S.Add(mage) eq(color(S, t), GREEN, "autre donjon : commune")
    S.Remove(t) S.Place("party", 36, "Mortemines") t = S.Add(mage) eq(color(S, t), BLUE, "de retour")
    M:SetGroup("i36", "caster") eq(color(S, t), GREEN, "revenu à la commune") eq(PaperPlatesDB.groups.i36, nil, "rien ne traîne")
    M:SetGroup("default", "caster") eq(color(S, t), first, "revenu à l'origine") eq(next(PaperPlatesDB.groups), nil)
    M:SetGroup("i36", "dieu", 1, 1, 1) M:SetGroup(nil, "boss", 1, 1, 1) eq(next(PaperPlatesDB.groups), nil, "groupe ou lieu inconnu")
end)

Test("les couleurs de groupe ne servent qu'en donjon, raid ou scénario ; jamais à un joueur", function()
    local S = start()
    local _, c = group(S, { name = "A", rank = "elite", mana = 5 }) eq(c, HOSTILE, "dehors")
    for _, place in ipairs({ "party", "raid", "scenario" }) do
        S.Place(place, 36, "x") _, c = group(S, { name = "A", rank = "elite", mana = 5 }) eq(c, of(S, "caster"), place)
    end
    local g g, c = group(S, { name = "Horde", player = true, class = "ROGUE", level = -1 }) eq(g, nil) eq(c, "1.00 0.96 0.41")
    S.Place("pvp", 30, "Alterac") _, c = group(S, { name = "A", rank = "elite", mana = 5 }) eq(c, HOSTILE, "champ de bataille")
end)

-- ---------------------------------------------------------------- dehors

Test("dehors : ce mob exact seulement", function()
    local S = start()
    local a, b = S.Add({ name = "Kobold", npc = 40 }), S.Add({ name = "Loup", npc = 41 })
    S.mouse = S.units[a]
    local pick = S.ns.Mobs:Pick()
    eq(pick.exactKey, "n40") eq(pick.name, "Kobold") eq(pick.unit, "mouseover") eq(pick.ctx, "world") eq(pick.inInstance, false)
    S.ns.Mobs:Set(pick.ctx, pick.exactKey, 0, 1, 0) eq(color(S, a), GREEN) eq(color(S, b), HOSTILE)
    eq(color(S, (S.Add({ name = "Kobold", npc = 40, level = 9 }))), GREEN, "autre niveau")
    S.ns.Mobs:Clear("world", "n40") eq(color(S, a), HOSTILE) eq(PaperPlatesDB.mobs.world, nil, "lieu vide oublié")
end)

Test("donjon où l'identité se lit : la couleur exacte du dehors ne s'y mélange pas", function()
    local S = dungeon({ identityCombat = true }, { mobs = { world = { n639 = { 0, 0, 1 } } } })
    is(S, { name = "Chef", npc = 639, level = 20, rank = "elite" }, "melee")
end)

Test("numéro lu par le GUID si UnitCreatureID manque", function()
    local S = start({ absent = { UnitCreatureID = true } })
    S.target = { name = "Kobold", npc = 40 } eq(S.ns.Mobs:Pick().exactKey, "n40")
end)

Test("dehors, identité cachée : pas de couleur, une explication ; en donjon Pick donne le groupe", function()
    local S = start({ identityAlways = true })
    S.target = { name = "A" }
    local pick, why = S.ns.Mobs:Pick() eq(pick, nil) eq(why:find("cache", 1, true) ~= nil, true)
    S = dungeon() S.Target((S.Add({ name = "Mage", rank = "elite", mana = 4 })))
    pick = S.ns.Mobs:Pick() eq(pick.exactKey, nil, "numéro secret") eq(pick.name, nil, "nom secret") eq(pick.id.group, "caster") eq(pick.ctx, "i36") eq(pick.zone, "Mortemines") eq(pick.inInstance, true)
end)

Test("Pick : souris d'abord, puis cible ; jamais un joueur ni un allié", function()
    local S = start()
    local M = S.ns.Mobs
    local pick, why = M:Pick() eq(pick, nil) eq(type(why), "string")
    S.target = { name = "Cible", npc = 2 } eq(M:Pick().exactKey, "n2") S.mouse = { name = "Souris", npc = 1 } eq(M:Pick().exactKey, "n1")
    S.mouse = { name = "Garde", friend = true } eq(M:Pick().exactKey, "n2") S.mouse = { name = "Horde", player = true } eq(M:Pick().exactKey, "n2")
    S.target = { name = "Horde", player = true } eq(M:Pick(), nil)
end)

Test("joueur ennemi : jamais une couleur de mob", function()
    local S = start(nil, { mobs = { world = { n1 = { 0, 0, 1 } } } })
    local t = S.Add({ name = "Horde", player = true, class = "ROGUE" }) eq(S.W(t).id.exact, nil) eq(color(S, t), "1.00 0.96 0.41")
end)

-- ---------------------------------------------------------------- la touche « un mob »

Test("touche en donjon : cycle, survit à un réglage et à un style, disparaît avec la plaque", function()
    for _, style in ipairs({ "simple", "square", "column", "block", "clean", "forge" }) do
        local S = dungeon(nil, nil, style)
        local m = { name = "A", level = 20, rank = "elite" }
        local a, b = S.Add(m), S.Add({ name = "B", level = 20, rank = "elite" })
        local function look(t) local w = S.W(t) return S.Color(S.A.cfg.mobOn == "group" and w.group.bg or w.health) end
        local plain, seen, n = look(a), {}, 0
        eq(plain, of(S, "melee"), style)
        S.mouse = m
        repeat
            PaperPlates_OpenMobPanel()
            local c = look(a)
            if c == plain then break end
            eq(seen[c], nil, "couleur déjà passée") seen[c] = true n = n + 1
        until n > 20
        eq(n >= 3 and n <= 20, true, "couleurs proposées : " .. n) eq(look(b), plain, "le voisin ne bouge pas") eq(S.asked, nil, "aucun panneau en donjon")
        S.mouse = nil S.Target(a) eq(S.ns.Engine:Paint(), true, "la cible, si rien sous la souris")
        local painted = look(a) eq(painted ~= plain, true)
        S.A.cfg.scale = 1.3 S.A:SettingsChanged() eq(look(a), painted, "réglage changé")
        S.UnitEvent(a, "UNIT_NAME_UPDATE") S.UnitEvent(a, "UNIT_FLAGS") S.Combat(true) S.Advance(1) eq(look(a), painted, "combat")
        for _, other in ipairs(S.STYLES) do S.A:ApplyStyle(other) eq(look(a), painted, "passé en " .. other) end
        S.Old(style)
        local plate = S.plates[a]
        S.Remove(a)
        S.Combat(false)
        eq(look((S.Add({ name = "C", level = 20, rank = "elite", combat = false }, { plate = plate }))), plain, "la plaque suivante est neuve")
        eq(look((S.Add(m))), plain, "le même mob revenu n'est plus peint")
        eq(#S.chat, 0)
    end
end)

Test("touche : rien sous la souris, allié, joueur : un message ; dehors : le panneau", function()
    local S = dungeon()
    PaperPlates_OpenMobPanel() eq(#S.chat, 1)
    S.mouse = { name = "Garde", friend = true } S.Add(S.mouse) PaperPlates_OpenMobPanel() eq(#S.chat, 2)
    S.mouse = { name = "Horde", player = true } local p = S.Add(S.mouse) PaperPlates_OpenMobPanel() eq(#S.chat, 3) eq(S.W(p).paint, nil)
    S.Slash("off") eq(S.ns.Engine:Paint(), false, "addon coupé")
    S = start() S.mouse = { name = "Kobold", npc = 40 } S.Add(S.mouse) PaperPlates_OpenMobPanel()
    eq(S.asked[1][1], "OpenMob") eq(S.asked[1][2].exactKey, "n40")
end)

Test("mob peint : l'alerte d'aggro passe quand même devant", function()
    local S = dungeon()
    S.Group("party", 5, { party1 = "TANK" }) S.Combat(true)
    local m = { name = "A", rank = "elite", combat = true, threat = { player = { state = 0, scaled = 10 } } }
    local t = S.Add(m) S.mouse = m S.ns.Engine:Paint() S.Advance(0.3) local painted = color(S, t)
    eq(painted ~= of(S, "melee"), true)
    m.threat.player.state = 3 S.Advance(1) eq(color(S, t), S.RGB(S.A.cfg.aggro.colors.bad))
    m.threat.player.state = 0 S.Advance(1) eq(color(S, t), painted, "revenue")
end)

-- ---------------------------------------------------------------- mobs appris dehors

local function seen(S, map) return S.ns.Mobs:Seen(map or 1429) end
local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end

Test("Learn : dehors et hors combat, une fois par sorte", function()
    local S = start()
    S.Add({ name = "Kobold", npc = 40, level = 6, rank = "elite", mana = 5 }) S.Add({ name = "Kobold", npc = 40, level = 8 })
    local e = seen(S)[40] eq(e.name, "Kobold") eq(e.level, 6) eq(e.rank, "elite") eq(e.mana, true) eq(count(seen(S)), 1)
    S.Combat(true) S.Add({ name = "Loup", npc = 41 }) eq(seen(S)[41], nil, "pas en combat")
    S.Combat(false) S.Add({ name = "Loup", npc = 41 }) eq(seen(S)[41].name, "Loup")
    S.map = 1430 S.Fire("ZONE_CHANGED_NEW_AREA") S.Add({ name = "Ours", npc = 42 }) eq(seen(S, 1430)[42].name, "Ours") eq(seen(S)[42], nil, "l'autre carte")
    S.Place("party", 36, "Mortemines") S.Add({ name = "Boss", npc = 43 })
    for _, list in pairs(PaperPlatesDB.seen) do eq(list[43], nil, "jamais en donjon") end
    S = start({ noSecrets = true }) S.Place("party", 36, "Mortemines") S.Add({ name = "Boss", npc = 43 }) eq(next(PaperPlatesDB.seen), nil, "donjon, identité lisible")
end)

Test("Learn : jamais un joueur, un familier, un allié", function()
    local S = start()
    S.Add({ name = "Horde", npc = 1, player = true }) S.Add({ name = "Crocs", npc = 2, pet = true }) S.Add({ name = "Garde", npc = 3, friend = true })
    eq(next(PaperPlatesDB.seen), nil)
end)

Test("Learn : jamais un secret, fonctions absentes ou muettes", function()
    for _, name in ipairs({ "UnitName", "UnitCreatureID", "C_Map.GetBestMapForUnit", "UnitGUID", "UnitLevel", "UnitClassification", "UnitPowerType", "UnitIsPlayer" }) do
        for _, how in ipairs({ "secretAPI", "absent", "broken" }) do
            local S = start({ [how] = { [name] = true } })
            S.Add({ name = "Kobold", npc = 40, mana = 5 }) eq(S.FindSecret(), nil, how .. " " .. name)
            if name == "UnitName" or name:find("Map") then eq(next(PaperPlatesDB.seen), nil, how .. " " .. name) end
        end
    end
    local S = start({ identityAlways = true }) S.Add({ name = "Kobold", npc = 40 }) eq(next(PaperPlatesDB.seen), nil, "identité cachée")
end)

Test("Learn : si le jeu ne dit pas si le mob est à un joueur (secret, absent, en panne), un familier est appris", function()
    for _, how in ipairs({ "secretAPI", "absent", "broken" }) do
        local S = start({ [how] = { UnitPlayerControlled = true } })
        S.Add({ name = "Crocs", npc = 2, pet = true }) eq(next(PaperPlatesDB.seen), nil, how)
    end
end)

Test("Learn : carte pas encore connue juste après le chargement, jamais redemandée avant le prochain changement de zone", function()
    local S = Sim() S.map = nil S.Login() S.Add({ name = "Kobold", npc = 40 })
    S.map = 1429 S.Advance(5) S.Add({ name = "Loup", npc = 41 })
    eq(count(seen(S)), 1, "mobs appris")
end)

Test("Learn : bornes (300 mobs par carte, 80 cartes)", function()
    local S = start()
    for i = 1, 310 do S.Remove((S.Add({ name = "M" .. i, npc = i }))) end
    eq(count(seen(S)), 300)
    for i = 1, 90 do S.map = 2000 + i S.Fire("ZONE_CHANGED_NEW_AREA") S.Remove((S.Add({ name = "M", npc = 5 }))) end
    eq(count(PaperPlatesDB.seen), 80) eq(count(seen(S)), 300, "les anciennes restent")
end)

-- ---------------------------------------------------------------- réparation

Test("Sanitize : ne garde que le propre", function()
    local S = start()
    local M = S.ns.Mobs
    local nan = 0 / 0
    local got = M:Sanitize({
        world = { n1 = { 2, -1, 0.5, level = 5, name = "A|cffff0000B\n" .. ("x"):rep(100), rank = "dieu", mana = "oui", zone = 4 }, n2 = { 1, 1 }, ["n3x"] = { 1, 1, 1 }, [4] = { 1, 1, 1 },
            ["p:20:elite:-"] = { 0, 0, 1, rank = "elite", mana = false, level = 20 }, n5 = { nan, 1, 1 }, n6 = { 0, 0, 1, rank = "elite", mana = false } },
        i36 = { n1 = { 1, 1, 1 } }, ["i36x"] = { n1 = { 1, 1, 1 } }, [3] = {}, ["monde"] = { n1 = { 1, 1, 1 } }, i43 = "x" })
    eq(got.world.n1[1], 1) eq(got.world.n1[2], 0) eq(got.world.n1.rank, nil) eq(got.world.n1.mana, nil) eq(got.world.n1.zone, nil)
    eq(#got.world.n1.name <= 60 and got.world.n1.name:find("[|%c]") == nil, true, "nom nettoyé")
    eq(got.world.n2, nil) eq(got.world.n3x, nil) eq(got.world[4], nil) eq(got.world["p:20:elite:-"], nil, "profil de la 0.1.0 écarté") eq(got.world.n6.mana, false, "sans mana gardé")
    for k in pairs(got) do eq(k, "world", "les couleurs exactes ne servent que dehors") end
    eq(next(M:Sanitize(5)), nil)
    PaperPlatesDB.mobs = got eq(#M:List("world") >= 2, true) eq(M:Contexts()[1], "world")
    for _, e in ipairs(M:List("world")) do eq(type(M:Describe(e.entry)), "string") end
end)

Test("groupes et mobs appris abîmés dans la base", function()
    local nan = 0 / 0
    local S = start(nil, {
        groups = { default = { boss = { 5, -1, 0.5 }, caster = "x", dieu = { 1, 1, 1 } }, i36 = { melee = { 0, 0, 1 }, small = { 1 } }, world = { boss = { 1, 1, 1 } }, [4] = {}, i43 = 5, i44 = { boss = { nan, 0, 0 } } },
        seen = { [1429] = { [40] = { name = "Ko|bold", level = 1e9, rank = "dieu", mana = "oui" }, x = { name = "A" }, [41] = { level = 4 }, [42] = 5 }, ["1430"] = { [1] = { name = "A" } }, [1431] = 3, [1432] = {} } })
    local g = PaperPlatesDB.groups
    eq(S.RGB(g.default.boss), "1.00 0.00 0.50") eq(g.default.caster, nil) eq(g.default.dieu, nil) eq(S.RGB(g.i36.melee), BLUE) eq(g.i36.small, nil) eq(g.world, nil) eq(g[4], nil) eq(g.i43, nil)
    local e = PaperPlatesDB.seen[1429] eq(e[40].name, "Kobold") eq(e[40].level, nil) eq(e[40].rank, nil) eq(e[40].mana, nil) eq(e.x, nil) eq(e[41], nil) eq(e[42], nil)
    for k in pairs(PaperPlatesDB.seen) do eq(k, 1429) end
    S.Place("raid", 36, "x") for _, r in ipairs({ "elite", "normal", "worldboss" }) do group(S, { name = "A", rank = r }) end
    S = start(nil, { groups = 4, seen = "x" }) eq(type(PaperPlatesDB.groups), "table") eq(type(PaperPlatesDB.seen), "table")
end)

Test("Describe", function()
    local S = start({ locale = "enUS" })
    local M = S.ns.Mobs
    eq(M:Describe({ level = 24, rank = "elite", mana = true }), "Level 24, Elite, with mana") eq(M:Describe({ level = -1, rank = "boss" }), "Level ??, Boss") eq(M:Describe({ name = "Bob" }), "Bob") M:Describe({})
end)

Test("barre de mana coupée : le groupe suit quand même la mana", function()
    local S = dungeon()
    S.A.cfg.elements.power.on = false S.A:SettingsChanged()
    local m = { name = "A", level = 20, rank = "elite" }
    local t = S.Add(m) eq(S.W(t).id.group, "melee")
    m.mana, m.maxMana = 5, 9 S.UnitEvent(t, "UNIT_DISPLAYPOWER") eq(S.W(t).id.group, "caster")
end)
