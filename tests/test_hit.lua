-- Zone cliquable et empilement : posés par plaque, à la taille du style, rendus au jeu ; aucun réglage global (S.Check le vérifie).
local STYLES = { "simple", "square", "column", "block", "clean", "forge" }
local function start(style, opt)
    local S = Sim(opt) S.Login() S.Old(style or "square")
    return S
end
local function bar(S, t) return S.UF(t).HealthBarsContainer.healthBar end
-- la zone rendue au jeu : celle de Blizzard, ou la plaque entière ; jamais un cadre à nous
local function blizzard(S, plate, why)
    eq(plate._hit ~= nil and plate._hit._blizz, true, (why or "") .. " zone cliquable du jeu") eq(plate._stack ~= nil and plate._stack._blizz, true, (why or "") .. " empilement du jeu")
end
local function covers(S, out, o, why)
    local l, b, r, t = S.Rect(out)
    local L, B, R, T = S.Rect(o)
    eq(l <= L + 0.001 and b <= B + 0.001 and r >= R - 0.001 and t >= T - 0.001, true, why)
end
local function ours(S, t, why)
    local w, p = S.W(t), S.plates[t]
    why = why or ""
    eq(p._hit == w.hit, true, why .. " zone cliquable") eq(p._stack == w.stack, true, why .. " empilement") eq(S.Rect(w.hit) ~= nil, true, why .. " placée")
    covers(S, w.hit, w.body, why .. " couvre la case")
    if w.on.group and w.cfg.elements.group.fill then covers(S, w.hit, w.group, why .. " couvre le carré") end
    eq(w.hit._mouse, false, why .. " ne prend pas les clics elle-même")
    covers(S, w.stack, w.hit, why .. " : l'empilement couvre la zone cliquable") eq(w.stack._mouse, false)
    -- ni démesurée : la case et la ligne du nom, quelques pixels de marge
    local l, b, r, top = S.Rect(w.hit)
    local s = S.EffectiveScale(w)
    eq((r - l) / s <= 160 and (top - b) / s <= 100, true, why .. " taille raisonnable")
end

for _, style in ipairs(STYLES) do
    Test(style .. " : posée, suit la cible et les réglages", function()
        for _, combat in ipairs({ false, true }) do
            local S = start(style)
            S.A.cfg.compact = false S.A:SettingsChanged()       -- le nom compte alors toujours : même forme, cible ou non
            S.Combat(combat)
            local t = S.Add({ name = "A" }) ours(S, t, "à l'arrivée") S.Advance(0.2) ours(S, t, "ensuite")
            local w = S.W(t)
            local function size() local l, b, r, top = S.Rect(w.hit) return r - l, top - b end
            local x, y = size()
            S.Target(t) ours(S, t, "cible")
            local X, Y = size()
            eq(math.abs(X / x - S.A.cfg.targetScale) < 0.001 and math.abs(Y / y - S.A.cfg.targetScale) < 0.001, true, "grandit avec la cible")
            S.Target(nil) eq((size()), x, "revient")
            S.A.cfg.elements.health.w = 200 S.A:SettingsChanged()
            eq((size()) >= 200, true, "suit un réglage, même en combat : le cadre est le même") eq(S.plates[t]._hit == w.hit, true)
            for _, other in ipairs(STYLES) do S.A:ApplyStyle(other) ours(S, t, style .. " vers " .. other) end
        end
    end)
end

Test("la ligne du nom compte en hauteur ; nom éteint : la case seule", function()
    local S = start("square")
    local t = S.Add({ name = "A" }) S.Target(t)
    local w = S.W(t)
    local _, b = S.Rect(w.hit) local _, nb = S.Rect(w.name) eq(b <= nb, true, "sous le nom")
    S.A.cfg.elements.name.on = false S.A:SettingsChanged() local _, b2 = S.Rect(w.hit) eq(b2 > b, true) ours(S, t)
end)

Test("mob parti, puis plaque reprise par un allié ou un ennemi, en combat ou non", function()
    for _, combat in ipairs({ false, true }) do
        local S = start("block")
        S.Combat(combat)
        local t = S.Add({ name = "A" }) S.Advance(0.1)
        local p = S.plates[t]
        S.Remove(t) S.Advance(0.1)
        local g = S.Add({ name = "Garde", friend = true }, { plate = p }) S.Advance(0.1) blizzard(S, p, "allié")
        S.Remove(g) t = S.Add({ name = "B" }, { plate = p }) S.Advance(0.1) ours(S, t, "ennemi de nouveau")
        S.Remove(t, true) S.Advance(0.1) S.Add({ name = "Garde", friend = true }, { plate = p, token = t }) S.Advance(0.1) blizzard(S, p, "départ jamais annoncé")
    end
end)
Test("départ jamais annoncé et plaque reprise par un allié sous un AUTRE jeton : notre dessin reste sur l'allié, sa zone aussi", function()
    local S = start("square")
    local t = S.Add({ name = "A" }) S.Advance(0.1)
    local p, w = S.plates[t], S.W(t)
    S.Remove(t, true) S.Add({ name = "Garde", friend = true }, { plate = p, token = "nameplate9" }) S.Advance(0.1)
    eq(S.Visible(w), false, "notre plaque sur un allié") blizzard(S, p)
end)

