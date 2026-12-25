-- Paper Plates : diagnostic. Note quelles lectures sont secrètes, hors combat et en combat, par lieu.
-- Aucun nom : seulement des comptes, des groupes (boss, petit...) et, dehors, le numéro des mobs. Jamais de joueur.
local _, ns = ...
local A, L = ns.A, ns.L

local D = {}
ns.Diag = D

local PERIOD = 3             -- secondes entre deux relevés

-- Chaque lecture : { nom, fonction(unité) -> valeur }. Les joueurs ne sont jamais relevés.
local READS = {
    { "UnitName", function(u) return UnitName(u) end },
    { "UnitGUID", function(u) return UnitGUID(u) end },
    { "UnitCreatureID", function(u) return UnitCreatureID(u) end },
    { "UnitCreatureType", function(u) return UnitCreatureType(u) end },
    { "UnitClass", function(u) return (select(2, UnitClass(u))) end },
    { "UnitSex", function(u) return UnitSex(u) end },
    { "UnitLevel", function(u) return UnitLevel(u) end },
    { "UnitEffectiveLevel", function(u) return UnitEffectiveLevel(u) end },
    { "UnitClassification", function(u) return UnitClassification(u) end },
    { "UnitIsBossMob", function(u) return UnitIsBossMob(u) end },
    { "UnitPowerType", function(u) return UnitPowerType(u) end },
    { "UnitPower(mana)", function(u) return UnitPower(u, 0) end },
    { "UnitPowerMax(mana)", function(u) return UnitPowerMax(u, 0) end },
    { "UnitHealth", function(u) return UnitHealth(u) end },
    { "UnitHealthMax", function(u) return UnitHealthMax(u) end },
    { "UnitReaction", function(u) return UnitReaction(u, "player") end },
    { "UnitCastingInfo", function(u) return UnitCastingInfo(u) end },
    { "UnitCastingInfo(verrou)", function(u) return (select(8, UnitCastingInfo(u))) end },
    { "UnitThreatSituation", function(u) return UnitThreatSituation("player", u) end },
    { "UnitDetailedThreat(%)", function(u) return (select(3, UnitDetailedThreatSituation("player", u))) end },
    { "UnitDetailedThreat(cible)", function() return (select(3, UnitDetailedThreatSituation("player", "target"))) end },
    { "UnitIsUnit(cible)", function(u) return UnitIsUnit(u, "target") end },
    { "QuestRelated", function(u) return C_QuestLog.UnitIsRelatedToActiveQuest(u) end },
    { "RaidTarget", function(u) return GetRaidTargetIndex(u) end },
    { "ComboPoints", function() return GetComboPoints("player", "target") end },
    { "AuraIDs", function(u) return C_UnitAuras.GetUnitAuraInstanceIDs(u, "HARMFUL|PLAYER", 5) end },
    { "AuraID", function(u) return C_UnitAuras.GetUnitAuraInstanceIDs(u, "HARMFUL|PLAYER", 5)[1] end },
    { "TooltipLine", function(u) return C_TooltipInfo.GetUnit(u).lines[1].leftText end },
    { "PlateCenter", function(u) return (C_NamePlate.GetNamePlateForUnit(u):GetCenter()) end },
}

local COUNTS = { "secret", "clear", "empty", "error" }
local function Intact(key, b)
    if type(key) ~= "string" or type(b) ~= "table" or type(b.reads) ~= "table" or type(b.groups) ~= "table"
        or type(b.plates) ~= "number" then return false end
    for _, r in pairs(b.reads) do
        if type(r) ~= "table" then return false end
        for i = 1, #COUNTS do if type(r[COUNTS[i]]) ~= "number" then return false end end
    end
    for name, p in pairs(b.groups) do
        if type(name) ~= "string" or type(p) ~= "table" or type(p.n) ~= "number" or type(p.ids) ~= "table" then return false end
    end
    return true
end

