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
local ContentProvider = game:GetService("ContentProvider")
local TextService = game:GetService("TextService")

local Tween = require("../Utils/Tween")
local UUID = require("../Utils/UUID")
local Sound = require("../Utils/Sound")
local Aurora = require("../Utils/Aurora")
local Odometer = require("../Utils/Odometer")
local Security = require("../Utils/Security")
local ThemeManager = require("../Themes/ThemeManager")
local WallpaperManager = require("../Utils/WallpaperManager")
local KeyServices = require("../Core/KeyServices")
local SettingsStore = require("../Core/Settings/SettingsStore")
local Notification = require("./Notification")
local Constants = require("../Constants")
local Icons = require("../Assets/Icons")
local Locale = require("../Utils/Locale")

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
local STEPS_PAD = 12
local STEPS_TOP = 84
local HINT_GAP = 8
local HINT_H = 12
local CONTENT_PAD = 24
local PANEL_W = SPLIT_X - CONTENT_PAD * 2
local LEFT_TOP = HEADER_HEIGHT + 18
local CARD_GAP = 10

-- The key screen is landscape now, so every phase shares one card height. A
-- loader with a different height would resize the window twice for no reason.
local function loadingCardHeight(_stepCount)
	return KEY_HEIGHT
end
local HEADER_ROW_Y = HEADER_HEIGHT / 2 - 4
local HEADER_CLOSE = 28
local HEADER_INSET = 12

local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_ICON = Icons["circle-x"] or "rbxassetid://76821953846248"

local PRELOAD_IMAGES = {
	"rbxassetid://92458734285074",
	Icons["sparkles"],
	Icons["key"],
	Icons["link"],
	Icons["info"],
	Icons["circle-x"],
	Icons["bell"],
	Icons["triangle-alert"],
	Icons["shield-alert"],
	Icons["minimize-2"],
	Icons["check"],
	Icons["x"],
	Icons["image"],
	Icons["wallpaper"],
	Icons["volume-2"],
	Icons["shield-check"],
	Icons["key-round"],
	Icons["circle"],
}

local SUCCESS_COLOR = Color3.fromRGB(74, 200, 120)
local WARN_COLOR = Color3.fromRGB(249, 115, 22)
local ERROR_COLOR = Color3.fromRGB(226, 42, 42)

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

local FALLBACK_NEUTRAL = Color3.fromRGB(34, 34, 38)
local AURORA_TINT = 0.14

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function cardBase(theme)
	return (theme and theme.PopupNeutralColor) or (theme and theme.ComponentBackgroundColor) or FALLBACK_NEUTRAL
end

local function stampCardGradient(gradient, theme)
	local base = cardBase(theme)
	local bottom = if isDark(base) then 0.72 else 0.9
	local corner = Color3.new(1, 1, 1)
	if theme and theme.AccentColor then
		corner = corner:Lerp(theme.AccentColor, AURORA_TINT)
	end
	gradient.Rotation = 35
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, corner),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function tileFill(tint, base)
	if isDark(base) then
		return base:Lerp(tint, 0.4):Lerp(Color3.new(0, 0, 0), 0.35)
	end
	return base:Lerp(tint, 0.3)
end

local function neutralTile(base)
	if isDark(base) then
		return base:Lerp(Color3.new(1, 1, 1), 0.1)
	end
	return base:Lerp(Color3.new(0, 0, 0), 0.06)
end

local function accentText(color, onDark)
	if onDark then
		local h, s, v = color:ToHSV()
		return Color3.fromHSV(h, math.min(s, 0.75), math.max(v, 0.92))
	end
	return color:Lerp(Color3.new(0, 0, 0), 0.3)
end

