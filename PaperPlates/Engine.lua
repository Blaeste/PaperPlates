-- Paper Plates : le moteur. Quelle plaque suit quel mob, et quand redessiner.
-- Pas de boucle par plaque : le jeu envoie à chaque plaque SES événements ; l'aggro et les débuffs passent par une file.
local _, ns = ...
local A, L = ns.A, ns.L
local Plate, E = ns.Plate, ns.Elements

local Engine = {}
ns.Engine = Engine

local STEP = 0.1             -- au plus un passage de la file toutes les 0,1 s
local STEP_RAID = 0.2        -- aggro en raid : 40 joueurs la font bouger sans arrêt
local SWEEP = 0.5            -- en combat : revoir toute l'aggro (filet de sécurité)
local QUEST_DELAY = 0.5      -- le journal de quêtes prévient par rafales

local Ask, IsSecret = A.Ask, A.IsSecret
local pairs, next, type, pcall, wipe = pairs, next, type, pcall, wipe
local GetTime = GetTime

local visible = {}                                -- jeton -> plaque (toutes sauf interdites)
local active = {}                                 -- jeton -> w (ennemis dessinés)
local pool = setmetatable({}, { __mode = "k" })   -- plaque -> w
local target                                      -- w de la cible, si elle a une plaque
local hasTarget = false
local focused, hovered                            -- plaques marquées en ce moment (focus, souris)
local dirtyAuras, dirtyThreat = {}, {}            -- w -> true
local allThreat = false
local reading = {}                                -- l'unique lecture d'aggro, partagée
local gen = 1                                     -- augmente à chaque changement de réglage
local inited, running, inCombat, threatOn, threatShown = false, false, false, false, false
local FightColors                                 -- plus bas : dépend de l'aggro et des plaques
local latePending, questPending = false, false
local lastFlush, lastThreat = 0, 0

local driver = CreateFrame("Frame")               -- caché = aucun travail par image
driver:Hide()
local events = CreateFrame("Frame")

-- ---------------------------------------------------------------- aggro

local function MarkThreat(w)
    if not threatOn or w.isPlayer then return end
    dirtyThreat[w] = true
    driver:Show()
end

function Engine:MarkThreat()
    if not running or not threatOn then return end
    allThreat = true
    driver:Show()
end

-- Se bat-il ? Une réponse cachée ne change rien : la taille reste celle d'avant
local function Refight(w)
    local on = Ask(UnitAffectingCombat, w.unit)
    if on ~= nil then Plate:Fight(w, on and true or false) end
end

local function DrawThreat(w)
    if w.isPlayer or not w.unit then return end
    ns.Threat:Read(w.unit, w.isTarget, reading)
    if reading.level then
        threatShown = true
        if w.fight == false then Refight(w) end   -- le jeu a oublié de dire qu'il se bat
    end
    Plate:DrawAggro(w, reading)
end

local function ClearThreat()
    threatShown = false
    reading.level, reading.tank = nil, false
    for _, w in pairs(active) do
        if w.aggroLevel then Plate:DrawAggro(w, reading) end
    end
end

local function FlushThreat()
    if ns.Threat:HiddenEverywhere() then          -- seul, ou hors du lieu choisi : rien à lire
        allThreat = false
        wipe(dirtyThreat)
        if threatShown then ClearThreat() end
        return
    end
    if allThreat then
        allThreat = false
        wipe(dirtyThreat)
        for _, w in pairs(active) do DrawThreat(w) end
        return
    end
    for w in pairs(dirtyThreat) do
        dirtyThreat[w] = nil
        DrawThreat(w)
    end
end

driver:SetScript("OnUpdate", function(self)
    local now = GetTime()
    if now - lastFlush < STEP then return end
    lastFlush = now
    for w in pairs(dirtyAuras) do
        dirtyAuras[w] = nil
        if w.unit and w.on.auras then E.auras.Update(w, w.unit) end
    end
    if allThreat or next(dirtyThreat) then
        if now - lastThreat < (ns.Threat:InRaid() and STEP_RAID or STEP) then return end
        lastThreat = now
        FlushThreat()
    end
    if not allThreat and not next(dirtyThreat) and not next(dirtyAuras) then self:Hide() end
end)

