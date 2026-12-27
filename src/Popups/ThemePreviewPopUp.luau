--[[
	Aetheris/Popups/ThemePreviewPopUp.luau

	Live miniature window preview rendered as a Novoline glass card. All labels
	are bars, so the mock reads as a card rather than readable text. The shell
	itself is the miniature window surface, so its fill follows the draft
	WindowColor / WindowTransparency for preview fidelity.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

--# selene: allow(undefined_variable)

local ThemeManager = require("../Themes/ThemeManager")
local LayoutBatch = require("../Utils/LayoutBatch")
local Tween = require("../Utils/Tween")
local IconProvider = require("../Utils/IconProvider")
local UUID = require("../Utils/UUID")
local WallpaperManager = require("../Utils/WallpaperManager")
local Constants = require("../Constants")
local PopupSurface = require("../Utils/PopupSurface")
local UserInputService = game:GetService("UserInputService")

local ThemePreviewPopUp = {}
ThemePreviewPopUp.__index = ThemePreviewPopUp

local POPUP_W, POPUP_H = 548, 328
local SIDEBAR_W = 148
local CORNER_SHELL = 20
local CORNER_INNER = 19
local CORNER_SECTION = 8
local CORNER_CARD = 6
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local ZINDEX_SHELL = 1201
local ZINDEX_AURA = 12
local ZINDEX_CONTENT = 13
local CLOSE_BG_REST = 0.92
local CLOSE_BG_HOVER = 0.84
local CLOSE_ICON_REST = 0.3
local CLOSE_ICON_HOVER = 0
local WHITE = Color3.new(1, 1, 1)
local FALLBACK_WINDOW = Color3.fromRGB(18, 18, 20)
local FALLBACK_ACCENT = Color3.fromRGB(120, 156, 210)
local FALLBACK_SHADOW = Color3.fromRGB(0, 0, 0)

local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_ICON = IconProvider.Get("circle-x") or "rbxassetid://76821953846248"
local SCRIPT_LOGO = Constants.BrandImage

local function clamp(value, min, max)
	return math.max(min, math.min(max, value))
end

local function luminance(color)
	return color.R * 0.299 + color.G * 0.587 + color.B * 0.114
end

local function ramp(points)
	local keypoints = {}
	for _, point in ipairs(points) do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

-- A vertical glass sheen: white multiply at the top, a slightly deeper bottom.
local function stampGlassGradient(gradient, base)
	local bottom = if luminance(base) < 0.5 then 0.82 else 0.94
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function addCorner(inst, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = inst
	return corner
end

local function makeFrame(parent, name, position, size)
	local frame = Instance.new("Frame")
	frame.Name = UUID.Static(name)
	frame.BorderSizePixel = 0
	frame.Position = position
	frame.Size = size
	frame.Parent = parent
	return frame
end

local function makeIcon(parent, name, image, position, size)
	local icon = Instance.new("ImageLabel")
	icon.Name = UUID.Static(name)
	icon.BorderSizePixel = 0
	icon.BackgroundTransparency = 1
	icon.Image = image
	icon.ImageColor3 = WHITE
	icon.Position = position
	icon.Size = size
	icon.Parent = parent
	return icon
end

-- Borderless 1 px rim: the outer frame is painted the stroke colour and an inner
-- fill sits 1 px inside it, so no stroke instance is needed.
local function makeRimSurface(parent, name, position, size, radius)
	local rim = makeFrame(parent, name, position, size)
	addCorner(rim, radius)
	local fill = makeFrame(rim, name .. "Fill", UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2))
	addCorner(fill, math.max(radius - 1, 0))
	return rim, fill
end

function ThemePreviewPopUp.new(parent, window)
	local self = setmetatable({}, ThemePreviewPopUp)
	self._parent = parent
	self._window = window
	self._open = false
	self._theme = {}
	self._activeTheme = (window and window._theme) or ThemeManager.GetCurrent()

	local el = {}
	self._elements = el
	local bars = {}
	el.bars = bars

	local function makeBar(host, name, position, size, tone, radius)
		local bar = makeFrame(host, name, position, size)
		addCorner(bar, radius or 3)
		table.insert(bars, { frame = bar, tone = tone or "text" })
		return bar
	end

	local shell = Instance.new("CanvasGroup")
	shell.Name = UUID.Generate("ThemePreviewShell")
	shell.BorderSizePixel = 0
	local shellConstraint = PopupSurface.FitShell(shell)
	-- Bigger than the shared popup shell so the miniature window has room to read.
	shellConstraint.MinSize = Vector2.new(340, 0)
	shellConstraint.MaxSize = Vector2.new(560, 520)
	shell.Size = UDim2.fromScale(0.68, 0)
	shell.ZIndex = ZINDEX_SHELL
	shell.Visible = false
	shell.GroupTransparency = 1
	shell.Active = true
	shell.BackgroundColor3 = WHITE
	shell.BackgroundTransparency = 0.92
	shell.Parent = parent
	self._shell = shell
	el.shell = shell
	el.shellStroke = shell

	addCorner(shell, CORNER_SHELL)

	local shellFill = makeFrame(shell, "ShellFill", UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2))
	addCorner(shellFill, CORNER_INNER)
	shellFill.BackgroundColor3 = FALLBACK_WINDOW
	shellFill.BackgroundTransparency = 0
	el.shellFill = shellFill

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, FALLBACK_WINDOW)
	shellGradient.Parent = shellFill
	el.shellGradient = shellGradient

	local shellShadow = Instance.new("UIShadow")
	shellShadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shellShadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shellShadow.Color = FALLBACK_SHADOW
	shellShadow.Transparency = 1
	shellShadow.Parent = shell
	el.shellShadow = shellShadow
	-- Kept for callers reading the old element name.
	el.shellGlow = shellShadow

	local aura = makeFrame(shell, "Aura", UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2))
	aura.BackgroundColor3 = FALLBACK_ACCENT
	aura.BackgroundTransparency = 0
	aura.ZIndex = ZINDEX_AURA
	aura.Parent = shell
	addCorner(aura, CORNER_INNER)
	local auraGradient = Instance.new("UIGradient")
	auraGradient.Rotation = 35
	auraGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.78),
		NumberSequenceKeypoint.new(0.25, 0.94),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	auraGradient.Parent = aura
	el.aura = aura

	local contentLayer = makeFrame(shell, "Content", UDim2.fromOffset(1, 1), UDim2.new(1, -2, 0, 0))
	contentLayer.BackgroundTransparency = 1
	contentLayer.ZIndex = ZINDEX_CONTENT
	el.contentLayer = contentLayer

	-- The miniature window keeps its authored 548x328 layout; only this textless
	-- mock is UIScale'd to fit the responsive shell (it has no rendered text).
	local mock = makeFrame(contentLayer, "Mock", UDim2.fromOffset(0, 0), UDim2.fromOffset(POPUP_W - 2, POPUP_H - 2))
	mock.BackgroundTransparency = 1
	mock.ZIndex = ZINDEX_CONTENT
	el.mock = mock
	local mockScale = Instance.new("UIScale")
	mockScale.Scale = 1
	mockScale.Parent = mock

	local function measureMock()
		if not shell.Parent then
			return nil
		end
		local shellWidth = shell.AbsoluteSize.X
		if shellWidth <= 2 then
			return nil
		end
		local scale = (shellWidth - 2) / (POPUP_W - 2)
		local height = math.ceil((POPUP_H - 2) * scale) + 1
		if mockScale.Scale == scale and contentLayer.Size.Y.Offset == height then
			return nil
		end
		return { scale = scale, height = height }
	end
	local function applyMock(plan)
		if not shell.Parent then
			return
		end
		if mockScale.Scale ~= plan.scale then
			mockScale.Scale = plan.scale
		end
		if contentLayer.Size.Y.Offset ~= plan.height then
			contentLayer.Size = UDim2.new(1, -2, 0, plan.height)
		end
	end
	local function fitMock()
		LayoutBatch.Enqueue(self, measureMock, applyMock)
	end
	self._scaleConn = shell:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitMock)
	local initial = measureMock()
	if initial then
		applyMock(initial)
	end

	local sidebar = makeFrame(mock, "MiniSidebar", UDim2.fromOffset(0, 0), UDim2.new(0, SIDEBAR_W, 1, 0))
	sidebar.Active = true
	addCorner(sidebar, CORNER_INNER)
	el.sidebar = sidebar

	local logo = Instance.new("ImageLabel")
	logo.Name = UUID.Static("MiniLogo")
	logo.BorderSizePixel = 0
	logo.BackgroundTransparency = 1
	logo.Image = (window and window._brandImage) or SCRIPT_LOGO
	logo.Size = UDim2.fromOffset(40, 32)
	logo.Position = UDim2.fromOffset(12, 12)
	logo.Parent = sidebar
	addCorner(logo, 6)
	el.logo = logo

	makeBar(sidebar, "MiniAppTitle", UDim2.fromOffset(58, 16), UDim2.fromOffset(52, 8), "title", 4)

	local chips = {}
	local chipDefs = {
		{ key = "primary", width = 15 },
		{ key = "secondary", width = 15 },
		{ key = "accent", width = 15 },
		{ key = "contrast", width = 15 },
	}
	local chipX = 58
	for i, def in ipairs(chipDefs) do
		local chip = makeFrame(sidebar, "MiniChip" .. i, UDim2.fromOffset(chipX, 30), UDim2.fromOffset(def.width, 8))
		addCorner(chip, 4)
		chips[i] = { frame = chip, key = def.key }
		chipX += def.width + 3
	end
	el.chips = chips

	local searchBox = makeFrame(sidebar, "MiniSearch", UDim2.fromOffset(12, 54), UDim2.new(1, -24, 0, 20))
	addCorner(searchBox, 6)
	el.searchBox = searchBox

	local searchIcon = makeIcon(
		searchBox,
		"MiniSearchIcon",
		IconProvider.Get("search"),
		UDim2.fromOffset(7, 5),
		UDim2.fromOffset(10, 10)
	)
	el.searchIcon = searchIcon

	makeBar(searchBox, "MiniSearchBar", UDim2.fromOffset(24, 7), UDim2.fromOffset(54, 5), "muted", 3)

	local navDefs = {
		{ icon = IconProvider.Get("house"), active = true },
		{ icon = IconProvider.Get("sliders-horizontal"), active = false },
		{ icon = IconProvider.Get("text-cursor"), active = false },
		{ icon = IconProvider.Get("bell"), active = false },
		{ icon = IconProvider.Get("play"), active = false },
	}
	local navRows = {}
	for i, def in ipairs(navDefs) do
		local row =
			makeFrame(sidebar, "MiniNav" .. i, UDim2.fromOffset(12, 84 + (i - 1) * 25), UDim2.new(1, -24, 0, 22))
		addCorner(row, 6)
		local icon = makeIcon(row, "MiniNavIcon" .. i, def.icon, UDim2.fromOffset(7, 5), UDim2.fromOffset(12, 12))
		local bar = makeBar(
			row,
			"MiniNavBar" .. i,
			UDim2.fromOffset(25, 8),
			UDim2.fromOffset(54, 5),
			def.active and "active" or "muted",
			3
		)
		navRows[i] = { row = row, icon = icon, bar = bar, active = def.active }
	end
	el.navRows = navRows

	local divider = makeFrame(sidebar, "MiniDivider", UDim2.new(0, 12, 1, -38), UDim2.new(1, -24, 0, 1))
	el.divider = divider

	local avatar = makeFrame(sidebar, "MiniAvatar", UDim2.new(0, 12, 1, -28), UDim2.fromOffset(20, 20))
	addCorner(avatar, 6)
	el.avatar = avatar

	local avatarIcon = makeIcon(
		avatar,
		"MiniAvatarIcon",
		IconProvider.Get("user"),
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(11, 11)
	)
	avatarIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	el.avatarIcon = avatarIcon

	makeBar(sidebar, "MiniUserName", UDim2.new(0, 38, 1, -29), UDim2.fromOffset(46, 6), "text", 3)
	makeBar(sidebar, "MiniUserHandle", UDim2.new(0, 38, 1, -19), UDim2.fromOffset(34, 5), "muted", 3)
	makeBar(sidebar, "MiniUserNum1", UDim2.new(1, -24, 1, -29), UDim2.fromOffset(12, 5), "muted", 3)
	makeBar(sidebar, "MiniUserNum2", UDim2.new(1, -21, 1, -19), UDim2.fromOffset(9, 5), "muted", 3)

	local content = makeFrame(mock, "MiniContent", UDim2.fromOffset(SIDEBAR_W, 0), UDim2.new(1, -SIDEBAR_W, 1, 0))
	content.Active = true
	addCorner(content, CORNER_INNER)
	el.content = content

	local miniWallpaper = Instance.new("ImageLabel")
	miniWallpaper.Name = UUID.Static("MiniWallpaper")
	miniWallpaper.BorderSizePixel = 0
	miniWallpaper.BackgroundTransparency = 1
	miniWallpaper.Size = UDim2.fromScale(1, 1)
	miniWallpaper.ScaleType = Enum.ScaleType.Crop
	miniWallpaper.Parent = content
	addCorner(miniWallpaper, CORNER_INNER)
	el.miniWallpaper = miniWallpaper

	local melt = Instance.new("UIGradient")
	melt.Rotation = 90
	melt.Transparency = ramp({
		{ 0, 0 },
		{ 0.18, 0 },
		{ 0.4, 0.45 },
		{ 0.6, 0.85 },
		{ 0.78, 1 },
		{ 1, 1 },
	})
	melt.Parent = miniWallpaper

	makeBar(content, "MiniPageTitle", UDim2.fromOffset(16, 14), UDim2.fromOffset(46, 8), "title", 4)
	makeBar(content, "MiniPageUnderline", UDim2.fromOffset(16, 28), UDim2.fromOffset(22, 2), "accent", 1)

	local controls = {}
	local controlIcons = { IconProvider.Get("settings"), IconProvider.Get("minus"), IconProvider.Get("square") }
	for i, image in ipairs(controlIcons) do
		local btn =
			makeFrame(content, "MiniControl" .. i, UDim2.fromOffset(312 + (i - 1) * 16, 15), UDim2.fromOffset(12, 12))
		addCorner(btn, 4)
		local icon = makeIcon(btn, "MiniControlIcon" .. i, image, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(8, 8))
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		controls[i] = { frame = btn, icon = icon }
	end
	el.controls = controls

	local closeBtn = Instance.new("ImageButton")
	closeBtn.Name = UUID.Static("PreviewClose")
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundColor3 = WHITE
	closeBtn.BackgroundTransparency = CLOSE_BG_REST
	closeBtn.AutoButtonColor = false
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -12, 0, 10)
	closeBtn.Size = UDim2.fromOffset(22, 22)
	closeBtn.Parent = content
	addCorner(closeBtn, 11)
	el.closeBtn = closeBtn

	local closeIcon =
		makeIcon(closeBtn, "PreviewCloseIcon", CLOSE_ICON, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(14, 14))
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.ImageTransparency = CLOSE_ICON_REST
	el.closeIcon = closeIcon

	closeBtn.MouseEnter:Connect(function()
		Tween.Play(closeBtn, ICON_IN, { BackgroundTransparency = CLOSE_BG_HOVER })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = CLOSE_ICON_HOVER })
	end)
	closeBtn.MouseLeave:Connect(function()
		Tween.Play(closeBtn, ICON_OUT, { BackgroundTransparency = CLOSE_BG_REST })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = CLOSE_ICON_REST })
	end)

	local function makeSection(name, position, size)
		local rim, fill = makeRimSurface(content, name, position, size, CORNER_SECTION)
		return rim, fill
	end

	local function makeInnerCard(host, name, position, size)
		local rim, fill = makeRimSurface(host, name, position, size, CORNER_CARD)
		return rim, fill
	end

	local welcomeRim, welcome = makeSection("MiniWelcome", UDim2.fromOffset(16, 44), UDim2.fromOffset(200, 122))
	el.welcome = welcome
	el.welcomeStroke = welcomeRim
	makeBar(welcome, "MiniWelcomeTitle", UDim2.fromOffset(10, 8), UDim2.fromOffset(44, 5), "muted", 3)
	makeBar(welcome, "MiniWelcomeHeading", UDim2.fromOffset(10, 22), UDim2.fromOffset(120, 7), "title", 3)
	makeBar(welcome, "MiniWelcomeBody", UDim2.fromOffset(10, 36), UDim2.fromOffset(150, 5), "sub", 3)
	makeBar(welcome, "MiniWelcomeBody2", UDim2.fromOffset(10, 44), UDim2.fromOffset(108, 5), "sub", 3)

	local welcomeCardRim, welcomeCard =
		makeInnerCard(welcome, "MiniWelcomeCard", UDim2.fromOffset(10, 58), UDim2.new(1, -20, 0, 28))
	el.welcomeCard = welcomeCard
	el.welcomeCardStroke = welcomeCardRim
	makeBar(welcomeCard, "MiniWelcomeCardBar", UDim2.fromOffset(8, 11), UDim2.fromOffset(92, 5), "text", 3)

	makeBar(welcome, "MiniWelcomePlain", UDim2.fromOffset(10, 94), UDim2.fromOffset(100, 5), "muted", 3)

	local actionsRim, actions = makeSection("MiniActions", UDim2.fromOffset(228, 44), UDim2.fromOffset(156, 122))
	el.actions = actions
	el.actionsStroke = actionsRim
	makeBar(actions, "MiniActionsTitle", UDim2.fromOffset(10, 8), UDim2.fromOffset(40, 5), "muted", 3)

	local actionRows = {}
	for i = 1, 3 do
		local rowRim, row =
			makeInnerCard(actions, "MiniAction" .. i, UDim2.fromOffset(10, 22 + (i - 1) * 32), UDim2.new(1, -20, 0, 26))
		makeBar(row, "MiniActionBar" .. i, UDim2.fromOffset(8, 10), UDim2.fromOffset(70, 5), "text", 3)
		local icon = makeIcon(
			row,
			"MiniActionIcon" .. i,
			IconProvider.Get("mouse-pointer"),
			UDim2.new(1, -18, 0.5, 0),
			UDim2.fromOffset(10, 10)
		)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		actionRows[i] = { row = row, stroke = rowRim, icon = icon }
	end
	el.actionRows = actionRows

	local paletteRim, palette = makeSection("MiniPalette", UDim2.fromOffset(16, 178), UDim2.fromOffset(200, 122))
	el.palette = palette
	el.paletteStroke = paletteRim
	makeBar(palette, "MiniPaletteTitle", UDim2.fromOffset(10, 8), UDim2.fromOffset(38, 5), "muted", 3)

	local swatches = {}
	for i = 1, 4 do
		local swatchRim, swatch = makeRimSurface(
			palette,
			"MiniSwatch" .. i,
			UDim2.fromOffset(10 + (i - 1) * 32, 24),
			UDim2.fromOffset(26, 26),
			CORNER_CARD
		)
		swatches[i] = { frame = swatch, stroke = swatchRim }
	end
	el.swatches = swatches

	local paletteBar = makeFrame(palette, "MiniPaletteBar", UDim2.fromOffset(10, 58), UDim2.new(1, -20, 0, 10))
	addCorner(paletteBar, 5)
	local paletteGradient = Instance.new("UIGradient")
	paletteGradient.Rotation = 0
	paletteGradient.Parent = paletteBar
	el.paletteBar = paletteBar
	el.paletteGradient = paletteGradient

	makeBar(palette, "MiniPaletteCaption", UDim2.fromOffset(10, 78), UDim2.fromOffset(120, 5), "muted", 3)

	local secureRim, secure = makeSection("MiniSecure", UDim2.fromOffset(228, 178), UDim2.fromOffset(156, 122))
	el.secure = secure
	el.secureStroke = secureRim
	makeBar(secure, "MiniSecureTitle", UDim2.fromOffset(10, 8), UDim2.fromOffset(70, 5), "muted", 3)
	makeBar(secure, "MiniSecureBody", UDim2.fromOffset(10, 22), UDim2.fromOffset(110, 5), "sub", 3)

	local secureFieldRim, secureField =
		makeInnerCard(secure, "MiniSecureField", UDim2.fromOffset(10, 38), UDim2.new(1, -20, 0, 26))
	el.secureField = secureField
	el.secureFieldStroke = secureFieldRim
	makeBar(secureField, "MiniSecureLabel", UDim2.fromOffset(8, 10), UDim2.fromOffset(60, 5), "text", 3)

	local secureDot = makeFrame(secureField, "MiniSecureDot", UDim2.new(1, -15, 0.5, -3), UDim2.fromOffset(6, 6))
	addCorner(secureDot, 3)
	el.secureDot = secureDot

	makeBar(secure, "MiniSecureHint", UDim2.fromOffset(10, 74), UDim2.fromOffset(60, 5), "muted", 3)

	closeBtn.MouseButton1Click:Connect(function()
		self:Dismiss()
	end)

	local unsubscribeTheme = ThemeManager.OnThemeApplied(function(newTheme)
		self:ApplyTheme(newTheme)
	end, shell)
	self._unsubscribeTheme = unsubscribeTheme

	return self
