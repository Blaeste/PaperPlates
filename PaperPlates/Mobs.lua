-- Paper Plates : à quel groupe appartient un mob, et sa couleur.
-- En donjon le nom et le numéro d'un mob sont secrets : on le range dans un des quatre GROUPES, avec ce qui reste lisible.
-- Dehors, son numéro est lisible : une couleur pour ce mob exact.
local _, ns = ...
local A, L = ns.A, ns.L

local Mobs = {}
ns.Mobs = Mobs

local Ask, IsSecret = A.Ask, A.IsSecret
local type, tostring = type, tostring

Mobs.GROUPS = { { "boss", "Boss" }, { "caster", "Élites à mana" }, { "melee", "Élites sans mana" }, { "small", "Petits mobs" } }
local DEFAULT = {
    boss = { 0.73, 0.54, 0.09 }, caster = { 0.18, 0.46, 0.71 }, melee = { 0.69, 0.29, 0.20 }, small = { 0.43, 0.45, 0.48 },
}

-- Sauf réglage look.groups : boss et lanceurs seulement ; les autres gardent la couleur ordinaire (faux)
local SIMPLE = { boss = { 0.36, 0.14, 0.58 }, caster = { 0, 0.69, 0.84 }, melee = false, small = false }
local function Start(group, look)
    if (look or A.cfg.look).groups then return DEFAULT[group] end
    return SIMPLE[group] or nil
end

-- Le type « mana » vaut 0, comme une réponse par défaut. D'après la doc, le jeu cache la mana d'un mob SAUF s'il n'en a
-- pas : une mana lisible et nulle, sans maximum lisible au-dessus de zéro, veut donc dire « pas de mana ».
function Mobs:HasMana(unit)
    local max = Ask(UnitPowerMax, unit, 0)
    if type(max) == "number" then return max > 0 end
    return Ask(UnitPower, unit, 0) ~= 0
end

-- ---------------------------------------------------------------- lieu

local ctxKey, ctxName, ctxInside
local mapID                                       -- carte du joueur ; nil = pas encore connue

local function ReadContext()
    ctxKey, ctxName, ctxInside = "world", L["Extérieur"], false
    if not IsInInstance then return end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or IsSecret(inside) or IsSecret(kind) or not inside then return end
    if kind ~= "party" and kind ~= "raid" and kind ~= "scenario" then return end
    local ok2, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if not ok2 or IsSecret(id) or type(id) ~= "number" then return end
    ctxKey, ctxInside = "i" .. id, true
    ctxName = not IsSecret(name) and type(name) == "string" and name or ctxKey
end

-- Lu au changement de zone, pas à chaque plaque
function Mobs:ZoneChanged() ctxKey, mapID = nil, nil end
function Mobs:Context()
    if not ctxKey then ReadContext() end
    return ctxKey, ctxName, ctxInside
end
function Mobs:MapID()
    if mapID == nil then
        local id = Ask(C_Map and C_Map.GetBestMapForUnit, "player")
        mapID = type(id) == "number" and id or nil
    end
    return mapID
end

-- ---------------------------------------------------------------- identité

local function Exact(unit)
    local id = Ask(UnitCreatureID, unit)
    if type(id) == "number" then return "n" .. id end
    local guid = Ask(UnitGUID, unit)
    if type(guid) ~= "string" then return nil end
    local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return "n" .. npc end
end

local ELITE = { elite = true, rareelite = true }
local BOSS = { worldboss = true, boss = true }
local SMALL = { normal = true, rare = true, minus = true, trivial = true }

-- nil quand on ne sait pas : mieux vaut la couleur ordinaire qu'un groupe inventé
function Mobs:GroupOf(rank, level, mana)
    if BOSS[rank] or level == -1 then return "boss" end
    if ELITE[rank] then
        if mana == nil then return nil end
        return mana and "caster" or "melee"
    end
    return SMALL[rank] and "small" or nil
end