local sweeping = false
local function Sweep()
    sweeping = false
    if not inCombat or not running or not A.cfg.aggro.on then return end
    sweeping = true
    C_Timer.After(SWEEP, Sweep)
    Engine:CheckAggroOwner()                      -- /nma on ou off en plein combat
    if threatOn and next(active) and not ns.Threat:HiddenEverywhere() then Engine:MarkThreat() end
end
local function StartSweep()
    if not sweeping then Sweep() end
end

-- ---------------------------------------------------------------- événements d'une plaque

-- Se bat-il ? nil si le jeu le cache
local function Fighting(unit)
    local on = Ask(UnitAffectingCombat, unit)
    if on == nil then return nil end
    return on and true or false
end
-- Petit mob ou familier : plaque un peu plus petite, si le style le veut
local function Kind(w)
    if not A.cfg.look.small then return nil end
    if w.id.rank == "minus" then return "minor" end
    return not w.isPlayer and Ask(UnitPlayerControlled, w.unit) and "pet" or nil
end
local function Quested(unit)
    if not A.cfg.look.questColor then return nil end
    local _, _, inside = ns.Mobs:Context()
    return not inside and Ask(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, unit) or nil
end

local function Identify(w)
    ns.Mobs:Identify(w.unit, w.id, w.boss)
    Plate:Recolor(w)
end

-- Écouté par chaque plaque pour SON unité seulement ; `self` est w. by : qui a coupé un sort (peut être secret : passé tel quel)
local function OnUnitEvent(w, event, _, _, _, by)
    local unit = w.unit
    if not unit then return end
    if event == "UNIT_AURA" then
        dirtyAuras[w] = true
        driver:Show()
        return
    elseif event == "UNIT_THREAT_LIST_UPDATE" then
        MarkThreat(w)
        return
    end
    local el = Plate.BY_EVENT[event]
    if el and w.on[el.key] then 
        if el.told then el.Update(w, unit, event, by) else el.Update(w, unit) end
    end
    if event == "UNIT_FLAGS" or event == "UNIT_FACTION" then
        Engine:Evaluate(unit)
    elseif event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" or event == "UNIT_NAME_UPDATE"
        or event == "UNIT_DISPLAYPOWER" then
        Identify(w)
    end
end

-- Un événement que ce client ne connaît pas lève une erreur : chacun est essayé séparément
local function Listen(w, event) pcall(w.RegisterUnitEvent, w, event, w.unit) end

local function ListenAll(w)
    w:UnregisterAllEvents()
    for event, el in pairs(Plate.BY_EVENT) do
        if w.on[el.key] then Listen(w, event) end
    end
    Listen(w, "UNIT_FLAGS")
    Listen(w, "UNIT_FACTION")
    Listen(w, "UNIT_LEVEL")
    Listen(w, "UNIT_CLASSIFICATION_CHANGED")
    Listen(w, "UNIT_NAME_UPDATE")
    Listen(w, "UNIT_DISPLAYPOWER")               -- le groupe dépend de la mana, même si la barre est cachée
    if w.on.auras then Listen(w, "UNIT_AURA") end
    if threatOn and not w.isPlayer then Listen(w, "UNIT_THREAT_LIST_UPDATE") end
end

-- ---------------------------------------------------------------- suivi

-- Ennemi à dessiner ? Réponse secrète : on laisse la plaque du jeu, qui sait toujours quoi montrer.
local function IsEnemy(unit)
    if not Ask(UnitCanAttack, "player", unit) then return false end
    if Ask(UnitNameplateShowsWidgetsOnly, unit) then return false end
    return true
end

local function Anchor(w, plate)
    local bar = ns.Blizzard:Bar(plate) or plate
    w:ClearAllPoints()
    w:SetPoint("CENTER", bar, "CENTER", 0, w.cfg.offsetY / w:GetScale())
    w.anchor = bar
end

