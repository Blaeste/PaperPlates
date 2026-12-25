-- Les six styles : ce qui est affiché, dans quel sens, de quelle couleur, sans chevauchement ni reste. Avec et sans valeurs secrètes.
local STYLES = { "simple", "square", "column", "block", "clean", "forge" }
local EPS = 0.01
local function near(a, b, why) if math.abs(a - b) > EPS then eq(("%.2f"):format(a), ("%.2f"):format(b), why) else eq(true, true) end end

local function start(style, opt, role)
    local S = Sim(opt) S.Login(nil, { role = role or "dps" }) S.Old(style)
    S.Group("party", 5, { party1 = "TANK" })
    return S
end
-- start : le dessin d'avant la 0.4 (copies gardées) ; startNew : celui d'aujourd'hui
local function startNew(style, opt, role)
    local S = start(style, opt, role) S.A:ApplyStyle(style) return S
end
-- tout à la fois : élite à mana qui incante, débuffs, quête, marque
local function full(more)
    local m = { name = "Mage défias", npc = 5, level = 21, rank = "elite", hp = 40, mana = 30, maxMana = 60, combat = true, quest = true, tip = { { type = 8, text = "3/8" } }, mark = 8,
        auras = { { id = 1, icon = 5, stacks = 3 }, { id = 2, icon = 6 }, { id = 3, icon = 7 } }, cast = { name = "Boule de feu", icon = 77 } }
    for k, v in pairs(more or {}) do m[k] = v end
    return m
end
local function lit(S, w) local n = 0 for _, f in ipairs(w.auras.list) do if S.Visible(f) then n = n + 1 end end return n end
local function combo(S, w) local n = 0 if w.combo and w.combo._parent == w and S.Visible(w.combo) then for i = 1, 5 do n = n + S.Fill(w.combo[i]) end end return n end
local function vertical(bar) return bar._SetOrientation == "VERTICAL" end
-- `bar` remplie à `part`, de bas en haut ou de gauche à droite
local function filled(S, bar, part, up, why)
    eq(vertical(bar), up, why .. " : sens") near(S.Fill(bar), part, why .. " : part")
    local l, b, r, t = S.Rect(bar) local L, B, R, T = S.Rect(bar:GetStatusBarTexture())
    near(L, l, why) near(B, b, why)
    if up then near(T, b + (t - b) * part, why .. " : hauteur") near(R, r, why) else near(R, l + (r - l) * part, why .. " : largeur") near(T, t, why) end
end

local function Each(name, f)
    for _, style in ipairs(STYLES) do
        for _, opt in ipairs({ "secret", "lisible" }) do for _, begin in ipairs({ start, startNew }) do
            Test(style .. (begin == start and " d'avant, " or ", ") .. opt .. " : " .. name, function() f(style, function(more, role)
                local o = { noSecrets = opt == "lisible" or nil }
                for k, v in pairs(more or {}) do o[k] = v end
                return begin(style, o, role)
            end) end)
        end end
    end
end

-- ---------------------------------------------------------------- contenu

