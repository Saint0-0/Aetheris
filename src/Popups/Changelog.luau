--[[
	Aetheris/Popups/Changelog.luau

	Startup changelog popup: a Novoline glass card over a scrolling column of
	entry cards. Entries take an optional Icon and Tint.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeManager = require("../Themes/ThemeManager")
local Tween = require("../Utils/Tween")
local Sound = require("../Utils/Sound")
local ScrollBar = require("../Utils/ScrollBar")
local LayoutBatch = require("../Utils/LayoutBatch")
local Constants = require("../Constants")
local IconProvider = require("../Utils/IconProvider")
local UUID = require("../Utils/UUID")
local PopupSurface = require("../Utils/PopupSurface")
local UserInputService = game:GetService("UserInputService")

local Changelog = {}
Changelog.__index = Changelog

local SETTLE = TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local LIFT = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local ICON_IN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local ICON_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local CASCADE_STEP = 0.035
local CASCADE_CAP = 0.3
local CASCADE_LEAD = 0.12

local CORNER_SHELL = 20
local CORNER_CARD = 10
local AURORA_TINT = 0.14
local SIDE_PAD = 16
local HEADER_TILE = 30
local HEADER_TILE_TOP = 10
local HEADER_TITLE_X = SIDE_PAD + HEADER_TILE + 10
local TITLE_TOP = 8
local TITLE_TOP_ALONE = 16
local TITLE_HEIGHT = 18
local CHIP_TOP = 26
local CHIP_HEIGHT = 16
local SCROLL_TOP = 62
local CONTENT_MIN_H = 210
local CONTENT_MAX_H = 460
local CONTENT_FALLBACK_H = 460
local HEIGHT_RATIO = 0.82
local CARD_GAP = 8
local SCROLL_PAD_BOTTOM = 4
local CLOSE_SIZE = 30
local CLOSE_GAP = 8
local HEADER_INSET = SIDE_PAD + CLOSE_SIZE + CLOSE_GAP
local SHADOW_BLUR = 40
local SHADOW_OFFSET_Y = 12
local SHADOW_REST = 0.28
local CARD_GAP_INNER = 5
local CARD_PAD = 13
local CARD_PAD_X = 14
local CARD_TILE = 30
local CARD_TITLE_X = 40
local CARD_BG_REST = 0.72
local CARD_BG_HOVER = 0.56
local DESC_HOVER = 0.22
local TILE_BOTTOM = 0.82
local CLOSE_BG_REST = 0.55
local CLOSE_BG_HOVER = 0.4
local CLOSE_ICON_REST = 0.3
local CLOSE_ICON_HOVER = 0

local FALLBACK_POPUP = Color3.fromRGB(15, 15, 16)
local FALLBACK_NEUTRAL = Color3.fromRGB(46, 46, 46)
local FALLBACK_TEXT = Color3.fromRGB(255, 255, 255)
local FALLBACK_SECONDARY = Color3.fromRGB(200, 200, 200)
local FALLBACK_ACCENT = Color3.fromRGB(96, 165, 250)

local CLOSE_ICON = IconProvider.Get("x", "circle-x") or "rbxassetid://76821953846248"
local DEFAULT_ICON = IconProvider.Get("sparkles") or CLOSE_ICON
local HEADER_ICON = IconProvider.Get("settings", "settings-2", "cog") or DEFAULT_ICON

-- Cards cycle these tints by index; entry.Tint selects one by name.
local TINTS = {
	{ Name = "blue", Color = Color3.fromRGB(64, 186, 255) },
	{ Name = "purple", Color = Color3.fromRGB(168, 120, 255) },
	{ Name = "teal", Color = Color3.fromRGB(56, 224, 186) },
	{ Name = "orange", Color = Color3.fromRGB(255, 150, 50) },
	{ Name = "red", Color = Color3.fromRGB(255, 96, 96) },
	{ Name = "yellow", Color = Color3.fromRGB(245, 197, 66) },
}
local TINT_BY_NAME = {}
for _, tint in ipairs(TINTS) do
	TINT_BY_NAME[tint.Name] = tint.Color
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function resolveTint(name, index)
	if type(name) == "string" then
		local found = TINT_BY_NAME[string.lower(name)]
		if found then
			return found
		end
	end
	return TINTS[((index - 1) % #TINTS) + 1].Color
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

local function themeNeutral(theme)
	return (theme and theme.PopupNeutralColor) or FALLBACK_NEUTRAL
end

local function themeAccent(theme)
	return (theme and (theme.AccentColor or theme.PrimaryColor)) or FALLBACK_ACCENT
end

local function themeSecondary(theme)
	return (theme and theme.SecondaryTextColor) or FALLBACK_SECONDARY
end

local function titleTransparency(theme)
	return math.clamp(((theme and theme.PopupTextTransparency) or 0.2) * 0.5, 0.02, 0.25)
end

local function descriptionTransparency(theme)
	return (theme and theme.SecondaryTextTransparency) or 0.35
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

-- A 35 deg corner wash tinted by the card's icon colour.
local function stampCardGradient(gradient, theme, tint)
	local base = themeNeutral(theme)
	local bottom = if isDark(base) then 0.72 else 0.9
	local corner = Color3.new(1, 1, 1)
	if tint then
		corner = corner:Lerp(tint, AURORA_TINT)
	end
	gradient.Rotation = 35
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, corner),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(bottom, bottom, bottom)),
	})
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

