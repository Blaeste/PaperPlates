-- Le mode Modifier : choisir, glisser, annuler, terminer, et toutes les façons d'en sortir.
local function start(style, opt)
    local S = Sim(opt or { locale = "enUS" })
    S.allowMissing.GetRealZoneText = true
    S.Login()
    if style then S.Old(style) end
    S.ears = S.Listeners("NAME_PLATE_UNIT_REMOVED") + S.Listeners("PLAYER_REGEN_DISABLED")
    S.mouseX, S.mouseY = 900, 500
    return S
end
local function bar() return PaperPlatesEditFrame end
local function on(S) return rawget(_G, "PaperPlatesEditFrame") ~= nil and S.Visible(bar()) end
local function button(S, root, text)
    for _, b in ipairs(S.Buttons(root)) do
        if b.label and S.Text(b.label) == S.ns.L[text] then return b end
    end
end
local function press(S, text)
    for _, f in ipairs(UIParent._kids) do
        local b = f._shown and button(S, f, text)
        if b then S.UserClick(b) return end
    end
    error("bouton introuvable : " .. text, 2)
end
-- poignée visible d'une partie, dans le mode Modifier
local function handle(S, key)
    for _, f in ipairs(S.frames) do
        if f._kind == "Button" and rawget(f, "ghost") and f.key == key and f._parent._parent == UIParent and S.Visible(f) then return f end
    end
end
local function click(S, key)
    local h = handle(S, key) or error("pas de poignée : " .. key, 2)
    S.Script(h, "OnEnter") S.Script(h, "OnMouseDown", "LeftButton") S.Script(h, "OnMouseUp", "LeftButton") S.Script(h, "OnLeave")
end
local function drag(S, key, dx, dy)
    local h = handle(S, key)
    S.Script(h, "OnMouseDown", "LeftButton")
    S.mouseX, S.mouseY = S.mouseX + dx, S.mouseY + dy
    S.Advance(0.3)
    return h
end
local function panelTitle(S)
    for _, f in ipairs(UIParent._kids) do if rawget(f, "forms") and f._shown then return S.Text(f.title) end end
end
local function scale(S, w) return S.EffectiveScale(w) end
-- fermé pour de bon : aucun travail, aucun événement, rien à l'écran
local function closed(S, where)
    eq(on(S), false, where)
    S.Advance(0.5)
    S.ResetCounters()
    S.Advance(1)
    eq(S.nUpdates, 0, where .. " : OnUpdate")
    for _, f in ipairs(S.frames) do if rawget(f, "ghost") and f._parent._parent == UIParent and S.Visible(f) then error(where .. " : poignée restée") end end
    eq(S.Listeners("NAME_PLATE_UNIT_REMOVED") + S.Listeners("PLAYER_REGEN_DISABLED"), S.ears, where .. " : événement encore écouté")
end

Test("sur la cible : choisir une partie, la glisser, terminer", function()
    local S = start("clean")
    S.Add({ name = "Autre" })
    local t = S.Add({ name = "Kobold", npc = 40, mana = 10 })
    S.Target(t)
    S.Slash("edit")
    eq(on(S), true) eq(panelTitle(S), nil, "rien de choisi")
    local h = handle(S, "name")
    eq(h._points[1].rel, S.W(t).name, "accrochée à la cible")
    local p = h
    while p do if p == S.plates[t] then error("poignée enfant d'une plaque") end p = p._parent end
    click(S, "name")
    eq(panelTitle(S), "Name")
    local e = S.A.cfg.elements.name
    local x, y, s = e.x, e.y, scale(S, S.W(t))
    h = drag(S, "name", 20 * s, -10 * s)
    eq(e.x, x + 20) eq(e.y, y - 10)
    eq(S.W(t).name._points[1].x, x + 20, "visible en jeu pendant le glissement")
    S.Script(h, "OnMouseUp", "LeftButton")
    press(S, "Terminé")
    eq(S.A.cfg.elements.name.x, x + 20, "gardé")
    closed(S, "terminé")
end)

