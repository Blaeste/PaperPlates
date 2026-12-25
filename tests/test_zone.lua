-- Liste des mobs d'un lieu (PaperPlates_Options/Facts.lua et Zone.lua), en Lua pur : faux Questie, faux chronomètre.
local SECRET = setmetatable({}, { __eq = function() error("secret comparé") end,
    __concat = function() error("secret collé") end })
local function IsSecret(v) return rawequal(v, SECRET) end
local A = { IsSecret = IsSecret }
function A.Ask(fn, a, b, c)
    if not fn then return nil end
    local ok, v = pcall(fn, a, b, c)
    if ok and not IsSecret(v) then return v end
end

-- ---------------------------------------------------------------- faux jeu

local timers, combat, seen, clock, asked, warned
local function Run(max)                         -- fait avancer le jeu ; renvoie le nombre de rappels du minuteur
    local n = 0
    while timers[1] and n < (max or 100000) do
        n = n + 1
        table.remove(timers, 1).f()
    end
    return n
end

local FIELDS = { "name", "minLevel", "maxLevel", "rank", "spawns", "zoneID",
    "friendlyToFaction", "npcFlags", "factionID", "questStarts" }

-- Faux QuestieDB : rows[id] = { champ = valeur }. Une valeur fonction est appelée (pour échouer).
local function Questie(rows, change)
    local ids, reads = {}, { n = 0 }
    for id in pairs(rows) do ids[#ids + 1] = id end
    table.sort(ids)
    local npc = { GetAllIds = function() return ids end }
    local function Read(id, field)
        reads.n = reads.n + 1
        local v = rows[id] and rows[id][field]
        if type(v) == "function" then return v() end
        return v
    end
    npc.GetRaw = Read
    for _, field in ipairs(FIELDS) do npc[field] = function(id) return Read(id, field) end end
    local lib = { Npc = npc, Enum = { npcFlags = { VENDOR = 4, TRAINER = 16, QUEST_GIVER = 2 } },
        Support = { Get = function(name) return name == "ZoneDB" and { instanceIdToAreaId = { [2970] = 16550 } } or nil end } }
    if change then change(lib, npc) end
    GetLibQuestieDB = function(contract, addon, onWarning)
        asked = asked + 1
        assert(contract == 6 and addon == "PaperPlates_Options" and type(onWarning) == "function", "demande à Questie")
        onWarning("texte", {})
        return lib
    end
    return reads, ids
end

local function New()
    timers, combat, seen, clock, asked = {}, false, nil, 0, 0
    GetLibQuestieDB, C_Map, C_TooltipInfo = nil, nil, nil
    C_Timer = { After = function(delay, f) timers[#timers + 1] = { f = f, delay = delay } end }
    InCombatLockdown = function() return combat end
    UnitFactionGroup = function() return "Alliance", "Alliance" end
    debugprofilestop = function() clock = clock + 1; return clock end
    PaperPlates_API = { ns = { A = A, Mobs = { Seen = function(_, map) return seen and seen[map] end } } }
    local O = {}
    LoadAddonFile("PaperPlates_Options/Facts.lua", O)
    LoadAddonFile("PaperPlates_Options/Zone.lua", O)
    return O.Zone, O.Facts
end

local function Load(Zone, ctx, map)
    local got, calls = nil, 0
    Zone:Load(ctx, map, function(list) got, calls = list, calls + 1 end)
    assert(calls == 0, "jamais de rappel immédiat")
    Run()
    eq(calls, 1, "un seul rappel")
    eq(#timers, 0, "aucun travail après la fin")
    return got
end

local function Names(list)
    local t = {}
    for i, mob in ipairs(list) do t[i] = mob.name end
    return table.concat(t, ",")
end

local function Dump(v)
    if type(v) ~= "table" then return tostring(v) end
    local keys, out = {}, {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for i, k in ipairs(keys) do out[i] = tostring(k) .. "=" .. Dump(v[k]) end
    return "{" .. table.concat(out, ";") .. "}"
end

local function Mob(name, min, max, rank, area, more)
    local row = { name = name, minLevel = min, maxLevel = max, rank = rank, zoneID = area, factionID = 14, npcFlags = 0,
        spawns = { [area] = { { 1, 2 } } } }
    for k, v in pairs(more or {}) do row[k] = v end
    return row
end

-- Scholomance : boss des faits, deux élites connues, une élite inconnue, un petit mob, et des intrus
local function Scholomance()
    return {
        [1853] = Mob("Sombre maître Gandling", 61, 61, 1, 2057),
        [10432] = Mob("Vectus", 60, 60, 1, 2057, { friendlyToFaction = "AH" }),         -- amical au début, mais boss
        [10471] = Mob("Acolyte", 57, 58, 1, 2057),
        [10486] = Mob("Guerrier ressuscité", 59, 61, 1, 2057),
        [10498] = Mob("Tuteur spectral", 58, 60, 1, 2057),
        [10480] = Mob("Cadavre instable", 58, 59, 0, 2057),
        [50001] = Mob("Cadavre instable", 55, 56, 0, 2057),                             -- même nom
        [50002] = Mob("Grand chef", 63, 63, 3, 2057),                                   -- rang 3
        [50003] = Mob("Sans apparition", 60, 60, 1, 2057, { spawns = false }),          -- seulement zoneID
        [50004] = Mob("D'ailleurs", 60, 60, 1, 12),
        [50005] = Mob("Rat", 1, 1, 0, 2057, { friendlyToFaction = "AH" }),
        [50006] = Mob("Marchand", 50, 50, 0, 2057, { npcFlags = 5 }),
        [50007] = Mob("[DNT] Kill Credit", 60, 60, 0, 2057),
        [50008] = Mob("Fiche vide", 0, 0, 0, 2057, { spawns = false }),
        [50009] = Mob("Niveau caché", 9999, 9999, 2, 2057),
        [50010] = Mob("Quêteur", 60, 60, 0, 2057, { factionID = 0, questStarts = { 1 } }),
        [50011] = Mob("Ami de la Horde", 60, 60, 0, 2057, { friendlyToFaction = "H" }),
        [50012] = Mob("Ami de l'Alliance", 60, 60, 0, 2057, { friendlyToFaction = "A" }),
    }
end

-- ---------------------------------------------------------------- cas

Test("donjon avec Questie", function()
    local Zone, Facts = New()
    local rows = Scholomance()
    local before = Dump(rows)
    Questie(rows)
    local list = Load(Zone, "i289")
    eq(Dump(rows), before, "les tables de Questie ne changent pas")
    eq(list.source.questie and list.source.facts and not list.source.seen, true, "sources")
    eq(#list.mobs, 0, "mobs sert dehors")
    local boss = {}
    for _, mob in ipairs(list.groups.boss) do boss[mob.id] = mob end
    eq(boss[1853].name, "Sombre maître Gandling", "le nom de Questie passe avant le nom anglais")
    eq(boss[10432] and boss[10432].group, "boss", "un boss des faits reste, même dit amical")
    eq(boss[50002] and boss[50002].rank, "worldboss", "rang 3")
    eq(boss[10503].name, Facts.dungeons[289].boss[10503], "boss que Questie n'a pas")
    eq(boss[10503].min, nil, "niveau inconnu")
    local last = -1
    for _, mob in ipairs(list.groups.boss) do assert((mob.max or 0) >= last, "boss triés par niveau"); last = mob.max or 0 end
    local caster
    for _, mob in ipairs(list.groups.caster) do if mob.id == 10471 then caster = mob end end
    eq(caster.name .. caster.min .. caster.max .. caster.rank .. tostring(caster.mana), "Acolyte5758elitetrue")
    assert(Names(list.groups.melee):find("Guerrier ressuscité", 1, true), "élite sans mana")
    eq(Names(list.unsure), "Niveau caché,Sans apparition,Tuteur spectral", "élites sans fait connu")
    eq(list.unsure[1].min == nil and list.unsure[1].rank, "rareelite", "9999 = niveau inconnu")
    eq(list.unsure[1].group, nil)
    eq(Names(list.groups.small), "Ami de la Horde,Cadavre instable", "ni ami, ni marchand, ni fiche de test")
    local twin = list.groups.small[2]
    eq(twin.min .. "-" .. twin.max .. " " .. twin.id .. " " .. table.concat(twin.ids, "+"), "55-59 10480 10480+50001",
        "doublon réuni")
end)

Test("donjon inconnu de nos faits, zones doubles", function()
    local Zone = New()
    Questie({ [1] = Mob("Nain", 50, 51, 1, 1584), [2] = Mob("Garde", 52, 53, 1, 1585), [3] = Mob("Noyé", 0, 0, 1, 16550) })
    eq(Names(Load(Zone, "i230").unsure), "Garde,Nain", "les deux zones de Blackrock Depths")
    local list = Load(Zone, "i2970")
    eq(Names(list.unsure), "Noyé", "donjon que seul Questie connaît")
    eq(list.source.facts, false)
    eq(Dump(Load(Zone, "i99999").source), "{facts=false;installed=true;questie=false;seen=false}", "donjon inconnu")
    eq(asked, 1, "Questie demandé une seule fois")
end)

Test("dehors", function()
    local Zone = New()
    Questie({ [10] = Mob("Loup", 5, 6, 0, 12), [11] = Mob("Araignée", 7, 8, 4, 12), [12] = Mob("Ogre", 20, 22, 1, 10),
        [13] = Mob("Passant", 9, 9, 0, 17, { spawns = { [17] = {}, [12] = {} } }) })
    seen = { [1429] = { [10] = { name = "Loup gris", level = 9, rank = "normal" }, 
        [77] = { name = "Bandit", level = -1, rank = "elite", mana = true }, [78] = { level = 3 }, bad = 1 } }
    local list = Load(Zone, "world", 1429)
    eq(Names(list.mobs), "Araignée,Bandit,Loup gris,Passant", "triés par nom, vus et Questie réunis")
    eq(list.mobs[1].rank .. list.mobs[1].group, "raresmall")
    eq(list.mobs[2].group, "caster", "mana lue dans le jeu")
    eq(list.mobs[2].min, nil, "niveau -1 = inconnu")
    eq(list.mobs[3].min .. "-" .. list.mobs[3].max, "5-9", "niveaux élargis")
    eq(#list.groups.small + #list.groups.caster + #list.unsure, 0, "groupes vides dehors")
    eq(Dump(list.source), "{facts=false;installed=true;questie=true;seen=true}")
    -- Une grotte : la carte au-dessus est la zone. Une boucle ou un secret ne bloquent rien.
    C_Map = { GetMapInfo = function(map) return { parentMapID = map == 5 and 1429 or map == 6 and SECRET or map } end }
    eq(Names(Load(Zone, "world", 5).mobs), "Araignée,Loup,Passant")
    eq(#Load(Zone, "world", 6).mobs, 0)
    eq(#Load(Zone, "world", 7).mobs, 0)
    eq(#Load(Zone, "world", nil).mobs, 0)
end)

Test("dehors, sans les tentes ni les montures", function()
    local Zone = New()
    local new = { factionID = false }
    local function Rows(area) return {
        [20] = Mob("Tente", 1, 1, 0, area, new), [21] = Mob("Cheval brun", 1, 1, 0, area, new),
        [22] = Mob("Spirit Healer", 0, 0, 0, area, new), [23] = Mob("Bulky Protective Ironweave", 60, 60, 1, area, new),
        [24] = Mob("Murloc gelé", 9, 9, 0, area, new), [25] = Mob("Kobold", 1, 1, 0, area),
        [26] = Mob("Élite neuve", 1, 1, 1, area, new) } end
    Questie(Rows(12))
    eq(Names(Load(Zone, "world", 1429).mobs), "Kobold,Murloc gelé,Élite neuve", "un camp inconnu ne suffit pas")
    seen = { [1429] = { [20] = { name = "Tente", level = 1, rank = "normal" } } }
    eq(Names(Load(Zone, "world", 1429).mobs), "Kobold,Murloc gelé,Tente,Élite neuve", "croisé en vrai : il revient")
    Zone = New()
    Questie(Rows(16550))
    eq(#Load(Zone, "i2970").groups.small, 4, "en donjon, le niveau 1 reste")
end)

Test("sans Questie", function()
    local Zone, Facts = New()
    local n = 0
    for _ in pairs(Facts.dungeons[36].boss) do n = n + 1 end
    local list = Load(Zone, "i36")
    eq(#list.groups.boss, n, "faits seuls")
    eq(list.groups.caster[1].name, "Defias Evoker")
    eq(#list.unsure + #list.groups.small, 0)
    eq(Dump(list.source), "{facts=true;installed=false;questie=false;seen=false}")
    seen = { [1429] = { [5] = { name = "Kobold", level = 3, rank = "normal", mana = false } } }
    list = Load(Zone, "world", 1429)
    eq(Dump(list.mobs), "{1={group=small;id=5;mana=false;max=3;min=3;name=Kobold;rank=normal}}", "vus seuls")
    eq(Dump(list.source), "{facts=false;installed=false;questie=false;seen=true}")
    eq(#Load(Zone, "world", 1430).mobs, 0, "rien du tout")
end)

Test("nom donné par le jeu", function()
    local Zone = New()
    local names = { [639] = "Edwin en français", [643] = SECRET, [644] = "" }
    C_TooltipInfo = { GetHyperlink = function(link)
        local id = tonumber(link:match("^unit:Creature%-0%-0%-0%-0%-(%d+)%-0000000000$"))
        if id == 645 then error("refus") elseif id == 646 then return SECRET elseif id == 647 then return { lines = SECRET } end
        return names[id] and { lines = { { leftText = names[id] } } }
    end }
    local all = Names(Load(Zone, "i36").groups.boss)
    for _, name in ipairs({ "Edwin en français", "Sneed", "Rhahk'Zor", "Cookie", "Mr. Smite", "Captain Greenskin" }) do
        assert(all:find(name, 1, true), name)
    end
    assert(not all:find("VanCleef", 1, true), "nom anglais remplacé")
end)

Test("Questie refusé, en panne ou d'une autre forme", function()
    local boom = function() error("panne") end
    local cases = {
        function() GetLibQuestieDB = function() return nil, "contrat" end end,
        function() GetLibQuestieDB = boom end,
        function() GetLibQuestieDB = 12 end,
        function() Questie({}, function(lib) lib.Npc = nil end) end,
        function() Questie({}, function(lib) lib.Npc = 5 end) end,
        function() Questie({}, function(_, npc) npc.GetAllIds = boom end) end,
        function() Questie({}, function(_, npc) npc.GetAllIds = nil end) end,
        function() Questie({}, function(_, npc) npc.GetAllIds = function() return "non" end end) end,
        function() Questie(Scholomance(), function(_, npc) npc.GetRaw = boom end) end,
        function() Questie(Scholomance(), function(_, npc) npc.name = nil end) end,
        function() Questie(Scholomance(), function(lib) lib.Npc = setmetatable({}, { __index = boom }) end) end,
    }
    for i, break_ in ipairs(cases) do
        local Zone = New()
        break_()
        local list = Load(Zone, "i289")
        eq(list.source.questie, false, "cas " .. i)
        eq(#list.groups.boss, 16, "les faits restent, cas " .. i)
        eq(#Load(Zone, "i2970").unsure, 0, "cas " .. i)
    end
    -- Support et Enum absents : seulement moins d'informations
    local Zone = New()
    Questie({ [1] = Mob("Bête", 60, 60, 0, 2057) }, function(lib) lib.Support, lib.Enum = nil, nil end)
    eq(Names(Load(Zone, "i289").groups.small), "Bête")
    eq(#Load(Zone, "i2970").unsure, 0)
end)

Test("champs faux", function()
    local Zone = New()
    local boom = function() error("panne") end
    Questie({
        [1] = Mob("Bon", 60, 60, 0, 2057),
        [2] = Mob(42, 60, 60, 0, 2057),
        [3] = Mob("", 60, 60, 0, 2057),
        [4] = Mob("Presque vide", "x", {}, "élite", 2057,
            { friendlyToFaction = 3, npcFlags = "a", factionID = {}, questStarts = 7 }),
        [5] = Mob("Lieu faux", 60, 60, 0, 12, { spawns = "non", zoneID = {} }),
        [6] = Mob(boom, 60, 60, 0, 2057),
        [7] = Mob("Champs en panne", boom, boom, boom, 2057, { friendlyToFaction = boom, npcFlags = boom, questStarts = boom }),
        [8] = Mob("Clés fausses", 60, 60, 0, 12, { spawns = { a = 1, [-1] = 2, [2057] = 3 } }),
    })
    eq(Names(Load(Zone, "i289").groups.small), "Bon,Champs en panne,Clés fausses,Presque vide")
end)

Test("mana contradictoire sous un même nom", function()
    local Zone, Facts = New()
    Facts.dungeons[289].caster[60001], Facts.dungeons[289].melee[60002] = "Double", "Double"
    Questie({ [60001] = Mob("Double", 60, 60, 1, 2057), [60002] = Mob("Double", 60, 60, 1, 2057) })
    eq(Names(Load(Zone, "i289").unsure), "Double", "pas sûr")
end)

local function Many(n)
    local rows = {}
    for id = 1, n do rows[id] = Mob("Mob " .. id, 60, 60, 1, id % 2 == 0 and 2057 or 12) end
    return rows
end

Test("petits morceaux, mémoire de la session", function()
    local Zone = New()
    local reads = Questie(Many(1000))
    local n = 0
    Zone:Load("i289", nil, function() n = -1000 end)
    local steps = Run()
    assert(n == -1000 and steps > 20, "coupé en morceaux : " .. steps)
    local first = reads.n
    eq(#Load(Zone, "i289").unsure, 500)
    assert(reads.n - first < first * 5 and reads.n > first, "relit seulement les mobs du lieu")
    reads.n = 0
    Load(Zone, "world", 1430)                                   -- aucun mob là-bas
    eq(reads.n, 0, "le tri par lieu n'est pas refait")
    -- sans chronomètre, puis avec un chronomètre remis à zéro par un autre addon : toujours des morceaux
    for _, watch in ipairs({ false, function() clock = clock - 5; return clock end }) do
        Zone = New()
        debugprofilestop = watch or nil
        Questie(Many(1000))
        Zone:Load("i289", nil, function() n = "fini" end)
        assert(Run() >= 10, "morceaux")
        eq(n, "fini")
        n = 0
    end
end)

Test("annuler", function()
    local Zone = New()
    local reads = Questie(Many(1000))
    local calls = 0
    Zone:Load("i289", nil, function() calls = calls + 1 end)
    Run(5)
    Zone:Cancel()
    local at = reads.n
    assert(at > 0 and at < 1000, "en plein travail")
    eq(Run(), 1, "un seul minuteur restait")
    eq(reads.n, at, "plus aucune lecture")
    eq(calls, 0, "aucun rappel")
    Zone:Cancel()                                               -- sans travail en cours : rien
    eq(#Load(Zone, "i289").unsure, 500, "reprend sans perdre ni doubler un mob")
    -- annulé avant même de commencer
    Zone:Load("i289", nil, function() calls = calls + 1 end)
    Zone:Cancel()
    Run()
    eq(calls, 0)
end)

Test("deux Load de suite", function()
    local Zone = New()
    Questie(Many(1000))
    local got = {}
    Zone:Load("i289", nil, function() got[#got + 1] = "premier" end)
    Run(5)
    Zone:Load("world", 1429, function(list) got[#got + 1] = #list.mobs end)
    Run()
    eq(table.concat(got, ","), "500", "seul le dernier répond")
    -- un Load demandé depuis le rappel d'un autre
    Zone:Load("i289", nil, function()
        Zone:Load("i36", nil, function(list) got[#got + 1] = Names(list.groups.melee):match("%w+") end)
    end)
    Run()
    eq(got[2], "Defias")
end)

Test("combat", function()
    local Zone = New()
    local reads = Questie(Many(1000))
    local calls = 0
    Zone:Load("i289", nil, function() calls = calls + 1 end)
    Run(5)
    combat = true
    local at = reads.n
    Run(50)
    eq(reads.n, at, "rien n'est lu en combat")
    eq(#timers == 1 and timers[1].delay, 1, "un regard par seconde")
    combat = false
    Run()
    eq(calls, 1, "reprend après")
    combat = true
    Zone:Load("i289", nil, function() calls = calls + 1 end)
    Run(3)
    Zone:Cancel()
    Run()
    eq(calls, 1, "annulé pendant le combat")
    eq(#timers, 0)
end)

Test("erreur chez nous : le panneau reçoit quand même une liste", function()
    local Zone = New()
    PaperPlates_API.ns.Mobs.Seen = function() error("cassé") end
    local got
    Zone:Load("world", 1429, function(list) got = list end)
    eq(pcall(Run), false, "l'erreur reste visible")
    eq(#got.mobs, 0)
    eq(#timers, 0)
end)

Test("nos faits sont propres", function()
    local _, Facts = New()
    for instance, d in pairs(Facts.dungeons) do
        local used = {}
        assert(type(d.area[1]) == "number" and next(d.boss), "instance " .. instance)
        for key in pairs(d) do assert(key == "area" or key == "boss" or key == "caster" or key == "melee", key) end
        for _, group in ipairs({ "boss", "caster", "melee" }) do
            for id, name in pairs(d[group] or {}) do
                assert(type(id) == "number" and type(name) == "string" and name ~= "", "fait " .. tostring(id))
                eq(used[id], nil, "deux fois " .. id)
                used[id] = true
            end
        end
    end
end)