Each("tout est affiché, dans le bon sens", function(_, new)
    local S = new({ plainCastDuration = true })
    S.Place("party", 36, "Mortemines")
    local t = S.Add(full()) S.combo = 3 S.Target(t) S.Advance(0.5)
    local w, e = S.W(t), S.A.cfg.elements
    filled(S, w.health, 0.4, e.health.dir == "V", "vie")
    if e.power.on then filled(S, w.power, 0.5, e.power.place == "side" or e.power.dir == "V", "mana") end
    filled(S, w.cast, 0.25, e.cast.place == "side" or e.cast.dir == "V", "sort (0,5 s sur 2 s)")
    eq(S.Text(w.name), "Mage défias") eq(S.Visible(w.name), not e.name.under) eq(S.Text(w.castName), "Boule de feu") eq(S.Visible(w.castName), true)
    eq(lit(S, w), 3, "débuffs") eq(S.Text(w.auras.list[1].count), "3")
    if e.quest.on then eq(S.Visible(w.quest), true, "quête") eq(S.Text(w.quest.text), "3/8") end eq(S.Visible(w.raid), true, "marque") eq(S.Reveal(w.raid._cell), 8) if e.combo.on then eq(combo(S, w), 3, "combo") end
    eq(w.on.level or false, e.level.on) if e.level.on then eq(S.Text(w.level), e.level.rank and "21+" or "21") end
    if e.healthText.on then eq(S.Text(w.healthText), e.healthText.format == "value" and "40" or e.healthText.format == "both" and "40 (40.0%)" or "40%") end
    if e.group.on then
        eq(S.Visible(w.group.icon), true, "icône de groupe") eq(w.group.icon._coord[1], 0.25, "élite à mana") eq(S.Visible(w.group.bg), e.group.fill, "fond du carré")
    end
    -- couleur du mob : sur la vie, ou sur le carré
    local mob = S.RGB(S.ns.Mobs:GroupColor("i36", "caster"))
    eq(S.Color(S.A.cfg.mobOn == "group" and w.group.bg or w.health), mob, "couleur du groupe")
    -- la mana et la colonne du sort prennent leur place sur la vie, sans la couvrir
    local l, _, r = S.Rect(w.health) local cl, _, cr = S.Rect(w.cast) local pl = e.power.on and S.Rect(w.power)
    if e.cast.place == "side" then eq(cr <= l, true, "sort à gauche de la vie") elseif e.cast.place == "veil" then near(cl, l) near(cr, r, "voile sur toute la vie") end
    if e.power.on and e.power.place == "side" then eq(pl >= r, true, "mana à droite de la vie") end
    if e.cast.place == "veil" then
        eq(w.cast:GetStatusBarTexture()._a < 0.7, true, "voile transparent") eq(w.cast._level > w.health._level, true, "devant la vie")
        local _, lb, _, lt = S.Rect(w.cast.line) local _, _, _, top = S.Rect(w.cast:GetStatusBarTexture()) eq(S.Visible(w.cast.line), true) near(lt, top, "trait en haut du voile") eq(lb < lt, true)
    else eq(S.Visible(w.cast.line), false) eq(w.cast:GetStatusBarTexture()._a >= 0.95, true, "barre pleine") end
end)

Each("mob nu : ni mana, ni sort, ni rien ; la vie reprend toute la case", function(_, new)
    local S = new()
    local t = S.Add({ name = "Loup", hp = 100 }) S.Target(t) S.Advance(0.3)
    local w = S.W(t)
    for _, k in ipairs({ "power", "cast", "quest", "raid" }) do eq(S.Visible(w[k]), false, k) end
    eq(S.Text(w.castName), "") eq(lit(S, w), 0) eq(combo(S, w), 0)
    local a, b = { S.Rect(w.health) }, { S.Rect(w.body) } for i = 1, 4 do near(a[i], b[i], "la vie remplit la case") end
    -- la mana puis un sort arrivent, puis repartent
    local m = S.units[t]
    m.mana = 5 S.UnitEvent(t, "UNIT_DISPLAYPOWER") S.UnitEvent(t, "UNIT_POWER_UPDATE") eq(S.Visible(w.power), S.A.cfg.elements.power.on)
    m.channel = { name = "Drain" } S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_START") eq(S.Visible(w.cast), true) eq(S.Text(w.castName), "Drain")
    m.channel, m.mana = nil, nil S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_STOP") S.UnitEvent(t, "UNIT_DISPLAYPOWER") if S.A.cfg.elements.cast.ending then S.Advance(0.6) end eq(S.Visible(w.cast), false) eq(S.Visible(w.power), false)
    a = { S.Rect(w.health) } for i = 1, 4 do near(a[i], b[i], "de nouveau pleine") end
end)