-- Un style compact montre moins de débuffs hors cible : les relire quand la cible change
local function Resized(w)
    ns.Blizzard:Stack(w.plate, w.stack)           -- la place a changé de taille : le redire au jeu, au cas où il l'aurait notée
    if (w.cfg.compact or w.cfg.look.oneRow) and w.on.auras then E.auras.Update(w, w.unit) end
end

local function SetTarget(w)
    if target == w then return end
    local old = target
    target = w
    if old and old.unit then
        if old.on.combo then E.combo.Clear(old) end
        Plate:Highlight(old, false, hasTarget)
        Anchor(old, old.plate)
        Resized(old)
        MarkThreat(old)
    end
    if w then
        Plate:Highlight(w, true, hasTarget)
        Anchor(w, w.plate)
        if w.on.combo then E.combo.Update(w) end
        Resized(w)
        MarkThreat(w)
    end
end

local function PlateOf(unit)
    local plate = Ask(C_NamePlate.GetNamePlateForUnit, unit)
    local w = plate and pool[plate]
    return w and w.unit and w or nil
end

local function TargetChanged()
    local had = hasTarget
    hasTarget = Ask(UnitExists, "target") and true or false
    SetTarget(PlateOf("target"))
    if had ~= hasTarget then
        for _, w in pairs(active) do
            if w ~= target then Plate:Highlight(w, false, hasTarget) end
        end
    end
end

local function Detach(unit)
    local w = active[unit]
    if not w then return end
    active[unit] = nil
    dirtyAuras[w], dirtyThreat[w] = nil, nil
    w:UnregisterAllEvents()
    Plate:Clear(w)
    w:Hide()
    w:ClearAllPoints()
    if target == w then target = nil end
    if focused == w then focused = nil end
    w.isTarget = false
    ns.Threat:Release(unit)
    ns.Blizzard:ReturnArea(w.plate)
    ns.Blizzard:Show(w.plate, w.uf, unit)
    w.boss = nil
    w.unit, w.plate, w.anchor, w.uf, w.late = nil, nil, nil, nil, nil
end

-- Le jeu donne une unité boss1 à boss5 aux boss engagés : le seul signal sûr pour ceux qu'il classe en simples élites
local BOSSES = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local bossUp = false
local function MarkBosses()
    bossUp = false
    for i = 1, #BOSSES do
        if Ask(UnitExists, BOSSES[i]) then
            bossUp = true
            local plate = Ask(C_NamePlate.GetNamePlateForUnit, BOSSES[i])
            local w = plate and pool[plate]
            if w and w.unit and not w.boss then
                w.boss = true
                Identify(w)
            end
        end
    end
end

-- ---------------------------------------------------------------- portée, focus, survol

local RANGE = 0.5                                 -- le jeu ne prévient pas quand un mob passe hors de portée
local FAR_MIN = 20                                -- sous cette portée, un sort ne dit rien d'utile (corps à corps)
local ranger                                      -- mon sort offensif de plus longue portée ; nil = à chercher, faux = aucun
local ranging = false

local function LongSpell()
    local book, spell = C_SpellBook, C_Spell
    if not (book and book.GetNumSpellBookSkillLines and spell and spell.GetSpellInfo and spell.IsSpellHarmful) then return false end
    local best, most = false, FAR_MIN - 1
    local known = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1      -- pas un sort encore à apprendre
    for line = 1, Ask(book.GetNumSpellBookSkillLines) or 0 do
        local info = Ask(book.GetSpellBookSkillLineInfo, line)
        for i = 1, info and info.numSpellBookItems or 0 do
            local item = Ask(book.GetSpellBookItemInfo, info.itemIndexOffset + i, 0)
            local id = item and item.itemType == known and not item.isPassive and not item.isOffSpec and item.spellID
            if id and Ask(spell.IsSpellHarmful, id) then
                local s = Ask(spell.GetSpellInfo, id)
                if s and not IsSecret(s.maxRange) and s.maxRange > most then best, most = id, s.maxRange end
            end
        end
    end
    return best
end

local function CheckRange(w)
    if not ranger or A.cfg.look.farAlpha >= 1 then return end
    local far = Ask(C_Spell.IsSpellInRange, ranger, w.unit) == false or nil
    if far == w.far then return end
    w.far = far
    Plate:Fade(w)