local checked                                             -- la table déjà vérifiée : une fois suffit
local function Data()
    if type(A.db.diag) ~= "table" then A.db.diag = {} end
    local d = A.db.diag
    if type(d.places) ~= "table" then d.places = {} end
    if checked ~= d.places then
        checked = d.places
        for key, b in pairs(d.places) do
            if not Intact(key, b) then d.places[key] = nil end      -- relevé abîmé : oublié
        end
    end
    return d
end

-- « lieu | combat » : le type de lieu et son numéro, pas son nom
local function Bucket(d)
    local ctx = ns.Mobs:Context()
    local key = ctx .. (InCombatLockdown() and " | combat" or " | hors combat")
    local b = d.places[key]
    if not b then b = { reads = {}, groups = {}, plates = 0 }; d.places[key] = b end
    return b
end

local function Sample(b, unit)
    if A.Ask(UnitIsPlayer, unit) ~= false then return end
    b.plates = b.plates + 1
    for i = 1, #READS do
        local name = READS[i][1]
        local r = b.reads[name]
        if not r then r = { secret = 0, clear = 0, empty = 0, error = 0 }; b.reads[name] = r end
        local ok, v = pcall(READS[i][2], unit)
        local what = not ok and "error" or A.IsSecret(v) and "secret" or type(v) == "nil" and "empty" or "clear"
        r[what] = r[what] + 1
    end
    -- combien de mobs différents dans chaque groupe ? (seulement là où leur numéro est lisible)
    local id = ns.Mobs:Identify(unit, {})
    local g = id.group or "?"
    local p = b.groups[g]
    if not p then p = { n = 0, ids = {} }; b.groups[g] = p end
    p.n = p.n + 1
    if id.exact then p.ids[id.exact] = true end
end

local on, waiting = false, false
local function Tick()
    waiting = false
    if not on then return end
    waiting = true
    C_Timer.After(PERIOD, Tick)
    local b = Bucket(Data())
    ns.Engine:ForEach(function(unit) Sample(b, unit) end)
end

function D:IsOn() return on end
function D:Start()
    on = true
    Data().on = true
    if not waiting then Tick() end
end
function D:Stop()
    on = false
    Data().on = false
end
function D:Clear()
    local keep = on
    A.db.diag = nil
    Data().on = keep
end

function D:Report()
    local d, out = Data(), {}
    local function add(s) out[#out + 1] = s end
    local _, build = GetBuildInfo()
    add(("Paper Plates %s | build %s | hide=%s | aggro=%s"):format(A.VERSION, tostring(build), ns.Blizzard:Method(), ns.Blizzard:AggroOwner()))
    add(("empilement des ennemis : %s (%s)"):format(tostring(ns.Blizzard:Stacking()), tostring((A.Ask(C_CVar and C_CVar.GetCVar, "nameplateStackingTypes")))))
    local plates = A.Ask(C_NamePlate and C_NamePlate.GetNamePlates)
    local uf = type(plates) == "table" and plates[1] and plates[1].UnitFrame
    if uf then add("UnitFrame protégé : " .. tostring(A.Ask(uf.IsProtected, uf))) end
    local keys = {}
    for key in pairs(d.places) do keys[#keys + 1] = key end
    table.sort(keys)
    if #keys == 0 then add(L["Rien de relevé pour l'instant."]) end
    for _, key in ipairs(keys) do
        local b = d.places[key]
        add("")
        add("== " .. key .. " (" .. b.plates .. ")")
        for i = 1, #READS do
            local r = b.reads[READS[i][1]]
            if r then
                add(("%s : secret %d, lisible %d, vide %d, erreur %d"):format(READS[i][1], r.secret, r.clear, r.empty, r.error))
            end
        end
        local names = {}
        for group in pairs(b.groups) do names[#names + 1] = group end
        table.sort(names)
        for _, group in ipairs(names) do
            local p, ids = b.groups[group], 0
            for _ in pairs(p.ids) do ids = ids + 1 end
            add(("groupe %s : vu %d, mobs différents connus %d"):format(group, p.n, ids))
        end
    end
    return table.concat(out, "\n")
end

-- Le relevé continue après un /reload : le test en donjon peut en demander un
function D:Init()
    if type(A.db.diag) == "table" and A.db.diag.on then self:Start() end
end