Test("annuler remet le profil tel qu'à l'entrée", function()
    local S = start("block")
    local t = S.Add({ name = "Kobold" })
    local before = S.A.Copy(S.A.cfg)
    S.Slash("edit")
    drag(S, "name", 60, 0)
    S.Script(handle(S, "name"), "OnMouseUp", "LeftButton")
    S.A.cfg.elements.name.on = false S.A:SettingsChanged()
    press(S, "Annuler")
    eq(S.A.cfg.elements.name.x, before.elements.name.x) eq(S.A.cfg.elements.name.on, true)
    eq(PaperPlatesDB.profiles.Default, S.A.cfg, "c'est bien le profil enregistré")
    eq(S.W(t).cfg, S.A.cfg, "plaque rhabillée")
    closed(S, "annulé")
end)

Test("aucune plaque : exemple agrandi ; chaque partie allumée a sa poignée et ses réglages", function()
    for _, s in ipairs({ "simple", "square", "column", "block", "clean", "forge" }) do
        local S = start(s)
        S.Slash("edit")
        eq(button(S, bar(), "Vraie plaque") ~= nil, true, "sur l'exemple")
        for _, key in ipairs(S.ns.Styles.ORDER) do
            local lit = S.A.cfg.elements[key].on
            eq(handle(S, key) ~= nil, lit, s .. ", " .. key)
            if lit then
                click(S, key)
                eq(panelTitle(S), S.ns.L[S.ns.Styles.LABELS[key]])
            end
        end
        press(S, "Vraie plaque")
        eq(button(S, bar(), "Vraie plaque") ~= nil, true, "toujours aucune plaque")
        press(S, "Terminé")
        closed(S, s)
    end
end)

Test("un sort placé par la case se choisit mais ne se glisse pas", function()
    local S = start("square")
    S.Slash("edit")
    local e = S.A.cfg.elements.cast
    local x = e.x
    drag(S, "cast", 50, 50) S.Script(handle(S, "cast"), "OnMouseUp", "LeftButton")
    eq(e.x, x) eq(panelTitle(S), "Spell")
    drag(S, "health", 30, 0) S.Script(handle(S, "health"), "OnMouseUp", "LeftButton")
    eq(S.A.cfg.elements.health.x > 0, true, "la vie se glisse encore")
end)

Test("rallumer une partie éteinte, puis « Tout voir »", function()
    local S = start("square")
    S.Slash("edit")
    eq(handle(S, "level"), nil)
    press(S, "Toutes les parties")
    local found
    for _, f in ipairs(S.frames) do if f.value == "level" and S.Visible(f) then found = f end end
    eq(S.Text(found.text), "Turn on: Level")
    S.UserClick(found)
    eq(S.A.cfg.elements.level.on, true) eq(handle(S, "level") ~= nil, true) eq(panelTitle(S), "Level")
    press(S, "Tout voir")
    closed(S, "fenêtre ouverte")
    eq(S.Visible(PaperPlatesOptionsFrame), true)
    S.Slash("edit")
    eq(S.Visible(PaperPlatesOptionsFrame), false, "le mode ferme la fenêtre") eq(on(S), true)
end)

Test("vraie plaque : les parties vides ont une poignée, aucun faux n'y est écrit", function()
    local S = start("clean")
    local t = S.Add({ name = "Kobold", npc = 40, level = 7 })
    S.Slash("edit")
    local w = S.W(t)
    for _, key in ipairs({ "cast", "castName", "auras", "quest", "combo", "raid", "power" }) do
        local h = handle(S, key)
        eq(h ~= nil and h.ghost._shown, true, key .. " en creux")
        click(S, key)
    end
    drag(S, "auras", 30, 30) S.Script(handle(S, "auras"), "OnMouseUp", "LeftButton")
    eq(w.fakeMob, nil) eq(S.Text(w.name), "Kobold") eq(w.cast._shown, false) eq(w.raid._shown, false) eq(w.quest._shown, false)
    press(S, "Voir un exemple")
    eq(handle(S, "cast")._points[1].rel ~= w.cast, true, "sur l'exemple")
    press(S, "Vraie plaque")
    eq(handle(S, "cast")._points[1].rel, w.cast, "retour sur la vraie")
    press(S, "Terminé")
    eq(w.fakeMob, nil) eq(S.Text(w.level), "7") eq(w.combo._shown, false)
    closed(S, "sans faux")
end)