local function rememberGradient(self, gradient)
	self._cardGradients = self._cardGradients or {}
	self._cardGradients[#self._cardGradients + 1] = gradient
end

local function rememberTile(self, tile, glyph, rim, tint, preserve)
	self._tiles = self._tiles or {}
	self._tiles[#self._tiles + 1] = { Tile = tile, Glyph = glyph, Rim = rim, Tint = tint, Preserve = preserve }
end

local function restampTiles(self, theme)
	local base = cardBase(theme)
	local accent = (theme and theme.AccentColor) or Color3.fromRGB(96, 165, 250)
	for _, record in ipairs(self._tiles or {}) do
		local tint = record.Tint or accent
		record.Tile.BackgroundColor3 = tileFill(tint, base)
		if not record.Preserve then
			record.Glyph.ImageColor3 = accentText(tint, isDark(base))
		end
		if record.Rim then
			record.Rim.Color = tint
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

local function assetUrl(value)
	if type(value) ~= "string" or value == "" then
		return nil
	end
	if value:match("^%d+$") then
		return "rbxassetid://" .. value
	end
	return value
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
	self._loadingHeight = loadingHeight

	local card = new("CanvasGroup", {
		Name = UUID.Static("Card"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CARD_WIDTH, loadingHeight),
		BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 16),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Parent = gui,
	})
	self._card = card

	local cardScaleObject = new("UIScale", { Scale = cardScale, Parent = card })
	self._cardScaleObject = cardScaleObject
	if camera then
		self._viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			if card.Parent then
				cardScaleObject.Scale = cardScaleFor(camera.ViewportSize, uiScale)
			end
		end)
	end
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = card })
	new("UIGradient", {
		Name = UUID.Static("CardWash"),
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(0.9, 0.9, 0.9)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		}),
		Parent = card,
	})
	local stroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = 0,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = card,
	})
	new("UIGradient", {
		Name = UUID.Static("CardRim"),
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.84),
			NumberSequenceKeypoint.new(0.5, 0.92),
			NumberSequenceKeypoint.new(1, 0.78),
		}),
		Parent = stroke,
	})
	local shadow = new("UIShadow", {
		Color = theme.MainframeShadowColor or Color3.new(0, 0, 0),
		Transparency = 0.45,
		BlurRadius = UDim.new(0, 26),
		Offset = UDim2.fromOffset(0, 10),
		Parent = card,
	})
	shadow:SetAttribute(UUID.Static("PageFadeBase"), shadow.Transparency)

	local clip = new("Frame", {
		Name = UUID.Static("Clip"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 0,
		Parent = card,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = clip })
	self._aurora = Aurora.new(clip, {
		Theme = theme,
		Transparency = 0.45,
		Enabled = false,
		Position = UDim2.fromOffset(SPLIT_X, 0),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, 0),
	})

	-- Left half: the artwork sits behind the card stack. Without a configured
	-- image the same space keeps a theme wash and an oversized brand mark, so
	-- the layout never depends on an asset existing.
	local artBase = cardBase(theme)
	local artAccent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
	-- A touch darker than the card so the two halves read as separate surfaces
	-- even when no background image is configured.
	-- A tinted surface rather than a darker one: on Obsidian the base is already
	-- near black, so darkening cannot separate the halves.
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
		Image = "rbxassetid://92458734285074",
		ImageColor3 = artAccent,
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
		ImageTransparency = 0,
		ScaleType = Enum.ScaleType.Crop,
		Visible = self._background ~= nil,
		ZIndex = 1,
		Parent = artwork,
	})
	local bgFade = new("UIGradient", {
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
	local artScrim = new("Frame", {
		Name = UUID.Static("ArtScrim"),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 16),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = artwork,
	})
	local artScrimGradient = new("UIGradient", {
		Name = UUID.Static("ArtScrimFade"),
		Rotation = 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.34),
			NumberSequenceKeypoint.new(0.5, 0.5),
			NumberSequenceKeypoint.new(1, 0.92),
		}),
		Parent = artScrim,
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
	local topScrimGradient = new("UIGradient", {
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
	local bottomScrimGradient = new("UIGradient", {
		Name = UUID.Static("BottomScrimFade"),
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.35),
		}),
		Parent = bottomScrim,
	})
	self._artwork = artwork
	self._artWash = artWash
	self._artMark = artMark
	self._bgImage = bgImage
	self._bgFade = bgFade
	self._artScrim = artScrim
	self._artScrimGradient = artScrimGradient
	self._topScrim = topScrim
	self._topScrimGradient = topScrimGradient
	self._bottomScrim = bottomScrim
	self._bottomScrimGradient = bottomScrimGradient

	-- The scrims exist to keep text readable over a photo. Without one they just
	-- flatten the tint, so they only show when a background is configured.
	local hasArt = self._background ~= nil
	artScrim.Visible = hasArt
	topScrim.Visible = hasArt
	bottomScrim.Visible = hasArt
	artMark.Visible = not hasArt

	-- No divider: the artwork's tinted surface is the split. A 1 px line only
	-- added noise at sub-pixel scales.

	local dragFrame = new("Frame", {
		Name = UUID.Static("DragArea"),
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = card,
	})
	do
		local dragging = false
		local dragStart, startPosition
		local inputEndedConn

		dragFrame.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = true
				dragStart = input.Position
				local absolute = card.AbsolutePosition
				card.AnchorPoint = Vector2.new(0, 0)
				card.Position = UDim2.fromOffset(absolute.X, absolute.Y)
				startPosition = absolute

				if inputEndedConn then
					inputEndedConn:Disconnect()
				end
				inputEndedConn = UserInputService.InputEnded:Connect(function(ended)
					if
						ended.UserInputType == Enum.UserInputType.MouseButton1
						or ended.UserInputType == Enum.UserInputType.Touch
					then
						dragging = false
						inputEndedConn:Disconnect()
						inputEndedConn = nil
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
				local target = UDim2.fromOffset(startPosition.X + delta.X, startPosition.Y + delta.Y)
				if self._dragStyle == "Smooth" then
					Tween.Play(card, "Fast", { Position = target })
				else
					card.Position = target
				end
			end
		end)
	end

	local headerGroup = new("CanvasGroup", {
		Name = UUID.Static("HeaderGroup"),
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		ZIndex = 4,
		Parent = card,
	})
	self._headerGroup = headerGroup

	local brandBase = cardBase(theme)
	local brandAccent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
	local brandTile = new("Frame", {
		Name = UUID.Static("BrandTile"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(18, 35),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = tileFill(brandAccent, brandBase),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = headerGroup,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = brandTile })
	local brandRim = new("UIStroke", {
		Color = brandAccent,
		Transparency = 0.8,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = brandTile,
	})
	local brandIcon = new("ImageLabel", {
		Name = UUID.Static("BrandIcon"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "rbxassetid://92458734285074",
		ImageColor3 = Color3.new(1, 1, 1),
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 4,
		Parent = brandTile,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = brandIcon })
	rememberTile(self, brandTile, brandIcon, brandRim, nil, true)

	local title = new("TextLabel", {
		Name = UUID.Static("Title"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(66, 25),
		Size = UDim2.new(1, -(CONTENT_PAD + 44 + 120), 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 15,
		TextColor3 = theme.TitleTextColor or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = headerGroup,
	})
	local subtitle = new("TextLabel", {
		Name = UUID.Static("Subtitle"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(66, 45),
		Size = UDim2.new(1, -(CONTENT_PAD + 44 + 120), 0, 12),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Key System",
		TextSize = 10,
		TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = headerGroup,
	})

	local closeButton = new("ImageButton", {
		Name = UUID.Static("CloseButton"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -HEADER_INSET, 0, HEADER_ROW_Y),
		Size = UDim2.fromOffset(HEADER_CLOSE, HEADER_CLOSE),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		ZIndex = 6,
		Parent = card,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = closeButton })
	local closeIcon = new("ImageLabel", {
		Name = UUID.Static("CloseIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundTransparency = 1,
		Image = CLOSE_ICON,
		ImageColor3 = theme.PopupTextColor or Color3.fromRGB(255, 255, 255),
		ImageTransparency = 0.35,
		ZIndex = 6,
		Parent = closeButton,
	})
	closeButton.MouseEnter:Connect(function()
		Tween.Play(closeButton, ICON_IN, { BackgroundTransparency = 0.86 })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = 0 })
	end)
	closeButton.MouseLeave:Connect(function()
		Tween.Play(closeButton, ICON_OUT, { BackgroundTransparency = 0.92 })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = 0.35 })
	end)
	closeButton.MouseButton1Click:Connect(function()
		self:_dismiss()
	end)
	self._closeButton = closeButton
	self._closeIcon = closeIcon
	self._headerStrokes = {}

	self._title = title
	self._subtitle = subtitle
	self._stroke = stroke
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
		Parent = self._card,
	})
	self._introBody = body

	local ringSize = 78
	local ring = new("Frame", {
		Name = UUID.Static("IntroRing"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(ringSize, ringSize),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
	local ringStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = 0.2,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ring,
	})
	local comet = new("UIGradient", {
		Color = ColorSequence.new(theme.AccentColor or Color3.fromRGB(14, 45, 178)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.14, 0.28),
			NumberSequenceKeypoint.new(0.32, 0.86),
			NumberSequenceKeypoint.new(1, 0.86),
		}),
		Rotation = 0,
		Parent = ringStroke,
	})

	local halo = new("Frame", {
		Name = UUID.Static("IntroHalo"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(62, 62),
		BackgroundColor3 = theme.AccentColor or Color3.fromRGB(96, 165, 250),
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

	local introBase = cardBase(theme)
	local introAccent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
	local tile = new("Frame", {
		Name = UUID.Static("IntroTile"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = tileFill(introAccent, introBase),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = ring,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = tile })
	local tileRim = new("UIStroke", {
		Color = introAccent,
		Transparency = 0.8,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = tile,
	})
	local introGlyph = new("ImageLabel", {
		Name = UUID.Static("IntroIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Image = "rbxassetid://92458734285074",
		ImageColor3 = accentText(introAccent, isDark(introBase)),
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
		Parent = tile,
	})
	rememberTile(self, tile, introGlyph, tileRim)

	new("TextLabel", {
		Name = UUID.Static("IntroBrand"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, ringSize / 2 + 18),
		Size = UDim2.new(1, -40, 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 15,
		TextColor3 = theme.TitleTextColor or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = body,
	})
	new("TextLabel", {
		Name = UUID.Static("IntroHint"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.5, ringSize / 2 + 38),
		Size = UDim2.new(1, -40, 0, 13),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "Getting things ready",
		TextSize = 11,
		TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = body,
	})

	self._introComet = comet
	self._introHalo = halo
	self._introSpin = Tween.StartSpin(comet, { Rotation = 360 }, "SpinBurst")
	self._introFadeTargets = captureFade(body)
end

-- The left half only carries cards once a key is needed, so the loader and the
-- intro would leave it empty. A lockup there gives the wait a face and hands
-- the space over to the card stack when the key phase starts.
local function buildSplash(self)
	local theme = self._theme
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
	local heroY = 0.44

	local splash = new("CanvasGroup", {
		Name = UUID.Static("Splash"),
		Size = UDim2.new(0, SPLIT_X, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = self._card,
	})
	self._splash = splash

	local tile = new("Frame", {
		Name = UUID.Static("SplashTile"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, heroY),
		Size = UDim2.fromOffset(64, 64),
		BackgroundColor3 = tileFill(accent, base),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = splash,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 16), Parent = tile })
	local tileRim = new("UIStroke", {
		Color = accent,
		Transparency = 0.75,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = tile,
	})
	local glyph = new("ImageLabel", {
		Name = UUID.Static("SplashGlyph"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = "rbxassetid://92458734285074",
		ImageColor3 = Color3.new(1, 1, 1),
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 3,
		Parent = tile,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 16), Parent = glyph })
	rememberTile(self, tile, glyph, tileRim, nil, true)

	local title = new("TextLabel", {
		Name = UUID.Static("SplashTitle"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, heroY, 44),
		Size = UDim2.new(1, -40, 0, 22),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = self._opts.Title or "Aetheris",
		TextSize = 17,
		TextColor3 = theme.TitleTextColor or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = splash,
	})
	self._splashTitle = title

	local version = self._opts.Version
	local chip = new("Frame", {
		Name = UUID.Static("SplashChip"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, heroY, 70),
		Size = UDim2.fromOffset(64, 20),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.03, 1),
		BorderSizePixel = 0,
		Visible = version ~= nil,
		ZIndex = 3,
		Parent = splash,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = chip })
	local chipStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.new(1, 1, 1),
		Transparency = 0.9,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = chip,
	})
	local chipText = new("TextLabel", {
		Name = UUID.Static("SplashVersion"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = if version ~= nil then "v" .. tostring(version) else "",
		TextSize = 10,
		TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = chip,
	})
	self._splashChip = chip
	self._splashChipStroke = chipStroke
	self._splashChipText = chipText
end

local function buildLoading(self)
	local theme = self._theme
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(96, 165, 250)

	local body = new("CanvasGroup", {
		Name = UUID.Static("LoadingBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._card,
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
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = statusTile })
	local statusGlyph = new("ImageLabel", {
		Name = UUID.Static("StatusGlyph"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		Image = Icons["sparkles"] or "rbxassetid://138635884129147",
		ImageColor3 = accentText(accent, isDark(base)),
		ZIndex = 3,
		Parent = statusTile,
	})
	local statusScale = new("UIScale", { Scale = 1, Parent = statusTile })

	local statusTitle = new("TextLabel", {
		Name = UUID.Static("StatusTitle"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 52, 0.5, -9),
		Size = UDim2.new(1, -(52 + 58), 0, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = Locale.resolve("Preparing"),
		TextSize = 14,
		TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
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
		Text = Locale.resolve("Getting things ready"),
		TextSize = 10,
		TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = statusRow,
	})

	local chipTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.03, 1)
	local percentChip = new("Frame", {
		Name = UUID.Static("PercentChip"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(48, 22),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = chipTransparency,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = statusRow,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = percentChip })
	local chipStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.new(1, 1, 1),
		Transparency = 0.9,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = percentChip,
	})
	local percentHolder = new("Frame", {
		Name = UUID.Static("Percent"),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = percentChip,
	})
	local percent = Odometer.new(percentHolder, {
		textSize = 11,
		height = 14,
		alignment = Enum.HorizontalAlignment.Center,
		textColor = theme.PrimaryTextColor,
	})
	percent:snap("0%")

	local barTrack = new("Frame", {
		Name = UUID.Static("BarTrack"),
		Position = UDim2.fromOffset(CONTENT_PAD, 58),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, 6),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.03, 1),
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
		BackgroundColor3 = base,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 12), Parent = stepsCard })
	local stepsGradient = new("UIGradient", { Parent = stepsCard })
	stampCardGradient(stepsGradient, theme)
	rememberGradient(self, stepsGradient)
	ThemeManager.BindColor(stepsCard, "BackgroundColor3", "PopupNeutralColor")
	local stepsStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.new(1, 1, 1),
		Transparency = 0.9,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = stepsCard,
	})
	local stepsPad = new("UIPadding", { Parent = stepsCard })
	stepsPad.PaddingTop = UDim.new(0, 6)
	stepsPad.PaddingBottom = UDim.new(0, 6)
	stepsPad.PaddingLeft = UDim.new(0, 8)
	stepsPad.PaddingRight = UDim.new(0, 10)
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
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = neutralTile(base),
			BorderSizePixel = 0,
			Parent = row,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 6), Parent = tile })
		local glyph = new("ImageLabel", {
			Name = UUID.Static("StepGlyph"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(11, 11),
			BackgroundTransparency = 1,
			Image = Icons[step.Icon] or Icons["circle"],
			ImageColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
			ImageTransparency = 0.35,
			Parent = tile,
		})
		local scale = new("UIScale", { Scale = 1, Parent = tile })
		local label = new("TextLabel", {
			Name = UUID.Static("StepLabel"),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 28, 0.5, 0),
			Size = UDim2.new(1, -(28 + 66), 1, 0),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = step.Label,
			TextSize = 12,
			TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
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
			Text = Locale.resolve("Queued"),
			TextSize = 10,
			TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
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
			Scale = scale,
			Icon = Icons[step.Icon] or Icons["circle"],
			State = "pending",
		}
	end

	new("TextLabel", {
		Name = UUID.Static("LoadingHint"),
		Position = UDim2.fromOffset(CONTENT_PAD, STEPS_TOP + stepsHeight + HINT_GAP),
		Size = UDim2.new(1, -(CONTENT_PAD * 2), 0, HINT_H),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = Locale.resolve("This only takes a moment."),
		TextSize = 10,
		TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200),
		TextTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})

	self._stepRows = rows
	self._stepIndex = 1
	self._statusRow = statusRow
	self._statusTile = statusTile
	self._statusGlyph = statusGlyph
	self._statusScale = statusScale
	self._statusTitle = statusTitle
	self._statusSub = statusSub
	self._percentChip = percentChip
	self._percentChipStroke = chipStroke
	self._barTrack = barTrack
	self._barFill = fill
	self._barGradient = fillGradient
	self._sheenGradient = sheenGradient
	self._sheenSpin = Tween.StartSpin(sheenGradient, { Offset = Vector2.new(1, 0) }, "SpinBurst")
	self._stepsStroke = stepsStroke
	self._stepsCard = stepsCard
	self._percent = percent
