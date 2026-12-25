-- Bases enregistrées par la 0.1.0, telles qu'elle les écrivait (git show HEAD:PaperPlates/Styles.lua), puis deux connexions.
local function same(a, b, path)
    if type(a) ~= "table" then eq(a, b, path) return end
    if type(b) ~= "table" then error(path .. " : table attendue") end
    for k, v in pairs(a) do same(v, b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(path .. " : en trop " .. tostring(k)) end end
end
local function copy(t) if type(t) ~= "table" then return t end local c = {} for k, v in pairs(t) do c[k] = copy(v) end return c end

local function modern()
    return {
        style = "modern", texture = "flat", font = "narrow", outline = true, border = "thin", scale = 1, targetScale = 1.15, otherAlpha = 0.75, offsetY = 0, classColors = true,
        colors = { hostile = { 0.80, 0.18, 0.16 }, neutral = { 0.90, 0.74, 0.20 }, tapped = { 0.55, 0.55, 0.55 }, target = { 1, 1, 1 }, bg = { 0.07, 0.07, 0.08 } },
        elements = {
            health = { on = true, x = 0, y = 0, w = 130, h = 14 },
            name = { on = true, x = -65, y = 15, point = "LEFT", size = 11, w = 108, color = { 1, 1, 1 } },
            level = { on = true, x = 65, y = 15, point = "RIGHT", size = 11, difficulty = true, color = { 1, 0.82, 0 } },
            healthText = { on = true, x = 62, y = 0, point = "RIGHT", size = 10, format = "percent", color = { 1, 1, 1 } },
            cast = { on = true, x = 0, y = -17, w = 130, h = 11, size = 9, icon = true, text = true, color = { 1, 0.70, 0.10 }, locked = { 0.55, 0.55, 0.58 } },
            power = { on = true, x = 0, y = -9, w = 130, h = 3, color = { 0.25, 0.50, 1 } },
            auras = { on = true, x = 0, y = 34, size = 20, max = 5, gap = 2, timer = true },
            quest = { on = true, x = -78, y = 0, size = 18, progress = true, color = { 1, 0.82, 0 } },
            combo = { on = true, x = 0, y = -28, size = 8, gap = 3, color = { 1, 0.80, 0.15 } },
            aggro = { on = true, x = 0, y = 9, w = 130, h = 3 },
            aggroText = { on = false, x = 70, y = 0, point = "LEFT", size = 11 },
            raid = { on = true, x = 0, y = 56, size = 22 },
        },
        aggro = { on = true, when = "group", where = "all", targetOnly = false, warnAt = 80, loose = true, second = true, healthColor = true, glow = true, priority = "aggro",
            colors = { good = { 0.25, 0.85, 0.35 }, warn = { 1, 0.75, 0.10 }, bad = { 1, 0.20, 0.20 }, other = { 0.35, 0.60, 1 }, loose = { 0.75, 0.40, 1 } } },
    }
end
local function classic()
    local c = modern()
    c.style, c.texture, c.font, c.border, c.targetScale, c.otherAlpha = "classic", "classic", "friz", "classic", 1.1, 0.65
    c.colors.hostile, c.colors.neutral, c.colors.target, c.colors.bg = { 1, 0, 0 }, { 1, 1, 0 }, { 1, 0.82, 0 }, { 0, 0, 0 }
    c.elements.health.w, c.elements.health.h = 112, 11
    return c
end
-- Un joueur de la 0.1.0 : trois profils, aggro réglée, couleurs des deux sortes
local function old()
    local tank, mine = modern(), classic()
    tank.aggro.warnAt, tank.aggro.when, tank.aggro.where, tank.aggro.loose, tank.aggro.second, tank.aggro.targetOnly, tank.aggro.priority = 70, "always", "instance", false, false, true, "mob"
    tank.scale, tank.elements.name.on = 1.5, false
    mine.aggro.on = false
    return { version = 1, enabled = true, lang = "fr", hide = "alpha", told = false,
        profiles = { Default = modern(), Tank = tank, ["Mon classique"] = mine },
        mobs = {
            world = { n40 = { 0, 0, 1, level = 6, rank = "normal", mana = false, name = "Kobold mineur", zone = "Extérieur" }, n41 = { 0, 1, 0 }, ["p:20:normal:-"] = { 1, 0, 1, level = 20, rank = "normal", mana = false } },
            i36 = { ["p:18:elite:m"] = { 0, 1, 1, level = 18, rank = "elite", mana = true, zone = "Mortemines" }, n639 = { 1, 1, 0 } } } },
        { role = "tank", profile = "Tank" }
end
local function login(db, char) local S = Sim({ fakeOptions = true }) S.Login(db, char) return S end

Test("0.1.0 vers 0.2.0 : styles, aggro, profils, couleurs", function()
    local S = login(old())
    local db, P = PaperPlatesDB, PaperPlatesDB.profiles
    eq(db.version, 5) eq(db.picked, false, "l'accueil proposera les styles")
    eq(P.Default.style, "simple") eq(P.Tank.style, "simple") eq(P["Mon classique"].style, "forge") eq(table.concat(S.A:Profiles(), ","), "Default,Mon classique,Tank")
    eq(PaperPlatesCharDB.profile, "Tank") eq(PaperPlatesCharDB.role, "tank") eq(S.A.cfg == P.Tank, true) eq(db.hide, "alpha") eq(db.lang, "fr")
    -- apparence neuve, choix d'aggro gardés
    local want = S.ns.Styles:New("simple")
    same(want, P.Default, "Default est le style neuf")
    local a = want.aggro
    a.warnAt, a.when, a.where, a.loose, a.second, a.targetOnly, a.priority = 70, "always", "instance", false, false, true, "mob"
    same(want, P.Tank, "Tank")
    want = S.ns.Styles:New("forge") want.aggro.on = false
    same(want, P["Mon classique"], "Mon classique")
    -- couleurs
    eq(S.RGB(db.mobs.world.n40), "0.00 0.00 1.00") eq(db.mobs.world.n40.name, "Kobold mineur") eq(db.mobs.world.n40.mana, false) eq(S.RGB(db.mobs.world.n41), "0.00 1.00 0.00")
    for ctx, list in pairs(db.mobs) do eq(ctx, "world") for key in pairs(list) do eq(key:find("^p:"), nil, "profil écarté " .. key) end end
    eq(next(db.groups), nil) eq(next(db.seen), nil)
    -- et la plaque se dessine
    local t = S.Add({ name = "Kobold mineur", npc = 40 }) eq(S.OursShown(t), true) eq(S.Color(S.W(t).health), "0.00 0.00 1.00", "sa couleur d'avant")
    S.Advance(5) eq(S.asked[1][1], "Welcome", "accueil, même pour un ancien joueur") eq(#S.chat, 0)
end)

Test("deux connexions de suite : la seconde ne change plus rien, choix fait ou non", function()
    for _, choose in ipairs({ false, "column" }) do
        login(old())
        if choose then PaperPlates_API.ns.A:ApplyStyle(choose) end
        local db, char = PaperPlatesDB, PaperPlatesCharDB
        local before, bchar = copy(db), copy(char)
        local S = login(copy(db), copy(char))
        same(before, PaperPlatesDB, "base") same(bchar, PaperPlatesCharDB, "personnage")
        eq(PaperPlatesDB.picked, choose and true or false) eq(S.A.cfg.style, choose or "simple") eq(S.A.cfg.aggro.warnAt, 70, "seuil gardé")
    end
end)

Test("chaque réglage d'aggro de la 0.1.0 est gardé, un par un ; son apparence non", function()
    local S = login()
    local St = S.ns.Styles
    for _, f in ipairs(St.SCHEMA.aggro) do
        if f.key ~= "edge" and f.key ~= "healthColor" and f.key ~= "glow" and f.key ~= "glowAt" then
            for _, make in ipairs({ modern, classic }) do
                local src = make()
                if f.kind == "bool" then src.aggro[f.key] = not src.aggro[f.key] elseif f.kind == "number" then src.aggro[f.key] = f.min + 3 else src.aggro[f.key] = f.choices[2][1] end
                local got = St:Repair(src)
                eq(got.aggro[f.key], src.aggro[f.key], f.key) same(St:Repair(got), got, "stable")
            end
        end
    end
    local src = modern() src.aggro.healthColor, src.aggro.glow = false, false
    eq(St:Repair(src).aggro.healthColor, true, "le nouveau style montre toujours l'aggro") eq(St:Repair(src).aggro.glow, true)
    local before = copy(src) St:Repair(src) same(before, src, "l'entrée n'est pas modifiée")
end)

Test("bases 0.1.0 abîmées", function()
    local function broken(change) local db, char = old() change(db, char) return db, char end
    local cases = {
        function(db) db.profiles.Tank = "x" end, function(db) db.profiles = nil end, function(db) db.profiles.Tank.aggro = 5 end,
        function(db) db.profiles.Tank.aggro = { warnAt = 0 / 0, when = {}, colors = "x", on = "oui" } end, function(db) db.profiles.Tank.style = nil end,
        function(db) db.profiles.Tank.style = "autre" end, function(db) db.profiles.Tank.elements = nil end, function(db) db.mobs = "x" end, function(db) db.mobs.world = 4 end,
        function(db) db.mobs.world.n40 = { "a" } end, function(db) db.profiles[4] = modern() end, function(_, char) char.profile, char.role = {}, 5 end, function(db) db.version = "1" end,
        function(db) db.profiles.Tank.aggro.colors = nil end, function(db) db.profiles.Tank.style = {} end, function(db) db.profiles.Tank.aggro = { [1] = 1, inconnu = { 5 } } end,
    }
    for i, change in ipairs(cases) do
        local S = login(broken(change))
        eq(S.errors[1], nil, "cas " .. i) eq(PaperPlatesDB.version, 5, "cas " .. i) eq(PaperPlatesDB.picked, false, "cas " .. i)
        for name, cfg in pairs(PaperPlatesDB.profiles) do same(S.ns.Styles:Repair(cfg), cfg, "cas " .. i .. " " .. tostring(name)) eq(cfg.style == "simple" or cfg.style == "forge", true) end
        eq(PaperPlatesDB.profiles[PaperPlatesCharDB.profile] == S.A.cfg, true, "cas " .. i)
        eq(S.OursShown((S.Add({ name = "A" }))), true, "cas " .. i)
        local again = copy(PaperPlatesDB) login(copy(PaperPlatesDB), copy(PaperPlatesCharDB)) again.seen = nil PaperPlatesDB.seen = nil same(again, PaperPlatesDB, "cas " .. i .. " : seconde connexion")
    end
end)

Test("base 0.2.0 : un style choisi reste choisi, chaque style ressort intact", function()
    for _, style in ipairs({ "simple", "square", "column", "block", "clean", "forge" }) do
        local S = login() S.A:ApplyStyle(style) S.A.cfg.scale = 1.3 S.A.cfg.elements.cast.on = false S.ns.Mobs:SetGroup("i36", "boss", 0, 0, 1)
        local before = copy(PaperPlatesDB)
        S = login(PaperPlatesDB, PaperPlatesCharDB) same(before, PaperPlatesDB, style) S.Advance(6) eq(S.asked, nil, "pas d'accueil")
    end
end)
