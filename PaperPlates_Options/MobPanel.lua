-- Paper Plates Options : petit panneau « couleur de ce mob », ouvert près de la souris. Dehors seulement : en donjon,
-- le jeu cache qui est un mob. La couleur s'applique tout de suite.
local _, O = ...
local ns = PaperPlates_API.ns
local A, L = ns.A, ns.L
local Kit = O.Kit
local Mobs = ns.Mobs

local W, PAD = 320, 16
local panel, pick

local function Build()
    panel = Kit.Window("PaperPlatesMobFrame", W, 158, L["Couleur du mob"], "DIALOG")
    local name = Kit.Title(panel, 14)
    name:SetPoint("TOPLEFT", PAD, -34)
    name:SetWidth(W - 2 * PAD)
    local level = Kit.Text(panel, 12, Kit.C.mut)
    level:SetPoint("TOPLEFT", PAD, -54)
    level:SetWidth(W - 2 * PAD)
    local colors = O.ColorBox(panel, W - 2 * PAD, function(p, r, g, b)
        Mobs:Set("world", p.exactKey, r, g, b, { name = p.name, level = p.id.level, rank = p.id.rank, mana = p.id.mana, zone = p.zone })
        O.MobsChanged()
        panel:Refresh()
    end, function(p)
        Mobs:Clear("world", p.exactKey)
        O.MobsChanged()
        panel:Refresh()
    end)
    colors:SetPoint("TOPLEFT", PAD, -82)

    function panel:Refresh()
        if not pick then return end              -- le sélecteur du jeu peut rester ouvert après nous
        local id = pick.id
        local what = Mobs:Describe({ level = id.level, rank = id.rank, mana = id.mana })
        name:SetText(pick.name or what)
        level:SetText(pick.name and what or "")
        local list = A.db.mobs.world
        local c = list and list[pick.exactKey]
        colors:Set(pick, c, c ~= nil, L["Enlever la couleur"])
    end
    panel:SetScript("OnHide", function() pick = nil end)
end

-- p : réponse de Mobs:Pick()
function ns.Options:OpenMob(p)
    if type(p) ~= "table" or type(p.id) ~= "table" or not p.exactKey or p.inInstance then return end
    if not panel then Build() end
    panel:Hide()
    pick = p
    panel:Refresh()
    local x, y = GetCursorPosition()
    local scale = panel:GetEffectiveScale()
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 20, y / scale + 40)
    panel:Show()
end