end

local function paintStepRow(self, row, state, animate)
	if not row then
		return
	end
	local theme = self._theme
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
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
		row.Glyph.Image = Icons["check"] or row.Icon
		row.Glyph.ImageColor3 = accentText(SUCCESS_COLOR, onDark)
		row.Label.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		row.Status.Text = Locale.resolve("Done")
		row.Status.TextColor3 = accentText(SUCCESS_COLOR, onDark)
	elseif state == "failed" then
		row.Tile.BackgroundColor3 = tileFill(ERROR_COLOR, base)
		row.Glyph.Image = Icons["x"] or row.Icon
		row.Glyph.ImageColor3 = accentText(ERROR_COLOR, onDark)
		row.Label.TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1)
		row.Status.Text = Locale.resolve("Failed")
		row.Status.TextColor3 = accentText(ERROR_COLOR, onDark)
	elseif state == "active" then
		row.Tile.BackgroundColor3 = tileFill(accent, base)
		row.Glyph.Image = row.Icon
		row.Glyph.ImageColor3 = accentText(accent, onDark)
		row.Label.TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1)
		row.Status.Text = Locale.resolve("Working")
		row.Status.TextColor3 = accentText(accent, onDark)
		row.Pulse =
			Tween.Play(row.Tile, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), {
				BackgroundTransparency = 0.3,
			})
	else
		row.Tile.BackgroundColor3 = neutralTile(base)
		row.Glyph.Image = row.Icon
		row.Glyph.ImageColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		row.Glyph.ImageTransparency = 0.35
		row.Label.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		row.Label.TextTransparency = 0.15
		row.Status.Text = Locale.resolve("Queued")
		row.Status.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		row.Status.TextTransparency = 0.45
	end

	if animate ~= false and (state == "done" or state == "failed") then
		row.Scale.Scale = 0.86
		Tween.Play(row.Scale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	end
end

local function setStepState(self, index, state)
	paintStepRow(self, self._stepRows[index], state, true)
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

local function buttonMotion(button)
	local scale = new("UIScale", { Parent = button, Scale = 1 })
	button.MouseEnter:Connect(function()
		Tween.Play(scale, "HoverIn", { Scale = 1.02 })
	end)
	button.MouseLeave:Connect(function()
		Tween.Play(scale, "HoverOut", { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		Tween.Play(scale, "Fast", { Scale = 0.97 })
	end)
	button.MouseButton1Up:Connect(function()
		Tween.Play(scale, "HoverIn", { Scale = 1.02 })
	end)
	return scale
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
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(108, 140, 255)
	local secondary = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
	local primary = theme.PrimaryTextColor or Color3.new(1, 1, 1)
	local DISCORD_TINT = Color3.fromRGB(88, 101, 242)
	local PREMIUM_TINT = Color3.fromRGB(240, 178, 76)

	local body = new("CanvasGroup", {
		Name = UUID.Static("KeyBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._card,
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
		Parent = self._card,
	})
	self._leftPanel = leftPanel
	self._leftCards = {}
	self._tintedCards = {}
	local leftY = LEFT_TOP

	local function shell(name, x, y, w, h, tint)
		local card = new("CanvasGroup", {
			Name = UUID.Static(name),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = if tint then base:Lerp(tint, 0.12) else base,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			GroupTransparency = 1,
			ZIndex = 3,
			Parent = leftPanel,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = card })
		local gradient = new("UIGradient", { Parent = card })
		stampCardGradient(gradient, theme)
		rememberGradient(self, gradient)
		local stroke = new("UIStroke", {
			Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
			Transparency = 0.9,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = card,
		})
		if tint then
			self._tintedCards[#self._tintedCards + 1] = { Card = card, Tint = tint, Amount = 0.12 }
		end
		return card, stroke
	end

	local function hover(card, stroke, rest)
		local scale = new("UIScale", { Parent = card, Scale = 1 })
		card.MouseEnter:Connect(function()
			Tween.Play(scale, "HoverIn", { Scale = 1.012 })
			Tween.Play(stroke, "Fast", { Transparency = math.max(0.45, rest - 0.3) })
		end)
		card.MouseLeave:Connect(function()
			Tween.Play(scale, "HoverOut", { Scale = 1 })
			Tween.Play(stroke, "Fast", { Transparency = rest })
		end)
		return scale
	end

	local function register(card, height)
		card:SetAttribute("RestY", leftY)
		self._leftCards[#self._leftCards + 1] = card
		leftY += height + CARD_GAP
	end

	-- CanvasGroup is not a button, so clicks get their own transparent layer on
	-- top of the card. Hover stays on the card itself.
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
	local execCard, execStroke = shell("ExecutorCard", CONTENT_PAD, leftY, PANEL_W, 88)
	register(execCard, 88)

	local execTile = new("Frame", {
		Name = UUID.Static("ExecutorTile"),
		Position = UDim2.fromOffset(14, 23),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = tileFill(accent, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = execCard,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = execTile })
	local execGlyph = new("ImageLabel", {
		Name = UUID.Static("ExecutorGlyph"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundTransparency = 1,
		Image = Icons["terminal"] or Icons["code"],
		ImageColor3 = accentText(accent, isDark(base)),
		ZIndex = 3,
		Parent = execTile,
	})
	rememberTile(self, execTile, execGlyph)

	new("TextLabel", {
		Name = UUID.Static("ExecutorCaption"),
		Position = UDim2.fromOffset(68, 21),
		Size = UDim2.fromOffset(PANEL_W - 68 - 96, 10),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = "EXECUTOR",
		TextSize = 9,
		TextColor3 = secondary,
		TextTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	local chipW = math.clamp(#execStatus * 5.6 + 26, 64, 92)
	local statusChip = new("Frame", {
		Name = UUID.Static("ExecutorStatus"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(chipW, 20),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.02, 1),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = execCard,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = statusChip })
	local statusStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.new(1, 1, 1),
		Transparency = 0.9,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = statusChip,
	})
	local statusDot = new("Frame", {
		Name = UUID.Static("StatusDot"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = execColor,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = statusChip,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = statusDot })
	local statusLabel = new("TextLabel", {
		Name = UUID.Static("StatusLabel"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 18, 0.5, 0),
		Size = UDim2.new(1, -22, 1, 0),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = execStatus,
		TextSize = 9,
		TextColor3 = secondary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = statusChip,
	})

	local execNameLabel = new("TextLabel", {
		Name = UUID.Static("ExecutorName"),
		Position = UDim2.fromOffset(68, 34),
		Size = UDim2.fromOffset(PANEL_W - 68 - chipW - 24, 18),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = execName,
		TextSize = 14,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	new("TextLabel", {
		Name = UUID.Static("ExecutorHint"),
		Position = UDim2.fromOffset(68, 54),
		Size = UDim2.fromOffset(PANEL_W - 68 - 14, 12),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = Locale.resolve("Detected on this device"),
		TextSize = 9,
		TextColor3 = secondary,
		TextTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = execCard,
	})

	self._execCard = execCard
	self._execStroke = execStroke
	self._execNameLabel = execNameLabel
	self._statusChip = statusChip
	self._statusStroke = statusStroke
	self._statusLabel = statusLabel

	----------------------------------------------------------------- discord
	if self._discordLink or self._discordGuildId then
		local dcW = PANEL_W - 24
		local dcCard, dcStroke = shell("DiscordCard", CONTENT_PAD, leftY, dcW, 102, DISCORD_TINT)
		register(dcCard, 102)
		hover(dcCard, dcStroke, 0.9)

		local dcTile = new("Frame", {
			Name = UUID.Static("DiscordTile"),
			Position = UDim2.fromOffset(14, 19),
			Size = UDim2.fromOffset(64, 64),
			BackgroundColor3 = tileFill(DISCORD_TINT, base),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = dcCard,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = dcTile })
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
			new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = dcImage })
		else
			local dcGlyph = new("ImageLabel", {
				Name = UUID.Static("DiscordGlyph"),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(26, 26),
				BackgroundTransparency = 1,
				Image = Icons["message-circle"] or Icons["users"],
				ImageColor3 = accentText(DISCORD_TINT, isDark(base)),
				ZIndex = 3,
				Parent = dcTile,
			})
			rememberTile(self, dcTile, dcGlyph, nil, DISCORD_TINT)
		end

		local dcTitle = new("TextLabel", {
			Name = UUID.Static("DiscordTitle"),
			Position = UDim2.fromOffset(90, 25),
			Size = UDim2.fromOffset(dcW - 90 - 40, 15),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			Text = Locale.resolve("Discord"),
			TextSize = 13,
			TextColor3 = primary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = dcCard,
		})
		local dcSub = new("TextLabel", {
			Name = UUID.Static("DiscordSub"),
			Position = UDim2.fromOffset(90, 43),
			Size = UDim2.fromOffset(dcW - 90 - 14, 13),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = Locale.resolve("Tap to copy the invite"),
			TextSize = 10,
			TextColor3 = secondary,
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
			Position = UDim2.fromOffset(90, 61),
			Size = UDim2.fromOffset(dcW - 90 - 14, 13),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			RichText = true,
			Text = "Connecting…",
			TextSize = 10,
			TextColor3 = secondary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = dcCard,
		})

		local dcRefresh = new("TextButton", {
			Name = UUID.Static("DiscordRefresh"),
			Position = UDim2.fromOffset(dcW - 38, 10),
			Size = UDim2.fromOffset(26, 26),
			BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.02, 1),
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 4,
			Parent = dcCard,
		})
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dcRefresh })
		local dcRefreshStroke = new("UIStroke", {
			Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
			Transparency = math.max(theme.StrokeTransparency or 0.9, 0.85),
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = dcRefresh,
		})
		local dcRefreshIcon = new("ImageLabel", {
			Name = UUID.Static("RefreshIcon"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = Icons["refresh-cw"] or Icons["rotate-cw"],
			ImageColor3 = accent,
			ImageTransparency = 0.2,
			ZIndex = 4,
			Parent = dcRefresh,
		})
		dcRefresh.MouseEnter:Connect(function()
			Tween.Play(dcRefreshIcon, "Fast", { ImageTransparency = 0 })
		end)
		dcRefresh.MouseLeave:Connect(function()
			Tween.Play(dcRefreshIcon, "Fast", { ImageTransparency = 0.2 })
		end)
		dcRefresh.MouseButton1Click:Connect(function()
			self:_refreshDiscord(true)
		end)
		if self._discordLink then
			clickArea(dcCard).MouseButton1Click:Connect(function()
				copyLink(self, self._discordLink)
			end)
		end

		self._dcCard = dcCard
		self._dcStroke = dcStroke
		self._dcTitle = dcTitle
		self._dcSub = dcSub
		self._dcStats = dcStats
		self._dcSuccessHex = successHex
		self._dcRefresh = dcRefresh
		self._dcRefreshStroke = dcRefreshStroke
		self._dcRefreshIcon = dcRefreshIcon
	end

	----------------------------------------------------------------- premium
	if self._premiumLink then
		local premiumW = PANEL_W - 56
		local premiumCard, premiumStroke = shell("PremiumCard", CONTENT_PAD, leftY, premiumW, 64, PREMIUM_TINT)
		register(premiumCard, 64)
		hover(premiumCard, premiumStroke, 0.9)

		local premiumTile = new("Frame", {
			Name = UUID.Static("PremiumTile"),
			Position = UDim2.fromOffset(14, 15),
			Size = UDim2.fromOffset(34, 34),
			BackgroundColor3 = tileFill(PREMIUM_TINT, base),
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = premiumCard,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = premiumTile })
		local premiumGlyph = new("ImageLabel", {
			Name = UUID.Static("PremiumGlyph"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 16),
			BackgroundTransparency = 1,
			Image = Icons["crown"] or Icons["gem"],
			ImageColor3 = accentText(PREMIUM_TINT, isDark(base)),
			ZIndex = 3,
			Parent = premiumTile,
		})
		rememberTile(self, premiumTile, premiumGlyph, nil, PREMIUM_TINT)

		local premiumTitle = new("TextLabel", {
			Name = UUID.Static("PremiumTitle"),
			Position = UDim2.fromOffset(58, 14),
			Size = UDim2.fromOffset(premiumW - 58 - 28, 15),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.SemiBold),
			Text = self._premiumTitle or Locale.resolve("Purchase premium"),
			TextSize = 12,
			TextColor3 = primary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = premiumCard,
		})
		local premiumSub = new("TextLabel", {
			Name = UUID.Static("PremiumSub"),
			Position = UDim2.fromOffset(58, 32),
			Size = UDim2.fromOffset(premiumW - 58 - 28, 13),
			BackgroundTransparency = 1,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = self._premiumDescription or Locale.resolve("Unlock more with a premium key"),
			TextSize = 9,
			TextColor3 = secondary,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = premiumCard,
		})
		local premiumChevron = new("ImageLabel", {
			Name = UUID.Static("PremiumChevron"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			Image = Icons["arrow-up-right"] or Icons["chevron-right"],
			ImageColor3 = accent,
			ImageTransparency = 0.3,
			ZIndex = 3,
			Parent = premiumCard,
		})
		premiumCard.MouseEnter:Connect(function()
			Tween.Play(premiumChevron, "Fast", { ImageTransparency = 0 })
		end)
		premiumCard.MouseLeave:Connect(function()
			Tween.Play(premiumChevron, "Fast", { ImageTransparency = 0.3 })
		end)
		clickArea(premiumCard).MouseButton1Click:Connect(function()
			copyLink(self, self._premiumLink, "Premium link copied", "Open it in your browser to continue.")
		end)

		self._premiumCard = premiumCard
		self._premiumStroke = premiumStroke
		self._premiumTitleLabel = premiumTitle
		self._premiumSubLabel = premiumSub
		self._premiumChevron = premiumChevron
	end

	------------------------------------------------------------------ right side
	new("TextLabel", {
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
	local heading = new("TextLabel", {
		Name = UUID.Static("KeyHeading"),
		Position = UDim2.fromOffset(CONTENT_PAD, 27),
		Size = UDim2.fromOffset(PANEL_W, 28),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = Locale.resolve("Enter your key"),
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
		Text = Locale.resolve("One check, then your key is saved on this device."),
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
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = theme.InputBackgroundTransparency or 0.9,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		PlaceholderText = Locale.resolve("Paste or type your key"),
		PlaceholderColor3 = secondary,
		Text = "",
		TextSize = 13,
		TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = field })
	local fieldStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(80, 80, 80),
		Transparency = math.max(theme.StrokeTransparency or 0.95, 0.85),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = field,
	})
	fieldStroke:SetAttribute(UUID.Static("PageFadeBase"), fieldStroke.Transparency)
	local fieldGlow = new("UIStroke", {
		Color = accent,
		Transparency = 1,
		Thickness = 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = field,
	})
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
		Image = Icons["key"] or Icons["link"],
		ImageColor3 = accent,
		ZIndex = 3,
		Parent = field,
	})

	field.Focused:Connect(function()
		Tween.Play(fieldGlow, "Smooth", { Transparency = 0.6 })
		Tween.Play(fieldStroke, "Smooth", { Transparency = 1 })
	end)
	field.FocusLost:Connect(function(enterPressed)
		Tween.Play(fieldGlow, "Smooth", { Transparency = 1 })
		local live = self._theme or theme
		Tween.Play(fieldStroke, "Smooth", {
			Transparency = math.max(live.StrokeTransparency or 0.95, 0.85),
		})
		if enterPressed then
			self:_submitKey()
		end
	end)
	self._field = field
	self._fieldGlow = fieldGlow
	self._fieldStroke = fieldStroke
	self._keyIcon = keyIcon

	local paste = new("TextButton", {
		Name = UUID.Static("PasteKey"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -CONTENT_PAD - 7, 0, 92 + 22),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.02, 1),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 4,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = paste })
	local pasteStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = math.max(theme.StrokeTransparency or 0.9, 0.85),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = paste,
	})
	local pasteIcon = new("ImageLabel", {
		Name = UUID.Static("PasteIcon"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = Icons["clipboard-paste"] or Icons["clipboard"],
		ImageColor3 = accent,
		ImageTransparency = 0.15,
		ZIndex = 4,
		Parent = paste,
	})
	buttonMotion(paste)
	paste.MouseEnter:Connect(function()
		Tween.Play(pasteIcon, "Fast", { ImageTransparency = 0 })
	end)
	paste.MouseLeave:Connect(function()
		Tween.Play(pasteIcon, "Fast", { ImageTransparency = 0.15 })
	end)
	paste.MouseButton1Click:Connect(function()
		self:_pasteKey()
	end)
	self._paste = paste
	self._pasteStroke = pasteStroke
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
		Text = Locale.resolve("Continue"),
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = continue })
	buttonMotion(continue)
	self._continue = continue
	continue.MouseButton1Click:Connect(function()
		self:_submitKey()
	end)

	local getKey = new("TextButton", {
		Name = UUID.Static("GetKey"),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -CONTENT_PAD, 0, 178),
		Size = UDim2.fromOffset(128, 44),
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = theme.InputBackgroundTransparency or 0.9,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = Locale.resolve("Get a key"),
		TextSize = 12,
		TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = getKey })
	local getKeyStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = math.max(theme.StrokeTransparency or 0.9, 0.85),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = getKey,
	})
	local getKeyIcon = new("ImageLabel", {
		Name = UUID.Static("LinkIcon"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundTransparency = 1,
		Image = Icons["link"] or Icons["external-link"],
		ImageColor3 = accent,
		ZIndex = 3,
		Parent = getKey,
	})
	buttonMotion(getKey)
	getKey.MouseButton1Click:Connect(function()
		local url = self._validator:GetKeyLink()
		copyLink(self, url)
	end)
	self._getKey = getKey
	self._getKeyStroke = getKeyStroke
	self._getKeyIcon = getKeyIcon

	local historyCard = new("Frame", {
		Name = UUID.Static("HistoryCard"),
		Position = UDim2.fromOffset(CONTENT_PAD, 236),
		Size = UDim2.fromOffset(PANEL_W, 62),
		BackgroundColor3 = base,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 10), Parent = historyCard })
	local historyGradient = new("UIGradient", { Parent = historyCard })
	stampCardGradient(historyGradient, theme)
	rememberGradient(self, historyGradient)
	local historyStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = 0.92,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = historyCard,
	})

	local historyTile = new("Frame", {
		Name = UUID.Static("IconTile"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = tileFill(accent, base),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = historyCard,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 9), Parent = historyTile })
	local historyGlyph = new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(15, 15),
		BackgroundTransparency = 1,
		Image = Icons["history"] or Icons["clock"],
		ImageColor3 = accentText(accent, isDark(base)),
		ZIndex = 3,
		Parent = historyTile,
	})
	rememberTile(self, historyTile, historyGlyph)

	local historyTitle = new("TextLabel", {
		Name = UUID.Static("HistoryTitle"),
		Position = UDim2.fromOffset(52, 13),
		Size = UDim2.fromOffset(PANEL_W - 52 - 92, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.SemiBold),
		Text = Locale.resolve("Key history"),
		TextSize = 12,
		TextColor3 = primary,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = historyCard,
	})
	local historySub = new("TextLabel", {
		Name = UUID.Static("HistorySub"),
		Position = UDim2.fromOffset(52, 31),
		Size = UDim2.fromOffset(PANEL_W - 52 - 92, 13),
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
		BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.02, 1),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = Locale.resolve("Clear"),
		TextSize = 10,
		TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = false,
		ZIndex = 4,
		Parent = historyCard,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 8), Parent = clearSaved })
	local clearStroke = new("UIStroke", {
		Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
		Transparency = math.max(theme.StrokeTransparency or 0.9, 0.85),
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = clearSaved,
	})
	buttonMotion(clearSaved)
	clearSaved.MouseButton1Click:Connect(function()
		self:_clearSavedKeys()
	end)
	self._historyCard = historyCard
	self._historyStroke = historyStroke
	self._historyTitle = historyTitle
	self._historySub = historySub
	self._clearSaved = clearSaved
	self._clearSavedStroke = clearStroke

	local footIcon = new("ImageLabel", {
		Name = UUID.Static("FootIcon"),
		Position = UDim2.fromOffset(CONTENT_PAD, 309),
		Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		Image = Icons["shield-check"] or Icons["shield"],
		ImageColor3 = accent,
		ImageTransparency = 0.25,
		ZIndex = 3,
		Parent = body,
	})
	new("TextLabel", {
		Name = UUID.Static("FootText"),
		Position = UDim2.fromOffset(CONTENT_PAD + 18, 307),
		Size = UDim2.fromOffset(PANEL_W - 18, 14),
		BackgroundTransparency = 1,
		FontFace = Constants.Font(Enum.FontWeight.Medium),
		Text = Locale.resolve("Saved locally. Never shared."),
		TextSize = 9,
		TextColor3 = secondary,
		TextTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = body,
	})
	self._footIcon = footIcon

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
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(108, 140, 255)
	local secondary = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
	local primaryText = theme.PrimaryTextColor or Color3.new(1, 1, 1)

	if self._field then
		self._field.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		self._field.BackgroundTransparency = theme.InputBackgroundTransparency or 0.9
		self._field.TextColor3 = primaryText
		self._field.PlaceholderColor3 = secondary
	end
	if self._fieldStroke then
		self._fieldStroke.Color = theme.StrokeColor or Color3.fromRGB(80, 80, 80)
	end
	if self._fieldGlow then
		self._fieldGlow.Color = accent
	end
	if self._keyIcon then
		self._keyIcon.ImageColor3 = accent
	end
	if self._paste then
		self._paste.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
	end
	if self._pasteStroke then
		self._pasteStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._pasteIcon then
		self._pasteIcon.ImageColor3 = accent
	end
	if self._continue then
		self._continue.BackgroundColor3 = accent
	end
	if self._getKey then
		self._getKey.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		self._getKey.TextColor3 = primaryText
	end
	if self._getKeyStroke then
		self._getKeyStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._getKeyIcon then
		self._getKeyIcon.ImageColor3 = accent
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
	if self._execCard then
		self._execCard.BackgroundColor3 = base
	end
	if self._execStroke then
		self._execStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._execNameLabel then
		self._execNameLabel.TextColor3 = primaryText
	end
	if self._statusChip then
		self._statusChip.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
	end
	if self._statusStroke then
		self._statusStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._statusLabel then
		self._statusLabel.TextColor3 = secondary
	end
	for _, record in ipairs(self._tintedCards or {}) do
		record.Card.BackgroundColor3 = base:Lerp(record.Tint, record.Amount)
	end
	if self._dcCard then
		self._dcCard.BackgroundColor3 = base:Lerp(Color3.fromRGB(88, 101, 242), 0.12)
	end
	if self._dcStroke then
		self._dcStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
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
	if self._dcRefresh then
		self._dcRefresh.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
	end
	if self._dcRefreshStroke then
		self._dcRefreshStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._dcRefreshIcon then
		self._dcRefreshIcon.ImageColor3 = accent
	end
	if self._premiumCard then
		self._premiumCard.BackgroundColor3 = base:Lerp(Color3.fromRGB(240, 178, 76), 0.12)
	end
	if self._premiumStroke then
		self._premiumStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._premiumTitleLabel then
		self._premiumTitleLabel.TextColor3 = primaryText
	end
	if self._premiumSubLabel then
		self._premiumSubLabel.TextColor3 = secondary
	end
	if self._premiumChevron then
		self._premiumChevron.ImageColor3 = accent
	end
	if self._historyCard then
		self._historyCard.BackgroundColor3 = base
	end
	if self._historyStroke then
		self._historyStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	if self._historyTitle then
		self._historyTitle.TextColor3 = primaryText
	end
	if self._historySub then
		self._historySub.TextColor3 = secondary
	end
	if self._clearSaved then
		self._clearSaved.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		self._clearSaved.TextColor3 = primaryText
	end
	if self._clearSavedStroke then
		self._clearSavedStroke.Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255)
	end
	local window = theme.WindowColor or Color3.fromRGB(15, 15, 16)
	local artBase = base:Lerp(accent, if isDark(base) then 0.1 else 0)
	if self._artWash then
		self._artWash.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, artBase:Lerp(accent, 0.26)),
			ColorSequenceKeypoint.new(1, artBase),
		})
	end
	if self._artMark then
		self._artMark.ImageColor3 = accent
	end
	for _, scrim in ipairs({ self._artScrim, self._topScrim, self._bottomScrim }) do
		if scrim then
			scrim.BackgroundColor3 = window
		end
	end

	restampTiles(self, theme)
	self:_rebuildSavedKeys()
