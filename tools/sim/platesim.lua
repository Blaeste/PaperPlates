-- Paper Plates : faux client WoW pour les tests (Lua 5.1 et LuaJIT). Ce n'est PAS le jeu : il modélise ce que dit la
-- documentation officielle (1.60.1) et le code des plaques de Blizzard, rien de plus.
-- Valeur secrète : calcul, comparaison, concaténation, index lèvent une erreur (« == » : LuaJIT seulement).
-- Lua ne permet PAS d'intercepter « if secret then » ni un secret comme clé : S.Check() fouille les tables après coup,
-- et tools/run_tests.py relit le code (vérification statique).
--
-- local S = Sim(options) ; S.Login(db, char) ; S.Add(mob) ... S.Check() est appelé à la fin de chaque test.
-- S.Check échoue aussi si l'addon a lancé un script d'affichage de Blizzard (S.tainted) ou écrit un réglage du jeu (S.settings).
-- Options : parentScripts (un changement de parent lance OnHide puis OnShow : le pire cas, S.tainted alors permis), firstRun (S.Login
--   laisse l'accueil s'ouvrir ; fakeOptions (PaperPlates_Options remplacé par un témoin : S.asked = appels reçus) ; sinon le style est réputé choisi, sauf base version 1 que le noyau remet à zéro), locale, noSecrets, allSecret, secretAPI = {nom=true}, absent = {nom=true}, broken = {nom=true},
--   noMethod = {méthode=true}, absentEvents = {événement=true}, protectUF, addonFirst, identityAlways, identityCombat (cachée en combat seulement), plainCastDuration,
--   auraIds = "error"|"secretIds"|"secretTable", tooltip = "text"|"lines"|"data"|"kind"|"error", addons = {nom=true}
local ROOT, OPT = ...
OPT = OPT or {}
for _, k in ipairs({ "secretAPI", "absent", "broken", "noMethod", "absentEvents", "addons" }) do OPT[k] = OPT[k] or {} end
local G = _G
local realType, rawget, rawset, select, pairs, ipairs, tostring, tonumber = type, rawget, rawset, select, pairs, ipairs, tostring, tonumber
local pcall, error, setmetatable, unpack, floor, format = pcall, error, setmetatable, unpack, math.floor, string.format
local collect = collectgarbage
local S = {
    opt = OPT, now = 1000, chat = {}, errors = {}, blocked = {}, tainted = {}, settings = {}, bosses = {}, map = 1429, frames = {}, timers = {}, updaters = {}, hooks = {},
    calls = {}, widget = {}, events = {}, scripts = {}, alloc = {}, allocN = {},      -- compteurs
    nCalls = 0, nWidget = 0, nEvents = 0, nUpdates = 0, simKB = 0,
    reads = {}, missing = {}, writes = {}, missingL = {},
    units = {}, plates = {}, roles = {}, names = {}, dead = {}, combat = false, place = "none", allowMissing = {}, allowError = false,
}
local simFuncs = {}                                -- fonctions du faux client : la fouille de secrets s'y arrête

-- ------------------------------------------------------------ secrets
local hidden = setmetatable({}, { __mode = "k" })
local function bad(op) return function() error("SECRET : " .. op .. " interdit", 2) end end
local ops = { __eq = bad("=="), __lt = bad("<"), __le = bad("<="), __add = bad("+"), __sub = bad("-"), __mul = bad("*"),
    __div = bad("/"), __mod = bad("%"), __unm = bad("-"), __concat = bad(".."), __index = bad("index"),
    __newindex = bad("index"), __call = bad("appel"), __len = bad("#"), __tostring = bad("tostring") }
local okffi, ffi = pcall(require, "ffi")
local isSecret, Secret, Reveal
if okffi then
    local ct = ffi.metatype("struct { double id; }", ops)
    local id, values, raw = 0, {}, ffi.typeof("double *")
    isSecret = function(v) return realType(v) == "cdata" end
    Secret = function(v) id = id + 1; values[id] = { v }; return ct(id) end
    Reveal = function(v) if isSecret(v) then return values[tonumber(ffi.cast(raw, v)[0])][1] end return v end
else
    isSecret = function(v) return realType(v) == "table" and hidden[v] ~= nil end
    Secret = function(v) local t = setmetatable({}, ops); hidden[t] = { v }; return t end
    Reveal = function(v) if isSecret(v) then return hidden[v][1] end return v end
end
if OPT.noSecrets then Secret = function(v) return v end end
S.Secret, S.IsSecret, S.Reveal = Secret, isSecret, Reveal
local function maybe(v, secret) if secret and not isSecret(v) and v ~= nil then return Secret(v) end return v end

-- ------------------------------------------------------------ comptes : octets alloués par le faux client lui-même
-- depth > 0 : on est dans le faux client ; 0 : dans le code de l'addon (ou du test)
local depth, mark = 0, 0
local function enter()
    if depth == 0 then mark = collect("count") end
    depth = depth + 1
end
local function leave(...)
    depth = depth - 1
    if depth == 0 then S.simKB = S.simKB + collect("count") - mark end
    return ...
end
local function fail(msg, level)
    if depth > 0 then depth = 0; S.simKB = S.simKB + collect("count") - mark end
    error(msg, (level or 2) + 1)
end
G.type = function(v)
    if not isSecret(v) then return realType(v) end
    enter()
    return leave(realType(Reveal(v)))
end
simFuncs[G.type] = true

