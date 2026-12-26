-- La place réservée à l'empilement (w.stack) : elle contient tout ce qui se voit, sauf les petites images à côté de la barre
-- (marque, quête, rang, contrôle). Elle ne bouge pas pour un sort ni une marque, et grandit seulement avec les débuffs montrés,
-- et le réglage du jeu n'est écrit que sur un clic.
local STYLES = { "simple", "square", "column", "block", "clean", "forge" }
local function auras(n)
    local out = {}
    for i = 1, n do out[i] = { id = 100 + i, icon = 1, count = 12, mine = true, dur = 10 } end
    return out
end
local function loaded(more)
    local m = { name = "Un nom de mob vraiment très long", npc = 40, level = 19, rank = "elite", mana = 50, hp = 100, mark = 8, quest = true, combat = true, progress = "12/15",
        auras = auras(8), cast = { name = "Un sort au nom interminable", locked = true }, threat = { player = { state = 3, scaled = 100 } } }
    for k, v in pairs(more or {}) do m[k] = v end
    return m
end
local function rect(S, o) local l, b, r, t = S.Rect(o) return { l, b, r, t } end
-- toutes les régions visibles de la plaque, avec leur vraie place
local function inside(S, w, why)
    local z, seen = rect(S, w.stack), 0
    local function check(o, name)
        local l, b, r, t = S.Rect(o)
        if not l or r <= l or t <= b then return end
        if o == w.cast.shield and not w.cast.tight then               -- image du jeu aux bords vides : le dessin occupe le tiers du milieu
            local x, y, h = (l + r) / 2, (b + t) / 2, (r - l) / 6
            l, r, b, t = x - h, x + h, y - h, y + h
        end
        seen = seen + 1
        if l < z[1] - 0.01 or b < z[2] - 0.01 or r > z[3] + 0.01 or t > z[4] + 0.01 then
            error(("%s : %s dépasse (%.1f %.1f %.1f %.1f) hors de (%.1f %.1f %.1f %.1f)"):format(why, name, l, b, r, t, z[1], z[2], z[3], z[4]), 0)
        end
    end
    local beside = {}
    for _, k in ipairs({ "raid", "quest", "rank" }) do if w[k] then beside[w[k]] = true end end
    if w.auras.held then beside[w.auras.held] = true end
    local function walk(f, name)
        if not f._shown or beside[f] then return end
        for _, x in ipairs(f._regions) do
            if not beside[x] and S.Visible(x) and (x._kind ~= "FontString" or S.Text(x) ~= "") then check(x, name .. "/" .. x._kind .. " " .. (x._kind == "FontString" and S.Text(x) or tostring(S.Reveal(x._tex)))) end
        end
        for _, k in ipairs(f._kids) do
            local key = name
            for _, e in ipairs(S.ns.Styles.ORDER) do if w[e] == k then key = e end end
            walk(k, key)
        end
    end
    walk(w, "plaque")
    return seen
end
local function start(style, compact)
    local S = Sim() S.Login() S.A:ApplyStyle(style)
    if compact ~= nil then S.A.cfg.compact = compact S.A:SettingsChanged() end
    S.Group("party", 3, {}) S.Place("party", 36, "Mortemines") S.Combat(true) S.combo = 5
    return S
end

