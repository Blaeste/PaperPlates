-- Le style Classique : chaque mesure, comparée à des nombres écrits ici à la main, pas lus dans Styles.lua.
local EPS = 0.02
local function near(a, b, why) if not a or math.abs(a - b) > EPS then eq(a and ("%.2f"):format(a) or "rien", ("%.2f"):format(b), why) else eq(true, true) end end
local function start(opt, role)
    local S = Sim(opt) S.Login(nil, { role = role or "dps" }) S.A:ApplyStyle("simple") S.A.cfg.elements.healthText.format = "value" S.A:SettingsChanged() return S
end
-- boîte d'un morceau, autour du centre de la barre de vie, à l'échelle de la plaque : gauche, bas, droite, haut
local function box(S, w, o)
    local s = S.EffectiveScale(w)
    local l, b, r, t = S.Rect(w) local x, y = (l + r) / 2, (b + t) / 2
    l, b, r, t = S.Rect(o)
    return (l - x) / s, (b - y) / s, (r - x) / s, (t - y) / s
end
local function is(S, w, o, want, why)
    local got = { box(S, w, o) }
    for i = 1, 4 do near(got[i], want[i], why .. " côté " .. i) end
end
local function me(state, scaled) return { state = state, scaled = scaled or 0, lead = 0 } end
local function top(S, w, o) local _, b, _, t = box(S, w, o) return t, b end

Test("mesures au repos, puis en combat : barre, nom, niveau, marque, rang", function()
    local S = start()
    local m = { name = "Kobold", level = 21, rank = "elite", hp = 45600, maxHp = 100000, mark = 8 }
    local t = S.Add(m) local w = S.W(t)
    for _, fight in ipairs({ false, true, false }) do
        m.combat = fight S.UnitEvent(t, "UNIT_FLAGS")
        local x, y, why = fight and 60 or 56, fight and 8 or 6, fight and "en combat" or "au repos"
        is(S, w, w.health, { -x, -y, x, y }, why .. " : vie")
        near(top(S, w, w.name), -y, why .. " : le nom touche le bas de la barre") eq(w.name._size, 11)
        local l, b, r = box(S, w, w.level) near(b, y + 1, why .. " : niveau, bas") near(r, x, why .. " : niveau, droite") eq(w.level._size, 8) near(w.level._alpha, 0.7)
        is(S, w, w.raid, { -93, -11, -71, 11 }, why .. " : marque") is(S, w, w.raidInner, { x - 2 - (2 * y - 2), 1 - y, x - 2, y - 1 }, why .. " : marque dans la barre")
        is(S, w, w.rank[1], { -x - 2 - 12, -6, -x - 2, 6 }, why .. " : élite")
        eq(S.Text(w.healthText), "45600") eq(w.healthText._size, 9) eq(S.Text(w.level), "21")
        is(S, w, w.body.lines[1], { -x - 1, y, x + 1, y + 1 }, why .. " : trait du haut") is(S, w, w.body.lines[4], { x, -y, x + 1, y }, why .. " : trait de droite")
    end
    near(w._alpha, 0.81) near(w:GetScale(), 1)
    S.Target(t) near(w:GetScale(), 1.15, "cible") near(w._alpha, 0.81)
end)

Test("bord : un point de l'écran, quelle que soit la définition", function()
    local S = start({}) S.screenW, S.screenH = 2560, 1536 S.A:SettingsChanged()
    local w = S.W((S.Add({ name = "A" }))) is(S, w, w.body.lines[1], { -56.5, 6, 56.5, 6.5 }, "écran deux fois plus fin")
end)

