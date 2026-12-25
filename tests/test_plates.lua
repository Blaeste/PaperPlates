-- Vie d'une plaque : ajout, retrait, réutilisation, alliés, événements perdus.
local function start(opt, db) local S = Sim(opt) S.Login(db) S.Old("clean") return S end
-- la plaque d'un allié doit être celle du jeu, intacte et bien en place
local function ally(S, t, m)
    local uf = S.UF(t)
    eq(S.OursShown(t), false, (m or "") .. " pas la nôtre") eq(S.GameShown(t), true, (m or "") .. " plaque du jeu visible")
    eq(uf._parent == S.plates[t], true, (m or "") .. " parent") eq(uf._alpha, 1, (m or "") .. " alpha")
end
local function enemy(S, t, name)
    eq(S.OursShown(t), true, name .. " : la nôtre") eq(S.GameShown(t), false, name .. " : plaque du jeu")
    eq(S.Text(S.W(t).name), name, "nom") eq(S.W(t)._parent == S.plates[t], true, "sur la bonne plaque")
end

for _, opt in ipairs({ {}, { addonFirst = true } }) do
    for _, hide in ipairs({ "parent", "alpha" }) do
        Test("ajout, retrait, réserve commune (" .. (opt.addonFirst and "addon d'abord" or "Blizzard d'abord") .. ", " .. hide .. ")", function()
            local S = start(opt, { hide = hide })
            local a, b = S.Add({ name = "A" }), S.Add({ name = "B" })
            S.Advance(0.1)
            enemy(S, a, "A") enemy(S, b, "B")
            local uf, plate, w = S.UF(a), S.plates[a], S.W(a)
            S.Remove(a) S.Advance(0.1)
            eq(S.W(a), nil) eq(w._shown, false, "cachée")
            local g = S.Add({ name = "Garde", friend = true })      -- reprend le UnitFrame de A
            S.Advance(0.1)
            eq(S.UF(g) == uf, true, "UnitFrame repris") ally(S, g, "allié")
            S.Remove(g)
            local c = S.Add({ name = "C" }, { plate = plate })
            S.Advance(0.1)
            enemy(S, c, "C") eq(S.W(c) == w, true, "même cadre réutilisé") enemy(S, b, "B")
            S.Remove(b) S.Remove(c)
            for _, f in ipairs(S.unitFrames) do eq(f._alpha, 1, "rendu opaque à la réserve") end
        end)
    end
end

Test("rien ne reste de l'ancien mob", function()
    local S = start()
    S.Group("party", 5, { party1 = "TANK" })
    local a = S.Add({ name = "A", hp = 10, mana = 40, quest = true, mark = 8, rank = "elite", combat = true, cast = { name = "Soin" },
        auras = { { id = 1, icon = 5 } }, threat = { player = { 3, state = 3, scaled = 100 } } })
    S.Target(a) S.combo = 4 S.Fire("COMBO_TARGET_CHANGED") S.Advance(0.3)
    local w = S.W(a)
    for _, k in ipairs({ "cast", "castName", "power", "quest", "combo", "aggro", "raid" }) do eq(S.Visible(w[k]), true, k .. " visible") end
    eq(S.Visible(w.body.halo), true, "lueur")
    local plate = S.plates[a]
    S.Remove(a)
    local b = S.Add({ name = "B" }, { plate = plate })
    S.Advance(0.3)
    eq(S.W(b) == w, true)
    for _, k in ipairs({ "cast", "power", "quest", "combo", "aggro", "raid" }) do eq(S.Visible(w[k]), false, k .. " oublié") end
    eq(S.Text(w.castName), "", "nom du sort oublié")
    eq(S.Visible(w.auras.list[1]), false, "débuff oublié") eq(S.Visible(w.body.halo), false, "lueur oubliée")
    eq(S.Color(w.health), S.RGB(S.A.cfg.colors.hostile), "couleur neuve") eq(S.Text(w.healthText), "100%") eq(S.Text(w.level), "20") eq(w.isTarget, false)
end)

