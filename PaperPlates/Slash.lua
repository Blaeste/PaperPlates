-- Paper Plates : commandes /pp, raccourci clavier, accès public.
local ADDON, ns = ...
local A, L = ns.A, ns.L

-- PaperPlates_Options (même version) reçoit le noyau par ici ; les autres addons ont deux questions simples.
PaperPlates_API = {
    ns = ns,
    -- Paper Plates montre-t-il l'aggro en ce moment ?
    ShowsAggro = function() return A.ready and A.cfg.aggro.on and ns.Blizzard:AggroOwner() == "paperplates" or false end,
    -- Barre de vie affichée pour "nameplateN", ou nil si cette plaque n'est pas à nous
    GetHealthBar = function(unit)
        local bar
        ns.Engine:ForEach(function(u, w) if u == unit then bar = w.health end end)
        return bar
    end,
}

-- Renvoie ns.Options, ou nil avec un message
local function LoadOptions()
    if ns.Options then return ns.Options end
    local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if load then pcall(load, "PaperPlates_Options") end
    if not ns.Options then A.Print(L["Le dossier PaperPlates_Options manque ou est désactivé."]) end
    return ns.Options
end

function ns.OpenEditor()
    if not A.ready then return end
    local o = LoadOptions()
    if o then o:Toggle() end
end

-- La touche « un mob ». En donjon le jeu cache qui il est : on colore cette plaque-là, tant qu'elle reste à l'écran.
function ns.OpenMobPanel()
    if not A.ready then return end
    local _, _, inside = ns.Mobs:Context()
    if inside then
        if not ns.Engine:Paint() then A.Print(L["Survole ou cible un ennemi (pas un joueur)."]) end
        return
    end
    local pick, why = ns.Mobs:Pick()
    if not pick then A.Print(why) return end
    local o = LoadOptions()
    if o then o:OpenMob(pick) end
end

-- Mode Modifier : cliquer les parties d'une vraie plaque. Hors combat seulement.
function ns.OpenEdit()
    if not A.ready then return end
    if InCombatLockdown() then A.Print(L["Pas en combat : réessaie juste après."]) return end
    local o = LoadOptions()
    if o then o:Edit() end
end

function ns.OpenZone()
    if not A.ready then return end
    local o = LoadOptions()
    if o then o:Open("zone") end
end

-- Premier lancement (ou premier depuis la 0.1.0) : proposer les styles, une fois, au calme
local WELCOME = 4
function ns.Welcome()
    if A.db.picked then return end
    C_Timer.After(WELCOME, function()
        if A.db.picked then return end
        if InCombatLockdown() then ns.Welcome() return end
        if ns.Engine:Status() ~= "ok" then return end
        local o = LoadOptions()
        if o then o:Welcome() end
    end)
end

PaperPlates_OpenMobPanel = ns.OpenMobPanel
PaperPlates_OpenEditor = ns.OpenEditor
BINDING_HEADER_PAPERPLATES = "Paper Plates"
BINDING_NAME_PAPERPLATES_MOB = L["Couleur du mob survolé ou ciblé"]
BINDING_NAME_PAPERPLATES_EDITOR = L["Ouvrir l'éditeur"]

local function Help()
    A.Print(A.VERSION)
    print("  /pp : " .. L["ouvrir l'éditeur"])
    print("  /pp edit : " .. L["modifier directement une plaque"])
    print("  /pp zone : " .. L["couleurs des mobs d'ici"])
    print("  /pp mob : " .. L["couleur du mob survolé ou ciblé"])
    print("  /pp tank | dps : " .. L["mode d'aggro de ce personnage"])
    print("  /pp on | off : " .. L["activer ou désactiver"])
    print("  /pp minimap : " .. L["montrer ou cacher le bouton de la minimap"])
    print("  /pp status : " .. L["ce que fait l'addon en ce moment"])
    print("  /pp diag [stop | show | clear] : " .. L["relevé des lectures secrètes, sans aucun nom"])
    print("  /pp hide parent | alpha : " .. L["façon de cacher la plaque du jeu (dépannage)"])
end

local CMD = { [""] = ns.OpenEditor, mob = ns.OpenMobPanel, edit = ns.OpenEdit, zone = ns.OpenZone, help = Help }

function CMD.tank() A:SetRole("tank"); A.Print(ns.Engine:AggroStatus()) end
function CMD.dps() A:SetRole("dps"); A.Print(ns.Engine:AggroStatus()) end
CMD.heal = CMD.dps
function CMD.on() A:SetEnabled(true); A.Print((select(2, ns.Engine:Status()))) end
function CMD.off()
    A:SetEnabled(false)
    A.Print(L["Désactivé. Les plaques du jeu déjà à l'écran redeviennent normales quand le mob réapparaît, ou après /reload."])
end
function CMD.minimap()
    ns.Minimap:Set(not A.db.minimap)
    A.Print(A.db.minimap and L["Bouton de la minimap : affiché."] or L["Bouton de la minimap : caché. /pp minimap pour le revoir."])
end
function CMD.status()
    ns.Engine:CheckAggroOwner()
    A.Print((select(2, ns.Engine:Status())))
    print("  " .. ns.Engine:AggroStatus())
    if ns.Engine:Status() == "ok" and ns.Blizzard:AggroOwner() == "paperplates" and A.cfg.aggro.on then
        ns.Threat:Notes(function(line) print("  " .. line) end)
    end
end
function CMD.diag(arg)
    local D = ns.Diag
    if arg == "stop" or arg == "off" then
        D:Stop()
        A.Print(L["Relevé arrêté. /pp diag show pour le lire."])
    elseif arg == "clear" then
        D:Clear()
        A.Print(L["Relevé effacé."])
    elseif arg == "show" then
        local o = LoadOptions()
        if o then o:ShowText(L["Relevé"], D:Report()) end
    else
        D:Start()
        A.Print(L["Relevé en marche : reste près des mobs, hors combat puis en combat. Ensuite /pp diag show."])
    end
end
function CMD.hide(arg)
    if arg ~= "parent" and arg ~= "alpha" then A.Print("hide = " .. ns.Blizzard:Method()) return end
    A.db.hide = arg
    A.Print(L["Réglé. Tape /reload pour l'appliquer."])
end

SLASH_PAPERPLATES1 = "/pp"
SLASH_PAPERPLATES2 = "/paperplates"
SlashCmdList.PAPERPLATES = function(msg)
    if not A.ready then return end
    local cmd, arg = tostring(msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local fn = CMD[cmd] or Help
    fn(arg)
end
