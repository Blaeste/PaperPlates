-- 0.4.0 : les six styles sur la base du Classique, texte de vie, cadre de Forge, minuteurs, nom caché, passage de la 0.3.
local STYLES = { "simple", "square", "column", "block", "clean", "forge" }
local function start(style, opt) local S = Sim(opt) S.Login() S.A:ApplyStyle(style) S.A.cfg.elements.healthText.format = "value" S.A:SettingsChanged() return S end
local function relog(S, version, opt) PaperPlatesDB.version = version local db, char = PaperPlatesDB, PaperPlatesCharDB S = Sim(opt or { locale = "frFR" }) S.Login(db, char) return S end
local function life(S, kind) S.A.cfg.elements.healthText.format = kind S.A:SettingsChanged() end

Test("même langage partout : couleurs, fond, coins, débuffs, sort, aggro ; aucune icône de groupe", function()
    local S = Sim() S.Login() local New = function(s) return S.ns.Styles:New(s) end
    local a = New("simple")
    for _, style in ipairs(STYLES) do
        local c = New(style)
        for _, key in ipairs({ "hostile", "neutral", "tapped", "bg" }) do eq(S.RGB(c.colors[key]), S.RGB(a.colors[key]), style .. " " .. key) end
        eq(S.ns.Styles.Same(c.look, a.look), true, style .. " effets") eq(S.ns.Styles.Same(c.aggro, a.aggro), true, style .. " aggro")
        eq(c.elements.group.on, false, style) eq(c.look.groups, false) eq(c.texture .. c.font, a.texture .. a.font) eq(c.elements.healthText.format, "value")
        eq(c.elements.auras.wide and c.elements.cast.tight and c.elements.cast.time, true)
        eq(S.ns.Styles.Same(S.ns.Styles:Repair(c), c), true, "stable")
    end
end)

Test("vie : entière si elle tient, sinon abrégée ; trois choix ; secrète ou non", function()
    for _, opt in ipairs({ {}, { noSecrets = true } }) do
        for style, want in pairs({
            simple = { "2100", "345678", "1234567", "12M", "1234567 (100.0%)" }, square = { "2100", "345678", "1.2M", "12M", "1.2M\n100%" }, column = { "2100", "345K", "1.2M", "12M", "1.2M\n100%" },
            block = { "2100", "345678", "1234567", "12M", "1234567 (100.0%)" }, clean = { "2100", "345678", "1234567", "12M", "1.2M (100%)" }, forge = { "2100", "345678", "1234567", "12M", "1234567 (100.0%)" } }) do
            local S = start(style, opt)
            for i, hp in ipairs({ 2100, 345678, 1234567, 12345678 }) do
                local w = S.W((S.Add({ name = "A", hp = hp, maxHp = hp }))) life(S, "value") eq(S.Text(w.healthText), want[i], style)
                life(S, "percent") eq(S.Text(w.healthText), "100%", style)
                if i == 3 then life(S, "both") eq(S.Text(w.healthText), want[5], style) end
            end
            eq(S.errors[1], nil)
        end
    end
end)

Test("vie : le texte tient dans la case, au repos et en combat, pour toute largeur et taille", function()
    local S = start("square") local St, Room = S.ns.Styles, S.ns.Elements.health.Room
    for _, style in ipairs({ "square", "column" }) do
        for _, kind in ipairs({ "value", "both" }) do
            local c = St:New(style) c.elements.healthText.format = kind
            eq(S.ns.Plate.TextSize("healthText", c.elements.healthText, c) <= c.elements.health.w, true, style .. " " .. kind)
        end
    end
    for w = 16, 260, 7 do for size = 6, 24, 3 do local c = St:New("simple") c.elements.health.w, c.elements.healthText.size = w, size local n = Room(c) eq(n >= 3 and n <= 7, true) end end
end)

Test("vie : client sans paliers, ou qui les suit mal : jamais d'erreur", function()
    for _, opt in ipairs({ { oldNumbers = true }, {} }) do
        local S = start("square", opt)
        if not opt.oldNumbers then AbbreviateNumbers = function() return "???" end end
        local w = S.W((S.Add({ name = "A", hp = 345678, maxHp = 345678 }))) eq(S.Text(w.healthText) ~= "", true)
        S.A:ApplyStyle("block") eq(S.Text(w.healthText), "345678", "nombre entier, écrit directement") eq(S.errors[1], nil)
    end
end)

