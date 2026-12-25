-- Paper Plates Options : onglet « Zone ». En donjon : quatre groupes à colorer. Dehors : chaque mob par son nom.
-- La liste vient de O.Zone (Zone.lua), qui la prépare par petits morceaux ; ici, seulement l'affichage.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Mobs = ns.Mobs
local PAD = O.PAD

local LEFT = 372
local RIGHT_X = PAD + LEFT + 20
local RIGHT = O.PAGE_W - RIGHT_X - PAD
local BLOCK, LINE = 44, 22                       -- hauteur d'un groupe, d'un mob
local EXAMPLE = 4                                -- mob d'exemple sans sort ni problème d'aggro : sa couleur se voit en entier
local MAX_NAMES = 12                             -- noms résumés sous un groupe

-- ---------------------------------------------------------------- lieux

-- Nom d'un donjon dans la langue du jeu, ou de la zone où est le joueur si id manque
-- Minuscules, lettres accentuées comprises (É, Ç... : deux octets, la minuscule est 32 plus loin)
local function Plain(text)
    return (text:gsub("[A-Z]", string.lower):gsub("\195([\128-\150\152-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end

local function RealZone(id)
    local name = GetRealZoneText and A.Ask(GetRealZoneText, id)
    return type(name) == "string" and name ~= "" and name or nil
end

local function DungeonName(id) return RealZone(id) or L["Donjon n° %d"]:format(id) end

local function Here()
    local ctx, name, inside = Mobs:Context()
    if not inside then name = RealZone() or name end
    return { key = "here", ctx = ctx, inside = inside, name = name, map = not inside and Mobs:MapID() or nil }
end

-- Où l'on est, les mobs déjà colorés, puis les donjons (à préparer avant d'y entrer)
local function Places()
    local here = Here()
    local out, ids = { here }, {}
    if next(A.db.mobs.world or {}) then out[2] = { key = "mine", ctx = "world", name = L["Tous mes mobs colorés"] } end
    for id in pairs(O.Facts and O.Facts.dungeons or {}) do ids[id] = true end
    for ctx in pairs(A.db.groups) do
        local id = tonumber(ctx:match("^i(%d+)$"))
        if id then ids[id] = true end
    end
    local dungeons = {}
    for id in pairs(ids) do
        if "i" .. id ~= here.ctx then dungeons[#dungeons + 1] = { key = "i" .. id, ctx = "i" .. id, inside = true, name = DungeonName(id) } end
    end
    table.sort(dungeons, function(a, b) return a.name < b.name end)
    for _, place in ipairs(dungeons) do out[#out + 1] = place end
    return out
end

-- ---------------------------------------------------------------- mobs

local function Levels(m)
    if m.rank == "worldboss" or m.rank == "boss" then return L["Boss"] end
    if not m.min then return "" end
    local text = m.max and m.max ~= m.min and m.min .. "-" .. m.max or tostring(m.min)
    return m.rank ~= nil and m.rank ~= "normal" and text .. "+" or text
end

-- Un nom peut cacher plusieurs numéros : ils partagent la même couleur
local function Ids(m) return m.ids or { m.id } end
local function ColorOf(m)
    local list = A.db.mobs.world or {}
    for _, id in ipairs(Ids(m)) do
        if list["n" .. id] then return list["n" .. id] end
    end
end

-- Mobs déjà colorés, présentés comme une liste de zone
local function Mine()
    local out = {}
    for _, m in ipairs(Mobs:List("world")) do
        local e = m.entry
        out[#out + 1] = { id = tonumber(m.key:sub(2)), name = Mobs:Describe(e), rank = e.rank, mana = e.mana, zone = e.zone,
            min = e.level ~= -1 and e.level or nil, group = Mobs:GroupOf(e.rank, e.level, e.mana) }
    end
    return out
end

local function Names(list)
    local out = {}
    for i = 1, math.min(#list, MAX_NAMES) do out[i] = list[i].name end
    return table.concat(out, ", ")
end

local function KeyText(inside)
    local key = GetBindingKey and A.Ask(GetBindingKey, "PAPERPLATES_MOB")
    local text
    if type(key) == "string" then
        text = inside and L["Touche %s : colore un seul mob, sous ta souris ou en cible, tant que sa plaque reste affichée."]
            or L["Touche %s : ouvre les couleurs du mob sous ta souris ou en cible."]
        return text:format(key)
    end
    text = inside and L["/pp mob colore un seul mob, sous ta souris ou en cible, tant que sa plaque reste affichée."]
        or L["/pp mob ouvre les couleurs du mob sous ta souris ou en cible."]
    return text .. " " .. L["Tu peux lui donner une touche : options du jeu, Raccourcis, Paper Plates."]
end

-- ---------------------------------------------------------------- page

function O.BUILD.zone(page)
    local place                                  -- lieu montré
    local data                                   -- sa liste ; nil : elle se prépare
    local group = "boss"                         -- groupe choisi, ou "unsure"
    local mob                                    -- mob choisi dehors
    local everywhere = false                     -- « Pour tous les donjons »

    local where = Kit.Button(page, "", LEFT, 24)
    where:SetPoint("TOPLEFT", PAD, -PAD)
    Kit.Arrow(where)
    local source = Kit.Text(page, 12, Kit.C.mut)
    source:SetPoint("TOPLEFT", RIGHT_X, -PAD - 6)
    source:SetWidth(RIGHT)
    source:SetText(L["Installe Questie pour voir tous les noms."])

    -- ------------------------------------------------------------ à gauche, en donjon

    local dungeon = CreateFrame("Frame", nil, page)
    dungeon:SetPoint("TOPLEFT", PAD, -52)
    dungeon:SetSize(LEFT, 422)
    local blocks = {}
    local function Block(key, title)
        local b = Kit.Row(CreateFrame("Button", nil, dungeon))
        b:SetSize(LEFT, BLOCK)
        b:SetPoint("TOPLEFT", 0, -#blocks * BLOCK)
        if key == "unsure" then
            local mark = Kit.Title(b, 16)
            mark:SetPoint("CENTER", b, "LEFT", 19, 0)
            mark:SetText("?")
        else
            b.swatch = Kit.Swatch(b, 22, 22)
            b.swatch:SetPoint("LEFT", 8, 0)
            b.swatch:EnableMouse(false)
        end
        local name = Kit.Text(b, 13)
        name:SetPoint("TOPLEFT", 42, -6)
        name:SetText(title)
        b.count = Kit.Text(b, 12, Kit.C.mut)
        b.count:SetPoint("TOPRIGHT", -8, -7)
        b.names = Kit.Text(b, 12, Kit.C.mut)
        b.names:SetPoint("TOPLEFT", 42, -24)
        b.names:SetWidth(LEFT - 50)
        b.key = key
        b:SetScript("OnClick", function()
            group = key
            page:Refresh()
        end)
        blocks[#blocks + 1] = b
    end
    for _, g in ipairs(Mobs.GROUPS) do Block(g[1], L[g[2]]) end
    Block("unsure", L["Groupe pas sûr"])
    local members = O.List(dungeon, LEFT, 10, LINE, function(row)
        row:EnableMouse(false)                   -- à lire seulement
        row.level = Kit.Text(row, 12, Kit.C.mut)
        row.level:SetPoint("RIGHT", -6, 0)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 8, 0)
        row.text:SetPoint("RIGHT", -70, 0)
    end, function(row, m, i)
        row:SetLights(i)
        row.text:SetText(m.name)
        row.level:SetText(Levels(m))
    end)
    local quiet = Kit.Text(members, 12, Kit.C.mut)
    quiet:SetPoint("CENTER")

    -- ------------------------------------------------------------ à gauche, dehors

    local outside = CreateFrame("Frame", nil, page)
    outside:SetPoint("TOPLEFT", PAD, -52)
    outside:SetSize(LEFT, 422)
    local search = Kit.Edit(outside, LEFT, 24)
    search:SetPoint("TOPLEFT")
    local hint = Kit.Text(search, 12, Kit.C.off)
    hint:SetPoint("LEFT", 7, 0)
    hint:SetText(L["Chercher un mob"])
    local list = O.List(outside, LEFT, 16, 24, function(row)
        row.swatch = Kit.Swatch(row, 28, 14)
        row.swatch:SetPoint("LEFT", 8, 0)
        row.swatch:EnableMouse(false)
        row.level = Kit.Text(row, 12, Kit.C.mut)
        row.level:SetPoint("RIGHT", -6, 0)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 46, 0)
        row.text:SetPoint("RIGHT", -70, 0)
        row:SetScript("OnClick", function()
            mob = row.mob
            page:Refresh()
        end)
    end, function(row, m, i)
        row.mob = m
        row:SetLights(i, m == mob)
        local c = ColorOf(m)
        row.swatch:SetColor(c and c[1] or 0.13, c and c[2] or 0.12, c and c[3] or 0.11)
        row.text:SetText(m.name)
        row.level:SetText(Levels(m))
    end)
    list:SetPoint("TOPLEFT", 0, -32)
    local empty = Kit.Para(list, 12, LEFT - 60)
    empty:SetPoint("CENTER")
    empty:SetHeight(60)
    empty:SetJustifyH("CENTER")
    empty:SetJustifyV("MIDDLE")
    search:SetScript("OnTextChanged", function()
        hint:SetShown(search:GetText() == "")
        if data then page:FillList() end
    end)
    search:SetScript("OnEnterPressed", search.ClearFocus)

    function page:FillList()
        local text, found = Plain(search:GetText()), {}
        for _, m in ipairs(data and data.mobs or {}) do
            if text == "" or Plain(m.name):find(text, 1, true) then found[#found + 1] = m end
        end
        list:Set(found)
        empty:SetShown(#found == 0)
        empty:SetText(not data and L["La liste se prépare..."] or text ~= "" and L["Aucun mob de ce nom."]
            or L["Aucun mob connu ici pour l'instant. Ceux que tu croises s'ajoutent tout seuls."])
    end

    -- ------------------------------------------------------------ à droite

    local stage = O.Stage(page, RIGHT, 132, 1.6)
    stage:SetPoint("TOPLEFT", RIGHT_X, -52)
    local title = Kit.Title(page, 14)
    title:SetPoint("TOPLEFT", RIGHT_X, -196)
    title:SetWidth(RIGHT)

    -- Une couleur pour tout le jeu doit se voir ici aussi : celle de ce donjon, s'il en a une, s'efface
    local function setGroup(ctx, g, r, green, b)
        if everywhere then
            Mobs:SetGroup("default", g, r, green, b)
            Mobs:SetGroup(ctx, g)
        else
            Mobs:SetGroup(ctx, g, r, green, b)
        end
    end
    local colors = O.ColorBox(page, RIGHT, function(key, r, g, b)
        if key.group then
            setGroup(key.ctx, key.group, r, g, b)
        else
            local m = key.mob
            for _, id in ipairs(Ids(m)) do
                Mobs:Set("world", "n" .. id, r, g, b, { name = m.name, level = m.max or m.min, rank = m.rank, mana = m.mana, zone = m.zone or key.zone })
            end
        end
        O.MobsChanged()
    end, function(key)
        if key.group then
            setGroup(key.ctx, key.group)
        else
            for _, id in ipairs(Ids(key.mob)) do Mobs:Clear("world", "n" .. id) end
        end
        O.MobsChanged()
    end)
    colors:SetPoint("TOPLEFT", RIGHT_X, -220)
    local half = (RIGHT - 8) / 2
    local scope = CreateFrame("Frame", nil, page)
    scope:SetPoint("TOPLEFT", RIGHT_X, -294)
    scope:SetSize(RIGHT, 22)
    local one = Kit.Button(scope, L["Pour ce donjon"], half, 22)
    one:SetPoint("LEFT")
    one:SetScript("OnClick", function() everywhere = false; page:Refresh() end)
    local all = Kit.Button(scope, L["Pour tous les donjons"], half, 22)
    all:SetPoint("RIGHT")
    all:SetScript("OnClick", function() everywhere = true; page:Refresh() end)
    local note = Kit.Para(page, 12, RIGHT)
    note:SetHeight(80)
    local keys = Kit.Para(page, 12, RIGHT)
    keys:SetPoint("BOTTOMLEFT", RIGHT_X, PAD)
    keys:SetHeight(62)
    keys:SetJustifyV("BOTTOM")

    -- ------------------------------------------------------------ dessin

    local function drawRight(shown, name, key, color, own, clearText, sample)
        stage:SetShown(shown)
        title:SetShown(shown)
        colors:SetShown(shown)
        if not shown then return end
        title:SetText(name)
        colors:Set(key, color, own, clearText)
        local cfg = O.Calm(A.cfg)
        stage:Fit(cfg, false)
        stage:Draw(cfg, EXAMPLE, false, key.ctx, sample)
    end

    local function refreshDungeon()
        local count = #blocks
        for i, b in ipairs(blocks) do
            local mobs = data and (data.groups[b.key] or data.unsure) or {}
            if b.key == "unsure" then
                b:SetShown(#mobs > 0)
                if #mobs == 0 then count = count - 1 end
            else
                local c = Mobs:GroupColor(place.ctx, b.key)
                b.swatch:SetColor(c[1], c[2], c[3])
            end
            b:SetLights(i, b.key == group)
            b.count:SetText(#mobs > 0 and #mobs or "")
            b.names:SetText(not data and L["La liste se prépare..."] or #mobs > 0 and Names(mobs) or L["Aucun nom connu"])
        end
        local mobs = data and (data.groups[group] or data.unsure) or {}
        members:ClearAllPoints()
        members:SetPoint("TOPLEFT", 0, -count * BLOCK - 10)
        members:Set(mobs, count == #blocks and 8 or 10)
        quiet:SetShown(#mobs == 0)
        quiet:SetText(data and L["Aucun nom connu"] or L["La liste se prépare..."])

        note:ClearAllPoints()
        if group == "unsure" then
            note:SetPoint("TOPLEFT", RIGHT_X, -56)
            note:SetText(L["Personne n'a encore noté si ces élites ont de la mana. Rien à régler : en jeu, Paper Plates le lit sur le mob et lui donne la bonne couleur."])
            drawRight(false)
        else
            note:SetPoint("TOPLEFT", RIGHT_X, -326)
            note:SetText(L["Avant le combat, le jeu présente souvent les boss et les rares comme de simples élites. La couleur Boss vient surtout une fois le combat commencé."])
            local color, own = Mobs:GroupColor(place.ctx, group)
            local name
            for _, g in ipairs(Mobs.GROUPS) do name = g[1] == group and L[g[2]] or name end
            if everywhere then own = A.db.groups.default and A.db.groups.default[group] ~= nil or own end
            drawRight(true, name, { ctx = place.ctx, group = group }, color, own,
                everywhere and L["Couleur d'origine"] or L["Couleur commune"], { group = group, name = mobs[1] and mobs[1].name })
        end
        scope:SetShown(group ~= "unsure")
        one:SetActive(not everywhere)
        all:SetActive(everywhere)
    end

    local function refreshOutside()
        page:FillList()
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", RIGHT_X, mob and -294 or -56)
        note:SetText(mob and "" or L["Choisis un mob dans la liste pour lui donner une couleur."])
        scope:Hide()
        local c = mob and ColorOf(mob)
        drawRight(mob ~= nil, mob and mob.name, { ctx = "default", mob = mob, zone = place.name }, c, c ~= nil, L["Enlever la couleur"],
            mob and { outside = true, group = mob.group, name = mob.name, color = c })
    end

    function page:Redraw() end
    function page:Refresh()
        place = place or Here()
        where:SetLabel(place.key == "here" and L["Ici : %s"]:format(place.name) or place.name)
        dungeon:SetShown(place.inside)
        outside:SetShown(not place.inside)
        source:SetShown(data ~= nil and place.key ~= "mine" and not data.source.installed)
        keys:SetText(KeyText(place.inside))
        if place.inside then refreshDungeon() else refreshOutside() end
    end

    -- ------------------------------------------------------------ chargement

    local function load(new)
        O.Zone:Cancel()
        if not place or place.key ~= new.key or place.ctx ~= new.ctx then
            group, mob = "boss", nil
            search:SetText("")
        end
        place, data = new, nil
        if new.key == "mine" then
            data = { mobs = Mine() }
        else
            O.Zone:Load(new.ctx, new.map, function(result)
                if place ~= new then return end
                data = result
                if group == "unsure" and #data.unsure == 0 then group = "boss" end
                local old = mob
                mob = nil
                for _, m in ipairs(data.mobs) do
                    if old and m.id == old.id then mob = m end
                end
                page:Refresh()
            end)
        end
        page:Refresh()
    end

    where:SetScript("OnClick", function()
        local places, items = Places(), {}
        for i, p in ipairs(places) do items[i] = { p, i == 1 and L["Ici : %s"]:format(p.name) or p.name } end
        local current
        for _, p in ipairs(places) do current = p.key == place.key and p or current end
        O.Menu(where, items, current, load)
    end)

    -- Le joueur change de zone avec la fenêtre ouverte : la page suit, sauf s'il prépare un autre lieu
    page:SetScript("OnEvent", function()
        if place and place.key ~= "here" then return end
        C_Timer.After(0, function()               -- après le noyau, qui note le nouveau lieu
            if page:IsVisible() and place.key == "here" then load(Here()) end
        end)
    end)
    page:SetScript("OnShow", function()
        page:RegisterEvent("ZONE_CHANGED_NEW_AREA")
        page:RegisterEvent("PLAYER_ENTERING_WORLD")
        load(Here())
    end)
    page:SetScript("OnHide", function()
        page:UnregisterAllEvents()
        O.Zone:Cancel()
    end)
    O.zonePage = page
end

-- Les couleurs de mobs changent sans passer par A:OnChange
function O.MobsChanged()
    if O.zonePage and O.zonePage:IsVisible() then O.zonePage:Refresh() end
end