Test("sort : collé sous la vie, icône à gauche, étincelle, temps, couleurs", function()
    local S = start({ plainCastDuration = true })
    local m = { name = "A", cast = { name = "Boule de feu", icon = 77, dur = 4 } }
    local t = S.Add(m) local w = S.W(t) S.Advance(1)
    for _, fight in ipairs({ false, true }) do
        m.combat = fight S.UnitEvent(t, "UNIT_FLAGS")
        local x, y, h = fight and 60 or 56, fight and 8 or 6, fight and 14 or 10
        is(S, w, w.cast, { -x, -y - h, x, -y }, "sort") is(S, w, w.cast.icon, { -x - h, -y - h, -x, -y }, "icône") is(S, w, w.cast.shield, { -x - 0.4 * h, -y - h, -x + 0.4 * h, -y }, "bouclier")
        eq(S.Visible(w.cast.shield), false) eq(S.Visible(w.cast.edge), false, "pas de bord") eq(w.castName._size, 12) eq(S.Visible(w.name), false, "le nom est caché : il se verrait au travers")
        eq(w.cast._level > w.name._parent._level, true, "la barre passe devant le nom")
    end
    eq(S.Color(w.cast), "0.67 0.47 0.00") eq(S.Text(w.cast.time), "3.0") S.Advance(0.5) eq(S.Text(w.cast.time), "2.5", "le jeu l'écrit lui-même")
    local L, _, R = box(S, w, w.cast.spark) near((L + R) / 2, -60 + 120 * S.Fill(w.cast), "étincelle au bout") near(R - L, 12)
    m.cast.locked = true S.UnitEvent(t, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE") eq(S.Color(w.cast), "0.33 0.33 0.33") eq(S.Visible(w.cast.shield), true)
    m.cast, m.channel = nil, { name = "Drain" } S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_START") eq(S.Color(w.cast), "0.00 0.67 0.00", "canalisé")
end)

Test("sort : réussi, interrompu, raté ; un autre coupe la fin du premier", function()
    local S = start()
    local m = { name = "A" } local t = S.Add(m) local w = S.W(t)
    local function go(...) m.cast = { name = "Soin" } S.UnitEvent(t, "UNIT_SPELLCAST_START") m.cast = nil for _, e in ipairs({ ... }) do S.UnitEvent(t, e) end end
    go("UNIT_SPELLCAST_STOP") eq(S.Color(w.cast), "0.00 0.67 0.00", "réussi") eq(S.Fill(w.cast), 1) S.Advance(0.4) eq(S.Visible(w.cast), true) S.Advance(0.2) eq(S.Visible(w.cast), false)
    for _, order in ipairs({ { "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_STOP" }, { "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED" } }) do
        go(unpack(order)) eq(S.Color(w.cast), "0.67 0.07 0.07", "interrompu") eq(S.Text(w.castName), "Interrompu") S.Advance(1.4) eq(S.Visible(w.cast), true) S.Advance(0.2) eq(S.Visible(w.cast), false) eq(S.Text(w.castName), "")
    end
    go("UNIT_SPELLCAST_FAILED") eq(S.Color(w.cast), "0.27 0.27 0.27", "raté") eq(S.Text(w.castName), "Raté")
    m.cast = { name = "Éclair" } S.UnitEvent(t, "UNIT_SPELLCAST_START") eq(S.Text(w.castName), "Éclair") S.Advance(1.6) eq(S.Visible(w.cast), true, "la vieille animation ne le cache pas")
    m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_STOP") S.Remove(t) local t2 = S.Add({ name = "B" }) eq(S.Visible(S.W(t2).cast), false) S.Advance(1) eq(S.errors[1], nil)
end)

Test("sort coupé : le nom de qui l'a fait, en couleur de classe, même secret", function()
    local S = start()
    local m = { name = "A" } local t = S.Add(m) local w = S.W(t)
    S.people = { P1 = { name = "Lia Ombre", class = "ROGUE" }, P2 = { name = "Rhuuzak" } }
    local function shown() return tostring(S.Reveal(w.castName._text)) end
    local function go(...) m.cast = { name = "Soin" } S.UnitEvent(t, "UNIT_SPELLCAST_START") m.cast = nil S.UnitEvent(t, ...) end
    for _, order in ipairs({ 1, 2 }) do
        for _, by in ipairs({ "P1", S.Secret("P1") }) do
            if order == 1 then go("UNIT_SPELLCAST_INTERRUPTED", by) S.UnitEvent(t, "UNIT_SPELLCAST_STOP")
            else go("UNIT_SPELLCAST_STOP") S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTED", by) end
            S.UnitEvent(t, "UNIT_SPELLCAST_FAILED")
            eq(shown(), "|cfffff468Lia Ombre|r") eq(S.Color(w.cast), "0.67 0.07 0.07") eq(S.Color(w.cast.full), "0.30 0.02 0.02", "fond sombre sous le nom") S.Advance(2) eq(S.Visible(w.cast), false)
        end
    end
    go("UNIT_SPELLCAST_INTERRUPTED", "P2") eq(shown(), "Rhuuzak", "familier")
    go("UNIT_SPELLCAST_INTERRUPTED") eq(shown(), "Interrompu", "personne") eq(S.Color(w.cast.full), "0.67 0.07 0.07")
    go("UNIT_SPELLCAST_INTERRUPTED", "inconnu") eq(shown(), "Interrompu", "inconnu")
    m.channel = { name = "Drain" } S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_START") m.channel = nil S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_STOP", "P1")
    eq(shown(), "|cfffff468Lia Ombre|r", "canalisé") eq(S.Color(w.cast), "0.67 0.07 0.07")
    m.cast = { name = "Éclair" } S.UnitEvent(t, "UNIT_SPELLCAST_START") eq(shown(), "Éclair")
    S.A.cfg.elements.cast.who = false go("UNIT_SPELLCAST_INTERRUPTED", "P1") eq(shown(), "Interrompu", "option coupée")
end)
Test("sort coupé : un client sans ces fonctions garde « Interrompu »", function()
    local S = start({ absent = { UnitNameFromGUID = true, GetPlayerInfoByGUID = true, ["C_ClassColor.GetClassColor"] = true } })
    local m = { name = "A", cast = { name = "Soin" } } local t = S.Add(m) S.allowMissing.UnitNameFromGUID, S.allowMissing.GetPlayerInfoByGUID, S.allowMissing.C_ClassColor = true, true, true
    m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTED", "P1") eq(S.Text(S.W(t).castName), "Interrompu")
end)