end

function ThemePreviewPopUp:UpdateTheme(t)
	self._theme = t or {}
	local el = self._elements
	if not el then
		return
	end

	t = t or {}
	local live = self._activeTheme or {}
	local accent = t.AccentColor or t.PrimaryColor or FALLBACK_ACCENT
	local primary = t.PrimaryColor or accent
	local secondary = t.SecondaryColor or primary
	local tertiary = t.TertiaryColor or Color3.fromRGB(150, 150, 150)
	local windowBg = t.WindowColor or FALLBACK_WINDOW
	local sidebarBg = t.SidebarColor or windowBg
	local contentBg = t.ContentBackgroundColor or windowBg
	local compBg = t.ComponentBackgroundColor or Color3.fromRGB(32, 32, 38)
	local inputBg = t.InputBackgroundColor or Color3.fromRGB(40, 40, 46)
	local text = t.TitleTextColor or t.PrimaryTextColor or Color3.fromRGB(240, 240, 245)
	local subText = t.SecondaryTextColor or Color3.fromRGB(160, 160, 170)
	local popupText = t.PopupTextColor or text

	local sectionBg = t.SectionBackgroundColor or compBg
	local sectionTrans = clamp(t.SectionBackgroundTransparency or 0.9, 0, 0.9)
	local sectionStrokeColor = t.SectionStrokeColor or WHITE
	local sectionStrokeTrans = clamp(t.SectionStrokeTransparency or 0.92, 0, 0.92)
	local cardStrokeTrans = clamp(sectionStrokeTrans + 0.02, 0, 0.95)
	local compTrans = clamp(t.ComponentBackgroundTransparency or 0.7, 0, 0.88)
	local inputTrans = clamp(t.InputBackgroundTransparency or 0.4, 0, 0.6)
	local activeTabBg = t.ActiveTabButtonColor or WHITE
	local activeTabTrans = clamp(t.ActiveTabButtonTransparency or 0.85, 0, 0.85)
	local activeTabText = t.ActiveTabTextColor or text
	local inactiveTabText = t.InactiveTabTextColor or subText
	local searchBg = t.SearchBarBackgroundColor or inputBg
	local searchTrans = clamp(t.SearchBarBackgroundTransparency or 0.5, 0, 0.6)
	local shadowColor = t.PopupShadowColor
		or t.NotificationShadowColor
		or live.PopupShadowColor
		or live.NotificationShadowColor
		or FALLBACK_SHADOW

	-- The shell IS the miniature window surface, so its fill follows the draft
	-- WindowColor / WindowTransparency; the outer frame paints the 1 px rim.
	el.shell.BackgroundColor3 = sectionStrokeColor
	el.shell.BackgroundTransparency = sectionStrokeTrans
	el.shellFill.BackgroundColor3 = windowBg
	el.shellFill.BackgroundTransparency = clamp(t.WindowTransparency or 0, 0, 0.9)
	stampGlassGradient(el.shellGradient, windowBg)
	el.shellShadow.Color = shadowColor
	el.aura.BackgroundColor3 = accent

	el.sidebar.BackgroundColor3 = sidebarBg
	el.sidebar.BackgroundTransparency = clamp(t.SidebarTransparency or 0, 0, 0.9)

	el.content.BackgroundColor3 = contentBg
	el.content.BackgroundTransparency = clamp(t.ContentBackgroundTransparency or 0, 0, 0.9)

	local wp = t.Wallpaper or t.Name
	local wpAsset = WallpaperManager.GetAsset(wp)
	if type(wpAsset) == "string" and wpAsset ~= "" then
		el.miniWallpaper.Image = wpAsset
	end
	el.miniWallpaper.ImageTransparency = clamp(t.WallpaperTransparency or 0.82, 0, 1)

	local chipColors = {
		primary = primary,
		secondary = secondary,
		accent = accent,
		contrast = t.ContrastColor or accent,
	}
	for _, chip in ipairs(el.chips) do
		chip.frame.BackgroundColor3 = chipColors[chip.key] or accent
	end

	el.searchBox.BackgroundColor3 = searchBg
	el.searchBox.BackgroundTransparency = searchTrans
	el.searchIcon.ImageColor3 = subText

	for _, nav in ipairs(el.navRows) do
		if nav.active then
			nav.row.BackgroundColor3 = activeTabBg
			nav.row.BackgroundTransparency = activeTabTrans
			nav.icon.ImageColor3 = activeTabText
			nav.icon.ImageTransparency = 0
		else
			nav.row.BackgroundColor3 = compBg
			nav.row.BackgroundTransparency = 1
			nav.icon.ImageColor3 = inactiveTabText
			nav.icon.ImageTransparency = 0.2
		end
	end

	el.divider.BackgroundColor3 = sectionStrokeColor
	el.divider.BackgroundTransparency = clamp(t.SectionDividerTransparency or 0.85, 0, 0.95)
	el.avatar.BackgroundColor3 = compBg
	el.avatar.BackgroundTransparency = compTrans
	el.avatarIcon.ImageColor3 = subText

	for _, control in ipairs(el.controls) do
		control.frame.BackgroundColor3 = compBg
		control.frame.BackgroundTransparency = clamp(compTrans + 0.05, 0, 0.95)
		control.icon.ImageColor3 = subText
	end

	el.closeBtn.BackgroundColor3 = WHITE
	el.closeIcon.ImageColor3 = popupText
	Tween.CancelProperty(el.closeBtn, "BackgroundTransparency")
	Tween.CancelProperty(el.closeIcon, "ImageTransparency")
	el.closeBtn.BackgroundTransparency = CLOSE_BG_REST
	el.closeIcon.ImageTransparency = CLOSE_ICON_REST

	local sections = {
		{ el.welcome, el.welcomeStroke },
		{ el.actions, el.actionsStroke },
		{ el.palette, el.paletteStroke },
		{ el.secure, el.secureStroke },
	}
	for _, section in ipairs(sections) do
		section[1].BackgroundColor3 = sectionBg
		section[1].BackgroundTransparency = sectionTrans
		section[2].BackgroundColor3 = sectionStrokeColor
		section[2].BackgroundTransparency = sectionStrokeTrans
	end

	el.welcomeCard.BackgroundColor3 = compBg
	el.welcomeCard.BackgroundTransparency = compTrans
	el.welcomeCardStroke.BackgroundColor3 = sectionStrokeColor
	el.welcomeCardStroke.BackgroundTransparency = cardStrokeTrans

	for _, row in ipairs(el.actionRows) do
		row.row.BackgroundColor3 = compBg
		row.row.BackgroundTransparency = compTrans
		row.stroke.BackgroundColor3 = sectionStrokeColor
		row.stroke.BackgroundTransparency = cardStrokeTrans
		row.icon.ImageColor3 = subText
	end

	local swatchColors = { primary, secondary, tertiary, accent }
	for i, swatch in ipairs(el.swatches) do
		swatch.frame.BackgroundColor3 = swatchColors[i] or accent
		swatch.stroke.BackgroundColor3 = sectionStrokeColor
		swatch.stroke.BackgroundTransparency = cardStrokeTrans
	end
	el.paletteGradient.Color = ColorSequence.new(primary, accent)

	el.secureField.BackgroundColor3 = inputBg
	el.secureField.BackgroundTransparency = inputTrans
	el.secureFieldStroke.BackgroundColor3 = sectionStrokeColor
	el.secureFieldStroke.BackgroundTransparency = cardStrokeTrans
	el.secureDot.BackgroundColor3 = accent

	local toneMap = {
		title = { color = text, transparency = 0 },
		text = { color = text, transparency = 0.1 },
		sub = { color = subText, transparency = 0.2 },
		muted = { color = subText, transparency = 0.45 },
		active = { color = activeTabText, transparency = 0 },
		accent = { color = accent, transparency = 0 },
	}
	for _, bar in ipairs(el.bars) do
		local tone = toneMap[bar.tone] or toneMap.text
		bar.frame.BackgroundColor3 = tone.color
		bar.frame.BackgroundTransparency = tone.transparency
	end
