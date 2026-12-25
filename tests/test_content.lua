-- Contenu d'une plaque : nom, niveau, vie, mana, incantation, débuffs, quête, combo, marque.
-- Style « Net » : tout y est montré par défaut. Les cinq styles sont dans test_styles.lua.
local function start(opt, db) local S = Sim(opt) S.Login(db) S.Old("clean") return S end
local function wait(S) S.Advance(0.3) end

Test("nom, même secret, et changement de nom", function()
    local S = start()
    S.Place("party", 36, "Mortemines")
    local m = { name = "Défias" }
    local t = S.Add(m)
    eq(S.IsSecret(S.W(t).name._text), true, "le nom est secret en donjon") eq(S.Text(S.W(t).name), "Défias")
    m.name = "Chef" S.UnitEvent(t, "UNIT_NAME_UPDATE") eq(S.Text(S.W(t).name), "Chef")
end)

Test("niveau, rang et couleur de difficulté", function()
    local S = start()
    for _, c in ipairs({ { 20, "normal", "20", "1.00 1.00 0.00" }, { -1, "worldboss", "??b", "1.00 0.10 0.10" }, { 25, "elite", "25+", "1.00 0.10 0.10" },
        { 23, "rare", "23r", "1.00 0.50 0.25" }, { 17, "rareelite", "17r+", "0.25 0.75 0.25" }, { 5, "normal", "5", "0.60 0.60 0.60" } }) do
        local t = S.Add({ name = "A", level = c[1], rank = c[2] })
        eq(S.Text(S.W(t).level), c[3]) eq(S.Color(S.W(t).level), c[4], "difficulté " .. c[3])
        S.Remove(t)
    end
    local t = S.Add({ name = "A", level = 25 })
    S.me.level = 40 S.Fire("PLAYER_LEVEL_UP", 40) eq(S.Color(S.W(t).level), "0.60 0.60 0.60", "j'ai monté de niveau")
    S.A.cfg.elements.level.difficulty = false S.A:SettingsChanged() eq(S.Color(S.W(t).level), S.RGB(S.A.cfg.elements.level.color), "couleur choisie")
end)

Test("vie : barre et texte", function()
    local S = start()
    local m = { name = "A", hp = 2500, maxHp = 10000 }
    local t = S.Add(m)
    local w = S.W(t)
    eq(S.Fill(w.health), 0.25) eq(S.Text(w.healthText), "25%")
    m.hp = 5000 S.UnitEvent(t, "UNIT_HEALTH") eq(S.Fill(w.health), 0.5) eq(S.Text(w.healthText), "50%")
    m.maxHp = 5000 S.UnitEvent(t, "UNIT_MAXHEALTH") eq(S.Fill(w.health), 1)
    for f, want in pairs({ value = "5000", both = "5000 (100%)", percent = "100%" }) do
        S.A.cfg.elements.healthText.format = f S.A:SettingsChanged() eq(S.Text(w.healthText), want, f)
    end
end)

Test("mana : PNJ avec, sans, et qui change", function()
    local S = start()
    local m = { name = "Mage", mana = 30, maxMana = 60 }
    local a, b = S.Add(m), S.Add({ name = "Loup" })
    eq(S.Visible(S.W(a).power), true) eq(S.Fill(S.W(a).power), 0.5) eq(S.Visible(S.W(b).power), false, "pas de mana")
    m.mana = 15 S.UnitEvent(a, "UNIT_POWER_UPDATE", "MANA") eq(S.Fill(S.W(a).power), 0.25)
    m.powerType = 1 S.UnitEvent(a, "UNIT_DISPLAYPOWER") eq(S.Visible(S.W(a).power), false, "passé en rage")
end)

Test("mana lisible et nul : pas de barre", function()
    local S = start({ noSecrets = true })
    eq(S.Visible(S.W(S.Add({ name = "Loup", powerType = 0 })).power), false)
end)

Test("PNJ sans mana dont UnitPowerType vaut 0 : barre vide et clé « avec mana ». "
    .. "La doc laisse UnitPower(u, 0) LISIBLE quand l'unité n'a pas cette ressource : ce serait le bon signal", function()
    local S = start()
    eq(S.Visible(S.W(S.Add({ name = "Loup", powerType = 0 })).power), false, "barre de mana")
end)

