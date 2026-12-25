-- Performance : 40 plaques, raid de 25, en combat, 60 s à 60 images par seconde, dans chaque style. Chiffres bruts.
-- Octets : ceux alloués par le code de l'addon seulement (le faux client retire les siens à chaque appel).
if jit then jit.off() end                          -- sinon le code compilé compte comme de la mémoire
local STYLES = { "simple", "square", "column", "block", "clean", "forge" }
local ROWS = {}
local function line(...) return ("%-24s %9s %9s %9s %9s %8s"):format(...) end
local function start(place, group, opt, style)
    local S = Sim(opt)
    S.Login(nil, { role = "dps" })
    S.A:ApplyStyle(style or "clean")
    if place then S.Place(place, 409, "Coeur") end
    if group then S.Group("raid", 25, { raid2 = "TANK", raid3 = "TANK" }, 5) end
    return S
end
local function newMob(i)
    local auras = {}
    for k = 1, i % 4 do auras[k] = { id = i * 10 + k, icon = 100 + k, stacks = k } end
    return { name = "Mob" .. i, npc = i % 7, level = 60 + i % 3, rank = i % 5 == 0 and "elite" or "normal", hp = 100, mana = i % 4 == 0 and 80 or nil, combat = true, auras = auras, quest = i % 10 == 0,
        tip = { { type = 8, text = "1/3" } }, mark = i <= 8 and i or nil, threat = { player = { state = 0, scaled = i * 2 }, [i % 3 == 0 and "raid7" or "raid2"] = { state = 3, scaled = 100 } } }
end
local function fill(S)
    local list = {}
    for i = 1, 40 do list[i] = newMob(i) S.Add(list[i]) end
    S.Advance(1, 1 / 60)
    return list
end

for _, style in ipairs(STYLES) do
Test(style .. " au repos : aucun travail par image, aucun OnUpdate par plaque", function()
    local S = start("raid", true, nil, style)
    fill(S)
    local per = 0
    for t = 1, 40 do local w = S.W("nameplate" .. t) if w._scripts.OnUpdate then per = per + 1 end end
    eq(per, 0, "OnUpdate posés sur des plaques")
    eq(#S.updaters <= 1, true, "au plus un OnUpdate dans tout l'addon")
    S.ResetCounters() S.Advance(10, 1 / 60)
    eq(S.nUpdates, 0, "OnUpdate hors combat") eq(S.nCalls, 0, "appels hors combat") eq(S.nWidget, 0, "dessins hors combat") eq(S.nEvents, 0)
    -- en combat mais sans aucun événement : seulement le balayage de l'aggro, deux fois par seconde
    S.Combat(true) S.Advance(2, 1 / 60) S.ResetCounters() S.Advance(10, 1 / 60)
    eq(S.nEvents, 0) eq(S.nCalls / 10 <= 260 and S.nWidget / 10 <= 500, true, "appels en combat calme : " .. S.nCalls / 10) eq(S.nUpdates / 10 <= 2.2, true, "images travaillées : " .. S.nUpdates / 10)
    ROWS[#ROWS + 1] = line(style .. " (calme)", ("%.1f"):format(S.nCalls / 10), ("%.1f"):format(S.nWidget / 10), "0.0", ("%.1f"):format(S.nUpdates / 10), "-")
end)

Test(style .. " : vie, mana, cible, aggro, incantation : aucune table créée", function()
    local S = start("raid", true, nil, style)
    local list = fill(S)
    S.Combat(true)
    -- mesure à vide : l'appel lui-même ne coûte rien
    for _ = 1, 100 do S.CallAddon("à vide", function() end) end
    collectgarbage() collectgarbage("stop")
    local function round()
        for i = 1, 40 do
            local t = list[i].token
            list[i].hp = 20 + i
            list[i].threat.player.scaled = (list[i].threat.player.scaled + 7) % 100
            S.UnitEvent(t, "UNIT_HEALTH") S.UnitEvent(t, "UNIT_POWER_UPDATE", "MANA") S.UnitEvent(t, "UNIT_THREAT_LIST_UPDATE")
            list[i].cast = { name = "Sort" } S.UnitEvent(t, "UNIT_SPELLCAST_START") list[i].cast = nil S.UnitEvent(t, "UNIT_SPELLCAST_STOP")
        end
        S.Target(list[3]) S.Target(list[4]) S.Target(nil)
        S.combo = 3 S.Target(list[5]) S.UnitEvent("player", "UNIT_POWER_UPDATE") S.Advance(1, 1 / 60)
    end
    round() round()
    S.ResetCounters()
    S.CallAddon("à vide", type, 1)
    round() round()
    collectgarbage("restart")
    eq(S.alloc["à vide"], 0, "à vide")
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_POWER_UPDATE", "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "OnUpdate" }) do
        if S.allocN[e] or e ~= "UNIT_POWER_UPDATE" then eq(S.allocN[e] > 0, true, e .. " reçu") end eq(S.alloc[e] or 0, 0, "octets alloués par " .. e)
    end
end)
end

