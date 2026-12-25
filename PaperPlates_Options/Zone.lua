-- Paper Plates Options : quels mobs vivent dans un lieu. Aucune interface ici, rien ne se lit avant l'ouverture du panneau.
-- Trois sources : Questie s'il est installé, les mobs appris dehors, et nos quelques faits (Facts.lua).
-- Questie ne connaît pas la mana : sans fait écrit par nous, une élite reste « pas sûre ». On ne devine jamais.
local _, O = ...
local ns = PaperPlates_API.ns
local A = ns.A
local type, pairs, ipairs, pcall, tonumber = type, pairs, ipairs, pcall, tonumber

local Zone = {}
O.Zone = Zone

local BUDGET = 4            -- ms de travail par image
local STEPS = 100           -- mobs par image, si le jeu ne donne pas de chronomètre
local MAX_IDS = 60000       -- borne ce qu'on garde en mémoire

-- ---------------------------------------------------------------- travail par petits morceaux

local job                   -- le chargement en cours ; un rappel qui n'est plus le sien s'arrête tout seul
local started, count        -- morceau en cours

local function Clock()
    local ms = debugprofilestop and A.Ask(debugprofilestop)
    return type(ms) == "number" and ms or nil
end

-- À appeler après chaque mob : rend la main au jeu quand le morceau a assez duré
local function Breathe()
    count = count + 1
    if not started then
        if count < STEPS then return end
    else
        if count % 10 ~= 0 then return end
        local spent = (Clock() or 0) - started
        if spent >= 0 and spent < BUDGET then return end    -- négatif : un autre addon a remis le chronomètre à zéro
    end
    coroutine.yield()
end

-- ---------------------------------------------------------------- Questie

-- 6 = premier contrat qui offre GetLibQuestieDB, et on ne lit que des champs plus anciens : c'est la demande la plus large.
-- Le troisième argument reçoit les avertissements à la place du chat.
local CONTRACT = 6
local lib                   -- false : absent ou refusé. Demandé une seule fois, car un refus s'affiche dans le chat.

local function Library()
    if lib == nil then
        local ok, found = pcall(function() return GetLibQuestieDB(CONTRACT, "PaperPlates_Options", function() end) end)
        lib = ok and type(found) == "table" and found or false
    end
    return lib
end

local function Index(t, ...)
    for i = 1, select("#", ...) do t = t[select(i, ...)] end
    return t
end

-- t.a.b.c si tout existe et que le type est le bon, sinon nil : la base peut avoir changé de forme
local function Get(kind, t, ...)
    local ok, v = pcall(Index, t, ...)
    if ok and type(v) == kind then return v end
end

local function Call(npc, method, ...) return npc[method](...) end

local function Read(npc, field, id, kind)
    local ok, v = pcall(Call, npc, field, id)
    if ok and type(v) == kind then return v end
end

-- Pour trier par lieu on lit la donnée brute : Questie ne la garde pas en mémoire, il garderait sinon tous ses PNJ (8 Mo)
local function Raw(npc, field, id, kind)
    local ok, v = pcall(Call, npc, "GetRaw", id, field)
    if ok and type(v) == kind then return v end
end

local scan                  -- { ids, at, areas = { [zone] = { id, ... } } } : fait une fois, repris là où il s'est arrêté