end
local function buildSuccess(self)
	local theme = self._theme

	local body = new("CanvasGroup", {
		Name = UUID.Static("SuccessBody"),
		Position = UDim2.fromOffset(SPLIT_X, HEADER_HEIGHT),
		Size = UDim2.new(0, CARD_WIDTH - SPLIT_X, 1, -HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = self._card,
	})
	self._successBody = body

	local ringSize = 76
	local ring = new("Frame", {
		Name = UUID.Static("SuccessRing"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(ringSize, ringSize),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = body,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
	new("UIStroke", {
		Color = SUCCESS_COLOR,
		Transparency = 0.35,
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ring,
	})

	local check = new("Frame", {
		Name = UUID.Static("Check"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = ring,
	})
	local barShort = new("Frame", {
		Name = UUID.Static("CheckShort"),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(9, 22),
		Size = UDim2.fromOffset(0, 5),
		Rotation = 45,
		BackgroundColor3 = SUCCESS_COLOR,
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
		BackgroundColor3 = SUCCESS_COLOR,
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
		TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = body,
	})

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
		if bars[2].Parent then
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
		if snapshot.Parent then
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
	Tween.Play(body, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		GroupTransparency = 0,
	})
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
		task.delay(0.07 * (index - 1), function()
			if not card.Parent then
				return
			end
			Tween.Play(card, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				GroupTransparency = 0,
				Position = UDim2.fromOffset(CONTENT_PAD, restY),
			})
		end)
	end
end

function KeyScreen:_showKeyPhase()
	if not self._card then
		return
	end
	self._subtitle.Text = Locale.resolve("Enter your key to continue")
	Tween.Play(self._card, "Smooth", { Size = UDim2.fromOffset(CARD_WIDTH, KEY_HEIGHT) })
	self:_phaseOut(self._splash)
	self:_phaseOut(self._loadingBody)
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
	local secondary = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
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
			BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = math.min((theme.InputBackgroundTransparency or 0.9) + 0.02, 1),
			BorderSizePixel = 0,
			AutoButtonColor = false,
			FontFace = Constants.Font(Enum.FontWeight.Medium),
			Text = key,
			TextSize = 10,
			TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			Parent = holder,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 7), Parent = chip })
		local chipStroke = new("UIStroke", {
			Color = theme.StrokeColor or Color3.fromRGB(255, 255, 255),
			Transparency = math.max(theme.StrokeTransparency or 0.9, 0.85),
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = chip,
		})
		local chipPad = new("UIPadding", { Parent = chip })
		chipPad.PaddingLeft = UDim.new(0, 9)
		chipPad.PaddingRight = UDim.new(0, 22)
		buttonMotion(chip)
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
			Image = Icons["x"] or Icons["circle-x"],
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

		chipStroke:SetAttribute(UUID.Static("SavedKeyChip"), true)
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
		self._clearSaved.Text = Locale.resolve("Clear")
		self._clearSaved.Visible = #KeyServices.GetSavedKeys(record) > 0
	end