-- Bornes par seconde, 3 % environ au-dessus de la mesure : { appels d'API, appels de cadres, OnEvent, Ko }
local MAX = {
    ["simple"] = { 1794, 2245, 401, 0.15 },
    ["simple refusée"] = { 1950, 2414, 401, 0.15 },
    ["square"] = { 1664, 2030, 401, 0.15 },
    ["column"] = { 1664, 2030, 401, 0.15 },
    ["block"] = { 1794, 2243, 401, 0.15 },
    ["clean"] = { 1794, 2243, 401, 0.15 },
    ["forge"] = { 1794, 2253, 401, 0.15 },
    ["square refusée"] = { 1821, 2200, 401, 0.15 },
    ["column refusée"] = { 1821, 2200, 401, 0.15 },
    ["block refusée"] = { 1950, 2412, 401, 0.15 },
    ["clean refusée"] = { 1950, 2412, 401, 0.15 },
    ["forge refusée"] = { 1950, 2422, 401, 0.15 },
}
for _, plain in ipairs({ true, false }) do
for _, style in ipairs(STYLES) do
Test(style .. " : 60 s de raid, " .. (plain and "durée d'incantation acceptée" or "durée refusée (secours)"), function()
    local S = start("raid", true, { plainCastDuration = plain }, style)
    local list = fill(S)
    S.Target(list[1])
    S.Combat(true)
    S.Advance(2, 1 / 60)
    local created, serial = S.Created(), 40
    for i = 1, 80 do                                -- échauffement : chaque plaque a déjà servi à toutes sortes de mobs
        local k = i % 40 + 1
        S.Remove(list[k].token) serial = serial + 1 list[k] = newMob(k) for a = 1, 5 do list[k].auras[a] = { id = 9000 + i * 10 + a, icon = 5 } end S.Add(list[k])
        list[k].cast = { name = "Sort" } S.UnitEvent(list[k].token, "UNIT_SPELLCAST_START") list[k].cast = nil S.UnitEvent(list[k].token, "UNIT_SPELLCAST_STOP")
        S.Target(list[k]) S.Advance(0.2, 0.1)
    end
    created = S.Created()
    S.ResetCounters()
    collectgarbage() collectgarbage("stop")
    local FPS, SEC = 60, 60
    local clock = os.clock()
    -- charge par seconde : 160 vies, 20 manas, 80 débuffs, 120 menaces, 10 menaces de membres, 8 incantations, 1 plaque, 1 cible sur 2 s
    local n = 0
    local function each(perSecond, frame, f)
        local before, after = math.floor((frame - 1) * perSecond / FPS), math.floor(frame * perSecond / FPS)
        for _ = before + 1, after do n = n + 1 f(list[(n * 7) % 40 + 1]) end
    end
    for frame = 1, FPS * SEC do
        each(160, frame, function(m) m.hp = (m.hp + 13) % 100 S.UnitEvent(m.token, "UNIT_HEALTH") end)
        each(20, frame, function(m) S.UnitEvent(m.token, "UNIT_POWER_UPDATE", "MANA") end)
        each(80, frame, function(m) if n % 3 == 0 then table.remove(m.auras, 1) m.auras[#m.auras + 1] = { id = 1e5 + n, icon = 7, stacks = 2 } end S.UnitEvent(m.token, "UNIT_AURA", nil) end)
        each(120, frame, function(m) m.threat.player.scaled = (m.threat.player.scaled + 11) % 101 S.UnitEvent(m.token, "UNIT_THREAT_LIST_UPDATE") end)
        each(10, frame, function() S.UnitEvent("raid" .. n % 25 + 1, "UNIT_THREAT_SITUATION_UPDATE") end)
        each(4, frame, function(m) m.cast = { name = "Sort" } S.UnitEvent(m.token, "UNIT_SPELLCAST_START") end)
        each(4, frame, function(m) m.cast = nil S.UnitEvent(m.token, "UNIT_SPELLCAST_STOP") end)
        each(1, frame, function(m) for k, x in ipairs(list) do if x == m then S.Remove(m.token) list[k] = newMob(k) S.Add(list[k]) break end end end)
        each(0.5, frame, function(m) S.combo = n % 6 S.Target(m) end)
        S.Step(1 / FPS)
        if frame % (FPS * 5) == 0 then collectgarbage("collect") collectgarbage("stop") end
    end
    clock = os.clock() - clock
    collectgarbage("restart")
    eq(S.Created(), created, "cadres créés pendant la minute (plaques réutilisées)")
    if plain then eq(S.nUpdates <= FPS * SEC, true, "un seul OnUpdate par image au plus")
    else eq(S.nUpdates > FPS * SEC, true, "secours : une barre d'incantation à l'écran avance par image") end
    local bytes = 0
    for _, b in pairs(S.alloc) do bytes = bytes + b end
    local function r(v) return ("%.1f"):format(v / SEC) end
    local kb = bytes / 1024 / SEC
    ROWS[#ROWS + 1] = line(style .. (plain and "" or " (refusée)"), r(S.nCalls), r(S.nWidget), r(S.nEvents), r(S.nUpdates), ("%.2f"):format(kb))
    local max = MAX[style .. (plain and "" or " refusée")]
    if max then
        for i, v in ipairs({ S.nCalls / SEC, S.nWidget / SEC, S.nEvents / SEC, kb }) do
            eq(v <= max[i], true, ({ "appels d'API", "appels de cadres", "OnEvent", "Ko" })[i] .. " par seconde : " .. ("%.2f"):format(v) .. ", borne " .. max[i])
        end
    end
    for _, e in ipairs({ "UNIT_HEALTH", "UNIT_POWER_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_AURA", "OnUpdate", "PLAYER_TARGET_CHANGED" }) do
        -- le zéro exact est contrôlé au-dessus ; ici le ramasseur passe toutes les 5 s et la pile de Lua se redimensionne.
        -- Une table vide par appel ferait au moins 32 octets.
        if S.allocN[e] or e ~= "UNIT_POWER_UPDATE" then eq(S.alloc[e] / S.allocN[e] < 4, true, "octets alloués par " .. e .. " : " .. S.alloc[e] / S.allocN[e]) end
    end
end)
end
end
if ENGINE == "lua51" then
    Say(line("40 plaques, par seconde", "API", "cadres", "OnEvent", "OnUpdate", "Ko"))
    for _, r in ipairs(ROWS) do Say(r) end
end

Test("élément éteint : aucun cadre créé, aucun événement demandé", function()
    local BY = { cast = "UNIT_SPELLCAST_START", power = "UNIT_POWER_UPDATE", auras = "UNIT_AURA" }
    local function plate(off)
        local S = Sim() S.Login() S.Old("forge") local e = S.A.cfg.elements e.healthText.on, e.castName.on = true, true S.A:SettingsChanged()
        if off then S.A.cfg.elements[off].on = false S.A:SettingsChanged() end
        local before = #S.frames
        local w = S.W((S.Add(newMob(4)))) S.Advance(0.3)
        return #S.frames - before, w, S
    end
    local all = plate()
    for _, key in ipairs({ "group", "name", "level", "healthText", "cast", "castName", "power", "auras", "quest", "combo", "aggro", "raid" }) do
        local count, w = plate(key)
        eq(count < all, true, key .. " : moins d'objets (" .. count .. " / " .. all .. ")") eq(w[key], nil, key)
        if BY[key] then eq(w._events[BY[key]], nil, BY[key]) end
    end
end)