end

function ThemePreviewPopUp:ApplyTheme(themeInput)
	self._activeTheme = ThemeManager.GetTheme(themeInput)
	self:UpdateTheme(self._theme)
end

-- Hit-test the popup rect instead of a full-screen backdrop so the window stays interactive.
function ThemePreviewPopUp:_connectOutsideClick()
	if self._outsideConn then
		return
	end
	self._outsideConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		local inputType = input.UserInputType
		if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
			return
		end
		if not self._open or not self._shell or not self._shell.Visible then
			return
		end
		local p = input.Position
		local pos = self._shell.AbsolutePosition
		local size = self._shell.AbsoluteSize
		local inside = p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
		if not inside then
			local playerGui = self._shell:FindFirstAncestorOfClass("PlayerGui")
			if playerGui then
				for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(p.X, p.Y)) do
					if obj == self._shell or obj:IsDescendantOf(self._shell) then
						inside = true
						break
					end
				end
			end
		end
		if not inside then
			self:Close()
		end
	end)
end

function ThemePreviewPopUp:_disconnectOutsideClick()
	if self._outsideConn then
		self._outsideConn:Disconnect()
		self._outsideConn = nil
	end
end

function ThemePreviewPopUp:Open(themeData)
	if self._open then
		if themeData then
			self:UpdateTheme(themeData)
		end
		return
	end
	self._open = true
	if self._window and self._window._claimPopup then
		self._window:_claimPopup(self)
	end
	self:UpdateTheme(themeData)

	if self._hideTimer then
		task.cancel(self._hideTimer)
		self._hideTimer = nil
	end

	local shell = self._shell
	local shadow = self._elements and self._elements.shellShadow
	if not shell then
		return
	end
	Tween.CancelAllUnder(shell)
	shell.Visible = true
	shell.GroupTransparency = 1
	if shadow then
		shadow.Transparency = 1
	end
	PopupSurface.ChromeIn(shell)
	self:_connectOutsideClick()

	Tween.Play(shell, "Fast", { GroupTransparency = 0 })
	if shadow then
		Tween.Play(shadow, "Fast", { Transparency = SHADOW_REST })
	end
