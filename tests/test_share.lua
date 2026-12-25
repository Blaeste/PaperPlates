-- Export, import et fusion (PaperPlates_Options/Share.lua), en Lua pur : seuls Styles, Mobs et Share sont chargés.
local ns = {}
ns.L = setmetatable({}, { __index = function(_, k) return k end })
local recolored = 0
ns.Engine = { RecolorAll = function() recolored = recolored + 1 end }

local function Copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = type(v) == "table" and Copy(v) or v end
    return c
end

local A = { Copy = Copy, char = {}, db = {}, IsSecret = function() return false end, Ask = function() end }
ns.A = A
function A:NewProfile(name, from)                -- mêmes refus que le noyau
    if name == "" or #name > 40 or self.db.profiles[name] then return false, "nom refusé" end
    self.db.profiles[name] = Copy(from)
    self.char.profile, self.cfg = name, self.db.profiles[name]
    return true
end

LoadAddonFile("PaperPlates/Styles.lua", ns)
LoadAddonFile("PaperPlates/Mobs.lua", ns)
PaperPlates_API = { ns = ns }
LoadAddonFile("PaperPlates_Options/Share.lua", {})
local Share = ns.Share

local function Same(a, b, path)
    path = path or "racine"
    if type(a) ~= type(b) then error(path .. " : " .. type(a) .. " / " .. type(b)) end
    if type(a) == "number" then
        if math.abs(a - b) > 0.001 then error(path .. " : " .. a .. " / " .. b) end
    elseif type(a) ~= "table" then
        if a ~= b then error(path .. " : " .. tostring(a) .. " / " .. tostring(b)) end
    else
        for k, v in pairs(a) do Same(v, b[k], path .. "." .. tostring(k)) end
        for k in pairs(b) do if a[k] == nil then error(path .. " : " .. tostring(k) .. " en trop") end end
    end
end

local function Reset()
    A.db = { profiles = { ["Tank, été = 50% #1"] = ns.Styles:New("forge") }, mobs = {
        world = {
            n42 = { 0, 0, 1, level = -1, name = "Loup" },
            n43 = { 1, 0.5, 0.1, level = 18, rank = "elite", mana = true, zone = "Marche de l'Ouest" },
            n1234 = { 0.2, 0.4, 0.6, level = 20, rank = "boss", name = "Edwin, l'homme = 100%", zone = "Les Mortemines" },
        },
    }, groups = { default = { boss = { 1, 0, 0.5 } }, i36 = { caster = { 0, 1, 0 }, small = { 0.5, 0.5, 0.5 } } } }
    A.char.profile = "Tank, été = 50% #1"
    A.cfg = A.db.profiles[A.char.profile]
    A.cfg.elements.cast.x, A.cfg.scale, A.cfg.elements.name.on = -37, 1.35, false
end