end
local function RangeTick()
    ranging = false
    if not running or not ranger or A.cfg.look.farAlpha >= 1 or not next(active) then return end
    ranging = true
    C_Timer.After(RANGE, RangeTick)
    for _, w in pairs(active) do CheckRange(w) end
end
local function StartRange()
    if A.cfg.look.farAlpha >= 1 then return end
    if ranger == nil then ranger = LongSpell() end
    if ranger and not ranging then
        ranging = true
        C_Timer.After(RANGE, RangeTick)
    end
end

local function FocusChanged()
    local w = A.cfg.look.focus and PlateOf("focus") or nil
    if focused and focused ~= w then ns.Marks:Focus(focused, false) end
    focused = w
    if w then ns.Marks:Focus(w, true) end
end
local function FocusOn(w)
    if A.cfg.look.focus and PlateOf("focus") == w then FocusChanged() end
end

-- Le jeu annonce l'arrivée de la souris, pas son départ : on vérifie seulement tant qu'une plaque est éclairée
local HOVER = 0.1
local hovering = false
local function HoverTick()
    hovering = false
    if not hovered then return end
    if hovered.unit and PlateOf("mouseover") == hovered then
        hovering = true
        C_Timer.After(HOVER, HoverTick)
    else
        ns.Marks:Hover(hovered, false)
        hovered = nil
    end
end
local function HoverChanged()
    local w = A.cfg.look.hover > 0 and PlateOf("mouseover") or nil
    if hovered and hovered ~= w then ns.Marks:Hover(hovered, false) end
    hovered = w
    if not w then return end
    ns.Marks:Hover(w, true)
    if not hovering then
        hovering = true
        C_Timer.After(HOVER, HoverTick)
    end
end

local function Attach(unit, plate)
    local w = pool[plate]
    if not w then
        w = Plate:New(plate)
        w:SetScript("OnEvent", OnUnitEvent)
        pool[plate] = w
    elseif w.unit then
        Detach(w.unit)                            -- REMOVED jamais reçu pour l'ancien mob
    end
    w.unit, w.plate = unit, plate
    w.isPlayer = Ask(UnitIsPlayer, unit) and true or false
    active[unit] = w
    ns.Mobs:Identify(unit, w.id)
    w.fight, w.kind, w.questing, w.far = Fighting(unit), Kind(w), Quested(unit), nil
    if w.gen ~= gen or w.cfg ~= Plate:Sized(A.cfg, gen, w.fight, w.kind) then Plate:Style(w, A.cfg, gen) end
    w.uf = ns.Blizzard:Hide(plate)
    ns.Mobs:Learn(unit, w.id)
    ListenAll(w)
    Plate:Highlight(w, false, hasTarget)
    Anchor(w, plate)
    Plate:Refresh(w)
    w:Show()
    ns.Blizzard:Area(plate, w.hit, w.stack)
    if bossUp then MarkBosses() end
    if PlateOf("target") == w then SetTarget(w) end
    MarkThreat(w)
    FocusOn(w)
    CheckRange(w)
    StartRange()
    w.late = true
    Engine:Late()
end

-- Le jeton désigne-t-il toujours cette plaque ? Puis : ennemi ou non (charme, duel, changement de camp...)
function Engine:Evaluate(unit)
    local plate = Ask(C_NamePlate.GetNamePlateForUnit, unit)
    if plate ~= visible[unit] then self:Add(unit) return end
    if not plate then return end
    if IsEnemy(unit) then
        local w = active[unit]
        if w then
            Refight(w)
            Plate:Recolor(w)                      -- « déjà réclamé » passe par UNIT_FLAGS
            MarkThreat(w)
        else
            Attach(unit, plate)
        end
    else
        Detach(unit)
    end
end

function Engine:Remove(unit)
    Detach(unit)
    visible[unit] = nil
end

