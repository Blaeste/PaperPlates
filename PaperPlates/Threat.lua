-- Paper Plates : lecture de la menace, reprise de Not My Aggro 0.2.0 (même auteur). Seul endroit (avec Diag) qui appelle
-- l'API de menace.
-- Règle d'or : tester A.IsSecret(v) AVANT toute autre opération sur une valeur lue.
local ADDON, ns = ...
local A, L = ns.A, ns.L

local Threat = {}
ns.Threat = Threat

local pcall, type = pcall, type

local LOOSE_DELAY = 0.5           -- « pas sur le tank » doit durer ce temps avant de s'afficher (pas de clignotement)
local CHASER_PERIOD = 0.3         -- raid : au plus une recherche du poursuivant dans ce délai

-- ---------------------------------------------------------------------------
-- Jetons d'unités précalculés (aucune chaîne fabriquée pendant une lecture)
-- ---------------------------------------------------------------------------
local PARTY, PARTYPET, RAID, RAIDPET = {}, {}, {}, {}
for i = 1, 4 do PARTY[i], PARTYPET[i] = "party" .. i, "partypet" .. i end
for i = 1, 40 do RAID[i], RAIDPET[i] = "raid" .. i, "raidpet" .. i end

local others, nOthers = {}, 0     -- membres du groupe sauf moi, leurs familiers, le mien
local tanks, nTanks = {}, 0       -- les AUTRES tanks du groupe
local wasTank = {}                -- [jeton] = dernier rôle lisible (repli si le rôle devient secret)
local rolesSure = true            -- faux si un rôle ou une identité n'a pas pu être lu
local inRaid, groupSize = false, 0
local stale = true
local keepRoles = false            -- seuls les familiers ont pu changer : un rôle déjà lu avec certitude reste valable
local looseSince = {}             -- [jeton de nameplate] = depuis quand le monstre n'est pas sur le tank
local chaser = {}                 -- raid : dernier poursuivant trouvé { unit, at, value }

-- ---------------------------------------------------------------------------
-- Appels protégés : ne renvoient que du lisible, ou « inconnu »
-- ---------------------------------------------------------------------------
-- Valeur lisible de fn(a, b), ou nil si la fonction manque, refuse, ou répond par un secret
local function Ask(fn, a, b)
    if not fn then return nil end
    local ok, v = pcall(fn, a, b)
    if not ok or A.IsSecret(v) then return nil end
    return v
end

-- true / false, ou nil si la réponse est secrète ou refusée
local function SameUnit(a, b)
    local ok, v = pcall(UnitIsUnit, a, b)
    if not ok or A.IsSecret(v) then return nil end
    return v and true or false
end

-- lu (bool), état (nil ou 0..3). « lu » faux = état secret ou appel refusé.
local function State(who, mob)
    local ok, v = pcall(UnitThreatSituation, who, mob)
    if not ok or A.IsSecret(v) then return false, nil end
    if type(v) ~= "number" then v = nil end
    return true, v
end

-- État d'avance du jeu (0..3) : 0 = loin devant le deuxième, 1-2 = l'avance fond, 3 = pas premier. nil = inconnu.
-- Mesuré lisible même par la nameplate ; Blizzard s'en sert pour les nameplates des tanks.
local function Lead(who, mob)
    if not UnitThreatLeadSituation then return nil end
    local ok, v = pcall(UnitThreatLeadSituation, who, mob)
    if not ok or A.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

-- statut, pourcentage (chacun : lisible, secret ou nil). Mesuré : toujours secrets par « nameplateN »,
-- lisibles par « target » : `token` vaut « target » quand `mob` est ma cible. Rien par là : la nameplate.
local function Detailed(who, mob, token)
    local ok, _, status, scaled = pcall(UnitDetailedThreatSituation, who, token)
    if ok and type(scaled) ~= "nil" then return status, scaled end
    if token == mob then return nil, nil end
    ok, _, status, scaled = pcall(UnitDetailedThreatSituation, who, mob)
    if ok then return status, scaled end
    return nil, nil
end

local function Holds(who, mob)
    local known, state = State(who, mob)
    return known and state ~= nil and state >= 2
end

local function InCombat(unit) return Ask(UnitAffectingCombat, unit) and true or false end