-- Remplit `id` (réutilisé) ; que du lisible. boss : le jeu a donné à ce mob une unité boss1 à boss5.
function Mobs:Identify(unit, id, boss)
    id.group, id.exact, id.level, id.rank, id.mana = nil, nil, nil, nil, nil
    if Ask(UnitIsPlayer, unit) then return id end
    local level, rank, kind = Ask(UnitLevel, unit), Ask(UnitClassification, unit), Ask(UnitPowerType, unit)
    id.level = type(level) == "number" and level or nil                     -- -1 = « ?? »
    id.rank = (boss or Ask(UnitIsBossMob, unit)) and "boss" or type(rank) == "string" and rank or nil
    if type(kind) == "number" then id.mana = kind == 0 and self:HasMana(unit) end
    id.group = self:GroupOf(id.rank, id.level, id.mana)
    id.exact = Exact(unit)
    return id
end

function Mobs:ColorOf(id)
    local ctx, _, inside = self:Context()
    if inside then
        if not id.group then return nil end
        local c, _, plain = self:GroupColor(ctx, id.group)
        return not plain and c or nil
    end
    local here = A.db.mobs.world
    return here and id.exact and here[id.exact] or nil
end

-- ---------------------------------------------------------------- mobs appris dehors

local MAX_ZONES, MAX_MOBS = 80, 300

-- Hors combat seulement, une fois par sorte de mob : le nom et le rang servent à la liste de zone
function Mobs:Learn(unit, id)
    if not id.exact or InCombatLockdown() then return end
    local _, _, inside = self:Context()
    local map = not inside and self:MapID()
    if not map then return end
    local seen, npc = A.db.seen, tonumber(id.exact:sub(2))
    local here = seen[map]
    if here and here[npc] or Ask(UnitPlayerControlled, unit) ~= false then return end      -- familier, ou pas de réponse
    local name = Ask(UnitName, unit)
    if type(name) ~= "string" then return end
    local n = 0
    for _ in pairs(here or seen) do n = n + 1 end
    if n >= (here and MAX_MOBS or MAX_ZONES) then return end
    if not here then here = {}; seen[map] = here end
    here[npc] = { name = name, level = id.level, rank = id.rank, mana = id.mana }
end

function Mobs:Seen(map) return A.db.seen[map] end

-- ---------------------------------------------------------------- réglage

