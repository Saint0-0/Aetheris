--[[
	Aetheris/Core/Settings/Themes.luau

	Builds the Themes page: header row over a grid of preview cards.
	Cards re-prime and reveal in a cascade each time the page shows.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeDefinitions = require("../../Themes/ThemeDefinitions")
local ThemeManager = require("../../Themes/ThemeManager")
local CustomThemeManager = require("../../Themes/CustomThemeManager")
local WallpaperManager = require("../../Utils/WallpaperManager")
local PageAwareness = require("../../Utils/PageAwareness")
local LayoutBatch = require("../../Utils/LayoutBatch")
local ScrollBar = require("../../Utils/ScrollBar")
local Tween = require("../../Utils/Tween")
local Interaction = require("../../Utils/Interaction")
local Constants = require("../../Constants")
local UUID = require("../../Utils/UUID")
local IconProvider = require("../../Utils/IconProvider")

local Themes = {}

local THEME_ORDER = {
	"AyuLight",
	"AyuDark",
	"MonokaiLight",
	"MonokaiDark",
	"OneLight",
	"OneDark",
	"CatppuccinLatte",
	"CatppuccinMocha",
	"TokyoNightLight",
	"TokyoNightDark",
	"GitHubLight",
	"GitHubDark",
	"Basalt",
	"Pewter",
	"Tungsten",
	"Flint",
	"Obsidian",
	"Marl",
	"Graphite",
	"Sable",
	"Abyss",
	"Riptide",
	"Lazuli",
	"Dahlia",
	"Carmine",
	"Saffron",
	"Malachite",
	"Lagoon",
	"Umbra",
	"Solstice",
	"Belladonna",
	"Vapor",
	"Bordeaux",
	"Cognac",
	"Sienna",
	"Rosewood",
	"Cinder",
	"Mist",
	"Haze",
	"Lucent",
	"Plinth",
	"Loden",
	"Cobalt",
	"Mirage",
	"Juniper",
	"Harbor",
	"Lichen",
	"Zinc",
	"Iron",
	"Nickel",
	"Ink",
	"Alabaster",
	"Wheat",
	"Glacier",
	"Blossom",
	"Apricot",
	"Mica",
	"Celadon",
}

local THEME_DESCRIPTIONS = {
	AyuLight = "Pale paper, amber ink",
	AyuDark = "Navy ink, amber glow",
	MonokaiLight = "Cream, coral and plum",
	MonokaiDark = "Charcoal, pink and gold",
	OneLight = "Clean paper, atom blue",
	OneDark = "Slate grey, atom blue",
	CatppuccinLatte = "Soft pastel latte",
	CatppuccinMocha = "Soft pastel mocha",
	TokyoNightLight = "Pale neon day",
	TokyoNightDark = "Neon Tokyo midnight",
	GitHubLight = "Clean GitHub white",
	GitHubDark = "GitHub charcoal",
	Basalt = "Volcanic grey",
	Pewter = "Neutral pewter",
	Tungsten = "Steel blue bite",
	Flint = "Slate and teal",
	Obsidian = "Black violet",
	Marl = "Smoked mauve",
	Graphite = "Graphite ice blue",
	Sable = "Black champagne",
	Abyss = "Deep ocean blue",
	Riptide = "Bright tidal cyan",
	Lazuli = "Vivid ultramarine",
	Dahlia = "Deep magenta",
	Carmine = "Rich scarlet",
	Saffron = "Golden spice",
	Malachite = "Polished green",
	Lagoon = "Tropical teal",
	Umbra = "Violet noir",
	Solstice = "Coral over petrol",
	Belladonna = "Acid aubergine",
	Vapor = "Electric azure",
	Bordeaux = "Wine-dark red",
	Cognac = "Warm amber brown",
	Sienna = "Burnt clay",
	Rosewood = "Dusty rose brown",
	Cinder = "Smoked amber",
	Mist = "Clear content",
	Haze = "Clear sidebar",
	Lucent = "Clear everywhere",
	Plinth = "Solid surfaces",
	Loden = "Ember on midnight",
	Cobalt = "Midnight indigo blue",
	Mirage = "Neon plum",
	Juniper = "Deep jade pine",
	Harbor = "Foggy harbour blue",
	Lichen = "Honey over midnight",
	Zinc = "Brushed cool grey",
	Iron = "Forged warm grey",
	Nickel = "Soft silver grey",
	Ink = "Blue-black ink",
	Alabaster = "Warm stone light",
	Wheat = "Soft golden light",
	Glacier = "Pale ice blue",
	Blossom = "Cherry pink light",
	Apricot = "Peach sunrise",
	Mica = "Fluent x Material",
	Celadon = "Pale sage ceramic",
}

local CARD_W, CARD_H, CARD_RADIUS = 145, 84, 10
local SETTLE = TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local function ramp(points)
	local keypoints = {}
	for _, point in ipairs(points) do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

local function isDark(color)
	return (color.R * 0.299 + color.G * 0.587 + color.B * 0.114) < 0.5
end

local function contrastOn(color)
	if isDark(color) then
		return Color3.new(1, 1, 1)
	end
	return Color3.fromRGB(16, 16, 17)
end

local function makeCard(parent, name, theme, active, order, onActivate)
	local white = Color3.new(1, 1, 1)
	local REST_POS = UDim2.fromScale(0.5, 0.5)
	local HOVER_POS = UDim2.new(0.5, 0, 0.5, -4)
	local PRESS_POS = UDim2.new(0.5, 0, 0.5, -1)
	local accent = theme.AccentColor or theme.PrimaryColor or Color3.fromRGB(120, 156, 210)
	local textColor = theme.TitleTextColor or theme.PrimaryTextColor or white
	local base = theme.WindowColor or Color3.fromRGB(16, 16, 17)

	local card = Instance.new("TextButton")
	card.Name = UUID.Generate("ThemeCard")
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.BackgroundColor3 = white
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromOffset(CARD_W, CARD_H)
	card.LayoutOrder = order
	card.Text = ""
	card.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CARD_RADIUS)
	corner.Parent = card

	-- Cards move a wrapper instead of scaling: fractional UIScale blurs their text.
	local visual = Instance.new("Frame")
	visual.Name = UUID.Static("CardVisual")
	visual.BorderSizePixel = 0
	visual.BackgroundTransparency = 1
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	visual.Position = REST_POS
	visual.Size = UDim2.fromScale(1, 1)
	visual.Parent = card

	local fill = Instance.new("Frame")
	fill.Name = UUID.Static("CardFill")
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = base
	fill.BackgroundTransparency = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.Parent = visual

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, CARD_RADIUS)
	fillCorner.Parent = fill

	local wash = Instance.new("UIGradient")
	wash.Rotation = 90
	wash.Color = ColorSequence.new(white, isDark(base) and Color3.new(0.72, 0.72, 0.72) or Color3.new(0.9, 0.9, 0.9))
	wash.Parent = fill

	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, 18)
	shadow.Color = accent
	shadow.Transparency = 1
	shadow.Enabled = false
	shadow.Parent = fill

	local image = Instance.new("ImageLabel")
	image.Name = UUID.Static("CardWallpaper")
	image.BorderSizePixel = 0
	image.BackgroundColor3 = white
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Crop
	image.Parent = visual

	local wallpaperVisible = false
	local function resolveWallpaper()
		if wallpaperVisible then
			image.Image = WallpaperManager.GetCardImage(theme, name)
		end
	end

	local function setWallpaperVisible(visible)
		if wallpaperVisible == visible then
			return
		end
		wallpaperVisible = visible
		if not card.Parent then
			return
		end
		if visible then
			resolveWallpaper()
		else
			image.Image = ""
		end
	end

	local imageCorner = Instance.new("UICorner")
	imageCorner.CornerRadius = UDim.new(0, CARD_RADIUS)
	imageCorner.Parent = image

	local melt = Instance.new("UIGradient")
	melt.Rotation = 90
	melt.Transparency = ramp({ { 0, 0 }, { 0.3, 0 }, { 0.5, 0.4 }, { 0.7, 0.85 }, { 0.85, 1 }, { 1, 1 } })
	melt.Parent = image

	local scrim = Instance.new("Frame")
	scrim.Name = UUID.Static("CardScrim")
	scrim.BorderSizePixel = 0
	scrim.BackgroundColor3 = base
	scrim.BackgroundTransparency = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Parent = visual

	local scrimCorner = Instance.new("UICorner")
	scrimCorner.CornerRadius = UDim.new(0, CARD_RADIUS)
	scrimCorner.Parent = scrim

	local scrimFade = Instance.new("UIGradient")
	scrimFade.Rotation = 90
	scrimFade.Transparency = ramp({ { 0, 1 }, { 0.32, 1 }, { 0.62, 0.45 }, { 1, 0 } })
	scrimFade.Parent = scrim

	local title = Instance.new("TextLabel")
	title.Name = UUID.Static("ThemeTitle")
	title.BorderSizePixel = 0
	title.BackgroundTransparency = 1
	title.FontFace = Constants.Font(Enum.FontWeight.Bold)
	title.TextSize = 14
	title.TextColor3 = textColor
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.AnchorPoint = Vector2.new(0, 0.5)
	title.Size = UDim2.new(1, -28, 0, 18)
	title.Position = UDim2.fromOffset(14, 44)
	title.Text = name
	title.Parent = visual

	local desc = Instance.new("TextLabel")
	desc.Name = UUID.Static("ThemeDescription")
	desc.BorderSizePixel = 0
	desc.BackgroundTransparency = 1
	desc.FontFace = Constants.Font(Enum.FontWeight.Medium)
	desc.TextSize = 11
	desc.TextColor3 = textColor
	desc.TextXAlignment = Enum.TextXAlignment.Left
	desc.TextTruncate = Enum.TextTruncate.AtEnd
	desc.AnchorPoint = Vector2.new(0, 0.5)
	desc.Size = UDim2.new(1, -28, 0, 14)
	desc.Position = UDim2.fromOffset(14, 62)
	desc.Text = THEME_DESCRIPTIONS[name] or theme.Description or "A cool theme"
	desc.Parent = visual

	local dotsHolder = Instance.new("Frame")
	dotsHolder.Name = UUID.Static("PaletteDots")
	dotsHolder.BorderSizePixel = 0
	dotsHolder.BackgroundColor3 = white
	dotsHolder.BackgroundTransparency = 1
	dotsHolder.AnchorPoint = Vector2.new(1, 0)
	dotsHolder.Position = UDim2.new(1, -14, 0, 14)
	dotsHolder.Size = UDim2.fromOffset(57, 9)
	dotsHolder.Parent = visual

	local dotsLayout = Instance.new("UIListLayout")
	dotsLayout.FillDirection = Enum.FillDirection.Horizontal
	dotsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dotsLayout.Padding = UDim.new(0, 3)
	dotsLayout.Parent = dotsHolder

	local dots = {}
	local palette = {
		theme.PrimaryColor or white,
		theme.SecondaryColor or white,
		theme.TertiaryColor or white,
		accent,
		theme.ContrastColor or accent,
	}
	for i, color in ipairs(palette) do
		local dot = Instance.new("Frame")
		dot.Name = UUID.Generate("ThemeDot")
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = color
		dot.Size = UDim2.fromOffset(9, 9)
		dot.LayoutOrder = i
		dot.Parent = dotsHolder

		local dotCorner = Instance.new("UICorner")
		dotCorner.CornerRadius = UDim.new(0, 4)
		dotCorner.Parent = dot

		table.insert(dots, dot)
	end

	local lift = Instance.new("Frame")
	lift.Name = UUID.Static("CardLift")
	lift.BorderSizePixel = 0
	lift.BackgroundColor3 = white
	lift.BackgroundTransparency = 1
	lift.Size = UDim2.fromScale(1, 1)
	lift.Parent = visual

	local liftCorner = Instance.new("UICorner")
	liftCorner.CornerRadius = UDim.new(0, CARD_RADIUS)
	liftCorner.Parent = lift

	local badge = Instance.new("Frame")
	badge.Name = UUID.Static("CardActiveBadge")
	badge.BorderSizePixel = 0
	badge.BackgroundColor3 = accent
	badge.BackgroundTransparency = 1
	badge.Size = UDim2.fromOffset(18, 18)
	badge.Position = UDim2.fromOffset(10, 10)
	badge.Parent = visual

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(1, 0)
	badgeCorner.Parent = badge

	local badgeIcon = Instance.new("ImageLabel")
	badgeIcon.Name = UUID.Static("CardActiveCheck")
	badgeIcon.BorderSizePixel = 0
	badgeIcon.BackgroundTransparency = 1
	badgeIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	badgeIcon.Position = UDim2.fromScale(0.5, 0.5)
	badgeIcon.Size = UDim2.fromOffset(11, 11)
	badgeIcon.Image = IconProvider.Get("check") or ""
	badgeIcon.ImageColor3 = contrastOn(accent)
	badgeIcon.ImageTransparency = 1
	badgeIcon.Parent = badge

	local hovered = false
	local primed = false

	local function applyShadow(target, instant, info)
		if instant then
			shadow.Transparency = target
			shadow.Enabled = target < 1
			return
		end
		if target < 1 then
			shadow.Enabled = true
			Tween.Play(shadow, info, { Transparency = target })
		elseif shadow.Transparency < 1 then
			shadow.Enabled = true
			Tween.Play(shadow, info, { Transparency = 1 })
			task.delay(0.25, function()
				if shadow.Parent and shadow.Transparency > 0.99 then
					local resting = active and 0.4 or (hovered and 0.3 or 1)
					if resting >= 1 then
						shadow.Enabled = false
					end
				end
			end)
		end
	end

	local function paint(instant, info)
		info = info or "Fast"
		local function apply(inst, prop, value)
			if instant then
				inst[prop] = value
			else
				Tween.Play(inst, info, { [prop] = value })
			end
		end

		local titleT = if active then 0.06 else 0.42
		local descT = if active then 0.22 else 0.48
		local imageT = if active then 0.08 else 0.32
		local dotT = if active then 0.05 else 0.4
		if hovered then
			titleT = math.max(0, titleT - 0.12)
			descT = math.max(0, descT - 0.12)
			imageT = math.max(0, imageT - 0.1)
			dotT = math.max(0, dotT - 0.12)
		end
		apply(title, "TextTransparency", titleT)
		apply(desc, "TextTransparency", descT)
		apply(image, "ImageTransparency", imageT)
		for _, dot in ipairs(dots) do
			apply(dot, "BackgroundTransparency", dotT)
		end
		apply(lift, "BackgroundTransparency", if hovered then 0.94 else 1)
		local badgeT = 1
		if active then
			badgeT = if hovered then 0.05 else 0
		end
		apply(badge, "BackgroundTransparency", badgeT)
		apply(badgeIcon, "ImageTransparency", badgeT)
		applyShadow(if active then 0.4 elseif hovered then 0.3 else 1, instant, info)
	end

	local function prime()
		primed = true
		Tween.CancelAllUnder(card)
		visual.Position = REST_POS
		card.Active = false
		fill.BackgroundTransparency = 1
		scrim.BackgroundTransparency = 1
		image.ImageTransparency = 1
		title.TextTransparency = 1
		desc.TextTransparency = 1
		for _, dot in ipairs(dots) do
			dot.BackgroundTransparency = 1
		end
		lift.BackgroundTransparency = 1
		shadow.Transparency = 1
		shadow.Enabled = false
		badge.BackgroundTransparency = 1
		badgeIcon.ImageTransparency = 1
	end

	local function reveal()
		if not card.Parent then
			return
		end
		primed = false
		card.Active = true
		visual.Position = hovered and HOVER_POS or REST_POS
		Tween.Play(fill, SETTLE, { BackgroundTransparency = 0 })
		Tween.Play(scrim, SETTLE, { BackgroundTransparency = 0 })
		paint(false, SETTLE)
	end

	local function settle()
		primed = false
		hovered = false
		Tween.CancelAllUnder(card)
		visual.Position = REST_POS
		card.Active = true
		fill.BackgroundTransparency = 0
		scrim.BackgroundTransparency = 0
		paint(true)
	end

	local function setActive(isActive)
		active = isActive
		if primed then
			return
		end
		paint(false)
	end

	local function refresh(newTheme)
		if not card.Parent then
			return
		end
		theme = newTheme
		accent = theme.AccentColor or theme.PrimaryColor or Color3.fromRGB(120, 156, 210)
		textColor = theme.TitleTextColor or theme.PrimaryTextColor or white
		base = theme.WindowColor or Color3.fromRGB(16, 16, 17)

		fill.BackgroundColor3 = base
		wash.Color =
			ColorSequence.new(white, isDark(base) and Color3.new(0.72, 0.72, 0.72) or Color3.new(0.9, 0.9, 0.9))
		scrim.BackgroundColor3 = base
		if wallpaperVisible then
			resolveWallpaper()
		else
			image.Image = ""
		end
		title.TextColor3 = textColor
		desc.TextColor3 = textColor
		desc.Text = THEME_DESCRIPTIONS[name] or theme.Description or "A cool theme"

		local newPalette = {
			theme.PrimaryColor or white,
			theme.SecondaryColor or white,
			theme.TertiaryColor or white,
			accent,
			theme.ContrastColor or accent,
		}
		for i, dot in ipairs(dots) do
			dot.BackgroundColor3 = newPalette[i] or accent
		end
		badge.BackgroundColor3 = accent
		badgeIcon.ImageColor3 = contrastOn(accent)
		shadow.Color = accent
		if not primed then
			paint(true)
		end
	end

	local function hover(on)
		hovered = on
		if primed then
			return
		end
		paint(false)
	end

	card.MouseButton1Click:Connect(function()
		onActivate(name)
	end)
	card.MouseEnter:Connect(function()
		hover(true)
		if not primed then
			Tween.Play(visual, "HoverIn", { Position = HOVER_POS })
		end
	end)
	card.MouseLeave:Connect(function()
		hover(false)
		if not primed then
			Tween.Play(visual, "HoverOut", { Position = REST_POS })
		end
	end)
	card.MouseButton1Down:Connect(function()
		if primed then
			return
		end
		Tween.Play(visual, "PressIn", { Position = PRESS_POS })
		Tween.Play(lift, "PressIn", { BackgroundTransparency = 0.9 })
	end)
	card.MouseButton1Up:Connect(function()
		if primed then
			return
		end
		Tween.Play(visual, "PressOut", { Position = hovered and HOVER_POS or REST_POS })
		paint(false)
	end)

	Interaction.Register(card, function()
		if primed or not card.Parent then
			return
		end
		hovered = false
		Tween.CancelProperty(visual, "Position")
		Tween.CancelProperty(lift, "BackgroundTransparency")
		Tween.CancelProperty(shadow, "Transparency")
		Tween.CancelProperty(title, "TextTransparency")
		Tween.CancelProperty(desc, "TextTransparency")
		Tween.CancelProperty(image, "ImageTransparency")
		Tween.CancelProperty(badge, "BackgroundTransparency")
		Tween.CancelProperty(badgeIcon, "ImageTransparency")
		for _, dot in ipairs(dots) do
			Tween.CancelProperty(dot, "BackgroundTransparency")
		end
		visual.Position = REST_POS
		paint(true)
	end)

	ThemeManager.OnThemeApplied(function()
		if primed then
			return
		end
		fill.BackgroundTransparency = 0
		scrim.BackgroundTransparency = 0
		paint(true)
	end, card)

	paint(true)

	return {
		card = card,
		setActive = setActive,
		prime = prime,
		reveal = reveal,
		settle = settle,
		refresh = refresh,
		setWallpaperVisible = setWallpaperVisible,
		destroy = function()
			wallpaperVisible = false
			image.Image = ""
			Tween.CancelAllUnder(card)
			if card.Parent then
				card:Destroy()
			end
		end,
	}
