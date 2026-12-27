--[[
	Aetheris/Popups/ColorPickerPopUp.luau

	Modal colour picker with a saturation/value square, hue and alpha bars,
	hex and RGB fields, presets and recents. Alpha is passed beside the
	colour as 0-255, so OnConfirm receives both.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local LayoutBatch = require("../Utils/LayoutBatch")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local Constants = require("../Constants")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ColorPickerPopUp = {}
ColorPickerPopUp.__index = ColorPickerPopUp

local function clamp(v, min, max)
	return math.max(min, math.min(max, v))
end

local CORNER_SHELL = 20
local CORNER_CARD = 10
local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_PRIMARY = Color3.fromRGB(13, 44, 177)

local POPUP_WIDTH = 360
local SIDE_PAD = 12
local HEADER_TILE = 30
local HEADER_TOP = 10
local HEADER_TITLE_X = SIDE_PAD + HEADER_TILE + 9
local BODY_TOP = 58
local LEFT_WIDTH = 172
local COLUMN_GAP = 10
local RIGHT_X = SIDE_PAD + LEFT_WIDTH + COLUMN_GAP
local RIGHT_WIDTH = POPUP_WIDTH - SIDE_PAD - RIGHT_X
local SQUARE_HEIGHT = 140
local BAR_HEIGHT = 13
local HUE_TOP = BODY_TOP + SQUARE_HEIGHT + 7
local HUE_BAR_TOP = HUE_TOP + 15
local ALPHA_TOP = HUE_BAR_TOP + BAR_HEIGHT + 7
local ALPHA_BAR_TOP = ALPHA_TOP + 15
local ALPHA_KNOB_Y = ALPHA_BAR_TOP + BAR_HEIGHT / 2
local HEX_HEIGHT = 32
local CHANNEL_TOP = BODY_TOP + HEX_HEIGHT + 7
local CHANNEL_BOX_TOP = CHANNEL_TOP + 15
local CHANNEL_WIDTH = 46
local CHANNEL_GAP = 8
local CHANNEL_HEIGHT = 22
local SWATCH_CELL = 25
local SWATCH_GAP = 6
local SWATCH_GRID_WIDTH = 4 * SWATCH_CELL + 3 * SWATCH_GAP
local SWATCH_GRID_HEIGHT = 2 * SWATCH_CELL + SWATCH_GAP
local PRESETS_TOP = CHANNEL_BOX_TOP + CHANNEL_HEIGHT + 9
local PRESETS_GRID_TOP = PRESETS_TOP + 15
local RECENT_TOP = PRESETS_GRID_TOP + SWATCH_GRID_HEIGHT + 7
local RECENT_GRID_TOP = RECENT_TOP + 15
local FOOTER_DIVIDER_Y = RECENT_GRID_TOP + SWATCH_GRID_HEIGHT + 10
local FOOTER_TOP = FOOTER_DIVIDER_Y + 10
local FOOTER_HEIGHT = 30
local POPUP_HEIGHT = FOOTER_TOP + FOOTER_HEIGHT + SIDE_PAD
local BUTTON_WIDTH = 92
local BUTTON_HEIGHT = 30
local BUTTON_GAP = 7
local WELL_SIZE = 22
local WELL_X = SIDE_PAD
local ARROW_SIZE = 11
local ARROW_X = WELL_X + WELL_SIZE + 3
local NEW_WELL_X = ARROW_X + ARROW_SIZE + 3

local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local SQUARE_SHADOW_BLUR = 16
local SQUARE_SHADOW_OFFSET_Y = 4
local SQUARE_SHADOW_REST = 0.5
local CONFIRM_BLUR_REST = 22
local CONFIRM_BLUR_HOVER = 32
local CONFIRM_GLOW_REST = 0.84
local CONFIRM_GLOW_HOVER = 0.32
local CANCEL_BG_REST = 0.25
local CANCEL_BG_HOVER = 0.1
local DIVIDER_REST = 0.86
local FIELD_BG_REST = 0.35
local FIELD_BG_BRIGHT = 0.08
local HANDLE_SIZE = 13
local HANDLE_RING_SIZE = 9
local HANDLE_DOT_SIZE = 6
local HANDLE_RING_COLOR = Color3.fromRGB(18, 18, 20)

local CHECKER_TONE = 0.22
local RECENT_LIMIT = 8
local ALPHA_MAX = 255
local GLIDE_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local PRESETS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(160, 160, 168),
	Color3.fromRGB(72, 72, 78),
	Color3.fromRGB(0, 0, 0),
	Color3.fromRGB(255, 92, 92),
	Color3.fromRGB(255, 159, 67),
	Color3.fromRGB(76, 217, 123),
	Color3.fromRGB(91, 140, 255),
}

local RECENT = {}

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

local function isDark(color)
	return luminance(color) < 0.5
end

local function contrastInk(color)
	if isDark(color) then
		return Color3.fromRGB(250, 250, 252)
	end
	return Color3.fromRGB(18, 18, 20)
end

local function accentText(color, onDark)
	if onDark then
		local h, s, v = color:ToHSV()
		return Color3.fromHSV(h, math.min(s, 0.72), math.max(v, 0.95))
	end
	return color:Lerp(Color3.new(0, 0, 0), 0.25)
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.42):Lerp(Color3.new(0, 0, 0), 0.32)
	end
	return base:Lerp(tint, 0.2)
end

local function themeBase(theme)
	return (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
end

local function themeText(theme)
	return (theme and (theme.PopupTextColor or theme.TitleTextColor)) or FALLBACK_TEXT
end

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function themePrimary(theme)
	return (theme and (theme.PrimaryColor or theme.AccentColor)) or FALLBACK_PRIMARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function captionTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) + 0.25, 0.3, 0.65)
end

local function cancelTextTransparency(theme)
	return math.clamp(titleTransparency(theme) + 0.1, 0.15, 0.4)
end

-- A vertical glass sheen: white multiply at the top, a slightly deeper bottom.
local function stampGlassGradient(gradient, theme)
	local base = themeBase(theme)
	local bottom = if isDark(base) then 0.82 else 0.94
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function stampHeaderTile(tile, glyph, t)
	local tint = themeAccent(t)
	local base = themeBase(t)
	tile.BackgroundColor3 = tileFill(tint, base)
	glyph.ImageColor3 = accentText(tint, isDark(base))
end

