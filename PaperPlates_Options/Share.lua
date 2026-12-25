-- Paper Plates Options : exporter et importer un profil. "PP2:" + base64(somme + lignes « clé=valeur »).
-- « PP1: » (0.1.0) se lit toujours : Styles et Mobs mettent ces vieux réglages au goût du jour.
-- Le texte importé vient de n'importe où : rien n'est exécuté, tout est borné, puis réparé par Styles et Mobs.
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L

local Share = {}
ns.Share = Share

local PREFIX = "PP2:"
local KNOWN = { ["PP1:"] = true, ["PP2:"] = true }
local MAX = 200000                               -- longueur maximale d'un texte
local DEPTH = 5                                  -- elements.cast.color.1 : 4 niveaux suffisent aujourd'hui
local NAME_MAX = 34                              -- 40 au plus dans le noyau, avec la place d'un numéro

local type, pairs, tonumber = type, pairs, tonumber
local floor, concat = math.floor, table.concat

-- ---------------------------------------------------------------- base64 et somme de contrôle

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VALUE = {}
for i = 1, 64 do VALUE[B64:byte(i)] = i - 1 end

local function Letter(n) return B64:sub(n + 1, n + 1) end

local function Encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        out[#out + 1] = Letter(floor(n / 262144)) .. Letter(floor(n / 4096) % 64)
            .. (b and Letter(floor(n / 64) % 64) or "=") .. (c and Letter(n % 64) or "=")
    end
    return concat(out)
end

-- s : déjà vérifié (lettres du base64, longueur multiple de 4)
local function Decode(s)
    local out = {}
    for i = 1, #s, 4 do
        local a, b, c, d = s:byte(i, i + 3)
        c, d = VALUE[c], VALUE[d]
        local n = (VALUE[a] or 0) * 262144 + (VALUE[b] or 0) * 4096 + (c or 0) * 64 + (d or 0)
        local bytes = string.char(floor(n / 65536), floor(n / 256) % 256, n % 256)
        out[#out + 1] = d and bytes or bytes:sub(1, c and 2 or 1)
    end
    return concat(out)
end

local function Sum(s)
    local h = 7
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 16777213 end
    return ("%d"):format(h)
end

-- ---------------------------------------------------------------- écriture

-- Tout ce qui pourrait se confondre avec nos séparateurs devient %XX
local function Escape(s) return (s:gsub("[^%w_: \128-\255-]", function(c) return ("%%%02X"):format(c:byte()) end)) end
local function Unescape(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end

local function SortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

-- Réglages : « chemin=type + valeur ». Une clé numérique s'écrit #1.
local function WriteTable(out, path, t)
    for _, k in ipairs(SortedKeys(t)) do
        local v = t[k]
        local here = path .. "." .. (type(k) == "number" and "#" .. k or Escape(k))
        if type(v) == "table" then WriteTable(out, here, v)
        elseif type(v) == "number" then out[#out + 1] = here .. ("=n%.6g"):format(v)
        elseif type(v) == "boolean" then out[#out + 1] = here .. (v and "=b1" or "=b0")
        elseif type(v) == "string" then out[#out + 1] = here .. "=s" .. Escape(v) end
    end
end

-- Mobs : une ligne courte par couleur, sinon un gros joueur dépasse vite la limite
local function WriteMobs(out, mobs)
    for _, ctx in ipairs(SortedKeys(mobs)) do
        for _, key in ipairs(SortedKeys(mobs[ctx])) do
            local e = mobs[ctx][key]
            out[#out + 1] = ("mob.%s.%s=%.3g,%.3g,%.3g,%s,%s,%s,%s,%s"):format(Escape(ctx), Escape(key), e[1], e[2], e[3],
                e.level or "", Escape(e.rank or ""), e.mana and "1" or e.mana == false and "0" or "", Escape(e.name or ""), Escape(e.zone or ""))
        end
    end
end

-- Couleurs des groupes, communes ou d'un donjon
local function WriteGroups(out, groups)
    for _, ctx in ipairs(SortedKeys(groups)) do
        for _, group in ipairs(SortedKeys(groups[ctx])) do
            local c = groups[ctx][group]
            out[#out + 1] = ("group.%s.%s=%.3g,%.3g,%.3g"):format(Escape(ctx), Escape(group), c[1], c[2], c[3])
        end
    end
end

-- Renvoie le texte à partager, ou nil et la raison
function Share:Export(withMobs)
    local out = { "name=s" .. Escape(A.char.profile) }
    WriteTable(out, "cfg", A.cfg)
    if withMobs then
        WriteMobs(out, A.db.mobs)
        WriteGroups(out, A.db.groups)
    end
    local body = concat(out, "\n")
    local text = PREFIX .. Encode(Sum(body) .. "\n" .. body)
    if #text > MAX then return nil, L["Trop de couleurs de mobs pour un seul texte : exporte sans elles."] end
    return text
end

-- ---------------------------------------------------------------- lecture

local function Number(s)
    local v = tonumber(s)
    if v and v == v and v > -1e9 and v < 1e9 then return v end       -- ni nan, ni infini
end

local function Value(s)
    local kind, rest = s:sub(1, 1), s:sub(2)
    if kind == "n" then return Number(rest) end
    if kind == "s" then return Unescape(rest) end
    if kind == "b" then return rest == "1" end
end

local function Split(s, sep)
    local out = {}
    for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end
    return out
end

-- Pose v au bout du chemin ; une ligne qui contredit une autre est ignorée
local function Put(root, path, v)
    if #path > DEPTH then return end
    for i = 1, #path do
        local k = path[i]
        k = k:sub(1, 1) == "#" and Number(k:sub(2)) or Unescape(k)
        if i == #path then
            if type(root[k]) ~= "table" then root[k] = v end
        else
            if root[k] == nil then root[k] = {} end
            root = root[k]
            if type(root) ~= "table" then return end
        end
    end
end

local MANA = { ["1"] = true, ["0"] = false }
local function PutMob(mobs, path, s)
    if #path ~= 2 then return end
    local ctx, key, v = Unescape(path[1]), Unescape(path[2]), Split(s, ",")
    mobs[ctx] = mobs[ctx] or {}
    mobs[ctx][key] = {
        Number(v[1]), Number(v[2] or ""), Number(v[3] or ""), level = Number(v[4] or ""), rank = Unescape(v[5] or ""),
        mana = MANA[v[6]], name = v[7] and v[7] ~= "" and Unescape(v[7]) or nil, zone = v[8] and v[8] ~= "" and Unescape(v[8]) or nil,
    }
end

local function PutGroup(groups, path, s)
    if #path ~= 2 then return end
    local ctx, v = Unescape(path[1]), Split(s, ",")
    groups[ctx] = groups[ctx] or {}
    groups[ctx][Unescape(path[2])] = { Number(v[1]), Number(v[2] or ""), Number(v[3] or "") }
end

local function Count(lists)
    local n = 0
    for _, list in pairs(lists) do
        for _ in pairs(list) do n = n + 1 end
    end
    return n
end

-- Nom affichable et accepté par A:NewProfile, sans couper une lettre accentuée
local function CleanName(name)
    if type(name) ~= "string" then name = "" end
    name = name:gsub("[%c|]", "")
    if #name > NAME_MAX then
        local cut = NAME_MAX
        while cut > 0 and name:byte(cut + 1) >= 128 and name:byte(cut + 1) < 192 do cut = cut - 1 end
        name = name:sub(1, cut)
    end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    return name ~= "" and name or L["Profil importé"]
end

-- Renvoie { cfg, mobs|nil, groups|nil, name, count } sans rien modifier, ou nil et la raison
function Share:Import(text)
    if type(text) ~= "string" then return nil, L["Colle d'abord un texte exporté par Paper Plates."] end
    if #text > MAX * 1.1 then return nil, L["Ce texte est trop long."] end
    text = text:gsub("%s+", "")                  -- un site ou une discussion peut couper les lignes
    if text == "" then return nil, L["Colle d'abord un texte exporté par Paper Plates."] end
    if not KNOWN[text:sub(1, #PREFIX)] then
        if text:find("^PP%d+:") then return nil, L["Ce texte vient d'une version plus récente de Paper Plates."] end
        return nil, L["Ce n'est pas un texte exporté par Paper Plates (il commence par PP2:)."]
    end
    if #text > MAX then return nil, L["Ce texte est trop long."] end
    local broken = L["Ce texte est incomplet ou abîmé : copie-le en entier."]
    local code = text:sub(#PREFIX + 1)
    if #code % 4 ~= 0 or not code:find("^[A-Za-z0-9+/]+=?=?$") then return nil, broken end
    local sum, body = Decode(code):match("^(%d+)\n(.*)$")
    if not sum or sum ~= Sum(body) then return nil, broken end

    local raw, mobs, groups = {}, {}, {}
    for line in body:gmatch("[^\n]+") do
        local where, value = line:match("^([^=]+)=(.*)$")
        if where then
            local path = Split(where, ".")
            if path[1] == "mob" then
                table.remove(path, 1)
                PutMob(mobs, path, value)
            elseif path[1] == "group" then
                table.remove(path, 1)
                PutGroup(groups, path, value)
            else
                local v = Value(value)
                if v ~= nil then Put(raw, path, v) end
            end
        end
    end
    if type(raw.cfg) ~= "table" then return nil, L["Ce texte ne contient aucun réglage."] end
    mobs, groups = ns.Mobs:Sanitize(mobs), ns.Mobs:SanitizeGroups(groups)
    return { cfg = ns.Styles:Repair(raw.cfg), mobs = next(mobs) and mobs or nil, groups = next(groups) and groups or nil,
        name = CleanName(raw.name), count = Count(mobs) + Count(groups) }
end

-- ---------------------------------------------------------------- application

-- Ajoute ce qui manque ; renvoie le nombre de couleurs ajoutées
local function Merge(into, from)
    local added = 0
    for ctx, list in pairs(from or {}) do
        local mine = into[ctx] or {}
        into[ctx] = mine
        for key, entry in pairs(list) do
            if mine[key] == nil then
                mine[key] = A.Copy(entry)
                added = added + 1
            end
        end
    end
    return added
end

-- Crée un NOUVEAU profil, l'active, ajoute les couleurs de mobs. Une couleur déjà choisie par le joueur reste.
-- Renvoie true, nom du profil, nombre de couleurs ajoutées ; ou false et la raison.
function Share:Apply(result, name)
    if type(result) ~= "table" or type(result.cfg) ~= "table" then return false, L["Ce texte ne contient aucun réglage."] end
    local base = CleanName(name or result.name)
    local free, n = base, 1
    while A.db.profiles[free] do
        n = n + 1
        free = base .. " " .. n
    end
    local ok, why = A:NewProfile(free, result.cfg)
    if not ok then return false, why end
    local added = Merge(A.db.mobs, result.mobs) + Merge(A.db.groups, result.groups)
    ns.Engine:RecolorAll()
    return true, free, added
end