local function addSheen(parent)
	local sheen = Instance.new("UIGradient")
	sheen.Rotation = 90
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(TILE_BOTTOM, TILE_BOTTOM, TILE_BOTTOM)),
	})
	sheen.Parent = parent
	return sheen
end

function Changelog.new(parent, Settings)
	Settings = Settings or {}
	local theme = ThemeManager.GetTheme(Settings.Theme)
	local self = setmetatable({}, Changelog)

	self.IsOpen = false
	self.Version = Settings.Version or ""
	self.Title = Settings.Title or "Changelog"
	self.OnClose = Settings.OnClose
	self.Entries = Settings.Entries or {}
	self._theme = theme
	self._shellGradients = {}
	self._cardGradients = {}
	self._tiles = {}
	self._cards = {}
	self._revealToken = 0
	self._cardBase = themeNeutral(theme)

	local popup = Instance.new("CanvasGroup")
	popup.Name = UUID.Generate("ChangelogPopup")
	popup.BorderSizePixel = 0
	popup.GroupTransparency = 1
	popup.BackgroundColor3 = themeBase(theme)
	-- R29.5: the card stays opaque at rest.
	popup.BackgroundTransparency = 0
	PopupSurface.FitShell(popup)
	popup.BorderColor3 = Color3.fromRGB(0, 0, 0)
	popup.Visible = false
	popup.Active = true
	popup.ZIndex = 12
	popup.Parent = parent

	local shellGradient = Instance.new("UIGradient")
	stampGlassGradient(shellGradient, theme)
	shellGradient.Parent = popup
	self._shellGradients[1] = shellGradient

	local shadow = Instance.new("UIShadow")
	shadow.Color = (theme and (theme.PopupShadowColor or theme.NotificationShadowColor)) or Color3.new(0, 0, 0)
	shadow.BlurRadius = UDim.new(0, SHADOW_BLUR)
	shadow.Offset = UDim2.fromOffset(0, SHADOW_OFFSET_Y)
	shadow.Transparency = 1
	shadow.Parent = popup

	addCorner(popup, UDim.new(0, CORNER_SHELL))

	local aura = Instance.new("Frame")
	aura.Name = UUID.Static("Aura")
	aura.BorderSizePixel = 0
	aura.BackgroundColor3 = themeAccent(theme)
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

	local contentHeight = if parent and parent.AbsoluteSize.Y > 0
		then math.clamp(math.floor(parent.AbsoluteSize.Y * HEIGHT_RATIO), CONTENT_MIN_H, CONTENT_MAX_H)
		else CONTENT_FALLBACK_H

	local content = Instance.new("Frame")
	content.Name = UUID.Static("Content")
	content.BorderSizePixel = 0
	content.BackgroundTransparency = 1
	content.Size = UDim2.new(1, 0, 0, contentHeight)
	content.Position = UDim2.fromOffset(0, 0)
	content.ZIndex = 13
	content.Parent = popup

	local headTile = Instance.new("Frame")
	headTile.Name = UUID.Static("HeaderTile")
	headTile.BorderSizePixel = 0
	headTile.Size = UDim2.fromOffset(HEADER_TILE, HEADER_TILE)
	headTile.Position = UDim2.fromOffset(SIDE_PAD, HEADER_TILE_TOP)
	headTile.BackgroundColor3 = tileFill(themeAccent(theme), themeBase(theme))
	headTile.Parent = content
	addCorner(headTile, UDim.new(1, 0))
	addSheen(headTile)
	local headGlyph = Instance.new("ImageLabel")
	headGlyph.Name = UUID.Static("HeaderGlyph")
	headGlyph.BorderSizePixel = 0
	headGlyph.BackgroundTransparency = 1
	headGlyph.AnchorPoint = Vector2.new(0.5, 0.5)
	headGlyph.Position = UDim2.fromScale(0.5, 0.5)
	headGlyph.Size = UDim2.fromOffset(14, 14)
	headGlyph.Image = HEADER_ICON
	headGlyph.ImageColor3 = accentText(themeAccent(theme), isDark(themeBase(theme)))
	headGlyph.Parent = headTile
	self._tiles[#self._tiles + 1] = { tile = headTile, glyph = headGlyph }

	local hasVersion = self.Version ~= ""

	local header = Instance.new("TextLabel")
	header.Name = UUID.Static("Header")
	header.BorderSizePixel = 0
	header.BackgroundTransparency = 1
	header.TextSize = 14
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextYAlignment = Enum.TextYAlignment.Center
	header.TextTruncate = Enum.TextTruncate.AtEnd
	header.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
	header.TextColor3 = themeText(theme)
	header.TextTransparency = titleTransparency(theme)
	header.Position = UDim2.fromOffset(HEADER_TITLE_X, if hasVersion then TITLE_TOP else TITLE_TOP_ALONE)
	header.Size = UDim2.new(1, -(HEADER_TITLE_X + HEADER_INSET), 0, TITLE_HEIGHT)
	header.Parent = content
	header.Text = self.Title

	local chip
	if hasVersion then
		chip = Instance.new("TextLabel")
		chip.Name = UUID.Static("VersionChip")
		chip.BorderSizePixel = 0
		chip.BackgroundColor3 = tileFill(themeAccent(theme), themeBase(theme))
		chip.BackgroundTransparency = 0
		chip.Size = UDim2.fromOffset(0, CHIP_HEIGHT)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.TextSize = 10
		chip.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
		chip.TextXAlignment = Enum.TextXAlignment.Left
		chip.TextYAlignment = Enum.TextYAlignment.Center
		chip.Position = UDim2.fromOffset(HEADER_TITLE_X, CHIP_TOP)
		chip.Text = self.Version
		chip.TextColor3 = accentText(themeAccent(theme), isDark(themeBase(theme)))
		chip.Parent = content
		addCorner(chip, UDim.new(1, 0))
		local chipPad = Instance.new("UIPadding")
		chipPad.PaddingLeft = UDim.new(0, 8)
		chipPad.PaddingRight = UDim.new(0, 8)
		chipPad.Parent = chip
	end

	local closeBtn = Instance.new("ImageButton")
	closeBtn.Name = UUID.Static("Close")
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundColor3 = themeNeutral(theme)
	closeBtn.BackgroundTransparency = CLOSE_BG_REST
	closeBtn.AutoButtonColor = false
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -SIDE_PAD, 0, HEADER_TILE_TOP)
	closeBtn.Size = UDim2.fromOffset(CLOSE_SIZE, CLOSE_SIZE)
	closeBtn.Parent = content
	addCorner(closeBtn, UDim.new(1, 0))

	local closeIcon = Instance.new("ImageLabel")
	closeIcon.Name = UUID.Static("CloseIcon")
	closeIcon.BorderSizePixel = 0
	closeIcon.BackgroundTransparency = 1
	closeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIcon.Position = UDim2.fromScale(0.5, 0.5)
	closeIcon.Size = UDim2.fromOffset(14, 14)
	closeIcon.Image = CLOSE_ICON
	closeIcon.ImageTransparency = CLOSE_ICON_REST
	closeIcon.ImageColor3 = themeText(theme)
	closeIcon.Parent = closeBtn

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = UUID.Static("Scroll")
	scroll.BorderSizePixel = 0
	scroll.BackgroundTransparency = 1
	scroll.Size = UDim2.new(1, -SIDE_PAD * 2, 0, contentHeight - SCROLL_TOP - SIDE_PAD)
	scroll.Position = UDim2.fromOffset(SIDE_PAD, SCROLL_TOP)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = content
	ScrollBar.Attach(scroll, theme)

	-- The shell height follows the parent's laid-out height; batch the measure
	-- before writing sizes so the parent resize cannot force a nested layout.
	local function measureContent()
		if not self.Popup then
			return nil
		end
		local area = parent and parent.AbsoluteSize.Y or 0
		local nextHeight = if area > 0
			then math.clamp(math.floor(area * HEIGHT_RATIO), CONTENT_MIN_H, CONTENT_MAX_H)
			else CONTENT_FALLBACK_H
		if nextHeight == contentHeight then
			return nil
		end
		return nextHeight
	end
	local function applyContent(nextHeight)
		if not self.Popup or nextHeight == contentHeight then
			return
		end
		contentHeight = nextHeight
		content.Size = UDim2.new(1, 0, 0, contentHeight)
		scroll.Size = UDim2.new(1, -SIDE_PAD * 2, 0, contentHeight - SCROLL_TOP - SIDE_PAD)
	end
	local function fitContent()
		if self.Popup then
			LayoutBatch.Enqueue(content, measureContent, applyContent)
		end
	end
	self._heightConn = parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitContent)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, CARD_GAP)
	layout.Parent = scroll
	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingBottom = UDim.new(0, SCROLL_PAD_BOTTOM)
	scrollPad.Parent = scroll

	for i, entry in ipairs(self.Entries) do
		if type(entry) == "table" then
			local title = type(entry.Title) == "string" and entry.Title or ""
			local description = type(entry.Description) == "string" and entry.Description or ""
			local tint = resolveTint(entry.Tint, i)
			local iconId = IconProvider.Get(entry.Icon) or DEFAULT_ICON

			local card = Instance.new("Frame")
			card.Name = UUID.Generate("ChangeCard")
			card.BorderSizePixel = 0
			card.BackgroundTransparency = 1
			card.AutomaticSize = Enum.AutomaticSize.Y
			card.Size = UDim2.fromScale(1, 0)
			card.LayoutOrder = i
			card.ZIndex = 13
			card.Parent = scroll

			local visual = Instance.new("CanvasGroup")
			visual.Name = UUID.Static("CardBody")
			visual.BorderSizePixel = 0
			visual.BackgroundColor3 = themeNeutral(theme)
			visual.BackgroundTransparency = CARD_BG_REST
			visual.AutomaticSize = Enum.AutomaticSize.Y
			visual.Size = UDim2.fromScale(1, 0)
			visual.ZIndex = 2
			visual.GroupTransparency = 1
			visual.Parent = card
			addCorner(visual, UDim.new(0, CORNER_CARD))
			local cardGradient = Instance.new("UIGradient")
			stampCardGradient(cardGradient, theme, tint)
			cardGradient.Parent = visual
			self._cardGradients[#self._cardGradients + 1] = { Gradient = cardGradient, Tint = tint }
			local cardPad = Instance.new("UIPadding")
			cardPad.PaddingTop = UDim.new(0, CARD_PAD)
			cardPad.PaddingBottom = UDim.new(0, CARD_PAD)
			cardPad.PaddingLeft = UDim.new(0, CARD_PAD_X)
			cardPad.PaddingRight = UDim.new(0, CARD_PAD_X)
			cardPad.Parent = visual
			local cardLayout = Instance.new("UIListLayout")
			cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
			cardLayout.Padding = UDim.new(0, CARD_GAP_INNER)
			cardLayout.Parent = visual

			local row = Instance.new("Frame")
			row.Name = UUID.Static("CardHead")
			row.BorderSizePixel = 0
			row.BackgroundTransparency = 1
			row.Size = UDim2.new(1, 0, 0, CARD_TILE)
			row.LayoutOrder = 1
			row.Parent = visual
			local tile = Instance.new("Frame")
			tile.Name = UUID.Static("TintTile")
			tile.BorderSizePixel = 0
			tile.Size = UDim2.fromOffset(CARD_TILE, CARD_TILE)
			tile.BackgroundColor3 = tileFill(tint, themeBase(theme))
			tile.Parent = row
			addCorner(tile, UDim.new(1, 0))
			addSheen(tile)
			local glyph = Instance.new("ImageLabel")
			glyph.Name = UUID.Static("TintGlyph")
			glyph.BorderSizePixel = 0
			glyph.BackgroundTransparency = 1
			glyph.AnchorPoint = Vector2.new(0.5, 0.5)
			glyph.Position = UDim2.fromScale(0.5, 0.5)
			glyph.Size = UDim2.fromOffset(14, 14)
			glyph.Image = iconId
			glyph.ImageColor3 = accentText(tint, isDark(themeBase(theme)))
			glyph.Parent = tile
			self._tiles[#self._tiles + 1] = { tile = tile, glyph = glyph, tint = tint }

			local titleLabel = Instance.new("TextLabel")
			titleLabel.Name = UUID.Static("CardTitle")
			titleLabel.BorderSizePixel = 0
			titleLabel.BackgroundTransparency = 1
			titleLabel.Position = UDim2.fromOffset(CARD_TITLE_X, 0)
			titleLabel.Size = UDim2.new(1, -CARD_TITLE_X, 0, CARD_TILE)
			titleLabel.TextSize = 13
			titleLabel.FontFace = Constants.Font(Enum.FontWeight.SemiBold)
			titleLabel.TextColor3 = themeText(theme)
			titleLabel.TextTransparency = titleTransparency(theme)
			titleLabel.TextXAlignment = Enum.TextXAlignment.Left
			titleLabel.TextYAlignment = Enum.TextYAlignment.Center
			titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
			titleLabel.Text = title
			titleLabel.Parent = row

			local descLabel = Instance.new("TextLabel")
			descLabel.Name = UUID.Static("CardDescription")
			descLabel.BorderSizePixel = 0
			descLabel.BackgroundTransparency = 1
			descLabel.AutomaticSize = Enum.AutomaticSize.Y
			descLabel.Size = UDim2.fromScale(1, 0)
			descLabel.TextSize = 12
			descLabel.FontFace = Constants.Font(Enum.FontWeight.Regular)
			descLabel.TextColor3 = themeSecondary(theme)
			descLabel.TextTransparency = descriptionTransparency(theme)
			descLabel.TextXAlignment = Enum.TextXAlignment.Left
			descLabel.TextYAlignment = Enum.TextYAlignment.Top
			descLabel.TextWrapped = true
			descLabel.RichText = true
			descLabel.LayoutOrder = 2
			descLabel.Text = description
			descLabel.Parent = visual

			visual.MouseEnter:Connect(function()
				Tween.Play(visual, LIFT, { BackgroundTransparency = CARD_BG_HOVER })
				Tween.Play(cardGradient, LIFT, { Offset = Vector2.new(0.08, 0.08) })
				Tween.Play(titleLabel, LIFT, { TextTransparency = 0 })
				Tween.Play(descLabel, LIFT, { TextTransparency = DESC_HOVER })
			end)
			visual.MouseLeave:Connect(function()
				local active = self._theme
				Tween.Play(visual, LIFT, { BackgroundTransparency = CARD_BG_REST })
				Tween.Play(cardGradient, LIFT, { Offset = Vector2.zero })
				Tween.Play(titleLabel, LIFT, { TextTransparency = titleTransparency(active) })
				Tween.Play(descLabel, LIFT, { TextTransparency = descriptionTransparency(active) })
			end)

			self._cards[#self._cards + 1] = {
				Group = visual,
				Title = titleLabel,
				Desc = descLabel,
				Gradient = cardGradient,
			}
		end
	end

	closeBtn.MouseButton1Click:Connect(function()
		self:Close()
	end)
	closeBtn.MouseEnter:Connect(function()
		Tween.Play(closeBtn, ICON_IN, { BackgroundTransparency = CLOSE_BG_HOVER })
		Tween.Play(closeIcon, ICON_IN, { ImageTransparency = CLOSE_ICON_HOVER })
	end)
	closeBtn.MouseLeave:Connect(function()
		Tween.Play(closeBtn, ICON_OUT, { BackgroundTransparency = CLOSE_BG_REST })
		Tween.Play(closeIcon, ICON_OUT, { ImageTransparency = CLOSE_ICON_REST })
	end)

	self.Popup = popup
	self.Shadow = shadow
	self.Header = header
	self.Scroll = scroll
	self.CloseBtn = closeBtn

	local function applyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme) or self._theme
		if not t then
			return
		end
		self._theme = t
		local base = themeBase(t)
		local text = themeText(t)
		local accent = themeAccent(t)
		local neutral = themeNeutral(t)
		local secondary = themeSecondary(t)
		self._cardBase = neutral
		popup.BackgroundColor3 = base
		popup.BackgroundTransparency = 0
		for _, gradient in ipairs(self._shellGradients) do
			stampGlassGradient(gradient, t)
		end
		for _, entry in ipairs(self._cardGradients) do
			stampCardGradient(entry.Gradient, t, entry.Tint)
		end
		shadow.Color = (t and (t.PopupShadowColor or t.NotificationShadowColor)) or shadow.Color
		aura.BackgroundColor3 = accent
		header.TextColor3 = text
		header.TextTransparency = titleTransparency(t)
		if chip then
			chip.BackgroundColor3 = tileFill(accent, base)
			chip.TextColor3 = accentText(accent, isDark(base))
		end
		Tween.CancelProperty(closeBtn, "BackgroundTransparency")
		Tween.CancelProperty(closeIcon, "ImageTransparency")
		closeBtn.BackgroundColor3 = neutral
		closeBtn.BackgroundTransparency = CLOSE_BG_REST
		closeIcon.ImageColor3 = text
		closeIcon.ImageTransparency = CLOSE_ICON_REST
		for _, record in ipairs(self._tiles) do
			local tint = record.tint or accent
			record.tile.BackgroundColor3 = tileFill(tint, base)
			record.glyph.ImageColor3 = accentText(tint, isDark(base))
		end
		for _, record in ipairs(self._cards) do
			local group = record.Group
			local titleLabel = record.Title
			local descLabel = record.Desc
			local cardGradient = record.Gradient
			if group and group.Parent then
				Tween.CancelProperty(group, "BackgroundTransparency")
				group.BackgroundColor3 = neutral
				group.BackgroundTransparency = CARD_BG_REST
			end
			if cardGradient and cardGradient.Parent then
				Tween.CancelProperty(cardGradient, "Offset")
				cardGradient.Offset = Vector2.zero
			end
			if titleLabel and titleLabel.Parent then
				Tween.CancelProperty(titleLabel, "TextTransparency")
				titleLabel.TextColor3 = text
				titleLabel.TextTransparency = titleTransparency(t)
			end
			if descLabel and descLabel.Parent then
				Tween.CancelProperty(descLabel, "TextTransparency")
				descLabel.TextColor3 = secondary
				descLabel.TextTransparency = descriptionTransparency(t)
			end
		end
	end
	self._applyTheme = applyTheme
	self.ApplyTheme = function(_me, newTheme)
		if not self.Popup then
			return
		end
		applyTheme(newTheme)
	end
	ThemeManager.OnThemeApplied(applyTheme, popup)
	applyTheme(theme)

	return self
end

-- A token drops callbacks from a superseded open.
function Changelog:_cascade()
	local token = self._revealToken + 1
	self._revealToken = token
	for i, entry in ipairs(self._cards) do
		local group = entry.Group
		if group.Parent then
			Tween.CancelProperty(group, "GroupTransparency")
			group.GroupTransparency = 1
		end
		local delay = CASCADE_LEAD + math.min((i - 1) * CASCADE_STEP, CASCADE_CAP)
		task.delay(delay, function()
			if self._revealToken ~= token or not self.IsOpen or not group.Parent then
				return
			end
			Tween.Play(group, SETTLE, { GroupTransparency = 0 })
		end)
	end
end

function Changelog:_connectOutsideClick()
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
		if not self.IsOpen or not self.Popup or not self.Popup.Visible then
			return
		end
		local p = input.Position
		local pos = self.Popup.AbsolutePosition
		local size = self.Popup.AbsoluteSize
		local inside = p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
		if not inside then
			local playerGui = self.Popup:FindFirstAncestorOfClass("PlayerGui")
			if playerGui then
				for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(p.X, p.Y)) do
					if obj == self.Popup or obj:IsDescendantOf(self.Popup) then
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