function Engine:Add(unit)
    self:Remove(unit)
    local plate = Ask(C_NamePlate.GetNamePlateForUnit, unit)
    if not plate or plate:IsForbidden() then return end
    local w = pool[plate]
    if w and w.unit then self:Remove(w.unit) end    -- REMOVED jamais reçu pour l'ancien mob
    visible[unit] = plate
    if IsEnemy(unit) then Attach(unit, plate) else ns.Blizzard:ForgetArea(plate) end
end

-- Une image plus tard, le jeu a fini de préparer ses plaques : vérifier qu'elles sont cachées et bien centrées
local function LateCheck()
    latePending = false
    if not running then return end
    for _, w in pairs(active) do
        if w.late then
            w.late = nil
            w.uf = ns.Blizzard:Hide(w.plate) or w.uf
            ns.Blizzard:Area(w.plate, w.hit, w.stack)      -- le jeu a pu poser la sienne après nous
            if (ns.Blizzard:Bar(w.plate) or w.plate) ~= w.anchor then Anchor(w, w.plate) end
        end
    end
end
function Engine:Late()
    if latePending then return end
    latePending = true
    C_Timer.After(0, LateCheck)
end

local function IsPlateToken(unit)
    return type(unit) == "string" and not IsSecret(unit) and unit:find("^nameplate%d") ~= nil
end

local function Scan()
    for unit, plate in pairs(visible) do
        if Ask(C_NamePlate.GetNamePlateForUnit, unit) ~= plate then Engine:Remove(unit) end
    end
    local plates = Ask(C_NamePlate.GetNamePlates)
    if type(plates) ~= "table" then return end
    for i = 1, #plates do
        local plate = plates[i]
        if not plate:IsForbidden() then
            local unit = plate.unitToken or plate.namePlateUnitToken
            if IsPlateToken(unit) then
                if visible[unit] == plate then Engine:Evaluate(unit) else Engine:Add(unit) end
            end
        end
    end
end

-- ---------------------------------------------------------------- quêtes

local function UpdateQuests()
    questPending = false
    for unit, w in pairs(active) do
        if w.on.quest then E.quest.Update(w, unit) end
        local quest = Quested(unit)
        if quest ~= w.questing then
            w.questing = quest
            Plate:Recolor(w)
        end
    end
end
local function QuestsLater()
    if questPending or not running or not (A.cfg.elements.quest.on or A.cfg.look.questColor) then return end
    questPending = true
    C_Timer.After(QUEST_DELAY, UpdateQuests)
end

-- Mon combat commence ou finit : les couleurs qui en dépendent
function FightColors()
    local on = inCombat and threatOn and not ns.Threat:HiddenEverywhere()
    if on == Plate.fighting then return end
    Plate.fighting = on
    if not A.cfg.look.fightColors then return end
    for _, w in pairs(active) do Plate:Recolor(w) end
end

-- ---------------------------------------------------------------- événements généraux

local ON = {}

function ON.NAME_PLATE_UNIT_ADDED(unit) Engine:Add(unit) end
function ON.NAME_PLATE_UNIT_REMOVED(unit) Engine:Remove(unit) end
function ON.PLAYER_TARGET_CHANGED() TargetChanged() end
function ON.UNIT_THREAT_SITUATION_UPDATE() Engine:MarkThreat() end       -- l'unité est un membre du groupe

-- Une plaque ennemie écoute déjà son mob. Ici : un allié ou un neutre qui devient ennemi (duel, trahison, fin de charme)
local function SideChanged(unit)
    if unit == "player" then Scan() elseif visible[unit] and not active[unit] then Engine:Evaluate(unit) end
end
ON.UNIT_FACTION, ON.UNIT_FLAGS = SideChanged, function(unit)
    if unit ~= "player" then SideChanged(unit) end        -- mes propres états changent sans arrêt en combat
end

function ON.COMBO_TARGET_CHANGED()
    if target and target.on.combo then E.combo.Update(target) end
end

function ON.RAID_TARGET_UPDATE()
    for unit, w in pairs(active) do
        if w.on.raid then E.raid.Update(w, unit) end
    end
end

-- Le jeu refait alors toutes ses plaques, zone cliquable comprise : repasser derrière lui
local function GameRestyled()
    for _, w in pairs(active) do w.late = true end
    if next(active) then Engine:Late() end
