--[[
	Aetheris/Themes/ThemeDefinitions.luau

	Defines the merge base plus every named theme, then layers on wallpapers,
	window-control colors, per-theme transparency and derived surfaces. Any key a
	given theme omits falls back to Base.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local ThemeDefinitions = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function luminance(color)
	return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end

local function toColor(value)
	return rgb(value[1], value[2], value[3])
end

local DEFAULT_VIBRANCE = 0.16
local function applyVibrance(color, amount)
	local hue, saturation, value = Color3.toHSV(color)
	local lift = amount * (1 - saturation)
	return Color3.fromHSV(hue, math.clamp(saturation + lift, 0, 1), value)
end

local function deriveContrastColor(color)
	local hue, saturation, value = Color3.toHSV(color)
	return Color3.fromHSV((hue + 0.42) % 1, math.clamp(saturation, 0.35, 0.9) * 0.9, math.clamp(value, 0.55, 0.95))
end
local function isTheme(value)
	return type(value) == "table" and value.WindowColor ~= nil
end

ThemeDefinitions.Base = {
	WindowColor = Color3.fromRGB(15, 15, 16),
	WindowTransparency = 0.1,
	WindowControlColor = Color3.fromRGB(255, 255, 255),
	ContentBackgroundColor = Color3.fromRGB(15, 15, 16),
	ContentBackgroundTransparency = 1,
	MainframeShadowColor = Color3.fromRGB(0, 0, 0),

	SidebarColor = Color3.fromRGB(20, 20, 20),
	SidebarTransparency = 1,

	ComponentBackgroundColor = Color3.fromRGB(255, 255, 255),
	ComponentBackgroundTransparency = 0.985,
	InputBackgroundColor = Color3.fromRGB(26, 26, 28),
	InputBackgroundTransparency = 1,
	ComponentShadowColor = Color3.fromRGB(0, 0, 0),
	StrokeColor = Color3.fromRGB(255, 255, 255),
	StrokeTransparency = 0.95,
	PrimaryColor = Color3.fromRGB(13, 44, 177),
	SecondaryColor = Color3.fromRGB(13, 44, 177),
	TertiaryColor = Color3.fromRGB(150, 150, 150),
	Undercolor = Color3.fromRGB(30, 30, 30),
	AccentColor = Color3.fromRGB(14, 45, 178),

	PrimaryTextColor = Color3.fromRGB(255, 255, 255),
	PrimaryTextTransparency = 0.1,
	SecondaryTextColor = Color3.fromRGB(200, 200, 200),
	SecondaryTextTransparency = 0.4,
	TitleTextColor = Color3.fromRGB(255, 255, 255),
	InactiveTabTextColor = Color3.fromRGB(200, 200, 200),
	InactiveTabIconColor = Color3.fromRGB(200, 200, 200),
	ActiveTabTextColor = Color3.fromRGB(255, 255, 255),
	ActiveTabIconColor = Color3.fromRGB(255, 255, 255),
	ActiveTabTextTransparency = 0.2,
	InactiveTabTextTransparency = 0.5,
	ActiveTabIconTransparency = 0.2,
	InactiveTabIconTransparency = 0.5,
	ActiveTabButtonColor = Color3.fromRGB(255, 255, 255),
	ActiveTabButtonTransparency = 0.99,
	InactiveTabButtonColor = Color3.fromRGB(255, 255, 255),
	InactiveTabButtonTransparency = 1,

	SectionBackgroundColor = Color3.fromRGB(255, 255, 255),
	SectionBackgroundTransparency = 0.98,
	SectionStrokeColor = Color3.fromRGB(255, 255, 255),
	SectionStrokeTransparency = 0.985,
	SectionDividerColor = Color3.fromRGB(255, 255, 255),
	SectionDividerTransparency = 0.9,
	SearchBarBackgroundColor = Color3.fromRGB(26, 30, 255),
	SearchBarBackgroundTransparency = 1,

	PopupBackgroundColor = Color3.fromRGB(15, 15, 16),
	PopupBackgroundTransparency = 0.07,
	PopupNeutralColor = Color3.fromRGB(46, 46, 46),
	PopupShadowColor = Color3.fromRGB(0, 0, 0),
	PopupTextColor = Color3.fromRGB(255, 255, 255),
	PopupTextTransparency = 0.2,

	NotificationBackgroundColor = Color3.fromRGB(30, 41, 59),
	NotificationBackgroundTransparency = 0.1,
	NotificationShadowColor = Color3.fromRGB(0, 0, 0),
	NotificationStrokeColor = Color3.fromRGB(148, 163, 184),
	NotificationStrokeTransparency = 0.86,
	NotificationHeaderColor = Color3.fromRGB(255, 255, 255),
	NotificationHeaderTransparency = 0.2,
	NotificationTextColor = Color3.fromRGB(226, 232, 240),
	NotificationTextTransparency = 0.4,
	NotificationDividerColor = Color3.fromRGB(148, 163, 184),
	NotificationDividerTransparency = 0.7,
	NotificationDismissColor = Color3.fromRGB(203, 213, 225),
	NotificationActionButtonColor = Color3.fromRGB(51, 65, 85),
	NotificationActionButtonTextColor = Color3.fromRGB(241, 245, 249),
	NotificationAlertAccent = Color3.fromRGB(249, 115, 22),
	NotificationErrorAccent = Color3.fromRGB(226, 42, 42),
	NotificationVariableAccent = Color3.fromRGB(74, 200, 120),
	NotificationAlertAurora = Color3.fromRGB(249, 115, 22),
	NotificationErrorAurora = Color3.fromRGB(226, 42, 42),

	WallpaperEnabled = true,
}

local function makeTheme(spec)
	local window = toColor(spec.window)
	local vibrance = spec.vibrance or DEFAULT_VIBRANCE
	local accent = applyVibrance(toColor(spec.accent), vibrance)
	local primary = spec.primary and applyVibrance(toColor(spec.primary), vibrance) or accent
	local secondary = spec.secondary and applyVibrance(toColor(spec.secondary), vibrance) or primary
	local text = toColor(spec.text)
	local dark = luminance(window) < 0.4
	local muted = spec.muted and toColor(spec.muted) or text:Lerp(window, 0.3)
	local sidebar = spec.sidebar and toColor(spec.sidebar) or window
	local content = spec.content and toColor(spec.content) or window
	local input = spec.input and toColor(spec.input) or sidebar
	local popup = spec.popup and toColor(spec.popup) or sidebar
	local neutral = spec.neutral and toColor(spec.neutral) or input
	local under = spec.under and toColor(spec.under) or input
	local search = spec.search and toColor(spec.search) or input
	local control = spec.control and toColor(spec.control) or (dark and text or window)
	local tertiary = spec.tertiary and toColor(spec.tertiary) or muted
	local activeTab = spec.activeTab and toColor(spec.activeTab) or accent:Lerp(text, dark and 0.55 or 0.3)

	return {
		WindowColor = window,
		WindowTransparency = spec.windowTransparency or (dark and 0.15 or 0.12),
		WindowControlColor = control,
		ContentBackgroundColor = content,
		ContentBackgroundTransparency = spec.contentTransparency or (dark and 0.08 or 0.04),
		MainframeShadowColor = rgb(0, 0, 0),

		SidebarColor = sidebar,
		SidebarTransparency = spec.sidebarTransparency or (dark and 0.7 or 0.55),

		InputBackgroundColor = input,
		InputBackgroundTransparency = spec.inputTransparency or (dark and 0.14 or 0.08),
		ComponentShadowColor = rgb(0, 0, 0),
		StrokeColor = spec.stroke and toColor(spec.stroke) or text,
		-- Hairlines are a hint of an edge, not a border; 0.965 keeps a lifted surface legible.
		StrokeTransparency = spec.strokeTransparency or (dark and 0.965 or 0.9),
		PrimaryColor = primary,
		SecondaryColor = secondary,
		TertiaryColor = tertiary,
		Undercolor = under,
		AccentColor = accent,

		PrimaryTextColor = text,
		PrimaryTextTransparency = 0.1,
		SecondaryTextColor = muted,
		SecondaryTextTransparency = 0.4,
		TitleTextColor = text,
		InactiveTabTextColor = muted,
		InactiveTabIconColor = muted,
		ActiveTabTextColor = text,
		ActiveTabIconColor = text,
		ActiveTabTextTransparency = 0.2,
		InactiveTabTextTransparency = 0.5,
		ActiveTabIconTransparency = 0.2,
		InactiveTabIconTransparency = 0.5,
		ActiveTabButtonColor = activeTab,
		ActiveTabButtonTransparency = spec.activeTabTransparency or (dark and 0.88 or 0.86),
		InactiveTabButtonColor = text,
		InactiveTabButtonTransparency = 1,

		SectionDividerColor = spec.divider and toColor(spec.divider) or text,
		SectionDividerTransparency = spec.dividerTransparency or (dark and 0.9 or 0.82),
		SearchBarBackgroundColor = search,
		SearchBarBackgroundTransparency = spec.searchTransparency or (dark and 0.5 or 0.4),

		PopupBackgroundColor = popup,
		PopupBackgroundTransparency = spec.popupTransparency or (dark and 0.05 or 0.03),
		PopupNeutralColor = neutral,
		PopupShadowColor = rgb(0, 0, 0),
		PopupTextColor = text,
		PopupTextTransparency = 0.2,

		SectionBackgroundTransparency = spec.sectionOpacity or (dark and 0.85 or 0.52),

		ContrastColor = spec.contrast and applyVibrance(toColor(spec.contrast), vibrance) or nil,
		neutralSurfaces = spec.neutralSurfaces == true,

		WallpaperEnabled = true,
	}
end

ThemeDefinitions.Basalt = makeTheme({
	window = { 15, 18, 24 },
	sidebar = { 21, 25, 33 },
	content = { 16, 20, 27 },
	input = { 28, 34, 45 },
	popup = { 20, 24, 31 },
	primary = { 92, 120, 168 },
	secondary = { 52, 66, 92 },
	accent = { 150, 180, 225 },
	text = { 235, 241, 250 },
	muted = { 158, 172, 194 },
	control = { 226, 234, 246 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Pewter = makeTheme({
	window = { 24, 25, 28 },
	sidebar = { 31, 32, 36 },
	content = { 25, 26, 30 },
	input = { 40, 41, 47 },
	popup = { 29, 30, 35 },
	primary = { 142, 142, 150 },
	secondary = { 76, 76, 84 },
	accent = { 202, 202, 212 },
	text = { 240, 239, 244 },
	muted = { 172, 170, 180 },
	control = { 238, 236, 244 },
	vibrance = 0.06,
	windowTransparency = 0.2,
	sidebarTransparency = 0.68,
	contentTransparency = 0.06,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Tungsten = makeTheme({
	window = { 16, 21, 30 },
	sidebar = { 22, 29, 41 },
	content = { 17, 23, 33 },
	input = { 30, 39, 54 },
	popup = { 21, 27, 38 },
	primary = { 96, 144, 208 },
	secondary = { 48, 72, 108 },
	accent = { 158, 198, 255 },
	text = { 234, 242, 252 },
	muted = { 154, 170, 192 },
	control = { 228, 240, 255 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Flint = makeTheme({
	window = { 18, 23, 26 },
	sidebar = { 24, 31, 35 },
	content = { 19, 25, 29 },
	input = { 31, 41, 46 },
	popup = { 23, 29, 33 },
	primary = { 74, 160, 156 },
	secondary = { 38, 70, 69 },
	accent = { 132, 224, 218 },
	text = { 232, 242, 242 },
	muted = { 150, 170, 171 },
	control = { 226, 242, 241 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.65,
	contentTransparency = 0.04,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Obsidian = makeTheme({
	window = { 10, 11, 16 },
	sidebar = { 15, 16, 23 },
	content = { 11, 12, 18 },
	input = { 21, 22, 32 },
	popup = { 14, 15, 22 },
	primary = { 126, 110, 228 },
	secondary = { 50, 45, 92 },
	accent = { 184, 170, 255 },
	text = { 240, 238, 252 },
	muted = { 162, 158, 186 },
	control = { 240, 238, 252 },
	windowTransparency = 0.08,
	sidebarTransparency = 0.6,
	contentTransparency = 0.02,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Marl = makeTheme({
	window = { 24, 21, 27 },
	sidebar = { 32, 28, 36 },
	content = { 26, 23, 30 },
	input = { 41, 36, 46 },
	popup = { 30, 26, 34 },
	primary = { 152, 128, 158 },
	secondary = { 82, 68, 88 },
	accent = { 214, 192, 220 },
	text = { 240, 236, 242 },
	muted = { 174, 162, 180 },
	control = { 238, 232, 242 },
	windowTransparency = 0.22,
	sidebarTransparency = 0.68,
	contentTransparency = 0,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Abyss = makeTheme({
	window = { 10, 16, 28 },
	sidebar = { 14, 22, 38 },
	content = { 11, 18, 31 },
	input = { 20, 31, 50 },
	popup = { 13, 20, 35 },
	primary = { 56, 104, 200 },
	secondary = { 28, 54, 104 },
	accent = { 120, 170, 255 },
	text = { 234, 242, 255 },
	muted = { 150, 170, 200 },
	control = { 226, 240, 255 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Riptide = makeTheme({
	window = { 6, 18, 28 },
	sidebar = { 9, 26, 38 },
	content = { 7, 20, 31 },
	input = { 13, 36, 50 },
	popup = { 8, 23, 35 },
	primary = { 26, 158, 214 },
	secondary = { 16, 92, 128 },
	accent = { 96, 224, 255 },
	text = { 230, 246, 252 },
	muted = { 144, 180, 196 },
	control = { 224, 246, 255 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.7,
	contentTransparency = 0.05,
})

ThemeDefinitions.Lazuli = makeTheme({
	window = { 10, 14, 38 },
	sidebar = { 14, 20, 52 },
	content = { 11, 16, 42 },
	input = { 20, 28, 66 },
	popup = { 13, 18, 46 },
	primary = { 56, 96, 232 },
	secondary = { 30, 50, 140 },
	accent = { 120, 160, 255 },
	text = { 236, 240, 255 },
	muted = { 152, 164, 208 },
	control = { 228, 236, 255 },
	contrast = { 238, 188, 112 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Murex = makeTheme({
	window = { 22, 10, 28 },
	sidebar = { 30, 14, 38 },
	content = { 24, 11, 31 },
	input = { 42, 20, 52 },
	popup = { 27, 12, 35 },
	primary = { 166, 62, 196 },
	secondary = { 82, 28, 100 },
	accent = { 230, 140, 255 },
	text = { 250, 238, 255 },
	muted = { 190, 158, 204 },
	control = { 248, 234, 255 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.65,
	contentTransparency = 0.04,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Dahlia = makeTheme({
	window = { 24, 9, 22 },
	sidebar = { 33, 13, 30 },
	content = { 26, 10, 24 },
	input = { 46, 19, 42 },
	popup = { 29, 11, 27 },
	primary = { 210, 64, 140 },
	secondary = { 104, 28, 68 },
	accent = { 255, 146, 196 },
	text = { 252, 236, 244 },
	muted = { 198, 154, 176 },
	control = { 250, 232, 242 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Carmine = makeTheme({
	window = { 24, 10, 14 },
	sidebar = { 33, 13, 19 },
	content = { 26, 11, 16 },
	input = { 46, 20, 26 },
	popup = { 29, 12, 17 },
	primary = { 220, 48, 68 },
	secondary = { 112, 26, 38 },
	accent = { 255, 128, 140 },
	text = { 252, 236, 239 },
	muted = { 198, 152, 160 },
	control = { 252, 232, 237 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Kiln = makeTheme({
	window = { 24, 16, 12 },
	sidebar = { 34, 22, 16 },
	content = { 26, 17, 13 },
	input = { 47, 31, 22 },
	popup = { 30, 19, 14 },
	primary = { 228, 102, 48 },
	secondary = { 116, 48, 22 },
	accent = { 255, 170, 112 },
	text = { 252, 240, 232 },
	muted = { 196, 166, 148 },
	control = { 252, 236, 226 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.65,
	contentTransparency = 0.04,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Saffron = makeTheme({
	window = { 24, 19, 6 },
	sidebar = { 34, 27, 9 },
	content = { 26, 20, 7 },
	input = { 47, 37, 13 },
	popup = { 30, 23, 8 },
	primary = { 224, 164, 16 },
	secondary = { 118, 84, 12 },
	accent = { 255, 218, 96 },
	text = { 252, 246, 226 },
	muted = { 196, 178, 132 },
	control = { 252, 244, 218 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.68,
	contentTransparency = 0.05,
	sectionOpacity = 0.83,
})

ThemeDefinitions.Malachite = makeTheme({
	window = { 7, 22, 16 },
	sidebar = { 10, 31, 22 },
	content = { 8, 24, 17 },
	input = { 15, 42, 30 },
	popup = { 9, 27, 19 },
	primary = { 28, 176, 118 },
	secondary = { 12, 88, 60 },
	accent = { 96, 240, 176 },
	text = { 230, 252, 242 },
	muted = { 140, 192, 168 },
	control = { 224, 252, 236 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.72,
	contentTransparency = 0.1,
})

ThemeDefinitions.Lagoon = makeTheme({
	window = { 6, 22, 24 },
	sidebar = { 9, 31, 34 },
	content = { 7, 24, 26 },
	input = { 14, 42, 46 },
	popup = { 8, 27, 30 },
	primary = { 40, 188, 184 },
	secondary = { 18, 94, 92 },
	accent = { 128, 250, 244 },
	text = { 230, 252, 252 },
	muted = { 142, 196, 196 },
	control = { 224, 252, 252 },
	windowTransparency = 0.22,
	sidebarTransparency = 0.62,
	contentTransparency = 0,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Chartreuse = makeTheme({
	window = { 17, 21, 4 },
	sidebar = { 24, 30, 7 },
	content = { 18, 23, 5 },
	input = { 34, 43, 11 },
	popup = { 21, 26, 6 },
	primary = { 158, 204, 40 },
	secondary = { 76, 100, 14 },
	accent = { 220, 255, 120 },
	text = { 246, 252, 224 },
	muted = { 184, 196, 138 },
	control = { 246, 255, 216 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.66,
	contentTransparency = 0.06,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Bordeaux = makeTheme({
	window = { 23, 11, 15 },
	sidebar = { 32, 15, 21 },
	content = { 25, 12, 17 },
	input = { 44, 21, 29 },
	popup = { 28, 13, 18 },
	primary = { 163, 63, 85 },
	secondary = { 85, 32, 44 },
	accent = { 226, 143, 160 },
	text = { 250, 236, 240 },
	muted = { 190, 150, 160 },
	control = { 248, 232, 238 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.68,
	contentTransparency = 0.05,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Cognac = makeTheme({
	window = { 23, 17, 10 },
	sidebar = { 32, 23, 14 },
	content = { 25, 18, 11 },
	input = { 44, 32, 21 },
	popup = { 28, 20, 13 },
	primary = { 176, 122, 62 },
	secondary = { 92, 62, 30 },
	accent = { 235, 196, 143 },
	text = { 250, 242, 230 },
	muted = { 188, 166, 140 },
	control = { 250, 238, 222 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.68,
	contentTransparency = 0.05,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Sienna = makeTheme({
	window = { 23, 15, 14 },
	sidebar = { 32, 21, 18 },
	content = { 25, 16, 15 },
	input = { 44, 29, 25 },
	popup = { 28, 18, 16 },
	primary = { 224, 96, 74 },
	secondary = { 110, 44, 34 },
	accent = { 255, 179, 163 },
	text = { 252, 240, 236 },
	muted = { 194, 160, 152 },
	control = { 252, 236, 230 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.65,
	contentTransparency = 0.04,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Rosewood = makeTheme({
	window = { 23, 13, 18 },
	sidebar = { 32, 18, 26 },
	content = { 25, 14, 20 },
	input = { 44, 25, 34 },
	popup = { 28, 16, 22 },
	primary = { 217, 106, 126 },
	secondary = { 110, 44, 58 },
	accent = { 255, 194, 203 },
	text = { 252, 238, 242 },
	muted = { 194, 156, 166 },
	control = { 252, 232, 238 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.68,
	contentTransparency = 0.05,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Mist = makeTheme({
	window = { 15, 20, 27 },
	sidebar = { 21, 28, 38 },
	content = { 16, 22, 30 },
	input = { 28, 37, 50 },
	popup = { 20, 27, 37 },
	primary = { 74, 158, 224 },
	secondary = { 40, 82, 116 },
	accent = { 125, 211, 252 },
	text = { 234, 243, 250 },
	muted = { 152, 170, 188 },
	control = { 226, 242, 252 },
	windowTransparency = 0.3,
	sidebarTransparency = 0.08,
	contentTransparency = 0.55,
	sectionOpacity = 0.72,
})

ThemeDefinitions.Haze = makeTheme({
	window = { 16, 21, 29 },
	sidebar = { 22, 29, 40 },
	content = { 17, 23, 32 },
	input = { 29, 39, 53 },
	popup = { 21, 28, 39 },
	primary = { 84, 140, 220 },
	secondary = { 46, 70, 112 },
	accent = { 147, 197, 253 },
	text = { 234, 241, 252 },
	muted = { 152, 168, 192 },
	control = { 226, 238, 255 },
	windowTransparency = 0.3,
	sidebarTransparency = 0.55,
	contentTransparency = 0.02,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Lucent = makeTheme({
	window = { 12, 20, 25 },
	sidebar = { 16, 28, 34 },
	content = { 13, 22, 27 },
	input = { 23, 39, 46 },
	popup = { 15, 25, 31 },
	primary = { 63, 174, 184 },
	secondary = { 32, 94, 100 },
	accent = { 165, 243, 252 },
	text = { 234, 250, 252 },
	muted = { 150, 186, 190 },
	control = { 226, 250, 252 },
	windowTransparency = 0.5,
	sidebarTransparency = 0.45,
	contentTransparency = 0.45,
	sectionOpacity = 0.55,
})

ThemeDefinitions.Plinth = makeTheme({
	window = { 18, 18, 26 },
	sidebar = { 23, 23, 34 },
	content = { 19, 19, 28 },
	input = { 30, 30, 44 },
	popup = { 22, 22, 32 },
	primary = { 139, 124, 216 },
	secondary = { 68, 60, 108 },
	accent = { 196, 181, 253 },
	text = { 238, 236, 248 },
	muted = { 166, 162, 184 },
	control = { 236, 232, 250 },
	windowTransparency = 0,
	sidebarTransparency = 0,
	contentTransparency = 0,
	sectionOpacity = 0.9,
})

ThemeDefinitions.Alabaster = makeTheme({
	window = { 232, 227, 218 },
	sidebar = { 222, 216, 205 },
	content = { 228, 222, 212 },
	input = { 216, 209, 196 },
	popup = { 225, 219, 208 },
	primary = { 138, 95, 60 },
	secondary = { 201, 180, 156 },
	accent = { 176, 120, 78 },
	text = { 42, 38, 32 },
	muted = { 107, 98, 86 },
	control = { 74, 66, 56 },
	contrast = { 92, 122, 158 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.55,
	contentTransparency = 0.05,
	sectionOpacity = 0.52,
})

ThemeDefinitions.Wheat = makeTheme({
	window = { 240, 228, 200 },
	sidebar = { 230, 214, 178 },
	content = { 236, 222, 192 },
	input = { 224, 206, 166 },
	popup = { 233, 218, 186 },
	primary = { 176, 118, 18 },
	secondary = { 216, 190, 134 },
	accent = { 201, 138, 30 },
	text = { 58, 46, 22 },
	muted = { 122, 103, 64 },
	control = { 107, 84, 38 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.55,
	contentTransparency = 0.05,
	sectionOpacity = 0.54,
})

ThemeDefinitions.Glacier = makeTheme({
	window = { 220, 231, 242 },
	sidebar = { 208, 221, 235 },
	content = { 216, 227, 239 },
	input = { 202, 216, 232 },
	popup = { 214, 225, 238 },
	primary = { 70, 120, 176 },
	secondary = { 174, 196, 220 },
	accent = { 91, 143, 199 },
	text = { 28, 42, 58 },
	muted = { 85, 103, 124 },
	control = { 52, 73, 94 },
	contrast = { 232, 158, 132 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.55,
	contentTransparency = 0.05,
	sectionOpacity = 0.5,
})

ThemeDefinitions.Blossom = makeTheme({
	window = { 243, 226, 232 },
	sidebar = { 235, 213, 221 },
	content = { 239, 220, 227 },
	input = { 231, 207, 216 },
	popup = { 238, 218, 226 },
	primary = { 178, 84, 115 },
	secondary = { 224, 182, 196 },
	accent = { 201, 106, 138 },
	text = { 58, 31, 41 },
	muted = { 124, 90, 102 },
	control = { 110, 58, 76 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.55,
	contentTransparency = 0.05,
	sectionOpacity = 0.52,
})

ThemeDefinitions.Apricot = makeTheme({
	window = { 242, 228, 224 },
	sidebar = { 234, 216, 214 },
	content = { 238, 222, 219 },
	input = { 228, 208, 204 },
	popup = { 237, 219, 216 },
	primary = { 176, 110, 92 },
	secondary = { 221, 192, 186 },
	accent = { 201, 138, 120 },
	text = { 56, 37, 34 },
	muted = { 122, 94, 88 },
	control = { 107, 74, 66 },
	windowTransparency = 0.15,
	sidebarTransparency = 0.55,
	contentTransparency = 0.05,
	sectionOpacity = 0.54,
})

ThemeDefinitions.Onyx = makeTheme({
	window = { 8, 10, 9 },
	sidebar = { 12, 15, 13 },
	content = { 9, 12, 10 },
	input = { 20, 26, 22 },
	popup = { 11, 14, 12 },
	primary = { 16, 110, 74 },
	secondary = { 24, 52, 40 },
	accent = { 52, 211, 153 },
	text = { 235, 245, 240 },
	muted = { 140, 158, 148 },
	control = { 220, 240, 230 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.6,
	contentTransparency = 0.04,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Graphite = makeTheme({
	window = { 16, 18, 21 },
	sidebar = { 22, 25, 29 },
	content = { 18, 21, 24 },
	input = { 32, 37, 43 },
	popup = { 20, 23, 27 },
	primary = { 58, 92, 124 },
	secondary = { 44, 58, 72 },
	accent = { 125, 211, 252 },
	text = { 236, 242, 248 },
	muted = { 148, 162, 176 },
	control = { 225, 238, 248 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.62,
	contentTransparency = 0.05,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Umbra = makeTheme({
	window = { 13, 9, 20 },
	sidebar = { 18, 12, 28 },
	content = { 15, 10, 23 },
	input = { 30, 20, 45 },
	popup = { 16, 11, 25 },
	primary = { 98, 58, 168 },
	secondary = { 54, 34, 88 },
	accent = { 167, 139, 250 },
	text = { 242, 236, 255 },
	muted = { 160, 146, 186 },
	control = { 235, 226, 255 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.6,
	contentTransparency = 0.04,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Cinder = makeTheme({
	window = { 18, 14, 11 },
	sidebar = { 25, 20, 16 },
	content = { 20, 16, 12 },
	input = { 38, 30, 24 },
	popup = { 22, 17, 13 },
	primary = { 150, 88, 36 },
	secondary = { 74, 52, 34 },
	accent = { 245, 158, 66 },
	text = { 248, 240, 230 },
	muted = { 176, 156, 136 },
	control = { 245, 232, 214 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.6,
	contentTransparency = 0.04,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Sable = makeTheme({
	window = { 12, 11, 10 },
	sidebar = { 17, 16, 14 },
	content = { 13, 12, 11 },
	input = { 28, 26, 23 },
	popup = { 14, 13, 12 },
	primary = { 122, 102, 68 },
	secondary = { 62, 54, 40 },
	accent = { 226, 199, 142 },
	text = { 246, 242, 234 },
	muted = { 170, 160, 144 },
	control = { 240, 232, 216 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.6,
	contentTransparency = 0.04,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Verdant = makeTheme({
	window = { 10, 10, 10 },
	sidebar = { 17, 17, 17 },
	content = { 12, 12, 12 },
	input = { 30, 30, 30 },
	popup = { 20, 20, 20 },
	primary = { 23, 153, 110 },
	secondary = { 38, 54, 47 },
	accent = { 32, 201, 144 },
	text = { 255, 255, 255 },
	muted = { 178, 178, 178 },
	neutral = { 38, 38, 38 },
	activeTab = { 48, 48, 48 },
	stroke = { 35, 35, 35 },
	strokeTransparency = 0.78,
	contrast = { 126, 110, 220 },
	neutralSurfaces = true,
	windowTransparency = 0.08,
	sidebarTransparency = 0.55,
	contentTransparency = 0.02,
	sectionOpacity = 0.88,
	popupTransparency = 0.02,
})

ThemeDefinitions.Solstice = makeTheme({
	window = { 4, 21, 28 },
	sidebar = { 7, 30, 39 },
	content = { 5, 23, 31 },
	input = { 14, 44, 54 },
	popup = { 7, 27, 35 },
	primary = { 232, 94, 62 },
	secondary = { 100, 44, 40 },
	accent = { 255, 136, 96 },
	text = { 246, 241, 234 },
	muted = { 152, 174, 174 },
	control = { 255, 231, 218 },
	contrast = { 64, 196, 206 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.7,
	contentTransparency = 0.06,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Belladonna = makeTheme({
	window = { 16, 8, 27 },
	sidebar = { 24, 13, 39 },
	content = { 18, 9, 30 },
	input = { 34, 19, 52 },
	popup = { 20, 11, 33 },
	primary = { 130, 198, 58 },
	secondary = { 52, 78, 34 },
	accent = { 190, 244, 92 },
	text = { 244, 247, 233 },
	muted = { 164, 176, 154 },
	control = { 238, 248, 222 },
	contrast = { 226, 96, 208 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.7,
	contentTransparency = 0.06,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Vapor = makeTheme({
	window = { 8, 8, 9 },
	sidebar = { 14, 14, 16 },
	content = { 10, 10, 12 },
	input = { 22, 22, 25 },
	popup = { 12, 12, 14 },
	primary = { 0, 190, 255 },
	secondary = { 16, 48, 96 },
	accent = { 60, 120, 255 },
	text = { 240, 244, 252 },
	muted = { 150, 156, 168 },
	control = { 235, 242, 255 },
	contrast = { 120, 230, 255 },
	neutralSurfaces = true,
	windowTransparency = 0.08,
	sidebarTransparency = 0.45,
	contentTransparency = 0.02,
	sectionOpacity = 0.86,
	popupTransparency = 0.02,
})

ThemeDefinitions.Mica = makeTheme({
	window = { 242, 242, 245 },
	sidebar = { 233, 232, 237 },
	content = { 248, 248, 250 },
	input = { 232, 231, 237 },
	popup = { 250, 250, 252 },
	primary = { 88, 68, 148 },
	secondary = { 208, 198, 224 },
	accent = { 112, 84, 184 },
	text = { 27, 25, 34 },
	muted = { 96, 92, 106 },
	control = { 64, 54, 90 },
	activeTab = { 220, 211, 238 },
	contrast = { 0, 106, 106 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.48,
	contentTransparency = 0.06,
	sectionOpacity = 0.54,
	inputTransparency = 0.05,
	activeTabTransparency = 0.86,
	strokeTransparency = 0.82,
})

for name, def in pairs(ThemeDefinitions) do
	if not isTheme(def) then
		continue
	end
	if name ~= "Base" and def.ContrastColor == nil then
		def.ContrastColor = deriveContrastColor(def.AccentColor or def.PrimaryColor)
	end
end

local DARK_SURFACE_TINT = {
	Window = 0.045,
	Sidebar = 0.085,
	Content = 0.05,
	Input = 0.075,
	Popup = 0.06,
	Neutral = 0.08,
	Under = 0.07,
	Search = 0.07,
	Stroke = 0.1,
	Text = 0.04,
	SecondaryText = 0.07,
	Tertiary = 0.16,
}
local LIGHT_SURFACE_TINT = {
	Window = 0.025,
	Sidebar = 0.055,
	Content = 0.02,
	Input = 0.045,
	Popup = 0.03,
	Neutral = 0.05,
	Under = 0.04,
	Search = 0.045,
	Stroke = 0.12,
	Text = 0.055,
	SecondaryText = 0.08,
	Tertiary = 0.16,
}

for name, def in pairs(ThemeDefinitions) do
	if not isTheme(def) then
		continue
	end
	if name ~= "Base" and not def.neutralSurfaces then
		local accent = def.AccentColor or def.PrimaryColor
		local dark = luminance(def.WindowColor) < 0.4
		local amounts = dark and DARK_SURFACE_TINT or LIGHT_SURFACE_TINT
		def.WindowColor = def.WindowColor:Lerp(accent, amounts.Window)
		def.SidebarColor = def.SidebarColor:Lerp(accent, amounts.Sidebar)
		def.ContentBackgroundColor = def.ContentBackgroundColor:Lerp(accent, amounts.Content)
		def.InputBackgroundColor = def.InputBackgroundColor:Lerp(accent, amounts.Input)
		def.PopupBackgroundColor = def.PopupBackgroundColor:Lerp(accent, amounts.Popup)
		def.PopupNeutralColor = def.PopupNeutralColor:Lerp(accent, amounts.Neutral)
		def.Undercolor = def.Undercolor:Lerp(accent, amounts.Under)
		def.SearchBarBackgroundColor = def.SearchBarBackgroundColor:Lerp(accent, amounts.Search)
		def.StrokeColor = def.StrokeColor:Lerp(accent, amounts.Stroke)
		def.PrimaryTextColor = def.PrimaryTextColor:Lerp(accent, amounts.Text)
		def.SecondaryTextColor = def.SecondaryTextColor:Lerp(accent, amounts.SecondaryText)
		def.TitleTextColor = def.TitleTextColor:Lerp(accent, amounts.Text)
		def.PopupTextColor = def.PopupTextColor:Lerp(accent, amounts.Text)
		def.TertiaryColor = def.TertiaryColor:Lerp(accent, amounts.Tertiary)
	end
end

-- Dark windows are lifted into a value band so a theme reads as a surface, not a hole.
local DARK_LIFT = {
	Window = { floor = 0.105, saturation = 0.16 },
	Sidebar = { floor = 0.135, saturation = 0.18 },
	Content = { floor = 0.11, saturation = 0.16 },
	Input = { floor = 0.155, saturation = 0.2 },
	Popup = { floor = 0.125, saturation = 0.18 },
	Neutral = { floor = 0.17, saturation = 0.2 },
	Under = { floor = 0.15, saturation = 0.2 },
	Search = { floor = 0.16, saturation = 0.2 },
}
local function liftDark(color, floor, saturationCap)
	local hue, saturation, value = Color3.toHSV(color)
	if value >= floor then
		return color
	end
	return Color3.fromHSV(hue, math.min(saturation, saturationCap), floor)
end
for _, def in pairs(ThemeDefinitions) do
	if not isTheme(def) or def.neutralSurfaces or luminance(def.WindowColor) >= 0.4 then
		continue
	end
	def.WindowColor = liftDark(def.WindowColor, DARK_LIFT.Window.floor, DARK_LIFT.Window.saturation)
	def.SidebarColor = liftDark(def.SidebarColor, DARK_LIFT.Sidebar.floor, DARK_LIFT.Sidebar.saturation)
	def.ContentBackgroundColor =
		liftDark(def.ContentBackgroundColor, DARK_LIFT.Content.floor, DARK_LIFT.Content.saturation)
	def.InputBackgroundColor = liftDark(def.InputBackgroundColor, DARK_LIFT.Input.floor, DARK_LIFT.Input.saturation)
	def.PopupBackgroundColor = liftDark(def.PopupBackgroundColor, DARK_LIFT.Popup.floor, DARK_LIFT.Popup.saturation)
	def.PopupNeutralColor = liftDark(def.PopupNeutralColor, DARK_LIFT.Neutral.floor, DARK_LIFT.Neutral.saturation)
	def.Undercolor = liftDark(def.Undercolor, DARK_LIFT.Under.floor, DARK_LIFT.Under.saturation)
	def.SearchBarBackgroundColor =
		liftDark(def.SearchBarBackgroundColor, DARK_LIFT.Search.floor, DARK_LIFT.Search.saturation)
end

for _, t in pairs(ThemeDefinitions) do
	if not isTheme(t) then
		continue
	end
	if t.NotificationBackgroundColor == nil then
		t.NotificationBackgroundColor = t.PopupBackgroundColor or t.WindowColor
		t.NotificationBackgroundTransparency = math.clamp((t.PopupBackgroundTransparency or 0) + 0.1, 0, 1)
		local surface = t.NotificationBackgroundColor
		local shadowDepth = luminance(surface) < 0.4 and 0.7 or 0.42
		t.NotificationShadowColor = surface:Lerp(Color3.fromRGB(0, 0, 0), shadowDepth)
		t.NotificationStrokeColor = t.StrokeColor or Color3.fromRGB(148, 163, 184)
		t.NotificationStrokeTransparency = 0.92
		t.NotificationHeaderColor = t.TitleTextColor or t.PopupTextColor or Color3.fromRGB(255, 255, 255)
		t.NotificationHeaderTransparency = 0.2
		t.NotificationTextColor = t.SecondaryTextColor or t.PopupTextColor or Color3.fromRGB(226, 232, 240)
		t.NotificationTextTransparency = 0.4
		t.NotificationDividerColor = t.TertiaryColor or Color3.fromRGB(148, 163, 184)
		t.NotificationDividerTransparency = 0.7
		t.NotificationDismissColor = t.SecondaryTextColor or Color3.fromRGB(203, 213, 225)
		t.NotificationActionButtonColor = t.InputBackgroundColor or t.PopupNeutralColor or Color3.fromRGB(51, 65, 85)
		t.NotificationActionButtonTextColor = t.PopupTextColor or Color3.fromRGB(241, 245, 249)
		local notifAccent = t.AccentColor or t.PrimaryColor or Color3.new(1, 1, 1)
		t.NotificationAlertAccent = Color3.fromRGB(249, 115, 22):Lerp(notifAccent, 0.25)
		t.NotificationErrorAccent = Color3.fromRGB(226, 42, 42):Lerp(notifAccent, 0.25)
		t.NotificationAlertAurora = Color3.fromRGB(249, 115, 22):Lerp(notifAccent, 0.6)
		t.NotificationErrorAurora = Color3.fromRGB(226, 42, 42):Lerp(notifAccent, 0.6)
		t.NotificationVariableAccent = t.PrimaryColor or Color3.fromRGB(74, 200, 120)
	end
end

local function blendColor(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

-- Sections carry the page, so they get an accent sheen instead of a plain blur.
local SECTION_TINT = 0.14
local SECTION_PRESENCE = 0.05
for _, def in pairs(ThemeDefinitions) do
	if not isTheme(def) then
		continue
	end
	local opacity = def.SectionBackgroundTransparency or 0.7
	local base = def.PopupBackgroundColor or def.WindowColor or Color3.fromRGB(20, 20, 22)
	local accent = def.AccentColor or def.PrimaryColor or Color3.fromRGB(108, 140, 255)
	if def.neutralSurfaces then
		def.SectionBackgroundColor = base
		def.SectionStrokeColor = def.StrokeColor or base
	else
		def.SectionBackgroundColor = blendColor(base, accent, SECTION_TINT)
		def.SectionStrokeColor = blendColor(base, accent, SECTION_TINT * 2.2)
	end
	def.SectionBackgroundTransparency = math.clamp(opacity - SECTION_PRESENCE, 0.35, 0.98)
	if def.SectionStrokeTransparency == nil then
		def.SectionStrokeTransparency = 0.95
	end
end

-- These multiply a UIGradient over the window colour, so a near-black window needs a deeper value.
local WASH_TOP_DARK = 0.58
local WASH_TOP_LIGHT = 0.9
local WASH_TINT = 0.2
local SECTION_CORNER_TINT = 0.32
local SECTION_SHADE_DARK = 0.6
local SECTION_SHADE_LIGHT = 0.86

local function deriveWash(def)
	local accent = def.AccentColor or def.PrimaryColor or Color3.fromRGB(108, 140, 255)
	local base = def.WindowColor or Color3.fromRGB(20, 20, 22)
	local dark = luminance(base) < 0.4
	local tint = if def.neutralSurfaces then 0 else WASH_TINT
	local cornerTint = if def.neutralSurfaces then 0 else SECTION_CORNER_TINT
	local top = dark and WASH_TOP_DARK or WASH_TOP_LIGHT
	local shade = dark and SECTION_SHADE_DARK or SECTION_SHADE_LIGHT
	def.WindowWashTop = Color3.new(top, top, top):Lerp(accent, tint)
	def.WindowWashBottom = Color3.new(1, 1, 1):Lerp(accent, tint * 0.3)
	def.SectionWashCorner = Color3.new(1, 1, 1):Lerp(accent, cornerTint)
	def.SectionWashShade = Color3.new(shade, shade, shade):Lerp(accent, tint * 0.45)
	return def
end

for _, def in pairs(ThemeDefinitions) do
	if isTheme(def) then
		deriveWash(def)
	end
end

local COMPONENT_TINT_DARK = 0.24
local COMPONENT_TINT_LIGHT = 0.14
local WHITE = Color3.fromRGB(255, 255, 255)
for _, def in pairs(ThemeDefinitions) do
	if not isTheme(def) then
		continue
	end
	local accent = def.AccentColor or def.PrimaryColor or Color3.fromRGB(108, 140, 255)
	local surface = def.WindowColor or Color3.fromRGB(24, 24, 27)
	local dark = luminance(surface) < 0.4
	if def.neutralSurfaces then
		def.ComponentBackgroundColor = def.PopupNeutralColor or surface
		def.ComponentBackgroundTransparency = dark and 0.88 or 0.1
	else
		local wash = dark and surface or WHITE
		def.ComponentBackgroundColor = blendColor(wash, accent, dark and COMPONENT_TINT_DARK or COMPONENT_TINT_LIGHT)
		-- 0.78 keeps components a tinted surface with body, not a hole in the section.
		def.ComponentBackgroundTransparency = dark and 0.78 or 0.1
	end
end

local THEME_WALLPAPERS = {
	Base = "rbxassetid://126475867393987",
	Basalt = "rbxassetid://105983713878141",
	Pewter = "rbxassetid://104038027468319",
	Tungsten = "rbxassetid://108311271487849",
	Flint = "rbxassetid://74800541426276",
	Obsidian = "rbxassetid://97862601821306",
	Marl = "rbxassetid://89273531152681",
	Onyx = "rbxassetid://129285684257756",
	Graphite = "rbxassetid://78571206882561",
	Sable = "rbxassetid://115522235143965",
	Verdant = "rbxassetid://93896185301345",
	Abyss = "rbxassetid://109231090161705",
	Riptide = "rbxassetid://85954609663151",
	Lazuli = "rbxassetid://70539523986472",
	Murex = "rbxassetid://129973808383370",
	Dahlia = "rbxassetid://123426667538728",
	Carmine = "rbxassetid://72605119770564",
	Kiln = "rbxassetid://84352063471135",
	Saffron = "rbxassetid://137553642692779",
	Malachite = "rbxassetid://130064103528870",
	Lagoon = "rbxassetid://96626512037843",
	Chartreuse = "rbxassetid://109093696948360",
	Umbra = "rbxassetid://117181831707416",
	Solstice = "rbxassetid://72814952517598",
	Belladonna = "rbxassetid://109681117549974",
	Vapor = "rbxassetid://135568871834704",
	Bordeaux = "rbxassetid://138449744592264",
	Cognac = "rbxassetid://84120523395389",
	Sienna = "rbxassetid://84153724606558",
	Rosewood = "rbxassetid://95194735879224",
	Cinder = "rbxassetid://107226085836022",
	Mist = "rbxassetid://90468997607581",
	Haze = "rbxassetid://87985588097713",
	Lucent = "rbxassetid://82884396359872",
	Plinth = "rbxassetid://112885850375603",
	Alabaster = "rbxassetid://122068744051506",
	Wheat = "rbxassetid://79919740896238",
	Glacier = "rbxassetid://139815794627784",
	Blossom = "rbxassetid://86604477366669",
	Apricot = "rbxassetid://103323953441583",
	Mica = "rbxassetid://84410083508795",
}

for name, wallpaper in pairs(THEME_WALLPAPERS) do
	local def = ThemeDefinitions[name]
	if def then
		def.Wallpaper = wallpaper
	end
end

return setmetatable(ThemeDefinitions, {
	__index = {
		DeriveContrastColor = deriveContrastColor,
		DeriveWash = deriveWash,
		IsTheme = isTheme,
	},
})