end

function ThemePreviewPopUp:Close()
	if not self._open then
		return
	end
	self._open = false
	if self._window and self._window._activePopUp == self then
		self._window._activePopUp = nil
	end
	self:_disconnectOutsideClick()

	local shell = self._shell
	local shadow = self._elements and self._elements.shellShadow
	if shell then
		PopupSurface.ChromeOut(shell)
		Tween.Play(shell, "Fast", { GroupTransparency = 1 })
	end
	if shadow then
		Tween.Play(shadow, "Fast", { Transparency = 1 })
	end

	if self._hideTimer then
		task.cancel(self._hideTimer)
		self._hideTimer = nil
	end
	self._hideTimer = task.delay(0.35, function()
		if not self._open and self._shell then
			self._shell.Visible = false
		end
		self._hideTimer = nil
	end)
end

function ThemePreviewPopUp:Dismiss()
	self:Close()
end

function ThemePreviewPopUp:IsOpen()
	return self._open
end

function ThemePreviewPopUp:Destroy()
	self._open = false
	if self._window and self._window._activePopUp == self then
		self._window._activePopUp = nil
	end
	self:_disconnectOutsideClick()
	if type(self._unsubscribeTheme) == "function" then
		self._unsubscribeTheme()
		self._unsubscribeTheme = nil
	end
	if self._hideTimer then
		task.cancel(self._hideTimer)
		self._hideTimer = nil
	end
	if self._scaleConn then
		self._scaleConn:Disconnect()
		self._scaleConn = nil
	end
	if self._shell then
		Tween.CancelAllUnder(self._shell)
		self._shell:Destroy()
		self._shell = nil
	end
	self._elements = nil
end

return ThemePreviewPopUp