local function auras(n, more)
    local out = {}
    for i = 1, n do out[i] = { id = i, icon = i, stacks = i, dur = 200 } for k, v in pairs(more or {}) do out[i][k] = v end end
    return out
end
Test("débuffs : taille, écart, place, nombre, temps", function()
    local S = start()
    local t = S.Add({ name = "A", auras = auras(8) }) local w = S.W(t) S.Target(t)
    local f = w.auras.list
    -- quatre par rangée : 4 x 26 + 3 x 1 = 107 ; bas à 5 au-dessus de la barre ; 12 entre deux rangées
    for i = 1, 8 do
        local x, y = -53.5 + ((i - 1) % 4) * 27, 11 + (i > 4 and 28 or 0)
        is(S, w, f[i], { x, y, x + 26, y + 16 }, "débuff " .. i) is(S, w, f[i].icon, { x + 1, y + 1, x + 25, y + 15 }, "image " .. i)
    end
    near(S.EffectiveAlpha(f[1]) / w._alpha, 0.85) near(f[1].icon._coord[4], 0.60)
    local _, b = box(S, w, f[2].count) near(b, 27, "le nombre est au-dessus") eq(f[2].count._size, 10) eq(S.Text(f[2].count), "2") eq(f[1].time._size, 15)
    eq(S.Text(f[1].time), "3m") S.Advance(25) eq(S.Text(f[1].time), "2:55") S.Advance(130) eq(S.Text(f[1].time), "45") eq(S.Color(f[1].time), "1.00 0.50 0.00", "moins de 30 %") S.Advance(20) eq(S.Color(f[1].time), "1.00 0.00 0.00", "moins de 15 %")
    S.Target(nil) local n = 0 for i = 1, 8 do if S.Visible(f[i]) then n = n + 1 end end eq(n, 4, "hors cible : une rangée")
end)

