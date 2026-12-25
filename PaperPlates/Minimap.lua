-- Paper Plates : bouton de la minimap. Son nom finit par « MinimapButton » et son image s'appelle `icon` : MiniDock le range tout seul.
local ADDON, ns = ...
local A, L = ns.A, ns.L

local M = {}
ns.Minimap = M

local ANGLE, OUT = 215, 10                       -- place de départ (degrés), distance au bord de la minimap
local LOGO = "Interface\\AddOns\\PaperPlates\\Logo"

local function Place(b)
    local a = math.rad(A.db.minimapAngle)
    local r = Minimap:GetWidth() / 2 + OUT
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- pendant un glisser seulement
local function Drag(b)
    local x, y = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not x or scale == 0 then return end
    A.db.minimapAngle = math.deg(math.atan2(cy / scale - y, cx / scale - x)) % 360
    Place(b)
end
local function Drop(b) b:SetScript("OnUpdate", nil) end

-- droit : les couleurs des mobs d'ici ; sinon la fenêtre
local function Click(_, button)
    if button == "RightButton" then ns.OpenZone() else ns.OpenEditor() end
end
PaperPlates_OnCompartmentClick = Click           -- menu des addons du jeu : mêmes clics

local function Tip(b)
    local state, text = ns.Engine:Status()
    GameTooltip:SetOwner(b, "ANCHOR_LEFT")
    GameTooltip:AddLine("|T" .. LOGO .. ":16|t Paper Plates")
    GameTooltip:AddLine(state == "ok" and ns.Engine:AggroStatus() or text, 1, 0.82, 0, true)
    GameTooltip:AddLine(L["Clic gauche : ouvrir la fenêtre"], 1, 1, 1)
    GameTooltip:AddLine(L["Clic droit : couleurs des mobs d'ici"], 1, 1, 1)
    GameTooltip:AddLine(L["Glisser : déplacer le bouton"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function Create()
    local b = CreateFrame("Button", "PaperPlatesMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(LOGO .. "Round")
    b.icon:SetSize(21, 21)
    b.icon:SetPoint("TOPLEFT", 6, -5)
    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")
    b:SetScript("OnClick", Click)
    b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Drag) end)
    b:SetScript("OnDragStop", Drop)
    b:SetScript("OnHide", Drop)
    b:SetScript("OnEnter", Tip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Éteint au démarrage : le bouton n'est pas créé, sinon MiniDock le montrerait quand même
function M:Update()
    if not Minimap then return end
    if A.db.minimap and not self.button then self.button = Create() end
    if not self.button then return end
    if A.db.minimap then Place(self.button) end
    self.button:SetShown(A.db.minimap)
end

function M:Set(on)
    A.db.minimap = on and true or false
    self:Update()
end

function M:Init()
    local db = A.db
    if db.minimap ~= false then db.minimap = true end
    local a = db.minimapAngle
    if type(a) ~= "number" or not (a >= 0 and a <= 360) then db.minimapAngle = ANGLE end
    self:Update()
end