Test("combat au milieu d'un glissement : fermé, message, réglage gardé", function()
    local S = start("clean")
    local t = S.Add({ name = "Kobold" })
    S.Slash("edit")
    drag(S, "name", 40, 0)
    local x = S.A.cfg.elements.name.x
    S.chat = {}
    S.Combat(true)
    eq(#S.chat, 1, "un message") eq(S.A.cfg.elements.name.x, x)
    eq(S.W(t).name._points[1].x, x, "plaque à jour")
    S.mouseX = S.mouseX + 200
    closed(S, "combat")
    eq(S.A.cfg.elements.name.x, x, "la souris ne déplace plus rien")
    S.chat = {}
    S.Slash("edit")
    S.ns.Options:Edit()
    eq(on(S), false, "refusé en combat") eq(#S.chat, 2)
end)

Test("la plaque disparaît : bascule sur l'exemple, même au milieu d'un glissement", function()
    for _, how in ipairs({ "retirée", "remplacée", "alliée" }) do
        for _, first in ipairs({ false, true }) do
            local S = start("clean", { locale = "enUS", addonFirst = first })
            local mob = { name = "Kobold" }
            local t = S.Add(mob)
            S.Slash("edit")
            local w = S.W(t)
            drag(S, "name", 30, 0)
            if how == "retirée" then S.Remove(t)
            elseif how == "remplacée" then S.Remove(t, true) S.Add({ name = "Loup" }, { token = "nameplate9" })
            else mob.friend = true S.UnitEvent(t, "UNIT_FACTION") end
            S.Advance(0.2)
            eq(on(S), true, how) eq(button(S, bar(), "Vraie plaque") ~= nil, true, how .. " : exemple")
            eq(handle(S, "name")._points[1].rel ~= w.name, true, how .. " : poignées sur l'exemple")
            S.mouseX = S.mouseX + 100
            local x = S.A.cfg.elements.name.x
            S.Advance(0.2)
            eq(S.A.cfg.elements.name.x, x, how .. " : glissement terminé")
            press(S, "Terminé")
            closed(S, how)
        end
    end
end)

Test("Échap, interface cachée, deuxième /pp edit", function()
    local S = start("forge")
    S.Slash("edit") S.Slash("edit")
    local found = false
    for _, name in ipairs(UISpecialFrames) do found = found or _G[name] == bar() end
    eq(found, true, "dans UISpecialFrames")
    UIParent:Hide() UIParent:Show()
    eq(on(S), true, "Alt+Z ne ferme pas")
    bar():Hide()
    closed(S, "Échap")
end)

Test("les réglages du panneau : curseur, menu, couleur", function()
    local S = start("clean")
    S.Slash("edit")
    click(S, "name")
    for _, f in ipairs(S.frames) do
        if f._kind == "Slider" and f._SetOrientation == "HORIZONTAL" and S.Visible(f) then S.UserSlide(f, 20) end
    end
    eq(S.A.cfg.elements.name.size, 20)
    S.Advance(0.3)
    click(S, "cast")
    S.UserClick(button(S, UIParent, "Barre à part"))
    for _, f in ipairs(S.frames) do if f.value == "veil" and S.Visible(f) then S.UserClick(f) break end end
    eq(S.A.cfg.elements.cast.place, "veil")
    S.Advance(0.3)
    eq(handle(S, "cast") ~= nil, true)
end)
