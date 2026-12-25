-- Robustesse : chaque fonction du jeu utilisée par le noyau est retirée, rendue fautive, puis rendue secrète, une par une.
-- Le scénario complet est rejoué ; aucune erreur Lua n'est permise.
local function scenario(opt, before)
    opt.locale = "enUS"
    if opt.fakeOptions == nil then opt.fakeOptions = true end      -- le noyau seul ; l'éditeur a ses propres tests
    local S = Sim(opt)
    if before then before(S) end
    S.Login(nil, { role = "tank" })
    -- un style de plus à chaque partie jouée ; tous les textes allumés
    local nth = 0
    local function style()
        nth = nth % #S.STYLES + 1
        S.A:ApplyStyle(S.STYLES[nth])
        local e = S.A.cfg.elements
        e.aggroText.on, e.level.on, e.healthText.on, e.healthText.format = true, true, true, "both"
        S.A:SettingsChanged()
    end
    style()
    S.Group("party", 5, { party1 = "TANK" })
    local mobs = {}
    for i = 1, 4 do
        mobs[i] = { name = "Mob" .. i, npc = i, level = 15 + i * 2, rank = "elite", mana = i % 2 == 0 and 50 or nil, hp = 30, combat = true, quest = true, mark = i, tip = { { type = 8, text = "1/3" } },
            auras = { { id = i, icon = 5, stacks = 3 }, { id = i + 9, icon = 6 } }, threat = { player = { state = i - 1, scaled = 40 * i, lead = 1 }, party2 = { state = 3, scaled = 100 } } }
    end
    mobs[4].player, mobs[4].class = true, "MAGE"
    local function events(t, m)
        m.cast = { name = "Soin", locked = true } S.UnitEvent(t, "UNIT_SPELLCAST_START") S.UnitEvent(t, "UNIT_SPELLCAST_INTERRUPTIBLE")
        m.cast = nil m.channel = { name = "Drain" } S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_START") m.channel = nil S.UnitEvent(t, "UNIT_SPELLCAST_CHANNEL_STOP")
        for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER", "UNIT_AURA", "UNIT_THREAT_LIST_UPDATE", "UNIT_FLAGS", "UNIT_FACTION", "UNIT_LEVEL", "UNIT_NAME_UPDATE",
            "UNIT_CLASSIFICATION_CHANGED" }) do S.UnitEvent(t, e) end
    end
    local function play()
        local t = {}
        for i = 1, 4 do t[i] = S.Add(mobs[i]) end
        local g = S.Add({ name = "Garde", friend = true })
        S.combo = 3
        S.Target(t[1]) S.mouse = mobs[2] S.UnitEvent("player", "UNIT_POWER_UPDATE") S.Fire("COMBO_TARGET_CHANGED")
        for i = 1, 4 do events(t[i], mobs[i]) end
        S.Advance(0.6)
        S.Fire("RAID_TARGET_UPDATE") S.Fire("QUEST_LOG_UPDATE") S.Fire("PLAYER_LEVEL_UP", 21) S.UnitEvent("player", "UNIT_THREAT_SITUATION_UPDATE") S.UnitEvent("pet", "UNIT_PET")
        S.Advance(0.7)
        local pick = S.ns.Mobs:Pick()
        if pick and pick.exactKey then S.ns.Mobs:Set("world", pick.exactKey, 0, 0, 1) end
        S.ns.Mobs:SetGroup(S.ns.Mobs:Context(), "melee", 0, 1, 0) S.ns.Engine:Paint()
        S.bosses[1] = mobs[1] S.Fire("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
        style() S.Advance(0.3)
        S.Slash("status") S.Slash("dps") S.Advance(0.7) S.Slash("tank") S.Slash("mob") S.ns.Diag:Report()
        S.Target(t[2]) S.Remove(t[1]) S.Remove(g) S.Target(nil)
        for i = 2, 4 do S.Remove(t[i]) end
        S.bosses = {}
    end
    S.Slash("diag")
    play() S.Combat(true) play()
    S.Place("raid", 409, "Coeur") S.Group("raid", 25, { raid2 = "TANK" }, 5) play()
    S.Combat(false) S.Slash("off") S.Slash("on") S.Slash("") S.Slash("") S.Advance(4)
    return S
end

local used = {}
Test("scénario complet, sans panne", function()
    local S = scenario({})
    for name in pairs(S.calls) do used[#used + 1] = name end
    table.sort(used)
    eq(#used > 40, true, "fonctions utilisées : " .. #used)
end)

Test("scénario complet avec le vrai PaperPlates_Options", function() scenario({ fakeOptions = false }) end)

-- Socle : présent dans tous les clients depuis toujours ; sans lui aucun addon ne démarre.
local BASE = { CreateFrame = true, GetTime = true, GetLocale = true, ["C_Timer.After"] = true, InCombatLockdown = true, IsInGroup = true, IsInRaid = true, GetNumGroupMembers = true, GetBuildInfo = true,
    -- éditeur seulement, jamais appelées par le noyau
    GetCursorPosition = true, ["C_Texture.GetAtlasInfo"] = true }

for _, how in ipairs({ "absent", "broken", "secretAPI" }) do
    Test("une par une : " .. how, function()
        local bad = {}
        for _, name in ipairs(used) do
            if not BASE[name] then
                local S = scenario({ [how] = { [name] = true } })
                local why = S.Check()
                if why then bad[#bad + 1] = name .. " : " .. why end
                S.errors = {}
                eq(true, true)
            end
        end
        if bad[1] then error(#bad .. " fonction(s) : \n          " .. table.concat(bad, "\n          "), 0) end
    end)
end

Test("tables du jeu absentes", function()
    for _, name in ipairs({ "Enum", "CurveConstants", "CreateColor", "RAID_CLASS_COLORS", "C_UnitAuras", "C_TooltipInfo", "C_QuestLog", "C_AddOns" }) do
        do
            local S = scenario({}, function(S) _G[name] = nil S.allowMissing[name] = true for _, k in ipairs({ "IsAddOnLoaded", "GetNumAddOns", "GetAddOnInfo", "LoadAddOn" }) do S.allowMissing[k] = true end end)
            local why = S.Check() if why then error(name .. " : " .. why, 0) end
        end
    end
end)

Test("sans C_NamePlate : l'addon le dit", function()
    local S = Sim() _G.C_NamePlate = nil S.allowMissing.C_NamePlate = true S.Login() S.Slash("status") eq((S.ns.Engine:Status()), "api")
end)

Test("sans C_NamePlate, tout changement de réglage (/pp on, /pp tank) relance Start() et lève une erreur", function()
    local S = Sim() _G.C_NamePlate = nil S.allowMissing.C_NamePlate = true S.Login() S.Slash("tank")
end)

Test("tout est secret : la plaque du jeu reste, aucune erreur", function()
    local S = scenario({ allSecret = true })
    local t = S.Add({ name = "A" }) eq(S.OursShown(t), false) eq(S.GameShown(t), true)
end)

Test("tout est secret sauf « ennemi »", function()
    -- chaque fonction secrète, mais on sait que c'est un ennemi : la plaque se dessine avec des valeurs jamais lues
    local all = {}
    for _, name in ipairs(used) do if not BASE[name] and not name:find("^C_NamePlate") and not name:find("^C_AddOns") and name ~= "UnitCanAttack" and name ~= "UnitNameplateShowsWidgetsOnly" then all[name] = true end end
    local S = scenario({ secretAPI = all })
    local t = S.Add({ name = "A", hp = 40 }) eq(S.OursShown(t), true) eq(S.Text(S.W(t).name), "A") eq(S.Fill(S.W(t).health), 0.4)
end)

Test("rien n'est secret (client sans issecretvalue)", function()
    local S = scenario({ noSecrets = true })
    S.Old("clean") S.A.cfg.elements.healthText.format = "both" S.A:SettingsChanged()
    local t = S.Add({ name = "A", hp = 40 }) eq(S.Text(S.W(t).healthText), "40 (40%)")
end)

for name, opt in pairs({ ["méthodes récentes absentes"] = { noMethod = { SetTimerDuration = true, SetVertexColorFromBoolean = true, SetAlphaFromBoolean = true, SetSpriteSheetCell = true, SetCooldownFromDurationObject = true, SetDrawEdge = true,
    SetReverse = true, SetHideCountdownNumbers = true } }, ["UnitFrame protégé"] = { protectUF = true }, ["addon prévenu avant Blizzard"] = { addonFirst = true }, ["identité toujours secrète"] = { identityAlways = true },
    ["infobulle fautive, débuffs refusés"] = { tooltip = "error", auraIds = "error" } }) do
    Test(name, function() scenario(opt) end)
end

Test("chaque événement absent, un par un", function()
    local S = scenario({})
    local names = {}
    for e in pairs(S.events) do names[e] = true end
    for _, el in pairs(S.ns.Elements) do for _, e in ipairs(el.events or {}) do names[e] = true end end
    names.ADDON_LOADED, names.PLAYER_LOGIN = nil, nil
    for e in pairs(names) do
        S = scenario({ absentEvents = { [e] = true } })
        local why = S.Check() if why then error(e .. " : " .. why, 0) end
        eq(true, true)
    end
end)