Test("incantation : début, fin, interruption, verrou secret", function()
    local S = start({ plainCastDuration = true })
    local m = { name = "A" }
    local t = S.Add(m)
    local bar, name = S.W(t).cast, S.W(t).castName
    local open, closed = S.RGB(S.A.cfg.elements.cast.color), S.RGB(S.A.cfg.elements.cast.locked)
    eq(open ~= closed, true) eq(S.Visible(bar), false)
    m.cast = { name = "Éclair", icon = 77 } S.UnitEvent(t, "UNIT_SPELLCAST_START")
    eq(S.Visible(bar), true) eq(S.Text(name), "Éclair") eq(S.Reveal(bar.icon._tex), 77) eq(bar._timer ~= nil and bar._direction, 0, "avance")
    eq(S.Color(bar), open, "interruptible") eq(S.Reveal(bar.shield._alpha), 0, "pas de bouclier")
    m.cast = { name = "Soin", locked = true } S.UnitEvent(t, "UNIT_SPELLCAST_START")
    eq(S.Color(bar), closed, "verrou secret") eq(S.Reveal(bar.shield._alpha), 1, "bouclier")
    m.cast = { name = "Soin", locked = true, openLock = true } S.UnitEvent(t, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE")
    eq(S.Color(bar), closed, "verrou lisible") eq(bar.shield._alpha, 1)
    m.cast.locked = false S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTIBLE")
    eq(S.Color(bar), open) eq(bar.shield._alpha, 0)
    m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTED") eq(S.Visible(bar), false, "interrompu")
    m.channel = { name = "Drain" } S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_START")
    eq(S.Visible(bar), true) eq(S.Text(name), "Drain") eq(bar._timer ~= nil and bar._direction, 1, "se vide")
    m.channel = nil S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_STOP") eq(S.Visible(bar), false)
end)

Test("incantation déjà en cours quand la plaque arrive, puis fin perdue", function()
    local S = start()
    local m = { name = "A", cast = { name = "Soin" } }
    local t = S.Add(m)
    eq(S.Visible(S.W(t).cast), true)
    local plate = S.plates[t]
    S.Remove(t) eq(S.Visible(S.W(S.Add({ name = "B" }, { plate = plate })).cast), false)
end)

Test("durée absente, secrète, ou méthode absente : la barre avance d'après les heures de début et de fin", function()
    for _, opt in ipairs({ {}, { plainCastDuration = true, noMethod = { SetTimerDuration = true } }, { absent = { UnitCastingDuration = true } } }) do
        local S = start(opt)
        local t = S.Add({ name = "A", cast = { name = "Soin", noDuration = opt.noMethod == nil and opt.absent == nil and S.opt.plainCastDuration } })
        eq(S.Visible(S.W(t).cast), true) eq(S.Fill(S.W(t).cast), 0) S.Advance(1) eq(math.abs(S.Fill(S.W(t).cast) - 0.5) < 0.03, true, "à la moitié") S.Advance(1.5) eq(S.Fill(S.W(t).cast), 1) eq(S.Text(S.W(t).castName), "Soin")
    end
end)

Test("durée refusée par le jeu : la barre avance quand même, puis s'arrête avec l'incantation", function()
    local S = start()
    local m = { name = "A", cast = { name = "Soin" } }
    local t = S.Add(m)
    local bar = S.W(t).cast
    eq(bar._timer, nil, "durée refusée") eq(bar._scripts.OnUpdate ~= nil, true, "secours")
    local before = S.Reveal(bar._value)
    S.Advance(0.5, 1 / 60)
    eq(S.Reveal(bar._value) > before, true, "la barre avance")
    m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_STOP") S.Advance(0.1)
    S.ResetCounters() S.Advance(1, 1 / 60)
    eq(S.nUpdates, 0, "plus rien après la fin")
end)

local function shown(S, t)
    local n = 0
    for _, f in ipairs(S.W(t).auras.list) do if S.Visible(f) then n = n + 1 end end
    return n
end
local function aura(id, stacks) return { id = id, icon = 100 + id, stacks = stacks } end

Test("débuffs : ajout, retrait, plus que le maximum, en combat ou non", function()
    for _, combat in ipairs({ false, true }) do
        local S = start()
        local m = { name = "A", auras = {} }
        local t = S.Add(m)
        if combat then S.Combat(true) end
        eq(shown(S, t), 0)
        m.auras = { aura(1, 3), aura(2) } S.UnitEvent(t, "UNIT_AURA", {}) wait(S)
        local list = S.W(t).auras.list
        eq(shown(S, t), 2) eq(S.Text(list[1].count), "3") eq(S.Text(list[2].count), "") eq(S.Reveal(list[1].icon._tex), 101) eq(list[1].cd._timer ~= nil, true, "durée")
        table.remove(m.auras, 1) S.UnitEvent(t, "UNIT_AURA", {}) wait(S)
        eq(shown(S, t), 1) eq(S.Reveal(list[1].icon._tex), 102, "le deuxième prend la place") eq(S.Text(list[1].count), "")
        m.auras = {} for i = 1, 12 do m.auras[i] = aura(i) end S.UnitEvent(t, "UNIT_AURA", {}) wait(S)
        eq(shown(S, t), 5, "maximum") eq(#list, 5, "pas d'icône de trop")
        S.A.cfg.elements.auras.max = 2 S.A:SettingsChanged() eq(shown(S, t), 2, "maximum baissé")
        S.A.cfg.elements.auras.max = 8 S.A:SettingsChanged() eq(shown(S, t), 8, "maximum monté")
        for _, grow in ipairs({ "center", "right", "left", "down" }) do for _, wrap in ipairs({ 1, 3, 8 }) do
            local e, at = S.A.cfg.elements.auras, {}
            e.grow, e.wrap = grow, wrap S.A:SettingsChanged() eq(shown(S, t), 8, grow)
            for i = 1, 8 do
                local l, b = S.Rect(list[i])
                local key = ("%.1f %.1f"):format(l, b) eq(at[key], nil, grow .. " par " .. wrap .. " : deux icônes au même endroit") at[key] = true
            end
        end end
        m.auras = {} S.UnitEvent(t, "UNIT_AURA", {}) wait(S) eq(shown(S, t), 0)
        -- rafale : une seule lecture
        S.ResetCounters()
        for _ = 1, 20 do S.UnitEvent(t, "UNIT_AURA", {}) end
        S.Advance(0.05, 0.016) wait(S)
        eq(S.calls["C_UnitAuras.GetUnitAuraInstanceIDs"], 1, "20 événements, une lecture")
    end
end)

Test("débuffs éteints puis rallumés", function()
    local S = start()
    local t = S.Add({ name = "A", auras = { aura(1) } })
    S.A.cfg.elements.auras.on = false S.A:SettingsChanged() eq(shown(S, t), 0)
    S.A.cfg.elements.auras.on = true S.A:SettingsChanged() eq(shown(S, t), 1, "revenus")
end)

for _, how in ipairs({ "error", "secretIds", "secretTable" }) do
    Test("débuffs illisibles (" .. how .. ") : aucun, sans erreur", function()
        local S = start({ auraIds = how })
        local t = S.Add({ name = "A", auras = { aura(1) } })
        S.UnitEvent(t, "UNIT_AURA", {}) wait(S) eq(shown(S, t), 0)
    end)
end

Test("quête et avancement", function()
    local S = start()
    local function case(tip, want, m)
        local t = S.Add({ name = "A", quest = true, tip = tip })
        eq(S.Visible(S.W(t).quest), true) eq(S.Text(S.W(t).quest.text), want, m) S.Remove(t)
    end
    case({ { type = 8, text = "- Kobold tué : 3/8" } }, "3/8")
    case({ { type = 8, text = "Tués : 8/8" }, { type = 8, text = "Bougies 1 / 5" } }, "1/5", "premier pas fini")
    case({ { type = 8, text = "Avancement 45%" } }, "45%")
    case({ { type = 8, text = "Avancement 100%" } }, "", "fini")
    case({ { type = 18, text = "Compagnon" }, { type = 8, text = "0/8" }, { type = 18, text = "Moimême" }, { type = 8, text = "6/8" } }, "6/8", "le mien, pas celui de l'autre")
    case({ { type = 18, text = "Compagnon" }, { type = 8, text = "0/8" } }, "", "seulement l'autre")
    case({}, "")
    eq(S.Visible(S.W(S.Add({ name = "B" })).quest), false, "pas de quête")
end)

for _, how in ipairs({ "text", "lines", "data", "kind", "error" }) do
    Test("infobulle illisible (" .. how .. ") : l'icône reste, sans avancement", function()
        local S = start({ tooltip = how })
        local t = S.Add({ name = "A", quest = true, tip = { { type = 8, text = "3/8" } } })
        eq(S.Visible(S.W(t).quest), true) eq(S.Text(S.W(t).quest.text), "")
    end)
end

Test("journal de quêtes : rafale regroupée, quête finie", function()
    local S = start()
    local m = { name = "A", quest = true, tip = { { type = 8, text = "3/8" } } }
    local t = S.Add(m)
    m.tip[1].text = "4/8" S.ResetCounters()
    for _ = 1, 30 do S.Fire("QUEST_LOG_UPDATE") end
    S.Advance(1) eq(S.Text(S.W(t).quest.text), "4/8") eq(S.calls["C_TooltipInfo.GetUnit"], 1, "une lecture")
    m.quest = false S.Fire("QUEST_LOG_UPDATE") S.Advance(1) eq(S.Visible(S.W(t).quest), false)
end)

local function combo(S, t)
    local f, n = S.W(t).combo, 0
    if f._parent ~= S.W(t) or not S.Visible(f) then return 0 end
    for i = 1, 5 do if S.Fill(f[i]) == 1 then n = n + 1 end end
    return n
end
Test("points de combo : suivent la cible, un seul jeu de barres", function()
    local S = start()
    local a, b = S.Add({ name = "A" }), S.Add({ name = "B" })
    eq(S.W(a).combo == S.W(b).combo, true, "un seul jeu")
    S.combo = 3 S.Target(a) eq(combo(S, a), 3) eq(combo(S, b), 0)
    S.combo = 5 S.UnitEvent("player", "UNIT_POWER_UPDATE", "COMBO_POINTS") eq(combo(S, a), 5)
    S.combo = 0 S.Target(b) eq(combo(S, a), 0, "l'ancienne cible n'en a plus") eq(combo(S, b), 0)
    S.combo = 2 S.Fire("COMBO_TARGET_CHANGED") eq(combo(S, b), 2)
    S.combo = 4 S.Target(a) eq(combo(S, a), 4) eq(combo(S, b), 0)
    S.Target(nil) eq(combo(S, a), 0)
    S.Target(a) S.Remove(a) eq(S.Visible(S.W(b).combo), false, "cible partie")
    local g = S.Add({ name = "A2" }) eq(combo(S, g), 0)
    S.combo = 1 S.Target(g) S.A.cfg.elements.combo.on = false S.A:SettingsChanged() eq(combo(S, g), 0, "éteint")
    S.A.cfg.elements.combo.on = true S.A:SettingsChanged() eq(combo(S, g), 1, "rallumé")
end)
Test("points de combo secrets", function()
    local S = start({ secretAPI = { GetComboPoints = true } })
    local a = S.Add({ name = "A" }) S.combo = 4 S.Target(a) eq(combo(S, a), 4)
end)

Test("marque de raid", function()
    local S = start()
    local m = { name = "A", mark = 8 }
    local t = S.Add(m)
    eq(S.Visible(S.W(t).raid), true) eq(S.Reveal(S.W(t).raid._cell), 8)
    m.mark = 1 S.Fire("RAID_TARGET_UPDATE") eq(S.Reveal(S.W(t).raid._cell), 1)
    m.mark = nil S.Fire("RAID_TARGET_UPDATE") eq(S.Visible(S.W(t).raid), false)
end)

Test("couleur : neutre, déjà réclamé, joueur ennemi", function()
    local S = start()
    local m = { name = "A", reaction = 4 }
    local t = S.Add(m)
    local c = S.A.cfg.colors
    eq(S.Color(S.W(t).health), S.RGB(c.neutral))
    m.tapped = true S.UnitEvent(t, "UNIT_FLAGS") eq(S.Color(S.W(t).health), S.RGB(c.tapped))
    local p = S.Add({ name = "Horde", player = true, class = "MAGE" })
    eq(S.Color(S.W(p).health), "0.25 0.78 0.92")
    S.A.cfg.classColors = false S.A:SettingsChanged() eq(S.Color(S.W(p).health), S.RGB(c.hostile))
end)

Test("élément éteint : pas de cadre, pas d'événement", function()
    local S = start()
    for key, e in pairs(S.A.cfg.elements) do e.on = key == "health" end
    S.A.cfg.aggro.on = false S.A:SettingsChanged()
    local w = S.W(S.Add({ name = "A", mana = 5, quest = true, cast = { name = "x" } }))
    for _, key in ipairs(S.ns.Styles.ORDER) do eq(w[key] ~= nil, key == "health", "cadre " .. key) end
    for _, e in ipairs({ "UNIT_AURA", "UNIT_POWER_UPDATE", "UNIT_SPELLCAST_START", "UNIT_THREAT_LIST_UPDATE" }) do eq(w._events[e], nil, e) end
    eq(w._events.UNIT_HEALTH ~= nil, true)
end)