end
function ON.DISPLAY_SIZE_CHANGED()
    for _, w in pairs(active) do E.health.Border(w) end       -- le bord fait un point de l'écran
    GameRestyled()
end
function ON.CVAR_UPDATE(name)
    if type(name) == "string" and name:lower():find("nameplate", 1, true) then GameRestyled() end
end

ON.QUEST_LOG_UPDATE = QuestsLater
ON.INSTANCE_ENCOUNTER_ENGAGE_UNIT = MarkBosses
function ON.ZONE_CHANGED_NEW_AREA() ns.Mobs:ZoneChanged() end

function ON.PLAYER_LEVEL_UP()
    for unit, w in pairs(active) do
        if w.on.level then E.level.Update(w, unit) end
    end
end

function ON.PLAYER_REGEN_DISABLED()
    inCombat = true
    Engine:CheckAggroOwner()
    FightColors()
    Engine:MarkThreat()
    StartSweep()
end

local function AfterCombat() Engine:MarkThreat() end
function ns.Blizzard.IsOurs(plate) return pool[plate] ~= nil and pool[plate].unit ~= nil end
function ON.PLAYER_REGEN_ENABLED()
    inCombat = false
    FightColors()
    for _, w in pairs(active) do Refight(w) end
    Engine:MarkThreat()
    C_Timer.After(0.5, AfterCombat)               -- les listes de menace se vident parfois un peu après
end

function ON.PLAYER_ENTERING_WORLD()
    inCombat = InCombatLockdown() and true or false
    ns.Mobs:ZoneChanged()
    Engine:CheckAggroOwner()
    Scan()
    TargetChanged()
    MarkBosses()
    for unit, w in pairs(active) do
        w.questing = Quested(unit)
        Identify(w)
    end
    FightColors()
    Engine:MarkThreat()
    if inCombat then StartSweep() end
end

local function OnEvent(_, event, unit)
    if IsSecret(unit) then return end             -- un jeton secret ne peut pas servir de clé
    ON[event](unit)
end

ON.PLAYER_FOCUS_CHANGED = FocusChanged
ON.UPDATE_MOUSEOVER_UNIT = HoverChanged
function ON.SPELLS_CHANGED()
    ranger = nil
    if ns.Marks:SpellsChanged() then Engine:RestyleAll() elseif next(active) then StartRange() end
end

-- mes points de combo : événement filtré sur moi, sur un cadre à part
local mine = CreateFrame("Frame")
mine:SetScript("OnEvent", ON.COMBO_TARGET_CHANGED)

-- ---------------------------------------------------------------- marche / arrêt

function Engine:CheckAggroOwner()
    local ours = ns.Blizzard:AggroOwner() == "paperplates"
    if Plate.lift ~= ours then
        Plate.lift = ours
        for _, w in pairs(active) do Plate:Highlight(w, w == target, hasTarget) end
    end
    local on = A.cfg.aggro.on and ns.Threat:HasAPI() and ours
    if on == threatOn then return end
    threatOn = on
    FightColors()
    if not on then
        allThreat = false
        wipe(dirtyThreat)
        ClearThreat()
    end
    for _, w in pairs(active) do ListenAll(w) end
    if on and inCombat then StartSweep() end
end

local function Start()
    running = true
    inCombat = InCombatLockdown() and true or false
    for event in pairs(ON) do pcall(events.RegisterEvent, events, event) end
    pcall(mine.RegisterUnitEvent, mine, "UNIT_POWER_UPDATE", "player")
    FightColors()
    Scan()
    TargetChanged()
    MarkBosses()
    if inCombat then StartSweep() end
end

local function Stop()
    running = false
    events:UnregisterAllEvents()
    mine:UnregisterAllEvents()
    for unit in pairs(visible) do Engine:Remove(unit) end
    wipe(dirtyAuras)
    wipe(dirtyThreat)
    allThreat, hasTarget, Plate.fighting = false, false, false
    driver:Hide()
end

local function ShouldRun() return not Engine.broken and A:Enabled() and not ns.Blizzard:Conflict() end