Test("le choix du texte de vie survit au changement de style, et ne compte pas comme un réglage perdu", function()
    local S = start("simple")
    for _, kind in ipairs({ "percent", "both", "value" }) do life(S, kind) eq(S.A:Edited(), false) for _, style in ipairs(STYLES) do S.A:ApplyStyle(style) eq(S.A.cfg.elements.healthText.format, kind, style) end end
    S.A.cfg.elements.name.x = 9 eq(S.A:Edited(), true)
end)

Test("Forge : cadre dessiné par nous, case du niveau au bout, aucun fichier du jeu, traits d'un nombre entier de points", function()
    for _, high in ipairs({ 768, 1080, 1440, 2160 }) do
        local S = start("forge") S.screenW, S.screenH = 2560, high S.A.cfg.scale = 0.7 S.A:SettingsChanged()
        local m = { name = "A", level = 21 } local t = S.Add(m) local w = S.W(t)
        for _, step in ipairs({ "repos", "combat", "cible" }) do
            if step == "combat" then m.combat = true S.UnitEvent(t, "UNIT_FLAGS") elseif step == "cible" then S.Target(t) end
            local f, why = w.body.metal, high .. " " .. step
            for i = 1, 6 do eq(f[i]._tex, "Interface\\Buttons\\WHITE8X8") eq(S.Visible(f[i]), true, why) end
            local l, b, r, top = S.Rect(w.health) local L, B, R, T = S.Rect(f[1]) local px = 768 / high
            local pad = (l - L) / px eq(math.abs(pad - math.floor(pad + 0.5)) < 0.01 and pad >= 4 - 0.01, true, why .. " : épaisseur " .. pad)
            eq(math.abs((l - L) - (T - top)) < 0.01 and math.abs((b - B) - (T - top)) < 0.01, true, "même épaisseur autour")
            local x, _, X = S.Rect(f[6]) local nl, _, nr = S.Rect(w.level) local n = (nl + nr) / 2
            eq(x > r and n > x and n < X and X < R, true, why .. " : niveau dans sa case, après la barre")
        end
        eq(S.Color(w.body.metal[3]), "1.00 0.82 0.00", "cible : doré") S.Target(nil) eq(S.Color(w.body.metal[3]), "0.80 0.68 0.42")
        S.A.cfg.elements.level.on = false S.A:SettingsChanged() eq(S.Visible(w.body.metal[6]), false, "sans niveau, pas de case")
        S.A:ApplyStyle("simple") eq(S.Visible(w.body.metal[1]), false) eq(S.errors[1], nil)
    end
end)

Test("nom caché pendant le sort quand le sort prend sa place, rendu après", function()
    for _, style in ipairs(STYLES) do
        local S = start(style) local m = { name = "Défias", cast = { name = "Soin" } } local t = S.Add(m) S.Target(t) local w = S.W(t)
        local under = S.A.cfg.elements.name.under eq(under, style == "simple" or style == "square" or style == "column")
        eq(S.Visible(w.name), not under, style) S.A:SettingsChanged() eq(S.Visible(w.name), not under, style .. " rhabillé") eq(S.Text(w.castName), "Soin")
        m.cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_STOP") S.Advance(1) eq(S.Visible(w.name), true, style .. " : fini")
        m.cast = { name = "Soin" } S.UnitEvent(t, "UNIT_SPELLCAST_START") S.A.cfg.elements.cast.on = false S.A:SettingsChanged() eq(S.Visible(w.name), true, style .. " : sort éteint")
        S.A.cfg.elements.cast.on = true S.A:SettingsChanged() eq(S.Visible(w.name), not under) S.Remove(t) local v = S.W((S.Add({ name = "B" }))) S.Target((S.units and "x")) eq(v.name._alpha or 1, 1, "le suivant a son nom")
    end
end)