-- Existe, ou réponse secrète (dans le doute on garde l'unité)
local function Exists(unit)
    local ok, v = pcall(UnitExists, unit)
    if not ok then return false end
    if A.IsSecret(v) then return true end
    return v and true or false
end

-- ---------------------------------------------------------------------------
-- Caches du groupe
-- ---------------------------------------------------------------------------
-- true / false, ou nil si le rôle est secret
local function ReadTankRole(unit)
    local unknown = false
    if UnitGroupRolesAssigned then
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        if not ok or A.IsSecret(role) then
            unknown = true
        elseif role == "TANK" then
            return true
        end
    end
    if inRaid and GetPartyAssignment then
        local ok, main = pcall(GetPartyAssignment, "MAINTANK", unit)
        if not ok or A.IsSecret(main) then
            unknown = true
        elseif main then
            return true
        end
    end
    if unknown then return nil end
    return false
end

local function AddMember(unit, pet)
    nOthers = nOthers + 1
    others[nOthers] = unit
    if Exists(pet) then                           -- UNIT_PET refait la liste
        nOthers = nOthers + 1
        others[nOthers] = pet
    end
    local tank = ReadTankRole(unit)
    if tank == nil then
        tank = wasTank[unit]
        if not keepRoles or tank == nil then rolesSure = false end
    else
        wasTank[unit] = tank
    end
    if tank then
        nTanks = nTanks + 1
        tanks[nTanks] = unit
    end
end

local function Rebuild()
    stale = false
    keepRoles = keepRoles and rolesSure
    nOthers, nTanks, rolesSure = 0, 0, true
    chaser.unit = nil
    local raid = IsInRaid() and true or false
    local size = IsInGroup() and GetNumGroupMembers() or 0
    -- groupe différent : les jetons ne désignent plus les mêmes joueurs
    if raid ~= inRaid or size ~= groupSize then wipe(wasTank) end
    inRaid, groupSize = raid, size
    if size == 0 then return end
    if raid then
        local mine = Ask(UnitInRaid, "player")    -- mon numéro, si la comparaison d'unités est secrète
        for i = 1, min(size, 40) do
            local me = SameUnit(RAID[i], "player")
            if me == nil and type(mine) == "number" then me = i == mine end
            if me == nil then
                rolesSure = false         -- peut-être moi : ne pas le compter comme « autre »
            elseif not me then
                AddMember(RAID[i], RAIDPET[i])
            end
        end
    else
        for i = 1, min(size - 1, 4) do AddMember(PARTY[i], PARTYPET[i]) end
    end
    if Exists("pet") then
        nOthers = nOthers + 1
        others[nOthers] = "pet"
    end
end

function Threat:Invalidate() stale, keepRoles = true, false end

-- ---------------------------------------------------------------------------
-- Questions sur le groupe
-- ---------------------------------------------------------------------------
local function TankHolds(mob)
    for i = 1, nTanks do
        if Holds(tanks[i], mob) then return true end
    end
    return false
end

local function OtherHolds(mob)
    for i = 1, nOthers do
        if Holds(others[i], mob) then return true end
    end
    return false
end

-- Plus grand % parmi les autres ; nil si personne, ou si un seul est secret ou refusé (un classement partiel mentirait).
-- En raid : seulement sur ma cible.
local function Chaser(mob, token)
    if inRaid then
        if token == mob then return nil end
        -- 40 joueurs et leurs familiers : le résultat sert un court instant
        if chaser.unit == mob and GetTime() - chaser.at < CHASER_PERIOD then return chaser.value end
    end
    local best
    for i = 1, nOthers do
        local ok, _, _, scaled = pcall(UnitDetailedThreatSituation, others[i], token)
        if not ok or A.IsSecret(scaled) then best = nil break end
        if type(scaled) == "number" and (not best or scaled > best) then best = scaled end
    end
    if inRaid then chaser.unit, chaser.at, chaser.value = mob, GetTime(), best end
    return best
end

-- Mode DPS : monstre engagé, tenu par un membre du groupe qui n'est pas tank. Au moindre doute : non.
local function IsLoose(mob, onTarget)
    if nTanks == 0 or not rolesSure then return false end
    if inRaid and not onTarget then return false end
    if not InCombat(mob) then return false end
    for i = 1, nTanks do
        local known, state = State(tanks[i], mob)
        if not known or (state and state >= 2) then return false end
    end
    return OtherHolds(mob)
end

-- Hors combat (les autres se battent sans moi) rien ne redessine tout seul : on repasse à la fin du délai
local function LooseCheck() ns.Engine:MarkThreat() end

-- Vrai seulement si ça dure : au moment où un monstre change de main, l'état passe par là un instant.
local function LooseForLong(mob, onTarget)
    if not IsLoose(mob, onTarget) then
        looseSince[mob] = nil
        return false
    end
    local now, since = GetTime(), looseSince[mob]
    if not since then
        looseSince[mob] = now
        C_Timer.After(LOOSE_DELAY + 0.05, LooseCheck)
        return false
    end
    return now - since >= LOOSE_DELAY
end

-- ---------------------------------------------------------------------------
-- Interface
-- ---------------------------------------------------------------------------
-- La nameplate disparaît : ce jeton désignera un autre monstre
function Threat:Release(mob)
    if chaser.unit == mob then chaser.unit = nil end
    looseSince[mob] = nil
end

function Threat:InRaid()
    if stale then Rebuild() end
    return inRaid
end

-- Le client fournit-il la menace ?
function Threat:HasAPI() return UnitThreatSituation ~= nil or UnitDetailedThreatSituation ~= nil end

-- Donjon, raid ou scénario (pas les champs de bataille ni les arènes). nil si le jeu ne répond pas.
function Threat:InInstance()
    if not IsInInstance then return nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or A.IsSecret(inside) or A.IsSecret(kind) then return nil end
    return inside and (kind == "party" or kind == "raid" or kind == "scenario") or false
end

-- L'état de menace de ce monstre est-il refusé ou secret ?
function Threat:IsMute(unit)
    local known = State("player", unit)
    return not known
end

-- Mode choisi à la main par le joueur : aucune détection.
function Threat:IsTank() return A:Role() == "tank" end

-- Nombre d'autres tanks reconnus, et si tous les rôles ont pu être lus (diagnostic)
function Threat:TankCount()
    if stale then Rebuild() end
    return nTanks, rolesSure
end

-- Réglage qui cache TOUT en ce moment : "group", "place", ou nil. (Lieu illisible : on montre.)
function Threat:HiddenEverywhere()
    local s = A.cfg.aggro
    if s.when == "group" and not IsInGroup() then return "group" end
    if s.where == "instance" and self:InInstance() == false then return "place" end
    return nil
end

-- Réglage qui cache cette unité : les précédents, "target", ou nil.
function Threat:Hidden(unit, onTarget)
    local why = self:HiddenEverywhere()
    if why then return why end
    local s = A.cfg.aggro
    if s.targetOnly and not onTarget then return "target" end
    return nil
end

-- Ce que l'addon ne peut pas montrer dans ce groupe, une phrase chacune (/pp status)
function Threat:Notes(add)
    local s = A.cfg.aggro
    if not IsInGroup() then return end
    if stale then Rebuild() end
    if self:IsTank() then
        if inRaid and nTanks == 0 and rolesSure then
            add(L["Aucun autre tank reconnu dans le raid : ses monstres s'affichent comme perdus. Donne-lui le rôle de tank ou de tank principal."])
        end
    elseif s.loose then
        if not rolesSure then
            add(L["Des rôles sont illisibles : « pas sur le tank » est coupé pour ne pas se tromper."])
        elseif nTanks == 0 then
            add(L["Aucun tank déclaré dans le groupe : « pas sur le tank » ne peut pas s'afficher."])
        elseif inRaid then
            add(L["En raid, « pas sur le tank » n'est vérifié que sur ta cible."])
        end
    end
end

local function Reset(r)
    r.level, r.state = nil, nil
    r.hasValue, r.value, r.valueSecret, r.valueKind = false, nil, false, "mine"
    r.tank, r.test = false, false
    r.overlay, r.onTarget = false, false
end

-- Remplit `r` (une seule table, partagée) : level = "good" | "warn" | "bad" | "other" | "loose" | nil
function Threat:Read(unit, onTarget, r)
    Reset(r)
    local tank = self:IsTank()
    r.tank = tank
    if A.IsSecret(unit) or type(unit) ~= "string" then return r end
    if self:Hidden(unit, onTarget) then
        looseSince[unit] = nil
        return r
    end
    if stale then Rebuild() end
    local s = A.cfg.aggro
    local token = onTarget and "target" or unit
    r.onTarget = onTarget

    local known, state = State("player", unit)
    local status, scaled = Detailed("player", unit, token)
    if not known and not A.IsSecret(status) and type(status) == "number" then
        known, state = true, status
    end

    -- Je ne suis pas sur la liste de ce monstre : jamais de pourcentage
    if known and state == nil then
        if tank then
            if nOthers > 0 and InCombat(unit) then
                if TankHolds(unit) then
                    r.level = "other"
                elseif not inRaid and OtherHolds(unit) then
                    r.level = "bad"               -- monstre échappé
                end
            end
        elseif s.loose and LooseForLong(unit, onTarget) then
            r.level = "loose"
        end
        return r
    end

    r.state = state                               -- nil si l'état est inconnu

    -- Mon pourcentage : lisible (mine) ou secret
    local mine
    if A.IsSecret(scaled) then
        r.hasValue, r.value, r.valueSecret = true, scaled, true
    elseif type(scaled) == "number" then
        mine = scaled
        r.hasValue, r.value = true, scaled
    end

    if not known then
        -- état refusé : le pourcentage décide s'il est lisible (100 = j'ai l'aggro)
        if mine then
            if tank then
                r.level = mine >= 100 and "good" or TankHolds(unit) and "other" or "bad"
            else
                r.level = mine >= 100 and "bad" or mine >= s.warnAt and "warn" or "good"
            end
        elseif r.hasValue then
            -- tout est secret : vert seulement si la barre d'alerte est là pour prévenir, sinon prudence
            local bar = A.cfg.elements.aggro.on or A.cfg.aggro.edge
            r.level = (tank or not bar) and "warn" or "good"
        end
    elseif tank then
        if state >= 2 then
            local second = s.second and Chaser(unit, token) or nil
            if second then
                r.hasValue, r.value, r.valueSecret, r.valueKind = true, second, false, "second"
            end
            local close
            if second then
                close = second >= s.warnAt        -- chiffre exact : c'est le seuil du joueur qui décide
            elseif nOthers > 0 then               -- pas de chiffre : le signal du jeu (seul : personne à craindre)
                local lead = Lead("player", unit)
                close = lead ~= nil and lead >= 1
            end
            r.level = (state == 2 or close) and "warn" or "good"
        else
            r.level = TankHolds(unit) and "other" or "bad"
        end
    elseif state >= 2 then
        r.level = "bad"
    elseif state == 1 or (mine and mine >= s.warnAt) then
        r.level = "warn"
    else
        r.level = "good"
    end

    if not tank and s.loose and (r.level == nil or r.level == "good") then
        if LooseForLong(unit, onTarget) then r.level = "loose" end
    else
        looseSince[unit] = nil
    end
    -- Pourcentage secret et rien d'urgent : l'indicateur superpose une barre que le JEU remplit au seuil
    r.overlay = not tank and r.valueSecret and (r.level == "good" or r.level == "loose")
    return r
end

-- ---------------------------------------------------------------------------
-- Valeurs factices (mode test et aperçu) : aucune API de menace
-- ---------------------------------------------------------------------------
local FAKE_DPS = {
    { level = "good",  state = 0, value = 35 },
    { level = "warn",  state = 0, value = 85 },
    { level = "bad",   state = 3, value = 100 },
    { level = "warn",  state = 1 },
    { level = "loose", state = 0, value = 20 },
}
local FAKE_TANK = {
    { level = "good",  state = 3, value = 40, kind = "second" },
    { level = "warn",  state = 3, value = 90, kind = "second" },
    { level = "warn",  state = 2, value = 100 },
    { level = "bad",   state = 0, value = 60 },
    { level = "other", state = 0, value = 30 },
}

function Threat:Fake(i, r)
    Reset(r)
    local tank = self:IsTank()
    local list = tank and FAKE_TANK or FAKE_DPS
    local c = list[(i - 1) % #list + 1]
    r.tank, r.test = tank, true
    r.level, r.state = c.level, c.state
    if r.level == "loose" and not A.cfg.aggro.loose then r.level = "good" end
    if c.value then
        r.hasValue, r.value = true, c.value
        r.valueKind = c.kind or "mine"
    end
    -- « Poursuivant le plus proche » coupé : un tank lit son propre 100 %, l'avertissement reste (signal du jeu)
    if c.kind == "second" and not A.cfg.aggro.second then
        r.value, r.valueKind = 100, "mine"
    end
    return r
end

-- ---------------------------------------------------------------------------
-- Événements
-- ---------------------------------------------------------------------------
local function OnEvent(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if rolesSure then return end              -- sinon : des rôles étaient secrets, on réessaie
        stale, keepRoles = true, false
    elseif event == "UNIT_PET" or event == "PLAYER_REGEN_DISABLED" then
        if not stale then stale, keepRoles = true, true end   -- déjà à refaire en entier : ne pas l'alléger
    else
        stale, keepRoles = true, false
    end
    if A.ready then ns.Engine:MarkThreat() end
end

function Threat:Init()
    if self.frame then return end
    local f = CreateFrame("Frame")
    self.frame = f
    f:SetScript("OnEvent", OnEvent)
    -- un événement inconnu du client lève une erreur : chacun est essayé séparément
    pcall(f.RegisterEvent, f, "GROUP_ROSTER_UPDATE")
    pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
    pcall(f.RegisterEvent, f, "PLAYER_ROLES_ASSIGNED")
    pcall(f.RegisterEvent, f, "ROLE_CHANGED_INFORM")
    pcall(f.RegisterEvent, f, "UNIT_PET")
    pcall(f.RegisterEvent, f, "PLAYER_REGEN_DISABLED")   -- un familier a pu arriver sans prévenir
    pcall(f.RegisterEvent, f, "PLAYER_REGEN_ENABLED")
    stale = true
end
