-- Paper Plates : noyau (base, profils, outils communs).
local ADDON, ns = ...
local L = ns.L

local A = {}
ns.A = A

A.TITLE = "Paper Plates"
A.VERSION = "0.4.3"
A.DB_VERSION = 5

local pcall, type = pcall, type
local issecret = issecretvalue

-- Vrai si la valeur est « secrète » : aucun calcul, aucune comparaison, aucune clé de table permis.
local function IsSecret(v)
    if type(v) == "nil" or not issecret then return false end
    return issecret(v)
end
A.IsSecret = IsSecret

-- Premier retour LISIBLE de fn(a, b, c), ou nil si la fonction manque, échoue, ou répond par un secret
function A.Ask(fn, a, b, c)
    if not fn then return nil end
    local ok, v = pcall(fn, a, b, c)
    if not ok or IsSecret(v) then return nil end
    return v
end

function A.Print(msg)
    print("|cffffd200" .. A.TITLE .. "|r : " .. tostring(msg))
end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = type(v) == "table" and Copy(v) or v end
    return c
end
A.Copy = Copy

-- ---------------------------------------------------------------- mode du personnage

-- "dps" (DPS et soigneur, par défaut) ou "tank". Choisi à la main, jamais changé tout seul.
function A:Role() return self.char.role end
function A:SetRole(role)
    self.char.role = role == "tank" and "tank" or "dps"
    self:SettingsChanged()
end

function A:Enabled() return self.db.enabled ~= false end
function A:SetEnabled(on)
    self.db.enabled = on and true or false
    self:SettingsChanged()
end

-- ---------------------------------------------------------------- changements