Test("minuteurs : écrits par nous et plus petits que l'icône, larges ou carrées", function()
    for _, wide in ipairs({ true, false }) do for _, size in ipairs({ 10, 15, 26, 40 }) do
        local S = start("square") local a = S.A.cfg.elements.auras a.wide, a.size = wide, size S.A:SettingsChanged()
        local w = S.W((S.Add({ name = "A", auras = { { id = 1, icon = 1, dur = 30, stacks = 3 } } }))) local f = w.auras.list[1]
        eq(S.Visible(f.time), true) eq(f.time._size <= (wide and math.floor(size * 16 / 26 + 0.5) or size), true, "taille " .. f.time._size) eq(f.cd._SetHideCountdownNumbers, true, "pas ceux du jeu")
    end end
end)

local RAW = { simple = "full", square = "plain", column = "plain", block = "plain", clean = "percent", forge = "percent" }
local function customized(S, style, change)
    S.Old(style) if change then change(S.A.cfg) end S.A.cfg.look.groups, S.A.cfg.old = nil, nil
    if S.A.cfg.elements.healthText.format == S.ns.Styles:Old(style).elements.healthText.format then S.A.cfg.elements.healthText.format = RAW[style] end
end
Test("0.3 vers 0.4 : profil d'origine refait, sans copie ; Classique intact", function()
    for _, style in ipairs(STYLES) do
        local S = Sim() S.Login() customized(S, style) local was = S.A.Copy(S.A.cfg) S = relog(S, 4)
        eq(table.concat(S.A:Profiles(), ","), "Default", style) eq(S.A.cfg.style, style)
        if style == "simple" then was.look.groups, was.elements.healthText.format = false, "both" eq(S.ns.Styles.Same(S.A.cfg, was), true) eq(S.A.cfg.elements.healthText.format, "both", "« 2100 (100.0%) » reste") else eq(S.ns.Styles.Same(S.A.cfg, S.ns.Styles:New(style)), true, style) end
        S = relog(S, 5) eq(#S.A:Profiles(), 1)
    end
end)

Test("0.3 vers 0.4 : changements gardés, copie entière de l'ancien, une seule fois", function()
    for _, style in ipairs({ "square", "column", "block", "clean", "forge" }) do
        for _, moved in ipairs({ false, true }) do
            local S = Sim() S.Login() PaperPlatesDB.groups = { default = { boss = { 0, 1, 0 } } } PaperPlatesDB.mobs = { world = { n40 = { 0, 0, 1 } } }
            customized(S, style, function(c) c.scale, c.aggro.warnAt, c.colors.hostile, c.elements.name.size = 0.7, 90, { 0, 1, 1 }, 14 if moved then c.elements.name.y = 60 end end)
            PaperPlatesDB.profiles.Autre = S.A.Copy(S.A.cfg) local was = S.A.Copy(S.A.cfg)
            S = relog(S, 4) local c, St = S.A.cfg, S.ns.Styles
            eq(table.concat(S.A:Profiles(), ","), "Autre,Avant 0.4,Avant 0.4 : Autre,Default")
            eq(c.scale, 0.7) eq(c.aggro.warnAt, 90) eq(S.RGB(c.colors.hostile), "0.00 1.00 1.00") eq(c.elements.name.size, 14) eq(c.elements.healthText.format, "value") eq(c.elements.group.on, false) eq(c.look.mark, "corners")
            eq(c.elements.health.w, (moved and was or St:New(style)).elements.health.w, "disposition retouchée : gardée entière") if moved then eq(c.elements.name.y, 60) eq(c.elements.cast.place, was.elements.cast.place) end
            was.look.groups, was.elements.healthText.format = true, "percent" eq(St.Same(PaperPlatesDB.profiles["Avant 0.4"], was), true, "copie fidèle")
            eq(S.RGB(PaperPlatesDB.groups.default.boss), "0.00 1.00 0.00") eq(S.RGB(PaperPlatesDB.mobs.world.n40), "0.00 0.00 1.00")
            S = relog(S, 5) eq(#S.A:Profiles(), 4) eq(S.errors[1], nil)
        end
    end
end)

Test("« Avant 0.3 » : laissé tel quel, sauf s'il sert ; en partir donne les vraies couleurs du nouveau style", function()
    local S = Sim() S.Login() customized(S, "square", function(c) c.scale = 0.7 end) local P = PaperPlatesDB.profiles
    P["Avant 0.3"] = S.A.Copy(P.Default) P.Default = S.ns.Styles:Old("simple")
    S = relog(S, 4) eq(table.concat(S.A:Profiles(), ","), "Avant 0.3,Default") eq(S.A:UseProfile("Avant 0.3"), true) eq(S.A.cfg.elements.group.on, true) eq(S.A.cfg.look.groups, true)
    S.A:ApplyStyle("square") eq(S.RGB(S.A.cfg.aggro.colors.good), "0.42 0.42 0.84") eq(S.A.cfg.aggro.when, "always")
end)

Test("onglet Style : Chiffre, %, Les deux, d'un clic", function()
    local S = Sim({ locale = "frFR" }) S.allowMissing.GetRealZoneText = true S.Login({ picked = true }) S.Slash("") S.A:ApplyStyle("simple")
    local w = S.W((S.Add({ name = "A", hp = 2100, maxHp = 2100 })))
    for text, want in pairs({ ["%"] = "100%", ["Les deux"] = "2100 (100.0%)", ["Chiffre"] = "2100" }) do
        local hit for _, b in ipairs(S.Buttons(PaperPlatesOptionsFrame)) do if b.label and S.Text(b.label) == text and S.Visible(b) then hit = b end end
        if not hit then eq(nil, text, "bouton") else S.UserClick(hit) eq(S.Text(w.healthText), want) end
    end
end)

Test("0.3 vers 0.4 : le texte de vie choisi reste, avec une copie", function()
    for style, raw in pairs({ square = "percent", column = "percent", block = "percent", clean = "plain", forge = "plain" }) do
        local S = Sim() S.Login() customized(S, style) S.A.cfg.elements.healthText.format = raw S = relog(S, 4)
        eq(S.A.cfg.elements.healthText.format, "percent", style) eq(S.A.cfg.elements.health.w, S.ns.Styles:New(style).elements.health.w) eq(table.concat(S.A:Profiles(), ","), "Avant 0.4,Default")
        S = relog(S, 5) eq(S.A.cfg.old, nil) eq(PaperPlatesDB.profiles["Avant 0.4"].old, true, "la copie sait d'où elle vient")
        S.A:UseProfile("Avant 0.4") life(S, "both") S.A:ApplyStyle("clean") eq(S.A.cfg.elements.healthText.format, "both", "choisi dans la copie")
    end
end)

Test("0.3 vers 0.4 : icône de groupe réglée à la main : gardée", function()
    local S = Sim() S.Login() customized(S, "block", function(c) c.elements.group.size = 24 end) S = relog(S, 4)
    eq(S.A.cfg.elements.group.on, true) eq(S.A.cfg.elements.group.size, 24)
end)

Test("quatre couleurs de mobs : une case comme les autres, le changement de style garde l'aggro", function()
    local S = start("clean") S.A.cfg.look.groups, S.A.cfg.aggro.when = true, "group" life(S, "percent") S.A:ApplyStyle("block")
    eq(S.A.cfg.aggro.when, "group") eq(S.A.cfg.elements.healthText.format, "percent")
end)

Test("mode Modifier et aperçu : le nom choisi se voit, même s'il se cache pendant un sort", function()
    for _, style in ipairs({ "simple", "square", "column" }) do
        local S = Sim({ locale = "frFR" }) S.allowMissing.GetRealZoneText = true S.Login({ picked = true }) S.A:ApplyStyle(style) S.ns.OpenEditor()
        local function seen(root)
            local n = 0
            local function walk(f) for _, r in ipairs({ f:GetRegions() }) do if S.Text(r) == "Contremaître" and S.Visible(r) then n = n + 1 end end for _, c in ipairs({ f:GetChildren() }) do walk(c) end end
            walk(root) return n
        end
        S.ns.Options:Open("advanced", "health") eq(seen(PaperPlatesOptionsFrame), 0, style) S.ns.Options:Open("advanced", "name") eq(seen(PaperPlatesOptionsFrame), 1, style .. " : nom")
    end
end)