end

function Themes.Build(window, tab)
	local page = tab.Page
	local pageTheme = ThemeManager.GetTheme(tab._theme)

	CustomThemeManager.LoadAll()

	page.Size = UDim2.new(1, 0, 1, -Constants.SettingsBottomReserve)
	page.Position = UDim2.fromScale(0.5, 0)
	page.AnchorPoint = Vector2.new(0.5, 0)

	local pageTitle = Instance.new("TextLabel")
	pageTitle.Name = UUID.Static("ThemePageText")
	pageTitle.TextWrapped = true
	pageTitle.TextTruncate = Enum.TextTruncate.AtEnd
	pageTitle.BorderSizePixel = 0
	pageTitle.TextSize = 14
	pageTitle.TextXAlignment = Enum.TextXAlignment.Left
	pageTitle.TextTransparency = 0.3
	pageTitle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	pageTitle.BackgroundTransparency = 1
	pageTitle.FontFace = Constants.Font(Enum.FontWeight.Bold)
	pageTitle.TextColor3 = pageTheme.TitleTextColor or Color3.fromRGB(255, 255, 255)
	pageTitle.Size = UDim2.fromScale(0, 0.06849)
	pageTitle.AutomaticSize = Enum.AutomaticSize.X
	pageTitle.Text = "Native themes"
	pageTitle.Position = UDim2.fromScale(0, 0)
	pageTitle.Parent = page

	local headerRow = Instance.new("Frame")
	headerRow.Name = UUID.Static("ThemeHeaderActions")
	headerRow.BorderSizePixel = 0
	headerRow.BackgroundTransparency = 1
	headerRow.AnchorPoint = Vector2.new(1, 0.5)
	headerRow.Position = UDim2.fromScale(1, 0.034245)
	headerRow.Size = UDim2.fromOffset(0, 20)
	headerRow.AutomaticSize = Enum.AutomaticSize.X
	headerRow.Parent = page

	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLayout.Padding = UDim.new(0, 5)
	headerLayout.Parent = headerRow

	local createBtn = Instance.new("TextButton")
	createBtn.Name = UUID.Static("CreateThemeButton")
	createBtn.BorderSizePixel = 0
	createBtn.AutoButtonColor = false
	createBtn.Size = UDim2.fromOffset(108, 20)
	createBtn.BackgroundColor3 = pageTheme.AccentColor or Color3.fromRGB(120, 156, 210)
	createBtn.BackgroundTransparency = 0.82
	createBtn.Text = "+ Theme Creator"
	createBtn.FontFace = Constants.Font(Enum.FontWeight.Bold)
	createBtn.TextSize = 11
	createBtn.TextColor3 = pageTheme.AccentColor or Color3.fromRGB(120, 156, 210)
	createBtn.Parent = headerRow

	local createCorner = Instance.new("UICorner")
	createCorner.CornerRadius = UDim.new(0.5, 0)
	createCorner.Parent = createBtn

	createBtn.MouseButton1Click:Connect(function()
		window:NavigateTo("Theme Creator")
	end)

	local chip = Instance.new("Frame")
	chip.Name = UUID.Static("CurrentThemeChip")
	chip.BorderSizePixel = 0
	chip.Size = UDim2.fromOffset(0, 20)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	chip.BackgroundTransparency = 1
	chip.Parent = headerRow

	local chipCorner = Instance.new("UICorner")
	chipCorner.CornerRadius = UDim.new(0.5, 0)
	chipCorner.Parent = chip

	local chipStroke = Instance.new("UIStroke")
	chipStroke.Color = pageTheme.TitleTextColor or Color3.fromRGB(255, 255, 255)
	chipStroke.Transparency = 0.88
	chipStroke.Thickness = 1
	chipStroke.Parent = chip

	local chipPad = Instance.new("UIPadding")
	chipPad.PaddingLeft = UDim.new(0, 10)
	chipPad.PaddingRight = UDim.new(0, 12)
	chipPad.Parent = chip

	local chipLayout = Instance.new("UIListLayout")
	chipLayout.FillDirection = Enum.FillDirection.Horizontal
	chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	chipLayout.Padding = UDim.new(0, 6)
	chipLayout.Parent = chip

	local chipName = Instance.new("TextLabel")
	chipName.Name = UUID.Static("CurrentThemeName")
	chipName.BorderSizePixel = 0
	chipName.BackgroundTransparency = 1
	chipName.FontFace = Constants.Font(Enum.FontWeight.Bold)
	chipName.TextSize = 11
	chipName.TextColor3 = pageTheme.TitleTextColor or Color3.fromRGB(255, 255, 255)
	chipName.TextXAlignment = Enum.TextXAlignment.Left
	chipName.Size = UDim2.fromOffset(0, 14)
	chipName.AutomaticSize = Enum.AutomaticSize.X
	chipName.Text = "Basalt"
	chipName.Parent = chip

	local pageHolder = Instance.new("ScrollingFrame")
	pageHolder.Name = UUID.Static("PageHolder")
	pageHolder.BorderSizePixel = 0
	pageHolder.BackgroundColor3 = pageTheme.SectionBackgroundColor
	pageHolder.BackgroundTransparency = 1
	pageHolder.Size = UDim2.fromScale(1, 0.91)
	pageHolder.Position = UDim2.fromScale(0, 0.09)
	pageHolder.CanvasSize = UDim2.fromScale(0, 0)
	pageHolder.AutomaticCanvasSize = Enum.AutomaticSize.Y
	pageHolder.ScrollingDirection = Enum.ScrollingDirection.Y
	pageHolder.Parent = page
	ScrollBar.Attach(pageHolder, pageTheme)

	local holderPadding = Instance.new("UIPadding")
	holderPadding.PaddingTop = UDim.new(0, 10)
	holderPadding.PaddingBottom = UDim.new(0, 20)
	holderPadding.PaddingLeft = UDim.new(0, 10)
	holderPadding.PaddingRight = UDim.new(0, 10)
	holderPadding.Parent = pageHolder

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CARD_W, CARD_H)
	grid.CellPadding = UDim2.fromOffset(17, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.Parent = pageHolder

	local ordered = {}
	local seen = {}
	for _, name in ipairs(THEME_ORDER) do
		if ThemeDefinitions.IsTheme(ThemeDefinitions[name]) then
			table.insert(ordered, name)
			seen[name] = true
		end
	end
	local extras = {}
	for name, def in pairs(ThemeDefinitions) do
		if not seen[name] and name ~= "Base" and ThemeDefinitions.IsTheme(def) then
			table.insert(extras, name)
		end
	end
	table.sort(extras)
	for _, name in ipairs(extras) do
		table.insert(ordered, name)
	end

	tab._themeCards = {}
	tab._activeThemeName = window._themeName or ThemeManager.DefaultTheme

	local function setActive(newName)
		if tab._activeThemeName == newName then
			return
		end
		local oldName = tab._activeThemeName
		tab._activeThemeName = newName
		if oldName and tab._themeCards[oldName] then
			tab._themeCards[oldName].setActive(false)
		end
		if tab._themeCards[newName] then
			tab._themeCards[newName].setActive(true)
		end
		chipName.Text = newName
		window:SetTheme(newName)
	end

	local cardStates = {}
	for i, name in ipairs(ordered) do
		local theme = ThemeManager.GetTheme(name)
		local isActive = (name == tab._activeThemeName)
		local state = makeCard(pageHolder, name, theme, isActive, i, setActive)
		tab._themeCards[name] = state
		table.insert(cardStates, state)
	end

	chipName.Text = tab._activeThemeName

	local pageActive = false
	local function measureCardWallpapers()
		if
			not pageActive
			or not page.Parent
			or not pageHolder.Parent
			or not page.Visible
			or pageHolder.AbsoluteSize.Y <= 0
		then
			return nil
		end
		local top = pageHolder.AbsolutePosition.Y
		local bottom = top + pageHolder.AbsoluteSize.Y
		local plans = {}
		for _, state in ipairs(cardStates) do
			local card = state.card
			if card and card.Parent and card.AbsoluteSize.Y > 0 then
				local cardTop = card.AbsolutePosition.Y
				local cardBottom = cardTop + card.AbsoluteSize.Y
				plans[#plans + 1] = {
					state = state,
					visible = cardBottom >= top - CARD_H and cardTop <= bottom + CARD_H,
				}
			end
		end
		return plans
	end
	local function applyCardWallpapers(plans)
		if not plans then
			return
		end
		for _, plan in ipairs(plans) do
			plan.state.setWallpaperVisible(plan.visible)
		end
	end
	local function syncCardWallpapers()
		applyCardWallpapers(measureCardWallpapers())
	end
	-- Card bounds are layout-driven; batch the measures before toggling wallpapers.
	local function scheduleCardWallpapers()
		LayoutBatch.Enqueue(pageHolder, measureCardWallpapers, applyCardWallpapers)
	end
	pageHolder:GetPropertyChangedSignal("CanvasPosition"):Connect(scheduleCardWallpapers)
	pageHolder:GetPropertyChangedSignal("AbsoluteSize"):Connect(scheduleCardWallpapers)
	grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(scheduleCardWallpapers)

	local cascadeToken = 0
	PageAwareness.Register(page, {
		OnActive = function(instant)
			pageActive = true
			cascadeToken += 1
			local token = cascadeToken
			if instant then
				for _, state in ipairs(cardStates) do
					state.settle()
				end
				task.defer(syncCardWallpapers)
				return
			end
			for i, state in ipairs(cardStates) do
				state.prime()
				task.delay(math.min(i * 0.035, 0.3), function()
					if token == cascadeToken then
						state.reveal()
					end
				end)
			end
			task.defer(syncCardWallpapers)
			task.delay(0.05, function()
				if token == cascadeToken then
					syncCardWallpapers()
				end
			end)
			task.delay(0.25, function()
				if token == cascadeToken then
					syncCardWallpapers()
				end
			end)
		end,
		OnInactive = function(instant)
			pageActive = false
			cascadeToken += 1
			for _, state in ipairs(cardStates) do
				state.setWallpaperVisible(false)
			end
			if instant then
				for _, state in ipairs(cardStates) do
					state.prime()
				end
			end
		end,
	})

	local themesPageComponent = {}
	function themesPageComponent:ApplyTheme(newTheme)
		local t = ThemeManager.GetTheme(newTheme)
		pageTitle.TextColor3 = t.TitleTextColor or pageTitle.TextColor3
		chipStroke.Color = t.TitleTextColor or chipStroke.Color
		chipName.TextColor3 = t.TitleTextColor or chipName.TextColor3
		if createBtn then
			createBtn.BackgroundColor3 = t.AccentColor or Color3.fromRGB(120, 156, 210)
			createBtn.TextColor3 = t.AccentColor or Color3.fromRGB(120, 156, 210)
		end

		local name = window._themeName
		if type(name) == "string" and name ~= tab._activeThemeName then
			local oldName = tab._activeThemeName
			tab._activeThemeName = name
			if oldName and tab._themeCards[oldName] then
				tab._themeCards[oldName].setActive(false)
			end
			if tab._themeCards[name] then
				tab._themeCards[name].setActive(true)
			end
			chipName.Text = name
		end
	end
	ThemeManager.Register(page, themesPageComponent)

	local knownCustom = {}
	for customName in pairs(CustomThemeManager.GetAll()) do
		knownCustom[customName] = true
	end
	local nextCardOrder = #cardStates + 1
	local unsubscribeCustom = CustomThemeManager.OnThemesChanged(function(customs)
		for name, themeDef in pairs(customs) do
			knownCustom[name] = true
			local state = tab._themeCards[name]
			if state then
				state.refresh(themeDef)
			else
				local isActive = (name == tab._activeThemeName)
				local newState = makeCard(pageHolder, name, themeDef, isActive, nextCardOrder, setActive)
				nextCardOrder += 1
				tab._themeCards[name] = newState
				table.insert(cardStates, newState)
				newState.reveal()
			end
		end

		for name in pairs(knownCustom) do
			if not customs[name] then
				knownCustom[name] = nil
				local state = tab._themeCards[name]
				if state then
					tab._themeCards[name] = nil
					for i = #cardStates, 1, -1 do
						if cardStates[i] == state then
							table.remove(cardStates, i)
							break
						end
					end
					if tab._activeThemeName == name then
						window:SetTheme(ThemeManager.DefaultTheme)
					end
					state.destroy()
				end
			end
		end
		syncCardWallpapers()
	end)
	window:OnDestroy(function()
		if type(unsubscribeCustom) == "function" then
			unsubscribeCustom()
		end
	end)

	return page
end

return Themes