Each("sort non interruptible : autre couleur ET bouclier, verrou secret ou lisible", function(_, new)
    local S = new()
    local m = full()
    local t = S.Add(m)
    local w, e = S.W(t), S.A.cfg.elements.cast
    local open, closed = S.RGB(e.color), S.RGB(e.locked)
    eq(open ~= closed, true, "deux couleurs")
    for _, plain in ipairs({ false, true }) do
        for _, locked in ipairs({ true, false }) do
            m.cast = { name = "Soin", locked = locked, openLock = plain } S.UnitEvent(t, "UNIT_SPELLCAST_START")
            eq(S.Color(w.cast), locked and closed or open, "couleur") eq(S.Visible(w.cast.shield), locked, "bouclier")
            if e.place == "veil" then eq(S.Color(w.cast.line), locked and closed or open, "trait") end
        end
    end
    m.cast.locked = true S.UnitEvent(t, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE") eq(S.Color(w.cast), closed, "changé en route") eq(S.Visible(w.cast.shield), true)
end)

-- ---------------------------------------------------------------- aggro

local function me(state, scaled) return { state = state, scaled = scaled, lead = 0 } end
-- là où le style montre l'aggro : bord de la case, ou vie
local function shows(S, w)
    if S.A.cfg.aggro.edge then return S.Visible(w.body.edge) and S.Color(w.body.edge) end
    return S.Color(w.health)
end
-- couleur au repos : bord noir ; vie de la couleur ordinaire
local function calm(S) return S.A.cfg.aggro.edge and "0.00 0.00 0.00" or S.RGB(S.A.cfg.colors.hostile) end

Each("aggro lisible : bord ou vie, lueur, tank et DPS", function(_, new)
    for _, role in ipairs({ "dps", "tank" }) do
        local S = new(nil, role)
        S.Combat(true)
        local m = { name = "A", combat = true }
        local t = S.Add(m) S.Target(t) S.Advance(0.3)
        local w, a = S.W(t), S.A.cfg.aggro
        local c = a.colors
        local simple = S.A.cfg.look.fightColors
        eq(shows(S, w), simple and S.RGB(c.good) or calm(S), "pas sur la liste")
        local function is(threat, level, glow)
            if level == "loose" and not a.loose then return end
            m.threat = threat S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE") S.Advance(1)
            local want = S.RGB(c[level])
            -- « tout va bien » en DPS : la vie garde sa couleur, sauf si le carré la porte
            if level == "good" and role == "dps" and not a.edge and S.A.cfg.mobOn ~= "group" and not simple then want = calm(S) end
            eq(shows(S, w), want, role .. " " .. level) if simple then eq(S.Visible(w.low.hot), level == "warn", role .. " " .. level .. " lueur") glow = false end eq(S.Visible(w.body.halo), glow or false, role .. " " .. level .. " lueur")
            if a.edge and not a.healthColor then eq(S.Color(w.health), S.RGB(S.A.cfg.colors.hostile), "la vie garde sa couleur") end
            if glow then eq(S.Color(w.body.halo), S.RGB(c[level])) end
        end
        if role == "dps" then
            is({ player = me(0, 30), party1 = me(3, 100) }, "good")
            is({ player = me(0, 85), party1 = me(3, 100) }, "warn") is({ player = me(1, 105), party1 = me(3, 100) }, "warn")
            is({ player = me(3, 100) }, "bad", true) is({ party2 = me(3, 100) }, "loose", true)
        else
            is({ player = me(3, 100), party2 = me(0, 30) }, "good") is({ player = me(3, 100), party2 = me(0, 90) }, "warn")
            is({ player = me(0, 60), party2 = me(3, 100) }, "bad", true) is({ player = me(0, 60), party1 = me(3, 100) }, "other")
        end
        m.threat = nil S.Combat(false) S.Advance(1) eq(shows(S, w), calm(S), "fini") eq(S.Visible(w.body.halo), false)
    end
end)

-- Un pourcentage secret ne peut pas choisir une couleur : une barre que le JEU remplit au seuil passe par-dessus
local function warned(S, w)
    for _, over in ipairs({ w.body.over or false, w.aggro and w.aggro.over or false }) do
        if over and S.Visible(over) and S.Fill(over) == 1 and S.Color(over) == S.RGB(S.A.cfg.aggro.colors.warn) then return true end
    end
    return shows(S, w) == S.RGB(S.A.cfg.aggro.colors.warn)
end
local function secretCase(style)
    local S = start(style)
    S.Combat(true)
    local m = { name = "A", combat = true, threat = { player = me(0, 30), party1 = me(3, 100) } }
    local t = S.Add(m) S.Advance(0.3)
    local w = S.W(t)
    local function at(v) m.threat.player.scaled = v S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE") S.Advance(0.3) return warned(S, w) end
    eq(at(30), false, "30 %") eq(at(79), false, "79 %") eq(at(80), true, "80 %, le seuil") eq(at(95), true, "95 %") eq(at(20), false, "redescendu")
    S.A.cfg.aggro.warnAt = 60 S.A:SettingsChanged() S.Advance(0.3) eq(at(65), true, "seuil baissé") eq(at(55), false)
    return S, w, t, m
end
for _, style in ipairs({ "square", "column" }) do
    Test(style .. " : pourcentage secret, le bord se remplit au seuil", function()
        local S, w, t, m = secretCase(style)
        eq(S.IsSecret(w.body.over._value), true) eq(S.Color(w.body.edge), S.RGB(S.A.cfg.aggro.colors.good), "dessous : vert")
        eq(w.body.over._level > w.body.edge._parent._level and w.body.over._level < w.body._level, true, "entre le bord et la case")
        local o, e = { S.Rect(w.body.over) }, { S.Rect(w.body.edge) } for i = 1, 4 do near(o[i], e[i], "juste sur le bord") end
        m.threat = { player = me(3, 100) } S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE") S.Advance(0.3) eq(S.Visible(w.body.over), false, "plus besoin") eq(S.Color(w.body.edge), S.RGB(S.A.cfg.aggro.colors.bad))
        m.threat = { player = me(0, 90), party1 = me(3, 100) } S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE") S.Advance(0.3) eq(S.Visible(w.body.over), true)
        local plate = S.plates[t] S.Remove(t) local n = S.Add({ name = "B" }, { plate = plate }) S.Advance(0.3) eq(S.W(n) == w, true) eq(S.Visible(w.body.over), false, "rien sur le mob suivant") eq(S.Color(w.body.edge), "0.00 0.00 0.00")
    end)
end
for _, style in ipairs({ "clean", "forge" }) do Test(style .. " : pourcentage secret, la bande se remplit au seuil", function() secretCase(style) end) end
Test("block : pourcentage secret au-dessus du seuil (mob qui n'est pas la cible), rien ne prévient : ni bord ni bande dans ce style, et la vie reste VERTE", function() secretCase("block") end)

Test("square et column : état ET pourcentage secrets à 30 % : bord orange en continu, alors que ce bord sait se remplir au seuil (Threat ne regarde que la bande)", function()
    for _, style in ipairs({ "square", "column" }) do
        local S = start(style) S.Combat(true)
        local t = S.Add({ name = "A", combat = true, hideState = true, threat = { player = me(0, 30), party1 = me(3, 100) } }) S.Advance(0.3)
        eq(warned(S, S.W(t)), false, style)
    end
end)

-- ---------------------------------------------------------------- cible

local function around(S, out, inner, by, why)
    local a, b = { S.Rect(out) }, { S.Rect(inner) }
    near(b[1] - a[1], by, why) near(b[2] - a[2], by, why) near(a[3] - b[3], by, why) near(a[4] - b[4], by, why)
end
Each("cible : taille, contour autour du bord, lueur autour du contour", function(_, new)
    local S = new()
    S.Combat(true)
    local t = S.Add({ name = "A", combat = true, threat = { player = me(3, 100) } }) S.Advance(0.3)
    local w, cfg = S.W(t), S.A.cfg
    if cfg.look.mark == "corners" then return end   -- Classique : test_simple.lua
    local l, _, r = S.Rect(w.body) local wide = r - l
    near(wide, cfg.elements.health.w, "taille du réglage")
    eq(S.Visible(w.body.outline), false)
    local gap = cfg.aggro.edge and 2 or cfg.border == "thin" and 1 or 0
    if gap > 0 then around(S, w.body.edge, w.body, gap, "bord") end
    S.Target(t) S.Advance(0.3)
    l, _, r = S.Rect(w.body) near(r - l, wide * cfg.targetScale, "plus grande")
    local s = cfg.targetScale
    if cfg.border == "classic" then eq(S.Color(w.body.metal[3]), S.RGB(cfg.colors.target), "cadre teinté") eq(S.Visible(w.body.outline), false)
    else
        eq(S.Visible(w.body.outline), true) eq(S.Color(w.body.outline), S.RGB(cfg.colors.target)) around(S, w.body.outline, w.body, (gap + 2) * s, "contour")
        eq(w.body.outline._sub < w.body.edge._sub, true, "derrière le bord")
    end
    eq(S.Visible(w.body.halo), true) around(S, w.body.halo, w.body, (gap + 6) * s, "lueur") eq(w.body.halo._sub < w.body.outline._sub, true, "derrière le contour")
    S.Target(nil) eq(S.Visible(w.body.outline), false) l, _, r = S.Rect(w.body) near(r - l, wide, "revenue")
end)

-- ---------------------------------------------------------------- chevauchements

-- Ce qui est dans la case ou dans la barre du sort exprès
local INSIDE = { ["case|sort"] = true, ["case|mana"] = true, ["case|nom"] = true, ["case|niveau"] = true, ["case|vie"] = true, ["case|groupe"] = true,
    ["nom du sort|sort"] = true, ["groupe|sort"] = true, ["sort|vie"] = true }
-- Classique : la barre de sort recouvre le nom, exprès ; la marque et le niveau touchent leurs voisins de moins de 5 points
local COVERED = { ["nom|sort"] = true, ["icône|nom"] = true, ["nom|nom du sort"] = true, ["bouclier|nom"] = true, ["icône|marque"] = true, ["débuff|niveau"] = true, ["marque|rang"] = true }
-- Le bouclier déborde : son image a une grande marge vide, seul le jeu dira ce qui se voit. Valeurs mesurées (largeur x hauteur) ; ne doivent pas grandir.
local SHIELD = {
    simple = { case = { 5.6, 14 }, sort = { 5.6, 14 }, ["icône"] = { 5.6, 14 } },
    square = { ["quête"] = { 6, 14.5 }, marque = { 2, 18 }, combo = { 18.5, 7 }, case = { 18, 25.5 }, sort = { 12, 25.5 }, mana = { 5, 25.5 }, groupe = { 4, 18 } },
    column = { ["débuff"] = { 6.5, 17 }, vie = { 12.5, 3.5 }, groupe = { 12, 7.5 }, case = { 18, 39 }, mana = { 5, 39 } },
    block = { groupe = { 20, 16 }, nom = { 2, 11 }, ["nom du sort"] = { 1, 10 }, ["icône"] = { 16, 16 }, case = { 6, 16 }, mana = { 6, 2 }, sort = { 6, 12 } },
    clean = { niveau = { 2, 11 }, ["nom du sort"] = { 2, 10 }, ["icône"] = { 16, 16 }, case = { 6, 16.5 }, mana = { 6, 2 }, sort = { 6, 12 } },
    forge = { groupe = { 14, 10 }, ["quête"] = { 6, 12 }, ["avancement"] = { 8.3, 9 }, ["nom du sort"] = { 2, 9 }, ["icône"] = { 14, 14 }, case = { 5, 8.5 }, mana = { 1, 3 }, sort = { 5, 10 } },
}
-- contacts d'un pixel entre voisins, mesurés
local TOUCH = { ["avancement|quête"] = { 18, 1 }, ["avancement|icône"] = { 1.3, 6 } }

for _, style in ipairs(STYLES) do for _, begin in ipairs({ start, startNew }) do
    local new = begin == startNew
    Test(style .. (new and "" or " d'avant") .. " : rien ne se chevauche, plaque la plus chargée possible", function()
        local S = begin(style)
        if not new and style == "column" then S.A.cfg.elements.healthText.size = 7 S.A:SettingsChanged() end      -- « 1% » au lieu de « 1 » : plus large
        S.Combat(true) S.me.level = 60
        local auras = {} for i = 1, 5 do auras[i] = { id = i, icon = 5, stacks = 3 } end
        local t = S.Add(full({ name = "Contremaître Mornepierre", hp = 100, level = 60, rank = "rareelite", auras = auras, cast = { name = "Trait de l'ombre", locked = true },
            tip = { { type = 8, text = "12/30" } }, threat = { player = me(3, 100) } }))
        S.combo = 5 S.Target(t) S.Advance(0.4)
        local w, box, names = S.W(t), {}, {}
        local s = S.EffectiveScale(w)
        local function add(name, o)
            local l, b, r, top = S.Box(o)
            if l then names[#names + 1] = name box[#names] = { l / s, b / s, r / s, top / s } end
        end
        add("case", w.body) add("nom", w.name) add("sort", w.cast) add("icône", w.cast.icon) add("nom du sort", w.castName) add("bouclier", w.cast.shield) if w.on.quest then add("quête", w.quest) add("avancement", w.quest.text) end add("marque", w.raid) if w.on.combo then add("combo", w.combo) end if w.on.power then add("mana", w.power) end add("vie", w.healthText)
        if w.on.level then add("niveau", w.level) end
        if w.on.group then add("groupe", w.group) end
        for _, f in ipairs(w.auras.list) do add("débuff", f) end
        if new then add("rang", w.rank[1]) end
        eq(#names >= (new and 12 or style == "simple" and 13 or 15), true, "éléments à l'écran : " .. #names)
        local bad = {}
        for i = 1, #names do for j = i + 1, #names do
            local a, b, A, B = box[i], box[j], names[i], names[j]
            local x, y = math.min(a[3], b[3]) - math.max(a[1], b[1]), math.min(a[4], b[4]) - math.max(a[2], b[2])
            if x > EPS and y > EPS then
                if B < A then A, B = B, A end
                local other = A == "bouclier" and B or B == "bouclier" and A
                if new and style == "column" and (other == "sort" or other == "icône") then other = nil end      -- posé exprès au bout de la colonne
                local max = other and (new and SHIELD.simple or SHIELD[style])[other] or TOUCH[A .. "|" .. B]
                if not (new and style == "column" and A == "bouclier" and (B == "sort" or B == "icône")) and not INSIDE[A .. "|" .. B] and not ((new or style == "simple") and COVERED[A .. "|" .. B]) and not (max and x <= max[1] + 0.05 and y <= max[2] + 0.05) then bad[#bad + 1] = ("%s sur %s : %.1f x %.1f"):format(A, B, x, y) end
            end
        end end
        eq(table.concat(bad, " ; "), "", "chevauchements")
    end)
end end

-- ---------------------------------------------------------------- aucun reste

-- Tout ce que le joueur voit de cette plaque : chaque région visible, sa place par rapport à la plaque, sa couleur, son texte
local function picture(S, w)
    local out = {}
    local cx, cy = w:GetCenter()
    local s = S.EffectiveScale(w)
    cx, cy = S.Reveal(cx) * s, S.Reveal(cy) * s
    local function walk(o)
        if not o._shown or S.Reveal(o._alpha) == 0 then return end
        for _, k in ipairs(o._regions) do
            if S.Visible(k) and (k._kind ~= "FontString" or S.Text(k) ~= "") then
                local l, b, r, t = S.Rect(k)
                if l and r > l and t > b then
                    out[#out + 1] = ("%s %.1f %.1f %.1f %.1f | %s | %s | %s %s"):format(k._kind, l - cx, b - cy, r - cx, t - cy, S.Color(k), S.Text(k), tostring(S.Reveal(k._tex)), tostring(S.Reveal(k._cell)))
                end
            end
        end
        for _, k in ipairs(o._kids) do walk(k) end
    end
    walk(w)
    table.sort(out)
    return out
end
local function samePicture(a, b, why)
    local n = math.max(#a, #b)
    for i = 1, n do if a[i] ~= b[i] then eq(a[i], b[i], why) end end
    eq(#a, #b, why)
end

Each("aucun reste d'un mob sur le suivant : même image qu'une plaque neuve", function(_, new)
    for _, combat in ipairs({ false, true }) do
        local S = new()
        S.Combat(combat)
        local loup = { name = "Loup", level = 20, hp = 70 }
        local t = S.Add(loup) S.Advance(0.6)
        local w, plate = S.W(t), S.plates[t]
        local want = picture(S, w)
        eq(#want > 3, true, "image non vide")
        S.Remove(t)
        t = S.Add(full({ cast = { name = "Soin", locked = true }, threat = { player = me(3, 100) } }), { plate = plate })
        S.combo = 4 S.Target(t) S.mouse = S.units[t] S.ns.Engine:Paint() S.Advance(0.6)
        eq(S.W(t) == w, true, "même cadre") eq(#picture(S, w) > #want + 6, true, "plaque chargée")
        S.Remove(t) S.mouse = nil
        t = S.Add(loup, { plate = plate }) S.Advance(0.6) eq(S.W(t) == w, true)
        samePicture(picture(S, w), want, "reste")
    end
end)

-- ---------------------------------------------------------------- changer de style à chaud

for _, from in ipairs(STYLES) do
    Test(from .. " vers chaque autre style, à chaud : même image que si on avait commencé par lui", function()
        for _, opt in ipairs({ {}, { noSecrets = true }, { plainCastDuration = true } }) do
            for _, combat in ipairs({ false, true }) do
                for _, to in ipairs(STYLES) do
                    local function play(first, fresh)
                        local S = (fresh and startNew or start)(first, { noSecrets = opt.noSecrets, plainCastDuration = opt.plainCastDuration })
                        S.Place("party", 36, "Mortemines") S.Combat(combat)
                        local a = S.Add(full({ threat = { player = me(3, 100) } }))                -- incante, m'attaque
                        local b = S.Add(full({ cast = false, channel = { name = "Drain", locked = true }, mana = false, threat = { player = me(0, 90), party1 = me(3, 100) } }))
                        local c = S.Add({ name = "Loup" })
                        S.combo = 3 S.Target(a) S.Advance(0.5)
                        if first ~= to then S.A:ApplyStyle(to) end S.A.cfg.elements.healthText.format = "value" S.A:SettingsChanged()
                        S.Advance(1)
                        return S, S.W(a), S.W(b), S.W(c), a, b
                    end
                    for _, fresh in ipairs({ false, true }) do if from ~= to then
                        local S1, a1, b1, c1 = play(to, true)
                        local wantA, wantB, wantC = picture(S1, a1), picture(S1, b1), picture(S1, c1)
                        local S, a, b, c, ta, tb = play(from, fresh)
                        local why = from .. " vers " .. to .. (combat and " en combat" or "")
                        eq(S.A.cfg.style, to)
                        samePicture(picture(S, a), wantA, why .. " : cible qui incante") samePicture(picture(S, b), wantB, why .. " : sort canalisé") samePicture(picture(S, c), wantC, why .. " : mob nu")
                        -- les morceaux propres à un seul style
                        eq(a.body.metal ~= nil and S.Visible(a.body.metal[1]), to == "forge", why .. " : cadre") eq(S.Visible(a.cast.line), false, why .. " : trait du voile")
                        eq(a.group ~= nil and S.Visible(a.group.bg), false, why .. " : carré plein") eq(S.Visible(a.cast.bg), S.A.cfg.elements.cast.place == "bar", why .. " : fond du sort")
                        -- et le sort se termine normalement
                        S.units[ta].cast = nil S.UnitEvent(ta, "UNIT_SPELLCAST_STOP") S.units[tb].channel = nil S.UnitEvent(tb, "UNIT_SPELLCAST_CHANNEL_STOP")
                        if S.A.cfg.elements.cast.ending then eq(S.Visible(a.cast), true) S.Advance(0.6) end
                        eq(S.Visible(a.cast), false) eq(S.Visible(b.cast), false) eq(S.Text(a.castName), "")
                        local l, _, r = S.Rect(b.health) local L, _, R = S.Rect(b.body) near(l, L, why) near(r, R, why .. " : la vie reprend la case")
                        local err = S.Check() if err then error(why .. " : " .. err, 0) end
                    end end
                end
            end
        end
    end)
end

Test("plaques en réserve pendant le changement : rhabillées à leur retour", function()
    for _, from in ipairs(STYLES) do for _, to in ipairs(STYLES) do
        local S = start(from)
        local t = S.Add(full()) S.Advance(0.3) local w, plate = S.W(t), S.plates[t] S.Remove(t)
        S.A:ApplyStyle(to) t = S.Add({ name = "Loup" }, { plate = plate }) S.Advance(0.3) eq(S.W(t) == w, true)
        local other = S.W((S.Add({ name = "Loup" }))) S.Advance(0.3)
        samePicture(picture(S, w), picture(S, other), from .. " vers " .. to)
    end end
end)

-- ---------------------------------------------------------------- aperçu

Test("aperçu : les cinq exemples dans les cinq styles, avec et sans aggro, tank et DPS", function()
    for _, style in ipairs(STYLES) do
        for _, role in ipairs({ "dps", "tank" }) do
            local S = start(style, nil, role)
            local w = S.ns.Plate:New(UIParent, true) w:SetPoint("CENTER") w:Show()
            for _, on in ipairs({ true, false }) do
                S.A.cfg.aggro.on = on S.ns.Plate:Style(w, S.A.cfg)
                for i = 1, 5 do
                    S.ns.Plate:Fake(w, i) eq(S.Visible(w.cast), i <= 2, "sort") eq(S.Visible(w.cast.shield), i == 2, "bouclier") eq(S.Visible(w.power), S.A.cfg.elements.power.on and (i == 1 or i == 3), "mana") eq(S.Visible(w.name), not S.A.cfg.compact and not (i <= 2 and S.A.cfg.elements.name.under))
                    if not on then eq(S.Visible(w.body.halo), false) if S.Visible(w.body.edge) then eq(S.Color(w.body.edge), "0.00 0.00 0.00", "bord sans aggro") end end
                    for _, key in ipairs(S.ns.Styles.ORDER) do local r = S.ns.Plate:Region(w, key) eq(r ~= nil, S.A.cfg.elements[key].on, "région " .. key) if r then eq(S.Rect(r) ~= nil, true, "région placée " .. key) end end
                end
            end
        end
    end
end)

-- ---------------------------------------------------------------- le pire cas du changement de parent

Test("parentScripts : si changer de parent relance les scripts du jeu, aucune erreur chez nous", function()
    local S = start("square", { parentScripts = true })
    for _ = 1, 3 do
        local m = full() local t = S.Add(m) S.Target(t) S.Advance(0.3) m.friend = true S.UnitEvent(t, "UNIT_FACTION") S.Slash("off") S.Slash("on") S.Remove(t)
    end
    eq(S.errors[1], nil)
    eq(#S.tainted > 0, true, "le simulateur voit bien le pire cas")
    if ENGINE == "lua51" then Say("pire cas, à vérifier en jeu : si SetParent relance les scripts, " .. #S.tainted .. " scripts d'affichage de Blizzard passeraient par l'addon dans cette partie") end
end)

Test("sort et mana dans la case, dans tous les styles, même avec une largeur de barre : la vie garde la plus grande part", function()
    for _, style in ipairs({ "simple", "square", "column", "block", "clean", "forge" }) do
        local S = Sim() S.Login() S.Old(style)
        local e = S.A.cfg.elements
        e.cast.place, e.cast.w, e.power.place, e.power.w, e.power.on = "side", 140, "side", 140, true
        S.A:SettingsChanged()
        local w = S.W((S.Add({ name = "A", mana = 5, cast = { name = "Soin" } })))
        local function wide(o) local l, _, r = S.Rect(o) return r - l end
        eq(S.Visible(w.cast) and S.Visible(w.power), true, style)
        eq(wide(w.health) >= wide(w.body) * 0.4, true, style .. " vie " .. wide(w.health) .. " sur " .. wide(w.body))
    end
end)

Test("bordure « Aucune » : rien sans aggro, le bord d'aggro reste", function()
    local S = Sim() S.Login(nil, { role = "dps" }) S.A.cfg.border = "none" S.A:SettingsChanged()
    local w = S.W((S.Add({ name = "A" })))
    eq(S.Visible(w.body.edge), false)
    S.Group("party", 2, {}) S.Combat(true)
    w = S.W((S.Add({ name = "B", combat = true, threat = { player = { state = 3, scaled = 100 } } }))) S.Advance(0.3)
    eq(S.Visible(w.body.edge), true, "aggro")
end)
