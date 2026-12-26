--[[
	Aetheris/Popups/KeyScreen.luau

	Combined loading and key-system card shown before the window builds when
	CreateWindow receives a KeySystem table. It plays the loading steps, then
	crossfades into the key UI when a key is required.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)
-- Executor APIs are injected at runtime and probed with type() checks.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local TextService = game:GetService("TextService")

local Tween = require("../Utils/Tween")
local UUID = require("../Utils/UUID")
local Sound = require("../Utils/Sound")
local Odometer = require("../Utils/Odometer")
local Security = require("../Utils/Security")
local ThemeManager = require("../Themes/ThemeManager")
local CustomThemeManager = require("../Themes/CustomThemeManager")
local WallpaperManager = require("../Utils/WallpaperManager")
local KeyServices = require("../Core/KeyServices")
local SettingsStore = require("../Core/Settings/SettingsStore")
local Notification = require("./Notification")
local Constants = require("../Constants")
local IconProvider = require("../Utils/IconProvider")

local KeyScreen = {}
KeyScreen.__index = KeyScreen

local CARD_WIDTH = 780
local KEY_HEIGHT = 400
local SPLIT_X = 390
local FADE_IN = 0.25
local FADE_OUT = 0.2
local INTRO_HOLD = 0.85
local SUCCESS_HOLD = 1.3
local PRELOAD_TIMEOUT = 1.5
local HEADER_HEIGHT = 62
local STEPS_ROW_H = 25
local STEPS_PAD = 16
local STEPS_TOP = 84
local HINT_GAP = 8
local HINT_H = 12
local CONTENT_PAD = 24
local PANEL_W = SPLIT_X - CONTENT_PAD * 2
local LEFT_TOP = HEADER_HEIGHT + 18
local CARD_GAP = 12

-- One card height for every phase, so the window never resizes mid-load.
local function loadingCardHeight(_stepCount)
	return KEY_HEIGHT
end
local HEADER_CLOSE = 30
local HEADER_INSET = 16
local CORNER_SHELL = 20
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local CARD_BG_REST = 0.58
local CARD_BG_HOVER = 0.44
local FIELD_BG_REST = 0.72
local FIELD_BG_FOCUS = 0.56
local TILE_BOTTOM = 0.82
local CLOSE_BG_REST = 0.55
local CLOSE_BG_HOVER = 0.4
local CLOSE_ICON_REST = 0.3
local CLOSE_ICON_HOVER = 0
local WHITE = Color3.new(1, 1, 1)
local LIFT = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_ICON = IconProvider.Get("x", "circle-x") or "rbxassetid://76821953846248"

local PRELOAD_IMAGES = {
	IconProvider.Get("sparkles"),
	IconProvider.Get("key"),
	IconProvider.Get("link"),
	IconProvider.Get("info"),
	IconProvider.Get("circle-x"),
	IconProvider.Get("bell"),
	IconProvider.Get("triangle-alert"),
	IconProvider.Get("shield-alert"),
	IconProvider.Get("minimize-2"),
	IconProvider.Get("check"),
	IconProvider.Get("x"),
	IconProvider.Get("image"),
	IconProvider.Get("wallpaper"),
	IconProvider.Get("volume-2"),
	IconProvider.Get("shield-check"),
	IconProvider.Get("key-round"),
	IconProvider.Get("circle"),
}

local SUCCESS_COLOR = Color3.fromRGB(74, 200, 120)
local WARN_COLOR = Color3.fromRGB(249, 115, 22)
local ERROR_COLOR = Color3.fromRGB(226, 42, 42)
local DISCORD_TINT = Color3.fromRGB(88, 101, 242)
local PREMIUM_TINT = Color3.fromRGB(240, 178, 76)

local function preloadWithDeadline(run, report)
	local settled = false
	local function safeReport(fraction, label)
		if not settled then
			report(fraction, label)
		end
	end
	local done = false
	task.spawn(function()
		local ok, err = pcall(run, safeReport)
		if not ok then
			warn("[Aetheris] preload failed: " .. tostring(err))
		end
		done = true
	end)
	local deadline = os.clock() + PRELOAD_TIMEOUT
	while not done and os.clock() < deadline do
		task.wait(0.05)
	end
	settled = true
	report(1)
	return done
end

local function new(className, props)
	local inst = Instance.new(className)
	for key, value in pairs(props) do
		if key == "Parent" then
			inst.Parent = value
		else
			inst[key] = value
		end
	end
	return inst
end

-- CanvasGroup transparency skips UIStroke and UIShadow, so capture them separately.
local function captureFade(root)
	local targets = {}
	local function scan(inst)
		if inst:IsA("UIStroke") or inst:IsA("UIShadow") then
			table.insert(targets, { inst, "Transparency", inst.Transparency })
		end
		for _, child in ipairs(inst:GetChildren()) do
			scan(child)
		end
	end
	scan(root)
	return targets
end

local function fadeTo(targets, value, duration)
	for _, target in ipairs(targets or {}) do
		local base = target[3]
		Tween.Play(target[1], TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			[target[2]] = base + (1 - base) * value,
		})
	end
end

local function fadeRestore(targets, duration)
	for _, target in ipairs(targets or {}) do
		Tween.Play(target[1], TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			[target[2]] = target[3],
		})
	end
end

local function getExecutorName()
	if type(identifyexecutor) == "function" then
		local ok, name = pcall(identifyexecutor)
		if ok and name ~= nil and tostring(name) ~= "" then
			return tostring(name)
		end
	end
	return "Unknown"
end

local function getExecutorStatus()
	local hasHttp = type(request) == "function"
		or type(http_request) == "function"
		or (type(syn) == "table" and type(syn.request) == "function")
		or (type(http) == "table" and type(http.request) == "function")
	local hasFile = type(writefile) == "function" and type(readfile) == "function"
	local hasClipboard = type(setclipboard) == "function"

	if hasHttp and hasFile and hasClipboard then
		return "Full", SUCCESS_COLOR
	elseif hasHttp or hasFile or hasClipboard then
		return "Limited", WARN_COLOR
	end
	return "Restricted", ERROR_COLOR
end

local function formatCount(value)
	if value == nil then
		return nil
	end
	if value >= 1000000 then
		return ("%.1fm"):format(value / 1000000)
	elseif value >= 1000 then
		return ("%.1fk"):format(value / 1000)
	end
	return tostring(value)
end

local function agoText(timestamp)
	if type(timestamp) ~= "number" then
		return "never"
	end
	local seconds = math.max(0, os.time() - timestamp)
	if seconds < 60 then
		return "just now"
	elseif seconds < 3600 then
		return math.floor(seconds / 60) .. "m ago"
	elseif seconds < 86400 then
		return math.floor(seconds / 3600) .. "h ago"
	end
	return math.floor(seconds / 86400) .. "d ago"
end

local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_NEUTRAL = Color3.fromRGB(34, 34, 38)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)
local FALLBACK_TEXT = Color3.new(1, 1, 1)
local FALLBACK_SECONDARY = Color3.fromRGB(200, 200, 200)
local AURORA_TINT = 0.14

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function contrastText(color)
	if isDark(color) then
		return Color3.fromRGB(255, 255, 255)
	end
	return Color3.fromRGB(18, 18, 20)
end

local function themeBase(theme)
	return (theme and theme.PopupBackgroundColor) or FALLBACK_POPUP
end

local function themeNeutral(theme)
	return (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
end

local function themeText(theme)
	return (theme and (theme.PopupTextColor or theme.TitleTextColor)) or FALLBACK_TEXT
end

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function themePrimary(theme)
	return (theme and theme.PrimaryTextColor) or FALLBACK_TEXT
end

local function themeSecondary(theme)
	return (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function secondaryTransparency(theme)
	return (theme and theme.SecondaryTextTransparency) or 0.4
end

-- A 35 deg corner wash tinted by the card or icon colour.
local function stampCardGradient(gradient, theme, tint)
	local base = themeNeutral(theme)
	local bottom = if isDark(base) then 0.72 else 0.9
	local corner = Color3.new(1, 1, 1)
	if tint ~= nil then
		corner = corner:Lerp(tint, AURORA_TINT)
	end
	gradient.Rotation = 35
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, corner),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function addSheen(parent)
	return new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(TILE_BOTTOM, TILE_BOTTOM, TILE_BOTTOM)),
		}),
		Parent = parent,
	})
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.42):Lerp(Color3.new(0, 0, 0), 0.32)
	end
	return base:Lerp(tint, 0.2)
end

local function neutralTile(base)
	if isDark(base) then
		return base:Lerp(Color3.new(1, 1, 1), 0.1)
	end
	return base:Lerp(Color3.new(0, 0, 0), 0.06)
end

local function tintedFill(neutral, tint)
	if isDark(neutral) then
		return neutral:Lerp(tint, 0.26)
	end
	return neutral:Lerp(tint, 0.15)
end

local function cardBorderColor(theme, tint)
	local base = themeBase(theme)
	local neutral = themeNeutral(theme)
	local seed = tint or themeAccent(theme)
	return neutral:Lerp(seed, if isDark(base) then 0.42 else 0.28)
end