local listeners = {}
function A:OnChange(fn) listeners[#listeners + 1] = fn end

-- À appeler après TOUT changement de réglage
function A:SettingsChanged()
    if not self.ready then return end
    ns.Engine:RestyleAll()
    for i = 1, #listeners do listeners[i]() end
end

-- ---------------------------------------------------------------- profils

local DEFAULT = "Default"

function A:Profiles()
    local names = {}
    for name in pairs(self.db.profiles) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function A:UseProfile(name)
    if not self.db.profiles[name] then return false end
    self.char.profile = name
    self.cfg = self.db.profiles[name]
    self:SettingsChanged()
    return true
end

-- Nom propre (sans espaces autour, 40 caractères au plus) ou nil
local function CleanName(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("[%c|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or #name > 40 then return nil end
    return name
end

-- from : nom d'un profil à copier, ou un cfg déjà réparé, ou nil (profil neuf)
function A:NewProfile(name, from)
    name = CleanName(name)
    if not name then return false, L["Donne un nom au profil (40 caractères au plus)."] end
    if self.db.profiles[name] then return false, L["Ce nom de profil existe déjà."] end
    local src = type(from) == "table" and from or self.db.profiles[from]
    self.db.profiles[name] = src and Copy(src) or ns.Styles:New()
    self:UseProfile(name)
    return true
end

function A:DeleteProfile(name)
    if not self.db.profiles[name] then return false, L["Ce profil n'existe pas."] end
    local names = self:Profiles()
    if #names < 2 then return false, L["Il faut garder au moins un profil."] end
    self.db.profiles[name] = nil
    if self.char.profile == name then self:UseProfile(self:Profiles()[1]) end
    return true
end

-- Un style neuf, avec le texte de vie choisi et les choix d'aggro que le joueur a changés dans l'ancien ; sauf ce que le
-- style montre (bord, vie, lueur). before : réglages d'origine de l'ancien, s'ils ne sont plus ceux d'aujourd'hui.
local SHOWN = { edge = true, healthColor = true, glow = true, glowAt = true }
local function Restyled(style, cfg, before)
    before = before or cfg.old and ns.Styles:Old(cfg.style) or ns.Styles:New(cfg.style)
    local new, def, old = ns.Styles:New(style), before.aggro, cfg.aggro
    new.elements.healthText.format = cfg.elements.healthText.format
    for key, value in pairs(old) do
        if key == "colors" then
            for level, c in pairs(value) do
                local d = def.colors[level]
                if c[1] ~= d[1] or c[2] ~= d[2] or c[3] ~= d[3] then new.aggro.colors[level] = Copy(c) end
            end
        elseif not SHOWN[key] and value ~= def[key] then
            new.aggro[key] = value
        end
    end
    return new
end

-- Le joueur a-t-il réglé quelque chose qu'un changement de style effacerait ?
function A:Edited() return not ns.Styles.Same(self.cfg, Restyled(self.cfg.style, self.cfg)) end

function A:ApplyStyle(style)
    local new = Restyled(style, self.cfg)
    self.db.profiles[self.char.profile] = new
    self.cfg = new
    self.db.picked = true
    self:SettingsChanged()
end

-- Range cfg sous un nom libre : « Avant 0.4 », « Avant 0.4 (2) »...
local function Keep(db, keep, cfg)
    local free, n = keep, 2
    while db.profiles[free] do free, n = keep .. " (" .. n .. ")", n + 1 end
    db.profiles[free] = cfg
end

-- 0.3.0 : le profil en cours passe au style Classique ; l'ancien reste, tel quel, dans un profil à part
local function Renew(db, name)
    local old = db.profiles[name]
    local new = Restyled("simple", old, ns.Styles:Old(old.style))
    new.elements.healthText.format = "value"
    Keep(db, L["Avant 0.3"], old)
    db.profiles[name] = new
end

-- 0.4.0 : les cinq autres styles prennent le nouveau dessin. Un profil retouché garde ses changements, et une copie de
-- l'ancien reste à part. « Avant 0.3 » est déjà une copie gardée exprès : on n'y touche que si
-- le premier personnage à se connecter s'en sert.
local KEPT = { "Avant 0.3", "Before 0.3" }
local function Redraw(db, char, chosen)
    for _, name in ipairs(A.Profiles({ db = db })) do
        local kept = false
        for _, start in ipairs(KEPT) do kept = kept or name:sub(1, #start) == start end
        if not kept or name == char.profile then
            local old = db.profiles[name]
            local new, edited = ns.Styles:Update(old, chosen[old])
            if edited then Keep(db, name == char.profile and L["Avant 0.4"] or L["Avant 0.4"] .. " : " .. name, old) end
            db.profiles[name] = new
        end
    end
end

local function Load()
    if type(PaperPlatesDB) ~= "table" then PaperPlatesDB = {} end
    if type(PaperPlatesCharDB) ~= "table" then PaperPlatesCharDB = {} end
    local db, char = PaperPlatesDB, PaperPlatesCharDB
    A.db, A.char = db, char
    if (tonumber(db.version) or 0) == 1 then db.picked, db.migrated = false, true end      -- 0.1.0 : proposer les nouveaux styles
    local before = tonumber(db.version)
    local moved = before == 2                              -- 0.2.0 : quelques parties ont changé de place
    db.version = A.DB_VERSION
    db.picked, db.migrated = db.picked == true, db.migrated == true or nil
    if type(db.profiles) ~= "table" then db.profiles = {} end
    if type(db.mobs) ~= "table" then db.mobs = {} end
    if type(db.lang) ~= "string" then db.lang = "auto" end
    local chosen = {}                                      -- [cfg] = le joueur avait choisi son texte de vie
    for name, cfg in pairs(db.profiles) do
        if type(name) == "string" and type(cfg) == "table" then
            if moved then ns.Styles:Move(cfg) end
            local new, life = ns.Styles:Repair(cfg, before and before < 5)
            db.profiles[name] = new
            chosen[new] = life
        else
            db.profiles[name] = nil
        end
    end
    if next(db.profiles) == nil then db.profiles[DEFAULT] = ns.Styles:New() end
    if not db.profiles[char.profile or false] then
        char.profile = db.profiles[DEFAULT] and DEFAULT or A:Profiles()[1]
    end
    char.role = char.role == "tank" and "tank" or "dps"
    ns.SetLanguage(db.lang)
    if before == 2 or before == 3 then Renew(db, char.profile) end
    if before == 2 or before == 3 or before == 4 then Redraw(db, char, chosen) end
    A.cfg = db.profiles[char.profile]
    ns.Mobs:Repair()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        f:UnregisterEvent("ADDON_LOADED")
        Load()
    else
        f:UnregisterEvent("PLAYER_LOGIN")
        A.ready = true
        ns.Threat:Init()
        ns.Engine:Init()
        ns.Diag:Init()
        ns.Minimap:Init()
        ns.Welcome()
    end
end)
