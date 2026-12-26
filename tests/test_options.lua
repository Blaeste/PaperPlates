-- L'éditeur (PaperPlates_Options), chargé comme par le jeu d'après son .toc.
do
    local S = Sim()
    if not S.HasAddon("PaperPlates_Options") then
        Say("PaperPlates_Options n'est pas encore là : rien à tester")
        return
    end
end

local function same(a, b, path)
    if type(a) ~= "table" then eq(a, b, path) return end
    if type(b) ~= "table" then error(path .. " : table attendue") end
    for k, v in pairs(a) do same(v, b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(path .. " : en trop " .. tostring(k)) end end
end
-- Quoi que fasse le joueur, les réglages restent complets et bornés
local function sane(S, where) same(S.ns.Styles:Repair(S.A.cfg), S.A.cfg, where) end

local function start(opt, db)
    opt = opt or {}
    opt.locale = opt.locale or "enUS"
    local S = Sim(opt)
    S.Login(db)
    S.mouseX, S.mouseY = 900, 500
    S.allowMissing.GetRealZoneText = true         -- une autre version du jeu peut ne pas l'avoir
    return S
end
local function window(S) return PaperPlatesOptionsFrame end
local function button(S, root, text)
    for _, b in ipairs(S.Buttons(root)) do
        if b.label and S.Text(b.label) == S.ns.L[text] then return b end
    end
end
local function press(S, root, text) S.UserClick(button(S, root, text) or error("bouton introuvable : " .. text, 2)) end
local function tab(S, key) S.ns.Options:Open(key) end
-- carte n° i de l'accueil ou de l'onglet Style
local function card(S, root, i)
    for _, b in ipairs(S.Buttons(root)) do
        if b.chosen then
            i = i - 1
            if i == 0 then return b end
        end
    end
end

Test("rien n'est chargé avant l'ouverture ; /pp ouvre et ferme", function()
    local S = start()
    eq(S.ns.Options, nil) eq(rawget(_G, "PaperPlatesOptionsFrame"), nil)
    S.Slash("")
    eq(S.Visible(window(S)), true, "ouvert")
    S.Slash("")
    eq(S.Visible(window(S)), false, "fermé")
    PaperPlates_OpenEditor() eq(S.Visible(window(S)), true) PaperPlates_OnCompartmentClick() eq(S.Visible(window(S)), false)
end)

Test("Échap ferme la fenêtre", function()
    local S = start()
    S.Slash("")
    local found = false
    for _, name in ipairs(UISpecialFrames) do found = found or _G[name] == window(S) end
    eq(found, true, "dans UISpecialFrames")
end)

Test("fermé : l'éditeur ne coûte rien par image", function()
    local S = start()
    S.Slash("") S.Advance(0.2) S.Slash("") S.Advance(0.2)
    S.ResetCounters()
    S.Advance(1)
    eq(S.nUpdates, 0, "OnUpdate reçus")
end)

-- Clique une fois chaque bouton visible de chaque onglet, bouge chaque curseur, tape dans chaque zone de texte
Test("tous les onglets, tous les boutons", function()
    local S = start(nil, { mobs = { world = { n40 = { 1, 0, 0, name = "Kobold", level = 5 } },   } })
    S.Add({ name = "Kobold", npc = 40 })
    S.Slash("")
    local win = window(S)
    local done, clicks = {}, 0
    local function all()
        local again = true
        while again do
            again = false
            for _, f in ipairs(S.frames) do
                if not done[f] and f._shown and S.Visible(f) and f._scripts then
                    local under, close = false, false
                    local p = f
                    while p do if p == win then under = true end p = p._parent end
                    if (under or f._strata == "DIALOG" or f._strata == "FULLSCREEN_DIALOG" or f._strata == "TOOLTIP") and f._name ~= "PaperPlatesEditFrame" and (f._scripts.OnClick or f._kind == "EditBox" or f._kind == "Slider" or f._scripts.OnMouseDown) then
                        done[f] = true
                        again = true
                        clicks = clicks + 1
                        S.Script(f, "OnEnter")
                        S.Script(f, "OnMouseDown", "LeftButton") S.mouseX = S.mouseX + 7 S.Advance(0.05) S.Script(f, "OnMouseUp", "LeftButton")
                        if f._kind == "EditBox" then S.UserType(f, "12") S.Script(f, "OnEnterPressed") S.UserType(f, "zz\n|cff") S.Script(f, "OnEscapePressed")
                        elseif f._kind == "Slider" then S.UserSlide(f, f._max) S.UserSlide(f, f._min)
                        elseif f._scripts.OnClick then S.UserClick(f) end
                        S.Script(f, "OnMouseWheel", -1) S.Script(f, "OnMouseWheel", 1)
                        S.Script(f, "OnLeave")
                        if S.picker and S.Visible(ColorPickerFrame) then S.PickColor(0.2, 0.4, 0.6) end
                        if S.errors[1] then error("bouton n° " .. clicks .. " (" .. f._kind .. " « " .. S.Text(f._label or f.text) .. " ») : " .. S.errors[1], 0) end
                        sane(S, "après le bouton " .. clicks)
                        if not win._shown then S.Slash("") end
                        break
                    end
                end
            end
        end
    end
    for _, key in ipairs({ "style", "zone", "aggro", "advanced" }) do
        S.ns.Options:Open(key) S.Advance(1)
        all()
    end
    for _, key in ipairs(S.ns.Styles.ORDER) do S.ns.Options:Open("advanced", key) all() end
    S.ns.Options:Open("advanced", "health") press(S, win, "Effets") all() S.ns.Options:Open("advanced", "health") press(S, win, "Général") all()
    -- puis chaque onglet et chaque ligne, avec tout ce qu'ils découvrent
    for _, b in ipairs(S.Buttons(win)) do
        if not win._shown then S.Slash("") end           -- la croix ferme
        if S.Visible(b) then S.UserClick(b) all() S.UserClick(b) all() sane(S, "au deuxième clic") end
    end
    eq(clicks > 200, true, "boutons trouvés : " .. clicks)
    S.Advance(1)
    -- la portée des plaques est un réglage du jeu, que ce curseur a le droit d'écrire ; rien d'autre
    for i = #S.settings, 1, -1 do if S.settings[i]:find("^nameplateMaxDistance=") then table.remove(S.settings, i) end end
end)

Test("panneau de mob : couleur, autre couleur annulée, enlever ; rien en donjon", function()
    local S = start()
    local t = S.Add({ name = "Kobold", npc = 40 })
    S.mouse = S.units[t]
    local before = S.Color(S.W(t).health)
    S.Slash("mob")
    local panel = PaperPlatesMobFrame
    eq(S.Visible(panel), true, "panneau ouvert")
    eq(button(S, panel, "Enlever la couleur")._enabled, false, "rien à enlever")
    press(S, panel, "Autre couleur")
    S.PickColor(0.2, 0.4, 0.6)
    eq(PaperPlatesDB.mobs.world.n40[2], 0.4, "enregistrée pour ce mob")
    eq(PaperPlatesDB.mobs.world.n40.name, "Kobold")
    eq(S.Color(S.W(t).health) ~= before, true, "couleur changée")
    press(S, panel, "Autre couleur")
    S.PickColor(0, 0, 0, true)
    eq(PaperPlatesDB.mobs.world.n40[2], 0.4, "annuler remet l'ancienne")
    press(S, panel, "Enlever la couleur")
    eq(PaperPlatesDB.mobs.world, nil, "enlevée")
    eq(S.Color(S.W(t).health), before)
    press(S, panel, "Autre couleur")
    S.PickColor(0, 0, 0, true)
    eq(PaperPlatesDB.mobs.world, nil, "annuler sans ancienne couleur n'en laisse pas")
    panel:Hide()
    S.Place("party", 36, "Mortemines")
    S.ns.Options:OpenMob(S.ns.Mobs:Pick())
    eq(S.Visible(panel), false, "pas en donjon")
    S.mouse = nil
    S.chat = {}
    S.Slash("mob")
    eq(#S.chat, 1, "explication sans mob")
end)

-- ---------------------------------------------------------------- onglets

Test("Toggle : Style dehors, Zone en donjon ; Open accepte n'importe quoi", function()
    local S = start()
    S.Slash("")
    eq(button(S, window(S), "Modifier la plaque") ~= nil, true, "onglet Style")
    S.Slash("")
    S.Place("party", 36, "Mortemines")
    S.Slash("")
    eq(button(S, window(S), "Pour ce donjon") ~= nil, true, "onglet Zone")
    tab(S, "inconnu")
    eq(button(S, window(S), "Modifier la plaque") ~= nil, true)
end)

Test("style : un clic applique à chaud ; réglages à la main : deux clics", function()
    local S = start() S.A:ApplyStyle("square")
    local t = S.Add({ name = "Kobold", npc = 40, mana = 5 })
    S.Slash("")
    S.A.cfg.aggro.warnAt = 90                       -- un choix d'aggro n'est pas perdu : pas de question
    for i, s in ipairs(S.ns.Styles.LIST) do
        S.UserClick(card(S, window(S), i))
        eq(S.A.cfg.style, s[1], "style n° " .. i)
        eq(S.W(t).base, S.A.cfg, "plaque rhabillée")
        eq(S.A.cfg.aggro.warnAt, 90)
    end
    S.A.cfg.elements.name.x = 5
    S.UserClick(card(S, window(S), 1))
    eq(S.A.cfg.style, "forge", "premier clic : demande")
    S.Script(card(S, window(S), 1), "OnLeave")
    S.UserClick(card(S, window(S), 1))
    eq(S.A.cfg.style, "forge", "la souris est partie : redemande")
    S.UserClick(card(S, window(S), 1))
    eq(S.A.cfg.style, "simple", "second clic : applique")
end)

Test("aggro : la question du rôle, puis le reste derrière un bouton", function()
    local S = start()
    S.Slash("") tab(S, "aggro")
    eq(button(S, window(S), "Moins de réglages"), nil)
    press(S, window(S), "Tank")
    eq(S.A:Role(), "tank")
    press(S, window(S), "Plus de réglages")
    eq(button(S, window(S), "Moins de réglages") ~= nil, true)
end)

Test("un champ inutile disparaît quand la place change", function()
    local S = start()
    S.Slash("") S.ns.Options:Open("advanced", "cast")
    local function count()
        local n = 0
        for _, f in ipairs(S.frames) do if f._kind == "Slider" and f._SetOrientation == "HORIZONTAL" and S.Visible(f) then n = n + 1 end end
        return n
    end
    eq(count(), 0, "voile : aucune taille, aucune place")
    S.A.cfg.elements.cast.place = "bar" S.A:SettingsChanged()
    eq(count(), 5, "barre à part")
    S.A.cfg.elements.cast.place = "side" S.A:SettingsChanged()
    eq(count(), 1, "colonne : la largeur")
end)

-- ---------------------------------------------------------------- premier lancement

local function first(db, locale)
    local S = start({ locale = locale }, db or { picked = false })
    S.Advance(5)
    return S
end

Test("accueil : une seule fois, choisir montre la suite", function()
    local S = first()
    local win = PaperPlatesWelcomeFrame
    eq(S.Visible(win), true)
    eq(button(S, win, "Modifier la plaque"), nil, "rien de plus avant le choix")
    S.UserClick(card(S, win, 4))
    eq(S.A.cfg.style, "block") eq(PaperPlatesDB.picked, true)
    eq(S.Visible(win), true, "les deux suites")
    press(S, win, "Couleurs des mobs d'ici")
    eq(S.Visible(win), false) eq(S.Visible(window(S)), true)
end)

Test("accueil fermé sans choisir : le style en place, et plus jamais", function()
    local S = first(nil, "frFR")
    PaperPlatesWelcomeFrame:Hide()
    eq(S.A.cfg.style, "simple") eq(PaperPlatesDB.picked, true)
    S.ns.Welcome() S.Advance(5)
    eq(S.Visible(PaperPlatesWelcomeFrame), false)
end)

Test("accueil après la 0.1.0, puis mode Modifier", function()
    local S = first({ version = 1, migrated = true, profiles = { Default = { style = "modern" } } })
    local win = PaperPlatesWelcomeFrame
    eq(S.Text(win.line), S.ns.L["Les styles ont changé. Choisis le tien."])
    S.UserClick(card(S, win, 1))
    press(S, win, "Modifier la plaque")
    eq(S.Visible(win), false) eq(S.Visible(PaperPlatesEditFrame), true)
end)

-- ---------------------------------------------------------------- profils

Test("profils : créer, copier, supprimer en deux clics, exporter puis importer", function()
    local S = start()
    S.Slash("") tab(S, "advanced") press(S, window(S), "Profils")
    local edit
    for _, f in ipairs(S.frames) do if f._kind == "EditBox" and S.Visible(f) then edit = f end end
    press(S, window(S), "Créer")
    eq(#S.A:Profiles(), 1, "sans nom : refusé")
    S.UserType(edit, "Raid") press(S, window(S), "Créer")
    eq(S.A.char.profile, "Raid")
    S.UserType(edit, "Raid 2") press(S, window(S), "Copier l'actuel")
    eq(#S.A:Profiles(), 3)
    local delete = button(S, window(S), "Supprimer le profil actuel")
    S.UserClick(delete) eq(#S.A:Profiles(), 3, "demande") S.UserClick(delete) eq(#S.A:Profiles(), 2)
    press(S, window(S), "Exporter")
    local text = S.Text(S.focus)
    eq(text:sub(1, 4), "PP2:")
    press(S, window(S), "Importer")
    S.UserType(S.focus, text)
    press(S, PaperPlatesTextFrame, "Vérifier") press(S, PaperPlatesTextFrame, "Ajouter ce profil")
    eq(#S.A:Profiles(), 3, "importé")
end)

-- ---------------------------------------------------------------- mise en page

-- Largeur probable d'un texte, d'après les largeurs réelles d'Arial Narrow ; la police des titres est environ 1,3 fois plus large
local WIDTH = {}
for c in ("iljtfr.,:;'!()/ I"):gmatch(".") do WIDTH[c] = 0.24 end
for c in ("mwMW%"):gmatch(".") do WIDTH[c] = 0.68 end
local function natural(fs, s)
    local w = 0
    for c in s:gmatch("[^\128-\191]") do w = w + (WIDTH[c] or c:find("%u") and 0.57 or 0.45) end
    return w * fs._size * (tostring(fs._font):find("FRIZ") and 1.3 or 1)
end
local CONTROL = { Button = true, CheckButton = true, EditBox = true, Slider = true }

-- Aucun texte ni commande visible ne sort de la fenêtre, ne se coupe, ni n'en recouvre un autre
local function layout(S, root, where)
    local items = {}
    local L, B, R, T = S.Rect(root)
    local function add(o, up, name, l, b, r, t)
        if not l then error(where .. " : accroché à rien : " .. name, 0) end
        if l < L - 5 or r > R + 5 or b < B - 1 or t > T + 5 then error(where .. " : sort de la fenêtre : " .. name, 0) end
        items[#items + 1] = { o = o, up = up, name = name, l = l, b = b, r = r, t = t }
    end
    local function walk(f, up)
        if not f._shown or f._SetClipsChildren or f._kind == "ScrollFrame" then return end      -- ils ont leur propre cadre
        if CONTROL[f._kind] then
            local l, b, r, t = S.Rect(f)
            if rawget(f, "SetSelected") then r = r - 8 end                         -- ombre transparente des onglets
            up = add(f, up, f._kind .. " " .. S.Text(f.label or f.text), l, b, r, t) or items[#items]
        end
        for _, x in ipairs(f._regions) do
            local s = x._kind == "FontString" and x._shown and S.Text(x) or ""
            if s ~= "" then
                local l, b, r, t = S.Rect(x)
                if not l then error(where .. " : accroché à rien : " .. s, 0) end
                local w, box = natural(x, s), r - l
                local two = x._w > 0 or #x._points > 1
                if two and x._SetWordWrap ~= false then
                    local lines = math.ceil(w * 1.08 / box)
                    if lines > 1 and lines * x._size * 1.2 > t - b + 2 then error(where .. " : texte trop haut : " .. s, 0) end
                elseif two and not s:find(", ") and w > box + 1 then
                    error(where .. " : texte coupé (" .. math.floor(w) .. " > " .. math.floor(box) .. ") : " .. s, 0)
                end
                w = math.min(w, box)
                if two and x._justify == "LEFT" then r = l + w elseif two and x._justify == "RIGHT" then l = r - w
                elseif two then l, r = (l + r - w) / 2, (l + r + w) / 2 end
                add(x, up, "« " .. s .. " »", l, b, r, t)
            end
        end
        for _, k in ipairs(f._kids) do walk(k, up) end
    end
    walk(root)
    local function under(a, b)
        while a do if a == b then return true end a = a.up end
    end
    for i, a in ipairs(items) do
        for j = i + 1, #items do
            local b = items[j]
            local over = math.min(a.r, b.r) - math.max(a.l, b.l) > 1 and math.min(a.t, b.t) - math.max(a.b, b.b) > 1
            if over and not under(a, b) and not under(b, a) then error(where .. " : " .. a.name .. " recouvre " .. b.name, 0) end
        end
    end
    eq(#items > 1, true, where .. " : éléments trouvés")
end

local function capture(S)                          -- la table privée de PaperPlates_Options
    local real = S.LoadFile
    S.LoadFile = function(rel, ns)
        if rel:find("^PaperPlates_Options") then S.O = ns end
        return real(rel, ns)
    end
end
local function mobs(n, name)
    local out = {}
    for i = 1, n do out[i] = { id = i, name = name .. " " .. i, min = 18, max = 20, rank = "elite" } end
    return out
end

for _, lang in ipairs({ "frFR", "enUS" }) do
    Test("mise en page, " .. lang, function()
        local S = start({ locale = lang })
        S.binding = "SHIFT-F6"
        capture(S)
        S.Slash("")
        local win = window(S)
        for i, s in ipairs(S.ns.Styles.LIST) do
            S.UserClick(card(S, win, i)) layout(S, win, "style " .. s[1])
            S.ns.Options:Open("advanced")
            for _, key in ipairs(S.ns.Styles.ORDER) do S.ns.Options:Open("advanced", key) layout(S, win, s[1] .. ", " .. key) end
            S.ns.Options:Open("style")
        end
        S.A.cfg.elements.name.x = 3 S.UserClick(card(S, win, 2)) layout(S, win, "style, demande")
        for _, role in ipairs({ "Tank", "DPS ou soigneur" }) do
            tab(S, "aggro") press(S, win, role) layout(S, win, "aggro " .. role)
        end
        press(S, win, "Plus de réglages") layout(S, win, "aggro, tout")
        tab(S, "advanced") press(S, win, "Effets") layout(S, win, "effets") press(S, win, "Général") layout(S, win, "général") press(S, win, "Profils") layout(S, win, "profils")
        press(S, win, "Créer") layout(S, win, "profils, message")
        S.Slash("off") layout(S, win, "désactivé") S.Slash("on")

        local list = { groups = { boss = mobs(12, "Seigneur Aussi Long"), caster = mobs(2, "Mage"), melee = {}, small = {} }, unsure = mobs(40, "Gardien des profondeurs"),
            mobs = mobs(30, "Marcheur des bois"), source = { installed = false } }
        local later
        S.O.Zone.Load = function(_, _, _, fn) later = fn end
        tab(S, "zone") layout(S, win, "dehors, attente") later(list) layout(S, win, "dehors")
        for _, b in ipairs(S.Buttons(win)) do if b.mob then S.UserClick(b) break end end
        layout(S, win, "dehors, mob choisi")
        S.binding = nil
        S.Slash("") S.Place("party", 36, "Mortemines") S.Slash("")
        layout(S, win, "donjon, attente") later(list) layout(S, win, "donjon")
        for _, b in ipairs(S.Buttons(win)) do if b.key then S.UserClick(b) layout(S, win, "donjon " .. b.key) end end
        S.Slash("") S.Place("none", nil, nil)

        local t = S.Add({ name = "Kobold", npc = 40 }) S.mouse = S.units[t]
        S.Slash("mob") layout(S, PaperPlatesMobFrame, "mob")
        S.ns.Options:Welcome() layout(S, PaperPlatesWelcomeFrame, "accueil")
        S.UserClick(card(S, PaperPlatesWelcomeFrame, 2)) layout(S, PaperPlatesWelcomeFrame, "accueil, suite")
        S.Slash("edit") layout(S, PaperPlatesEditFrame, "barre du mode Modifier")
        S.O.StopEdit()
        S.Slash("diag show") layout(S, PaperPlatesTextFrame, "texte")
    end)
end

Test("relevé affiché, éditeur en combat et sans atlas", function()
    local S = start()
    S.noAtlas = true
    S.Add({ name = "A" })
    S.Combat(true)
    S.Slash("diag") S.Advance(4) S.Slash("diag show") S.Slash("")
    eq(S.Visible(window(S)), true)
    S.A:ApplyStyle("forge")
    S.Combat(false) S.Slash("")
end)

Test("dossier absent : un message, pas d'erreur", function()
    local S = start({ locale = "frFR" })
    S.noOptions = true
    S.Slash("") eq(S.ChatHas("PaperPlates_Options"), true) S.Slash("diag show")
end)