end

function KeyScreen:_clearSavedKeys()
	if not self._clearSaved then
		return
	end
	if not self._clearSavedConfirm then
		self._clearSavedConfirm = true
		self._clearSaved.Text = Locale.resolve("Confirm?")
		self._clearToken = (self._clearToken or 0) + 1
		local token = self._clearToken
		task.delay(2.5, function()
			if self._clearSaved and self._clearToken == token and self._clearSavedConfirm then
				self._clearSavedConfirm = nil
				self._clearSaved.Text = Locale.resolve("Clear")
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
		if version ~= self._discordVersion then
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
			self._discordStats = stats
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
	if self._discordPolling or not (self._discordGuildId or self._discordLink) then
		return
	end
	self._discordPolling = true
	task.spawn(function()
		while self._dcCard and self._keyBody and self._keyBody.Visible do
			self:_refreshDiscord()
			task.wait(60)
		end
		self._discordPolling = nil
	end)
end

function KeyScreen:_showSuccess(message)
	if not self._card then
		return
	end
	if self._successLabel then
		self._successLabel.Text = message or "Key accepted"
	end
	self._subtitle.Text = Locale.resolve("Access granted")
	self:_phaseOut(self._keyBody, self._keyFadeTargets)
	self:_phaseOut(self._loadingBody)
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
		if not self._card then
			return
		end
		self._continue.Text = Locale.resolve("Continue")
		self._continue.TextTransparency = 0
		self._field.TextEditable = true

		if valid then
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
			Tween.Play(self._fieldGlow, "Fast", { Transparency = 0.15 })
			task.delay(0.5, function()
				if self._fieldGlow then
					Tween.Play(self._fieldGlow, "Smooth", { Transparency = 1 })
				end
			end)
		end
	end)