-- Lance du code d'addon : erreurs notées (comme le jeu, qui continue), octets comptés par étiquette
local function callAddon(label, f, ...)
    local d, m = depth, mark
    local k0, s0 = collect("count"), S.simKB
    local game = S.game
    depth, S.game = 0, false
    local ok, err = pcall(f, ...)
    depth, S.game = d, game
    local total = collect("count") - k0
    S.alloc[label] = (S.alloc[label] or 0) + (total - (S.simKB - s0)) * 1024
    S.allocN[label] = (S.allocN[label] or 0) + 1
    mark = m + total
    if not ok then S.errors[#S.errors + 1] = label .. " : " .. tostring(err) end
end
S.CallAddon = callAddon

-- ------------------------------------------------------------ Lua de WoW
local function def(name, v)
    if realType(v) == "function" then simFuncs[v] = true end
    rawset(G, name, v)
end
def("wipe", function(t) for k in pairs(t) do t[k] = nil end return t end)
def("strtrim", function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end)
def("strsplit", function(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
    return unpack(out)
end)
def("tinsert", table.insert) def("tremove", table.remove) def("strlower", string.lower) def("strupper", string.upper)
def("strfind", string.find) def("strmatch", string.match) def("strsub", string.sub) def("strlen", string.len) def("gsub", string.gsub)
def("format", string.format) def("min", math.min) def("max", math.max) def("floor", math.floor) def("ceil", math.ceil) def("abs", math.abs)
def("sort", table.sort)
def("Mixin", function(o, ...)
    for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end
    return o
end)
def("CreateFromMixins", function(...) return G.Mixin({}, ...) end)
def("print", function(...)
    enter()
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    S.chat[#S.chat + 1] = table.concat(t, " ")
    leave()
end)
def("date", function() return "2026-01-01 00:00" end)
def("time", function() return 1767225600 end)
def("debugstack", function() return "" end)
def("geterrorhandler", function() return function(e) S.errors[#S.errors + 1] = tostring(e) end end)
def("securecallfunction", function(f, ...) return f(...) end)

local COLOR = {}
COLOR.__index = COLOR
function COLOR:GetRGB() return self.r, self.g, self.b end
function COLOR:GetRGBA() return self.r, self.g, self.b, self.a end
function COLOR:WrapTextInColorCode(t) return t end
def("CreateColor", function(r, g, b, a) return setmetatable({ r = r, g = g, b = b, a = a or 1 }, COLOR) end)
def("RAID_CLASS_COLORS", {})
for k, c in pairs({ MAGE = { 0.25, 0.78, 0.92 }, WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 } }) do
    G.RAID_CLASS_COLORS[k] = G.CreateColor(c[1], c[2], c[3])
end
def("Enum", {
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }, StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    UnitAuraSortRule = { Unsorted = 0, Default = 1, BigDefensive = 2, Expiration = 3, ExpirationOnly = 4, Name = 5, NameOnly = 6 },
    TooltipDataLineType = { None = 0, UnitName = 2, QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 },
})
G.Enum.LuaCurveType = { Linear = 0, Step = 1 }
G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, RemainingPercent = 1 }
def("CurveConstants", { ScaleTo100 = { _curve = 100 } })
for k, v in pairs({ OKAY = "OK", CANCEL = "Annuler", CLOSE = "Fermer", YES = "Oui", NO = "Non", ACCEPT = "Accepter", DELETE = "Supprimer",
    SAVE = "Enregistrer", RESET = "Réinitialiser", STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF" }) do def(k, v) end
def("UISpecialFrames", {}) def("SlashCmdList", {}) def("StaticPopupDialogs", {})
def("SOUNDKIT", setmetatable({}, { __index = function() return 1 end }))

-- ------------------------------------------------------------ méthodes des cadres, d'après la documentation
-- « ! » : accepte un secret venant d'un addon ; « # » : interdite en combat sur un cadre protégé
local API = {
SimpleFrameScriptObjectAPI = [[AddAccessRestrictions AddForbiddenAspects AddSecretAspect CanBeAccessedInContext GetAccessRestrictions GetForbiddenAspects GetInheritableForbiddenAspects GetName GetObjectTable GetObjectType HasAccessConstraints HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasSecretAspect HasSecretValues IsForbidden IsObjectType IsPreventingSecretValues SetForbidden SetToDefaults#]],
SimpleObjectAPI = [[ClearParentKey GetDebugName GetParent GetParentKey SetParentKey]],
SimpleScriptRegionAPI = [[CanChangeProtectedState CanPropagateMouseClicks CanPropagateMouseMotion ClearScripts CollapsesLayout EnableMouse# EnableMouseMotion# EnableMouseWheel# FocusEnter# FocusExit# GetBottom GetCenter GetHeight GetLeft GetRect GetRight GetRoundLayoutToNearestPixel GetScaledRect GetScript GetSize GetSourceLocation GetTop GetWidth HasScript Hide HookScript Intersects IsAnchoringRestricted IsAnchoringSecret IsCollapsed IsDragging IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsProtected IsRectValid IsShown IsVisible MouseDown# MouseUp# SetCollapsesLayout# SetMouseClickEnabled# SetMouseMotionEnabled# SetParent# SetPassThroughButtons# SetPropagateMouseClicks# SetPropagateMouseMotion# SetRoundLayoutToNearestPixel# SetScript SetShown ShouldButtonPassThrough Show]],
SimpleScriptRegionResizingAPI = [[AdjustPointsOffset# ClearAllPoints# ClearPoint# ClearPointsOffset# GetNumPoints GetPoint GetPointByName SetAllPoints# SetHeight# SetPoint# SetPointsOffset# SetSize# SetWidth#]],
SimpleRegionAPI = [[GetAlpha GetDrawLayer GetEffectiveScale GetScale GetVertexColor IsIgnoringParentAlpha IsIgnoringParentScale IsObjectLoaded SetAlpha! SetAlphaFromBoolean! SetDrawLayer SetIgnoreParentAlpha SetIgnoreParentScale# SetScale# SetVertexColor! SetVertexColorFromBoolean!]],
SimpleTextureBaseAPI = [[ClearRadialProgressBar ClearSVG ClearTextureSlice ClearVertexOffsets GetAtlas GetBlendMode GetDesaturation GetHorizTile GetRadialProgressBarEndOffset GetRadialProgressBarFeather GetRadialProgressBarPercent GetRadialProgressBarReverse GetRadialProgressBarStartOffset GetRotation GetTexCoord GetTexelSnappingBias GetTexture GetTextureFileID GetTextureFilePath GetTextureSliceMargins GetTextureSliceMode GetVertTile GetVertexOffset IsBlockingLoadRequested IsDesaturated IsSnappingToPixelGrid ResetTexCoord SetAtlas! SetBlendMode SetBlockingLoadsRequested SetColorTexture! SetDesaturated! SetDesaturation! SetGradient SetHorizTile SetMask SetRadialProgressBarEndOffset SetRadialProgressBarFeather SetRadialProgressBarPercent! SetRadialProgressBarReverse SetRadialProgressBarStartOffset SetRotation! SetSVG! SetSnapToPixelGrid SetSpriteSheetCell! SetTexCoord! SetTexelSnappingBias SetTexture! SetTextureSliceMargins SetTextureSliceMode SetVertTile SetVertexOffset]],
SimpleTextureAPI = [[AddMaskTexture GetMaskTexture GetNumMaskTextures RemoveMaskTexture]],
SimpleFontStringAPI = [[CalculateScreenAreaFromCharacterSpan CanNonSpaceWrap CanWordWrap ClearAlphaGradient ClearText FindCharacterIndexAtCoordinate GetAlphaGradient GetFieldSize GetFont GetFontHeight GetFontObject GetIndentedWordWrap GetJustifyH GetJustifyV GetLineHeight GetMaxLines GetNumLines GetRotation GetScaleAnimationMode GetShadowColor GetShadowOffset GetSmoothScaling GetSpacing GetStringHeight GetStringWidth GetText GetTextColor GetTextScale GetUnboundedStringWidth GetUnboundedStringWidthForText GetWrappedWidth IsTruncated OnColorsUpdated SetAlphaGradient SetDesaturateEmbeddedTextures SetFixedColor SetFont SetFontHeight SetFontObject SetFormattedText! SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxLines SetNonSpaceWrap SetRotation SetScaleAnimationMode SetShadowColor SetShadowOffset SetSmoothScaling SetSpacing SetText! SetTextColor! SetTextHeight SetTextScale SetTextToFit! SetWordWrap]],
SimpleFrameAPI = [[AbortDrag AddRoleset# CanChangeAttribute ClearAlphaGradient ClearAttribute# ClearAttributes# CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent EnableDrawLayer EnableGamePadButton# EnableGamePadStick# EnableKeyboard# ExecuteAttribute GetAlpha GetAttribute GetBoundsRect GetChildren GetClampRectInsets GetDontSavePosition GetEffectiveAlpha GetEffectiveScale GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetFrameLevel GetFrameStrata GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID GetNumChildren GetNumRegions GetOnUpdateMode GetPropagateKeyboardInput GetRaisedFrameLevel GetRegions GetResizeBounds GetRolesetNames GetScale GetWindow HasAlphaGradient HasFixedFrameLevel HasFixedFrameStrata Hide# InterceptStartDrag IsClampedToScreen IsDrawLayerEnabled IsEventRegistered IsFrameBuffer IsGamePadButtonEnabled IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha IsIgnoringParentScale IsKeyboardEnabled IsMovable IsObjectLoaded IsResizable IsRolesetFiltered IsShown IsToplevel IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower# Raise# RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent RegisterUnitEventCallback RemoveRoleset# ResizeToBoundsRect# RotateTextures SetAlpha! SetAlphaFromBoolean! SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets# SetClampedToScreen# SetClipsChildren SetDontSavePosition SetDrawLayerEnabled SetFixedFrameLevel# SetFixedFrameStrata# SetFlattensRenderLayers SetFrameLevel# SetFrameStrata# SetHighlightLocked SetHitRectInsets# SetHyperlinkPropagateToParent SetHyperlinksEnabled# SetID!# SetIgnoreParentAlpha SetIgnoreParentScale# SetIgnoringChildrenForBounds SetIsFrameBuffer SetMovable SetOnUpdateMode SetPropagateKeyboardInput SetResizable SetResizeBounds SetRolesets# SetScale# SetShown# SetToplevel# SetUserPlaced SetUsingParentLevel# SetWindow Show# StartMoving# StartSizing# StopMovingOrSizing# UnlockHighlight UnregisterAllEvents UnregisterEvent]],
SimpleButtonAPI = [[ClearDisabledTexture ClearHighlightTexture ClearNormalTexture ClearPushedTexture Click Disable# Enable# GetButtonState GetDisabledFontObject GetDisabledTexture GetFontString GetHighlightFontObject GetHighlightTexture GetMotionScriptsWhileDisabled GetNormalFontObject GetNormalTexture GetPushedTextOffset GetPushedTexture GetText GetTextHeight GetTextWidth IsEnabled RegisterForClicks# RegisterForMouse# SetButtonState SetDisabledAtlas SetDisabledFontObject SetDisabledTexture SetEnabled# SetFontString SetFormattedText SetHighlightAtlas SetHighlightFontObject SetHighlightTexture SetMotionScriptsWhileDisabled SetNormalAtlas SetNormalFontObject SetNormalTexture SetPushedAtlas SetPushedTextOffset SetPushedTexture SetText]],
SimpleCheckboxAPI = [[GetChecked GetCheckedTexture GetDisabledCheckedTexture SetChecked SetCheckedTexture SetDisabledCheckedTexture]],
SimpleEditBoxAPI = [[AddHistoryLine ClearFocus ClearHighlightText ClearHistory Disable Enable GetAltArrowKeyMode GetBlinkSpeed GetCursorPosition GetDisplayText GetFont GetFontObject GetHighlightColor GetHistoryLines GetIndentedWordWrap GetInputLanguage GetJustifyH GetJustifyV GetMaxBytes GetMaxLetters GetNumLetters GetNumLines GetNumber GetShadowColor GetShadowOffset GetSpacing GetText GetTextColor GetTextInsets GetUTF8CursorPosition GetVisibleTextByteLimit HasFocus HasText HighlightText Insert IsAlphabeticOnly IsAutoFocus IsCountInvisibleLetters IsEnabled IsInIMECompositionMode IsMultiLine IsNumeric IsNumericFullRange IsPassword IsSecureText ResetInputMode SetAlphabeticOnly SetAltArrowKeyMode SetAutoFocus SetBlinkSpeed SetCountInvisibleLetters SetCursorPosition SetEnabled SetFocus SetFont SetFontObject SetHighlightColor SetHistoryLines SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxBytes SetMaxLetters SetMultiLine SetNumber SetNumeric SetNumericFullRange SetPassword SetSecureText SetSecurityDisablePaste SetSecurityDisableSetText SetShadowColor SetShadowOffset SetSpacing SetText SetTextColor SetTextInsets SetVisibleTextByteLimit ToggleInputLanguage]],
SimpleSliderAPI = [[Disable Enable GetMinMaxValues GetObeyStepOnDrag GetOrientation GetStepsPerPage GetThumbTexture GetValue GetValueStep IsDraggingThumb IsEnabled SetEnabled SetMinMaxValues SetObeyStepOnDrag SetOrientation SetStepsPerPage SetThumbTexture SetValue SetValueStep]],
SimpleStatusBarAPI = [[GetFillStyle GetInterpolatedValue GetMinMaxValues GetOrientation GetRenderMode GetReverseFill GetRotatesTexture GetStatusBarColor GetStatusBarDesaturation GetStatusBarTexture GetTimerDuration GetValue IsInterpolating IsStatusBarDesaturated SetColorFill SetFillStyle SetMinMaxValues! SetOrientation SetRenderMode SetReverseFill SetRotatesTexture SetStatusBarColor! SetStatusBarDesaturated! SetStatusBarDesaturation! SetStatusBarTexture SetTimerDuration SetToTargetValue SetValue!]],
SimpleScrollFrameAPI = [[GetHorizontalScroll GetHorizontalScrollRange GetScrollChild GetVerticalScroll GetVerticalScrollRange SetHorizontalScroll# SetScrollChild# SetVerticalScroll# UpdateScrollChildRect]],
FrameAPICooldown = [[Clear# GetCooldownDisplayDuration GetCooldownDuration GetCooldownTimes GetCountdownAbbrevThreshold GetCountdownFontString GetCountdownFormatter GetCountdownMillisecondsThreshold GetDrawBling GetDrawEdge GetDrawSwipe GetEdgeScale GetHideCountdownNumbers GetMinimumCountdownDuration GetReverse GetRotation GetUseAuraDisplayTime IsPaused Pause Resume SetBlingTexture SetCooldown# SetCooldownDuration# SetCooldownFromDurationObject# SetCooldownFromExpirationTime# SetCooldownUNIX# SetCountdownAbbrevThreshold SetCountdownFont SetCountdownFormatter SetCountdownMillisecondsThreshold SetDrawBling! SetDrawEdge! SetDrawSwipe! SetEdgeColor! SetEdgeScale SetEdgeTexture SetHideCountdownNumbers SetMinimumCountdownDuration SetPaused SetReverse SetRotation SetSwipeColor! SetSwipeTexture SetTexCoordRange SetUseAuraDisplayTime SetUseCircularEdge]],
FrameAPINamePlate = [[CanChangeHitTestPoints ClearAllHitTestPoints GetHitTestPoints SetAllHitTestPoints SetHitTestPoints SetStackingBoundsFrame]],
SimpleColorSelectAPI = [[ClearColorWheelTexture GetColorAlpha GetColorAlphaTexture GetColorAlphaThumbTexture GetColorHSV GetColorRGB GetColorValueTexture GetColorValueThumbTexture GetColorWheelTexture GetColorWheelThumbTexture SetColorAlpha SetColorAlphaTexture SetColorAlphaThumbTexture SetColorHSV SetColorRGB SetColorValueTexture SetColorValueThumbTexture SetColorWheelTexture SetColorWheelThumbTexture]],
SimpleAnimAPI = [[GetDuration GetElapsed GetEndDelay GetOrder GetProgress GetRegionParent GetScript GetSmoothProgress GetSmoothing GetStartDelay GetTarget HasScript HookScript IsDelaying IsDone IsPaused IsPlaying IsStopped Pause Play Restart SetChildKey SetDuration SetEndDelay SetOrder SetParent SetPlaying SetScript SetSmoothProgress SetSmoothing SetStartDelay SetTarget SetTargetKey SetTargetName SetTargetParent Stop]],
SimpleAnimGroupAPI = [[CreateAnimation Finish GetAnimationSpeedMultiplier GetAnimations GetDuration GetElapsed GetLoopState GetLooping GetProgress GetScript HasScript HookScript IsDone IsPaused IsPendingFinish IsPlaying IsReverse IsSetToFinalAlpha Pause Play RemoveAnimations Restart SetAnimationSpeedMultiplier SetLooping SetPlaying SetScript SetToFinalAlpha Stop]],
SimpleAnimAlphaAPI = [[GetFromAlpha GetToAlpha SetFromAlpha SetToAlpha]],
SimpleAnimScaleAPI = [[GetOrigin GetScale GetScaleFrom GetScaleTo SetOrigin SetScale SetScaleFrom SetScaleTo]],
SimpleAnimTranslationAPI = [[GetOffset SetOffset]],
FrameAPITooltip = [[AddFontStrings ClearPadding GetLeftLine GetMinimumWidth GetPadding GetRightLine SetMinimumWidth SetPadding SetText!]],
SimpleFontAPI = [[CopyFontObject GetAlpha GetFont GetFontHeight GetFontObject GetFontObjectForAlphabet GetIndentedWordWrap GetJustifyH GetJustifyV GetShadowColor GetShadowOffset GetSpacing GetTextColor SetAlpha SetFont SetFontHeight SetFontObject SetIndentedWordWrap SetJustifyH SetJustifyV SetShadowColor SetShadowOffset SetSpacing SetTextColor]],
SimpleMessageFrameAPI = [[AddMessage Clear GetFadeDuration GetFadePower GetFading GetFont GetFontObject GetFontStringByID GetIndentedWordWrap GetInsertMode GetJustifyH GetJustifyV GetShadowColor GetShadowOffset GetSpacing GetTextColor GetTimeVisible HasMessageByID ResetMessageFadeByID SetFadeDuration SetFadePower SetFading SetFont SetFontObject SetIndentedWordWrap SetInsertMode SetJustifyH SetJustifyV SetShadowColor SetShadowOffset SetSpacing SetTextColor SetTimeVisible]],
}
-- méthodes Lua ajoutées par des modèles de Blizzard, absentes de la documentation des cadres
local EXTRA = {
    Backdrop = "SetBackdrop SetBackdropColor SetBackdropBorderColor GetBackdrop ClearBackdrop",
    Tooltip = "SetOwner AddLine AddDoubleLine ClearLines NumLines IsOwned SetHyperlink SetUnit FadeOut",
}
local REGION = "SimpleFrameScriptObjectAPI SimpleObjectAPI SimpleScriptRegionAPI SimpleScriptRegionResizingAPI SimpleRegionAPI "
local FRAME = "SimpleFrameScriptObjectAPI SimpleObjectAPI SimpleScriptRegionAPI SimpleScriptRegionResizingAPI SimpleFrameAPI Backdrop "
local KINDS = {
    Texture = REGION .. "SimpleTextureBaseAPI SimpleTextureAPI", MaskTexture = REGION .. "SimpleTextureBaseAPI",
    FontString = REGION .. "SimpleFontStringAPI", Line = REGION .. "SimpleTextureBaseAPI",
    Frame = FRAME, Button = FRAME .. "SimpleButtonAPI", CheckButton = FRAME .. "SimpleButtonAPI SimpleCheckboxAPI",
    StatusBar = FRAME .. "SimpleStatusBarAPI", Cooldown = FRAME .. "FrameAPICooldown", EditBox = FRAME .. "SimpleEditBoxAPI",
    Slider = FRAME .. "SimpleSliderAPI", ScrollFrame = FRAME .. "SimpleScrollFrameAPI", ColorSelect = FRAME .. "SimpleColorSelectAPI",
    NamePlate = FRAME .. "FrameAPINamePlate",
    MessageFrame = FRAME .. "SimpleMessageFrameAPI", GameTooltip = FRAME .. "FrameAPITooltip Tooltip",
    AnimationGroup = "SimpleFrameScriptObjectAPI SimpleObjectAPI SimpleAnimGroupAPI",
    Animation = "SimpleFrameScriptObjectAPI SimpleObjectAPI SimpleAnimAPI SimpleAnimAlphaAPI SimpleAnimScaleAPI SimpleAnimTranslationAPI",
    Font = "SimpleFrameScriptObjectAPI SimpleFontAPI",
}
S.KINDS = KINDS
local IMPL = {}                                    -- ["Méthode"] ou ["Genre.Méthode"] : comportement modélisé

local function num(v, what)
    if realType(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then fail(what .. " : nombre attendu, reçu " .. tostring(Reveal(v)), 4) end
    return v
end
local function plain(v, what) return isSecret(v) and num(Reveal(v), what) and v or num(v, what) end   -- secret permis
local function oneOf(v, list, what) if not list[v] then fail(what .. " : valeur inconnue " .. tostring(v), 4) end return v end
local function set(s) local t = {} for w in s:gmatch("%S+") do t[w] = true end return t end
local POINTS = set("TOPLEFT TOP TOPRIGHT LEFT CENTER RIGHT BOTTOMLEFT BOTTOM BOTTOMRIGHT")
local STRATA = set("WORLD BACKGROUND LOW MEDIUM HIGH DIALOG FULLSCREEN FULLSCREEN_DIALOG TOOLTIP BLIZZARD PARENT")
local LAYERS = set("BACKGROUND BORDER ARTWORK OVERLAY HIGHLIGHT")
local SCRIPTS = set([[OnLoad OnShow OnHide OnEvent OnUpdate OnClick OnEnter OnLeave OnMouseDown OnMouseUp OnMouseWheel OnDragStart
    OnDragStop OnReceiveDrag OnSizeChanged OnValueChanged OnMinMaxChanged OnTextChanged OnEditFocusGained OnEditFocusLost OnEnterPressed
    OnEscapePressed OnTabPressed OnSpacePressed OnChar OnCursorChanged OnTextSet OnKeyDown OnKeyUp OnVerticalScroll OnHorizontalScroll
    OnScrollRangeChanged OnCooldownDone OnFinished OnPlay OnStop OnPause OnLoop OnColorSelect OnDisable OnEnable PreClick PostClick
    OnDoubleClick OnAttributeChanged OnTooltipCleared OnHyperlinkClick OnHyperlinkEnter OnHyperlinkLeave OnInputLanguageChanged]])
-- champs en majuscule que l'addon peut lire sur un cadre sans qu'ils existent
local METHODISH = "^(%u%l+)%u"
local VERBS = set("Set Get Is Has Enable Disable Register Unregister Create Clear Start Stop Lock Unlock Can Add Remove Reset Hook Raise Lower Highlight")

local function isProtected(o)
    if o._protected then return true end
    if not OPT.protectUF then return false end
    for i = 1, #o._kids do if isProtected(o._kids[i]) then return true end end    -- un parent de cadre protégé l'est aussi
    return false
end

local CLASS, META = {}, {}
-- Mesures d'une région accrochée, même de loin, à une plaque : secrètes pour un addon (SecretWhenAnchoringSecret)
local MEASURES = set([[GetLeft GetRight GetTop GetBottom GetCenter GetRect GetScaledRect GetWidth GetHeight GetSize GetStringWidth GetStringHeight
    GetUnboundedStringWidth GetWrappedWidth GetNumLines]])
local function onPlate(o, n)
    if not o or n > 20 then return false end
    if o._kind == "NamePlate" then return true end
    for i = 1, #o._points do if onPlate(o._points[i].rel, n + 1) then return true end end
    return false
end
local function hide(...)
    local t = { ... }
    for i = 1, select("#", ...) do if t[i] ~= nil and not isSecret(t[i]) then t[i] = Secret(t[i]) end end
    return unpack(t, 1, select("#", ...))
end

local function makeMethod(kind, name, flags)
    local impl = IMPL[kind .. "." .. name] or IMPL[name]
    local slot = "_" .. name
    if not impl then
        local get = name:match("^Get(.+)")
        if get then
            local key = "_Set" .. get
            impl = function(self) return self[key] end
        elseif name:find("^Is") or name:find("^Has") or name:find("^Can") then
            impl = function() return false end
        else
            impl = function(self, a) if not isSecret(a) and a == nil then a = true end rawset(self, slot, a) end
        end
    end
    local takesSecret, guarded = flags:find("!", 1, true), flags:find("#", 1, true)
    local fn = function(self, ...)
        if realType(self) ~= "table" or not rawget(self, "_kind") then fail(name .. " : appelé sans cadre") end
        enter()                                    -- avant les compteurs : leurs tables ne comptent pas pour l'addon
        if depth == 1 then
            S.nWidget = S.nWidget + 1
            S.widget[name] = (S.widget[name] or 0) + 1
            if self._forbidden and name ~= "IsForbidden" then fail("cadre interdit : " .. name) end
            if guarded and S.combat and isProtected(self) then
                S.blocked[#S.blocked + 1] = name
                fail("action interdite en combat sur un cadre protégé : " .. name)
            end
        end
        if not takesSecret then
            local a, b, c, d, e = ...
            if isSecret(a) or isSecret(b) or isSecret(c) or isSecret(d) or isSecret(e) then fail(name .. " n'accepte pas de valeur secrète") end
        end
        if MEASURES[name] and depth == 1 and onPlate(self, 0) then return leave(hide(impl(self, ...))) end
        return leave(impl(self, ...))
    end
    simFuncs[fn] = true
    return fn
end

local function classOf(kind)
    local c = CLASS[kind]
    if c then return c end
    if not KINDS[kind] then fail("genre de cadre inconnu : " .. tostring(kind)) end
    c = {}
    CLASS[kind] = c
    for group in KINDS[kind]:gmatch("%S+") do
        for word in (API[group] or EXTRA[group]):gmatch("%S+") do
            local name, flags = word:match("^(%a[%w]*)(.*)$")
            if not OPT.noMethod[name] then c[name] = makeMethod(kind, name, flags) end
        end
    end
    return c
end

local function index(t, k)
    local m = t._class[k]
    if m then return m end
    local f = t._f
    if f and f[k] ~= nil then return f[k] end
    if realType(k) == "string" and depth == 0 and not OPT.noMethod[k] then
        if t._forbidden then fail("cadre interdit : lecture de " .. k) end
        local verb = k:match(METHODISH)
        if verb and VERBS[verb] then fail("méthode inconnue sur un " .. t._kind .. " : " .. k) end
    end
end
META.addon = { __index = index }
-- cadre de Blizzard : aucune clé écrite par un addon
META.blizz = { __index = index, __newindex = function(t, k, v)
    if depth > 0 or realType(k) == "string" and k:sub(1, 1) == "_" then rawset(t, k, v) return end
    S.errors[#S.errors + 1] = "clé écrite dans un cadre de Blizzard : " .. tostring(k)
    fail("clé écrite dans un cadre de Blizzard : " .. tostring(k))
end }

local serial = 0
local function New(kind, name, parent, blizz)
    serial = serial + 1
    local o = { _kind = kind, _class = classOf(kind), _parent = parent or false, _shown = true, _w = 0, _h = 0, _scale = 1, _alpha = 1,
        _level = parent and parent._level and parent._level + 1 or 0, _strata = false, _points = {}, _kids = {}, _regions = {},
        _events = false, _scripts = false, _blizz = blizz or false, _serial = serial, _name = name or false, _got = 0, _f = blizz and {} or false,
        _text = false, _font = false, _protected = false, _forbidden = false, _min = 0, _max = 1, _value = 0, _r = 1, _g = 1, _b = 1, _a = 1,
        _mouse = false, _tex = false, _enabled = true, _root = false }
    setmetatable(o, blizz and META.blizz or META.addon)
    if name then def(name, o) end
    if parent then
        local list = (kind == "Texture" or kind == "FontString" or kind == "MaskTexture" or kind == "Line") and parent._regions or parent._kids
        list[#list + 1] = o
    end
    S.frames[#S.frames + 1] = o
    return o
end
S.New = New

-- ------------------------------------------------------------ cadres : comportement
local function script(o, name, ...)
    local f = o._scripts and o._scripts[name]
    if f then
        S.scripts[name] = (S.scripts[name] or 0) + 1
        callAddon(name, f, o, ...)
    end
end
S.Script = script
local function visible(o)
    while o do
        if not o._shown then return false end
        o = o._parent
    end
    return true
end
-- OnShow ou OnHide de `o` puis de chaque enfant montré, à toute profondeur. Un script peut changer l'arbre en route : on suit
-- une copie, et un enfant qui n'est plus dans l'état annoncé (caché, montré ou déplacé entre-temps) ne reçoit rien.
local function broadcast(o, name)
    -- scripts d'affichage d'un cadre de Blizzard : lancés par un appel de l'addon, ils contamineraient le jeu
    if o._blizz and not S.game then S.tainted[#S.tainted + 1] = name .. " (" .. o._kind .. ")" end
    script(o, name)
    if #o._kids == 0 then return end
    local kids, showing = { unpack(o._kids) }, name == "OnShow"
    for i = 1, #kids do
        local k = kids[i]
        if k._shown and k._parent == o and visible(o) == showing then broadcast(k, name) end
    end
end
local function show(o, on)
    if o._shown == on then return end
    if on then
        o._shown = true
        if visible(o) then broadcast(o, "OnShow") end
    else
        local was = visible(o)
        o._shown = false
        if was then broadcast(o, "OnHide") end
    end
end
function IMPL.Show(o) show(o, true) end
function IMPL.Hide(o) show(o, false) end
function IMPL.SetShown(o, v) show(o, v and true or false) end
function IMPL.IsShown(o) return o._shown end
function IMPL.IsVisible(o) return visible(o) end
function IMPL.GetName(o) return o._name or nil end
function IMPL.GetObjectType(o) return o._kind end
function IMPL.IsObjectType(o, k) return o._kind == k or k == "Frame" and KINDS[o._kind]:find("SimpleFrameAPI", 1, true) ~= nil end
function IMPL.IsForbidden(o) return o._forbidden end
function IMPL.IsProtected(o) local p = isProtected(o); return p, p end
function IMPL.CanChangeProtectedState(o) return not (S.combat and isProtected(o)) end
function IMPL.GetParent(o) return o._parent or nil end
function IMPL.SetParent(o, p)
    if p ~= nil and (realType(p) ~= "table" or not rawget(p, "_kind")) then fail("SetParent : cadre attendu", 3) end
    local up = p
    while up do if up == o then fail("SetParent : boucle", 3) end up = up._parent end
    if o._kind == "FontString" or o._kind == "Texture" then
        local list = o._parent and o._parent._regions or {}
        for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
        o._parent = p
        p._regions[#p._regions + 1] = o
        return
    end
    local old = o._parent
    local was = visible(o)
    if old then
        local list = old._kids
        for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
    end
    o._parent = p or false
    if p then p._kids[#p._kids + 1] = o; o._level = p._level + 1 end
    local is = visible(o)
    if o._shown and was ~= is then
        broadcast(o, is and "OnShow" or "OnHide")
    elseif OPT.parentScripts and is then          -- le pire cas, à confirmer en jeu : cachée puis montrée entre deux parents visibles
        o._shown = false                          -- pendant OnHide, le cadre n'est vraiment plus visible
        broadcast(o, "OnHide")
        o._shown = true
        broadcast(o, "OnShow")
    end
end
function IMPL.GetChildren(o) return unpack(o._kids) end
function IMPL.GetNumChildren(o) return #o._kids end
function IMPL.GetRegions(o) return unpack(o._regions) end
function IMPL.GetNumRegions(o) return #o._regions end
function IMPL.SetID(o, id) o._id = id end
function IMPL.GetID(o) return o._id or 0 end

-- place et taille
local function dependsOn(rel, o, n)
    if rel == o then return true end
    if n > 12 or not rel then return false end
    for i = 1, #rel._points do if dependsOn(rel._points[i].rel, o, n + 1) then return true end end
    return false
end
function IMPL.SetPoint(o, ...)
    local n = select("#", ...)
    for i = 1, n do if (select(i, ...)) == nil then fail("SetPoint : argument n° " .. i .. " nil", 3) end end
    local p, a, b, c, d = ...
    oneOf(p, POINTS, "SetPoint")
    local rel, rp, x, y = o._parent, p, 0, 0
    if realType(a) == "table" then
        rel = a
        if realType(b) == "string" then rp = oneOf(b, POINTS, "SetPoint"); x, y = c, d else x, y = b, c end
        x, y = x or 0, y or 0
    elseif realType(a) == "number" then x, y = a, b or 0
    elseif a ~= nil then rel = G[a] or fail("SetPoint : cadre inconnu " .. tostring(a), 3) end
    num(x, "SetPoint") num(y, "SetPoint")
    if rel and dependsOn(rel, o, 0) then fail("SetPoint : ancrage en boucle", 3) end
    for i = 1, #o._points do
        if o._points[i].p == p then table.remove(o._points, i) break end
    end
    o._points[#o._points + 1] = { p = p, rel = rel, rp = rp, x = x, y = y }
end
function IMPL.ClearAllPoints(o) o._points = {} end
function IMPL.SetAllPoints(o, rel)
    rel = rel or o._parent
    if rel and dependsOn(rel, o, 0) then fail("SetAllPoints : ancrage en boucle", 3) end
    o._points = { { p = "TOPLEFT", rel = rel, rp = "TOPLEFT", x = 0, y = 0 }, { p = "BOTTOMRIGHT", rel = rel, rp = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function IMPL.GetNumPoints(o) return #o._points end
function IMPL.GetPoint(o, i)
    local q = o._points[i or 1]
    if q then return q.p, q.rel or nil, q.rp, q.x, q.y end
end
local function resized(o) script(o, "OnSizeChanged", o._w, o._h) end
function IMPL.SetSize(o, w, h)
    o._w, o._h = num(w, "SetSize"), num(h, "SetSize")
    resized(o)
end
function IMPL.SetWidth(o, w) o._w = num(w, "SetWidth") resized(o) end
function IMPL.SetHeight(o, h) o._h = num(h, "SetHeight") resized(o) end
local function effScale(o)
    local s = 1
    while o do s = s * o._scale; o = o._parent end
    return s
end
local function effAlpha(o)
    local a = 1
    while o do a = a * Reveal(o._alpha); o = o._parent end
    return a
end
S.EffectiveScale, S.EffectiveAlpha = effScale, effAlpha
local function textWidth(o)
    local t = o._text and Reveal(o._text)
    return t and #tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", "") * (o._size or 10) * 0.5 or 0
end
-- part remplie d'une barre (0..1), comme le jeu la dessinerait ; une durée confiée au jeu avance toute seule
local function fill(bar)
    if bar._timer then
        local at = math.max(0, math.min(1, (S.now - bar._timer.start) / bar._timer.dur))
        return bar._direction == 1 and 1 - at or at
    end
    local a, b, v = Reveal(bar._min), Reveal(bar._max), Reveal(bar._value)
    if b <= a then return 0 end
    return math.max(0, math.min(1, (v - a) / (b - a)))
end
-- gauche, bas, droite, haut en pixels ; nil si le cadre n'est accroché à rien
local function rect(o, n)
    n = n or 0
    if o._root then return o._root[1], o._root[2], o._root[3], o._root[4] end
    local bar = o._fillOf
    if bar and n <= 20 then                       -- remplissage d'une barre : de gauche à droite, ou de bas en haut
        local L, B, R, T = rect(bar, n + 1)
        if not L then return nil end
        if bar._SetOrientation == "VERTICAL" then return L, B, R, B + (T - B) * fill(bar) end
        return L, B, L + (R - L) * fill(bar), T
    end
    if n > 20 or #o._points == 0 then return nil end
    local s = effScale(o)
    local w = (o._w > 0 and o._w or o._kind == "FontString" and textWidth(o) or 0) * s
    local h = (o._h > 0 and o._h or o._kind == "FontString" and (o._size or 10) or 0) * s
    local l, r, t, b, cx, cy
    for i = 1, #o._points do
        local q = o._points[i]
        local L, B, R, T = rect(q.rel or G.UIParent, n + 1)
        if not L then return nil end
        local x = (q.rp:find("LEFT") and L or q.rp:find("RIGHT") and R or (L + R) / 2) + q.x * s
        local y = (q.rp:find("TOP") and T or q.rp:find("BOTTOM") and B or (T + B) / 2) + q.y * s
        if q.p:find("LEFT") then l = x elseif q.p:find("RIGHT") then r = x else cx = x end
        if q.p:find("TOP") then t = y elseif q.p:find("BOTTOM") then b = y else cy = y end
    end
    if not l then l = r and r - w or cx - w / 2 end
    if not r then r = l + w end
    if not b then b = t and t - h or cy - h / 2 end
    if not t then t = b + h end
    return l, b, r, t
end
S.Rect = rect
local function scaled(o, i)
    local v = { rect(o) }
    if v[1] then return v[i] / effScale(o) end
end
function IMPL.GetLeft(o) return scaled(o, 1) end
function IMPL.GetBottom(o) return scaled(o, 2) end
function IMPL.GetRight(o) return scaled(o, 3) end
function IMPL.GetTop(o) return scaled(o, 4) end
function IMPL.GetCenter(o)
    local l, b, r, t = rect(o)
    if not l then return end
    local s = effScale(o)
    return (l + r) / 2 / s, (b + t) / 2 / s
end
function IMPL.GetRect(o)
    local l, b, r, t = rect(o)
    if not l then return end
    local s = effScale(o)
    return l / s, b / s, (r - l) / s, (t - b) / s
end
IMPL.GetScaledRect = function(o) local l, b, r, t = rect(o) if l then return l, b, r - l, t - b end end
local function width(o)
    if o._w > 0 then return o._w end
    local l, _, r = rect(o)
    return l and (r - l) / effScale(o) or 0
end
local function height(o)
    if o._h > 0 then return o._h end
    local _, b, _, t = rect(o)
    return b and (t - b) / effScale(o) or 0
end
IMPL.GetWidth, IMPL.GetHeight = width, height
function IMPL.GetSize(o) return width(o), height(o) end
function IMPL.IsRectValid(o) return rect(o) ~= nil end
function IMPL.IsMouseOver(o)
    local l, b, r, t = rect(o)
    return l ~= nil and S.mouseX ~= nil and S.mouseX >= l and S.mouseX <= r and S.mouseY >= b and S.mouseY <= t
end
function IMPL.SetScale(o, s) if num(s, "SetScale") <= 0 then fail("SetScale : doit être positif", 3) end o._scale = s end
function IMPL.GetScale(o) return o._scale end
IMPL.GetEffectiveScale = effScale
function IMPL.SetAlpha(o, a) o._alpha = plain(a, "SetAlpha") end
function IMPL.GetAlpha(o) return o._alpha end
IMPL.GetEffectiveAlpha = effAlpha
function IMPL.SetAlphaFromBoolean(o, v, yes, no) o._alpha = maybe(Reveal(v) and (yes or 1) or not Reveal(v) and (no or 0), isSecret(v)) end
function IMPL.SetFrameLevel(o, l) if num(l, "SetFrameLevel") < 0 or l > 10000 then fail("SetFrameLevel : hors bornes", 3) end o._level = l end
function IMPL.GetFrameLevel(o) return o._level end
function IMPL.SetFrameStrata(o, s) o._strata = oneOf(s, STRATA, "SetFrameStrata") end
function IMPL.GetFrameStrata(o)
    while o do if o._strata then return o._strata end o = o._parent end
    return "MEDIUM"
end
function IMPL.EnableMouse(o, on) o._mouse = on and true or false end
function IMPL.IsMouseEnabled(o) return o._mouse end
function IMPL.SetClampedToScreen() end

-- scripts et événements
function IMPL.SetScript(o, name, f)
    oneOf(name, SCRIPTS, "SetScript")
    if o._blizz and depth <= 1 then fail("SetScript sur un cadre de Blizzard", 3) end
    if f ~= nil and realType(f) ~= "function" then fail("SetScript : fonction attendue", 3) end
    if not o._scripts then o._scripts = {} end
    if name == "OnUpdate" and (f ~= nil) ~= (o._scripts.OnUpdate ~= nil) then
        if f then S.updaters[#S.updaters + 1] = o else
            for i = #S.updaters, 1, -1 do if S.updaters[i] == o then table.remove(S.updaters, i) end end
        end
    end
    o._scripts[name] = f
end
function IMPL.GetScript(o, name) return o._scripts and o._scripts[name] or nil end
function IMPL.HasScript(_, name) return SCRIPTS[name] or false end
function IMPL.HookScript(o, name, f)
    if o._blizz and depth <= 1 then fail("HookScript sur un cadre de Blizzard", 3) end
    local old = o._scripts and o._scripts[name]
    IMPL.SetScript(o, name, old and function(...) old(...) f(...) end or f)
end

local EVENTS = {}
for e in ([[
ADDON_ACTION_BLOCKED ADDON_ACTION_FORBIDDEN ADDON_LOADED COMBO_TARGET_CHANGED CURSOR_CHANGED CVAR_UPDATE
DISPLAY_SIZE_CHANGED ENCOUNTER_END ENCOUNTER_LOOT_RECEIVED ENCOUNTER_START ENCOUNTER_STATE_CHANGED
ENCOUNTER_TIMELINE_EVENT_ADDED ENCOUNTER_TIMELINE_EVENT_BLOCK_STATE_CHANGED ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED
ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT ENCOUNTER_TIMELINE_EVENT_REMOVED ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED
ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED ENCOUNTER_TIMELINE_LAYOUT_UPDATED ENCOUNTER_TIMELINE_STATE_UPDATED
ENCOUNTER_TIMELINE_VIEW_ACTIVATED ENCOUNTER_TIMELINE_VIEW_DEACTIVATED ENCOUNTER_WARNING FORBIDDEN_NAME_PLATE_CREATED
FORBIDDEN_NAME_PLATE_UNIT_ADDED FORBIDDEN_NAME_PLATE_UNIT_REMOVED GLOBAL_MOUSE_DOWN GLOBAL_MOUSE_UP GROUP_JOINED
GROUP_LEFT GROUP_ROSTER_UPDATE INSTANCE_ABANDON_VOTE_FINISHED INSTANCE_ABANDON_VOTE_STARTED
INSTANCE_ABANDON_VOTE_UPDATED INSTANCE_BOOT_START INSTANCE_BOOT_STOP INSTANCE_ENCOUNTER_ADD_TIMER
INSTANCE_ENCOUNTER_ENGAGE_UNIT INSTANCE_ENCOUNTER_OBJECTIVE_COMPLETE INSTANCE_ENCOUNTER_OBJECTIVE_START
INSTANCE_ENCOUNTER_OBJECTIVE_UPDATE INSTANCE_GROUP_SIZE_CHANGED INSTANCE_LEAVER_STATUS_CHANGED INSTANCE_LOCK_START
INSTANCE_LOCK_STOP INSTANCE_LOCK_WARNING INSTANCE_RESET_WARNING MODIFIER_STATE_CHANGED NAME_PLATE_CREATED
NAME_PLATE_UNIT_ADDED NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED NAME_PLATE_UNIT_REMOVED PLAYER_ALIVE PLAYER_DEAD
PLAYER_ENTERING_BATTLEGROUND PLAYER_ENTERING_WORLD PLAYER_ENTER_COMBAT PLAYER_FLAGS_CHANGED PLAYER_FOCUS_CHANGED
PLAYER_IN_COMBAT_CHANGED PLAYER_LEAVING_WORLD PLAYER_LEVEL_CHANGED PLAYER_LEVEL_UP PLAYER_LOGIN PLAYER_LOGOUT
PLAYER_REGEN_DISABLED PLAYER_REGEN_ENABLED PLAYER_ROLES_ASSIGNED PLAYER_SOFT_ENEMY_CHANGED PLAYER_SOFT_FRIEND_CHANGED
PLAYER_SOFT_INTERACT_CHANGED PLAYER_SOFT_TARGET_INTERACTION PLAYER_SPECIALIZATION_CHANGED PLAYER_TALENT_UPDATE
PLAYER_TARGET_CHANGED PLAYER_TARGET_DIED QUEST_ACCEPTED QUEST_ACCEPT_CONFIRM QUEST_AUTOCOMPLETE QUEST_BOSS_EMOTE
QUEST_COMPLETE QUEST_CURRENCY_LOOT_RECEIVED QUEST_DATA_LOAD_RESULT QUEST_DETAIL QUEST_FINISHED QUEST_GREETING
QUEST_ITEM_UPDATE QUEST_LOG_CRITERIA_UPDATE QUEST_LOG_UPDATE QUEST_LOOT_RECEIVED QUEST_POI_UPDATE QUEST_PROGRESS
QUEST_REMOVED QUEST_SESSION_CREATED QUEST_SESSION_DESTROYED QUEST_SESSION_ENABLED_STATE_CHANGED QUEST_SESSION_JOINED
QUEST_SESSION_LEFT QUEST_SESSION_MEMBER_CONFIRM QUEST_SESSION_MEMBER_START_RESPONSE QUEST_SESSION_NOTIFICATION
QUEST_TURNED_IN QUEST_WATCH_LIST_CHANGED QUEST_WATCH_UPDATE RAID_BOSS_EMOTE RAID_BOSS_WHISPER RAID_INSTANCE_WELCOME
RAID_ROSTER_UPDATE RAID_TARGET_UPDATE ROLE_CHANGED_INFORM ROLE_POLL_BEGIN UI_SCALE_CHANGED UNIT_ABSORB_AMOUNT_CHANGED
UNIT_AREA_CHANGED UNIT_ARENA_COOLDOWNS_UPDATE UNIT_ATTACK UNIT_ATTACK_POWER UNIT_ATTACK_SPEED UNIT_AURA
UNIT_AURA_BLOCKED UNIT_AURA_BLOCK_LIST_CLEARED UNIT_CHEAT_TOGGLE_EVENT UNIT_CLASSIFICATION_CHANGED UNIT_COMBAT
UNIT_CONNECTION UNIT_CTR_OPTIONS UNIT_DAMAGE UNIT_DEFENSE UNIT_DIED UNIT_DISPLAYPOWER UNIT_DISTANCE_CHECK_UPDATE
UNIT_ENTERED_VEHICLE UNIT_ENTERING_VEHICLE UNIT_EXITED_VEHICLE UNIT_EXITING_VEHICLE UNIT_FACTION UNIT_FLAGS
UNIT_FORM_CHANGED UNIT_GUILD_LEVEL UNIT_HAPPINESS UNIT_HEALTH UNIT_HEAL_ABSORB_AMOUNT_CHANGED UNIT_HEAL_PREDICTION
UNIT_INVENTORY_CHANGED UNIT_IN_RANGE_UPDATE UNIT_LEVEL UNIT_LOOT UNIT_MANA UNIT_MAXHEALTH UNIT_MAXPOWER
UNIT_MAX_HEALTH_MODIFIERS_CHANGED UNIT_MODEL_CHANGED UNIT_NAME_UPDATE UNIT_OTHER_PARTY_CHANGED UNIT_PET
UNIT_PET_EXPERIENCE UNIT_PET_TRAINING_POINTS UNIT_PHASE UNIT_PORTRAIT_UPDATE UNIT_POWER_BAR_HIDE UNIT_POWER_BAR_SHOW
UNIT_POWER_BAR_TIMER_UPDATE UNIT_POWER_FREQUENT UNIT_POWER_POINT_CHARGE UNIT_POWER_UPDATE UNIT_QUEST_LOG_CHANGED
UNIT_RANGEDDAMAGE UNIT_RANGED_ATTACK_POWER UNIT_RESISTANCES UNIT_SPELLCAST_CHANNEL_START UNIT_SPELLCAST_CHANNEL_STOP
UNIT_SPELLCAST_CHANNEL_UPDATE UNIT_SPELLCAST_DELAYED UNIT_SPELLCAST_EMPOWER_START UNIT_SPELLCAST_EMPOWER_STOP
UNIT_SPELLCAST_EMPOWER_UPDATE UNIT_SPELLCAST_FAILED UNIT_SPELLCAST_FAILED_QUIET UNIT_SPELLCAST_INTERRUPTED
UNIT_SPELLCAST_INTERRUPTIBLE UNIT_SPELLCAST_NOT_INTERRUPTIBLE UNIT_SPELLCAST_RETICLE_CLEAR
UNIT_SPELLCAST_RETICLE_TARGET UNIT_SPELLCAST_SENT UNIT_SPELLCAST_START UNIT_SPELLCAST_STOP UNIT_SPELLCAST_SUCCEEDED
UNIT_SPELL_DIMINISH_CATEGORY_STATE_UPDATED UNIT_SPELL_HASTE UNIT_STATS UNIT_TARGET UNIT_TARGETABLE_CHANGED
UNIT_THREAT_LIST_UPDATE UNIT_THREAT_SITUATION_UPDATE SPELLS_CHANGED UPDATE_BINDINGS UPDATE_MOUSEOVER_UNIT VARIABLES_LOADED
ZONE_CHANGED ZONE_CHANGED_INDOORS ZONE_CHANGED_NEW_AREA
]]):gmatch("%S+") do EVENTS[e] = true end
local listening = {}                               -- événement -> { cadres dans l'ordre d'inscription }
local function listen(o, e, units)
    if isSecret(e) or realType(e) ~= "string" or not EVENTS[e] or OPT.absentEvents[e] and not o._blizz then fail("événement inconnu : " .. tostring(e), 3) end
    if not o._events then o._events = {} end
    if o._events[e] == nil then
        local list = listening[e]
        if not list then list = {}; listening[e] = list end
        list[#list + 1] = o
    end
    o._events[e] = units
    return true
end
local function deaf(o, e)
    if not o._events or o._events[e] == nil then return end
    o._events[e] = nil
    local list = listening[e]
    for i = #list, 1, -1 do if list[i] == o then table.remove(list, i) end end
end
function IMPL.RegisterEvent(o, e) return listen(o, e, true) end
function IMPL.RegisterUnitEvent(o, e, a, b)
    if realType(a) ~= "string" then fail("RegisterUnitEvent : unité attendue", 3) end
    return listen(o, e, b and { a, b } or a)
end
function IMPL.UnregisterEvent(o, e) deaf(o, e) end
function IMPL.UnregisterAllEvents(o)
    if not o._events then return end
    for e in pairs(o._events) do deaf(o, e) end
end
function IMPL.IsEventRegistered(o, e) return o._events and o._events[e] ~= nil or false end

local function dispatch(event, ...)
    local list = listening[event]
    if not list or #list == 0 then return end
    local unit = ...
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    for i = 1, #copy do
        local o = copy[i]
        local want = o._events and o._events[event]
        if want and (want == true or want == unit or realType(want) == "table" and (want[1] == unit or want[2] == unit)) then
            if o._blizz then
                o._got = o._got + 1
            elseif o._scripts and o._scripts.OnEvent then
                S.nEvents = S.nEvents + 1
                S.events[event] = (S.events[event] or 0) + 1
                callAddon(event, o._scripts.OnEvent, o, event, ...)
            end
        end
    end
end
S.Listeners = function(event) return listening[event] and #listening[event] or 0 end

-- textures
function IMPL.CreateTexture(o, name, layer, _, sub)
    if layer ~= nil then oneOf(layer, LAYERS, "CreateTexture") end
    if sub ~= nil and (sub < -8 or sub > 7) then fail("CreateTexture : sous-couche hors bornes", 3) end
    local t = New("Texture", name, o)
    t._layer, t._sub = layer or "ARTWORK", sub or 0
    return t
end
function IMPL.CreateMaskTexture(o, name) return New("MaskTexture", name, o) end
function IMPL.CreateLine(o, name) return New("Line", name, o) end
function IMPL.SetDrawLayer(o, layer, sub)
    oneOf(layer, LAYERS, "SetDrawLayer")
    if sub ~= nil and (sub < -8 or sub > 7) then fail("SetDrawLayer : sous-couche hors bornes", 3) end
    o._layer, o._sub = layer, sub or 0
end
function IMPL.GetDrawLayer(o) return o._layer, o._sub end
function IMPL.SetTexture(o, t)
    local v = Reveal(t)
    if v ~= nil and realType(v) ~= "string" and realType(v) ~= "number" then fail("SetTexture : chemin ou numéro attendu", 3) end
    if isSecret(t) then o._tex = t else o._tex = t or false end
    return true
end
function IMPL.GetTexture(o)
    if isSecret(o._tex) then fail("GetTexture relit un secret", 3) end
    return o._tex or nil
end
function IMPL.SetAtlas(o, a) o._tex = a end
function IMPL.SetColorTexture(o, r, g, b, a) o._tex = "couleur"; o._r, o._g, o._b, o._a = plain(r, "couleur"), plain(g, "couleur"), plain(b, "couleur"), a or 1 end
function IMPL.SetVertexColor(o, r, g, b, a) o._r, o._g, o._b, o._a = plain(r, "couleur"), plain(g, "couleur"), plain(b, "couleur"), a or 1 end
function IMPL.GetVertexColor(o) return o._r, o._g, o._b, o._a end
function IMPL.SetVertexColorFromBoolean(o, v, yes, no)
    if realType(yes) ~= "table" or not yes.GetRGB or realType(no) ~= "table" or not no.GetRGB then fail("SetVertexColorFromBoolean : ColorMixin attendu", 3) end
    local c = Reveal(v) and yes or no
    o._r, o._g, o._b, o._a = c.r, c.g, c.b, c.a
end
function IMPL.SetSpriteSheetCell(o, cell, rows, cols)
    num(rows, "SetSpriteSheetCell") num(cols, "SetSpriteSheetCell") plain(cell, "SetSpriteSheetCell")
    if Reveal(cell) < 1 or Reveal(cell) > rows * cols then fail("SetSpriteSheetCell : case hors bornes", 3) end
    o._cell = cell
end
function IMPL.SetTexCoord(o, ...) o._coord = { ... } for i = 1, select("#", ...) do plain((select(i, ...)), "SetTexCoord") end end
function IMPL.SetGradient(_, o, a, b) if (o ~= "HORIZONTAL" and o ~= "VERTICAL") or not a.r or not b.r then fail("SetGradient", 3) end end

-- textes
function IMPL.CreateFontString(o, name, layer, template)
    if layer ~= nil then oneOf(layer, LAYERS, "CreateFontString") end
    local fs = New("FontString", name, o)
    fs._layer = layer or "ARTWORK"
    if template then
        if not G[template] then fail("police inconnue : " .. tostring(template), 3) end
        fs._font, fs._size = template, 12
    end
    return fs
end
function IMPL.SetFont(o, file, size, flags)
    if realType(file) ~= "string" or num(size, "SetFont") <= 0 then fail("SetFont : police ou taille invalide", 3) end
    if flags ~= nil and realType(flags) ~= "string" then fail("SetFont : options invalides", 3) end
    o._font, o._size, o._flags = file, size, flags or ""
    return true
end
function IMPL.GetFont(o) return o._font or nil, o._size, o._flags end
function IMPL.SetFontObject(o, f)
    if realType(f) == "string" then f = G[f] end
    if realType(f) ~= "table" then fail("SetFontObject : police attendue", 3) end
    o._font, o._size = f, 12
end
local function text(o, t)
    if o._kind == "FontString" and not o._font then fail("SetText avant SetFont", 3) end
    local v = Reveal(t)
    if v ~= nil and realType(v) ~= "string" and realType(v) ~= "number" then fail("SetText : texte attendu", 3) end
    if isSecret(t) then o._text = t elseif t == nil then o._text = "" else o._text = tostring(t) end
end
IMPL.SetText = text
function IMPL.SetFormattedText(o, f, ...)
    local n, args, secret = select("#", ...), { ... }, isSecret(f)
    for i = 1, n do
        if isSecret(args[i]) then secret = true end
        args[i] = Reveal(args[i])
    end
    local ok, s = pcall(format, Reveal(f), unpack(args, 1, n))
    if not ok then fail("SetFormattedText : " .. tostring(s), 3) end
    text(o, maybe(s, secret))
end
-- règle du projet : on ne relit jamais un widget qui a reçu un secret
function IMPL.GetText(o)
    if isSecret(o._text) then fail("GetText relit un secret", 3) end
    return o._text or nil
end
local function strWidth(o)
    if isSecret(o._text) then fail("GetStringWidth relit un secret", 3) end
    return textWidth(o)
end
IMPL.GetStringWidth, IMPL.GetUnboundedStringWidth, IMPL.GetWrappedWidth, IMPL.GetTextWidth = strWidth, strWidth, strWidth, strWidth
function IMPL.GetStringHeight(o)
    local _, n = tostring(o._text or ""):gsub("\n", "")
    return (n + 1) * (o._size or 10)
end
IMPL.GetTextHeight = IMPL.GetStringHeight
function IMPL.GetNumLines(o) local _, n = tostring(o._text or ""):gsub("\n", "") return n + 1 end
function IMPL.SetTextColor(o, r, g, b, a) o._tr, o._tg, o._tb, o._ta = plain(r, "couleur"), plain(g, "couleur"), plain(b, "couleur"), a or 1 end
function IMPL.GetTextColor(o) return o._tr or 1, o._tg or 1, o._tb or 1, o._ta or 1 end
function IMPL.SetJustifyH(o, j) o._justify = oneOf(j, POINTS, "SetJustifyH") end

-- barres
function IMPL.SetStatusBarTexture(o, t)
    if realType(t) == "table" and rawget(t, "_kind") then o._bar = t return true end
    if realType(t) ~= "string" and realType(t) ~= "number" then fail("SetStatusBarTexture", 3) end
    if not o._bar then o._bar = New("Texture", nil, o); o._bar._fillOf = o end
    o._bar._tex = t
    return true
end
function IMPL.GetStatusBarTexture(o) return o._bar end
function IMPL.SetStatusBarColor(o, r, g, b, a)
    if not o._bar then o._bar = New("Texture", nil, o); o._bar._fillOf = o end
    IMPL.SetVertexColor(o._bar, r, g, b, a)
end
function IMPL.GetStatusBarColor(o) if o._bar then return IMPL.GetVertexColor(o._bar) end return 1, 1, 1, 1 end
function IMPL.SetMinMaxValues(o, a, b) o._min, o._max = plain(a, "SetMinMaxValues"), plain(b, "SetMinMaxValues"); o._timer = nil end
function IMPL.GetMinMaxValues(o)
    if isSecret(o._min) or isSecret(o._max) then fail("GetMinMaxValues relit un secret", 3) end
    return o._min, o._max
end
function IMPL.SetValue(o, v) o._value = plain(v, "SetValue"); o._timer = nil end
function IMPL.GetValue(o)
    if isSecret(o._value) then fail("GetValue relit un secret", 3) end
    return o._value
end
local function isDuration(d) return realType(d) == "table" and rawget(d, "_duration") end
function IMPL.SetTimerDuration(o, d, interpolation, direction)
    if not isDuration(d) then fail("SetTimerDuration : durée attendue", 3) end
    num(interpolation or 0, "SetTimerDuration") num(direction or 0, "SetTimerDuration")
    o._timer, o._direction = d, direction or 0
end
function IMPL.SetCooldownFromDurationObject(o, d)
    if not isDuration(d) then fail("SetCooldownFromDurationObject : durée attendue", 3) end
    o._timer = d
end
function IMPL.SetCooldown(o, start, dur) num(start, "SetCooldown") num(dur, "SetCooldown"); o._timer = { _duration = true, start = start, dur = dur } end
IMPL["Cooldown.Clear"] = function(o) o._timer = nil end

-- curseur (Slider)
local function slide(o, v)
    v = num(v, "Slider:SetValue")
    if o._SetObeyStepOnDrag and (o._SetValueStep or 0) > 0 then v = o._min + floor((v - o._min) / o._SetValueStep + 0.5) * o._SetValueStep end
    v = math.max(o._min, math.min(o._max, v))
    if v ~= o._value then o._value = v; script(o, "OnValueChanged", v, false) end
end
IMPL["Slider.SetValue"] = slide
IMPL["Slider.SetMinMaxValues"] = function(o, a, b)
    if num(b, "Slider") < num(a, "Slider") then fail("Slider : bornes inversées", 3) end
    o._min, o._max = a, b
    if o._value < a or o._value > b then slide(o, o._value) end
end
IMPL["Slider.SetThumbTexture"] = function(o, t) o._SetThumbTexture = realType(t) == "table" and t or New("Texture", nil, o) end
-- boutons
local function face(name)
    IMPL["Set" .. name] = function(o, t) o["_Set" .. name] = realType(t) == "table" and t or New("Texture", nil, o) end
end
face("NormalTexture") face("PushedTexture") face("HighlightTexture") face("DisabledTexture") face("CheckedTexture") face("DisabledCheckedTexture")
function IMPL.IsEnabled(o) return o._enabled end
function IMPL.Enable(o) o._enabled = true script(o, "OnEnable") end
function IMPL.Disable(o) o._enabled = false script(o, "OnDisable") end
function IMPL.SetEnabled(o, v) if v then IMPL.Enable(o) else IMPL.Disable(o) end end
function IMPL.SetChecked(o, v) o._checked = v and true or false end
function IMPL.GetChecked(o) return o._checked or false end
function IMPL.Click(o, button)
    if not o._enabled then return end
    if o._kind == "CheckButton" then o._checked = not o._checked end
    script(o, "PreClick", button or "LeftButton", false)
    script(o, "OnClick", button or "LeftButton", false)
end
local function label(o)
    if not o._label then o._label = New("FontString", nil, o); o._label._font = "GameFontNormal" end
    return o._label
end
for _, k in ipairs({ "Button", "CheckButton" }) do
    IMPL[k .. ".SetText"] = function(o, t) text(label(o), t); o._text = label(o)._text end
    IMPL[k .. ".SetFormattedText"] = function(o, ...) IMPL.SetFormattedText(label(o), ...); o._text = label(o)._text end
    IMPL[k .. ".GetFontString"] = function(o) return o._label end
    IMPL[k .. ".SetFontString"] = function(o, fs) o._label = fs end
end
-- zone de texte
IMPL["EditBox.SetText"] = function(o, t)
    text(o, t)
    script(o, "OnTextSet")
    script(o, "OnTextChanged", false)
end
IMPL["EditBox.GetText"] = function(o) return o._text or "" end
IMPL["EditBox.GetNumber"] = function(o) return tonumber(o._text) or 0 end
IMPL["EditBox.SetNumber"] = function(o, n) IMPL["EditBox.SetText"](o, tostring(n)) end
IMPL["EditBox.Insert"] = function(o, t) IMPL["EditBox.SetText"](o, (o._text or "") .. t) end
IMPL["EditBox.HasText"] = function(o) return (o._text or "") ~= "" end
IMPL["EditBox.GetNumLetters"] = function(o) return #(o._text or "") end
function IMPL.SetFocus(o)
    if S.focus == o then return end
    if S.focus then IMPL.ClearFocus(S.focus) end
    S.focus = o
    script(o, "OnEditFocusGained")
end
function IMPL.ClearFocus(o) if S.focus == o then S.focus = nil; script(o, "OnEditFocusLost") end end
function IMPL.HasFocus(o) return S.focus == o end
-- défilement
function IMPL.SetScrollChild(o, c) o._child = c; IMPL.SetParent(c, o) end
function IMPL.GetScrollChild(o) return o._child end
function IMPL.GetVerticalScrollRange(o) return o._child and math.max(0, height(o._child) - height(o)) or 0 end
function IMPL.SetVerticalScroll(o, v) o._scroll = num(v, "SetVerticalScroll"); script(o, "OnVerticalScroll", v) end
function IMPL.GetVerticalScroll(o) return o._scroll or 0 end
function IMPL.UpdateScrollChildRect() end
-- animations
function IMPL.CreateAnimationGroup(o, name) return New("AnimationGroup", name, o) end
IMPL["AnimationGroup.CreateAnimation"] = function(o, _, name) local a = New("Animation", name, o) o._anims = o._anims or {} table.insert(o._anims, a) return a end
IMPL["AnimationGroup.Play"] = function(o)
    script(o, "OnPlay")
    local long = 0
    for _, a in ipairs(o._anims or {}) do long = math.max(long, (a._SetStartDelay or 0) + (a._SetDuration or 0)) end
    if o._play then o._play.dead = true end
    o._play = { at = S.now + long, f = function() o._play = nil script(o, "OnFinished") end }
    S.timers[#S.timers + 1] = o._play
end
IMPL["AnimationGroup.Stop"] = function(o) if o._play then o._play.dead = true o._play = nil end end
-- infobulle
IMPL["GameTooltip.SetOwner"] = function(o, owner) if not owner then fail("SetOwner", 3) end o._owner = owner; S.tip = {} end
IMPL["GameTooltip.SetText"] = function(_, t) S.tip = { t } end
function IMPL.AddLine(_, t) S.tip[#S.tip + 1] = t end
function IMPL.IsOwned(o, w) return o._owner == w end
KINDS.Font = KINDS.Font
for k in pairs(KINDS) do                           -- CreateAnimationGroup existe sur toutes les régions
    if k ~= "Animation" and k ~= "AnimationGroup" and k ~= "Font" then KINDS[k] = KINDS[k] .. " Anim" end
end
EXTRA.Anim = "CreateAnimationGroup StopAnimating"
KINDS.GameTooltip = KINDS.GameTooltip:gsub("SimpleFrameAPI", "SimpleFrameAPI")

-- modèles de Blizzard connus
local TEMPLATES = {
    BackdropTemplate = true, CooldownFrameTemplate = true, UIPanelCloseButton = true, UIPanelCloseButtonNoScripts = true,
    UIPanelButtonTemplate = true, SharedButtonSmallTemplate = true, InputBoxTemplate = function(o) o._font = "ChatFontNormal" end,
    InputScrollFrameTemplate = true, GameTooltipTemplate = true, BasicFrameTemplate = true, BasicFrameTemplateWithInset = true,
    UICheckButtonTemplate = function(o) local t = New("FontString", nil, o); t._font = "x"; o.text, o.Text = t, t end,
    InterfaceOptionsCheckButtonTemplate = function(o) local t = New("FontString", nil, o); t._font = "x"; o.Text = t end,
    OptionsSliderTemplate = function(o)
        for _, k in ipairs({ "Text", "Low", "High" }) do local t = New("FontString", nil, o); t._font = "x"; o[k] = t end
    end,
    MinimalSliderTemplate = true,
    UIPanelScrollFrameTemplate = function(o) o.ScrollBar = New("Slider", nil, o) end,
    ScrollFrameTemplate = function(o) o.ScrollBar = New("Frame", nil, o) end,
}
local created = 0
local function CreateFrame(kind, name, parent, template)
    if parent ~= nil and (realType(parent) ~= "table" or not rawget(parent, "_kind")) then fail("CreateFrame : parent invalide", 3) end
    if depth == 1 then created = created + 1 end
    local o = New(kind, name, parent)
    if template then
        for t in template:gmatch("[^,%s]+") do
            local f = TEMPLATES[t]
            if not f then fail("modèle inconnu du faux client : " .. t, 3) end
            if realType(f) == "function" then f(o) end
        end
    end
    return o
end
S.Created = function() return created end
G.UIParent, G.WorldFrame = nil, nil
def("UIParent", New("Frame", nil, nil)) def("WorldFrame", New("Frame", nil, nil))
G.UIParent._root, G.WorldFrame._root = { 0, 0, 1920, 1080 }, { 0, 0, 1920, 1080 }
for _, f in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontHighlight", "GameFontHighlightSmall",
    "GameFontHighlightLarge", "GameFontDisable", "GameFontDisableSmall", "ChatFontNormal", "NumberFontNormal", "SystemFont_Small" }) do
    local o = New("Font", nil, nil)
    o._font, o._size, o._flags = "Fonts\\FRIZQT__.TTF", 12, ""
    def(f, o)
end
def("Minimap", New("Frame", nil, G.UIParent))
G.Minimap._root = { 1700, 860, 1900, 1060 }
S.tip = {}
def("GameTooltip", New("GameTooltip", nil, G.UIParent))
G.GameTooltip._shown = false
def("ColorPickerFrame", New("ColorSelect", nil, G.UIParent))
G.ColorPickerFrame._shown = false
S.pick = { 0.1, 0.2, 0.3 }
IMPL["ColorSelect.GetColorRGB"] = function() return S.pick[1], S.pick[2], S.pick[3] end
IMPL["ColorSelect.SetColorRGB"] = function(o, r, g, b) S.pick = { r, g, b }; script(o, "OnColorSelect", r, g, b) end
CLASS.ColorSelect = nil                            -- refaite avec les deux fonctions ci-dessus
G.ColorPickerFrame._class = classOf("ColorSelect")
function G.ColorPickerFrame:SetupColorPickerAndShow(info)
    S.picker = info
    S.pick = { info.r, info.g, info.b }
    show(self, true)
end
simFuncs[G.ColorPickerFrame.SetupColorPickerAndShow] = true
-- le joueur choisit une couleur ; cancel = true : il annule
function S.PickColor(r, g, b, cancel)
    local info = S.picker
    if cancel then callAddon("couleur", info.cancelFunc, { r = info.r, g = info.g, b = info.b })
    else S.pick = { r, g, b }; callAddon("couleur", info.swatchFunc) end
    show(G.ColorPickerFrame, false)
end

-- ------------------------------------------------------------ fonctions globales du jeu
-- « ! » : accepte un secret. Comptées, retirables (absent), fautives (broken, modifiable en cours de route).
local ALL = {}                                     -- noms de toutes les fonctions du jeu modélisées
S.ALL = ALL
local function api(name, fn, flags)
    if OPT.absent[name] then return end
    ALL[#ALL + 1] = name
    local takesSecret = flags == "!" or flags == "clair!"
    local wrapped = function(a, b, c, d, e)
        enter()
        if depth == 1 then
            S.nCalls = S.nCalls + 1
            S.calls[name] = (S.calls[name] or 0) + 1
        end
        if OPT.broken[name] then fail("fonction fautive : " .. name) end
        if not takesSecret and (isSecret(a) or isSecret(b) or isSecret(c)) then fail(name .. " n'accepte pas de valeur secrète") end
        if (OPT.allSecret and flags ~= "clair" and flags ~= "clair!") or OPT.secretAPI[name] then
            local v = { fn(a, b, c, d, e) }
            for i = 1, 12 do v[i] = maybe(v[i], true) end
            return leave(unpack(v, 1, 12))
        end
        return leave(fn(a, b, c, d, e))
    end
    simFuncs[wrapped] = true
    local space, key = name:match("^(.-)%.(.+)$")
    if space then
        if not rawget(G, space) then rawset(G, space, {}) end
        G[space][key] = wrapped
    else
        rawset(G, name, wrapped)
    end
end
api("CreateFrame", CreateFrame, "clair")
if not OPT.noSecrets then
    rawset(G, "issecretvalue", isSecret)
    simFuncs[isSecret] = true
end
api("GetTime", function() return S.now end, "clair")
api("GetLocale", function() return OPT.locale or "frFR" end, "clair")
api("GetBuildInfo", function() return "1.60.1", "70000", "Jan 1 2026", 16001, "", "" end, "clair")
api("InCombatLockdown", function() return S.combat end, "clair")
api("IsShiftKeyDown", function() return S.shift or false end, "clair")
api("IsControlKeyDown", function() return false end, "clair")
api("IsAltKeyDown", function() return false end, "clair")
api("IsMouseButtonDown", function() return S.mouseDown or false end, "clair")
api("GetCursorPosition", function() return S.mouseX or 0, S.mouseY or 0 end, "clair")
api("C_Texture.GetAtlasInfo", function(name) if realType(name) == "string" and not S.noAtlas then return { width = 32, height = 32, file = 1 } end end, "clair")
api("GetBindingKey", function() return S.binding end, "clair")
api("PlaySound", function() return true end, "clair")
api("ReloadUI", function() S.reloaded = true end, "clair")
api("StaticPopup_Show", function(which) S.popup = which; return New("Frame", nil, G.UIParent) end, "clair")
api("StaticPopup_Hide", function() S.popup = nil end, "clair")
api("CloseDropDownMenus", function() end, "clair")
api("hooksecurefunc", function(a, b, c)
    if realType(a) == "table" then
        if rawget(a, "_blizz") then
            S.errors[#S.errors + 1] = "hooksecurefunc sur un cadre de Blizzard : " .. tostring(b)
            fail("hooksecurefunc sur un cadre de Blizzard")
        end
        local old = a[b]
        a[b] = function(...) old(...) c(...) end
    else
        S.hooks[a] = b
        local old = G[a]
        rawset(G, a, function(...) old(...) b(...) end)
    end
end, "clair")
api("C_Timer.After", function(t, f)
    num(t, "C_Timer.After")
    if realType(f) ~= "function" then fail("C_Timer.After : fonction attendue", 3) end
    S.timers[#S.timers + 1] = { at = S.now + t, f = f }
end, "clair")
local function ticker(t, f, n)
    local x = { at = S.now + t, f = f, every = t, left = n }
    x.Cancel = function() x.dead = true end
    x.IsCancelled = function() return x.dead or false end
    S.timers[#S.timers + 1] = x
    return x
end
api("C_Timer.NewTicker", ticker, "clair")
api("C_Timer.NewTimer", function(t, f) return ticker(t, f, 1) end, "clair")

-- ------------------------------------------------------------ monde
-- mob = { name, npc, level, rank, boss, player, class, friend, tapped, reaction, combat, widgets, hp, maxHp, mana, maxMana, powerType,
--         cast = { name, icon, locked, dur }, channel = {...}, auras = { { id, icon, stacks, dur } }, quest, tip = { { type, text } },
--         mark, threat = { [unité] = { state, scaled, lead } }, hideState, hideValues, hideCombat }
--         pet = familier d'un joueur
-- S.bosses[1..5] : mobs qui portent aussi une unité boss1 à boss5. S.map : carte du joueur (nil = pas encore connue).
-- jeton "nameplateN" -> mob ; "target" et "mouseover" désignent un mob directement
S.me = { name = "Moimême", level = 20, player = true, friend = true, class = "ROGUE", isMe = true }
local function member(u)
    if u == "player" then return S.me end
    local kind, n = u:match("^(%a+)(%d+)$")
    n = tonumber(n)
    if kind == "party" and S.group == "party" and n < S.size or kind == "raid" and S.group == "raid" and n <= S.size then
        local m = S.names[u]
        if not m then
            m = kind == "raid" and n == S.myRaid and S.me or { name = "Compagnon" .. u, level = 20, player = true, friend = true, class = "MAGE", ally = true }
            S.names[u] = m
        end
        return m
    end
    if u == "pet" and S.pet or S.pets and S.pets[u] then return { name = "Familier", level = 20, friend = true, ally = true } end
end
local function U(u)
    if realType(u) ~= "string" then fail("jeton d'unité attendu, reçu " .. tostring(u), 4) end
    if u == "target" then return S.target end
    if u == "mouseover" then return S.mouse end
    if u == "focus" then return S.focusMob end
    local boss = u:match("^boss(%d)$")
    if boss then return S.bosses[tonumber(boss)] end
    return S.units[u] or member(u)
end
S.Unit = U
local function restricted()
    if OPT.identityCombat and not S.combat then return false end
    return S.place == "party" or S.place == "raid" or OPT.identityAlways or false
end
local function hid(m) return restricted() and not m.player and not m.ally end      -- identité cachée

api("UnitExists", function(u) return U(u) ~= nil end)
api("UnitName", function(u)
    local m = U(u)
    if m then return maybe(m.name, hid(m)), nil end
end, "!")
api("UnitGUID", function(u)
    local m = U(u)
    if not m then return nil end
    return maybe(m.player and "Player-1-0000" .. #m.name or ("Creature-0-1-%d-7-%d-00000%05d"):format(S.instance or 0, m.npc or 1, m.serial or 0), hid(m))
end)
api("UnitCreatureID", function(u) local m = U(u); if m and not m.player then return maybe(m.npc or 1, hid(m)) end end)
api("UnitCreatureType", function(u) local m = U(u); if m then return maybe("Humanoïde", hid(m)), maybe(7, hid(m)) end end)
api("UnitClass", function(u)
    local m = U(u)
    if m then return maybe(m.class or "WARRIOR", hid(m)), maybe(m.class or "WARRIOR", hid(m)), maybe(1, hid(m)) end
end)
-- S.people[guid] = { name, class } ; sans classe : un familier
S.people = {}
api("UnitNameFromGUID", function(guid) local p = S.people[Reveal(guid)] if p then return maybe(p.name, isSecret(guid)) end end, "!")
api("GetPlayerInfoByGUID", function(guid)
    local p, s = S.people[Reveal(guid)], isSecret(guid)
    if p and p.class then return maybe(p.class, s), maybe(p.class, s), "Humain", "Human", 2, maybe(p.name, s), "" end
end, "!")
api("C_ClassColor.GetClassColor", function(class)
    local hex = ({ MAGE = "ff3fc7eb", ROGUE = "fffff468" })[Reveal(class)]
    return hex and { GenerateHexColor = function() return maybe(hex, isSecret(class)) end } or nil
end, "clair!")
api("UnitSex", function(u) local m = U(u); if m then return maybe(2, hid(m)) end end)
api("UnitLevel", function(u) local m = U(u); return m and (m.level or 20) or 0 end)
api("UnitEffectiveLevel", function(u) local m = U(u); return m and (m.level or 20) or 0 end)
api("UnitClassification", function(u) local m = U(u); return m and m.rank or "normal" end)
api("UnitIsBossMob", function(u) local m = U(u); return m and m.boss or false end)
api("UnitIsPlayer", function(u) local m = U(u); return m and m.player or false end)
api("UnitPlayerControlled", function(u) local m = U(u); return m and (m.player or m.pet) or false end)
api("UnitFactionGroup", function() return "Alliance", "Alliance" end)
api("UnitIsTapDenied", function(u) local m = U(u); return m and m.tapped or false end)
api("UnitCanAttack", function(a, u) U(a); local m = U(u); return m ~= nil and not m.friend end)
api("UnitIsFriend", function(a, u) U(a); local m = U(u); return m ~= nil and m.friend or false end)
api("UnitReaction", function(u) local m = U(u); return m and (m.reaction or m.friend and 5 or 2) or nil end)
api("UnitAffectingCombat", function(u) local m = U(u); return maybe(m and m.combat or false, m and m.hideCombat) end)
api("UnitNameplateShowsWidgetsOnly", function(u) local m = U(u); return m and m.widgets or false end)
api("UnitIsUnit", function(a, b)
    local x, y = U(a), U(b)
    local known = a == "player" or b == "player" or a == "target" or b == "target"
    if not known and a:gsub("%d", "") ~= b:gsub("%d", "") then return end          -- jetons non comparables
    return maybe(x ~= nil and x == y, restricted() or S.hideIdentity)
end)
api("UnitHealth", function(u) local m = U(u); return maybe(m and (m.hp or 100) or 0, true) end)
api("UnitHealthMax", function(u) local m = U(u); return maybe(m and (m.maxHp or 100) or 0, m ~= nil and not m.player and not m.ally) end)
api("UnitHealthPercent", function(u, _, curve)
    local m = U(u)
    local v = m and (m.hp or 100) / (m.maxHp or 100) or 0
    return maybe(curve and curve._points and curve:_at(v) or curve and v * curve._curve or v, true)
end)
api("UnitPowerType", function(u)
    local m = U(u)
    if m then return m.powerType or (m.mana and 0 or 1), "MANA", 0, 0, 1 end
end)
api("UnitPower", function(u, t)
    local m = U(u)
    if not m then return 0 end
    if t == 0 and not m.mana then return 0 end                      -- pas de ce type de ressource : lisible
    return maybe(m.mana or 0, not m.isMe)
end)
api("UnitPowerMax", function(u) local m = U(u); return maybe(m and (m.maxMana or m.mana) or 0, m ~= nil and not m.player and not m.ally) end)
api("GetComboPoints", function() return S.target and S.combo or 0 end)
api("GetRaidTargetIndex", function(u) local m = U(u); return m and maybe(m.mark, true) or nil end)

-- un sort commence quand on le lit pour la première fois ; relu, il garde son heure de début
local function began(c) c.start = c.start or S.now return c.start end
local function duration(c, secret) return maybe({ _duration = true, start = began(c), dur = c.dur or 2 }, secret) end
local function span(c, s) return maybe(began(c) * 1000, s), maybe((began(c) + (c.dur or 2)) * 1000, s) end
api("UnitCastingInfo", function(u)
    local m = U(u)
    local c = m and m.cast
    if not c then return nil end
    local s = not m.isMe
    local from, to = span(c, s)
    return maybe(c.name, s), maybe(c.name, s), maybe(c.icon or 136, s), from, to, false, maybe("Cast-1", s),
        maybe(c.locked or false, s and not c.openLock), maybe(133, s), 1, 0
end)
api("UnitChannelInfo", function(u)
    local m = U(u)
    local c = m and m.channel
    if not c then return nil end
    local s = not m.isMe
    local from, to = span(c, s)
    return maybe(c.name, s), maybe(c.name, s), maybe(c.icon or 136, s), from, to, false,
        maybe(c.locked or false, s and not c.openLock), maybe(133, s), false, 0, 1
end)
-- Documentation : UnitCastingDuration porte SecretReturns, UnitChannelDuration non. SetTimerDuration refuse un secret.
api("UnitCastingDuration", function(u)
    local m = U(u)
    if m and m.cast and not m.cast.noDuration then return duration(m.cast, not OPT.plainCastDuration) end
end)
api("UnitChannelDuration", function(u) local m = U(u); if m and m.channel and not m.channel.noDuration then return duration(m.channel, false) end end)

local function auraOf(u, id)
    local m = U(u)
    for _, a in ipairs(m and m.auras or {}) do if a.id == id then return a end end
end
api("C_UnitAuras.GetUnitAuraInstanceIDs", function(u, filter, max, sort)
    if realType(filter) ~= "string" then fail("filtre attendu", 3) end
    if OPT.auraIds == "error" then fail("accès aux auras refusé", 3) end
    if sort ~= nil then num(sort, "tri") end
    local out, want = {}, {}
    for word in filter:gmatch("[^|]+") do
        local no, name = word:match("^(!?)([%u_]+)$")
        if not name or not (" HARMFUL HELPFUL PLAYER INCLUDE_NAME_PLATE_ONLY CROWD_CONTROL IMPORTANT DISPELLABLE "):find(" " .. name .. " ", 1, true)
            or OPT.oldFilters and (no == "!" or name == "CROWD_CONTROL") then fail("filtre inconnu : " .. word, 3) end
        want[name] = no == ""
    end
    local function keep(a)
        for name, has in pairs({ HARMFUL = not a.buff, HELPFUL = a.buff or false, PLAYER = a.mine ~= false, CROWD_CONTROL = a.cc or false, IMPORTANT = a.important or false, DISPELLABLE = a.dispel or false }) do
            if want[name] ~= nil and want[name] ~= has then return false end
        end
        return not a.buff or want.HELPFUL == true
    end
    for _, a in ipairs(U(u) and U(u).auras or {}) do
        if keep(a) and #out < (max or 40) then out[#out + 1] = maybe(a.id, OPT.auraIds == "secretIds") end
    end
    return maybe(out, OPT.auraIds == "secretTable")
end)
api("C_UnitAuras.GetAuraDataByAuraInstanceID", function(u, id)
    local a = auraOf(u, id)
    if not a then return nil end
    local s = S.combat
    return { auraInstanceID = id, icon = maybe(a.icon, s), name = maybe("Débuff", s), applications = maybe(a.stacks or 0, s), spellId = maybe(589, s),
        duration = maybe(a.dur or 10, s), expirationTime = maybe(S.now + 10, s) }
end)
api("C_UnitAuras.GetAuraDuration", function(u, id) local a = auraOf(u, id); if a then return duration(a, false) end end)
api("C_UnitAuras.GetAuraApplicationDisplayCount", function(u, id, least)
    local a = auraOf(u, id)
    if a then return maybe((a.stacks or 0) >= (least or 2) and tostring(a.stacks) or "", S.combat) end
end)
api("C_TooltipInfo.GetUnit", function(u)
    local m = U(u)
    if not m then return nil end
    local how = OPT.tooltip
    if how == "error" then fail("infobulle refusée", 3) end
    local lines = { { type = 2, leftText = maybe(m.name, how == "text" or hid(m)) } }
    for _, l in ipairs(m.tip or {}) do
        lines[#lines + 1] = { type = maybe(l.type, how == "kind"), leftText = maybe(l.text, how == "text") }
    end
    return maybe({ lines = maybe(lines, how == "lines") }, how == "data")
end)
api("C_QuestLog.UnitIsRelatedToActiveQuest", function(u) local m = U(u); return m and m.quest or false end)
local function short(n, options)
    local v = Reveal(n)
    if realType(v) ~= "number" then fail("nombre attendu", 3) end
    if options then
        if OPT.oldNumbers then fail("paliers refusés", 3) end
        for _, b in ipairs(options.breakpointData) do
            if v >= b.breakpoint then return maybe(tostring(floor(v / b.significandDivisor) / b.fractionDivisor) .. b.abbreviation, isSecret(n)) end
        end
        return maybe(tostring(v), isSecret(n))
    end
    return maybe(v >= 1000 and format("%dK", floor(v / 1000)) or tostring(v), isSecret(n))
end
api("AbbreviateNumbers", short, "!")
api("AbbreviateLargeNumbers", short, "!")

-- courbes, temps écrit par le jeu, portée des sorts
api("GetPhysicalScreenSize", function() return S.screenW or 1366, S.screenH or 768 end, "clair")
local function points(kind)
    return function()
        local c = { _points = {}, SetType = function(self, t) self._type = num(t, "SetType") end }
        function c:AddPoint(x, y) self._points[#self._points + 1] = { num(x, "AddPoint"), kind == "color" and y or num(y, "AddPoint") } end
        function c:_at(v) local out = self._points[1][2] for _, p in ipairs(self._points) do if v >= p[1] then out = p[2] end end return out end
        simFuncs[c] = true
        return c
    end
end
api("C_CurveUtil.CreateCurve", points("number"), "clair")
api("C_CurveUtil.CreateColorCurve", points("color"), "clair")
api("C_StringUtil.CreateNumericRuleFormatter", function()
    local f = { SetBreakpoints = function(self, list) if realType(list[1].threshold) ~= "number" then fail("SetBreakpoints", 3) end self._rules = list end }
    simFuncs[f] = true
    return f
end, "clair")
local function written(f, v)
    local rule
    for _, x in ipairs(f._rules) do if v >= x.threshold then rule = x end end
    if rule.step then v = floor(v / rule.step) * rule.step end
    if not rule.components then return format(rule.format, v) end
    local out = {}
    for i, c in ipairs(rule.components) do local x = v if c.div then x = x / c.div end if c.mod then x = x % c.mod end out[i] = c.step and floor(x / c.step) * c.step or x end
    return format(rule.format, unpack(out))
end
S.clocks = {}
api("C_DurationUtil.CreateDurationTextBinding", function()
    local b = { _on = true }
    simFuncs[b] = true
    S.clocks[#S.clocks + 1] = b
    local function count(name, f) b[name] = function(o, x) enter() S.nWidget = S.nWidget + 1 S.widget[name] = (S.widget[name] or 0) + 1 return leave(f(o, x)) end simFuncs[b[name]] = true end
    local function draw()
        if not b._on or not b._d or not b._fs then return end
        local left = b._d.start + b._d.dur - S.now
        b._fs._text = maybe(left <= 0 and "" or written(b._format, left), true)
        if b._curve and left > 0 then local c = b._curve:_at(left / b._d.dur) b._fs._tr, b._fs._tg, b._fs._tb = c.r, c.g, c.b end
    end
    b._draw = draw
    count("SetFormatter", function(_, f) b._format = f end) count("SetZeroDurationText", function() end) count("SetExpiredText", function() end)
    count("SetUpdateInterval", function(_, t) num(t, "SetUpdateInterval") end) count("SetFontString", function(_, fs) b._fs = fs end)
    count("SetTextColorCurve", function(_, c) b._curve = c end)
    count("SetDuration", function(_, d) if isSecret(d) or not isDuration(d) then fail("SetDuration : durée attendue", 3) end b._d = d draw() end)
    count("Enable", function() b._on = true draw() end) count("Disable", function() b._on = false end)
    return b
end, "clair")
-- livre de sorts : S.spells = { { id, harmful, range } } ; un mob est à m.distance (0 si absent)
S.spells = OPT.spells or {}
local function spellOf(id) for _, x in ipairs(S.spells) do if x.id == id then return x end end end
api("C_SpellBook.GetNumSpellBookSkillLines", function() return #S.spells > 0 and 1 or 0 end)
api("C_SpellBook.GetSpellBookSkillLineInfo", function() return { itemIndexOffset = 0, numSpellBookItems = #S.spells } end)
api("C_SpellBook.GetSpellBookItemInfo", function(i) local x = S.spells[i] return x and { itemType = x.future and 2 or 1, spellID = x.id, isPassive = false, isOffSpec = false } end)
api("C_SpellBook.IsSpellKnownOrInSpellBook", function(id) return spellOf(id) ~= nil end)
api("C_Spell.IsSpellHarmful", function(id) local x = spellOf(id) return x and x.harmful or false end)
api("C_Spell.GetSpellInfo", function(id) local x = spellOf(id) return x and { spellID = id, maxRange = x.range or 0 } end)
api("C_Spell.IsSpellInRange", function(id, u) local x, m = spellOf(id), U(u) if x and m then return (m.distance or 0) <= x.range end end)

-- menace : comme mesuré pour Not My Aggro. Par la plaque : état lisible, pourcentage secret ; par « target » : lisible.
local function threat(who, tok)
    if realType(who) ~= "string" or realType(tok) ~= "string" then fail("jeton attendu", 4) end
    local m = U(tok)
    if not m then return nil end
    return m.threat and m.threat[who], m, tok:find("^nameplate") ~= nil
end
api("UnitThreatSituation", function(who, tok)
    local t, m = threat(who, tok)
    if m and m.hideState == "all" then return Secret(0) end
    return maybe(t and t.state, m and m.hideState)
end)
api("UnitThreatLeadSituation", function(who, tok)
    local t, m = threat(who, tok)
    if not m or not m.threat then return nil end
    return maybe(t and t.lead or 3, m.hideState)
end)
api("UnitDetailedThreatSituation", function(who, tok)
    local t, m, plate = threat(who, tok)
    if not t then return end
    local h = plate or m.hideValues
    return maybe(t.state and t.state >= 2 or false, h), maybe(t.state, h or m.hideState), maybe(t.scaled or 0, h), maybe(t.scaled or 0, h), maybe(1, h)
end)
api("UnitGroupRolesAssigned", function(u) return maybe(S.roles[u] or "NONE", S.hideRoles) end)
api("GetPartyAssignment", function(_, u) return S.mainTank == u end)
api("UnitInRaid", function() return S.group == "raid" and S.myRaid or nil end)
api("IsInRaid", function() return S.group == "raid" end, "clair")
api("IsInGroup", function() return S.group ~= nil end, "clair")
api("GetNumGroupMembers", function() return S.group and S.size or 0 end, "clair")
api("IsInInstance", function() return S.place ~= "none", S.place end)
api("GetInstanceInfo", function()
    return S.zone or "Azeroth", S.place, 1, "Normal", 5, 0, false, S.instance or 0, S.size or 0, nil, false
end)

api("C_Map.GetBestMapForUnit", function(u) if U(u) then return S.map end end)
api("C_Map.GetMapInfo", function(id) return { mapID = id, name = "Carte " .. tostring(id), mapType = 3, parentMapID = 1415 } end, "clair")
api("C_TooltipInfo.GetHyperlink", function() return nil end)
api("debugprofilestop", function() return os.clock() * 1000 end, "clair")

-- Réglages GLOBAUX du jeu : ils survivent à l'addon et touchent aussi les alliés. Lire est permis, écrire est une faute.
local function setting(name)
    local f = function(what)
        if not S.game then S.settings[#S.settings + 1] = name .. "(" .. tostring(Reveal(what)) .. ")" end
        return true
    end
    simFuncs[f] = true
    return f
end
api("GetCVar", function() return "1" end, "clair") api("GetCVarBool", function() return true end, "clair")
-- portée des plaques : S.distance, plafonnée par le jeu à S.distanceMax ; l'écriture est notée comme les autres
S.distance, S.distanceMax = OPT.distance or "41", OPT.distanceMax or 60
api("C_CVar.GetCVar", function(name)
    if name == "nameplateMaxDistance" then return S.distance or nil end
    return "1"
end, "clair") api("C_CVar.GetCVarBool", function() return true end, "clair")
-- empilement : un bit par camp ; l'addon ne l'écrit que sur un clic, et le test vide alors S.settings
S.stacking = OPT.stacking or { true, false }
api("C_CVar.GetCVarBitfield", function(name, i)
    if name ~= "nameplateStackingTypes" then return nil end
    if i < 1 then fail("GetCVarBitfield : indice", 3) end
    return S.stacking[i]
end, "clair")
G.C_CVar.SetCVarBitfield = function(name, i, on)
    S.settings[#S.settings + 1] = name .. "[" .. i .. "]=" .. tostring(on)
    if name ~= "nameplateStackingTypes" or S.stacking.locked then return false end
    S.stacking[i] = on
    return true
end
simFuncs[G.C_CVar.SetCVarBitfield] = true
G.C_CVar.SetCVar = function(name, value)
    if not S.game then S.settings[#S.settings + 1] = name .. "=" .. tostring(value) end
    if name == "nameplateMaxDistance" then S.distance = tostring(math.min(tonumber(value), S.distanceMax)) end
    return true
end
simFuncs[G.C_CVar.SetCVar] = true
for _, name in ipairs({ "SetCVar", "ConsoleExec" }) do def(name, setting(name)) end
-- toute fonction qui n'est pas une lecture, même inconnue du faux client
local function writable(space)
    if not rawget(G, space) then rawset(G, space, {}) end
    setmetatable(G[space], { __index = function(_, k)
        if realType(k) == "string" and not k:find("^Get") and not k:find("^Is") and not k:find("^Can") then return setting(space .. "." .. k) end
    end })
end
writable("C_CVar") writable("C_NamePlate") writable("C_NamePlateManager")

-- addons chargés
local ADDONS = { "PaperPlates", "PaperPlates_Options" }
for name in pairs(OPT.addons) do ADDONS[#ADDONS + 1] = name end
S.loaded = {}
for name, v in pairs(OPT.addons) do if v then S.loaded[name] = true end end
api("C_AddOns.IsAddOnLoaded", function(n) local v = S.loaded[n] or false; return v, v end, "clair")
api("C_AddOns.GetNumAddOns", function() return #ADDONS end, "clair")
api("C_AddOns.GetAddOnInfo", function(i) local n = ADDONS[i] or i; return n, n, "", true, nil, "INSECURE" end, "clair")
api("C_AddOns.GetAddOnMetadata", function(_, k) return k == "Version" and "0.1.0" or "" end, "clair")

-- ------------------------------------------------------------ plaques, comme Blizzard_NamePlates
local bases, freeBases, freeUF, ufs = {}, {}, {}, {}
S.bases, S.unitFrames = bases, ufs
local UF_ONCE = { "VARIABLES_LOADED", "CVAR_UPDATE", "PLAYER_ENTERING_WORLD", "UPDATE_MOUSEOVER_UNIT", "PLAYER_LEVEL_UP" }   -- OnLoad : une seule fois
local UF_UNIT = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_NAME_UPDATE", "UNIT_AURA", "UNIT_THREAT_LIST_UPDATE",
    "UNIT_LEVEL", "UNIT_FLAGS", "UNIT_FACTION" }
local CASTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }
-- zone cliquable et pièces de NamePlateUnitFrameTemplate utiles ici
local function newUnitFrame()
    local uf = New("Button", nil, nil, true)
    uf._protected = OPT.protectUF or false
    local box = New("Frame", nil, uf, true)
    local bar = New("StatusBar", nil, box, true)
    box._f.healthBar, uf._f.HealthBarsContainer, uf._f.healthBar = bar, box, bar
    IMPL.SetAllPoints(box) IMPL.SetPoint(bar, "CENTER") bar._w, bar._h = 110, 12
    local casts = New("Frame", nil, uf, true)
    casts._f.castBar = New("StatusBar", nil, casts, true)
    uf._f.CastBarsContainer = casts
    uf._f.AurasFrame = New("Frame", nil, uf, true)
    uf._f.name = New("FontString", nil, uf, true)
    uf._f.selectionHighlight = New("Texture", nil, uf, true) uf._f.selectionHighlight._alpha = 0.25   -- ignoreParentAlpha dans le XML
    for _, e in ipairs(UF_ONCE) do listen(uf, e, true) end
    ufs[#ufs + 1] = uf
    return uf
end
local function newBase()
    local p = New("NamePlate", nil, G.WorldFrame, true)
    local n = #bases
    p._root = { 200 + (n % 8) * 200, 200 + floor(n / 8) * 120, 330 + (n % 8) * 200, 240 + floor(n / 8) * 120 }
    bases[#bases + 1] = p
    return p
end
-- Zone cliquable : libre hors combat, et au moment où la plaque reçoit un mob. En combat : refusée.
local function canHit(p) return not S.combat or p._fresh == S.now end
function IMPL.CanChangeHitTestPoints(p) return canHit(p) end
local function hit(p, region)
    if not canHit(p) then fail("zone cliquable : refusée en combat", 3) end
    p._hit = region
end
function IMPL.SetAllHitTestPoints(p, region)
    if realType(region) ~= "table" or not rawget(region, "_kind") then fail("SetAllHitTestPoints : cadre attendu", 3) end
    hit(p, region)
end
function IMPL.SetHitTestPoints(p, t) hit(p, t) end
function IMPL.ClearAllHitTestPoints(p) hit(p, nil) end
function IMPL.GetHitTestPoints() return {} end
function IMPL.SetStackingBoundsFrame(p, frame)
    if realType(frame) ~= "table" or not rawget(frame, "_kind") then fail("SetStackingBoundsFrame : cadre attendu", 3) end
    if frame ~= p and #frame._regions == 0 then return end      -- vu en jeu le 2026-12-25 : un cadre sans contenu est ignoré, sans erreur
    p._stack = frame
end
local function blizzAdd(p, token)
    p._fresh = S.now
    if p._forbidden then return end
    local uf = table.remove(freeUF) or newUnitFrame()
    p._f.UnitFrame = uf
    IMPL.SetParent(uf, p)
    IMPL.SetAllPoints(uf, p)
    p._f.unitToken = token
    uf._f.unit = token
    p._hit = uf._f.HealthBarsContainer._f.healthBar             -- Blizzard repose sa zone à chaque nouveau mob
    if not OPT.noUF then
        for _, e in ipairs(UF_UNIT) do listen(uf, e, token) end
        for _, e in ipairs(CASTS) do listen(uf._f.CastBarsContainer._f.castBar, e, token) end
        listen(uf, "PLAYER_TARGET_CHANGED", true)
    end
    show(uf, true)
end
local function blizzRemove(p)
    p._f.unitToken = nil
    local uf = p._f.UnitFrame
    if not uf then return end
    for _, e in ipairs(UF_UNIT) do deaf(uf, e) end
    for _, e in ipairs(CASTS) do deaf(uf._f.CastBarsContainer._f.castBar, e) end
    uf._f.unit = nil
    show(uf, false)
    IMPL.ClearAllPoints(uf)
    p._f.UnitFrame = nil
    freeUF[#freeUF + 1] = uf
end
api("C_NamePlate.GetNamePlateForUnit", function(u, forbidden)
    if realType(u) ~= "string" then fail("jeton attendu", 3) end
    local m = u == "target" and S.target or u == "mouseover" and S.mouse or u == "focus" and S.focusMob or u:find("^boss%d$") and U(u)
    local token = m and m.token or u
    local p = S.plates[token]
    if p and p._forbidden and not forbidden and not S.showForbidden then return nil end
    return p
end, "clair")
api("C_NamePlate.GetNamePlates", function()
    local t = {}
    for i = 1, #bases do if S.plates[bases[i]._token or 0] == bases[i] and not bases[i]._forbidden then t[#t + 1] = bases[i] end end
    return t
end, "clair")

local function sim(f, ...)
    enter()
    local before = S.game
    S.game = true
    local r = f(...)
    S.game = before
    return leave(r)
end
local function both(event, token, game)
    if event == "NAME_PLATE_UNIT_ADDED" then S.plates[token]._fresh = S.now end
    if OPT.addonFirst then dispatch(event, token) sim(game) else sim(game) dispatch(event, token) end
end
local nMob = 0
-- o : { token, plate, forbidden, silent } ; renvoie le jeton
function S.Add(mob, o)
    o = o or {}
    nMob = nMob + 1
    mob.serial = nMob
    local token = o.token
    if not token then
        local i = 1
        while S.units["nameplate" .. i] do i = i + 1 end
        token = "nameplate" .. i
    end
    local p = o.plate
    if p then
        for i = #freeBases, 1, -1 do if freeBases[i] == p then table.remove(freeBases, i) end end
    elseif o.forbidden then
        p = sim(newBase); p._forbidden = true
    else
        p = table.remove(freeBases, 1) or sim(newBase)
    end
    mob.token = token
    S.units[token], S.plates[token] = mob, p
    p._token = token
    if o.forbidden and not o.plainEvent then dispatch("FORBIDDEN_NAME_PLATE_UNIT_ADDED", token) return token, p end
    both("NAME_PLATE_UNIT_ADDED", token, function() blizzAdd(p, token) end)
    return token, p
end
-- silent : l'addon ne reçoit pas REMOVED
function S.Remove(token, silent)
    local p, mob = S.plates[token], S.units[token]
    if silent then sim(blizzRemove, p) else both("NAME_PLATE_UNIT_REMOVED", token, function() blizzRemove(p) end) end
    S.units[token], S.plates[token] = nil, nil
    mob.token = nil
    p._token = nil
    freeBases[#freeBases + 1] = p
    if S.target == mob and not mob.stay then S.target = nil dispatch("PLAYER_TARGET_CHANGED") end
end
-- Le jeton passe sur une autre plaque, sans REMOVED (le jeu a tout refait en une fois)
function S.Move(token)
    local mob, old = S.units[token], S.plates[token]
    sim(blizzRemove, old)
    old._token = nil
    S.units[token], S.plates[token] = nil, nil
    local _, p = S.Add(mob, { token = token, plate = sim(newBase) })
    freeBases[#freeBases + 1] = old
    return p
end

-- ------------------------------------------------------------ déroulement
S.Fire = dispatch
function S.UnitEvent(token, event, ...)
    if event:find("^UNIT_SPELLCAST") and not event:find("INTERRUPTIBLE") then
        dispatch(event, token, maybe("Cast-1", true), maybe(133, true), ...)      -- ... : qui l'a coupé
    else
        dispatch(event, token, ...)
    end
end
function S.Step(dt)
    S.now = S.now + dt
    local list = S.timers
    if #list > 0 then
        local due, keep = {}, {}
        for i = 1, #list do
            local x = list[i]
            if x.dead then
            elseif S.now >= x.at - 1e-9 then due[#due + 1] = x
            else keep[#keep + 1] = x end
        end
        S.timers = keep
        for i = 1, #due do
            local x = due[i]
            if not x.dead then
                if x.every then
                    if x.left then x.left = x.left - 1 end
                    if x.left == 0 then x.dead = true else x.at = S.now + x.every; S.timers[#S.timers + 1] = x end
                end
                callAddon("C_Timer", x.f, x)
            end
        end
    end
    for _, b in ipairs(S.clocks) do b._draw() end
    local ups = S.updaters
    for i = #ups, 1, -1 do
        local o = ups[i]
        if o and visible(o) then
            S.nUpdates = S.nUpdates + 1
            callAddon("OnUpdate", o._scripts.OnUpdate, o, dt)
        end
    end
end
function S.Advance(t, step)
    step = step or 0.05
    for _ = 1, floor(t / step + 0.5) do S.Step(step) end
end
function S.Target(token)
    S.target = token and (realType(token) == "table" and token or S.units[token]) or nil
    dispatch("PLAYER_TARGET_CHANGED")
end
function S.Combat(on) S.combat = on; dispatch(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end
function S.Group(kind, size, roles, me)
    S.group, S.size, S.roles, S.myRaid, S.names = kind, size or 0, roles or {}, me, {}
    dispatch("GROUP_ROSTER_UPDATE")
end
function S.Place(kind, id, zone)
    S.place, S.instance, S.zone = kind, id, zone
    dispatch("PLAYER_ENTERING_WORLD", false, false)
end
function S.ResetCounters()
    S.calls, S.widget, S.events, S.scripts, S.alloc, S.allocN = {}, {}, {}, {}, {}, {}
    S.nCalls, S.nWidget, S.nEvents, S.nUpdates = 0, 0, 0, 0
end

-- ------------------------------------------------------------ chargement des addons
-- L'addon voit _G à travers une table : chaque global écrit, ou lu alors qu'il n'existe pas, est noté.
local NOT_WOW = { io = true, os = true, require = true, dofile = true, loadfile = true, package = true, python = true, debug = true,
    ROOT = true, ENGINE = true, Sim = true, eq = true, Test = true, Bug = true, LoadAddonFile = true, jit = true, module = true, ffi = true }
local env = setmetatable({}, {
    __index = function(_, k)
        local v = rawget(G, k)
        if v == nil or NOT_WOW[k] then
            S.missing[k] = true
            return nil
        end
        S.reads[k] = true
        return v
    end,
    __newindex = function(_, k, v)
        S.writes[k] = true
        rawset(G, k, v)
    end,
})
rawset(env, "_G", env)
simFuncs[env] = true
S.env = env
function S.LoadFile(rel, ns)
    local f, err = loadfile(ROOT .. "/" .. rel)
    if not f then error(err, 0) end
    setfenv(f, env)
    return f(rel:match("^[^/]+"), ns)
end
local function readToc(addon)
    local out, fh = {}, io.open(ROOT .. "/" .. addon .. "/" .. addon .. ".toc", "r")
    if not fh then return nil end
    for line in fh:lines() do
        line = line:gsub("\r", ""):gsub("\239\187\191", ""):gsub("%s+$", "")
        if line ~= "" and not line:find("^#") and not line:find("%.xml$") then out[#out + 1] = addon .. "/" .. line:gsub("\\", "/") end
    end
    fh:close()
    return out
end
S.HasAddon = function(addon) return readToc(addon) ~= nil end
api("C_AddOns.LoadAddOn", function(addon)
    if S.loaded[addon] then return true end
    if OPT.fakeOptions and addon == "PaperPlates_Options" then
        S.asked, S.loaded[addon] = {}, true
        S.ns.Options = {}
        for _, name in ipairs({ "Toggle", "Open", "Welcome", "Edit", "OpenMob", "ShowText" }) do
            S.ns.Options[name] = function(_, a, b) S.asked[#S.asked + 1] = { name, a, b } end
        end
        return true
    end
    local files = not S.noOptions and readToc(addon)
    if not files then return nil, "MISSING" end
    local ns, d = {}, depth
    depth = 0
    for i = 1, #files do
        local ok, e = pcall(S.LoadFile, files[i], ns)
        if not ok then S.errors[#S.errors + 1] = tostring(e) end
        depth = 0
    end
    S.loaded[addon] = true
    dispatch("ADDON_LOADED", addon, false)
    depth = d
    return true
end, "clair")

-- Charge le noyau dans l'ordre de son .toc et ouvre la session
function S.Load(db, char)
    G.PaperPlatesDB, G.PaperPlatesCharDB = db, char
    local ns = {}
    for _, rel in ipairs(readToc("PaperPlates")) do S.LoadFile(rel, ns) end
    S.ns, S.A = ns, ns.A
    -- toute phrase affichée en anglais doit avoir sa traduction
    local mt = getmetatable(ns.L)
    local old = mt.__index
    mt.__index = function(t, k)
        if ns.lang == "en" and ns.L_EN[k] == nil then S.missingL[k] = true end
        return old(t, k)
    end
    return ns
end
function S.Login(db, char)
    if not OPT.firstRun then                      -- sans cela l'accueil s'ouvre après 4 s et charge PaperPlates_Options
        -- la plupart des tests parlent de la plaque Carré d'avant la 0.4 (tout y est allumé) ; fresh : ce que reçoit vraiment un joueur neuf
        if db == nil then db = OPT.fresh and {} or { version = 5, profiles = { Default = { style = "square", elements = {} } } } end
        if realType(db) == "table" and db.picked == nil then db.picked = true end
    end
    local ns = S.Load(db, char)
    S.loaded.PaperPlates = true
    dispatch("ADDON_LOADED", "PaperPlates", false)
    dispatch("PLAYER_LOGIN")
    dispatch("PLAYER_ENTERING_WORLD", true, false)
    S.Step(0.02)
    return ns
end
-- Les réglages d'origine de la 0.3 : mana, quête, bande d'aggro, voile... tout ce que les styles d'aujourd'hui laissent éteint
function S.Old(style)
    local A = S.ns.A
    A.cfg = S.ns.Styles:Old(style)
    A.db.profiles[A.char.profile] = A.cfg
    A:SettingsChanged()
end
function S.Slash(t) callAddon("/pp " .. tostring(t), G.SlashCmdList.PAPERPLATES, t) end

-- ------------------------------------------------------------ regards pour les tests (sans compter d'appels)
function S.W(token)
    local w
    S.ns.Engine:ForEach(function(u, x) if u == token then w = x end end)
    return w
end
function S.Text(fs) return fs and fs._text and tostring(Reveal(fs._text)) or "" end
function S.Visible(o) return o ~= nil and visible(o) and effAlpha(o) > 0 end
function S.Color(o)                                -- couleur vue : barre, texte ou texture, arrondie
    local r, g, b
    if o._kind == "FontString" then r, g, b = o._tr or 1, o._tg or 1, o._tb or 1 else
        if o._bar then o = o._bar end
        r, g, b = o._r, o._g, o._b
    end
    return format("%.2f %.2f %.2f", Reveal(r), Reveal(g), Reveal(b))
end
S.Fill = fill
function S.RGB(c) return format("%.2f %.2f %.2f", c[1], c[2], c[3]) end    -- une couleur de réglage, écrite comme S.Color
S.STYLES = { "simple", "square", "column", "block", "clean", "forge" }
-- Rectangle vu par le joueur : gauche, bas, droite, haut ; nil si invisible. Texte : la place des lettres, pas du cadre.
function S.Box(o)
    if not S.Visible(o) then return nil end
    local l, b, r, t = rect(o)
    if l and o._kind == "FontString" then
        local w = math.min(r - l, textWidth(o) * effScale(o))
        if w <= 0 then return nil end
        if o._justify == "RIGHT" then l = r - w elseif o._justify == "LEFT" then r = l + w
        else l = (l + r - w) / 2 r = l + w end
    end
    return l, b, r, t
end
function S.UF(token) return S.plates[token]._f.UnitFrame end
-- la plaque du jeu est-elle visible pour le joueur ?
function S.GameShown(token) return S.Visible(S.UF(token)) end
-- la nôtre ?
function S.OursShown(token) local w = S.W(token); return w ~= nil and S.Visible(w) end
function S.ChatHas(t) for i = 1, #S.chat do if S.chat[i]:find(t, 1, true) then return true end end return false end
function S.Buttons(root)                           -- boutons visibles sous un cadre (éditeur)
    local out = {}
    local function walk(o)
        if not o._shown then return end
        if (o._kind == "Button" or o._kind == "CheckButton") and o._scripts and o._scripts.OnClick then out[#out + 1] = o end
        for i = 1, #o._kids do walk(o._kids[i]) end
    end
    walk(root)
    return out
end
function S.UserClick(o, button) if visible(o) then enter() IMPL.Click(o, button) leave() end end
function S.UserType(o, t)                          -- le joueur tape un texte
    enter()
    text(o, t)
    script(o, "OnTextChanged", true)
    leave()
end
function S.UserSlide(o, v) enter() IMPL["Slider.SetValue"](o, v) leave() end

-- Fouille : aucun secret gardé dans ns, les bases, les cadres de l'addon, ni les variables locales de ses fonctions.
-- Exception connue : `reading.value` du moteur, l'unique lecture partagée (jamais comparée).
function S.FindSecret()
    local seen = {}
    local function walk(v, path)
        if isSecret(v) then return not path:find("reading%.value$") and path or nil end
        local t = realType(v)
        if t ~= "table" and t ~= "function" or seen[v] or simFuncs[v] or v == G or v == S or v == OPT then return nil end
        seen[v] = true
        if t == "function" then
            for i = 1, 80 do
                local n, u = debug.getupvalue(v, i)
                if not n then break end
                local hit = walk(u, path .. ">" .. n)
                if hit then return hit end
            end
            return nil
        end
        local frame = rawget(v, "_kind")
        if frame and v._scripts then
            for n, f in pairs(v._scripts) do
                local hit = walk(f, path .. ":" .. n)
                if hit then return hit end
            end
        end
        for k, x in next, v do
            if isSecret(k) then return path .. "[clé secrète]" end
            if not (frame and realType(k) == "string" and k:sub(1, 1) == "_") then
                local hit = walk(x, path .. "." .. tostring(k))
                if hit then return hit end
            end
        end
    end
    return walk(S.ns, "ns") or walk(rawget(G, "PaperPlatesDB"), "PaperPlatesDB") or walk(rawget(G, "PaperPlatesCharDB"), "PaperPlatesCharDB")
        or walk(rawget(G, "PaperPlates_API"), "PaperPlates_API")
end

-- globaux que l'addon a le droit d'écrire, et ceux qu'il peut chercher sans qu'ils existent
local function mayWrite(k)
    return k:find("^PaperPlates") or k:find("^BINDING_") or k:find("^SLASH_PAPERPLATES%d$")
end
local MAY_MISS = set("PaperPlatesDB PaperPlatesCharDB NotMyAggroDB ElvUI GetLibQuestieDB")
-- Contrôle général, appelé à la fin de chaque test : renvoie la première faute, ou nil
function S.Check()
    if not S.ns then return nil end
    if not S.allowError and S.errors[1] then return #S.errors .. " erreur(s) Lua, la première : " .. S.errors[1] end
    if S.blocked[1] then return "action interdite en combat : " .. S.blocked[1] end
    if S.tainted[1] and not OPT.parentScripts then
        return #S.tainted .. " script(s) d'affichage de Blizzard lancé(s) par l'addon, le premier : " .. S.tainted[1]
    end
    if S.settings[1] then return "réglage global du jeu écrit par l'addon : " .. S.settings[1] end
    for k in pairs(S.writes) do if not mayWrite(k) then return "variable globale écrite par accident : " .. tostring(k) end end
    for k in pairs(S.missing) do
        local optional = MAY_MISS[k] or S.allowMissing[k] or next(OPT.absent) or OPT.noSecrets and k == "issecretvalue"
        if not optional then return "variable globale lue mais inconnue : " .. tostring(k) end
    end
    for k in pairs(S.missingL) do return "sans traduction anglaise : " .. tostring(k) end
    local leak = S.FindSecret()
    if leak then return "valeur secrète gardée dans " .. leak end
end
return S