-- Deuxième retour : vrai si ce donjon a sa propre couleur. Troisième : vrai si ce groupe n'a pas de couleur à lui
-- (celle rendue est alors l'ordinaire, à montrer dans les réglages). look : celui de la plaque ; absent, celui en place.
function Mobs:GroupColor(ctx, group, look)
    local groups = A.db.groups
    local own = ctx ~= "default" and groups[ctx] and groups[ctx][group]
    if own then return own, true end
    local c = groups.default and groups.default[group] or Start(group, look)
    if c then return c, false end
    return A.cfg.colors.hostile, false, true
end

-- r nil : revenir à la couleur commune (ou à celle d'origine si ctx = "default")
function Mobs:SetGroup(ctx, group, r, g, b)
    if type(ctx) ~= "string" or not DEFAULT[group] then return end
    local groups = A.db.groups
    local here = groups[ctx]
    if r then
        if not here then here = {}; groups[ctx] = here end
        here[group] = { r, g, b }
    elseif here then
        here[group] = nil
        if next(here) == nil then groups[ctx] = nil end
    end
    ns.Engine:RecolorAll()
end

function Mobs:Set(ctx, key, r, g, b, info)
    if type(ctx) ~= "string" or type(key) ~= "string" then return end
    local here = A.db.mobs[ctx]
    if not here then here = {}; A.db.mobs[ctx] = here end
    info = info or {}
    here[key] = { r, g, b, level = info.level, rank = info.rank, mana = info.mana, name = info.name, zone = info.zone }
    ns.Engine:RecolorAll()
end

function Mobs:Clear(ctx, key)
    local here = A.db.mobs[ctx]
    if not here then return end
    here[key] = nil
    if next(here) == nil then A.db.mobs[ctx] = nil end
    ns.Engine:RecolorAll()
end

local RANKS = { normal = "Normal", elite = "Élite", rare = "Rare", rareelite = "Rare élite", worldboss = "Boss", boss = "Boss",
    minus = "Mineur", trivial = "Mineur" }

-- « Nom » si on le connaît, sinon « Niveau 24, Élite, avec mana »
function Mobs:Describe(e)
    if type(e.name) == "string" then return e.name end
    local level = e.level == -1 and "??" or tostring(e.level or "?")
    local text = L["Niveau"] .. " " .. level .. ", " .. L[RANKS[e.rank] or "Normal"]
    if e.mana then text = text .. ", " .. L["avec mana"] end
    return text
end

function Mobs:List(ctx)
    local out = {}
    for key, entry in pairs(A.db.mobs[ctx] or {}) do out[#out + 1] = { key = key, entry = entry } end
    table.sort(out, function(a, b)
        local na, nb = a.entry.name or "", b.entry.name or ""
        if na ~= nb then return na < nb end
        return a.key < b.key
    end)
    return out
end

function Mobs:Contexts()
    local out = {}
    for ctx in pairs(A.db.mobs) do out[#out + 1] = ctx end
    table.sort(out)
    return out
end

local POINTED = { "mouseover", "target" }
Mobs.POINTED = POINTED

-- Mob montré du doigt : sous la souris, sinon la cible
function Mobs:Pick()
    for _, unit in ipairs(POINTED) do
        if Ask(UnitExists, unit) and not Ask(UnitIsPlayer, unit) and Ask(UnitCanAttack, "player", unit) then
            local ctx, zone, inside = self:Context()
            local id = self:Identify(unit, {})
            if not id.exact and not inside then
                return nil, L["Le jeu cache l'identité de ce mob : impossible de lui donner une couleur ici."]
            end
            return { unit = unit, ctx = ctx, zone = zone, inInstance = inside, id = id, name = Ask(UnitName, unit), exactKey = id.exact }
        end
    end
    return nil, L["Survole ou cible un ennemi (pas un joueur)."]
end

-- ---------------------------------------------------------------- réparation

local function CleanText(v) return type(v) == "string" and v:gsub("[%c|]", ""):sub(1, 60) or nil end
local function CleanLevel(v) return type(v) == "number" and v >= -1 and v <= 1000 and v or nil end
local function IsColor(e) return type(e) == "table" and type(e[1]) == "number" and type(e[2]) == "number" and type(e[3]) == "number" end

-- Entrées abîmées ou importées : on garde seulement ce qui est propre. Les clés « p: » de la 0.1.0 (niveau, rang, mana)
-- donnaient plusieurs couleurs au même mob : écartées, les groupes les remplacent.
function Mobs:Sanitize(src)
    local out = {}
    if type(src) ~= "table" then return out end
    for ctx, list in pairs(src) do
        if ctx == "world" and type(list) == "table" then
            local here = {}
            for key, e in pairs(list) do
                if type(key) == "string" and #key <= 20 and key:find("^n%d+$") and IsColor(e) then
                    local c = ns.Styles.Color(e, { 1, 1, 1 })
                    c.level = CleanLevel(e.level)
                    c.rank = type(e.rank) == "string" and RANKS[e.rank] and e.rank or nil
                    if type(e.mana) == "boolean" then c.mana = e.mana end
                    c.name, c.zone = CleanText(e.name), CleanText(e.zone)
                    here[key] = c
                end
            end
            if next(here) then out[ctx] = here end
        end
    end
    return out
end

function Mobs:SanitizeGroups(src)
    local out = {}
    if type(src) ~= "table" then return out end
    for ctx, list in pairs(src) do
        if type(ctx) == "string" and #ctx <= 20 and (ctx == "default" or ctx:find("^i%d+$")) and type(list) == "table" then
            local here = {}
            for group in pairs(DEFAULT) do
                if IsColor(list[group]) then here[group] = ns.Styles.Color(list[group], DEFAULT[group]) end
            end
            if next(here) then out[ctx] = here end
        end
    end
    return out
end

local function SanitizeSeen(src)
    local out = {}
    if type(src) ~= "table" then return out end
    for map, list in pairs(src) do
        if type(map) == "number" and type(list) == "table" then
            local here = {}
            for npc, m in pairs(list) do
                if type(npc) == "number" and type(m) == "table" and type(m.name) == "string" then
                    here[npc] = { name = CleanText(m.name), level = CleanLevel(m.level), rank = RANKS[m.rank or false] and m.rank or nil }
                    if type(m.mana) == "boolean" then here[npc].mana = m.mana end
                end
            end
            if next(here) then out[map] = here end
        end
    end
    return out
end

function Mobs:Repair()
    local db = A.db
    db.mobs, db.groups, db.seen = self:Sanitize(db.mobs), self:SanitizeGroups(db.groups), SanitizeSeen(db.seen)
end