local function fieldFill(theme, bright)
	local neutral = (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
	if not bright then
		return neutral, FIELD_BG_REST
	end
	return neutral:Lerp(themePrimary(theme), 0.5), FIELD_BG_BRIGHT
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function formatHex(color)
	local r = math.floor(color.R * 255 + 0.5)
	local g = math.floor(color.G * 255 + 0.5)
	local b = math.floor(color.B * 255 + 0.5)
	return string.format("#%02X%02X%02X", r, g, b)
end

local function parseHex(text)
	if type(text) ~= "string" then
		return nil
	end
	local hex = string.upper((text:gsub("[%s#]", "")))
	if #hex == 3 or #hex == 4 then
		hex = hex:gsub(".", "%0%0")
	end
	if (#hex ~= 6 and #hex ~= 8) or not hex:match("^%x+$") then
		return nil
	end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if not r or not g or not b then
		return nil
	end
	local alpha = nil
	if #hex == 8 then
		alpha = tonumber(hex:sub(7, 8), 16)
	end
	return Color3.fromRGB(r, g, b), alpha
end

local function newChecker(parent, cols, rows)
	local tiles = {}
	for row = 0, rows - 1 do
		for col = 0, cols - 1 do
			local tile = Instance.new("Frame")
			tile.Name = UUID.Static("CheckerTile")
			tile.BorderSizePixel = 0
			tile.Size = UDim2.fromScale(1 / cols, 1 / rows)
			tile.Position = UDim2.fromScale(col / cols, row / rows)
			tile.Parent = parent
			tiles[#tiles + 1] = { Tile = tile, Even = ((col + row) % 2 == 0) }
		end
	end
	return tiles
end

local function stampChecker(tiles, theme)
	local base = (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
	local light = base:Lerp(Color3.new(1, 1, 1), CHECKER_TONE)
	for _, record in ipairs(tiles) do
		record.Tile.BackgroundColor3 = if record.Even then base else light
	end
end

local function rememberColor(color)
	for i = #RECENT, 1, -1 do
		if RECENT[i] == color then
			table.remove(RECENT, i)
		end
	end
	table.insert(RECENT, 1, color)
	while #RECENT > RECENT_LIMIT do
		table.remove(RECENT)
	end
end

function ColorPickerPopUp.new(parent, Settings, cleanupCallback)
	Settings = Settings or {}
	local theme = ThemeManager.GetTheme(Settings.Theme)
	local base = themeBase(theme)
	local text = themeText(theme)
	local accent = themeAccent(theme)
	local primary = themePrimary(theme)
	local neutral = (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
	local self = setmetatable({}, ColorPickerPopUp)
	self._theme = theme
	self._parent = parent

	-- The shell follows the popup layer (0.611 width, 320-368 px); the right column keeps
	-- its 154 px and the left colour square takes the remaining width.
	local popupWidth = POPUP_WIDTH
	local leftWidth = LEFT_WIDTH
	local rightX = RIGHT_X

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("ColorPickerPopup")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = base
	popup.BackgroundTransparency = (theme and theme.PopupBackgroundTransparency) or 0.07
	PopupSurface.FitShell(popup)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 12
	popup.Parent = parent

	local texts = {}
	local captionLabels = {}
	local checkers = {}
	local fields = {}

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.fromRGB(0, 0, 0)
	shadow.Transparency = 1
	shadow.Parent = popup
	addCorner(popup, UDim.new(0, CORNER_SHELL))

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("Aura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = accent
	aura.BackgroundTransparency = 0
	aura.Size = UDim2.fromScale(1, 1)
	aura.Position = UDim2.fromOffset(0, 0)
	aura.ZIndex = 12
	aura.Parent = popup
	addCorner(aura, UDim.new(0, CORNER_SHELL))
	local auraGradient = Instance.new("UIGradient")
	auraGradient.Rotation = 35
	auraGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.78),
		NumberSequenceKeypoint.new(0.25, 0.94),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	auraGradient.Parent = aura

	local content = Instance.new("Frame")
	content.Name = UUID.Static("Content")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.new(1, 0, 0, POPUP_HEIGHT)
	content.Position = UDim2.fromOffset(0, 0)
	content.ZIndex = 13
	content.Parent = popup

	local headTile = Instance.new("Frame")
	headTile.Name = UUID.Static("HeaderTile")
	headTile.BorderSizePixel = 0
	headTile.Size = UDim2.fromOffset(HEADER_TILE, HEADER_TILE)
	headTile.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TOP)
	headTile.Parent = content
	addCorner(headTile, UDim.new(1, 0))
	local tileSheen = Instance.new("UIGradient")
	tileSheen.Rotation = 90
	tileSheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(0.82, 0.82, 0.82)),
	})
	tileSheen.Parent = headTile
	local headGlyph = Instance.new("ImageLabel")
	headGlyph.Name = UUID.Static("HeaderGlyph")
	headGlyph.BorderSizePixel = 0
	headGlyph.BackgroundTransparency = 1
	headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	headGlyph.Position = UDim2.fromScale(0.5, 0.5)
	headGlyph.Size = UDim2.fromOffset(14, 14)
	IconProvider.Apply(headGlyph, "palette", "droplet")
	headGlyph.Parent = headTile
	stampHeaderTile(headTile, headGlyph, theme)

	local header = Instance.new("TextLabel")
	header.Name = UUID.Static("Header")
	header.BorderSizePixel = 0
	header.BackgroundTransparency = 1
	header.TextSize = 14
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextYAlignment = Enum.TextYAlignment.Center
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.TextTransparency = titleTransparency(theme)
	header.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	header.TextColor3 = text
	header.Size = UDim2.new(1, -(HEADER_TITLE_X + SIDE_PAD), 0, HEADER_TILE)
	header.Position = UDim2.fromOffset(HEADER_TITLE_X, HEADER_TOP)
	header.Parent = content
	header.Text = "Color Picker"
	texts[#texts + 1] = header

	local colorSquare = Instance.new("TextButton")
	colorSquare.Name = UUID.Static("ColorSquare")
	colorSquare.AutoButtonColor = false
	colorSquare.BorderSizePixel = 0
	colorSquare.BackgroundTransparency = 0
	colorSquare.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	colorSquare.Text = ""
	colorSquare.Size = UDim2.fromOffset(leftWidth, SQUARE_HEIGHT)
	colorSquare.Position = UDim2.fromOffset(SIDE_PAD, BODY_TOP)
	colorSquare.Parent = content
	addCorner(colorSquare, UDim.new(0, CORNER_CARD))
	local squareShadow = Instance.new("UIShadow")
	squareShadow.BlurRadius = UDim.new(0, SQUARE_SHADOW_BLUR)
	squareShadow.Offset = UDim2.fromOffset(0, SQUARE_SHADOW_OFFSET_Y)
	squareShadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor))
		or Color3.fromRGB(0, 0, 0)
	squareShadow.Transparency = 1
	squareShadow.Parent = colorSquare
	local satOverlay = Instance.new("Frame")
	satOverlay.Name = UUID.Static("SaturationOverlay")
	satOverlay.BorderSizePixel = 0
	satOverlay.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
	satOverlay.Size = UDim2.fromScale(1, 1)
	satOverlay.Parent = colorSquare
	addCorner(satOverlay, UDim.new(0, CORNER_CARD))
	local satGradient = Instance.new("UIGradient")
	satGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.000, 1),
		NumberSequenceKeypoint.new(1.000, 0),
	})
	satGradient.Parent = satOverlay
	local valOverlay = Instance.new("Frame")
	valOverlay.Name = UUID.Static("ValueOverlay")
	valOverlay.BorderSizePixel = 0
	valOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	valOverlay.Size = UDim2.fromScale(1, 1)
	valOverlay.Parent = colorSquare
	addCorner(valOverlay, UDim.new(0, CORNER_CARD))
	local valGradient = Instance.new("UIGradient")
	valGradient.Rotation = 90
	valGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.000, 1),
		NumberSequenceKeypoint.new(1.000, 0),
	})
	valGradient.Parent = valOverlay

	local target = Instance.new("Frame")
	target.Name = UUID.Static("Target")
	target.BorderSizePixel = 0
	target.BackgroundColor3 = HANDLE_RING_COLOR
	target.AnchorPoint = Vector2.new(0.5, 0.5)
	target.Size = UDim2.fromOffset(HANDLE_SIZE, HANDLE_SIZE)
	target.Position = UDim2.fromScale(0.5, 0.5)
	target.Parent = colorSquare
	addCorner(target, UDim.new(1, 0))
	local targetRing = Instance.new("Frame")
	targetRing.Name = UUID.Static("TargetRing")
	targetRing.BorderSizePixel = 0
	targetRing.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	targetRing.AnchorPoint = Vector2.new(0.5, 0.5)
	targetRing.Position = UDim2.fromScale(0.5, 0.5)
	targetRing.Size = UDim2.fromOffset(HANDLE_RING_SIZE, HANDLE_RING_SIZE)
	targetRing.Parent = target
	addCorner(targetRing, UDim.new(1, 0))
	local targetDot = Instance.new("Frame")
	targetDot.Name = UUID.Static("TargetDot")
	targetDot.BorderSizePixel = 0
	targetDot.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
	targetDot.AnchorPoint = Vector2.new(0.5, 0.5)
	targetDot.Position = UDim2.fromScale(0.5, 0.5)
	targetDot.Size = UDim2.fromOffset(HANDLE_DOT_SIZE, HANDLE_DOT_SIZE)
	targetDot.Parent = targetRing
	addCorner(targetDot, UDim.new(1, 0))

	local function newCaption(caption, x, y, width, alignment)
		local label = Instance.new("TextLabel")
		label.Name = UUID.Static("RowLabel")
		label.BorderSizePixel = 0
		label.BackgroundTransparency = 1
		label.TextSize = 12
		label.FontFace = Constants.Font(Enum.FontWeight.Medium)
		label.TextColor3 = text
		label.TextTransparency = captionTransparency(theme)
		label.TextXAlignment = alignment or Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Size = UDim2.fromOffset(width, 14)
		label.Position = UDim2.fromOffset(x, y)
		label.Text = caption
		label.Parent = content
		texts[#texts + 1] = label
		captionLabels[#captionLabels + 1] = label
		return label
	end

	newCaption("Hue", SIDE_PAD, HUE_TOP, 80)
	local hueValue = newCaption("0°", SIDE_PAD + leftWidth - 60, HUE_TOP, 60, Enum.TextXAlignment.Right)
	newCaption("Alpha", SIDE_PAD, ALPHA_TOP, 80)
	local alphaValue = newCaption("100%", SIDE_PAD + leftWidth - 60, ALPHA_TOP, 60, Enum.TextXAlignment.Right)

	local hueBar = Instance.new("TextButton")
	hueBar.Name = UUID.Static("HueBar")
	hueBar.AutoButtonColor = false
	hueBar.BorderSizePixel = 0
	hueBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hueBar.Text = ""
	hueBar.Size = UDim2.fromOffset(leftWidth, BAR_HEIGHT)
	hueBar.Position = UDim2.fromOffset(SIDE_PAD, HUE_BAR_TOP)
	hueBar.Parent = content
	addCorner(hueBar, UDim.new(0.5, 0))
	local hueGradient = Instance.new("UIGradient")
	hueGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.000, Color3.fromRGB(255, 0, 0)),
		ColorSequenceKeypoint.new(0.160, Color3.fromRGB(255, 255, 0)),
		ColorSequenceKeypoint.new(0.330, Color3.fromRGB(0, 255, 0)),
		ColorSequenceKeypoint.new(0.500, Color3.fromRGB(0, 255, 255)),
		ColorSequenceKeypoint.new(0.660, Color3.fromRGB(0, 81, 255)),
		ColorSequenceKeypoint.new(0.830, Color3.fromRGB(171, 0, 255)),
		ColorSequenceKeypoint.new(1.000, Color3.fromRGB(255, 0, 171)),
	})
	hueGradient.Parent = hueBar
	local hueKnob = Instance.new("Frame")
	hueKnob.Name = UUID.Static("HueKnob")
	hueKnob.BorderSizePixel = 0
	hueKnob.BackgroundColor3 = HANDLE_RING_COLOR
	hueKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	hueKnob.Size = UDim2.fromOffset(HANDLE_SIZE, HANDLE_SIZE)
	hueKnob.Position = UDim2.fromScale(0, 0.5)
	hueKnob.Parent = hueBar
	addCorner(hueKnob, UDim.new(1, 0))
	local hueKnobRing = Instance.new("Frame")
	hueKnobRing.Name = UUID.Static("HueKnobRing")
	hueKnobRing.BorderSizePixel = 0
	hueKnobRing.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hueKnobRing.AnchorPoint = Vector2.new(0.5, 0.5)
	hueKnobRing.Position = UDim2.fromScale(0.5, 0.5)
	hueKnobRing.Size = UDim2.fromOffset(HANDLE_RING_SIZE, HANDLE_RING_SIZE)
	hueKnobRing.Parent = hueKnob
	addCorner(hueKnobRing, UDim.new(1, 0))
	local hueKnobDot = Instance.new("Frame")
	hueKnobDot.Name = UUID.Static("HueKnobDot")
	hueKnobDot.BorderSizePixel = 0
	hueKnobDot.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
	hueKnobDot.AnchorPoint = Vector2.new(0.5, 0.5)
	hueKnobDot.Position = UDim2.fromScale(0.5, 0.5)
	hueKnobDot.Size = UDim2.fromOffset(HANDLE_DOT_SIZE, HANDLE_DOT_SIZE)
	hueKnobDot.Parent = hueKnobRing
	addCorner(hueKnobDot, UDim.new(1, 0))

	local alphaBar = Instance.new("TextButton")
	alphaBar.Name = UUID.Static("AlphaBar")
	alphaBar.AutoButtonColor = false
	alphaBar.BorderSizePixel = 0
	alphaBar.BackgroundColor3 = neutral
	alphaBar.Text = ""
	alphaBar.Size = UDim2.fromOffset(leftWidth, BAR_HEIGHT)
	alphaBar.Position = UDim2.fromOffset(SIDE_PAD, ALPHA_BAR_TOP)
	alphaBar.ClipsDescendants = true
	alphaBar.Parent = content
	addCorner(alphaBar, UDim.new(0.5, 0))
	checkers[#checkers + 1] = newChecker(alphaBar, 24, 2)
	local alphaFill = Instance.new("Frame")
	alphaFill.Name = UUID.Static("AlphaFill")
	alphaFill.BorderSizePixel = 0
	alphaFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	alphaFill.Size = UDim2.fromScale(1, 1)
	alphaFill.Parent = alphaBar
	local alphaGradient = Instance.new("UIGradient")
	alphaGradient.Rotation = 0
	alphaGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	alphaGradient.Parent = alphaFill
	local alphaKnob = Instance.new("Frame")
	alphaKnob.Name = UUID.Static("AlphaKnob")
	alphaKnob.BorderSizePixel = 0
	alphaKnob.BackgroundColor3 = HANDLE_RING_COLOR
	alphaKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	alphaKnob.Size = UDim2.fromOffset(HANDLE_SIZE, HANDLE_SIZE)
	alphaKnob.Position = UDim2.fromOffset(SIDE_PAD + leftWidth, ALPHA_KNOB_Y)
	alphaKnob.Parent = content
	addCorner(alphaKnob, UDim.new(1, 0))
	local alphaKnobRing = Instance.new("Frame")
	alphaKnobRing.Name = UUID.Static("AlphaKnobRing")
	alphaKnobRing.BorderSizePixel = 0
	alphaKnobRing.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	alphaKnobRing.AnchorPoint = Vector2.new(0.5, 0.5)
	alphaKnobRing.Position = UDim2.fromScale(0.5, 0.5)
	alphaKnobRing.Size = UDim2.fromOffset(HANDLE_RING_SIZE, HANDLE_RING_SIZE)
	alphaKnobRing.Parent = alphaKnob
	addCorner(alphaKnobRing, UDim.new(1, 0))
	local alphaKnobDot = Instance.new("Frame")
	alphaKnobDot.Name = UUID.Static("AlphaKnobDot")
	alphaKnobDot.BorderSizePixel = 0
	alphaKnobDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	alphaKnobDot.AnchorPoint = Vector2.new(0.5, 0.5)
	alphaKnobDot.Position = UDim2.fromScale(0.5, 0.5)
	alphaKnobDot.Size = UDim2.fromOffset(HANDLE_DOT_SIZE, HANDLE_DOT_SIZE)
	alphaKnobDot.Parent = alphaKnobRing
	addCorner(alphaKnobDot, UDim.new(1, 0))

	local hexShell = Instance.new("Frame")
	hexShell.Name = UUID.Static("HexField")
	hexShell.BorderSizePixel = 0
	hexShell.BackgroundColor3 = neutral
	hexShell.BackgroundTransparency = FIELD_BG_REST
	hexShell.Size = UDim2.fromOffset(RIGHT_WIDTH, HEX_HEIGHT)
	hexShell.Position = UDim2.fromOffset(rightX, BODY_TOP)
	hexShell.ClipsDescendants = true
	hexShell.Parent = content
	addCorner(hexShell, UDim.new(0.5, 0))
	local hexDot = Instance.new("Frame")
	hexDot.Name = UUID.Static("HexDot")
	hexDot.BorderSizePixel = 0
	hexDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hexDot.Size = UDim2.fromOffset(20, 20)
	hexDot.Position = UDim2.fromOffset(7, 6)
	hexDot.Parent = hexShell
	addCorner(hexDot, UDim.new(1, 0))
	local hexInput = Instance.new("TextBox")
	hexInput.Name = UUID.Static("HexInput")
	hexInput.BorderSizePixel = 0
	hexInput.BackgroundTransparency = 1
	hexInput.TextXAlignment = Enum.TextXAlignment.Left
	hexInput.TextSize = 13
	hexInput.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	hexInput.TextColor3 = text
	hexInput.TextTransparency = 0.15
	hexInput.ClearTextOnFocus = false
	hexInput.ClipsDescendants = true
	hexInput.Size = UDim2.new(1, -64, 1, 0)
	hexInput.Position = UDim2.fromOffset(30, 0)
	hexInput.Text = "#FFFFFF"
	hexInput.Parent = hexShell
	texts[#texts + 1] = hexInput

	local hexTag = Instance.new("TextLabel")
	hexTag.Name = UUID.Static("HexTag")
	hexTag.BorderSizePixel = 0
	hexTag.BackgroundTransparency = 1
	hexTag.AnchorPoint = Vector2.new(1, 0.5)
	hexTag.Position = UDim2.new(1, -7, 0.5, 0)
	hexTag.Size = UDim2.fromOffset(24, 12)
	hexTag.TextSize = 10
	hexTag.FontFace = Constants.Font(Enum.FontWeight.Bold)
	hexTag.TextColor3 = text
	hexTag.TextTransparency = captionTransparency(theme)
	hexTag.Text = "HEX"
	hexTag.Parent = hexShell
	texts[#texts + 1] = hexTag
	captionLabels[#captionLabels + 1] = hexTag

	local hexField = { Shell = hexShell, Focused = false, Hovered = false }
	fields[#fields + 1] = hexField

	local channels = { "R", "G", "B" }
	local channelBoxes = {}
	local channelCaptions = {}
	for i, channel in ipairs(channels) do
		local x = rightX + (i - 1) * (CHANNEL_WIDTH + CHANNEL_GAP)
		channelCaptions[i] = newCaption(channel, x, CHANNEL_TOP, CHANNEL_WIDTH)
		local box = Instance.new("TextBox")
		box.Name = UUID.Static("ChannelField")
		box.BorderSizePixel = 0
		box.BackgroundColor3 = neutral
		box.BackgroundTransparency = FIELD_BG_REST
		box.TextXAlignment = Enum.TextXAlignment.Center
		box.TextSize = 13
		box.FontFace = Constants.Font(Enum.FontWeight.Medium)
		box.TextColor3 = text
		box.TextTransparency = 0.15
		box.ClearTextOnFocus = false
		box.ClipsDescendants = true
		box.Size = UDim2.fromOffset(CHANNEL_WIDTH, CHANNEL_HEIGHT)
		box.Position = UDim2.fromOffset(x, CHANNEL_BOX_TOP)
		box.Text = "255"
		box.Parent = content
		texts[#texts + 1] = box
		addCorner(box, UDim.new(0.5, 0))
		local record = { Box = box, Shell = box, Focused = false, Hovered = false }
		channelBoxes[channel] = record
		fields[#fields + 1] = record
	end

	local presetsCaption = newCaption("Presets", rightX, PRESETS_TOP, RIGHT_WIDTH)
	local presetsGrid = Instance.new("Frame")
	presetsGrid.Name = UUID.Static("PresetsGrid")
	presetsGrid.BorderSizePixel = 0
	presetsGrid.BackgroundTransparency = 1
	presetsGrid.Size = UDim2.fromOffset(SWATCH_GRID_WIDTH, SWATCH_GRID_HEIGHT)
	presetsGrid.Position = UDim2.fromOffset(rightX + (RIGHT_WIDTH - SWATCH_GRID_WIDTH) / 2, PRESETS_GRID_TOP)
	presetsGrid.Parent = content
	local presetsLayout = Instance.new("UIGridLayout")
	presetsLayout.CellSize = UDim2.fromOffset(SWATCH_CELL, SWATCH_CELL)
	presetsLayout.CellPadding = UDim2.fromOffset(SWATCH_GAP, SWATCH_GAP)
	presetsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	presetsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	presetsLayout.Parent = presetsGrid

	local recentCaption = newCaption("Recent", rightX, RECENT_TOP, RIGHT_WIDTH)
	local recentGrid = Instance.new("Frame")
	recentGrid.Name = UUID.Static("RecentGrid")
	recentGrid.BorderSizePixel = 0
	recentGrid.BackgroundTransparency = 1
	recentGrid.Size = UDim2.fromOffset(SWATCH_GRID_WIDTH, SWATCH_GRID_HEIGHT)
	recentGrid.Position = UDim2.fromOffset(rightX + (RIGHT_WIDTH - SWATCH_GRID_WIDTH) / 2, RECENT_GRID_TOP)
	recentGrid.Parent = content
	local recentLayout = Instance.new("UIGridLayout")
	recentLayout.CellSize = UDim2.fromOffset(SWATCH_CELL, SWATCH_CELL)
	recentLayout.CellPadding = UDim2.fromOffset(SWATCH_GAP, SWATCH_GAP)
	recentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	recentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	recentLayout.Parent = recentGrid

	local footerDivider = Instance.new("Frame")
	footerDivider.Name = UUID.Static("FooterDivider")
	footerDivider.BorderSizePixel = 0
	footerDivider.BackgroundColor3 = accent
	footerDivider.BackgroundTransparency = DIVIDER_REST
	footerDivider.Size = UDim2.new(1, -SIDE_PAD * 2, 0, 1)
	footerDivider.Position = UDim2.fromOffset(SIDE_PAD, FOOTER_DIVIDER_Y)
	footerDivider.Parent = content

	local interactions = Instance.new("Frame")
	interactions.Name = UUID.Static("Interactions")
	interactions.BorderSizePixel = 0
	interactions.BackgroundTransparency = 1
	interactions.Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT)
	interactions.Position = UDim2.fromOffset(0, FOOTER_TOP)
	interactions.Parent = content

	local function makeWell(name, x)
		local well = Instance.new("Frame")
		well.Name = UUID.Static(name)
		well.BorderSizePixel = 0
		well.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		well.Size = UDim2.fromOffset(WELL_SIZE, WELL_SIZE)
		well.Position = UDim2.fromOffset(x, (FOOTER_HEIGHT - WELL_SIZE) / 2)
		well.Parent = interactions
		addCorner(well, UDim.new(1, 0))
		return well
	end

	local oldWell = makeWell("OldWell", WELL_X)
	local arrow = Instance.new("ImageLabel")
	arrow.Name = UUID.Static("WellArrow")
	arrow.BorderSizePixel = 0
	arrow.BackgroundTransparency = 1
	arrow.Image = IconProvider.Get("arrow-right") or "rbxassetid://113692007244654"
	arrow.ImageColor3 = text
	arrow.ImageTransparency = captionTransparency(theme)
	arrow.Size = UDim2.fromOffset(ARROW_SIZE, ARROW_SIZE)
	arrow.Position = UDim2.fromOffset(ARROW_X, (FOOTER_HEIGHT - ARROW_SIZE) / 2)
	arrow.Parent = interactions
	texts[#texts + 1] = arrow
	local newWell = makeWell("NewWell", NEW_WELL_X)

	-- UINotification recipe: a right-aligned horizontal list pins the pair to the
	-- popup's right edge at any width, leaving the old/new wells at left.
	local footerActions = Instance.new("Frame")
	footerActions.Name = UUID.Static("FooterActions")
	footerActions.BorderSizePixel = 0
	footerActions.BackgroundTransparency = 1
	footerActions.Size = UDim2.new(1, -SIDE_PAD * 2, 0, BUTTON_HEIGHT)
	footerActions.Position = UDim2.fromOffset(SIDE_PAD, (FOOTER_HEIGHT - BUTTON_HEIGHT) / 2)
	footerActions.Parent = interactions
	local footerLayout = Instance.new("UIListLayout")
	footerLayout.FillDirection = Enum.FillDirection.Horizontal
	footerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	footerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	footerLayout.Padding = UDim.new(0, BUTTON_GAP)
	footerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	footerLayout.Parent = footerActions

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Name = UUID.Static("Cancel")
	cancelBtn.BorderSizePixel = 0
	cancelBtn.TextSize = 13
	cancelBtn.AutoButtonColor = false
	cancelBtn.TextColor3 = text
	cancelBtn.TextTransparency = cancelTextTransparency(theme)
	cancelBtn.BackgroundColor3 = neutral
	cancelBtn.BackgroundTransparency = CANCEL_BG_REST
	cancelBtn.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	cancelBtn.Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT)
	cancelBtn.Text = "Cancel"
	cancelBtn.TextTruncate = Enum.TextTruncate.AtEnd
	cancelBtn.LayoutOrder = 1
	cancelBtn.Parent = footerActions
	addCorner(cancelBtn, UDim.new(0, math.floor(BUTTON_HEIGHT / 2)))
	local cancelShadow = Instance.new("UIShadow")
	cancelShadow.BlurRadius = UDim.new(0, 14)
	cancelShadow.Color = neutral
	cancelShadow.Transparency = 1
	cancelShadow.Parent = cancelBtn
	texts[#texts + 1] = cancelBtn

	local confirmBtn = Instance.new("TextButton")
	confirmBtn.Name = UUID.Static("Confirm")
	confirmBtn.BorderSizePixel = 0
	confirmBtn.TextSize = 13
	confirmBtn.AutoButtonColor = false
	confirmBtn.TextColor3 = contrastInk(primary)
	confirmBtn.TextTransparency = 0
	confirmBtn.BackgroundColor3 = primary
	confirmBtn.BackgroundTransparency = 0
	confirmBtn.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	confirmBtn.Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT)
	confirmBtn.Text = "Confirm"
	confirmBtn.TextTruncate = Enum.TextTruncate.AtEnd
	confirmBtn.LayoutOrder = 2
	confirmBtn.Parent = footerActions
	addCorner(confirmBtn, UDim.new(0, math.floor(BUTTON_HEIGHT / 2)))
	local confirmSheen = Instance.new("UIGradient")
	confirmSheen.Rotation = 90
	confirmSheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(0.86, 0.86, 0.86)),
	})
	confirmSheen.Parent = confirmBtn
	local confirmShadow = Instance.new("UIShadow")
	confirmShadow.BlurRadius = UDim.new(0, CONFIRM_BLUR_REST)
	confirmShadow.Offset = UDim2.fromOffset(0, 3)
	confirmShadow.Color = primary
	confirmShadow.Transparency = 1
	confirmShadow.Parent = confirmBtn
	texts[#texts + 1] = confirmBtn

	for _, tiles in ipairs(checkers) do
		stampChecker(tiles, theme)
	end

	local function applyWidth(width)
		if width <= 0 or width == popupWidth then
			return
		end
		popupWidth = width
		leftWidth = math.max(width - SIDE_PAD * 2 - COLUMN_GAP - RIGHT_WIDTH, 1)
		rightX = SIDE_PAD + leftWidth + COLUMN_GAP
		colorSquare.Size = UDim2.fromOffset(leftWidth, SQUARE_HEIGHT)
		hueBar.Size = UDim2.fromOffset(leftWidth, BAR_HEIGHT)
		alphaBar.Size = UDim2.fromOffset(leftWidth, BAR_HEIGHT)
		hueValue.Position = UDim2.fromOffset(SIDE_PAD + leftWidth - 60, HUE_TOP)
		alphaValue.Position = UDim2.fromOffset(SIDE_PAD + leftWidth - 60, ALPHA_TOP)
		hexShell.Position = UDim2.fromOffset(rightX, BODY_TOP)
		for i = 1, #channelCaptions do
			channelCaptions[i].Position =
				UDim2.fromOffset(rightX + (i - 1) * (CHANNEL_WIDTH + CHANNEL_GAP), CHANNEL_TOP)
		end
		for i, channel in ipairs(channels) do
			channelBoxes[channel].Box.Position =
				UDim2.fromOffset(rightX + (i - 1) * (CHANNEL_WIDTH + CHANNEL_GAP), CHANNEL_BOX_TOP)
		end
		local gridX = rightX + (RIGHT_WIDTH - SWATCH_GRID_WIDTH) / 2
		presetsCaption.Position = UDim2.fromOffset(rightX, PRESETS_TOP)
		presetsGrid.Position = UDim2.fromOffset(gridX, PRESETS_GRID_TOP)
		recentCaption.Position = UDim2.fromOffset(rightX, RECENT_TOP)
		recentGrid.Position = UDim2.fromOffset(gridX, RECENT_GRID_TOP)
		self.AlphaKnob.Position =
			UDim2.fromOffset(SIDE_PAD + ((self._alpha or ALPHA_MAX) / ALPHA_MAX) * leftWidth, ALPHA_KNOB_Y)
	end

	self.Popup = popup
	self.Shadow = shadow
	self.Header = header
	self.HeaderTile = headTile
	self.HeaderGlyph = headGlyph
	self._shellGradient = shellGradient
	self._aura = aura
	self._dividers = { footerDivider }
	self._arrow = arrow
	self.ColorSquare = colorSquare
	self.SquareShadow = squareShadow
	self.SatOverlay = satOverlay
	self.ValOverlay = valOverlay
	self.Target = target
	self.TargetDot = targetDot
	self.HueBar = hueBar
	self.HueKnob = hueKnob
	self.HueKnobDot = hueKnobDot
	self.AlphaBar = alphaBar
	self.AlphaKnob = alphaKnob
	self.AlphaKnobDot = alphaKnobDot
	self.AlphaFill = alphaFill
	self.HexShell = hexShell
	self.HexInput = hexInput
	self.HexDot = hexDot
	self.ChannelBoxes = channelBoxes
	self.PresetsGrid = presetsGrid
	self.RecentGrid = recentGrid
	self.OldWell = oldWell
	self.NewWell = newWell
	self.Interactions = interactions
	self.ConfirmBtn = confirmBtn
	self.ConfirmShadow = confirmShadow
	self.CancelBtn = cancelBtn
	self.CancelShadow = cancelShadow
	self._texts = texts
	self._captionLabels = captionLabels
	self._checkers = checkers
	self._fields = fields
	self._cleanupCallback = cleanupCallback

	self.OnConfirm = function() end
	self.OnCancel = function() end
	self.OnClose = function() end
	self.IsOpen = false
	self._isOpen = false
	self._resolved = false
	self._hideTimer = nil
	self._outsideConn = nil
	self._currentColor = Color3.fromRGB(255, 255, 255)
	self._oldColor = Color3.fromRGB(255, 255, 255)
	self._alpha = ALPHA_MAX
	self._oldAlpha = ALPHA_MAX
	self._hue = 0
	self._sat = 0
	self._val = 1
	self._glideToken = 0
	-- Width comes from the popup layout; read it before any batched writes.
	local function scheduleWidth()
		LayoutBatch.Enqueue(self, function()
			if not popup.Parent then
				return nil
			end
			local width = popup.AbsoluteSize.X
			if width <= 0 or width == popupWidth then
				return nil
			end
			return width
		end, function(width)
			if popup.Parent then
				applyWidth(width)
			end
		end)
	end
	self._widthConn = popup:GetPropertyChangedSignal("AbsoluteSize"):Connect(scheduleWidth)
	applyWidth(popup.AbsoluteSize.X)

	local function refreshVisuals()
		local h, s, v = self._hue, self._sat, self._val
		local hueColor = Color3.fromHSV(h, 1, 1)
		local color = Color3.fromHSV(h, s, v)
		self.SatOverlay.BackgroundColor3 = hueColor
		self.HueKnobDot.BackgroundColor3 = hueColor
		self.HueKnob.Position = UDim2.fromScale(h, 0.5)
		self.TargetDot.BackgroundColor3 = color
		self.Target.Position = UDim2.fromScale(s, 1 - v)
		self.AlphaFill.BackgroundColor3 = color
		self.AlphaKnobDot.BackgroundColor3 = color
		self.AlphaKnob.Position = UDim2.fromOffset(SIDE_PAD + (self._alpha / ALPHA_MAX) * leftWidth, ALPHA_KNOB_Y)
		self.HexDot.BackgroundColor3 = color
		self.HexDot.BackgroundTransparency = 1 - self._alpha / ALPHA_MAX
		self.NewWell.BackgroundColor3 = color
		self.NewWell.BackgroundTransparency = 1 - self._alpha / ALPHA_MAX
		self.OldWell.BackgroundColor3 = self._oldColor
		self.OldWell.BackgroundTransparency = 1 - self._oldAlpha / ALPHA_MAX
		hueValue.Text = string.format("%d°", math.floor(h * 360 + 0.5))
		alphaValue.Text = string.format("%d%%", math.floor(self._alpha / ALPHA_MAX * 100 + 0.5))
	end

	local function refreshInputs()
		local color = Color3.fromHSV(self._hue, self._sat, self._val)
		local r = math.floor(color.R * 255 + 0.5)
		local g = math.floor(color.G * 255 + 0.5)
		local b = math.floor(color.B * 255 + 0.5)
		channelBoxes.R.Box.Text = tostring(r)
		channelBoxes.G.Box.Text = tostring(g)
		channelBoxes.B.Box.Text = tostring(b)
		hexInput.Text = formatHex(color)
	end

	local function refreshAll()
		refreshVisuals()
		refreshInputs()
	end

	self._cancelGlide = function(me)
		me._glideToken = (me._glideToken or 0) + 1
	end

	self._setColorAndUpdate = function(me, color)
		me:_cancelGlide()
		me._currentColor = color
		me._hue, me._sat, me._val = color:ToHSV()
		refreshAll()
	end

	-- Keep the dragged HSV verbatim so the handles never snap at boundaries.
	self._setHSVAndUpdate = function(me, h, s, v)
		me._hue = clamp(h, 0, 1)
		me._sat = clamp(s, 0, 1)
		me._val = clamp(v, 0, 1)
		me._currentColor = Color3.fromHSV(me._hue, me._sat, me._val)
		refreshAll()
	end

	self._setAlphaAndUpdate = function(me, alpha)
		me._alpha = clamp(alpha, 0, ALPHA_MAX)
		refreshVisuals()
	end

	self._glideToColor = function(me, color)
		if typeof(color) ~= "Color3" then
			return
		end
		me:_cancelGlide()
		local token = me._glideToken
		local h0, s0, v0 = me._hue, me._sat, me._val
		local h1, s1, v1 = color:ToHSV()
		local dh = h1 - h0
		if dh > 0.5 then
			dh -= 1
		elseif dh < -0.5 then
			dh += 1
		end
		local duration = GLIDE_TWEEN.Time
		task.spawn(function()
			local elapsed = 0
			while elapsed < duration do
				local dt = RunService.RenderStepped:Wait()
				if token ~= me._glideToken or not me.Popup then
					return
				end
				elapsed += dt
				local t = TweenService:GetValue(
					math.min(elapsed / duration, 1),
					GLIDE_TWEEN.EasingStyle,
					GLIDE_TWEEN.EasingDirection
				)
				me:_setHSVAndUpdate((h0 + dh * t) % 1, s0 + (s1 - s0) * t, v0 + (v1 - v0) * t)
			end
			if token == me._glideToken then
				me:_setColorAndUpdate(color)
			end
		end)
	end

	local function newSwatch(parentFrame, color, layoutOrder)
		local chip = Instance.new("TextButton")
		chip.Name = UUID.Generate("Swatch")
		chip.BorderSizePixel = 0
		chip.AutoButtonColor = false
		chip.Text = ""
		chip.BackgroundColor3 = color
		chip.LayoutOrder = layoutOrder
		chip.Parent = parentFrame
		addCorner(chip, UDim.new(1, 0))
		local chipScale = Instance.new("UIScale")
		chipScale.Parent = chip
		chip.MouseButton1Click:Connect(function()
			self:_glideToColor(color)
		end)
		chip.MouseButton1Down:Connect(function()
			Tween.Play(chipScale, "PressIn", { Scale = 0.9 })
		end)
		chip.MouseButton1Up:Connect(function()
			Tween.Play(chipScale, "PressOut", { Scale = 1 })
		end)
		chip.MouseLeave:Connect(function()
			Tween.Play(chipScale, "PressOut", { Scale = 1 })
		end)
		return chip
	end

	self._rebuildRecent = function(me)
		for _, child in ipairs(me.RecentGrid:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for i, color in ipairs(RECENT) do
			newSwatch(me.RecentGrid, color, i)
		end
	end

	for i, color in ipairs(PRESETS) do
		newSwatch(presetsGrid, color, i)
	end

	self.SetContent = function(me, contentSettings)
		contentSettings = contentSettings or {}
		me.OnConfirm = contentSettings.OnConfirm or function() end
		me.OnCancel = contentSettings.OnCancel or function() end
		me.OnClose = contentSettings.OnClose or function() end
		me.Header.Text = contentSettings.Title or "Color Picker"
		local color = contentSettings.CurrentColor or contentSettings.Default
		if typeof(color) ~= "Color3" then
			color = Color3.fromRGB(255, 255, 255)
		end
		me._oldColor = color
		me._oldAlpha = clamp(contentSettings.CurrentAlpha or contentSettings.Alpha or ALPHA_MAX, 0, ALPHA_MAX)
		me._alpha = me._oldAlpha
		me._resolved = false
		me:_setColorAndUpdate(color)
		me:_rebuildRecent()
	end

	self.ApplyTheme = function(me, newTheme)
		if not me.Popup then
			return
		end
		newTheme = ThemeManager.GetTheme(newTheme)
		me._theme = newTheme
		local nextBase = themeBase(newTheme)
		local nextText = themeText(newTheme)
		local nextAccent = themeAccent(newTheme)
		local nextPrimary = themePrimary(newTheme)
		local nextNeutral = (newTheme and newTheme.PopupNeutralColor) or FALLBACK_NEUTRAL
		me.Popup.BackgroundColor3 = nextBase
		me.Popup.BackgroundTransparency = (newTheme and newTheme.PopupBackgroundTransparency) or 0.07
		if me.Shadow then
			me.Shadow.Color = (newTheme and (newTheme.PopupShadowColor or newTheme.NotificationShadowColor))
				or me.Shadow.Color
		end
		if me.SquareShadow then
			me.SquareShadow.Color = (newTheme and (newTheme.PopupShadowColor or newTheme.NotificationShadowColor))
				or me.SquareShadow.Color
		end
		if me._shellGradient then
			stampGlassGradient(me._shellGradient, newTheme)
		end
		if me._aura then
			me._aura.BackgroundColor3 = nextAccent
		end
		if me.HeaderTile and me.HeaderGlyph then
			stampHeaderTile(me.HeaderTile, me.HeaderGlyph, newTheme)
		end
		for _, divider in ipairs(me._dividers) do
			divider.BackgroundColor3 = nextAccent
			divider.BackgroundTransparency = DIVIDER_REST
		end
		me.Header.TextColor3 = nextText
		me.Header.TextTransparency = titleTransparency(newTheme)
		for _, item in ipairs(me._texts) do
			if item:IsA("ImageLabel") then
				item.ImageColor3 = nextText
			else
				item.TextColor3 = nextText
			end
		end
		for _, label in ipairs(me._captionLabels) do
			label.TextTransparency = captionTransparency(newTheme)
		end
		if me._arrow then
			me._arrow.ImageColor3 = nextText
			me._arrow.ImageTransparency = captionTransparency(newTheme)
		end
		for _, tiles in ipairs(me._checkers) do
			stampChecker(tiles, newTheme)
		end
		me.Interactions.BackgroundTransparency = 1
		me.ConfirmBtn.BackgroundColor3 = nextPrimary
		me.ConfirmBtn.TextColor3 = contrastInk(nextPrimary)
		me.ConfirmBtn.TextTransparency = 0
		me.ConfirmShadow.Color = nextPrimary
		me.CancelBtn.BackgroundColor3 = nextNeutral
		me.CancelBtn.TextColor3 = nextText
		me.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
		me.CancelBtn.TextTransparency = cancelTextTransparency(newTheme)
		me.CancelShadow.Color = nextNeutral
		for _, field in ipairs(me._fields) do
			local fillColor, fillTransparency = fieldFill(newTheme, field.Focused or field.Hovered)
			field.Shell.BackgroundColor3 = fillColor
			field.Shell.BackgroundTransparency = fillTransparency
		end
	end

	local function applyFieldFill(field, instant)
		local liveTheme = ThemeManager.GetTheme(self._theme)
		local fillColor, fillTransparency = fieldFill(liveTheme, field.Focused or field.Hovered)
		if instant then
			field.Shell.BackgroundColor3 = fillColor
			field.Shell.BackgroundTransparency = fillTransparency
		else
			Tween.Play(field.Shell, "Fast", { BackgroundColor3 = fillColor, BackgroundTransparency = fillTransparency })
		end
	end

	self.Open = function(me)
		if not me.Popup then
			return
		end
		if me._hideTimer then
			task.cancel(me._hideTimer)
			me._hideTimer = nil
		end
		me.IsOpen = true
		me._isOpen = true
		me._resolved = false
		me:_rebuildRecent()
		me:_setColorAndUpdate(me._currentColor)
		local t = ThemeManager.GetTheme(me._theme)
		me.CancelBtn.BackgroundTransparency = CANCEL_BG_REST
		me.CancelBtn.TextTransparency = cancelTextTransparency(t)
		me.ConfirmShadow.Transparency = 1
		me.CancelShadow.Transparency = 1
		me.Shadow.Transparency = 1
		me.SquareShadow.Transparency = 1
		me.Popup.Visible = true
		me.Popup.GroupTransparency = 1
		PopupSurface.ChromeIn(me.Popup)
		Tween.Play(me.Popup, "Fast", { GroupTransparency = 0 })
		Tween.Play(me.Shadow, "Fast", { Transparency = SHADOW_REST })
		Tween.Play(me.SquareShadow, "Fast", { Transparency = SQUARE_SHADOW_REST })
		Tween.Play(me.ConfirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = CONFIRM_GLOW_REST,
		})
		me:_connectOutsideClick()
	end

	self._connectOutsideClick = function(me)
		if me._outsideConn then
			return
		end
		me._outsideConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			local inputType = input.UserInputType
			if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
				return
			end
			if not me.IsOpen or not me.Popup or not me.Popup.Visible then
				return
			end
			local p = input.Position
			local pos = me.Popup.AbsolutePosition
			local size = me.Popup.AbsoluteSize
			local inside = p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
			if not inside then
				local playerGui = me.Popup:FindFirstAncestorOfClass("PlayerGui")
				if playerGui then
					for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(p.X, p.Y)) do
						if obj == me.Popup or obj:IsDescendantOf(me.Popup) then
							inside = true
							break
						end
					end
				end
			end
			if not inside then
				me:_Confirm()
			end
		end)
	end

	self._disconnectOutsideClick = function(me)
		if me._outsideConn then
			me._outsideConn:Disconnect()
			me._outsideConn = nil
		end
	end

	self.Close = function(me)
		if not me.Popup or not me.IsOpen then
			return
		end
		me.IsOpen = false
		me._isOpen = false
		me:_cancelGlide()
		me:_disconnectOutsideClick()
		if me._hideTimer then
			task.cancel(me._hideTimer)
			me._hideTimer = nil
		end
		me.OnClose()
		PopupSurface.ChromeOut(me.Popup)
		Tween.Play(me.Popup, "Fast", { GroupTransparency = 1 })
		Tween.Play(me.Shadow, "Fast", { Transparency = 1 })
		Tween.Play(me.SquareShadow, "Fast", { Transparency = 1 })
		Tween.Play(me.ConfirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = 1,
		})
		Tween.Play(me.CancelShadow, "Fast", { Transparency = 1 })
		me._hideTimer = task.delay(0.35, function()
			if not me.IsOpen and me.Popup then
				me.Popup.Visible = false
			end
			me._hideTimer = nil
		end)
	end

	self._Confirm = function(me)
		if me._resolved then
			return
		end
		me._resolved = true
		rememberColor(me._currentColor)
		me:Close()
		me.OnConfirm(me._currentColor, math.floor(me._alpha + 0.5))
	end

	self._Cancel = function(me)
		if me._resolved then
			return
		end
		me._resolved = true
		me:Close()
		me.OnCancel()
	end

	-- Hide without firing callbacks, as when another popup opens.
	self.Hide = function(me)
		me:Close()
	end

	self.Dismiss = function(me)
		me:_Confirm()
	end

	self.Destroy = function(me)
		me:_cancelGlide()
		if me._widthConn then
			me._widthConn:Disconnect()
			me._widthConn = nil
		end
		if me._dragChangedConnection then
			me._dragChangedConnection:Disconnect()
			me._dragChangedConnection = nil
		end
		if me._dragEndedConnection then
			me._dragEndedConnection:Disconnect()
			me._dragEndedConnection = nil
		end
		me:_disconnectOutsideClick()
		if me._hideTimer then
			task.cancel(me._hideTimer)
			me._hideTimer = nil
		end
		if me.Popup then
			me.Popup:Destroy()
			me.Popup = nil
		end
		if me._cleanupCallback then
			me._cleanupCallback()
			me._cleanupCallback = nil
		end
	end

	confirmBtn.MouseButton1Click:Connect(function()
		self:_Confirm()
	end)
	cancelBtn.MouseButton1Click:Connect(function()
		self:_Cancel()
	end)
	confirmBtn.MouseEnter:Connect(function()
		Tween.Play(confirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_HOVER),
			Transparency = CONFIRM_GLOW_HOVER,
		})
	end)
	confirmBtn.MouseLeave:Connect(function()
		Tween.Play(confirmShadow, "Fast", {
			BlurRadius = UDim.new(0, CONFIRM_BLUR_REST),
			Transparency = CONFIRM_GLOW_REST,
		})
	end)
	cancelBtn.MouseEnter:Connect(function()
		local liveTheme = ThemeManager.GetTheme(self._theme)
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_HOVER,
			TextTransparency = titleTransparency(liveTheme),
		})
	end)
	cancelBtn.MouseLeave:Connect(function()
		local liveTheme = ThemeManager.GetTheme(self._theme)
		Tween.Play(cancelBtn, "Fast", {
			BackgroundTransparency = CANCEL_BG_REST,
			TextTransparency = cancelTextTransparency(liveTheme),
		})
	end)

	local function setFromSquarePosition(screenPosition)
		local size = colorSquare.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local squarePos = colorSquare.AbsolutePosition
		local x = clamp((screenPosition.X - squarePos.X) / size.X, 0, 1)
		local y = clamp((screenPosition.Y - squarePos.Y) / size.Y, 0, 1)
		self:_setHSVAndUpdate(self._hue, x, 1 - y)
	end
	local function setFromHuePosition(screenPosition)
		local size = hueBar.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local barPos = hueBar.AbsolutePosition
		local h = clamp((screenPosition.X - barPos.X) / size.X, 0, 1)
		self:_setHSVAndUpdate(h, self._sat, self._val)
	end
	local function setFromAlphaPosition(screenPosition)
		local size = alphaBar.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local barPos = alphaBar.AbsolutePosition
		local t = clamp((screenPosition.X - barPos.X) / size.X, 0, 1)
		self:_setAlphaAndUpdate(t * ALPHA_MAX)
	end
	-- UIDragDetector only drags its own instance, so the whole surface is tracked manually.
	local squareDragging = false
	local hueDragging = false
	local alphaDragging = false
	colorSquare.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			squareDragging = true
			self:_cancelGlide()
			setFromSquarePosition(input.Position)
		end
	end)
	hueBar.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			hueDragging = true
			self:_cancelGlide()
			setFromHuePosition(input.Position)
		end
	end)
	alphaBar.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			alphaDragging = true
			self:_cancelGlide()
			setFromAlphaPosition(input.Position)
		end
	end)
	self._dragChangedConnection = UserInputService.InputChanged:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			if squareDragging then
				setFromSquarePosition(input.Position)
			elseif hueDragging then
				setFromHuePosition(input.Position)
			elseif alphaDragging then
				setFromAlphaPosition(input.Position)
			end
		end
	end)
	self._dragEndedConnection = UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			squareDragging = false
			hueDragging = false
			alphaDragging = false
		end
	end)

	hexInput.Focused:Connect(function()
		hexField.Focused = true
		applyFieldFill(hexField, false)
	end)
	hexInput.FocusLost:Connect(function()
		local parsed, parsedAlpha = parseHex(hexInput.Text)
		if parsed then
			self:_setColorAndUpdate(parsed)
			if parsedAlpha then
				self:_setAlphaAndUpdate(parsedAlpha)
			end
		end
		refreshInputs()
		hexField.Focused = false
		applyFieldFill(hexField, false)
	end)
	hexInput.MouseEnter:Connect(function()
		hexField.Hovered = true
		applyFieldFill(hexField, false)
	end)
	hexInput.MouseLeave:Connect(function()
		hexField.Hovered = false
		applyFieldFill(hexField, false)
	end)

	for channel, info in pairs(channelBoxes) do
		info.Box.FocusLost:Connect(function()
			local value = tonumber(info.Box.Text)
			if value then
				local color = Color3.fromHSV(self._hue, self._sat, self._val)
				local r = math.floor(color.R * 255 + 0.5)
				local g = math.floor(color.G * 255 + 0.5)
				local b = math.floor(color.B * 255 + 0.5)
				value = clamp(math.floor(value + 0.5), 0, 255)
				if channel == "R" then
					r = value
				elseif channel == "G" then
					g = value
				else
					b = value
				end
				self:_setColorAndUpdate(Color3.fromRGB(r, g, b))
			end
			refreshInputs()
		end)
		info.Box.Focused:Connect(function()
			info.Focused = true
			applyFieldFill(info, false)
		end)
		info.Box.FocusLost:Connect(function()
			info.Focused = false
			applyFieldFill(info, false)
		end)
		info.Box.MouseEnter:Connect(function()
			info.Hovered = true
			applyFieldFill(info, false)
		end)
		info.Box.MouseLeave:Connect(function()
			info.Hovered = false
			applyFieldFill(info, false)
		end)
	end

	return self
end

return ColorPickerPopUp