Test("mob devenu allié hors combat : rendue à la barre de vie du jeu ; redevenu ennemi : reprise", function()
    local S = start("square")
    local m = { name = "Charmé" }
    local t = S.Add(m) S.Advance(0.1)
    m.friend = true S.UnitEvent(t, "UNIT_FACTION") blizzard(S, S.plates[t]) eq(S.plates[t]._hit == bar(S, t), true, "sa barre de vie")
    m.friend = false S.UnitEvent(t, "UNIT_FACTION") S.Advance(0.1) ours(S, t)
end)

Test("/pp off hors combat : tout est rendu ; /pp on : repris", function()
    local S = start("column")
    local a, b = S.Add({ name = "A" }), S.Add({ name = "B" }) S.Target(a) S.Advance(0.1)
    S.Slash("off") for _, t in ipairs({ a, b }) do blizzard(S, S.plates[t], "coupé") end
    blizzard(S, S.plates[a])
    S.Slash("on") S.Advance(0.1) ours(S, a) ours(S, b)
end)

-- Le jeu refuse la zone cliquable en combat, sauf à l'arrivée du mob : ce qui n'a pas pu être fait doit l'être après.
Test("mob devenu allié EN COMBAT : sa zone cliquable reste notre cadre caché et sans place, même après le combat (allié impossible à cliquer)", function()
    local S = start("square")
    local m = { name = "Charmé" }
    local t = S.Add(m) S.Advance(0.1) S.Combat(true)
    m.friend = true S.UnitEvent(t, "UNIT_FACTION") S.Advance(0.1) S.Combat(false) S.Advance(1)
    blizzard(S, S.plates[t], "après le combat")
end)
Test("/pp off EN COMBAT : même défaut, les plaques à l'écran gardent une zone cliquable vide après le combat", function()
    local S = start("square")
    local t = S.Add({ name = "A" }) S.Advance(0.1) S.Combat(true) S.Slash("off") S.Combat(false) S.Advance(1)
    blizzard(S, S.plates[t], "après le combat")
end)
Test("mob devenu ennemi (ou /pp on) EN COMBAT : la zone cliquable reste celle du jeu, même après le combat", function()
    local S = start("square")
    local m = { name = "Traître", friend = true }
    local t = S.Add(m) S.Advance(0.1) S.Combat(true)
    m.friend = false S.UnitEvent(t, "UNIT_FACTION") S.Advance(0.1) S.Combat(false) S.Advance(1)
    ours(S, t, "après le combat")
end)

Test("refus en combat : jamais d'erreur, l'empilement marche quand même", function()
    local S = start("square")
    local m = { name = "Traître", friend = true }
    local t = S.Add(m) S.Advance(0.1) S.Combat(true)
    m.friend = false S.UnitEvent(t, "UNIT_FACTION") S.Advance(0.1)
    eq(S.plates[t]._stack == S.W(t).stack, true) eq(S.plates[t]._hit == bar(S, t), true, "celle du jeu en attendant")
end)

Test("méthodes absentes, une par une puis toutes", function()
    local names = { "CanChangeHitTestPoints", "SetAllHitTestPoints", "SetStackingBoundsFrame" }
    for i = 1, 4 do
        local no = {}
        for k, name in ipairs(names) do if i == 4 or i == k then no[name] = true end end
        local S = start("square", { noMethod = no })
        local m = { name = "A" }
        local t = S.Add(m) S.Target(t) S.Advance(0.1) eq(S.OursShown(t), true)
        eq(S.plates[t]._stack == S.W(t).stack, i < 3, "empilement") eq(S.plates[t]._hit == S.W(t).hit, i == 3, "zone")
        m.friend = true S.UnitEvent(t, "UNIT_FACTION") S.Slash("off") S.Slash("on") S.Remove(t)
    end
end)

Test("veille et addon coupé : rien n'est posé", function()
    local S = Sim({ addons = { Plater = true } }) S.Login()
    local t = S.Add({ name = "A" }) S.Advance(0.1) eq(S.plates[t]._stack, nil) eq(S.plates[t]._hit == bar(S, t), true)
    S = Sim() S.Login({ enabled = false }) t = S.Add({ name = "A" }) S.Advance(0.1) eq(S.plates[t]._stack, nil)
end)

Test("ennemi parti en combat, plaque reprise par un allié : la zone posée par le jeu n'est plus touchée", function()
    local S = start("square")
    local t = S.Add({ name = "A" }) S.Advance(0.1)
    local p = S.plates[t]
    S.Combat(true) S.Advance(0.1) S.Remove(t) S.Add({ name = "Garde", friend = true }, { plate = p })
    p._hit = false                                   -- allié « nom seul » : le jeu vide sa zone
    S.Combat(false) S.Advance(1) eq(p._hit, false)
end)

Test("réglage de plaques du jeu changé : notre zone revient", function()
    local S = start("square")
    local t = S.Add({ name = "A" }) S.Advance(0.1)
    for _, how in ipairs({ { "CVAR_UPDATE", "nameplateSize" }, { "DISPLAY_SIZE_CHANGED" } }) do
        S.plates[t]._hit = false S.Fire(how[1], how[2]) S.Advance(0.1) ours(S, t)
    end
    S.plates[t]._hit = false S.Fire("CVAR_UPDATE", "Sound_MasterVolume") S.Advance(0.1) eq(S.plates[t]._hit, false, "autre réglage")
end)