local function rememberCardStroke(self, stroke, tint)
	self._cardStrokes = self._cardStrokes or {}
	self._cardStrokes[#self._cardStrokes + 1] = { Stroke = stroke, Tint = tint }
end

local function accentText(color, onDark)
	if onDark then
		local h, s, v = color:ToHSV()
		return Color3.fromHSV(h, math.min(s, 0.72), math.max(v, 0.95))
	end
	return color:Lerp(Color3.new(0, 0, 0), 0.25)
end

local function rememberGradient(self, gradient, tint, accentTint)
	self._cardGradients = self._cardGradients or {}
	self._cardGradients[#self._cardGradients + 1] = {
		Gradient = gradient,
		Tint = tint,
		Accent = accentTint == true,
	}
end

local function rememberTile(self, tile, glyph, tint)
	self._tiles = self._tiles or {}
	self._tiles[#self._tiles + 1] = { Tile = tile, Glyph = glyph, Tint = tint }
end

local function restampTiles(self, theme)
	local base = themeBase(theme)
	for _, record in ipairs(self._tiles or {}) do
		local tint = record.Tint or themeAccent(theme)
		record.Tile.BackgroundColor3 = tileFill(tint, base)
		if record.Glyph then
			record.Glyph.ImageColor3 = accentText(tint, isDark(base))
		end
	end
end

local function rememberGlassCard(self, card)
	self._glassCards = self._glassCards or {}
	self._glassCards[#self._glassCards + 1] = card
end

local function rememberHover(self, inst, prop, rest)
	self._hoverResets = self._hoverResets or {}
	self._hoverResets[#self._hoverResets + 1] = { Inst = inst, Prop = prop, Rest = rest }
end

local function bindHover(self, button, hoverProps, restProps, icon, iconHoverProps, iconRestProps)
	button.MouseEnter:Connect(function()
		Tween.Play(button, LIFT, hoverProps)
		if icon and iconHoverProps then
			Tween.Play(icon, LIFT, iconHoverProps)
		end
	end)
	button.MouseLeave:Connect(function()
		Tween.Play(button, LIFT, restProps)
		if icon and iconRestProps then
			Tween.Play(icon, LIFT, iconRestProps)
		end
	end)
	for prop, rest in pairs(restProps) do
		rememberHover(self, button, prop, rest)
	end
	if icon and iconRestProps then
		for prop, rest in pairs(iconRestProps) do
			rememberHover(self, icon, prop, rest)
		end
	end
end

local function cardScaleFor(size, uiScale)
	local x = size and size.X or 1200
	local y = size and size.Y or 800
	local compact = x < 1000
	local widthShare = compact and 0.92 or 0.62
	local heightShare = compact and 0.8 or 0.78
	local raw = math.min(x * widthShare / CARD_WIDTH, y * heightShare / KEY_HEIGHT)
	local base = math.min(raw, 1.28)
	local fit = math.min((x - 32) / CARD_WIDTH, (y - 32) / KEY_HEIGHT)
	return math.clamp(base * uiScale, 0.55, math.max(0.55, fit))
end

local function buildCard(self)
	local theme = self._theme

	local gui = new("ScreenGui", {
		Name = UUID.Static("KeyScreen"),
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		DisplayOrder = 50,
	})
	if self._opts.Parent ~= nil then
		gui.Parent = self._opts.Parent
	elseif self._secure then
		Security.Apply(gui, { Player = self._player })
	else
		local playerGui = self._player and self._player:FindFirstChild("PlayerGui")
		if not playerGui and self._player then
			playerGui = self._player:WaitForChild("PlayerGui", 5)
		end
		gui.Parent = playerGui or game:GetService("CoreGui")
	end
	self._gui = gui

	local camera = workspace.CurrentCamera
	local viewport = camera and camera.ViewportSize
	local uiScale = tonumber(SettingsStore.Get("UIScale")) or 1
	local cardScale = cardScaleFor(viewport, uiScale)
	local loadingHeight = loadingCardHeight(#self._steps)

	local card = new("CanvasGroup", {
		Name = UUID.Static("Card"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CARD_WIDTH, loadingHeight),
		BackgroundColor3 = themeBase(theme),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Parent = gui,
	})
	self._card = card

	local cardScaleObject = new("UIScale", { Scale = cardScale, Parent = card })
	if camera then
		self._viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if card.Parent then
				cardScaleObject.Scale = cardScaleFor(camera.ViewportSize, uiScale)
			end
		end)
	end
	new("UICorner", { CornerRadius = UDim.new(0, CORNER_SHELL), Parent = card })
	local shadow = new("UIShadow", {
		Color = theme.PopupShadowColor or theme.NotificationShadowColor or Color3.new(0, 0, 0),
		Transparency = SHADOW_REST,
		BlurRadius = UDim.new(0, SHADOW_BLUR),
		Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y),
		Parent = card,
	})
	shadow:SetAttribute(UUID.Static("PageFadeBase"), shadow.Transparency)

	local aura = new("Frame", {
		Name = UUID.Static("Aura"),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = themeAccent(theme),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 12,
		Parent = card,
	})
	new("UICorner", { CornerRadius = UDim.new(0, CORNER_SHELL), Parent = aura })
	new("UIGradient", {
		Rotation = 35,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.78),
			NumberSequenceKeypoint.new(0.25, 0.94),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = aura,
	})
	self._aura = aura

	local content = new("Frame", {
		Name = UUID.Static("Content"),
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 13,
		Parent = card,
	})
	self._content = content

	local clip = new("Frame", {
		Name = UUID.Static("Clip"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 0,
		Parent = content,
	})
	new("UICorner", { CornerRadius = UDim.new(0, CORNER_SHELL), Parent = clip })

	-- Without a backdrop image the artwork keeps a theme wash and a brand mark.
	local artBase = themeNeutral(theme)
	local artAccent = themeAccent(theme)
	-- Tinted rather than darkened: on Obsidian the base is already near black.
	artBase = artBase:Lerp(artAccent, if isDark(artBase) then 0.1 else 0)
	local artwork = new("Frame", {
		Name = UUID.Static("Artwork"),
		Size = UDim2.new(0, SPLIT_X, 1, 0),
		BackgroundColor3 = artBase,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 0,
		Parent = clip,
	})
	local artWash = new("UIGradient", {
		Name = UUID.Static("ArtWash"),
		Rotation = 35,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, artBase:Lerp(artAccent, 0.26)),
			ColorSequenceKeypoint.new(1, artBase),
		}),
		Parent = artwork,
	})
	local artMark = new("ImageLabel", {
		Name = UUID.Static("ArtMark"),
		Position = UDim2.fromOffset(-44, 86),
		Size = UDim2.fromOffset(300, 300),
		BackgroundTransparency = 1,
		Image = self._brandImage,
		ImageColor3 = WHITE,
		ImageTransparency = 0.86,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 0,
		Parent = artwork,
	})
	local bgImage = new("ImageLabel", {
		Name = UUID.Static("Backdrop"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = self._background or "",
		ImageColor3 = WHITE,
		ImageTransparency = 0,
		ScaleType = Enum.ScaleType.Crop,
		Visible = self._background ~= nil,
		ZIndex = 1,
		Parent = artwork,
	})
	new("UIGradient", {
		Name = UUID.Static("BackdropFade"),
		Rotation = 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.42, 0.04),
			NumberSequenceKeypoint.new(0.72, 0.52),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = bgImage,
	})
	local topScrim = new("Frame", {
		Name = UUID.Static("TopScrim"),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 16),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = artwork,
	})
	new("UIGradient", {
		Name = UUID.Static("TopScrimFade"),
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.04),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = topScrim,
	})
	local bottomScrim = new("Frame", {
		Name = UUID.Static("BottomScrim"),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 72),
		BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 16),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = artwork,
	})
	new("UIGradient", {
		Name = UUID.Static("BottomScrimFade"),
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		Parent = bottomScrim,
	})
	self._artWash = artWash
	self._artMark = artMark
	self._topScrim = topScrim
	self._bottomScrim = bottomScrim

	-- Scrims only earn their place over a photo; otherwise they flatten the tint.
	local hasArt = self._background ~= nil
	topScrim.Visible = hasArt
	bottomScrim.Visible = hasArt
	artMark.Visible = not hasArt

	local dragFrame = new("Frame", {
		Name = UUID.Static("DragArea"),
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = content,
	})
	do
		local dragging = false
		local dragStart, startPosition
		local dragTarget, dragCurrent
		local inputEndedConn

		local function stopDragStep()
			if self._dragStepConn then
				self._dragStepConn:Disconnect()
				self._dragStepConn = nil
			end
		end

		local function flushDrag(dt)
			if self._dragStyle == "Smooth" then
				local target = dragTarget
				if not target then
					if not dragging then
						stopDragStep()
					end
					return
				end
				local current = dragCurrent or target
				local blend = 1 - (1 - 0.45) ^ (math.clamp(dt or 0, 0, 0.1) * 60)
				local x = current.X + (target.X - current.X) * blend
				local y = current.Y + (target.Y - current.Y) * blend
				if math.abs(target.X - x) < 0.5 and math.abs(target.Y - y) < 0.5 then
					dragCurrent = target
					dragTarget = nil
					card.Position = UDim2.fromOffset(target.X, target.Y)
					if not dragging then
						stopDragStep()
					end
					return
				end
				dragCurrent = Vector2.new(x, y)
				card.Position = UDim2.fromOffset(x, y)
			else
				local target = dragTarget
				if target then
					dragCurrent = target
					dragTarget = nil
					card.Position = UDim2.fromOffset(target.X, target.Y)
				end
				if not dragging then
					stopDragStep()
				end
			end
		end

		local function ensureDragStep()
			if not self._dragStepConn then
				self._dragStepConn = RunService.RenderStepped:Connect(flushDrag)
			end
		end

		dragFrame.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = true
				dragStart = input.Position
				Tween.CancelProperty(card, "Position")
				local absolute = card.AbsolutePosition
				card.AnchorPoint = Vector2.new(0, 0)
				card.Position = UDim2.fromOffset(absolute.X, absolute.Y)
				startPosition = absolute
				dragCurrent = absolute
				dragTarget = absolute

				if inputEndedConn then
					inputEndedConn:Disconnect()
				end
				inputEndedConn = UserInputService.InputEnded:Connect(function(ended)
					if
						ended.UserInputType == Enum.UserInputType.MouseButton1
						or ended.UserInputType == Enum.UserInputType.Touch
					then
						dragging = false
						if self._dragStyle ~= "Smooth" then
							dragTarget = nil
							dragCurrent = nil
							stopDragStep()
						elseif not dragTarget then
							dragCurrent = nil
							stopDragStep()
						end
						if inputEndedConn then
							inputEndedConn:Disconnect()
							inputEndedConn = nil
						end
					end
				end)
			end
		end)

		self._dragConn = UserInputService.InputChanged:Connect(function(input)
			if
				dragging
				and (
					input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				local delta = input.Position - dragStart
				dragTarget = startPosition + Vector2.new(delta.X, delta.Y)
				ensureDragStep()
			end
		end)
	end

	local headerGroup = new("CanvasGroup", {
		Name = UUID.Static("HeaderGroup"),
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ZIndex = 4,
		Parent = content,
	})
	self._headerGroup = headerGroup

	local tileBase = themeBase(theme)
	local accent = themeAccent(theme)
	local brandTile = new("Frame", {
		Name = UUID.Static("BrandTile"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(18, 35),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = tileFill(accent, tileBase),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = headerGroup,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = brandTile })
	addSheen(brandTile)
	local brandIcon = new("ImageLabel", {
		Name = UUID.Static("BrandIcon"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = self._brandImage,
		ImageColor3 = WHITE,
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 4,
		Parent = brandTile,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = brandIcon })
	rememberTile(self, brandTile, nil)

	local title = new("TextLabel", {
		Name = UUID.Static("Title"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(66, 25),
		Size = UDim2.new(1, -(CONTENT_PAD + 44 + 120), 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 14,
		TextColor3 = themeText(theme),
		TextTransparency = titleTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = headerGroup,
	})
	local subtitle = new("TextLabel", {
		Name = UUID.Static("Subtitle"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(66, 45),
		Size = UDim2.new(1, -(CONTENT_PAD + 44 + 120), 0, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Key System",
		TextSize = 11,
		TextColor3 = themeSecondary(theme),
		TextTransparency = secondaryTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = headerGroup,
	})

	local closeButton = new("ImageButton", {
		Name = UUID.Static("CloseButton"),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -HEADER_INSET, 0, 10),
		Size = UDim2.fromOffset(HEADER_CLOSE, HEADER_CLOSE),
		BackgroundColor3 = themeNeutral(theme),
		BackgroundTransparency = CLOSE_BG_REST,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		ZIndex = 6,
		Parent = content,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = closeButton })
	local closeIcon = new("ImageLabel", {
		Name = UUID.Static("CloseIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = CLOSE_ICON,
		ImageColor3 = themeText(theme),
		ImageTransparency = CLOSE_ICON_REST,
		ZIndex = 6,
		Parent = closeButton,
	})
	closeButton.MouseEnter:Connect(function()
		Tween.Play(closeButton, ICON_IN, { BackgroundTransparency = CLOSE_BG_HOVER })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = CLOSE_ICON_HOVER })
	end)
	closeButton.MouseLeave:Connect(function()
		Tween.Play(closeButton, ICON_OUT, { BackgroundTransparency = CLOSE_BG_REST })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = CLOSE_ICON_REST })
	end)
	rememberHover(self, closeButton, "BackgroundTransparency", CLOSE_BG_REST)
	rememberHover(self, closeIcon, "ImageTransparency", CLOSE_ICON_REST)
	closeButton.MouseButton1Click:Connect(function()
		self:_dismiss()
	end)
	self._closeButton = closeButton
	self._closeIcon = closeIcon

	self._title = title
	self._subtitle = subtitle
	self._shadow = shadow
end

local function buildIntro(self)
	local theme = self._theme

	local body = new("CanvasGroup", {
		Name = UUID.Static("IntroBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = self._content,
	})
	self._introBody = body

	local base = themeBase(theme)
	local neutral = themeNeutral(theme)
	local accent = themeAccent(theme)
	local ringSize = 78
	local ring = new("Frame", {
		Name = UUID.Static("IntroRing"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(ringSize, ringSize),
		BackgroundColor3 = neutral:Lerp(accent, if isDark(base) then 0.26 else 0.14),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
	local comet = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.4, Color3.new(0.62, 0.62, 0.62)),
			ColorSequenceKeypoint.new(0.75, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		}),
		Rotation = 0,
		Parent = ring,
	})

	local halo = new("Frame", {
		Name = UUID.Static("IntroHalo"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(62, 62),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = ring,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = halo })
	self._introHaloTween = Tween.Play(
		halo,
		TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundTransparency = 0.95 }
	)

	local tile = new("Frame", {
		Name = UUID.Static("IntroTile"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = tileFill(accent, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = ring,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = tile })
	addSheen(tile)
	new("ImageLabel", {
		Name = UUID.Static("IntroIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Image = self._brandImage,
		ImageColor3 = WHITE,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Parent = tile,
	})
	rememberTile(self, tile, nil)

	local introTitle = new("TextLabel", {
		Name = UUID.Static("IntroBrand"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, ringSize / 2 + 18),
		Size = UDim2.new(1, -40, 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 15,
		TextColor3 = themeText(theme),
		TextTransparency = titleTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = body,
	})
	local introHint = new("TextLabel", {
		Name = UUID.Static("IntroHint"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, ringSize / 2 + 38),
		Size = UDim2.new(1, -40, 0, 13),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Getting things ready",
		TextSize = 11,
		TextColor3 = themeSecondary(theme),
		TextTransparency = secondaryTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = body,
	})

	self._introRing = ring
	self._introComet = comet
	self._introHalo = halo
	self._introTitle = introTitle
	self._introHint = introHint
	self._introSpin = Tween.StartSpin(comet, { Rotation = 360 }, "SpinBurst")
	self._introFadeTargets = captureFade(body)
end

-- Fills the left half during load, then hands it to the key card stack.
local function buildSplash(self)
	local theme = self._theme
	local accent = themeAccent(theme)
	local version = self._opts.Version

	local splash = new("CanvasGroup", {
		Name = UUID.Static("Splash"),
		Size = UDim2.new(0, SPLIT_X, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = self._content,
	})
	self._splash = splash

	local title = new("TextLabel", {
		Name = UUID.Static("SplashTitle"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, if version ~= nil then -14 else 0),
		Size = UDim2.new(1, -40, 0, 22),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 17,
		TextColor3 = themeText(theme),
		TextTransparency = titleTransparency(theme),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = splash,
	})
	self._splashTitle = title

	local chip = new("Frame", {
		Name = UUID.Static("SplashChip"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 15),
		Size = UDim2.fromOffset(64, 20),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Visible = version ~= nil,
		ZIndex = 3,
		Parent = splash,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = chip })
	local chipText = new("TextLabel", {
		Name = UUID.Static("SplashVersion"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = if version ~= nil then "v" .. tostring(version) else "",
		TextSize = 11,
		TextColor3 = contrastText(accent),
		TextTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = chip,
	})
	self._splashChip = chip
	self._splashChipText = chipText
end

local function buildLoading(self)
	local theme = self._theme
	local base = themeBase(theme)
	local neutral = themeNeutral(theme)
	local accent = themeAccent(theme)

	local body = new("CanvasGroup", {
		Name = UUID.Static("LoadingBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._content,
	})
	self._loadingBody = body

	local statusRow = new("Frame", {
		Name = UUID.Static("StatusRow"),
		Position = UDim2.fromOffset(CONTENT_PAD, 10),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, 40),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = body,
	})

	local statusTile = new("Frame", {
		Name = UUID.Static("StatusTile"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = tileFill(accent, base),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = statusRow,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = statusTile })
	addSheen(statusTile)
	local statusGlyph = new("ImageLabel", {
		Name = UUID.Static("StatusGlyph"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("sparkles") or "rbxassetid://138635884129147",
		ImageColor3 = accentText(accent, isDark(base)),
		ZIndex = 3,
		Parent = statusTile,
	})
	rememberTile(self, statusTile, statusGlyph)

	local statusTitle = new("TextLabel", {
		Name = UUID.Static("StatusTitle"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 52, 0.5, -9),
		Size = UDim2.new(1, -(52 + 58), 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "Preparing",
		TextSize = 14,
		TextColor3 = themePrimary(theme),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = statusRow,
	})
	local statusSub = new("TextLabel", {
		Name = UUID.Static("StatusSub"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 52, 0.5, 9),
		Size = UDim2.new(1, -(52 + 58), 0, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Getting things ready",
		TextSize = 10,
		TextColor3 = themeSecondary(theme),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = statusRow,
	})

	local percentChip = new("Frame", {
		Name = UUID.Static("PercentChip"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(48, 22),
		BackgroundColor3 = accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = statusRow,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = percentChip })
	local percentHolder = new("Frame", {
		Name = UUID.Static("Percent"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = percentChip,
	})
	local percent = Odometer.new(percentHolder, {
		textSize = 12,
		height = 14,
		alignment = Enum.HorizontalAlignment.Center,
		textColor = contrastText(accent),
	})
	percent:snap("0%")

	local barTrack = new("Frame", {
		Name = UUID.Static("BarTrack"),
		Position = UDim2.fromOffset(CONTENT_PAD, 58),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, 6),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barTrack })
	local fill = new("Frame", {
		Name = UUID.Static("BarFill"),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Parent = barTrack,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local fillGradient = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, accent),
			ColorSequenceKeypoint.new(1, theme.PrimaryColor or Color3.fromRGB(13, 44, 177)),
		}),
		Rotation = 25,
		Parent = fill,
	})
	local sheen = new("Frame", {
		Name = UUID.Static("BarSheen"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = fill,
	})
	local sheenGradient = new("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 1),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(0.7, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(-0.6, 0),
		Parent = sheen,
	})

	local stepsHeight = STEPS_PAD + #self._steps * STEPS_ROW_H
	local stepsCard = new("Frame", {
		Name = UUID.Static("Steps"),
		Position = UDim2.fromOffset(CONTENT_PAD, STEPS_TOP),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, stepsHeight),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = stepsCard })
	local stepsGradient = new("UIGradient", { Parent = stepsCard })
	stampCardGradient(stepsGradient, theme, accent)
	rememberGradient(self, stepsGradient, accent, true)
	rememberGlassCard(self, stepsCard)
	local stepsStroke = new("UIStroke", {
		Parent = stepsCard,
		Color = cardBorderColor(theme, nil),
		Transparency = 0.5,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	rememberCardStroke(self, stepsStroke, nil)
	local stepsPad = new("UIPadding", { Parent = stepsCard })
	stepsPad.PaddingTop = UDim.new(0, 8)
	stepsPad.PaddingBottom = UDim.new(0, 8)
	stepsPad.PaddingLeft = UDim.new(0, 10)
	stepsPad.PaddingRight = UDim.new(0, 12)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = stepsCard,
	})

	local rows = {}
	for index, step in ipairs(self._steps) do
		local row = new("Frame", {
			Name = UUID.Static("StepRow"),
			Size = UDim2.new(1, 0, 0, STEPS_ROW_H),
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = stepsCard,
		})
		local tile = new("Frame", {
			Name = UUID.Static("StepTile"),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(20, 20),
			BackgroundColor3 = neutralTile(neutral),
			BorderSizePixel = 0,
			Parent = row,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 7), Parent = tile })
		local glyph = new("ImageLabel", {
			Name = UUID.Static("StepGlyph"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = IconProvider.Get(step.Icon, "circle"),
			ImageColor3 = themeSecondary(theme),
			ImageTransparency = 0.35,
			Parent = tile,
		})
		local label = new("TextLabel", {
			Name = UUID.Static("StepLabel"),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 30, 0.5, 0),
			Size = UDim2.new(1, -(30 + 66), 1, 0),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = step.Label,
			TextSize = 12,
			TextColor3 = themeSecondary(theme),
			TextTransparency = 0.15,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		local status = new("TextLabel", {
			Name = UUID.Static("StepStatus"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -2, 0.5, 0),
			Size = UDim2.fromOffset(58, 14),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = "Queued",
			TextSize = 10,
			TextColor3 = themeSecondary(theme),
			TextTransparency = 0.45,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		rows[index] = {
			Tile = tile,
			Glyph = glyph,
			Label = label,
			Status = status,
			Icon = IconProvider.Get(step.Icon, "circle"),
			State = "pending",
		}
	end

	local loadingHint = new("TextLabel", {
		Name = UUID.Static("LoadingHint"),
		Position = UDim2.fromOffset(CONTENT_PAD, STEPS_TOP + stepsHeight + HINT_GAP),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, HINT_H),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "This only takes a moment.",
		TextSize = 10,
		TextColor3 = themeSecondary(theme),
		TextTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})
	self._loadingHint = loadingHint

	self._stepRows = rows
	self._stepIndex = 1
	self._statusRow = statusRow
	self._statusTile = statusTile
	self._statusGlyph = statusGlyph
	self._statusTitle = statusTitle
	self._statusSub = statusSub
	self._percentChip = percentChip
	self._barTrack = barTrack
	self._barFill = fill
	self._barGradient = fillGradient
	self._sheenGradient = sheenGradient
	self._sheenSpin = Tween.StartSpin(sheenGradient, { Offset = Vector2.new(1, 0) }, "SpinBurst")
	self._stepsCard = stepsCard
	self._percent = percent
	self._loadingFadeTargets = captureFade(body)
end

local function paintStepRow(self, row, state)
	if not row then
		return
	end
	local theme = self._theme
	local base = themeBase(theme)
	local neutral = themeNeutral(theme)
	local accent = themeAccent(theme)
	local secondary = themeSecondary(theme)
	local primary = themePrimary(theme)
	local onDark = isDark(base)
	row.State = state
	if row.Pulse then
		Tween.Cancel(row.Pulse)
		row.Pulse = nil
	end
	row.Tile.BackgroundTransparency = 0
	row.Glyph.ImageTransparency = 0
	row.Label.TextTransparency = 0
	row.Status.TextTransparency = 0

	if state == "done" then
		row.Tile.BackgroundColor3 = tileFill(SUCCESS_COLOR, base)
		IconProvider.Apply(row.Glyph, "check", row.Icon)
		row.Glyph.ImageColor3 = accentText(SUCCESS_COLOR, onDark)
		row.Label.TextColor3 = secondary
		row.Status.Text = "Done"
		row.Status.TextColor3 = accentText(SUCCESS_COLOR, onDark)
	elseif state == "failed" then
		row.Tile.BackgroundColor3 = tileFill(ERROR_COLOR, base)
		IconProvider.Apply(row.Glyph, "x", row.Icon)
		row.Glyph.ImageColor3 = accentText(ERROR_COLOR, onDark)
		row.Label.TextColor3 = primary
		row.Status.Text = "Failed"
		row.Status.TextColor3 = accentText(ERROR_COLOR, onDark)
	elseif state == "active" then
		row.Tile.BackgroundColor3 = tileFill(accent, base)
		row.Glyph.Image = row.Icon
		row.Glyph.ImageColor3 = accentText(accent, onDark)
		row.Label.TextColor3 = primary
		row.Status.Text = "Working"
		row.Status.TextColor3 = accentText(accent, onDark)
		row.Pulse =
			Tween.Play(row.Tile, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), {
				BackgroundTransparency = 0.3,
			})
	else
		row.Tile.BackgroundColor3 = neutralTile(neutral)
		row.Glyph.Image = row.Icon
		row.Glyph.ImageColor3 = secondary
		row.Glyph.ImageTransparency = 0.35
		row.Label.TextColor3 = secondary
		row.Label.TextTransparency = 0.15
		row.Status.Text = "Queued"
		row.Status.TextColor3 = secondary
		row.Status.TextTransparency = 0.45
	end
end

local function setStepState(self, index, state)
	paintStepRow(self, self._stepRows[index], state)
end

local function setProgress(self, fraction, label)
	if not self._card then
		return
	end
	fraction = math.clamp(fraction, 0, 1)
	Tween.Play(self._barFill, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(fraction, 1),
	})
	self._percent:to(math.floor(fraction * 100 + 0.5) .. "%", true)
	if label and self._statusSub then
		self._statusSub.Text = string.format("Step %d of %d · %s", self._stepIndex or 1, #self._steps, label)
	end
end

local function copyLink(self, url, title, description)
	if url == nil or url == "" then
		Notification.new(self._notifHolder, {
			Type = "Error",
			Title = "No link",
			Description = "The link isn't configured yet.",
			Duration = 4,
		}, self._theme):Show()
		return
	end
	if KeyServices.CopyToClipboard(url) then
		Notification.new(self._notifHolder, {
			Type = "Variable",
			Title = title or "Link copied",
			Description = description or "Open it in your browser to grab a key.",
			Duration = 4,
		}, self._theme):Show()
	else
		Notification.new(self._notifHolder, {
			Type = "Alert",
			Title = "Key link",
			Description = url,
			Duration = 7,
		}, self._theme):Show()
	end
end

local function chipWidth(text)
	local ok, size =
		pcall(TextService.GetTextSize, TextService, text, 10, Enum.Font.GothamMedium, Vector2.new(1000, 20))
	local width = ok and size.X or (#text * 6)
	return math.clamp(width + 34, 78, 148)
end

local function buildKeyPhase(self)
	local theme = self._theme
	local base = themeBase(theme)
	local neutral = themeNeutral(theme)
	local accent = themeAccent(theme)
	local secondary = themeSecondary(theme)
	local primary = themePrimary(theme)

	local body = new("CanvasGroup", {
		Name = UUID.Static("KeyBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._content,
	})
	self._keyBody = body

	----------------------------------------------------------------- left panel
	local leftPanel = new("CanvasGroup", {
		Name = UUID.Static("LeftPanel"),
		Size = UDim2.new(0, SPLIT_X, 1, 0),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._content,
	})
	self._leftPanel = leftPanel
	self._leftCards = {}
	self._leftStrokes = {}
	local leftY = LEFT_TOP

	local function shell(name, x, y, w, h, tint)
		local card = new("CanvasGroup", {
			Name = UUID.Static(name),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = neutral,
			BackgroundTransparency = CARD_BG_REST,
			BorderSizePixel = 0,
			GroupTransparency = 1,
			ZIndex = 3,
			Parent = leftPanel,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = card })
		local gradient = new("UIGradient", { Parent = card })
		local gradientTint = tint or accent
		stampCardGradient(gradient, theme, gradientTint)
		rememberGradient(self, gradient, gradientTint, tint == nil)
		local border = new("UIStroke", {
			Parent = card,
			Color = cardBorderColor(theme, tint),
			Transparency = 0.5,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		})
		rememberCardStroke(self, border, tint)
		self._leftStrokes[card] = border
		rememberGlassCard(self, card)
		return card, gradient
	end

	local function hover(card, gradient)
		card.MouseEnter:Connect(function()
			Tween.Play(card, LIFT, { BackgroundTransparency = CARD_BG_HOVER })
			Tween.Play(gradient, LIFT, { Offset = Vector2.new(0.08, 0.08) })
		end)
		card.MouseLeave:Connect(function()
			Tween.Play(card, LIFT, { BackgroundTransparency = CARD_BG_REST })
			Tween.Play(gradient, LIFT, { Offset = Vector2.zero })
		end)
		rememberHover(self, card, "BackgroundTransparency", CARD_BG_REST)
		rememberHover(self, gradient, "Offset", Vector2.zero)
	end

	local function register(card, height)
		card:SetAttribute("RestY", leftY)
		self._leftCards[#self._leftCards + 1] = card
		leftY += height + CARD_GAP
	end

	-- CanvasGroup takes no input, so clicks land on this layer above the card.
	local function clickArea(card)
		local button = new("TextButton", {
			Name = UUID.Static("ClickArea"),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 5,
			Parent = card,
		})
		return button
	end

	----------------------------------------------------------------- executor
	local execName = getExecutorName()
	local execStatus, execColor = getExecutorStatus()
	local onDark = isDark(base)
	local execCard = shell("ExecutorCard", CONTENT_PAD, leftY, PANEL_W, 88)
	register(execCard, 88)

	local execTile = new("Frame", {
		Name = UUID.Static("ExecutorTile"),
		Position = UDim2.fromOffset(16, 21),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = tileFill(accent, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = execCard,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 13), Parent = execTile })
	addSheen(execTile)
	local execGlyph = new("ImageLabel", {
		Name = UUID.Static("ExecutorGlyph"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("terminal", "code"),
		ImageColor3 = accentText(accent, onDark),
		ZIndex = 3,
		Parent = execTile,
	})
	rememberTile(self, execTile, execGlyph)

	local chipW = math.clamp(#execStatus * 5.8 + 30, 70, 100)
	local statusChip = new("Frame", {
		Name = UUID.Static("ExecutorStatus"),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 17),
		Size = UDim2.fromOffset(chipW, 22),
		BackgroundColor3 = tintedFill(neutral, execColor),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = execCard,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = statusChip })
	local statusDot = new("Frame", {
		Name = UUID.Static("StatusDot"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(7, 7),
		BackgroundColor3 = execColor,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = statusChip,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = statusDot })
	local statusLabel = new("TextLabel", {
		Name = UUID.Static("StatusLabel"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 21, 0.5, 0),
		Size = UDim2.new(1, -25, 1, 0),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = execStatus,
		TextSize = 9,
		TextColor3 = accentText(execColor, onDark),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = statusChip,
	})

	local execCaption = new("TextLabel", {
		Name = UUID.Static("ExecutorCaption"),
		Position = UDim2.fromOffset(74, 22),
		Size = UDim2.fromOffset(PANEL_W - 74 - 128, 12),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "EXECUTOR",
		TextSize = 9,
		TextColor3 = accentText(accent, onDark),
		TextTransparency = 0.1,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	local execNameLabel = new("TextLabel", {
		Name = UUID.Static("ExecutorName"),
		Position = UDim2.fromOffset(74, 35),
		Size = UDim2.fromOffset(PANEL_W - 74 - 14, 20),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = execName,
		TextSize = 15,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	local execHint = new("TextLabel", {
		Name = UUID.Static("ExecutorHint"),
		Position = UDim2.fromOffset(74, 55),
		Size = UDim2.fromOffset(PANEL_W - 74 - 14, 12),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Detected on this device",
		TextSize = 9,
		TextColor3 = secondary,
		TextTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	self._execCaption = execCaption
	self._execNameLabel = execNameLabel
	self._execHint = execHint
	self._execColor = execColor
	self._statusChip = statusChip
	self._statusLabel = statusLabel

	----------------------------------------------------------------- discord
	if self._discordLink or self._discordGuildId then
		local dcW = PANEL_W - 24
		local dcCard, dcGradient = shell("DiscordCard", CONTENT_PAD, leftY, dcW, 102, DISCORD_TINT)
		register(dcCard, 102)
		hover(dcCard, dcGradient)

		local dcTile = new("Frame", {
			Name = UUID.Static("DiscordTile"),
			Position = UDim2.fromOffset(16, 17),
			Size = UDim2.fromOffset(68, 68),
			BackgroundColor3 = tileFill(DISCORD_TINT, base),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = dcCard,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 15), Parent = dcTile })
		if self._discordImage then
			local dcImage = new("ImageLabel", {
				Name = UUID.Static("DiscordImage"),
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = self._discordImage,
				ScaleType = Enum.ScaleType.Crop,
				ZIndex = 3,
				Parent = dcTile,
			})
			new("UICorner", { CornerRadius = UDim.new(0, 15), Parent = dcImage })
		else
			addSheen(dcTile)
			local dcGlyph = new("ImageLabel", {
				Name = UUID.Static("DiscordGlyph"),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(28, 28),
				BackgroundTransparency = 1,
				Image = IconProvider.Get("message-circle", "users"),
				ImageColor3 = accentText(DISCORD_TINT, isDark(base)),
				ZIndex = 3,
				Parent = dcTile,
			})
			rememberTile(self, dcTile, dcGlyph, DISCORD_TINT)
		end

		local dcTitle = new("TextLabel", {
			Name = UUID.Static("DiscordTitle"),
			Position = UDim2.fromOffset(98, 23),
			Size = UDim2.fromOffset(dcW - 98 - 50, 18),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			Text = "Discord",
			TextSize = 14,
			TextColor3 = primary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = dcCard,
		})
		local dcSub = new("TextLabel", {
			Name = UUID.Static("DiscordSub"),
			Position = UDim2.fromOffset(98, 43),
			Size = UDim2.fromOffset(dcW - 98 - 40, 13),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = "Tap to copy the invite",
			TextSize = 10,
			TextColor3 = secondary,
			TextTransparency = 0.2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = dcCard,
		})
		local successHex = string.format(
			"#%02X%02X%02X",
			math.floor(SUCCESS_COLOR.R * 255 + 0.5),
			math.floor(SUCCESS_COLOR.G * 255 + 0.5),
			math.floor(SUCCESS_COLOR.B * 255 + 0.5)
		)
		local dcStats = new("TextLabel", {
			Name = UUID.Static("DiscordStats"),
			Position = UDim2.fromOffset(98, 61),
			Size = UDim2.fromOffset(dcW - 98 - 40, 14),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			RichText = true,
			Text = "Connecting…",
			TextSize = 10,
			TextColor3 = secondary,
			TextTransparency = 0.1,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = dcCard,
		})
		local dcGo = new("ImageLabel", {
			Name = UUID.Static("DiscordGo"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = IconProvider.Get("arrow-up-right", "chevron-right"),
			ImageColor3 = accentText(DISCORD_TINT, onDark),
			ImageTransparency = 0.45,
			ZIndex = 3,
			Parent = dcCard,
		})
		dcCard.MouseEnter:Connect(function()
			Tween.Play(dcGo, "Fast", { ImageTransparency = 0 })
		end)
		dcCard.MouseLeave:Connect(function()
			Tween.Play(dcGo, "Fast", { ImageTransparency = 0.45 })
		end)
		rememberHover(self, dcGo, "ImageTransparency", 0.45)

		local dcRefresh = new("TextButton", {
			Name = UUID.Static("DiscordRefresh"),
			Position = UDim2.fromOffset(dcW - 42, 10),
			Size = UDim2.fromOffset(28, 28),
			BackgroundColor3 = neutral,
			BackgroundTransparency = CARD_BG_REST,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			-- Must stay above the card's full-size ClickArea (ZIndex 5) or the click copies the invite.
			ZIndex = 6,
			Parent = dcCard,
		})
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dcRefresh })
		local dcRefreshIcon = new("ImageLabel", {
			Name = UUID.Static("RefreshIcon"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(13, 13),
			BackgroundTransparency = 1,
			Image = IconProvider.Get("refresh-cw", "rotate-cw"),
			ImageColor3 = accent,
			ImageTransparency = 0.2,
			ZIndex = 6,
			Parent = dcRefresh,
		})
		bindHover(
			self,
			dcRefresh,
			{ BackgroundTransparency = CARD_BG_HOVER },
			{ BackgroundTransparency = CARD_BG_REST },
			dcRefreshIcon,
			{ ImageTransparency = 0 },
			{ ImageTransparency = 0.2 }
		)
		dcRefresh.MouseButton1Click:Connect(function()
			self:_refreshDiscord(true)
		end)
		if self._discordLink then
			clickArea(dcCard).MouseButton1Click:Connect(function()
				copyLink(self, self._discordLink)
			end)
		end

		self._dcCard = dcCard
		self._dcTitle = dcTitle
		self._dcSub = dcSub
		self._dcStats = dcStats
		self._dcSuccessHex = successHex
		self._dcRefresh = dcRefresh
		self._dcRefreshIcon = dcRefreshIcon
		self._dcGo = dcGo
	end

	----------------------------------------------------------------- premium
	if self._premiumLink then
		local premiumW = PANEL_W - 56
		local premiumCard, premiumGradient = shell("PremiumCard", CONTENT_PAD, leftY, premiumW, 64, PREMIUM_TINT)
		register(premiumCard, 64)
		hover(premiumCard, premiumGradient)

		local premiumTile = new("Frame", {
			Name = UUID.Static("PremiumTile"),
			Position = UDim2.fromOffset(16, 13),
			Size = UDim2.fromOffset(38, 38),
			BackgroundColor3 = tileFill(PREMIUM_TINT, base),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = premiumCard,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = premiumTile })
		addSheen(premiumTile)
		local premiumGlyph = new("ImageLabel", {
			Name = UUID.Static("PremiumGlyph"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(19, 19),
			BackgroundTransparency = 1,
			Image = IconProvider.Get("crown", "gem"),
			ImageColor3 = accentText(PREMIUM_TINT, onDark),
			ZIndex = 3,
			Parent = premiumTile,
		})
		rememberTile(self, premiumTile, premiumGlyph, PREMIUM_TINT)

		local premiumTitle = new("TextLabel", {
			Name = UUID.Static("PremiumTitle"),
			Position = UDim2.fromOffset(66, 16),
			Size = UDim2.fromOffset(premiumW - 66 - 46, 17),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			Text = self._premiumTitle or "Purchase premium",
			TextSize = 13,
			TextColor3 = primary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = premiumCard,
		})
		local premiumSub = new("TextLabel", {
			Name = UUID.Static("PremiumSub"),
			Position = UDim2.fromOffset(66, 34),
			Size = UDim2.fromOffset(premiumW - 66 - 46, 13),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = self._premiumDescription or "Unlock more with a premium key",
			TextSize = 9,
			TextColor3 = secondary,
			TextTransparency = 0.2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = premiumCard,
		})
		local premiumWell = new("Frame", {
			Name = UUID.Static("PremiumWell"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = tintedFill(neutral, PREMIUM_TINT),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = premiumCard,
		})
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = premiumWell })
		local premiumChevron = new("ImageLabel", {
			Name = UUID.Static("PremiumChevron"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = IconProvider.Get("arrow-up-right", "chevron-right"),
			ImageColor3 = accentText(PREMIUM_TINT, onDark),
			ImageTransparency = 0.3,
			ZIndex = 3,
			Parent = premiumWell,
		})
		premiumCard.MouseEnter:Connect(function()
			Tween.Play(premiumChevron, "Fast", { ImageTransparency = 0 })
		end)
		premiumCard.MouseLeave:Connect(function()
			Tween.Play(premiumChevron, "Fast", { ImageTransparency = 0.3 })
		end)
		rememberHover(self, premiumChevron, "ImageTransparency", 0.3)
		clickArea(premiumCard).MouseButton1Click:Connect(function()
			copyLink(self, self._premiumLink, "Premium link copied", "Open it in your browser to continue.")
		end)

		self._premiumTitleLabel = premiumTitle
		self._premiumSubLabel = premiumSub
		self._premiumWell = premiumWell
		self._premiumChevron = premiumChevron
	end

	------------------------------------------------------------------ right side
	local keyEyebrow = new("TextLabel", {
		Name = UUID.Static("KeyEyebrow"),
		Position = UDim2.fromOffset(CONTENT_PAD, 14),
		Size = UDim2.fromOffset(PANEL_W, 10),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "KEY SYSTEM",
		TextSize = 9,
		TextColor3 = accent,
		TextTransparency = 0.1,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})
	self._keyEyebrow = keyEyebrow
	local heading = new("TextLabel", {
		Name = UUID.Static("KeyHeading"),
		Position = UDim2.fromOffset(CONTENT_PAD, 27),
		Size = UDim2.fromOffset(PANEL_W, 28),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "Enter your key",
		TextSize = 21,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})
	local keySub = new("TextLabel", {
		Name = UUID.Static("KeySub"),
		Position = UDim2.fromOffset(CONTENT_PAD, 61),
		Size = UDim2.fromOffset(PANEL_W, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "One check, then your key is saved on this device.",
		TextSize = 10,
		TextColor3 = secondary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = body,
	})
	self._keyHeading = heading
	self._keySub = keySub

	local field = new("TextBox", {
		Name = UUID.Static("KeyInput"),
		Position = UDim2.fromOffset(CONTENT_PAD, 92),
		Size = UDim2.fromOffset(PANEL_W, 44),
		BackgroundColor3 = neutral,
		BackgroundTransparency = FIELD_BG_REST,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		PlaceholderText = "Paste or type your key",
		PlaceholderColor3 = secondary,
		Text = "",
		TextSize = 13,
		TextColor3 = primary,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = field })
	local PAD = 12
	local padding = new("UIPadding", { Parent = field })
	padding.PaddingLeft = UDim.new(0, PAD + 26)
	padding.PaddingRight = UDim.new(0, 50)

	local keyIcon = new("ImageLabel", {
		Name = UUID.Static("KeyIcon"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, -25, 0.5, 0),
		Size = UDim2.fromOffset(15, 15),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("key", "link"),
		ImageColor3 = accent,
		ZIndex = 3,
		Parent = field,
	})

	local function paintFieldFocus(focused, live)
		if not self._field or not self._field.Parent then
			return
		end
		local neutralNow = themeNeutral(live)
		local accentNow = themeAccent(live)
		Tween.Play(self._field, "Smooth", {
			BackgroundColor3 = if focused then neutralNow:Lerp(accentNow, 0.12) else neutralNow,
			BackgroundTransparency = if focused then FIELD_BG_FOCUS else FIELD_BG_REST,
		})
	end

	field.Focused:Connect(function()
		self._fieldFocused = true
		paintFieldFocus(true, self._theme or theme)
	end)
	field.FocusLost:Connect(function(enterPressed)
		self._fieldFocused = false
		paintFieldFocus(false, self._theme or theme)
		if enterPressed then
			self:_submitKey()
		end
	end)
	self._field = field
	self._fieldFocused = false
	self._keyIcon = keyIcon

	local paste = new("TextButton", {
		Name = UUID.Static("PasteKey"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -CONTENT_PAD - 7, 0, 92 + 22),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 4,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = paste })
	local pasteIcon = new("ImageLabel", {
		Name = UUID.Static("PasteIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("clipboard-paste", "clipboard"),
		ImageColor3 = accent,
		ImageTransparency = 0.15,
		ZIndex = 4,
		Parent = paste,
	})
	bindHover(
		self,
		paste,
		{ BackgroundTransparency = CARD_BG_HOVER },
		{ BackgroundTransparency = CARD_BG_REST },
		pasteIcon,
		{ ImageTransparency = 0 },
		{ ImageTransparency = 0.15 }
	)
	paste.MouseButton1Click:Connect(function()
		self:_pasteKey()
	end)
	self._paste = paste
	self._pasteIcon = pasteIcon

	local savedHolder = new("ScrollingFrame", {
		Name = UUID.Static("SavedKeys"),
		Position = UDim2.fromOffset(CONTENT_PAD, 146),
		Size = UDim2.fromOffset(PANEL_W, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		-- No bar here on purpose: the chips are 24 px tall and would cover it.
		ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 3,
		Parent = body,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = savedHolder,
	})
	self._savedHolder = savedHolder
	self._savedChips = {}

	local continue = new("TextButton", {
		Name = UUID.Static("Continue"),
		Position = UDim2.fromOffset(CONTENT_PAD, 178),
		Size = UDim2.fromOffset(PANEL_W - 136, 44),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "Continue",
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = continue })
	continue.MouseEnter:Connect(function()
		local live = themeAccent(self._theme or theme)
		Tween.Play(continue, LIFT, { BackgroundColor3 = live:Lerp(Color3.new(1, 1, 1), 0.12) })
	end)
	continue.MouseLeave:Connect(function()
		Tween.Play(continue, LIFT, { BackgroundColor3 = themeAccent(self._theme or theme) })
	end)
	rememberHover(self, continue, "BackgroundColor3", accent)
	self._continue = continue
	continue.MouseButton1Click:Connect(function()
		self:_submitKey()
	end)

	local getKey = new("TextButton", {
		Name = UUID.Static("GetKey"),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -CONTENT_PAD, 0, 178),
		Size = UDim2.fromOffset(128, 44),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Get a key",
		TextSize = 12,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = getKey })
	local getKeyIcon = new("ImageLabel", {
		Name = UUID.Static("LinkIcon"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("link", "external-link"),
		ImageColor3 = accent,
		ZIndex = 3,
		Parent = getKey,
	})
	bindHover(self, getKey, { BackgroundTransparency = CARD_BG_HOVER }, { BackgroundTransparency = CARD_BG_REST })
	getKey.MouseButton1Click:Connect(function()
		local url = self._validator:GetKeyLink()
		copyLink(self, url)
	end)
	self._getKey = getKey
	self._getKeyIcon = getKeyIcon

	local historyCard = new("Frame", {
		Name = UUID.Static("HistoryCard"),
		Position = UDim2.fromOffset(CONTENT_PAD, 236),
		Size = UDim2.fromOffset(PANEL_W, 62),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = historyCard })
	local historyGradient = new("UIGradient", { Parent = historyCard })
	stampCardGradient(historyGradient, theme, accent)
	rememberGradient(self, historyGradient, accent, true)
	local historyStroke = new("UIStroke", {
		Parent = historyCard,
		Color = cardBorderColor(theme, nil),
		Transparency = 0.5,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
	rememberCardStroke(self, historyStroke, nil)
	rememberGlassCard(self, historyCard)

	local historyTile = new("Frame", {
		Name = UUID.Static("IconTile"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = tileFill(accent, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = historyCard,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = historyTile })
	addSheen(historyTile)
	local historyGlyph = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("history", "clock"),
		ImageColor3 = accentText(accent, isDark(base)),
		ZIndex = 3,
		Parent = historyTile,
	})
	rememberTile(self, historyTile, historyGlyph)

	local historyTitle = new("TextLabel", {
		Name = UUID.Static("HistoryTitle"),
		Position = UDim2.fromOffset(56, 13),
		Size = UDim2.fromOffset(PANEL_W - 56 - 92, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "Key history",
		TextSize = 12,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = historyCard,
	})
	local historySub = new("TextLabel", {
		Name = UUID.Static("HistorySub"),
		Position = UDim2.fromOffset(56, 31),
		Size = UDim2.fromOffset(PANEL_W - 56 - 92, 13),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "",
		TextSize = 10,
		TextColor3 = secondary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = historyCard,
	})

	local clearSaved = new("TextButton", {
		Name = UUID.Static("ClearSaved"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(78, 26),
		BackgroundColor3 = neutral,
		BackgroundTransparency = CARD_BG_REST,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Clear",
		TextSize = 10,
		TextColor3 = primary,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = false,
		ZIndex = 4,
		Parent = historyCard,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = clearSaved })
	bindHover(self, clearSaved, { BackgroundTransparency = CARD_BG_HOVER }, { BackgroundTransparency = CARD_BG_REST })
	clearSaved.MouseButton1Click:Connect(function()
		self:_clearSavedKeys()
	end)
	self._historyTitle = historyTitle
	self._historySub = historySub
	self._clearSaved = clearSaved

	local footIcon = new("ImageLabel", {
		Name = UUID.Static("FootIcon"),
		Position = UDim2.fromOffset(CONTENT_PAD, 309),
		Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		Image = IconProvider.Get("shield-check", "shield"),
		ImageColor3 = accent,
		ImageTransparency = 0.25,
		ZIndex = 3,
		Parent = body,
	})
	local footText = new("TextLabel", {
		Name = UUID.Static("FootText"),
		Position = UDim2.fromOffset(CONTENT_PAD + 18, 307),
		Size = UDim2.fromOffset(PANEL_W - 18, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Saved locally. Never shared.",
		TextSize = 9,
		TextColor3 = secondary,
		TextTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = body,
	})
	self._footIcon = footIcon
	self._footText = footText

	local notifHolder = new("Frame", {
		Name = UUID.Static("Notifications"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = false,
		ZIndex = 999,
		Parent = self._gui,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = notifHolder,
	})
	local notifPadding = new("UIPadding", { Parent = notifHolder })
	notifPadding.PaddingBottom = UDim.new(0, 14)
	self._notifHolder = notifHolder

	self._keyFadeTargets = captureFade(body)
	self:_rebuildSavedKeys()
	self:_updateHistory()
end
local function restampKeyPhase(self, theme)
	local neutral = themeNeutral(theme)
	local accent = themeAccent(theme)
	local secondary = themeSecondary(theme)
	local primaryText = themePrimary(theme)
	local base = themeBase(theme)
	local onDark = isDark(base)

	if self._field then
		Tween.CancelProperty(self._field, "BackgroundColor3")
		Tween.CancelProperty(self._field, "BackgroundTransparency")
		local focused = self._fieldFocused == true
		self._field.BackgroundColor3 = if focused then neutral:Lerp(accent, 0.12) else neutral
		self._field.BackgroundTransparency = if focused then FIELD_BG_FOCUS else FIELD_BG_REST
		self._field.TextColor3 = primaryText
		self._field.PlaceholderColor3 = secondary
	end
	if self._keyIcon then
		self._keyIcon.ImageColor3 = accent
	end
	if self._paste then
		Tween.CancelProperty(self._paste, "BackgroundTransparency")
		self._paste.BackgroundColor3 = neutral
		self._paste.BackgroundTransparency = CARD_BG_REST
	end
	if self._pasteIcon then
		Tween.CancelProperty(self._pasteIcon, "ImageTransparency")
		self._pasteIcon.ImageColor3 = accent
		self._pasteIcon.ImageTransparency = 0.15
	end
	if self._continue then
		Tween.CancelProperty(self._continue, "BackgroundColor3")
		self._continue.BackgroundColor3 = accent
		self._continue.TextColor3 = Color3.new(1, 1, 1)
	end
	if self._getKey then
		Tween.CancelProperty(self._getKey, "BackgroundTransparency")
		self._getKey.BackgroundColor3 = neutral
		self._getKey.BackgroundTransparency = CARD_BG_REST
		self._getKey.TextColor3 = primaryText
	end
	if self._getKeyIcon then
		self._getKeyIcon.ImageColor3 = accent
	end
	if self._keyEyebrow then
		self._keyEyebrow.TextColor3 = accent
	end
	if self._keyHeading then
		self._keyHeading.TextColor3 = primaryText
	end
	if self._keySub then
		self._keySub.TextColor3 = secondary
	end
	if self._footIcon then
		self._footIcon.ImageColor3 = accent
	end
	if self._footText then
		self._footText.TextColor3 = secondary
	end
	if self._execNameLabel then
		self._execNameLabel.TextColor3 = primaryText
	end
	if self._execCaption then
		self._execCaption.TextColor3 = accentText(accent, onDark)
	end
	if self._execHint then
		self._execHint.TextColor3 = secondary
	end
	if self._statusChip then
		self._statusChip.BackgroundColor3 = tintedFill(neutral, self._execColor or accent)
	end
	if self._statusLabel then
		self._statusLabel.TextColor3 = accentText(self._execColor or accent, onDark)
	end
	if self._dcTitle then
		self._dcTitle.TextColor3 = primaryText
	end
	if self._dcSub then
		self._dcSub.TextColor3 = secondary
	end
	if self._dcStats then
		self._dcStats.TextColor3 = secondary
	end
	if self._dcGo then
		Tween.CancelProperty(self._dcGo, "ImageTransparency")
		self._dcGo.ImageColor3 = accentText(DISCORD_TINT, onDark)
		self._dcGo.ImageTransparency = 0.45
	end
	if self._dcRefresh then
		Tween.CancelProperty(self._dcRefresh, "BackgroundTransparency")
		self._dcRefresh.BackgroundColor3 = neutral
		self._dcRefresh.BackgroundTransparency = CARD_BG_REST
	end
	if self._dcRefreshIcon then
		Tween.CancelProperty(self._dcRefreshIcon, "ImageTransparency")
		self._dcRefreshIcon.ImageColor3 = accent
		self._dcRefreshIcon.ImageTransparency = 0.2
	end
	if self._premiumTitleLabel then
		self._premiumTitleLabel.TextColor3 = primaryText
	end
	if self._premiumSubLabel then
		self._premiumSubLabel.TextColor3 = secondary
	end
	if self._premiumWell then
		self._premiumWell.BackgroundColor3 = tintedFill(neutral, PREMIUM_TINT)
	end
	if self._premiumChevron then
		Tween.CancelProperty(self._premiumChevron, "ImageTransparency")
		self._premiumChevron.ImageColor3 = accentText(PREMIUM_TINT, onDark)
		self._premiumChevron.ImageTransparency = 0.3
	end
	if self._historyTitle then
		self._historyTitle.TextColor3 = primaryText
	end
	if self._historySub then
		self._historySub.TextColor3 = secondary
	end
	if self._clearSaved then
		Tween.CancelProperty(self._clearSaved, "BackgroundTransparency")
		self._clearSaved.BackgroundColor3 = neutral
		self._clearSaved.BackgroundTransparency = CARD_BG_REST
		self._clearSaved.TextColor3 = primaryText
	end
	local window = theme.WindowColor or FALLBACK_POPUP
	local artBase = neutral:Lerp(accent, if isDark(neutral) then 0.1 else 0)
	if self._artWash then
		self._artWash.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, artBase:Lerp(accent, 0.26)),
			ColorSequenceKeypoint.new(1, artBase),
		})
	end
	if self._artMark then
		self._artMark.ImageColor3 = WHITE
	end
	for _, scrim in ipairs({ self._topScrim, self._bottomScrim }) do
		if scrim then
			scrim.BackgroundColor3 = window
		end
	end
	for _, entry in ipairs(self._cardStrokes or {}) do
		if entry.Stroke.Parent then
			entry.Stroke.Color = cardBorderColor(theme, entry.Tint)
		end
	end

	for _, card in ipairs(self._glassCards or {}) do
		if card.Parent then
			Tween.CancelProperty(card, "BackgroundTransparency")
			card.BackgroundColor3 = neutral
			card.BackgroundTransparency = CARD_BG_REST
		end
	end
	restampTiles(self, theme)
	self:_rebuildSavedKeys()
end
local function buildSuccess(self)
	local theme = self._theme
	local base = themeBase(theme)
	local onDark = isDark(base)

	local body = new("CanvasGroup", {
		Name = UUID.Static("SuccessBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._content,
	})
	self._successBody = body

	local ringSize = 76
	local badge = new("Frame", {
		Name = UUID.Static("SuccessBadge"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(ringSize, ringSize),
		BackgroundColor3 = tileFill(SUCCESS_COLOR, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	addSheen(badge)
	rememberTile(self, badge, nil, SUCCESS_COLOR)

	local check = new("Frame", {
		Name = UUID.Static("Check"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = badge,
	})
	local barShort = new("Frame", {
		Name = UUID.Static("CheckShort"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(9, 22),
		Size = UDim2.fromOffset(0, 5),
		Rotation = 45,
		BackgroundColor3 = accentText(SUCCESS_COLOR, onDark),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = check,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barShort })
	local barLong = new("Frame", {
		Name = UUID.Static("CheckLong"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(19, 32),
		Size = UDim2.fromOffset(0, 5),
		Rotation = -45,
		BackgroundColor3 = accentText(SUCCESS_COLOR, onDark),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = check,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = barLong })

	local label = new("TextLabel", {
		Name = UUID.Static("SuccessLabel"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.42, ringSize / 2 + 16),
		Size = UDim2.new(1, -40, 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = "Key accepted",
		TextSize = 14,
		TextColor3 = themePrimary(theme),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = body,
	})

	self._successBadge = badge
	self._successLabel = label
	self._checkBars = { barShort, barLong }
	self._successFadeTargets = captureFade(body)
end

local function drawCheck(self)
	local bars = self._checkBars
	if not bars then
		return
	end
	Tween.Play(bars[1], TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(13, 5),
	})
	task.delay(0.14, function()
		if not self._destroyed and bars[2].Parent then
			Tween.Play(bars[2], TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(24, 5),
			})
		end
	end)
end

function KeyScreen:_fadeCard(target, duration)
	Tween.Play(self._card, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		GroupTransparency = target,
	})
	fadeTo(self._fadeTargets, target, duration)
end

function KeyScreen:_phaseOut(body, targets, duration)
	if not body then
		return
	end
	duration = duration or 0.22
	Tween.Play(body, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		GroupTransparency = 1,
	})
	fadeTo(targets, 1, duration)
	local snapshot = body
	task.delay(duration + 0.04, function()
		if not self._destroyed and snapshot.Parent then
			snapshot.Visible = false
		end
	end)
end

function KeyScreen:_phaseIn(body, targets)
	if not body then
		return
	end
	body.Visible = true
	body.GroupTransparency = 1
	for _, target in ipairs(targets or {}) do
		target[1].Transparency = 1
	end
	Tween.Play(body, "Smooth", { GroupTransparency = 0 })
	fadeRestore(targets, 0.3)
end

function KeyScreen:_enterLoading()
	local body = self._loadingBody
	if not body then
		return
	end
	if self._introHaloTween then
		Tween.Cancel(self._introHaloTween)
		self._introHaloTween = nil
	end
	if self._introSpin then
		Tween.StopSpin(self._introComet)
		self._introSpin = nil
	end
	body.Visible = true
	body.GroupTransparency = 1
	local blocks = {
		{ self._statusRow, 10 },
		{ self._barTrack, 58 },
		{ self._stepsCard, 72 },
	}
	for _, block in ipairs(blocks) do
		local frame = block[1]
		if frame then
			frame.Position = UDim2.fromOffset(CONTENT_PAD, block[2] + 8)
			Tween.Play(frame, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Position = UDim2.fromOffset(CONTENT_PAD, block[2]),
			})
		end
	end
	for _, target in ipairs(self._loadingFadeTargets or {}) do
		target[1].Transparency = 1
	end
	Tween.Play(body, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		GroupTransparency = 0,
	})
	fadeRestore(self._loadingFadeTargets, 0.45)
end

function KeyScreen:_revealLeftStack()
	local panel = self._leftPanel
	if not panel then
		return
	end
	panel.Visible = true
	panel.GroupTransparency = 0
	for index, card in ipairs(self._leftCards or {}) do
		local restY = card:GetAttribute("RestY") or 0
		card.GroupTransparency = 1
		card.Position = UDim2.fromOffset(CONTENT_PAD + 14, restY + 16)
		local border = self._leftStrokes and self._leftStrokes[card]
		if border then
			Tween.CancelProperty(border, "Transparency")
			border.Transparency = 1
		end
		task.delay(0.07 * (index - 1), function()
			if self._destroyed or not card.Parent then
				return
			end
			Tween.Play(card, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				GroupTransparency = 0,
				Position = UDim2.fromOffset(CONTENT_PAD, restY),
			})
			if border and border.Parent then
				Tween.Play(border, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
					Transparency = 0.5,
				})
			end
		end)
	end
end

function KeyScreen:_showKeyPhase()
	if not self._card then
		return
	end
	self._subtitle.Text = "Enter your key to continue"
	Tween.Play(self._card, "Smooth", { Size = UDim2.fromOffset(CARD_WIDTH, KEY_HEIGHT) })
	self:_phaseOut(self._splash)
	self:_phaseOut(self._loadingBody, self._loadingFadeTargets)
	self:_phaseIn(self._keyBody, self._keyFadeTargets)
	self:_revealLeftStack()
	self:_updateHistory()
	self:_startDiscordPolling()
end

function KeyScreen:_pasteKey()
	if not self._field or not self._card then
		return
	end
	if type(getclipboard) ~= "function" then
		Notification.new(self._notifHolder, {
			Type = "Alert",
			Title = "Clipboard unavailable",
			Description = "Your executor doesn't expose the clipboard.",
			Duration = 4,
		}, self._theme):Show()
		return
	end
	local ok, value = pcall(getclipboard)
	local text = ok and type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
	if text == "" then
		Notification.new(self._notifHolder, {
			Type = "Alert",
			Title = "Clipboard empty",
			Description = "Copy a key first, then paste it here.",
			Duration = 4,
		}, self._theme):Show()
		return
	end
	self._field.Text = text
	self._field.CursorPosition = #text + 1
end

function KeyScreen:_rebuildSavedKeys()
	local holder = self._savedHolder
	if not holder then
		return
	end
	for _, chip in ipairs(self._savedChips or {}) do
		chip:Destroy()
	end
	self._savedChips = {}

	local theme = self._theme
	local neutral = themeNeutral(theme)
	local secondary = themeSecondary(theme)
	local primary = themePrimary(theme)
	local keys = KeyServices.GetSavedKeys(self._record)
	if #keys == 0 then
		local hint = new("TextLabel", {
			Name = UUID.Static("SavedHint"),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = "Keys you check are saved here",
			TextSize = 10,
			TextColor3 = secondary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = holder,
		})
		self._savedChips[1] = hint
		return
	end

	for _, key in ipairs(keys) do
		local chip = new("TextButton", {
			Name = UUID.Static("SavedKey"),
			Size = UDim2.fromOffset(chipWidth(key), 24),
			BackgroundColor3 = neutral,
			BackgroundTransparency = CARD_BG_REST,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = key,
			TextSize = 10,
			TextColor3 = primary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = holder,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 7), Parent = chip })
		local chipPad = new("UIPadding", { Parent = chip })
		chipPad.PaddingLeft = UDim.new(0, 9)
		chipPad.PaddingRight = UDim.new(0, 22)
		bindHover(self, chip, { BackgroundTransparency = CARD_BG_HOVER }, { BackgroundTransparency = CARD_BG_REST })
		chip.MouseButton1Click:Connect(function()
			if self._field then
				self._field.Text = key
				self._field.CursorPosition = #key + 1
			end
		end)

		local remove = new("TextButton", {
			Name = UUID.Static("ForgetKey"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 4,
			Parent = chip,
		})
		local removeIcon = new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(9, 9),
			BackgroundTransparency = 1,
			Image = IconProvider.Get("x", "circle-x"),
			ImageColor3 = secondary,
			ImageTransparency = 0.3,
			ZIndex = 4,
			Parent = remove,
		})
		remove.MouseEnter:Connect(function()
			Tween.Play(removeIcon, "Fast", { ImageTransparency = 0 })
		end)
		remove.MouseLeave:Connect(function()
			Tween.Play(removeIcon, "Fast", { ImageTransparency = 0.3 })
		end)
		remove.MouseButton1Click:Connect(function()
			KeyServices.RemoveSavedKey(self._record, key)
			KeyServices.SaveRecord(self._record)
			self:_rebuildSavedKeys()
			self:_updateHistory()
			Notification.new(self._notifHolder, {
				Type = "Variable",
				Title = "Saved key removed",
				Description = "That key won't be offered again.",
				Duration = 3,
			}, self._theme):Show()
		end)

		self._savedChips[#self._savedChips + 1] = chip
	end
end

function KeyScreen:_updateHistory()
	if not self._historySub then
		return
	end
	local record = self._record or {}
	local valid = tonumber(record.Valid) or 0
	local rejected = tonumber(record.Rejected) or 0
	local last = record.Last and (tostring(record.Last) .. " " .. agoText(record.LastAt)) or "never"
	self._historySub.Text = string.format("%d valid · %d rejected · last: %s", valid, rejected, last)

	self._clearToken = (self._clearToken or 0) + 1
	self._clearSavedConfirm = nil
	if self._clearSaved then
		self._clearSaved.Text = "Clear"
		self._clearSaved.Visible = #KeyServices.GetSavedKeys(record) > 0
	end
end

function KeyScreen:_clearSavedKeys()
	if not self._clearSaved then
		return
	end
	if not self._clearSavedConfirm then
		self._clearSavedConfirm = true
		self._clearSaved.Text = "Confirm?"
		self._clearToken = (self._clearToken or 0) + 1
		local token = self._clearToken
		task.delay(2.5, function()
			if self._destroyed then
				return
			end
			if
				self._clearSaved
				and self._clearSaved.Parent
				and self._clearToken == token
				and self._clearSavedConfirm
			then
				self._clearSavedConfirm = nil
				self._clearSaved.Text = "Clear"
			end
		end)
		return
	end
	self._clearSavedConfirm = nil
	self._record = KeyServices.ClearSavedKeys(self._record)
	KeyServices.SaveRecord(self._record)
	self:_rebuildSavedKeys()
	self:_updateHistory()
	Notification.new(self._notifHolder, {
		Type = "Variable",
		Title = "Saved keys cleared",
		Description = "Stored keys were removed from this device.",
		Duration = 4,
	}, self._theme):Show()
end

function KeyScreen:_refreshDiscord(manual)
	if self._discordBusy or not self._dcCard or not (self._discordGuildId or self._discordLink) then
		return
	end
	self._discordBusy = true
	self._discordVersion = (self._discordVersion or 0) + 1
	local version = self._discordVersion
	if manual and self._dcRefreshIcon then
		self._dcSpin = Tween.StartSpin(self._dcRefreshIcon, { Rotation = 360 }, "SpinBurst")
	end
	task.spawn(function()
		local stats = KeyServices.FetchDiscordStats(self._discordGuildId, self._discordLink)
		if self._destroyed or version ~= self._discordVersion then
			return
		end
		self._discordBusy = nil
		if self._dcSpin then
			Tween.StopSpin(self._dcRefreshIcon)
			self._dcSpin = nil
			if self._dcRefreshIcon then
				self._dcRefreshIcon.Rotation = 0
			end
		end
		if not self._dcCard or not self._dcStats then
			return
		end
		if stats then
			if stats.Name and self._dcTitle then
				self._dcTitle.Text = stats.Name
			end
			if stats.Invite then
				self._discordLink = stats.Invite
			end
			local parts = {}
			if stats.Online ~= nil then
				parts[#parts + 1] = formatCount(stats.Online) .. " online"
			end
			if stats.Members ~= nil then
				parts[#parts + 1] = formatCount(stats.Members) .. " members"
			end
			local body = #parts > 0 and table.concat(parts, " · ") or "Community"
			self._dcStats.Text = '<font color="' .. tostring(self._dcSuccessHex) .. '">●</font> ' .. body
		else
			self._dcStats.Text = "Stats unavailable"
		end
	end)
end

function KeyScreen:_startDiscordPolling()
	if self._destroyed or self._discordPolling or not (self._discordGuildId or self._discordLink) then
		return
	end
	self._discordPolling = true
	self._discordThread = task.spawn(function()
		while not self._destroyed and self._dcCard and self._keyBody and self._keyBody.Visible do
			self:_refreshDiscord()
			task.wait(60)
		end
		if not self._destroyed then
			self._discordPolling = nil
		end
		self._discordThread = nil
	end)
end

function KeyScreen:_showSuccess(message)
	if not self._card then
		return
	end
	if self._successLabel then
		self._successLabel.Text = message or "Key accepted"
	end
	self._subtitle.Text = "Access granted"
	self:_phaseOut(self._keyBody, self._keyFadeTargets)
	self:_phaseOut(self._loadingBody, self._loadingFadeTargets)
	self:_phaseIn(self._successBody, self._successFadeTargets)
	drawCheck(self)
end

function KeyScreen:_submitKey()
	if self._checking or not self._card then
		return
	end
	local raw = self._field.Text
	local key = raw and raw:match("^%s*(.-)%s*$") or ""
	if key == "" then
		Notification.new(self._notifHolder, {
			Type = "Alert",
			Title = "Empty key",
			Description = "Type your key first.",
			Duration = 3,
		}, self._theme):Show()
		return
	end

	self._checking = true
	self._continue.Text = "..."
	self._continue.TextTransparency = 0.4
	self._field.TextEditable = false

	task.spawn(function()
		local valid, reason = self._validator:CheckKey(key)
		self._checking = nil
		if self._destroyed or not self._card then
			return
		end
		self._continue.Text = "Continue"
		self._continue.TextTransparency = 0
		self._field.TextEditable = true

		if valid then
			self._premium, self._premiumReason = self._validator:CheckPremium(key)
			self._record.Valid = (tonumber(self._record.Valid) or 0) + 1
			self._record.Last = "valid"
			self._record.LastAt = os.time()
			self._record.Key = key
			KeyServices.AddSavedKey(self._record, key)
			KeyServices.SaveRecord(self._record)
			self:_updateHistory()
			self:_finish("Key accepted")
		else
			self._record.Rejected = (tonumber(self._record.Rejected) or 0) + 1
			self._record.Last = "rejected"
			self._record.LastAt = os.time()
			KeyServices.SaveRecord(self._record)
			self:_updateHistory()
			Notification.new(self._notifHolder, {
				Type = "Error",
				Title = "Key rejected",
				Description = tostring(reason or "key is invalid."),
				Duration = 5,
			}, self._theme):Show()
			local live = self._theme
			Tween.Play(self._field, "Fast", {
				BackgroundColor3 = themeNeutral(live):Lerp(ERROR_COLOR, 0.35),
				BackgroundTransparency = 0.35,
			})
			task.delay(0.5, function()
				if self._field and self._field.Parent then
					local now = self._theme
					local focused = self._fieldFocused == true
					local neutralNow = themeNeutral(now)
					Tween.Play(self._field, "Smooth", {
						BackgroundColor3 = if focused then neutralNow:Lerp(themeAccent(now), 0.12) else neutralNow,
						BackgroundTransparency = if focused then FIELD_BG_FOCUS else FIELD_BG_REST,
					})
				end
			end)
		end
	end)
end

function KeyScreen:_finish(message)
	if self._premium == true then
		message = "Premium active"
	end
	-- Access is granted, so the card can no longer be dismissed early.
	if self._closeButton then
		self._closeButton.Visible = false
	end
	self:_showSuccess(message)
	task.delay(SUCCESS_HOLD, function()
		if self._destroyed or not self._gui then
			return
		end
		Sound.Play("KeySystemClose")
		self:_fadeCard(1, FADE_OUT)
		task.delay(FADE_OUT + 0.05, function()
			if self._destroyed then
				return
			end
			self:_destroy()
			if self._resolve then
				self._resolve(true)
			end
		end)
	end)
end

-- Aborts the gate so CreateWindow returns nil instead of building.
function KeyScreen:_dismiss()
	if self._closing or not self._card then
		return
	end
	self._closing = true
	Sound.Play("KeySystemClose")
	self:_fadeCard(1, FADE_OUT)
	task.delay(FADE_OUT + 0.05, function()
		if self._destroyed then
			return
		end
		self:_destroy()
		if self._resolve then
			self._resolve(false)
		end
	end)
end

function KeyScreen:_destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._discordVersion = (self._discordVersion or 0) + 1
	self._discordBusy = nil
	self._discordPolling = nil
	local discordThread = self._discordThread
	self._discordThread = nil
	if discordThread and type(task.cancel) == "function" then
		pcall(task.cancel, discordThread)
	end
	if self._introSpin then
		Tween.StopSpin(self._introComet)
		self._introSpin = nil
		self._introComet = nil
	end
	if self._introHaloTween then
		Tween.Cancel(self._introHaloTween)
		self._introHaloTween = nil
	end
	if self._sheenSpin then
		Tween.StopSpin(self._sheenGradient)
		self._sheenSpin = nil
		self._sheenGradient = nil
	end
	if self._dcSpin then
		Tween.StopSpin(self._dcRefreshIcon)
		self._dcSpin = nil
	end
	if self._dragConn then
		self._dragConn:Disconnect()
		self._dragConn = nil
	end
	if self._dragStepConn then
		self._dragStepConn:Disconnect()
		self._dragStepConn = nil
	end
	if self._viewportConn then
		self._viewportConn:Disconnect()
		self._viewportConn = nil
	end
	if self._themeUnbind then
		self._themeUnbind()
		self._themeUnbind = nil
	end
	if self._gui then
		local gui = self._gui
		self._gui = nil
		self._card = nil
		self._closeButton = nil
		self._closeIcon = nil
		gui:Destroy()
	end
end

function KeyScreen:_setCurrentStep(index)
	self._stepIndex = index
	local step = self._steps[index]
	if not step or not self._statusTitle or not self._card then
		return
	end
	local theme = self._theme
	local base = themeBase(theme)
	local accent = themeAccent(theme)
	self._statusTitle.Text = step.Label
	self._statusSub.Text = string.format("Step %d of %d", index, #self._steps)
	IconProvider.Apply(self._statusGlyph, step.Icon, "sparkles")
	self._statusTile.BackgroundColor3 = tileFill(accent, base)
	self._statusGlyph.ImageColor3 = accentText(accent, isDark(base))
	self._statusTitle.TextTransparency = 0.7
	self._statusSub.TextTransparency = 0.7
	Tween.Play(self._statusTitle, "Fast", { TextTransparency = 0 })
	Tween.Play(self._statusSub, "Fast", { TextTransparency = 0 })
end

function KeyScreen:_runSteps()
	local totalWeight = 0
	for _, step in ipairs(self._steps) do
		totalWeight += step.Weight
	end

	local doneWeight = 0
	for index, step in ipairs(self._steps) do
		if not self._card then
			return
		end
		self:_setCurrentStep(index)
		setStepState(self, index, "active")

		local stepStart = os.clock()
		local ok, err = pcall(step.Run, function(fraction, label)
			setProgress(self, (doneWeight + math.clamp(fraction, 0, 1) * step.Weight) / totalWeight, label)
		end)

		local elapsed = os.clock() - stepStart
		if elapsed < 0.35 then
			task.wait(0.35 - elapsed)
		end

		setStepState(self, index, ok and "done" or "failed")
		if ok then
			doneWeight += step.Weight
			setProgress(self, doneWeight / totalWeight, step.Label)
		else
			warn("[Aetheris] loading step failed: " .. step.Label .. " - " .. tostring(err))
		end
	end
	setProgress(self, 1)
	if self._statusTitle then
		self._statusTitle.Text = "Ready"
		self._statusSub.Text = "Starting your interface"
	end
end

function KeyScreen.Run(keyConfig, opts)
	opts = opts or {}
	keyConfig = keyConfig or {}

	local self = setmetatable({}, KeyScreen)
	self._opts = opts
	self._player = Players.LocalPlayer
	self._secure = opts.SecureMode == true
	self._dragStyle = opts.DragStyle or "Instant"
	self._loadingOnly = opts.LoadingOnly == true
	self._record = if self._loadingOnly then {} else (KeyServices.LoadRecord() or {})
	self._checking = nil
	self._discordLink = nil
	self._destroyed = false
	self._premium = false
	self._premiumReason = nil

	local function accessResult()
		return {
			Premium = self._premium == true,
			Reason = self._premiumReason,
		}
	end

	UUID.SetSecureMode(self._secure)
	SettingsStore.Load()
	-- Saved custom themes must be registered before the saved theme name resolves.
	CustomThemeManager.LoadAll()
	Sound.SetVolume(SettingsStore.Get("Volume"))
	local savedTheme = SettingsStore.Get("Theme")
	self._theme = ThemeManager.GetTheme(savedTheme ~= nil and savedTheme or opts.Theme)

	self._validator = KeyServices.Create(keyConfig)

	local discordConfig = keyConfig.Discord
	if type(discordConfig) == "string" then
		self._discordLink = discordConfig
	elseif type(discordConfig) == "table" then
		self._discordLink = discordConfig.Link
		local guildId = discordConfig.Id
		if guildId ~= nil and tostring(guildId) ~= "" then
			self._discordGuildId = tostring(guildId)
		end
		self._discordImage = Constants.AssetUrl(discordConfig.Image)
	end

	self._background = Constants.AssetUrl(keyConfig.Background)
	self._brandImage = Constants.AssetUrl(opts.BrandImage) or Constants.BrandImage

	local premiumConfig = keyConfig.Premium
	if type(premiumConfig) == "string" then
		self._premiumLink = premiumConfig
	elseif type(premiumConfig) == "table" then
		self._premiumLink = premiumConfig.Link
		if type(premiumConfig.Title) == "string" and premiumConfig.Title ~= "" then
			self._premiumTitle = premiumConfig.Title
		end
		if type(premiumConfig.Description) == "string" and premiumConfig.Description ~= "" then
			self._premiumDescription = premiumConfig.Description
		end
	end

	local function savedKeyStep(report)
		local record = self._record
		local saved = type(record.Key) == "string" and record.Key:match("^%s*(.-)%s*$") or ""
		if saved == "" then
			-- Legacy records may only carry the Keys list; the first entry is newest.
			saved = KeyServices.GetSavedKeys(record)[1] or ""
		end
		if keyConfig.SaveKey ~= true or saved == "" then
			self._savedValid = nil
			report(1)
			return
		end
		local valid = self._validator:CheckKey(saved)
		self._savedValid = valid
		if valid then
			self._premium, self._premiumReason = self._validator:CheckPremium(saved)
			KeyServices.AddSavedKey(record, saved)
			record.Key = saved
			KeyServices.SaveRecord(record)
		else
			KeyServices.RemoveSavedKey(record, saved)
			record.Key = nil
			KeyServices.SaveRecord(record)
		end
		report(1)
	end

	self._steps = {
		{
			Label = "Preparing wallpapers",
			Icon = "wallpaper",
			Weight = 2,
			Run = function(report)
				preloadWithDeadline(function(safeReport)
					WallpaperManager.Preload(self._theme, safeReport)
				end, report)
			end,
		},
		{
			Label = "Loading assets",
			Icon = "image",
			Weight = 2,
			Run = function(report)
				local list, seen = {}, {}
				if type(self._brandImage) == "string" and not seen[self._brandImage] then
					seen[self._brandImage] = true
					table.insert(list, self._brandImage)
				end
				for _, id in ipairs(PRELOAD_IMAGES) do
					if type(id) == "string" and not seen[id] then
						seen[id] = true
						table.insert(list, id)
					end
				end
				if #list == 0 then
					report(1)
					return
				end
				local loaded = 0
				preloadWithDeadline(function(safeReport)
					ContentProvider:PreloadAsync(list, function()
						loaded += 1
						safeReport(loaded / #list)
					end)
				end, report)
			end,
		},
		{
			Label = "Loading sounds",
			Icon = "volume-2",
			Weight = 4,
			Run = function(report)
				preloadWithDeadline(function(safeReport)
					Sound.Preload(function(loaded, total)
						safeReport(total > 0 and loaded / total or 1)
					end)
				end, report)
			end,
		},
	}
	if not self._loadingOnly then
		self._steps[#self._steps + 1] = {
			Label = "Starting key services",
			Icon = "shield-check",
			Weight = 2,
			Run = function(report)
				self._validator:Init(function(fraction)
					report(fraction)
				end)
			end,
		}
		if self._validator:GetPremium():HasInit() then
			self._steps[#self._steps + 1] = {
				Label = "Starting premium services",
				Icon = "crown",
				Weight = 2,
				Run = function(report)
					local ok, err = self._validator:InitPremium(report)
					if not ok then
						warn("[Aetheris] premium init failed: " .. tostring(err))
					end
				end,
			}
		end
		self._steps[#self._steps + 1] =
			{ Label = "Checking saved key", Icon = "key-round", Weight = 3, Run = savedKeyStep }
	end

	buildCard(self)
	if self._loadingOnly and self._closeButton then
		-- A loader has nothing to decline; closing it would strand CreateWindow.
		self._closeButton.Visible = false
	end
	buildIntro(self)
	buildSplash(self)
	buildLoading(self)
	if not self._loadingOnly then
		buildKeyPhase(self)
		buildSuccess(self)
	end
	self._fadeTargets = captureFade(self._card)

	local function applyTheme(theme)
		self._theme = theme
		local base = themeBase(theme)
		local neutral = themeNeutral(theme)
		local accent = themeAccent(theme)
		local text = themeText(theme)
		local primary = themePrimary(theme)
		local secondary = themeSecondary(theme)

		self._card.BackgroundColor3 = base
		self._card.BackgroundTransparency = 0
		if self._shadow then
			self._shadow.Color = theme.PopupShadowColor or theme.NotificationShadowColor or Color3.new(0, 0, 0)
		end
		if self._aura then
			self._aura.BackgroundColor3 = accent
		end

		local liveHovers = {}
		for _, record in ipairs(self._hoverResets or {}) do
			if record.Inst and record.Inst.Parent then
				if record.Inst == self._continue and record.Prop == "BackgroundColor3" then
					record.Rest = accent
				end
				Tween.CancelProperty(record.Inst, record.Prop)
				record.Inst[record.Prop] = record.Rest
				liveHovers[#liveHovers + 1] = record
			end
		end
		self._hoverResets = liveHovers

		for _, card in ipairs(self._glassCards or {}) do
			if card.Parent then
				Tween.CancelProperty(card, "BackgroundTransparency")
				card.BackgroundColor3 = neutral
				card.BackgroundTransparency = CARD_BG_REST
			end
		end
		for _, entry in ipairs(self._cardGradients or {}) do
			if entry.Gradient.Parent then
				Tween.CancelProperty(entry.Gradient, "Offset")
				entry.Gradient.Offset = Vector2.zero
				stampCardGradient(entry.Gradient, theme, if entry.Accent then accent else entry.Tint)
			end
		end

		if self._title then
			self._title.TextColor3 = text
			self._title.TextTransparency = titleTransparency(theme)
		end
		if self._subtitle then
			self._subtitle.TextColor3 = secondary
			self._subtitle.TextTransparency = secondaryTransparency(theme)
		end
		if self._closeButton then
			Tween.CancelProperty(self._closeButton, "BackgroundTransparency")
			self._closeButton.BackgroundColor3 = neutral
			self._closeButton.BackgroundTransparency = CLOSE_BG_REST
		end
		if self._closeIcon then
			Tween.CancelProperty(self._closeIcon, "ImageTransparency")
			self._closeIcon.ImageColor3 = text
			self._closeIcon.ImageTransparency = CLOSE_ICON_REST
		end

		if self._introRing then
			self._introRing.BackgroundColor3 = neutral:Lerp(accent, if isDark(base) then 0.26 else 0.14)
		end
		if self._introHalo then
			self._introHalo.BackgroundColor3 = accent
		end
		if self._introTitle then
			self._introTitle.TextColor3 = text
			self._introTitle.TextTransparency = titleTransparency(theme)
		end
		if self._introHint then
			self._introHint.TextColor3 = secondary
			self._introHint.TextTransparency = secondaryTransparency(theme)
		end

		if self._splashTitle then
			self._splashTitle.TextColor3 = text
			self._splashTitle.TextTransparency = titleTransparency(theme)
		end
		if self._splashChip then
			self._splashChip.BackgroundColor3 = accent
		end
		if self._splashChipText then
			self._splashChipText.TextColor3 = contrastText(accent)
		end

		if self._statusTitle then
			self._statusTitle.TextColor3 = primary
		end
		if self._statusSub then
			self._statusSub.TextColor3 = secondary
		end
		if self._loadingHint then
			self._loadingHint.TextColor3 = secondary
		end
		if self._percentChip then
			self._percentChip.BackgroundColor3 = accent
		end
		if self._percent then
			self._percent:setColor(contrastText(accent))
		end
		if self._barTrack then
			self._barTrack.BackgroundColor3 = neutral
		end
		if self._barFill then
			self._barFill.BackgroundColor3 = accent
		end
		if self._barGradient then
			self._barGradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent),
				ColorSequenceKeypoint.new(1, theme.PrimaryColor or accent),
			})
		end
		for _, row in ipairs(self._stepRows or {}) do
			paintStepRow(self, row, row.State or "pending")
		end

		if self._successBadge then
			self._successBadge.BackgroundColor3 = tileFill(SUCCESS_COLOR, base)
		end
		if self._checkBars then
			local barColor = accentText(SUCCESS_COLOR, isDark(base))
			for _, bar in ipairs(self._checkBars) do
				bar.BackgroundColor3 = barColor
			end
		end
		if self._successLabel then
			self._successLabel.TextColor3 = primary
		end

		restampTiles(self, theme)
		restampKeyPhase(self, theme)
	end
	self._themeUnbind = ThemeManager.OnThemeApplied(applyTheme, self._card)

	local signal = Instance.new("BindableEvent")
	self._result = nil
	self._resolve = function(passed)
		if self._result == nil then
			self._result = passed
		end
		signal:Fire(passed)
	end
	local function waitResult()
		if self._result ~= nil then
			return self._result
		end
		return signal.Event:Wait()
	end
	self._gui.Destroying:Connect(function()
		if self._result == nil then
			self:_resolve(false)
		end
		if not self._destroyed then
			self:_destroy()
		end
	end)

	Sound.Play("KeySystemOpen")
	self:_fadeCard(0, FADE_IN)

	task.wait(INTRO_HOLD)
	if self._destroyed or not self._card then
		return waitResult(), accessResult()
	end
	self._subtitle.Text = "Loading"
	self:_phaseOut(self._introBody, self._introFadeTargets)
	Tween.StopSpin(self._introComet)
	self._introSpin = nil
	Tween.Play(self._headerGroup, "Smooth", { GroupTransparency = 0 })
	self:_enterLoading()

	self:_runSteps()

	if self._loadingOnly then
		if self._subtitle then
			self._subtitle.Text = "Ready"
		end
		self:_phaseOut(self._loadingBody, self._loadingFadeTargets)
		task.wait(0.3)
		if not self._gui then
			return true, nil
		end
		Sound.Play("KeySystemClose")
		self:_fadeCard(1, FADE_OUT)
		task.wait(FADE_OUT + 0.05)
		self:_destroy()
		if self._resolve then
			self._resolve(true)
		end
		signal:Destroy()
		return true, nil
	end

	if self._savedValid == true then
		self:_finish("All set")
		return waitResult(), accessResult()
	end

	if not self._validator:HasAny() then
		self:_finish("All set")
		return waitResult(), accessResult()
	end

	self:_showKeyPhase()
	if self._savedValid == false and self._card then
		Notification.new(self._notifHolder, {
			Type = "Alert",
			Title = "Saved key expired",
			Description = "Your stored key is no longer valid.",
			Duration = 5,
		}, self._theme):Show()
	end

	local passed = waitResult()
	signal:Destroy()
	self:_destroy()
	return passed, accessResult()
end

return KeyScreen
