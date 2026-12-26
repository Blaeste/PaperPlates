-- Paper Plates : la plaque du jeu (cacher, rendre) et les autres addons de plaques.
-- On ne remplace aucune fonction du jeu et on n'écrit aucune clé dans ses tables : seulement des appels de cadre.
local _, ns = ...
local A, L = ns.A, ns.L

local B = {}
ns.Blizzard = B

local pcall = pcall

-- ---------------------------------------------------------------- plaque du jeu

-- plaque -> cadre transparent, enfant de la même plaque : la plaque du jeu garde son échelle et sa place, donc la zone
-- cliquable (accrochée à sa barre de vie) ne bouge pas. Transparent et non caché : cacher lancerait les scripts OnHide
-- et OnShow de Blizzard dans notre exécution (contamination). Et le jeu remet parfois la transparence de son cadre à 1
-- (CompactUnitFrame_UpdateCenterStatusIcon) : sous un parent transparent, cela ne montre rien.
local hiders = setmetatable({}, { __mode = "k" })
local owed = {}                                   -- plaque -> cadre du jeu à rendre après le combat
local refused = {}                                -- [plaque] = zone cliquable refusée en combat

-- Écoute la fin du combat seulement s'il reste quelque chose à faire, même après /pp off
local after = CreateFrame("Frame")
after:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    B:Settle()
end)
local function AfterCombat() pcall(after.RegisterEvent, after, "PLAYER_REGEN_ENABLED") end

-- "parent" (défaut) ou "alpha" (secours : /pp hide alpha, si changer le parent posait problème en jeu ; le jeu peut
-- alors remontrer sa plaque par moments)
function B:Method() return A.db.hide == "alpha" and "alpha" or "parent" end

-- Cachée, la plaque du jeu n'a plus besoin de ces événements d'unité, les plus fréquents. Le jeu les réinscrit tous
-- quand il donne le cadre à un autre mob ; on ne touche pas aux autres, inscrits une seule fois à la création.
local QUIET = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_AURA", "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_THREAT_LIST_UPDATE", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
local QUIET_CAST = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }

local function CastBarOf(uf) return uf.CastBarsContainer and uf.CastBarsContainer.castBar end

-- unit absent : couper ; sinon : remettre pour cette unité (mob devenu allié sans que sa plaque disparaisse)
local function Listen(frame, list, unit)
    if not frame then return end
    for i = 1, #list do
        if unit then pcall(frame.RegisterUnitEvent, frame, list[i], unit)
        else pcall(frame.UnregisterEvent, frame, list[i]) end
    end
end

-- La lueur de sélection du jeu ignore la transparence de ses parents (0,25 dans son XML) : à part
local function Glow(uf, alpha)
    local tex = uf.selectionHighlight
    if tex then tex:SetAlpha(alpha) end
end

local function UnitFrameOf(plate)
    local uf = plate.UnitFrame
    if not uf or uf:IsForbidden() then return nil end
    return uf
end

-- Barre de vie du jeu : nous nous centrons dessus. nil si elle manque.
function B:Bar(plate)
    local uf = UnitFrameOf(plate)
    local box = uf and uf.HealthBarsContainer
    local bar = box and box.healthBar or uf and uf.healthBar
    if bar and not bar:IsForbidden() then return bar end
end

-- Renvoie le cadre du jeu, ou nil s'il n'est pas encore là. À rappeler sans risque.
function B:Hide(plate)
    local uf = UnitFrameOf(plate)
    if not uf then return nil end
    if self:Method() == "alpha" then
        uf:SetAlpha(0)
    else
        local hider = hiders[plate]
        if not hider then
            hider = CreateFrame("Frame", nil, plate)
            hider:SetAllPoints()
            hider:EnableMouse(false)
            hider:SetAlpha(0)
            hiders[plate] = hider
        end
        if uf:GetParent() ~= hider then
            if InCombatLockdown() and uf:IsProtected() then
                uf:SetAlpha(0)                        -- jamais d'action interdite en combat
            else
                uf:SetParent(hider)
            end
        end
    end
    Glow(uf, 0)
    Listen(uf, QUIET)
    Listen(CastBarOf(uf), QUIET_CAST)
    return uf
end

-- Rend `uf` au jeu. Si le jeu l'a déjà rangé dans sa réserve (mob parti), il lui redonnera lui-même un parent :
-- seule la transparence est remise, car la réserve sert aussi aux alliés.
function B:Show(plate, uf, unit)
    if not uf then return end
    uf:SetAlpha(1)
    Glow(uf, 0.25)
    if plate.UnitFrame ~= uf then return end
    Listen(uf, QUIET, unit)
    Listen(CastBarOf(uf), QUIET_CAST, unit)
    local hider = hiders[plate]
    if not hider or uf:GetParent() ~= hider then return end
    if InCombatLockdown() and uf:IsProtected() then
        owed[plate] = uf                              -- interdit maintenant : rendu à la fin du combat
        AfterCombat()
    else
        uf:SetParent(plate)
    end
end

-- Zone cliquable et empilement, plaque par plaque : aucun réglage du jeu n'est touché. En combat, le jeu n'accepte la zone
-- cliquable qu'au moment où le mob apparaît : un refus est noté, et réglé à la fin du combat.
function B:Stack(plate, stack) pcall(plate.SetStackingBoundsFrame, plate, stack) end

