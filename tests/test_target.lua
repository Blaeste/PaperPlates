-- La cible : plus grande, bordée, devant ; les autres pâlissent.
-- Chaque cas passe dans les cinq styles.
local NORMAL, TARGET, OTHER
local function start(style)
    local S = Sim() S.Login() S.Old(style)
    local c = S.A.cfg
    NORMAL, OTHER = "1.00 1.00 sans", ("1.00 %.2f sans"):format(c.otherAlpha)
    TARGET = ("%.2f 1.00 %s"):format(c.targetScale, S.RGB(c.colors.target))
    return S
end
-- échelle, transparence, contour de cible : autour de la case, ou la bordure du jeu teintée (Forge)
local function look(S, t)
    local w, ring = S.W(t), "sans"
    local frame = w.body.metal and w.body.metal[3]
    if frame and S.Visible(frame) then
        if w.cfg.style == "forge" then eq(S.Visible(w.body.outline), false, "pas deux contours") end
        if S.Visible(w.body.outline) then ring = S.Color(w.body.outline) end
        if S.Color(frame) ~= "0.80 0.68 0.42" then ring = S.Color(frame) end
    elseif S.Visible(w.body.outline) then ring = S.Color(w.body.outline) end
    if w.on.group and w.cfg.elements.group.fill then eq(S.Visible(w.group.outline), ring ~= "sans", "contour du carré") end
    return ("%.2f %.2f %s"):format(w._scale, w._alpha, ring)
end
local function Each(name, f) for _, style in ipairs({ "square", "column", "block", "clean", "forge" }) do Test(style .. " : " .. name, function() f(start(style)) end) end end

Each("choisir, changer, perdre", function(S)
    local a, b, c = S.Add({ name = "A" }), S.Add({ name = "B" }), S.Add({ name = "C" })
    eq(look(S, a), NORMAL)
    S.Target(a) eq(look(S, a), TARGET) eq(look(S, b), OTHER) eq(look(S, c), OTHER) eq(S.W(a):GetFrameStrata(), "LOW")
    S.Target(b) eq(look(S, a), OTHER) eq(look(S, b), TARGET) eq(S.W(a):GetFrameStrata(), "BACKGROUND")
    S.Target(b) eq(look(S, b), TARGET)
    S.Target(nil) for _, t in ipairs({ a, b, c }) do eq(look(S, t), NORMAL) end
end)

Each("cible sans plaque, cible alliée", function(S)
    local a, g = S.Add({ name = "A" }), S.Add({ name = "Garde", friend = true })
    S.Target({ name = "Loin" }) eq(look(S, a), OTHER)
    S.Target(a) eq(look(S, a), TARGET) S.Target(g) eq(look(S, a), OTHER) eq(S.GameShown(g), true)
end)

Each("la plaque de la cible arrive après, ou part puis revient", function(S)
    local m = { name = "A", stay = true }
    S.Target(m)
    local b = S.Add({ name = "B" }) eq(look(S, b), OTHER)
    local a = S.Add(m) eq(look(S, a), TARGET)
    S.Remove(a) eq(look(S, b), OTHER)
    local n = S.Add({ name = "N" }) eq(look(S, n), OTHER, "la plaque réutilisée n'est plus la cible")
    a = S.Add(m) eq(look(S, a), TARGET)
end)

Each("la cible meurt : les autres reviennent", function(S)
    local a, b = S.Add({ name = "A" }), S.Add({ name = "B" })
    S.Target(a) S.Remove(a) eq(look(S, b), NORMAL)
end)

Each("bordure : fine, classique, aucune", function(S)
    local t = S.Add({ name = "A" })
    local w = S.W(t)
    S.A.cfg.aggro.edge = false
    if S.A.cfg.colors.target[3] == 1 then S.A.cfg.colors.target = { 1, 0.8, 0 } TARGET = ("%.2f 1.00 1.00 0.80 0.00"):format(S.A.cfg.targetScale) end      -- blanc : voir le Bug plus bas
    for _, c in ipairs({ { "thin", true }, { "classic", false }, { "none", false } }) do
        S.A.cfg.border = c[1] S.A:SettingsChanged() S.Target(nil) eq(S.Visible(w.body.edge), c[2], c[1]) eq(look(S, t):find("sans") ~= nil, true)
        eq(w.body.metal ~= nil and S.Visible(w.body.metal[1]), c[1] == "classic")
        S.Target(t) eq(look(S, t), TARGET, c[1] .. " : la cible se voit")
    end
end)

Each("réglage changé pendant qu'on a une cible", function(S)
    local a, b = S.Add({ name = "A" }), S.Add({ name = "B" })
    S.Target(a) S.A.cfg.targetScale = 1.5 S.A.cfg.otherAlpha = 0.4 S.A.cfg.colors.target = { 0, 1, 0 } S.A:SettingsChanged()
    eq(look(S, a), "1.50 1.00 0.00 1.00 0.00") eq(look(S, b), "1.00 0.40 sans")
end)

Test("bordure classique et cible blanche (réglage de Carré, Vertical et Bloc) : le cadre devient blanc", function()
    for _, style in ipairs({ "square", "column", "block" }) do
        local S = start(style)
        S.A.cfg.border = "classic" S.A:SettingsChanged()
        local t = S.Add({ name = "A" }) S.Target(t) eq(look(S, t), TARGET, style)
    end
end)