local function Put(area, id)
    if type(area) ~= "number" or area <= 0 then return end
    local list = scan.areas[area]
    if not list then list = {}; scan.areas[area] = list end
    list[#list + 1] = id
end

local function Scan(npc)
    if not scan then
        local ok, ids = pcall(Call, npc, "GetAllIds")
        if not ok or type(ids) ~= "table" then return {} end
        scan = { ids = ids, at = 0, areas = {} }
    end
    while scan.ids do
        local at = scan.at + 1
        local id = scan.ids[at]
        if id == nil or at > MAX_IDS then
            scan.ids = nil
            break
        end
        scan.at = at
        local spawns = Raw(npc, "spawns", id, "table")
        if spawns and next(spawns) ~= nil then
            for area in pairs(spawns) do Put(area, id) end
        else
            Put(Raw(npc, "zoneID", id, "number"), id)
        end
        Breathe()
    end
    return scan.areas
end

-- Zones de Questie pour ce lieu, ou nil
local function Areas(instance, uiMapID)
    if instance then
        local facts = O.Facts.dungeons[instance]
        if facts then return facts.area end
        -- Les donjons propres à Forever : leur table les connaît, pas nous
        local ok, zones = pcall(function() return lib.Support.Get("ZoneDB").instanceIdToAreaId end)
        local area = ok and Get("number", zones, instance)
        return area and { area } or nil
    end
    local map = uiMapID
    for _ = 1, 4 do                                         -- une grotte ou un étage : on remonte à la zone
        if type(map) ~= "number" then return nil end
        if O.Facts.zones[map] then return { O.Facts.zones[map] } end
        local info = C_Map and A.Ask(C_Map.GetMapInfo, map)
        map = type(info) == "table" and info.parentMapID
        if A.IsSecret(map) then return nil end
    end
end

-- Rang de Questie -> mot du jeu, comme UnitClassification
local RANKS = { [0] = "normal", "elite", "rareelite", "worldboss", "rare" }
-- Métiers d'un civil : jamais un mob à tuer
local SERVICES = { "VENDOR", "FLIGHT_MASTER", "TRAINER", "INNKEEPER", "BANKER", "AUCTIONEER", "STABLEMASTER", "REPAIR" }
local FAKE = { "^%[", "DNT", "UNUSED", "%f[%a]Test%f[%A]", "%f[%a]Trigger%f[%A]", "Kill Credit", "%f[%a]Bunny%f[%A]",
    "^Spirit Healer$", "^Bulky Protective Ironweave$" }

local function Level(v)
    return v and v >= 1 and v <= 99 and v or nil            -- 0 et 9999 : Questie ne sait pas
end

local function IsServing(npc, id)
    local mask = Read(npc, "npcFlags", id, "number") or 0
    for _, name in ipairs(SERVICES) do
        local flag = Get("number", lib, "Enum", "npcFlags", name)
        if flag and flag > 0 and mask % (flag * 2) >= flag then return true end
    end
end

-- Un ennemi, ou nil. `known` : déjà dans nos faits, donc gardé quoi que dise Questie.
local function ReadMob(npc, id, side, known, instance)
    local name = Read(npc, "name", id, "string")
    if not name or name == "" then return nil end
    local min, max = Level(Read(npc, "minLevel", id, "number")), Level(Read(npc, "maxLevel", id, "number"))
    if not known then
        for i = 1, #FAKE do if name:find(FAKE[i]) then return nil end end
        local friend = Read(npc, "friendlyToFaction", id, "string")
        if friend and friend:find(side) then return nil end
        if IsServing(npc, id) then return nil end
        if not friend and (Read(npc, "factionID", id, "number") or 0) == 0 then
            -- Camp inconnu de Questie : un donneur de quêtes est sans doute amical
            local quests = Read(npc, "questStarts", id, "table")
            if quests and next(quests) ~= nil then return nil end
            -- Dehors, camp inconnu et niveau 1 : tentes, montures et animaux de compagnie. Un vrai mob revient dès qu'il est croisé.
            if not instance and max == 1 and (Read(npc, "rank", id, "number") or 0) == 0 then return nil end
        end
        -- Ni place ni niveau : une fiche vide, pas un mob du jeu
        if not min and not max and not Read(npc, "spawns", id, "table") then return nil end
    end
    return { id = id, name = name, min = min or max, max = max or min, rank = RANKS[Read(npc, "rank", id, "number") or 0] }
end

local function FromQuestie(mobs, instance, uiMapID, known)
    local npc = Library() and Get("table", lib, "Npc")
    local areas = npc and Areas(instance, uiMapID)
    if not areas then return false end
    local faction = A.Ask(UnitFactionGroup, "player")
    local side = faction == "Alliance" and "A" or faction == "Horde" and "H" or "^AH$"
    local found, byArea = false, Scan(npc)
    for _, area in ipairs(areas) do
        for _, id in ipairs(byArea[area] or {}) do
            if not mobs[id] then
                mobs[id] = ReadMob(npc, id, side, known[id], instance)
                found = found or mobs[id] ~= nil
            end
            Breathe()
        end
    end
    return found
end

-- ---------------------------------------------------------------- appris dehors et faits

local function FromSeen(mobs, uiMapID)
    if type(uiMapID) ~= "number" or not ns.Mobs.Seen then return false end
    local seen, found = ns.Mobs:Seen(uiMapID), false
    if type(seen) ~= "table" then return false end
    for id, e in pairs(seen) do
        if type(id) == "number" and type(e) == "table" and (mobs[id] or type(e.name) == "string") then
            local mob = mobs[id] or { id = id }
            mobs[id], found = mob, true
            if type(e.name) == "string" then mob.name = e.name end      -- lu dans le jeu : plus sûr que Questie
            if type(e.rank) == "string" then mob.rank = e.rank end
            if type(e.mana) == "boolean" then mob.mana = e.mana end
            local level = type(e.level) == "number" and Level(e.level)
            if level then
                mob.min = math.min(mob.min or level, level)
                mob.max = math.max(mob.max or level, level)
            end
        end
    end
    return found
end

-- Nom dans la langue du jeu ; il peut manquer tant que le jeu n'a pas chargé cette créature
local function GameName(id)
    local tip = C_TooltipInfo and A.Ask(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
    local part = tip
    for _, key in ipairs({ "lines", 1, "leftText" }) do
        if type(part) ~= "table" then return nil end
        part = part[key]
        if A.IsSecret(part) then return nil end
    end
    if type(part) ~= "string" or part == "" or part == UNKNOWNOBJECT or part == RETRIEVING_DATA then return nil end
    return part
end

-- id -> groupe, pour tous les faits d'un donjon
local function Known(facts)
    local known = {}
    for _, group in ipairs({ "boss", "caster", "melee" }) do
        for id in pairs(facts and facts[group] or {}) do known[id] = group end
    end
    return known
end

local function FromFacts(mobs, facts, known)
    for id, group in pairs(known) do
        local mob = mobs[id]
        if not mob then
            mob = { id = id, name = GameName(id) or facts[group][id], rank = group ~= "boss" and "elite" or nil }
            mobs[id] = mob
            Breathe()
        end
        if group == "boss" then mob.group = "boss" else mob.mana = group == "caster" end
    end
    return next(known) ~= nil
end

-- ---------------------------------------------------------------- liste finale

local WEIGHT = { worldboss = 5, boss = 5, rareelite = 4, elite = 3, rare = 2 }

-- Même nom = même mob pour le joueur : un seul, avec tous ses niveaux. `ids` garde ses numéros s'il y en a plusieurs.
local function Merge(mobs)
    local ids, byName, list, unclear = {}, {}, {}, {}
    for id in pairs(mobs) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local mob = mobs[id]
        local same = byName[mob.name]
        if not same then
            byName[mob.name] = mob
            list[#list + 1] = mob
        else
            same.ids = same.ids or { same.id }
            same.ids[#same.ids + 1] = id
            if mob.min then
                same.min = math.min(same.min or mob.min, mob.min)
                same.max = math.max(same.max or mob.max, mob.max)
            end
            if (WEIGHT[mob.rank] or 1) > (WEIGHT[same.rank] or 0) then same.rank = mob.rank end
            same.group = same.group or mob.group
            if same.mana == nil then same.mana = mob.mana
            elseif mob.mana ~= nil and mob.mana ~= same.mana then unclear[same] = true end
        end
    end
    for mob in pairs(unclear) do mob.mana = nil end
    return list
end

local function GroupOf(mob)
    local weight = WEIGHT[mob.rank] or 1
    if mob.group == "boss" or weight == 5 then return "boss" end
    if weight < 3 then return "small" end
    if mob.mana == nil then return nil end
    return mob.mana and "caster" or "melee"
end

local function ByName(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
end

local function ByLevel(a, b)
    local la, lb = a.max or 0, b.max or 0
    if la ~= lb then return la < lb end
    return ByName(a, b)
end

local function Empty()
    return { groups = { boss = {}, caster = {}, melee = {}, small = {} }, unsure = {}, mobs = {},
        source = { installed = false, questie = false, seen = false, facts = false } }
end

local function Build(ctx, uiMapID)
    local out, mobs = Empty(), {}
    local instance = type(ctx) == "string" and tonumber(ctx:match("^i(%d+)$")) or nil
    local facts = instance and O.Facts.dungeons[instance]
    local known = Known(facts)
    out.source.installed = Library() ~= false
    out.source.questie = FromQuestie(mobs, instance, uiMapID, known)
    if instance then
        out.source.facts = FromFacts(mobs, facts, known)
    else
        out.source.seen = FromSeen(mobs, uiMapID)
    end
    for _, mob in ipairs(Merge(mobs)) do
        mob.group = GroupOf(mob)
        local list = not instance and out.mobs or mob.group and out.groups[mob.group] or out.unsure
        list[#list + 1] = mob
    end
    for name, list in pairs(out.groups) do table.sort(list, name == "boss" and ByLevel or ByName) end
    table.sort(out.unsure, ByName)
    table.sort(out.mobs, ByName)
    return out
end

-- ---------------------------------------------------------------- appels

-- Prépare la liste puis appelle fn(liste), jamais tout de suite. Un nouveau Load remplace l'ancien.
function Zone:Load(ctx, uiMapID, fn)
    local mine = {}
    job = mine
    local work = coroutine.create(Build)
    local function Step()
        if job ~= mine then return end
        if A.Ask(InCombatLockdown) then return C_Timer.After(1, Step) end
        started, count = Clock(), 0
        local ok, list = coroutine.resume(work, ctx, uiMapID)
        if coroutine.status(work) ~= "dead" then return C_Timer.After(0, Step) end
        job = nil
        fn(ok and list or Empty())
        if not ok then error(list, 0) end                   -- le panneau reste utilisable, et l'erreur se voit
    end
    C_Timer.After(0, Step)
end

-- Plus aucun rappel. Le tri déjà fait est gardé : le prochain Load reprend là.
function Zone:Cancel() job = nil end