-- Un réglage a changé : tout rhabiller, une seule fois par plaque (celles en réserve le seront à leur retour)
function Engine:RestyleAll()
    if not inited then return end
    gen = gen + 1
    ns.Threat:Invalidate()
    self:CheckAggroOwner()
    if running and inCombat then StartSweep() end     -- « aggro » rallumée en combat
    if ShouldRun() ~= running then
        if running then Stop() else Start() end
        return
    end
    Plate.fighting = inCombat and threatOn and not ns.Threat:HiddenEverywhere()
    for unit, w in pairs(active) do
        local paint = w.paint
        w.sizedGen = nil                              -- vider les débuffs ne doit pas remesurer avec les anciens réglages
        Plate:Clear(w)
        w.paint, w.kind, w.questing, w.far = paint, Kind(w), Quested(unit), nil
        Plate:Style(w, A.cfg, gen)
        ListenAll(w)
        Plate:Highlight(w, w == target, hasTarget)
        Anchor(w, w.plate)
        Plate:Refresh(w)
        ns.Blizzard:Stack(w.plate, w.stack)           -- la place a pu changer avec le style
        CheckRange(w)
    end
    StartRange()
    FocusChanged()
    self:MarkThreat()
end

-- Une couleur de mob a changé
function Engine:RecolorAll()
    for _, w in pairs(active) do Plate:Recolor(w) end
end

-- Une couleur pour UN mob, tant que sa plaque reste à l'écran : chaque appui passe à la suivante, puis plus rien.
-- Renvoie vrai si une plaque a été trouvée.
local PAINT = { { 0.95, 0.30, 0.85 }, { 0.20, 0.90, 0.85 }, { 0.60, 0.95, 0.20 }, { 1, 1, 1 } }
function Engine:Paint()
    if not running then return false end
    for _, unit in ipairs(ns.Mobs.POINTED) do
        local plate = Ask(C_NamePlate.GetNamePlateForUnit, unit)
        local w = plate and pool[plate]
        if w and w.unit and not w.isPlayer then
            local next = 1
            for i = 1, #PAINT do
                if w.paint == PAINT[i] then next = i + 1 end
            end
            w.paint = PAINT[next]
            Plate:Recolor(w)
            return true
        end
    end
    return false
end

function Engine:ForEach(fn)
    for unit, w in pairs(active) do fn(unit, w) end
end

function Engine:Init()
    if inited then return end
    inited = true
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlates) then
        self.broken = true
        return
    end
    events:SetScript("OnEvent", OnEvent)
    ns.Blizzard:Tell()
    self:CheckAggroOwner()
    if ShouldRun() then Start() end
end

-- ---------------------------------------------------------------- état

-- code, phrase, bloqué (l'addon ne montre rien)
function Engine:Status()
    local rival = ns.Blizzard:Conflict()
    if self.broken then return "api", L["Ce client du jeu ne donne pas les plaques aux addons."], true end
    if rival then return "conflict", L["En veille : %s gère déjà les plaques. Désactive-le puis /reload."]:format(rival), true end
    if not A:Enabled() then return "off", L["Paper Plates est désactivé : tape /pp on."], true end
    local n = 0
    for _ in pairs(active) do n = n + 1 end
    return "ok", L["Actif : %d plaque(s) ennemie(s) à l'écran."]:format(n), false
end

function Engine:AggroStatus()
    if not A.cfg.aggro.on then return L["Aggro coupée dans les réglages."] end
    if ns.Blizzard:AggroOwner() == "notmyaggro" then
        return L["Not My Aggro est actif : c'est lui qui montre l'aggro. Pour confier l'aggro à Paper Plates : /nma off."]
    end
    if not ns.Threat:HasAPI() then return L["Ce client du jeu ne donne pas la menace aux addons."] end
    local why = ns.Threat:HiddenEverywhere()
    if why == "group" then return L["Aggro : visible en groupe seulement (réglage « Quand »)."] end
    if why == "place" then return L["Aggro : visible en instance seulement (réglage « Où »)."] end
    return A:Role() == "tank" and L["Aggro : mode tank."] or L["Aggro : mode DPS / soigneur."]
end