-- base64 et somme refaits ici : c'est le format qui est vérifié, et des textes piégés peuvent être fabriqués
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function Pack(body, prefix)
    local h = 7
    for i = 1, #body do h = (h * 31 + body:byte(i)) % 16777213 end
    local data = ("%d\n"):format(h) .. body
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local s = ""
        for p = 3, 0, -1 do
            local v = math.floor(n / 64 ^ p) % 64 + 1
            s = s .. B64:sub(v, v)
        end
        out[#out + 1] = c and s or b and s:sub(1, 3) .. "=" or s:sub(1, 2) .. "=="
    end
    return (prefix or "PP2:") .. table.concat(out)
end

local function Refused(text, what)
    local before = Copy(A.db)
    local ok, result, why = pcall(Share.Import, Share, text)
    assert(ok, what .. " : erreur Lua " .. tostring(result))
    assert(result == nil, what .. " : accepté")
    assert(type(why) == "string" and why ~= "", what .. " : pas de message")
    Same(before, A.db, what)
    return why
end

-- ---------------------------------------------------------------- aller-retour
Reset()
local text = assert(Share:Export(true))
assert(text:find("^PP2:[A-Za-z0-9+/]+=*$"), "format")
local before = Copy(A.db)
local r = assert(Share:Import(text))
Same(before, A.db, "import sans confirmation")
Same(A.cfg, r.cfg)
Same(A.db.mobs, r.mobs)
Same(A.db.groups, r.groups)
assert(r.name == A.char.profile and r.count == 6, "nom, nombre")
local bare = assert(Share:Import(assert(Share:Export(false))))
assert(bare.mobs == nil and bare.groups == nil and bare.count == 0, "export sans mobs")
assert(Share:Export(true) == text, "export stable")

-- coupé en lignes par un site
Same(r, assert(Share:Import("  " .. text:gsub(("."):rep(60), "%0\r\n") .. "\n")))

-- ---------------------------------------------------------------- fusion
Reset()
A.db.mobs = { world = { n43 = { 0, 1, 0, level = 18, zone = "à moi" } } }
A.db.groups = { i36 = { caster = { 0.1, 0.2, 0.3 } } }
local ok, name, added = Share:Apply(r)
assert(ok and name == "Tank, été = 50% #1 2" and added == 4, "nom unique, ajouts")
assert(A.char.profile == name and recolored == 1, "profil choisi, plaques recolorées")
assert(A.db.mobs.world.n43.zone == "à moi" and A.db.groups.i36.caster[1] == 0.1, "les couleurs du joueur restent")
assert(A.db.mobs.world.n1234 and A.db.mobs.world.n42 and A.db.groups.i36.small and A.db.groups.default.boss, "couleurs ajoutées")
assert(A.db.mobs.world.n42 ~= r.mobs.world.n42 and A.db.groups.default.boss ~= r.groups.default.boss, "pas de table partagée")
ok, name, added = Share:Apply(r)
assert(ok and name == "Tank, été = 50% #1 3" and added == 0, "second import")
ok, name = Share:Apply(r, ("é"):rep(60) .. "|\n")
assert(ok and #name <= 40 and #name % 2 == 0, "nom long coupé entre deux lettres")
ok, name = Share:Apply(r, "  | ")
assert(ok and name == "Profil importé", "nom vide")
assert(Share:Apply(nil) == false and Share:Apply({}) == false, "résultat absent")

-- ---------------------------------------------------------------- n'importe quoi
Reset()
Refused(nil, "nil")
Refused({}, "table")
Refused("", "vide")
Refused(" \n\t", "espaces")
Refused("bonjour", "texte")
Refused("PP1:", "seul le préfixe")
Refused("PP1:====", "égal seulement")
Refused("PP1:QUJD", "sans somme")
Refused("PP1:" .. ("\0\255é|"):rep(50), "binaire")
Refused("PP2:QUJD", "PP2 sans somme")
assert(Refused("PP3:QUJD", "version"):find("récente"), "message de version")
Refused("PP1:" .. ("A"):rep(199996), "énorme mais permis")
Refused(("A"):rep(5000000), "énorme")
Refused("PP1:" .. ("A"):rep(300000), "trop long")
for cut = 1, #text - 1, 7 do Refused(text:sub(1, cut), "coupé à " .. cut) end
for i = 5, #text, 11 do
    local c = text:sub(i, i) == "A" and "B" or "A"
    Refused(text:sub(1, i - 1) .. c .. text:sub(i + 1), "lettre changée en " .. i)
end

-- somme juste, contenu piégé
Refused(Pack(""), "corps vide")
Refused(Pack("name=sX"), "aucun réglage")
Refused(Pack("cfg=n1"), "cfg n'est pas une table")
local evil = assert(Share:Import(Pack(table.concat({
    "cfg.style=ssquare", "cfg.scale=nnan", "cfg.offsetY=ninf", "cfg.otherAlpha=n-1e999", "cfg.targetScale=n999", "cfg.texture=sInterface\\evil",
    "cfg.elements=sfaux", "cfg.elements.health.w=n9999", "cfg.elements.health.on=b0", "cfg.elements.name=n4", "cfg.elements.name.x.y=n1",
    "cfg.colors.hostile.#1=n7", "cfg.colors.hostile.#nan=n7", "cfg.aggro.colors.bad=b1", "cfg.inconnu=n1", "cfg.#1=n1", "cfg..=n1", "cfg=n3",
    "cfg" .. (".a"):rep(20000) .. "=n1", "=", "===", "mob=1", "mob.a.b.c=1", "mob.world.n1=nan,inf,2", "mob.world.n2=1,1", "mob.world.n3=",
    "group.i36.boss=1,0,9", "group.i36.roi=1,1,1", "group.world.boss=1,1,1", "group.default.small=1,nan,1", "group.x=1", "group.i36=2", "mob.pirate.n1=1,1,1", "mob.world.zzz=1,1,1", "mob.world.n4=5,-3,0.5,nan,faux,2,%7cA%0a,Z", "mob.world.%00=1,1,1", "name=s%7c%00%0a",
}, "\n"))))
local def = ns.Styles:New("square")
def.targetScale = 1.6
Same(def, evil.cfg)
assert(evil.count == 2 and evil.name == "Profil importé", "un mob et un groupe propres")
Same({ i36 = { boss = { 1, 0, 1 } } }, evil.groups)
Same({ 1, 0, 0.5, name = "A", zone = "Z" }, evil.mobs.world.n4)

-- texte de la 0.1.0 : apparence neuve, choix d'aggro et couleurs exactes gardés, couleurs « niveau, rang, mana » écartées
for old, new in pairs({ modern = "simple", classic = "forge" }) do
    local got = assert(Share:Import(Pack(table.concat({ "name=sVieux", "cfg.style=s" .. old, "cfg.aggro.warnAt=n70", "cfg.elements.health.w=n200",
        "mob.i36.p%3a18%3aelite%3am=1,0,0,18,elite,1,,", "mob.world.n7=0,1,0,5,normal,0,Loup,Elwynn" }, "\n"), "PP1:")))
    local want = ns.Styles:New(new)
    want.aggro.warnAt = 70
    Same(want, got.cfg)
    assert(got.name == "Vieux" and got.count == 1 and got.mobs.world.n7.name == "Loup" and not got.mobs.i36, "couleurs de la 0.1.0")
end

-- hasard reproductible : octets quelconques avec une somme juste
math.randomseed(7)
local pieces = { "cfg", ".", "=", "n", "s", "b1", "#", "%", "%41", "\n", "mob", "group", "boss", "i36", ",", "1", "elements", "health", "\255", "world", "n1", "-", "e9" }
for _ = 1, 3000 do
    local t = {}
    for i = 1, math.random(60) do t[i] = pieces[math.random(#pieces)] end
    local fine, res = pcall(Share.Import, Share, Pack(table.concat(t)))
    assert(fine, res)
    if res then Same(ns.Styles:Repair(res.cfg), res.cfg) end
end

-- trop de couleurs : refus clair, et un gros export normal reste importable
for i = 1, 1500 do A.db.mobs.world["n" .. i] = { 0.123, 0.456, 0.789, level = 60, rank = "elite", mana = true, name = "Un mob assez long", zone = "Extérieur" } end
assert(Share:Import(assert(Share:Export(true))).count >= 1500, "1500 couleurs")
for i = 1, 9000 do A.db.mobs.world["n" .. i] = { 1, 1, 1, level = 60, name = "Un mob assez long", zone = "Extérieur" } end
local none, why = Share:Export(true)
assert(none == nil and type(why) == "string", "export trop long")