function Changelog:_disconnectOutsideClick()
	if self._outsideConn then
		self._outsideConn:Disconnect()
		self._outsideConn = nil
	end
end

function Changelog:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	Sound.Play("Notification")
	if self._hideTimer then
		task.cancel(self._hideTimer)
		self._hideTimer = nil
	end
	local popup = self.Popup
	Tween.CancelAllUnder(popup)
	if self._applyTheme then
		self._applyTheme(self._theme)
	end
	self.Scroll.CanvasPosition = Vector2.zero
	popup.Visible = true
	popup.GroupTransparency = 1
	self.Shadow.Transparency = 1
	self:_cascade()
	self:_connectOutsideClick()
	PopupSurface.ChromeIn(popup)
	Tween.Play(popup, "Fast", { GroupTransparency = 0 })
	Tween.Play(self.Shadow, "Fast", { Transparency = SHADOW_REST })
end

-- Close reason is "replaced" when another popup takes over, otherwise a user close.
function Changelog:Close(reason)
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self:_disconnectOutsideClick()
	if self.OnClose then
		self.OnClose(reason or "user")
	end
	PopupSurface.ChromeOut(self.Popup)
	Tween.Play(self.Popup, "Fast", { GroupTransparency = 1 })
	Tween.Play(self.Shadow, "Fast", { Transparency = 1 })
	if self._hideTimer then
		task.cancel(self._hideTimer)
	end
	self._hideTimer = task.delay(0.35, function()
		self._hideTimer = nil
		if not self.IsOpen and self.Popup and self.Popup.Parent then
			self.Popup.Visible = false
		end
	end)
end

function Changelog:Dismiss()
	self:Close("replaced")
end

function Changelog:Destroy()
	self:_disconnectOutsideClick()
	if self._heightConn then
		self._heightConn:Disconnect()
		self._heightConn = nil
	end
	self._revealToken += 1
	if self._hideTimer then
		task.cancel(self._hideTimer)
		self._hideTimer = nil
	end
	if self.Popup then
		Tween.CancelAllUnder(self.Popup)
		self.Popup:Destroy()
		self.Popup = nil
	end
end

return Changelog