end

function KeyScreen:_finish(message)
	-- Access is granted, so the card can no longer be dismissed early.
	if self._closeButton then
		self._closeButton.Visible = false
	end
	self:_showSuccess(message)
	task.delay(SUCCESS_HOLD, function()
		if not self._gui then
			return
		end
		Sound.Play("KeySystemClose")
		self:_fadeCard(1, FADE_OUT)
		task.delay(FADE_OUT + 0.05, function()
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
		self:_destroy()
		if self._resolve then
			self._resolve(false)
		end
	end)
end

function KeyScreen:_destroy()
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
	self._discordVersion = (self._discordVersion or 0) + 1
	self._discordBusy = nil
	if self._dragConn then
		self._dragConn:Disconnect()
		self._dragConn = nil
	end
	if self._viewportConn then
		self._viewportConn:Disconnect()
		self._viewportConn = nil
	end
	if self._aurora then
		self._aurora:Destroy()
		self._aurora = nil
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
		self._execChip = nil
		self._headerStrokes = nil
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
	local base = cardBase(theme)
	local accent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
	self._statusTitle.Text = step.Label
	self._statusSub.Text = string.format("Step %d of %d", index, #self._steps)
	self._statusGlyph.Image = Icons[step.Icon] or Icons["sparkles"]
	self._statusTile.BackgroundColor3 = tileFill(accent, base)
	self._statusGlyph.ImageColor3 = accentText(accent, isDark(base))
	self._statusTitle.TextTransparency = 0.7
	self._statusSub.TextTransparency = 0.7
	Tween.Play(self._statusTitle, "Fast", { TextTransparency = 0 })
	Tween.Play(self._statusSub, "Fast", { TextTransparency = 0 })
	if self._statusScale then
		self._statusScale.Scale = 0.9
		Tween.Play(
			self._statusScale,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
	end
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
		self._statusTitle.Text = Locale.resolve("Ready")
		self._statusSub.Text = Locale.resolve("Starting your interface")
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
	self._config = keyConfig
	self._loadingOnly = opts.LoadingOnly == true
	self._record = if self._loadingOnly then {} else (KeyServices.LoadRecord() or {})
	self._checking = nil
	self._discordLink = nil

	UUID.SetSecureMode(self._secure)
	SettingsStore.Load()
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
		self._discordImage = assetUrl(discordConfig.Image)
	end

	self._background = assetUrl(keyConfig.Background)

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
			Label = Locale.resolve("Preparing wallpapers"),
			Icon = "wallpaper",
			Weight = 2,
			Run = function(report)
				preloadWithDeadline(function(safeReport)
					WallpaperManager.Preload(self._theme, safeReport)
				end, report)
			end,
		},
		{
			Label = Locale.resolve("Loading assets"),
			Icon = "image",
			Weight = 2,
			Run = function(report)
				local list, seen = {}, {}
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
			Label = Locale.resolve("Loading sounds"),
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

	self._themeUnbind = ThemeManager.OnThemeApplied(function(theme)
		self._theme = theme
		self._title.TextColor3 = theme.TitleTextColor or Color3.new(1, 1, 1)
		self._subtitle.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		if self._closeIcon then
			self._closeIcon.ImageColor3 = theme.PopupTextColor or Color3.fromRGB(255, 255, 255)
		end
		if self._execChip then
			self._execChip.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		end
		for _, headerStroke in ipairs(self._headerStrokes or {}) do
			headerStroke.Color = theme.StrokeColor or Color3.new(1, 1, 1)
		end
		self._card.BackgroundColor3 = theme.WindowColor or Color3.fromRGB(15, 15, 16)
		self._card.BackgroundTransparency = 0
		self._stroke.Color = theme.StrokeColor or Color3.new(1, 1, 1)
		self._barGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, theme.AccentColor or Color3.fromRGB(14, 45, 178)),
			ColorSequenceKeypoint.new(1, theme.PrimaryColor or Color3.fromRGB(13, 44, 177)),
		})
		for _, gradient in ipairs(self._cardGradients or {}) do
			stampCardGradient(gradient, theme)
		end
		restampKeyPhase(self, theme)
		self._aurora:SetTheme(theme)
		if self._statusTitle then
			self._statusTitle.TextColor3 = theme.PrimaryTextColor or Color3.new(1, 1, 1)
			self._statusSub.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		end
		if self._splashTitle then
			self._splashTitle.TextColor3 = theme.TitleTextColor or Color3.new(1, 1, 1)
		end
		if self._splashChip then
			self._splashChip.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		end
		if self._splashChipStroke then
			self._splashChipStroke.Color = theme.StrokeColor or Color3.new(1, 1, 1)
		end
		if self._splashChipText then
			self._splashChipText.TextColor3 = theme.SecondaryTextColor or Color3.fromRGB(200, 200, 200)
		end
		if self._statusTile and self._statusGlyph then
			local base = cardBase(theme)
			local accent = theme.AccentColor or Color3.fromRGB(96, 165, 250)
			self._statusTile.BackgroundColor3 = tileFill(accent, base)
			self._statusGlyph.ImageColor3 = accentText(accent, isDark(base))
		end
		if self._percentChip then
			self._percentChip.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		end
		if self._percentChipStroke then
			self._percentChipStroke.Color = theme.StrokeColor or Color3.new(1, 1, 1)
		end
		if self._barTrack then
			self._barTrack.BackgroundColor3 = theme.InputBackgroundColor or Color3.fromRGB(255, 255, 255)
		end
		if self._barFill then
			self._barFill.BackgroundColor3 = theme.AccentColor or Color3.fromRGB(96, 165, 250)
		end
		if self._stepsStroke then
			self._stepsStroke.Color = theme.StrokeColor or Color3.new(1, 1, 1)
		end
		for _, row in ipairs(self._stepRows or {}) do
			paintStepRow(self, row, row.State or "pending", false)
		end
		if self._introComet then
			self._introComet.Color = ColorSequence.new(theme.AccentColor or Color3.fromRGB(14, 45, 178))
		end
		if self._introHalo then
			self._introHalo.BackgroundColor3 = theme.AccentColor or Color3.fromRGB(96, 165, 250)
		end
	end, self._card)

	local signal = Instance.new("BindableEvent")
	self._resolve = function(passed)
		signal:Fire(passed)
	end
	self._gui.Destroying:Connect(function()
		if self._card then
			self._resolve(false)
		end
	end)

	Sound.Play("KeySystemOpen")
	self:_fadeCard(0, FADE_IN)

	task.wait(INTRO_HOLD)
	if not self._card then
		return signal.Event:Wait()
	end
	self._subtitle.Text = Locale.resolve("Loading")
	self:_phaseOut(self._introBody, self._introFadeTargets)
	Tween.StopSpin(self._introComet)
	self._introSpin = nil
	Tween.Play(self._headerGroup, "Smooth", { GroupTransparency = 0 })
	self:_enterLoading()

	self:_runSteps()

	if self._loadingOnly then
		-- Loading-only path: no key UI and no success card, just fade the
		-- loader out once the assets are warm and let CreateWindow continue.
		if self._subtitle then
			self._subtitle.Text = Locale.resolve("Ready")
		end
		self:_phaseOut(self._loadingBody)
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
		return signal.Event:Wait()
	end

	if not self._validator:HasAny() then
		self:_finish("All set")
		return signal.Event:Wait()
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

	local passed = signal.Event:Wait()
	signal:Destroy()
	self:_destroy()
	return passed, nil
end

return KeyScreen
