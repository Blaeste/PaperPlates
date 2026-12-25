-- Relevé des lectures secrètes et commandes /pp.
local function start(opt, db) local S = Sim(opt) S.Login(db) return S end
local function line(text, from, what)
    local s, d = text:match(from:gsub("%p", "%%%0") .. " %(%d+%).-\n" .. what:gsub("%p", "%%%0") .. " : secret (%d+), lisible (%d+)")
    return tonumber(s), tonumber(d)
end

Test("relevé hors combat puis en combat, sans aucun nom", function()
    local S = start({ locale = "enUS" })
    S.Group("party", 5, { party1 = "TANK" })
    S.Place("party", 36, "Mortemines")
    for i = 1, 3 do S.Add({ name = "Zorglub" .. i, npc = 600 + i, level = 18, rank = "elite", mana = 5, quest = true, tip = { { type = 8, text = "Zorglub 1/2" } }, threat = { player = { state = 1, scaled = 5 } },
        auras = { { id = 1, icon = 5 } } }) end
    S.Target(S.Add({ name = "Hordeux", player = true }))
    S.Slash("diag") S.Advance(7) S.Combat(true) S.Advance(7)
    local r = S.ns.Diag:Report()
    local s, d = line(r, "== i36 | hors combat", "UnitName") eq(s > 0 and d == 0, true, "nom secret en donjon")
    s, d = line(r, "== i36 | combat", "UnitLevel") eq(s == 0 and d > 0, true, "niveau lisible")
    s = line(r, "== i36 | combat", "UnitThreatSituation") eq(s, 0) s = line(r, "== i36 | combat", "UnitDetailedThreat(%)") eq(s > 0, true)
    for _, name in ipairs({ "Zorglub", "Hordeux", "Moimême", "Compagnon", "Mortemines" }) do
        eq(r:find(name, 1, true), nil, "nom dans le rapport : " .. name)
        local function walk(t) for k, v in pairs(t) do if type(v) == "table" then walk(v) else eq(tostring(k):find(name, 1, true) or tostring(v):find(name, 1, true), nil, "nom gardé") end end end
        walk(PaperPlatesDB.diag)
    end
    eq(r:find("groupe caster : vu", 1, true) ~= nil, true) eq(r:find("groupe melee", 1, true), nil, "un seul groupe")
end)

Test("dehors : numéros comptés, pas de nom ; arrêt, effacement, reprise après /reload", function()
    local S = start()
    S.Add({ name = "Zorglub", npc = 40 }) S.Add({ name = "Zorglub", npc = 41 })
    S.Slash("diag") S.Slash("diag") S.Advance(4)
    local r = S.ns.Diag:Report() eq(r:find("mobs différents connus 2", 1, true) ~= nil, true) eq(r:find("Zorglub", 1, true), nil)
    S.Slash("diag stop") S.ResetCounters() S.Advance(10) eq(S.calls.UnitSex, nil, "arrêté")
    S.Slash("diag") S.Slash("diag clear") eq(next(PaperPlatesDB.diag.places), nil) eq(PaperPlatesDB.diag.on, true, "continue")
    S = start(nil, PaperPlatesDB) S.Add({ name = "A" }) S.Advance(4) eq(S.calls.UnitSex > 0, true, "repris")
end)

Test("relevé abîmé dans la base", function()
    for _, d in ipairs({ 4, { on = true, places = 3 }, { on = true } }) do
        local S = start(nil, { diag = d }) S.Add({ name = "A" }) S.Advance(4) S.ns.Diag:Report()
    end
end)

Test("un lieu abîmé dans diag.places (table sans reads, ou texte) lève une erreur dans le relevé", function()
    local S = start(nil, { diag = { on = true, places = { ["world | hors combat"] = {} } } })
    S.Add({ name = "A" }) S.Advance(4) S.ns.Diag:Report()
    for _, bad in ipairs({ { reads = { UnitName = 5 }, groups = {} }, { reads = { UnitName = {} }, groups = {} }, { reads = {}, groups = { x = 1 } }, { reads = {}, groups = { x = { n = 1 } } } }) do
        bad.plates = 0
        local S2 = start(nil, { diag = { on = true, places = { ["world | hors combat"] = bad, ["autre"] = bad } } })
        S2.Add({ name = "A" }) S2.Advance(4) S2.ns.Diag:Report()
        eq(PaperPlatesDB.diag.places["autre"], nil, "lieu abîmé oublié")
    end
end)

Test("commandes, avec n'importe quoi derrière", function()
    local S = start({ fakeOptions = true })
    S.Add({ name = "A" })
    for _, cmd in ipairs({ "", "mob", "help", "zone", "edit", "tank", "dps", "heal", "on", "off", "on", "status", "diag", "diag stop", "diag off", "diag show", "diag clear", "hide", "hide alpha", "hide parent", "hide x",
        "nimporte", "   TANK   ", "status %d %s", "mob |cff", "diag \n\t", ("x"):rep(500), "é€", "123", "/pp" }) do
        S.Slash(cmd) S.Slash(cmd .. " %s |n 1e99 nil") S.Advance(0.1)
        if S.errors[1] then error("« " .. cmd .. " » : " .. S.errors[1], 0) end
    end
    S.Slash(nil) S.Slash(12)
    S.Slash("tank") eq(PaperPlatesCharDB.role, "tank") S.Slash("heal") eq(PaperPlatesCharDB.role, "dps")
    S.Slash("hide alpha") eq(PaperPlatesDB.hide, "alpha") S.Slash("hide bidon") eq(PaperPlatesDB.hide, "alpha") S.Slash("off") eq(PaperPlatesDB.enabled, false)
    S.chat = {} S.Slash("status") eq(S.ChatHas("désactivé"), true)
end)

Test("commandes avant la connexion", function()
    local S = Sim() S.Load() S.Slash("status") S.Slash("") S.CallAddon("raccourci", PaperPlates_OpenMobPanel) eq(PaperPlates_API.ShowsAggro(), false) eq(PaperPlates_API.GetHealthBar("nameplate1"), nil)
end)

Test("PaperPlates_API", function()
    local S = start() S.Group("party", 5)
    local t = S.Add({ name = "A" }) eq(PaperPlates_API.ShowsAggro(), true) eq(PaperPlates_API.GetHealthBar(t) == S.W(t).health, true) eq(PaperPlates_API.GetHealthBar("nameplate40"), nil)
end)

Test("état : une phrase pour chaque situation", function()
    local S = start({ locale = "enUS" }) S.Add({ name = "A" })
    local function has(t) S.chat = {} S.Slash("status") eq(S.ChatHas(t), true, t) end
    has("1 enemy nameplate(s)") has("only shown in a group") S.Group("party", 5) has("Nobody has the tank role") S.Group("raid", 10, { raid2 = "TANK" }, 1) has("only checked on your target")
    S.hideRoles = true S.Group("raid", 10, {}, 1) has("Some roles") S.hideRoles = false S.Group("raid", 10, {}, 1) S.Slash("tank") has("No other tank") S.A.cfg.aggro.where = "instance" S.A:SettingsChanged() has("only shown in an instance")
    S.A.cfg.aggro.on = false S.A:SettingsChanged() has("off in the settings")
end)