Test("REMOVED jamais reçu : même plaque, autre jeton", function()
    local S = start()
    local a = S.Add({ name = "A" })
    local plate = S.plates[a]
    S.Remove(a, true)
    local b = S.Add({ name = "B" }, { plate = plate, token = "nameplate9" })
    S.Advance(0.1)
    enemy(S, b, "B") eq(S.W(a), nil, "ancien jeton oublié")
    S.UnitEvent(a, "UNIT_HEALTH")
    S.Remove(b, true)
    local g = S.Add({ name = "Garde", friend = true }, { plate = plate, token = "nameplate9" })
    S.Advance(0.1)
    ally(S, g, "allié après un oubli")
end)

Test("jeton qui change de plaque sans prévenir", function()
    local S = start()
    local a = S.Add({ name = "A" })
    local old = S.W(a)
    S.Move(a) S.Advance(0.1)
    enemy(S, a, "A") eq(old._shown, false, "l'ancienne plaque est vide")
end)

Test("plaque interdite : jamais touchée", function()
    local S = start()
    local a = S.Add({ name = "X" }, { forbidden = true })
    eq(S.W(a), nil)
    local b = S.Add({ name = "Y" }, { forbidden = true, plainEvent = true })
    eq(S.W(b), nil)
    S.showForbidden = true                               -- un client qui la donnerait quand même
    local c = S.Add({ name = "Z" }, { forbidden = true, plainEvent = true })
    eq(S.W(c), nil)
    S.Fire("PLAYER_ENTERING_WORLD") S.Slash("off") S.Slash("on")
    enemy(S, S.Add({ name = "A" }), "A")
end)