-- region : ce qui se clique ; stack : la place à garder libre (absent : ne pas y toucher).
function B:Area(plate, region, stack)
    local ok, free = pcall(plate.CanChangeHitTestPoints, plate)
    if ok and not A.IsSecret(free) and free then
        pcall(plate.SetAllHitTestPoints, plate, region)
        refused[plate] = nil
    elseif ok then
        refused[plate] = region
        AfterCombat()
    end
    if stack then self:Stack(plate, stack) end
end

function B:ReturnArea(plate)
    self:Area(plate, self:Bar(plate) or plate, plate)
end

-- Le jeu vient de donner cette plaque à un allié et a posé sa propre zone : ne plus y toucher
function B:ForgetArea(plate) refused[plate] = nil end

-- Fin du combat : rendre ou poser ce qui n'a pas pu l'être. IsOurs(plaque), donné par Engine : un ennemi l'occupe.
function B:Settle()
    local isOurs = self.IsOurs
    for plate, uf in pairs(owed) do
        owed[plate] = nil
        if plate.UnitFrame == uf and uf:GetParent() == hiders[plate] and not isOurs(plate) then uf:SetParent(plate) end
    end
    local list = refused
    refused = {}
    for plate, region in pairs(list) do
        if isOurs(plate) then self:Area(plate, region) else self:ReturnArea(plate) end
    end
end

-- ---------------------------------------------------------------- empilement du jeu

-- Réglage du jeu « empiler les plaques » : un bit par camp. Sans lui, le jeu n'écarte rien, quelle que soit notre zone.
local STACKING = "nameplateStackingTypes"
local ENEMY = Enum and Enum.NamePlateStackType and Enum.NamePlateStackType.Enemy or 1

-- vrai, faux, ou nil si le jeu ne le dit pas
function B:Stacking()
    local on = A.Ask(C_CVar and C_CVar.GetCVarBitfield, STACKING, ENEMY)
    if type(on) ~= "boolean" then return nil end
    return on
end

-- Seulement sur un clic du joueur : c'est un réglage du jeu, il reste sans l'addon. Celui des alliés ne change pas.
function B:EnableStacking()
    if InCombatLockdown() then return false, L["Pas en combat : réessaie juste après."] end
    if C_CVar and C_CVar.SetCVarBitfield then pcall(C_CVar.SetCVarBitfield, STACKING, ENEMY, true) end
    if self:Stacking() then return true end
    return false, L["Le jeu a refusé. Règle-le dans ses options, page des plaques."]
end

-- ---------------------------------------------------------------- portée du jeu

-- Jusqu'où le jeu crée des plaques, en mètres. Comme l'empilement : son réglage, écrit seulement quand le joueur le change.
local DISTANCE = "nameplateMaxDistance"

-- un nombre, ou nil si le jeu ne le dit pas
function B:Distance() return tonumber((A.Ask(C_CVar and C_CVar.GetCVar, DISTANCE))) end

-- Le jeu peut refuser ou garder moins : relire Distance() après
function B:SetDistance(meters)
    if not InCombatLockdown() and C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, DISTANCE, tostring(meters)) end
end

-- ---------------------------------------------------------------- autres addons de plaques

local RIVALS = {
    { "Plater", "Plater" }, { "Platynator", "Platynator" }, { "TidyPlates_ThreatPlates", "Threat Plates" },
    { "Kui_Nameplates", "KuiNameplates" }, { "NeatPlates", "NeatPlates" }, { "TidyPlates", "Tidy Plates" },
    { "TidyPlatesContinued", "Tidy Plates" },
}

local function Loaded(name)
    local fn = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return A.Ask(fn, name) and true or false
end

local conflict                                    -- nil = pas encore cherché, false = aucun

function B:Conflict()
    if conflict ~= nil then return conflict or nil end
    conflict = false
    for _, r in ipairs(RIVALS) do
        if Loaded(r[1]) then conflict = r[2] return conflict end
    end
    if Loaded("ElvUI") and type(ElvUI) == "table" then
        local ok, on = pcall(function() return ElvUI[1].private.nameplates.enable end)
        if ok and on then conflict = "ElvUI" return conflict end
    end
    -- MF Nameplates : nom de dossier non publié, reconnu à sa forme
    local count = C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    for i = 1, A.Ask(count) or 0 do
        local name = A.Ask(info, i)
        if type(name) == "string" and name:lower():find("^mf[%s_%-]*name[%s_%-]*plates$") and Loaded(name) then
            conflict = "MF Nameplates"
            return conflict
        end
    end
    return nil
end

-- Dit le conflit une seule fois ; redit s'il disparaît puis revient
function B:Tell()
    local name = self:Conflict()
    if name and A.db.told ~= name then
        A.Print(L["%s gère déjà les plaques : Paper Plates reste en veille. Désactive %s puis /reload pour utiliser Paper Plates."]
            :format(name, name))
    end
    A.db.told = name
end

-- ---------------------------------------------------------------- Not My Aggro

-- Un seul montre l'aggro : Not My Aggro s'il est chargé et activé, sinon nous. On lit son réglage, on n'y écrit rien.
function B:AggroOwner()
    if Loaded("NotMyAggro") then
        local db = NotMyAggroDB
        local s = type(db) == "table" and db.settings
        if type(s) ~= "table" or s.enabled ~= false then return "notmyaggro" end
    end
    return "paperplates"
end