for _, style in ipairs(STYLES) do
    Test(style .. " : tout ce qui se voit est dans la place réservée, à chaque taille, cible ou non, compact ou non", function()
        for _, compact in ipairs({ true, false }) do
            for _, scale in ipairs({ 0.5, 1, 2 }) do
                local S = start(style, compact)
                S.A.cfg.scale = scale S.A:SettingsChanged()
                local a, b = S.Add(loaded()), S.Add(loaded()) S.Target(a) S.Advance(0.6)
                local why = style .. (compact and " compact" or "") .. " x" .. scale
                eq(inside(S, S.W(a), why .. " cible") > 12, true, "plaque chargée") eq(inside(S, S.W(b), why) > 8, true)
                S.Target(b) S.Advance(0.6) inside(S, S.W(a), why .. " ex-cible") inside(S, S.W(b), why .. " nouvelle cible")
                eq(S.plates[a]._stack == S.W(a).stack, true) eq(S.plates[a]._hit == S.W(a).hit, true, "la zone cliquable reste à part")
            end
        end
    end)

    Test(style .. " : tout allumé, tailles et places extrêmes", function()
        local S = start(style, false)
        local t = S.Add(loaded()) S.Target(t)
        local keep = S.A.Copy(S.A.cfg)
        for _, key in ipairs(S.ns.Styles.ORDER) do
            for _, f in ipairs(S.ns.Styles.SCHEMA.elements[key]) do
                local values = f.kind == "number" and { f.min, f.max } or f.kind == "bool" and { true, false } or {}
                for _, c in ipairs(f.choices or {}) do values[#values + 1] = c[1] end
                for _, v in ipairs(values) do
                    if not (key == "health" and f.key == "on") then
                        S.A.cfg.elements[key].on = true
                        S.A.cfg.elements[key][f.key] = v
                        S.A:SettingsChanged() S.Advance(0.2) inside(S, S.W(t), key .. "." .. f.key .. "=" .. tostring(v))
                        S.A.cfg.elements[key] = S.A.Copy(keep.elements[key])
                    end
                end
            end
        end
    end)

    Test(style .. " : un sort ou une marque ne font pas bouger la place, un débuff l'agrandit le temps qu'il est là", function()
        local S = start(style)
        local m = { name = "A" }
        local t = S.Add(m) S.Advance(0.3)
        local w = S.W(t)
        local before = rect(S, w.stack)
        for k, v in pairs(loaded()) do if k ~= "name" and k ~= "auras" then m[k] = v end end
        S.UnitEvent(t, "UNIT_SPELLCAST_START") S.UnitEvent(t, "UNIT_AURA") S.Fire("RAID_TARGET_UPDATE") S.Advance(0.6)
        eq(S.Visible(w.cast), true, "le sort est là")
        local function same(why) for i, v in ipairs(rect(S, w.stack)) do eq(math.abs(v - before[i]) < 0.001, true, why) end end
        same("sort et marque")
        local z = rect(S, w.stack)
        m.auras = auras(3) S.UnitEvent(t, "UNIT_AURA") S.Advance(0.3)
        local big = rect(S, w.stack)
        eq((big[3] - big[1]) * (big[4] - big[2]) > (z[3] - z[1]) * (z[4] - z[2]) + 1, true, "les débuffs prennent leur place")
        m.auras = {} S.UnitEvent(t, "UNIT_AURA") S.Advance(0.3) same("débuffs partis")
    end)
end

Test("compact : nom, nom du sort et deuxième rangée de débuffs pour la cible seulement ; vie, aggro et sort toujours là", function()
    for _, style in ipairs({ "square", "column" }) do
        local S = start(style)
        eq(S.A.cfg.compact, true, "par défaut")
        local a, b = S.Add(loaded()), S.Add(loaded()) S.Target(a) S.Advance(0.5)
        local function look(t, on)
            local w, n = S.W(t), 0
            for _, f in ipairs(w.auras.list) do if S.Visible(f) then n = n + 1 end end
            eq(S.Visible(w.castName), on, "nom du sort") eq(S.Visible(w.name), false, "caché pendant le sort") eq(n, on and 6 or 3, "débuffs")
            eq(S.Visible(w.health), true) eq(S.Visible(w.healthText), true) eq(S.Visible(w.cast), true)
        end
        look(a, true) look(b, false)
        S.Target(b) S.Advance(0.5) look(a, false) look(b, true)
        S.Target(nil) S.Advance(0.5) look(b, false)
        S.A.cfg.compact, S.A.cfg.look.oneRow = false, false S.A:SettingsChanged() S.Advance(0.5) look(a, true) look(b, true)
        -- 8 plaques l'une sur l'autre tiennent sur un écran (768 de haut)
        S.A.cfg.compact = true S.A:SettingsChanged()
        local z = rect(S, S.W(a).stack) eq((z[4] - z[2]) * 8 <= 768 * 0.75, true, style .. " : 8 plaques font " .. (z[4] - z[2]) * 8)
    end
end)

-- ---------------------------------------------------------------- réglage du jeu

local function button(S, text)
    for _, b in ipairs(S.Buttons(PaperPlatesOptionsFrame)) do if b.label and S.Text(b.label) == S.ns.L[text] and S.Visible(b) then return b end end
end
local function open(opt)
    local S = Sim(opt) S.allowMissing.GetRealZoneText = true S.Login({ picked = true }) S.Slash("") return S
end

Test("empilement coupé dans le jeu : l'onglet Style le dit, un clic l'active, celui des alliés ne change pas", function()
    local S = open({ stacking = { false, false }, locale = "enUS" })
    eq(S.settings[1], nil, "rien n'est écrit sans clic")
    local b = button(S, "Activer l'empilement") eq(b ~= nil, true)
    S.UserClick(b)
    eq(S.stacking[1], true) eq(S.stacking[2], false, "alliés") eq(button(S, "Activer l'empilement"), nil, "le bouton s'en va")
    eq(#S.settings, 1) S.settings = {}
end)
Test("empilement : déjà actif, inconnu, refusé, en combat", function()
    local S = open() eq(button(S, "Activer l'empilement"), nil, "déjà actif")
    S = open({ stacking = {} }) eq(button(S, "Activer l'empilement"), nil, "le jeu ne dit rien : nous non plus")
    S = open({ stacking = { false, false, locked = true } }) S.UserClick(button(S, "Activer l'empilement")) eq(S.stacking[1], false) eq(button(S, "Activer l'empilement") ~= nil, true, "toujours proposé") S.settings = {}
    S = Sim({ stacking = { false, false } }) S.Login() S.Combat(true) eq(S.ns.Blizzard:EnableStacking(), false) eq(S.settings[1], nil, "rien en combat")
    for _, gone in ipairs({ "GetCVarBitfield", "SetCVarBitfield" }) do
        S = Sim({ stacking = { false, false } }) S.Login() rawset(C_CVar, gone, nil) S.allowMissing[gone] = true
        eq((S.ns.Blizzard:EnableStacking()), false, gone) S.settings = {}
    end
end)

Test("portée du jeu : lue sans rien écrire, réglée par le joueur, relue après ; rien en combat", function()
    local S = Sim() S.Login() local B = S.ns.Blizzard
    eq(B:Distance(), 41) eq(S.settings[1], nil, "rien n'est écrit à la connexion")
    B:SetDistance(60) eq(B:Distance(), 60) eq(S.settings[1], "nameplateMaxDistance=60") eq(#S.settings, 1) S.settings = {}
    S.Combat(true) B:SetDistance(30) eq(B:Distance(), 60) eq(S.settings[1], nil, "rien en combat")
    S = Sim({ distanceMax = 41 }) S.Login() S.ns.Blizzard:SetDistance(60) eq(S.ns.Blizzard:Distance(), 41, "le jeu garde moins") S.settings = {}
end)
Test("portée du jeu : un curseur dans Avancé, Général ; absent si le jeu ne la dit pas", function()
    for _, known in ipairs({ true, false }) do
        local S = open({ locale = "enUS" }) if not known then S.distance = false end
        S.ns.Options:Open("advanced", "health") for _, b in ipairs(S.Buttons(PaperPlatesOptionsFrame)) do if S.Text(b._label or b.label) == "General" then S.UserClick(b) break end end
        local found
        for _, f in ipairs(S.frames) do if f._kind == "FontString" and S.Visible(f) and S.Text(f) == "Nameplate range (game)" then found = f end end
        eq(found ~= nil, known, "libellé")
        if known then
            for _, f in ipairs(S.frames) do if f._kind == "Slider" and f._parent == found._parent then eq(f._max, 41) S.UserSlide(f, 30) eq(S.distance, "30") S.UserSlide(f, f._max) eq(S.distance, "41") S.settings = {} end end
        end
        eq(S.settings[1], nil, "ouvrir n'écrit rien")
    end
end)

Test("base 0.2.0 : les parties déplacées suivent, sauf celles que le joueur a réglées", function()
    local S = Sim() S.Login()
    local cfg = S.ns.Styles:Old("column")
    local e = cfg.elements
    cfg.compact = nil
    e.health.h, e.group.y, e.group.size, e.healthText.y, e.healthText.size = 66, -22, 15, 42, 12
    e.name.y, e.castName.y, e.combo.y, e.aggro.y = -43, -55, 54, -36
    e.raid.x, e.raid.y, e.raid.size = 0, 68, 20 e.quest.x, e.quest.y, e.quest.size = -27, 99, 18
    PaperPlatesDB = { version = 2, picked = true, profiles = { Default = cfg } }
    local db = PaperPlatesDB
    S = Sim() S.Login(db)
    eq(S.A.cfg.style, "simple") S.A:UseProfile("Avant 0.3") e = S.A.cfg.elements
    eq(e.health.h, 58) eq(e.raid.y, 14) eq(e.quest.y, 99, "réglée à la main") eq(e.quest.size, 18) eq(S.A.cfg.compact, true) eq(PaperPlatesDB.version, 5)
end)

Test("base 0.2.0, Vertical : une partie de la case retouchée, et tout le bloc garde son ancienne place", function()
    for _, change in ipairs({ { "healthText", "size", 13 }, { "health", "h", 80 } }) do
        local S = Sim() S.Login()
        local cfg = S.ns.Styles:Old("column")
        local e = cfg.elements
        e.health.h, e.group.y, e.group.size, e.healthText.y, e.healthText.size = 66, -22, 15, 42, 12
        e.name.y, e.castName.y, e.combo.y, e.aggro.y = -43, -55, 54, -36
        e.raid.x, e.raid.y, e.raid.size = 0, 68, 20
        e[change[1]][change[2]] = change[3]
        PaperPlatesDB = { version = 2, picked = true, profiles = { Default = cfg } }
        local db = PaperPlatesDB
        S = Sim() S.Login(db) S.A:UseProfile("Avant 0.3") e = S.A.cfg.elements
        eq(e[change[1]][change[2]], change[3]) eq(e.combo.y, 54) eq(e.name.y, -43) eq(e.healthText.y, 42) eq(e.raid.y, 14, "à côté : suit")
    end
end)

Test("texte d'aggro le plus long, en français : dans la place réservée", function()
    for _, style in ipairs(STYLES) do
        local S = Sim({ locale = "frFR" }) S.Login() S.A:ApplyStyle(style)
        S.A.cfg.elements.aggroText.on = true S.A:SettingsChanged()
        S.Group("party", 3, {}) S.Combat(true)
        local t = S.Add(loaded()) S.Target(t) S.Advance(0.3)
        local w = S.W(t)
        S.ns.Plate:DrawAggro(w, { level = "loose", tank = false }) eq(S.Text(w.aggroText), "Pas sur le tank") inside(S, w, style)
    end
end)

Test("aperçu : cible ou non, le bon nombre de débuffs dès le premier dessin", function()
    local S = Sim() S.allowMissing.GetRealZoneText = true
    local O
    local real = S.LoadFile
    S.LoadFile = function(rel, ns) if rel:find("^PaperPlates_Options") then O = ns end return real(rel, ns) end
    S.Login({ picked = true }) S.Slash("")
    local stage, cfg = O.Stage(UIParent, 300, 200, 1), S.ns.Styles:New("square")
    cfg.elements.auras.wrap = 1
    for _, target in ipairs({ true, false, true }) do stage:Draw(cfg, 1, target) eq(stage.w.auras.shown, target and 3 or 1) end
end)

Test("un réglage change : les tailles se calculent une fois, pas une fois par plaque", function()
    local function calls(n)
        local S = Sim() S.Login()
        for i = 1, n do S.Add({ name = "Mob" .. i, auras = auras(3) }) end
        S.Advance(1)
        local St, count = S.ns.Styles, 0
        local real = St.Sized
        St.Sized = function(...) count = count + 1 return real(...) end
        S.A:SettingsChanged() S.Advance(0.3)
        St.Sized = real
        return count
    end
    local one, many = calls(1), calls(20)
    eq(many <= one + 20, true, "1 plaque : " .. one .. ", 20 plaques : " .. many)
end)

Test("aperçu d'un mob : sa couleur, jamais celle d'une alerte d'aggro", function()
    for _, style in ipairs(STYLES) do
        local S = Sim() S.allowMissing.GetRealZoneText = true
        local O
        local real = S.LoadFile
        S.LoadFile = function(rel, ns) if rel:find("^PaperPlates_Options") then O = ns end return real(rel, ns) end
        S.Login({ picked = true }) S.Slash("")
        local stage, cfg = O.Stage(UIParent, 300, 200, 1), S.ns.Styles:New(style)
        for i = 1, 5 do
            stage:Draw(cfg, i, false, "world", { name = "Bandit", color = { 0.1, 0.2, 0.3 }, outside = true })
            eq(stage.w.aggroLevel, nil, style) eq(stage.w.barR, 0.1, style .. " " .. i) eq(stage.w.barB, 0.3, style .. " " .. i)
            eq(stage.w.body.halo._shown and true or false, false, style)
        end
    end
end)