Test("allié, et mob qui ne montre que des widgets", function()
    local S = start()
    local g = S.Add({ name = "Garde", friend = true })
    ally(S, g)
    eq(#S.UF(g)._kids > 0 and S.UF(g)._events.UNIT_HEALTH ~= nil, true, "elle travaille toujours")
    ally(S, (S.Add({ name = "Objet", widgets = true })))
end)

Test("ennemi qui devient allié, et l'inverse", function()
    local S = start()
    local m = { name = "Charmé" }
    local t = S.Add(m)
    S.Advance(0.1) S.Target(t)
    m.friend = true S.UnitEvent(t, "UNIT_FACTION")
    ally(S, t, "devenu allié")
    m.friend = false S.UnitEvent(t, "UNIT_FACTION") S.Advance(0.1)
    enemy(S, t, "Charmé") eq(S.W(t).isTarget, true, "toujours la cible")
end)

Test("allié ou neutre qui devient ennemi : UNIT_FLAGS, ou ma propre faction", function()
    local S = start()
    local m, n = { name = "Traître", friend = true }, { name = "Duel", friend = true }
    local t, u = S.Add(m), S.Add(n)
    m.friend = false S.UnitEvent(t, "UNIT_FLAGS") S.Advance(0.1)
    enemy(S, t, "Traître") ally(S, u)
    n.friend = false S.UnitEvent("player", "UNIT_FACTION") S.Advance(0.1)
    enemy(S, u, "Duel")
end)

Test("plaque du jeu transparente, jamais cachée, même si le jeu remet sa transparence à 1", function()
    local S = start()
    local m = { name = "A" }
    local t = S.Add(m)
    S.Advance(0.1)
    local uf = S.UF(t)
    eq(uf._shown and uf._parent._shown and uf._parent._parent == S.plates[t], true, "aucun OnHide de Blizzard")
    uf._alpha = 1
    enemy(S, t, "A") eq(uf._f.selectionHighlight._alpha, 0, "lueur de sélection")
    m.friend = true S.UnitEvent(t, "UNIT_FACTION")
    ally(S, t) eq(uf._f.selectionHighlight._alpha, 0.25, "lueur rendue")
end)

Test("ennemi devenu allié : UNIT_FLAGS suffit aussi", function()
    local S = start()
    local m = { name = "A" }
    local t = S.Add(m)
    m.friend = true S.UnitEvent(t, "UNIT_FLAGS")
    ally(S, t)
end)

Test("un allié qui reprend un UnitFrame perd les événements que le jeu n'inscrit qu'à la création (survol, niveau, CVAR)", function()
    local S = start()
    local a = S.Add({ name = "A" })
    S.Advance(0.1) S.Remove(a)
    local g = S.Add({ name = "Garde", friend = true })
    eq(S.UF(g)._events.UPDATE_MOUSEOVER_UNIT ~= nil, true, "la plaque de l'allié suit encore la souris")
end)

Test("un ennemi devenu allié garde une plaque du jeu figée (événements coupés, jamais réinscrits avant la réutilisation)", function()
    local S = start()
    local m = { name = "Charmé" }
    local t = S.Add(m)
    S.Advance(0.1) m.friend = true S.UnitEvent(t, "UNIT_FACTION")
    local uf = S.UF(t)
    local got = uf._got
    S.UnitEvent(t, "UNIT_HEALTH")
    eq(uf._got > got, true, "la barre du jeu suit la vie")
end)

Test("cachée : la plaque du jeu ne travaille plus", function()
    local S = start()
    local t = S.Add({ name = "A" })
    S.Advance(0.1)
    local uf = S.UF(t)
    local got = uf._got + uf._f.AurasFrame._got + uf._f.CastBarsContainer._f.castBar._got
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_AURA", "UNIT_SPELLCAST_START" }) do S.UnitEvent(t, e) end
    eq(uf._got + uf._f.AurasFrame._got + uf._f.CastBarsContainer._f.castBar._got, got, "événements reçus par le jeu")
end)

Test("addon coupé puis remis", function()
    local S = start()
    local a, g = S.Add({ name = "A" }), S.Add({ name = "Garde", friend = true })
    S.Target(a) S.Advance(0.1)
    S.Slash("off")
    ally(S, a, "coupé") ally(S, g)
    local b = S.Add({ name = "B" })
    ally(S, b, "arrivé pendant la pause")
    S.ResetCounters()
    S.UnitEvent(a, "UNIT_HEALTH") S.Target(nil) S.Target(b) S.Combat(true) S.Advance(2)
    eq(S.nUpdates, 0, "aucun travail par image")
    eq(S.nCalls <= 4, true, "presque aucun appel coupé : " .. S.nCalls)
    S.Slash("on") S.Advance(0.1)
    enemy(S, a, "A") enemy(S, b, "B") eq(S.W(b).isTarget, true)
    eq(PaperPlatesDB.enabled, true)
end)

Test("coupé dès la connexion", function()
    local S = start(nil, { enabled = false })
    local a = S.Add({ name = "A" })
    ally(S, a)
    S.Slash("on") S.Advance(0.1) enemy(S, a, "A")
end)

Test("UnitFrame protégé, plaques qui arrivent et partent en combat", function()
    local S = start({ protectUF = true })
    S.Combat(true)
    local a = S.Add({ name = "A" })
    S.Advance(0.1)
    enemy(S, a, "A")
    S.Remove(a)
    local g = S.Add({ name = "Garde", friend = true })
    S.Advance(0.1) ally(S, g, "allié en combat")
    S.Remove(g)
    S.Combat(false)
    local b = S.Add({ name = "B" })                      -- caché par le parent, hors combat
    S.Advance(0.1) S.Combat(true)
    S.Remove(b)
    S.Advance(0.1)
end)

Test("UnitFrame protégé, ennemi devenu allié en combat : sa plaque reste invisible même après le combat", function()
    local S = start({ protectUF = true })
    local m = { name = "Charmé" }
    local t = S.Add(m)
    S.Advance(0.1) S.Combat(true)
    m.friend = true S.UnitEvent(t, "UNIT_FACTION")
    S.Combat(false) S.Advance(1)
    ally(S, t, "après le combat")
end)

Test("pas de UnitFrame du tout, ou pas de barre de vie", function()
    local S = start({ noUF = true })
    local t = S.Add({ name = "A" })
    S.plates[t]._f.UnitFrame._f.HealthBarsContainer = nil S.plates[t]._f.UnitFrame._f.healthBar = nil
    S.Fire("PLAYER_ENTERING_WORLD") S.Advance(0.1)
    enemy(S, t, "A")
    S.plates[t]._f.UnitFrame = nil S.Slash("on") S.Remove(t)
end)

Test("centrée sur la barre de vie du jeu, décalage en hauteur", function()
    local S = start()
    local t = S.Add({ name = "A" })
    local function gap() local _, y = S.W(t).health:GetCenter() local _, by = S.UF(t).healthBar:GetCenter() return math.floor(S.Reveal(y) * S.EffectiveScale(S.W(t)) - S.Reveal(by) + 0.5) end
    eq(gap(), 0, "centrée")
    S.A.cfg.offsetY = 20 S.A.cfg.scale = 1.5 S.A:SettingsChanged()
    eq(gap(), 20, "décalage indépendant de l'échelle")
    S.Target(t) eq(gap(), 20, "même plus grande")
end)

Test("40 allers-retours : aucun cadre de plus", function()
    local S = start()
    local t = S.Add({ name = "A", mana = 5, auras = { { id = 1, icon = 5 } } })
    S.Advance(0.2) S.Remove(t)
    local n = S.Created()
    for i = 1, 40 do t = S.Add({ name = "M" .. i, mana = 5, auras = { { id = i, icon = 5 } } }) S.Advance(0.2) S.Remove(t) end
    eq(S.Created(), n)
end)

-- ---------------------------------------------------------------- le simulateur voit-il les fautes ?

Test("simulateur : OnShow et OnHide suivent les parents, à toute profondeur", function()
    local S = start()
    local log = {}
    local function frame(name, parent)
        local f = CreateFrame("Frame", nil, parent)
        f:SetScript("OnShow", function() log[#log + 1] = "+" .. name end) f:SetScript("OnHide", function() log[#log + 1] = "-" .. name end)
        return f
    end
    local function got(want, why) eq(table.concat(log, " "), want, why) log = {} end
    local a = frame("a", UIParent) local b = frame("b", a) local c = frame("c", b)
    a:Hide() got("-a -b -c", "parent caché") a:Hide() got("", "déjà caché") c:Hide() got("", "enfant caché sous un parent caché") a:Show() got("+a +b", "l'enfant caché le reste")
    c:Show() got("+c") b:SetShown(false) got("-b -c") c:SetParent(a) got("+c", "déplacé vers un parent visible") c:SetParent(b) got("-c") b:Show() got("+b +c")
    local d = frame("d", UIParent) b:SetParent(d) got("", "entre deux parents visibles")
    b:SetScript("OnShow", function() log[#log + 1] = "+b" c:Hide() end) d:Hide() got("-d -b -c") d:Show() got("+d +b -c", "un script cache son enfant : il ne reçoit pas OnShow")
end)

Test("simulateur : contamination et réglages globaux font échouer S.Check", function()
    local S = start()
    local t = S.Add({ name = "A" }) S.Advance(0.1)
    eq(S.Check(), nil)
    local uf, G = S.UF(t), S.env
    for name, wrong in pairs({ cadre = function() uf:Hide() uf:Show() end, parent = function() uf:GetParent():Hide() uf:GetParent():Show() end, plaque = function() S.plates[t]:Hide() S.plates[t]:Show() end,
        barre = function() uf.HealthBarsContainer:Hide() uf.HealthBarsContainer:Show() end }) do
        wrong() eq((S.Check() or ""):find("Blizzard", 1, true) ~= nil, true, name) S.tainted = {} eq(S.Check(), nil, name)
    end
    for name, wrong in pairs({ SetCVar = function() G.SetCVar("nameplateShowAll", 1) end, C_CVar = function() G.C_CVar.SetCVar("x", 1) end, bits = function() G.C_CVar.SetCVarBitfield("x", 1, true) end,
        taille = function() G.C_NamePlate.SetNamePlateSize(1, 1) end, gestion = function() G.C_NamePlateManager.SetNamePlateHitTestInsets(1, 2) end, console = function() G.ConsoleExec("cvar x 1") end }) do
        wrong() eq((S.Check() or ""):find("réglage global", 1, true) ~= nil, true, name) S.settings = {}
    end
    G.GetCVar("x") G.C_CVar.GetCVar("x") eq(S.Check(), nil, "lire est permis")
end)

Test("parentScripts, noUF, addon prévenu d'abord : le dessin reste juste au pire cas", function()
    for _, opt in ipairs({ { parentScripts = true }, { parentScripts = true, addonFirst = true }, { parentScripts = true, protectUF = true } }) do
        local S = start(opt)
        local a, g = S.Add({ name = "A" }), S.Add({ name = "Garde", friend = true }) S.Advance(0.1)
        enemy(S, a, "A") ally(S, g) S.Remove(a) S.Remove(g) a, g = S.Add({ name = "B" }), S.Add({ name = "Garde", friend = true }) S.Advance(0.1) enemy(S, a, "B") ally(S, g)
    end
end)