Test("contrôles à droite, buffs à dissiper à la suite ; vieux filtres : un seul groupe", function()
    for _, old in ipairs({ false, true }) do
        local S = start({ oldFilters = old })
        local list = { { id = 1, icon = 1 }, { id = 2, icon = 2, cc = true, mine = false }, { id = 3, icon = 3, buff = true, dispel = true }, { id = 4, icon = 4, buff = true, mine = false }, { id = 5, icon = 5, cc = true } }
        local t = S.Add({ name = "A", auras = list }) local w = S.W(t) S.Target(t)
        local held = w.auras.held
        eq(S.Visible(held), not old)
        if not old then is(S, w, held, { 66, -9, 96, 9 }, "contrôle") eq(S.Reveal(held.icon._tex), 2) eq(held.time._size, 12) end
        local seen = {} for _, f in ipairs(w.auras.list) do if S.Visible(f) then seen[#seen + 1] = S.Reveal(f.icon._tex) end end
        eq(table.concat(seen, ","), old and "1,5,3" or "1,3")
        eq(S.errors[1], nil)
    end
end)

Test("cible : lueurs, coins, lumière ; les autres assombris en combat, même sans cible", function()
    local S = start()
    local a, b = S.Add({ name = "A", combat = true }), S.Add({ name = "B", combat = true }) local c = S.Add({ name = "C" })
    local w, v = S.W(a), S.W(b)
    eq(S.Visible(w.low.shade), true) eq(S.Visible(S.W(c).low.shade), false, "au repos : clair") near(w.low.shade._a, 0.6)
    S.Target(a)
    eq(S.Visible(w.low.shade), false) eq(S.Visible(v.low.shade), true)
    is(S, w, w.low.up, { -60, 8, 60, 22 }, "lueur du haut") is(S, w, w.low.down, { -60, -22, 60, -8 }, "lueur du bas") eq(S.Color(w.low.up), "0.15 0.60 1.00")
    local o = 3 is(S, w, w.low.TOPLEFT, { -60 - o, 8 + o - 16, -60 - o + 16, 8 + o }, "coin")
    eq(S.Visible(v.low.up), false) eq(S.Visible(w.body.outline), false, "pas de contour")
    S.Target(b) eq(S.Visible(w.low.up), false) eq(S.Visible(w.low.TOPLEFT), false) eq(S.Visible(v.low.up), true)
end)

Test("couleurs : hors combat, puis chaque état d'aggro en DPS et en tank", function()
    local S = start()
    local function color(m, role)
        local t = S.Add(m) S.Advance(1) local c, glow = S.Color(S.W(t).health), S.Visible(S.W(t).low.hot) S.Remove(t) return c, glow
    end
    local RED, YELLOW = "0.77 0.11 0.06", "0.78 0.67 0.22"
    eq(color({ name = "A" }), RED) eq(color({ name = "A", reaction = 4 }), YELLOW) eq(color({ name = "A", tapped = true }), "0.76 0.76 0.76")
    eq(color({ name = "A", quest = true }), "0.84 0.31 0.00") eq(color({ name = "A", quest = true, reaction = 4 }), "0.84 0.54 0.00")
    S.Group("party", 5, { party1 = "TANK" }) S.Combat(true) S.Advance(1)
    local GOOD, WARN, BAD = "0.42 0.42 0.84", "0.84 0.67 0.00", "0.84 0.09 0.00"
    eq(color({ name = "A", combat = true }), GOOD, "se bat sans moi") eq(color({ name = "A" }), "0.42 0.00 0.00", "pas en combat") eq(color({ name = "A", reaction = 4 }), YELLOW, "neutre au repos")
    eq(color({ name = "A", combat = true, threat = { player = me(0, 10), party1 = me(3, 100) } }), GOOD)
    local c, glow = color({ name = "A", combat = true, threat = { player = me(1, 105), party1 = me(3, 100) } }) eq(c, WARN, "ça monte") eq(glow, true, "avec sa lueur")
    c, glow = color({ name = "A", combat = true, threat = { player = me(3, 100) } }) eq(c, BAD, "sur moi") eq(glow, false)
    eq(color({ name = "A", combat = true, tapped = true, threat = { player = me(3, 100) } }), "0.76 0.76 0.76", "à un autre groupe")
    S.Slash("tank") eq(color({ name = "A", combat = true, threat = { player = me(3, 100) } }), GOOD, "tank : je le tiens")
    eq(color({ name = "A", combat = true, threat = { player = me(0, 30), party2 = me(3, 100) } }), BAD, "tank : perdu")
    S.Slash("dps") S.Combat(false) S.Advance(1) eq(color({ name = "A" }), RED, "mon combat est fini")
    S.Group(nil, 1, {}) S.Combat(true) eq(color({ name = "A", combat = true, threat = { player = me(3, 100) } }), BAD, "seul")
end)

Test("types de mob en donjon : boss et lanceurs seulement ; la mauvaise aggro passe devant ; couleurs modifiables", function()
    local S = start() S.Place("party", 36, "Mortemines") S.Group("party", 5, { party1 = "TANK" })
    local function color(m) local t = S.Add(m) S.Advance(1) local c = S.Color(S.W(t).health) S.Remove(t) return c end
    local boss, caster = { name = "B", rank = "worldboss", boss = true, level = -1 }, { name = "C", rank = "elite", mana = 50 }
    eq(color(boss), "0.36 0.14 0.58") eq(color(caster), "0.00 0.69 0.84") eq(color({ name = "D", rank = "elite" }), "0.77 0.11 0.06", "élite sans mana : la couleur ordinaire") eq(color({ name = "E", rank = "minus" }), "0.77 0.11 0.06")
    S.Combat(true) caster.combat = true caster.threat = { player = me(3, 100) } eq(color(caster), "0.84 0.09 0.00")
    S.ns.Mobs:SetGroup("i36", "melee", 0, 1, 0) S.Combat(false) eq(color({ name = "D", rank = "elite" }), "0.00 1.00 0.00")
end)

Test("survol, focus : une plaque à la fois, et plus de minuterie quand la souris est partie", function()
    local S = start()
    local a, b = { name = "A" }, { name = "B" } local w, v = S.W((S.Add(a))), S.W((S.Add(b)))
    S.mouse = a S.Fire("UPDATE_MOUSEOVER_UNIT") eq(S.Visible(w.low.hover), true) S.mouse = b S.Fire("UPDATE_MOUSEOVER_UNIT") eq(S.Visible(w.low.hover), false) eq(S.Visible(v.low.hover), true)
    S.mouse = nil S.Advance(0.2) eq(S.Visible(v.low.hover), false) S.ResetCounters() S.Advance(5) eq(S.nCalls, 0, "rien ne tourne")
    S.focusMob = a S.Fire("PLAYER_FOCUS_CHANGED") eq(S.Visible(w.low.stripes), true) S.focusMob = b S.Fire("PLAYER_FOCUS_CHANGED") eq(S.Visible(w.low.stripes), false) eq(S.Visible(v.low.stripes), true)
    S.Remove(b.token) local t = S.Add({ name = "C" }) eq(S.Visible(S.W(t).low.stripes), false, "la plaque réutilisée est propre") S.focusMob = nil S.Fire("PLAYER_FOCUS_CHANGED")
    local late = { name = "D" } S.focusMob = late eq(S.Visible(S.W((S.Add(late))).low.stripes), true, "focus arrivé après")
end)

Test("portée : mon sort offensif le plus long ; rien sans sort", function()
    local S = start({ spells = { { id = 1, harmful = true, range = 30 }, { id = 2, harmful = false, range = 40 }, { id = 3, harmful = true, range = 5 } } })
    local m = { name = "A", distance = 35 } local w = S.W((S.Add(m))) near(w._alpha, 0.65, "trop loin")
    m.distance = 20 S.Advance(0.6) near(w._alpha, 0.81) m.distance = 31 S.Advance(0.6) near(w._alpha, 0.65) S.Target(m.token) near(w._alpha, 0.65, "la cible aussi")
    S = start() w = S.W((S.Add({ name = "A", distance = 99 }))) near(w._alpha, 0.81) S.Advance(2) S.ResetCounters() S.Advance(5) eq(S.nCalls, 0)
end)

Test("seuil de 20 % : seulement avec le sort qui achève", function()
    local S = start() local w = S.W((S.Add({ name = "A", hp = 10 }))) eq(w.exec, nil, "voleur : rien")
    S.me.class = "WARRIOR" S.spells = { { id = 5308, harmful = true, range = 5 } } S.Fire("SPELLS_CHANGED")
    local m = { name = "B", hp = 19 } local t = S.Add(m) w = S.W(t) near(S.Reveal(w.exec.line._alpha), 0.3) is(S, w, w.exec.line, { -56 + 22.4 - 6, -6, -56 + 22.4 + 6, 6 }, "repère") is(S, w, w.exec.veil, { -56, -6, -56 + 22.4, 6 }, "voile")
    m.hp = 21 S.UnitEvent(t, "UNIT_HEALTH") near(S.Reveal(w.exec.line._alpha), 0)
    S.me.class = "ROGUE"
end)

Test("petit mob et familier : un peu plus petits", function()
    local S = start()
    local w = S.W((S.Add({ name = "A", rank = "minus" }))) is(S, w, w.health, { -50.4, -5.7, 50.4, 5.7 }, "petit")
    w = S.W((S.Add({ name = "A", pet = true, combat = true }))) is(S, w, w.health, { -57, -7.6, 57, 7.6 }, "familier en combat")
end)

Test("la place réservée ne bouge ni avec le combat, ni avec un sort ; les débuffs l'agrandissent vers le haut ; elle contient les 140 x 28 d'origine", function()
    local S = start()
    local m = { name = "A" } local t = S.Add(m) local w = S.W(t)
    local want = { box(S, w, w.stack) }
    eq(want[1] <= -70 and want[2] <= -14 and want[3] >= 70 and want[4] >= 14, true)
    m.combat, m.cast = true, { name = "Soin" } S.UnitEvent(t, "UNIT_FLAGS") S.UnitEvent(t, "UNIT_SPELLCAST_START") is(S, w, w.stack, want, "place")
    m.auras = auras(8) S.UnitEvent(t, "UNIT_AURA") S.Advance(0.3) local l, b, r, top = box(S, w, w.stack) eq(b, want[2]) eq(top > want[4] + 10, true, "débuffs au-dessus")
end)

Test("taille : changée une fois à l'entrée en combat, aucun travail ensuite", function()
    local S = start()
    local list = {} for i = 1, 20 do list[i] = { name = "A" .. i } S.Add(list[i]) end
    S.Advance(1) for _, m in ipairs(list) do m.combat = true S.UnitEvent(m.token, "UNIT_FLAGS") end
    S.Advance(1) S.ResetCounters() S.Advance(5, 1 / 60) eq(S.nCalls + S.nWidget + S.nUpdates, 0, "rien par image")
    for _, m in ipairs(list) do S.UnitEvent(m.token, "UNIT_FLAGS") end eq(S.widget.SetSize or 0, 0, "même état : rien à redessiner")
end)

Test("de la 0.2 à la 0.3 : le profil actif passe en Classique, l'ancien reste entier", function()
    for _, version in ipairs({ 2, 3 }) do
        local S = Sim() S.Login() S.Old("square")
        local c = S.A.cfg c.scale, c.aggro.warnAt, c.elements.name.x = 0.7, 90, 4 c.aggro.colors.bad = { 0, 1, 1 }
        PaperPlatesDB.version = version PaperPlatesDB.groups = { i36 = { boss = { 0, 1, 0 } } } PaperPlatesDB.profiles.Autre = S.A.Copy(c)
        local old, db, char = S.A.Copy(c), PaperPlatesDB, PaperPlatesCharDB
        S = Sim({ firstRun = true, fakeOptions = true, locale = "frFR" }) S.Login(db, char) S.Advance(6)
        local new = S.A.cfg
        eq(new.style, "simple") eq(new.scale, 1) eq(new.elements.name.x, 0) eq(new.aggro.warnAt, 90, "ses choix d'aggro") eq(S.RGB(new.aggro.colors.bad), "0.00 1.00 1.00") eq(S.RGB(new.aggro.colors.good), "0.42 0.42 0.84") eq(new.aggro.loose, false) eq(new.aggro.when, "always")
        eq(S.asked, nil, "pas d'accueil") eq(S.RGB(PaperPlatesDB.groups.i36.boss), "0.00 1.00 0.00", "couleurs gardées") eq(PaperPlatesDB.profiles.Autre.style, "square") eq(PaperPlatesDB.profiles.Autre.scale, 0.7, "l'autre profil garde ses changements")
        eq(table.concat(S.A:Profiles(), ","), "Autre,Avant 0.3,Avant 0.4 : Autre,Default")
        local kept = PaperPlatesDB.profiles["Avant 0.3"] eq(kept.style, old.style) eq(kept.scale, 0.7) eq(kept.elements.name.x, 4) eq(kept.aggro.warnAt, 90)
        db, char = PaperPlatesDB, PaperPlatesCharDB S = Sim() S.Login(db, char) eq(#S.A:Profiles(), 4, "une seule fois") eq(S.A:UseProfile("Avant 0.3"), true) eq(S.A.cfg.style, "square")
    end
end)

Test("relecture : portée après un sort appris, sort futur ignoré", function()
    local S = start({ spells = { { id = 1, harmful = true, range = 30 }, { id = 9, harmful = true, range = 90, future = true } } })
    local m = { name = "A", distance = 35 } local w = S.W((S.Add(m))) near(w._alpha, 0.65) S.Fire("SPELLS_CHANGED") m.distance = 5 S.Advance(1) near(w._alpha, 0.81) m.distance = 40 S.Advance(1) near(w._alpha, 0.65)
end)
Test("relecture : /pp off et on autour d'un combat", function()
    local S = start() S.Group("party", 5, { party1 = "TANK" }) S.Add({ name = "A" }) S.Combat(true) S.Slash("off") S.Combat(false) S.Slash("on") S.Advance(1)
    eq(S.Color(S.W((S.Add({ name = "B" }))).health), "0.77 0.11 0.06") S.Slash("off") S.Combat(true) S.Slash("on") S.Advance(1) eq(S.Color(S.W((S.Add({ name = "C" }))).health), "0.42 0.00 0.00")
end)
Test("relecture : UNIT_FLAGS oublié, réponse cachée, combo, définition d'écran", function()
    local S = start() S.A.cfg.elements.combo.on = true S.A:SettingsChanged() S.combo = 3
    local m = { name = "A" } local t = S.Add(m) S.Target(t) S.Combat(true) S.Advance(1) local w = S.W(t) local _, y = box(S, w, w.combo)
    m.combat, m.threat = true, { player = me(3, 100) } S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE") S.Advance(1) is(S, w, w.health, { -60, -8, 60, 8 }, "en combat") local _, y2 = box(S, w, w.combo) near(y2, y - 6, "combo descendu")
    m.hideCombat = true S.UnitEvent(t, "UNIT_FLAGS") is(S, w, w.health, { -60, -8, 60, 8 }, "réponse cachée") m.hideCombat = nil
    S.Target(nil) S.screenW, S.screenH = 2560, 1536 S.Fire("DISPLAY_SIZE_CHANGED") is(S, w, w.body.lines[1], { -60.5, 8, 60.5, 8.5 }, "bord")
end)
Test("relecture : interrompu puis raté reste interrompu ; cartes de style avec leurs propres couleurs ; niveau des débuffs", function()
    local S = start() local m = { name = "A", cast = { name = "S" }, auras = auras(1) } local t = S.Add(m) local w = S.W(t)
    m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTED") S.UnitEvent(t, "UNIT_SPELLCAST_FAILED") eq(S.Text(w.castName), "Interrompu") eq(S.Visible(w.cast.full), true) S.Advance(2)
    m.cast = { name = "S" } S.UnitEvent(t, "UNIT_SPELLCAST_START") eq(S.Visible(w.cast.full), false)
    eq(S.RGB(S.ns.Mobs:GroupColor("default", "caster", { groups = true })), "0.18 0.46 0.71") eq(S.RGB(S.ns.Mobs:GroupColor("default", "caster")), "0.00 0.69 0.84")
    S.Old("square") eq(w.auras._level < w.top._level, true)
end)
