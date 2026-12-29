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
	ActiveTabTextTransparency = 0.06,
	InactiveTabTextTransparency = 0.5,
	ActiveTabIconTransparency = 0.08,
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
	local component = spec.component and toColor(spec.component) or nil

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
		ComponentBackgroundColor = component,
		ComponentBackgroundTransparency = component and (spec.componentTransparency or (dark and 0.7 or 0.1)) or nil,
		componentOverride = component ~= nil,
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
		ActiveTabTextTransparency = 0.06,
		InactiveTabTextTransparency = 0.5,
		ActiveTabIconTransparency = 0.08,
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
	window = { 14, 17, 23 },
	sidebar = { 20, 25, 34 },
	content = { 16, 20, 28 },
	input = { 29, 36, 48 },
	popup = { 19, 24, 32 },
	primary = { 96, 128, 180 },
	secondary = { 52, 68, 98 },
	accent = { 162, 194, 238 },
	text = { 238, 243, 252 },
	muted = { 164, 178, 200 },
	control = { 230, 238, 250 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.72,
	contentTransparency = 0.08,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Pewter = makeTheme({
	window = { 22, 23, 27 },
	sidebar = { 30, 32, 37 },
	content = { 24, 26, 31 },
	input = { 42, 44, 51 },
	popup = { 28, 30, 36 },
	primary = { 146, 148, 158 },
	secondary = { 76, 76, 84 },
	accent = { 210, 212, 224 },
	text = { 242, 242, 248 },
	muted = { 176, 176, 188 },
	control = { 238, 238, 246 },
	vibrance = 0.06,
	windowTransparency = 0.18,
	sidebarTransparency = 0.58,
	contentTransparency = 0.05,
	sectionOpacity = 0.86,
})

ThemeDefinitions.Tungsten = makeTheme({
	window = { 14, 20, 30 },
	sidebar = { 21, 29, 43 },
	content = { 17, 24, 35 },
	input = { 31, 42, 59 },
	popup = { 21, 28, 40 },
	primary = { 90, 146, 224 },
	secondary = { 48, 76, 118 },
	accent = { 168, 210, 255 },
	text = { 236, 244, 254 },
	muted = { 158, 175, 198 },
	control = { 230, 242, 255 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.24,
	contentTransparency = 0.42,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Flint = makeTheme({
	window = { 16, 23, 27 },
	sidebar = { 23, 32, 37 },
	content = { 19, 27, 31 },
	input = { 32, 44, 50 },
	popup = { 23, 31, 36 },
	primary = { 72, 168, 164 },
	secondary = { 38, 74, 73 },
	accent = { 140, 232, 226 },
	text = { 234, 244, 244 },
	muted = { 154, 175, 176 },
	control = { 228, 244, 243 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.22,
	contentTransparency = 0.38,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Obsidian = makeTheme({
	window = { 10, 10, 17 },
	sidebar = { 17, 16, 28 },
	content = { 12, 12, 20 },
	input = { 25, 23, 42 },
	popup = { 16, 15, 25 },
	primary = { 132, 112, 242 },
	secondary = { 52, 44, 102 },
	accent = { 196, 180, 255 },
	text = { 242, 240, 254 },
	muted = { 170, 166, 198 },
	control = { 242, 240, 254 },
	windowTransparency = 0.06,
	sidebarTransparency = 0.56,
	contentTransparency = 0,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Marl = makeTheme({
	window = { 23, 20, 27 },
	sidebar = { 33, 28, 39 },
	content = { 26, 23, 31 },
	input = { 44, 38, 51 },
	popup = { 31, 27, 37 },
	primary = { 164, 138, 176 },
	secondary = { 86, 70, 96 },
	accent = { 226, 202, 236 },
	text = { 242, 238, 246 },
	muted = { 180, 166, 188 },
	control = { 240, 234, 246 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.26,
	contentTransparency = 0.36,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Abyss = makeTheme({
	window = { 8, 15, 29 },
	sidebar = { 13, 23, 41 },
	content = { 10, 19, 34 },
	input = { 21, 34, 57 },
	popup = { 13, 21, 38 },
	primary = { 58, 112, 222 },
	secondary = { 28, 58, 116 },
	accent = { 132, 184, 255 },
	text = { 236, 244, 255 },
	muted = { 156, 177, 208 },
	control = { 228, 242, 255 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.68,
	contentTransparency = 0.06,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Riptide = makeTheme({
	window = { 5, 18, 29 },
	sidebar = { 9, 28, 43 },
	content = { 6, 21, 34 },
	input = { 14, 42, 60 },
	popup = { 9, 25, 39 },
	primary = { 26, 168, 228 },
	secondary = { 16, 98, 138 },
	accent = { 110, 232, 255 },
	text = { 232, 248, 254 },
	muted = { 150, 187, 204 },
	control = { 228, 248, 255 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.18,
	contentTransparency = 0.44,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Lazuli = makeTheme({
	window = { 9, 13, 40 },
	sidebar = { 14, 21, 58 },
	content = { 11, 16, 46 },
	input = { 22, 31, 74 },
	popup = { 13, 19, 50 },
	primary = { 62, 106, 246 },
	secondary = { 32, 54, 150 },
	accent = { 130, 172, 255 },
	text = { 238, 242, 255 },
	muted = { 160, 173, 216 },
	control = { 232, 240, 255 },
	contrast = { 242, 194, 122 },
	windowTransparency = 0.13,
	sidebarTransparency = 0.7,
	contentTransparency = 0.08,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Dahlia = makeTheme({
	window = { 25, 8, 23 },
	sidebar = { 36, 13, 33 },
	content = { 27, 10, 26 },
	input = { 52, 20, 47 },
	popup = { 31, 11, 29 },
	primary = { 220, 68, 150 },
	secondary = { 112, 30, 74 },
	accent = { 255, 158, 208 },
	text = { 254, 238, 247 },
	muted = { 206, 162, 186 },
	control = { 252, 234, 245 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.22,
	contentTransparency = 0.4,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Carmine = makeTheme({
	window = { 25, 9, 14 },
	sidebar = { 36, 13, 20 },
	content = { 27, 10, 16 },
	input = { 52, 20, 28 },
	popup = { 31, 11, 18 },
	primary = { 232, 54, 78 },
	secondary = { 120, 28, 42 },
	accent = { 255, 142, 154 },
	text = { 254, 238, 241 },
	muted = { 206, 158, 168 },
	control = { 254, 234, 240 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.68,
	contentTransparency = 0.06,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Saffron = makeTheme({
	window = { 25, 19, 5 },
	sidebar = { 36, 28, 8 },
	content = { 27, 21, 7 },
	input = { 52, 40, 14 },
	popup = { 32, 24, 8 },
	primary = { 234, 172, 18 },
	secondary = { 124, 88, 12 },
	accent = { 255, 224, 112 },
	text = { 254, 248, 230 },
	muted = { 204, 186, 140 },
	control = { 254, 246, 224 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.24,
	contentTransparency = 0.42,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Malachite = makeTheme({
	window = { 6, 22, 16 },
	sidebar = { 10, 33, 24 },
	content = { 8, 25, 18 },
	input = { 16, 46, 33 },
	popup = { 9, 29, 21 },
	primary = { 30, 188, 126 },
	secondary = { 12, 94, 64 },
	accent = { 108, 246, 184 },
	text = { 232, 254, 244 },
	muted = { 146, 198, 174 },
	control = { 228, 254, 238 },
	windowTransparency = 0.13,
	sidebarTransparency = 0.68,
	contentTransparency = 0.06,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Lagoon = makeTheme({
	window = { 5, 22, 25 },
	sidebar = { 8, 33, 37 },
	content = { 6, 25, 28 },
	input = { 14, 46, 50 },
	popup = { 8, 29, 33 },
	primary = { 42, 198, 194 },
	secondary = { 18, 100, 98 },
	accent = { 138, 252, 246 },
	text = { 232, 254, 254 },
	muted = { 148, 202, 202 },
	control = { 228, 254, 254 },
	windowTransparency = 0.2,
	sidebarTransparency = 0.58,
	contentTransparency = 0.02,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Bordeaux = makeTheme({
	window = { 24, 10, 15 },
	sidebar = { 35, 15, 23 },
	content = { 26, 11, 17 },
	input = { 48, 22, 32 },
	popup = { 30, 13, 19 },
	primary = { 174, 64, 92 },
	secondary = { 90, 32, 48 },
	accent = { 234, 152, 170 },
	text = { 252, 238, 243 },
	muted = { 198, 156, 168 },
	control = { 250, 234, 241 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.66,
	contentTransparency = 0.04,
	sectionOpacity = 0.84,
})

ThemeDefinitions.Cognac = makeTheme({
	window = { 24, 17, 9 },
	sidebar = { 36, 25, 14 },
	content = { 26, 19, 11 },
	input = { 49, 35, 22 },
	popup = { 31, 22, 13 },
	primary = { 188, 130, 64 },
	secondary = { 98, 66, 30 },
	accent = { 244, 204, 148 },
	text = { 252, 244, 232 },
	muted = { 196, 174, 146 },
	control = { 252, 240, 224 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.22,
	contentTransparency = 0.4,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Sienna = makeTheme({
	window = { 24, 15, 13 },
	sidebar = { 36, 22, 19 },
	content = { 26, 16, 15 },
	input = { 49, 31, 27 },
	popup = { 31, 19, 17 },
	primary = { 234, 100, 76 },
	secondary = { 118, 46, 35 },
	accent = { 255, 190, 174 },
	text = { 254, 242, 238 },
	muted = { 202, 166, 158 },
	control = { 254, 238, 232 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.62,
	contentTransparency = 0.04,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Rosewood = makeTheme({
	window = { 24, 12, 18 },
	sidebar = { 36, 18, 28 },
	content = { 26, 14, 21 },
	input = { 49, 26, 37 },
	popup = { 31, 16, 24 },
	primary = { 224, 108, 132 },
	secondary = { 118, 46, 62 },
	accent = { 255, 204, 212 },
	text = { 254, 240, 245 },
	muted = { 202, 162, 174 },
	control = { 254, 234, 241 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.2,
	contentTransparency = 0.38,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Mist = makeTheme({
	window = { 14, 20, 28 },
	sidebar = { 22, 30, 41 },
	content = { 17, 23, 32 },
	input = { 31, 41, 56 },
	popup = { 21, 29, 40 },
	primary = { 78, 166, 236 },
	secondary = { 42, 86, 124 },
	accent = { 138, 220, 255 },
	text = { 236, 245, 252 },
	muted = { 158, 176, 194 },
	control = { 230, 244, 254 },
	windowTransparency = 0.28,
	sidebarTransparency = 0.08,
	contentTransparency = 0.55,
	sectionOpacity = 0.72,
})

ThemeDefinitions.Haze = makeTheme({
	window = { 15, 21, 30 },
	sidebar = { 24, 32, 45 },
	content = { 18, 24, 34 },
	input = { 32, 43, 59 },
	popup = { 23, 30, 42 },
	primary = { 94, 150, 232 },
	secondary = { 50, 76, 122 },
	accent = { 158, 208, 255 },
	text = { 236, 243, 254 },
	muted = { 158, 174, 198 },
	control = { 230, 241, 255 },
	windowTransparency = 0.3,
	sidebarTransparency = 0.55,
	contentTransparency = 0.02,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Lucent = makeTheme({
	window = { 12, 20, 26 },
	sidebar = { 18, 30, 37 },
	content = { 14, 23, 29 },
	input = { 26, 42, 50 },
	popup = { 17, 27, 33 },
	primary = { 68, 184, 194 },
	secondary = { 34, 98, 105 },
	accent = { 176, 246, 254 },
	text = { 236, 252, 254 },
	muted = { 156, 192, 196 },
	control = { 230, 252, 254 },
	windowTransparency = 0.5,
	sidebarTransparency = 0.45,
	contentTransparency = 0.45,
	sectionOpacity = 0.55,
})

ThemeDefinitions.Plinth = makeTheme({
	window = { 17, 17, 26 },
	sidebar = { 24, 24, 37 },
	content = { 19, 19, 29 },
	input = { 33, 33, 50 },
	popup = { 23, 23, 35 },
	primary = { 146, 132, 228 },
	secondary = { 72, 64, 116 },
	accent = { 204, 190, 255 },
	text = { 240, 238, 250 },
	muted = { 172, 168, 190 },
	control = { 238, 234, 252 },
	windowTransparency = 0,
	sidebarTransparency = 0,
	contentTransparency = 0,
	sectionOpacity = 0.9,
})

ThemeDefinitions.Alabaster = makeTheme({
	window = { 234, 229, 220 },
	sidebar = { 224, 218, 206 },
	content = { 230, 224, 214 },
	input = { 218, 211, 198 },
	popup = { 227, 221, 210 },
	primary = { 146, 100, 62 },
	secondary = { 205, 185, 161 },
	accent = { 184, 128, 84 },
	text = { 40, 36, 30 },
	muted = { 102, 94, 82 },
	control = { 72, 64, 54 },
	contrast = { 92, 122, 158 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.52,
	contentTransparency = 0.04,
	sectionOpacity = 0.52,
})

ThemeDefinitions.Wheat = makeTheme({
	window = { 242, 230, 202 },
	sidebar = { 232, 216, 180 },
	content = { 238, 224, 194 },
	input = { 226, 208, 168 },
	popup = { 235, 220, 188 },
	primary = { 184, 124, 20 },
	secondary = { 220, 194, 138 },
	accent = { 210, 146, 34 },
	text = { 56, 44, 20 },
	muted = { 117, 99, 62 },
	control = { 104, 82, 38 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.24,
	contentTransparency = 0.34,
	sectionOpacity = 0.54,
})

ThemeDefinitions.Glacier = makeTheme({
	window = { 222, 233, 244 },
	sidebar = { 210, 223, 237 },
	content = { 218, 229, 241 },
	input = { 204, 218, 234 },
	popup = { 216, 227, 240 },
	primary = { 74, 126, 186 },
	secondary = { 178, 200, 224 },
	accent = { 96, 150, 208 },
	text = { 26, 40, 56 },
	muted = { 80, 98, 120 },
	control = { 50, 70, 92 },
	contrast = { 232, 158, 132 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.55,
	contentTransparency = 0.04,
	sectionOpacity = 0.5,
})

ThemeDefinitions.Blossom = makeTheme({
	window = { 245, 228, 234 },
	sidebar = { 238, 216, 225 },
	content = { 241, 222, 230 },
	input = { 234, 210, 220 },
	popup = { 240, 220, 229 },
	primary = { 188, 86, 122 },
	secondary = { 228, 186, 200 },
	accent = { 212, 110, 146 },
	text = { 56, 29, 40 },
	muted = { 118, 84, 97 },
	control = { 108, 56, 76 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.26,
	contentTransparency = 0.38,
	sectionOpacity = 0.52,
})

ThemeDefinitions.Apricot = makeTheme({
	window = { 244, 230, 226 },
	sidebar = { 236, 218, 216 },
	content = { 240, 224, 221 },
	input = { 230, 210, 206 },
	popup = { 239, 221, 218 },
	primary = { 186, 116, 96 },
	secondary = { 225, 196, 190 },
	accent = { 212, 146, 126 },
	text = { 54, 35, 32 },
	muted = { 117, 89, 83 },
	control = { 105, 72, 64 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.52,
	contentTransparency = 0.04,
	sectionOpacity = 0.54,
})

ThemeDefinitions.Graphite = makeTheme({
	window = { 15, 17, 21 },
	sidebar = { 25, 28, 34 },
	content = { 18, 21, 25 },
	input = { 36, 41, 49 },
	popup = { 21, 24, 29 },
	primary = { 64, 102, 138 },
	secondary = { 46, 62, 78 },
	accent = { 136, 220, 255 },
	text = { 238, 244, 250 },
	muted = { 154, 168, 184 },
	control = { 230, 242, 252 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.2,
	contentTransparency = 0.38,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Umbra = makeTheme({
	window = { 13, 9, 21 },
	sidebar = { 20, 13, 32 },
	content = { 15, 10, 25 },
	input = { 34, 22, 52 },
	popup = { 18, 12, 28 },
	primary = { 108, 62, 188 },
	secondary = { 58, 36, 98 },
	accent = { 180, 152, 255 },
	text = { 244, 238, 255 },
	muted = { 168, 154, 196 },
	control = { 238, 230, 255 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.58,
	contentTransparency = 0.03,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Cinder = makeTheme({
	window = { 19, 14, 10 },
	sidebar = { 28, 21, 16 },
	content = { 21, 16, 12 },
	input = { 42, 32, 25 },
	popup = { 24, 18, 13 },
	primary = { 162, 94, 38 },
	secondary = { 80, 56, 36 },
	accent = { 252, 168, 74 },
	text = { 250, 242, 232 },
	muted = { 184, 163, 142 },
	control = { 248, 236, 218 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.64,
	contentTransparency = 0.02,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Sable = makeTheme({
	window = { 12, 11, 10 },
	sidebar = { 20, 18, 15 },
	content = { 14, 13, 11 },
	input = { 33, 30, 25 },
	popup = { 17, 15, 13 },
	primary = { 136, 112, 70 },
	secondary = { 68, 58, 42 },
	accent = { 238, 210, 150 },
	text = { 248, 244, 236 },
	muted = { 180, 168, 150 },
	control = { 244, 236, 220 },
	windowTransparency = 0.08,
	sidebarTransparency = 0.2,
	contentTransparency = 0.4,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Solstice = makeTheme({
	window = { 3, 21, 29 },
	sidebar = { 7, 32, 42 },
	content = { 5, 24, 33 },
	input = { 15, 47, 58 },
	popup = { 7, 29, 38 },
	primary = { 242, 98, 64 },
	secondary = { 106, 46, 42 },
	accent = { 255, 146, 104 },
	text = { 248, 243, 236 },
	muted = { 158, 180, 180 },
	control = { 255, 235, 222 },
	contrast = { 68, 204, 214 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.24,
	contentTransparency = 0.42,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Belladonna = makeTheme({
	window = { 15, 7, 27 },
	sidebar = { 26, 14, 44 },
	content = { 18, 9, 31 },
	input = { 38, 21, 58 },
	popup = { 21, 11, 35 },
	primary = { 140, 214, 62 },
	secondary = { 56, 84, 36 },
	accent = { 200, 250, 104 },
	text = { 246, 249, 235 },
	muted = { 172, 184, 160 },
	control = { 240, 250, 226 },
	contrast = { 234, 104, 216 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.22,
	contentTransparency = 0.42,
	sectionOpacity = 0.78,
})

ThemeDefinitions.Vapor = makeTheme({
	window = { 7, 7, 9 },
	sidebar = { 15, 15, 18 },
	content = { 10, 10, 12 },
	input = { 23, 23, 27 },
	popup = { 12, 12, 15 },
	primary = { 0, 196, 255 },
	secondary = { 18, 52, 104 },
	accent = { 70, 132, 255 },
	text = { 242, 246, 254 },
	muted = { 156, 162, 176 },
	control = { 238, 244, 255 },
	contrast = { 128, 236, 255 },
	neutralSurfaces = true,
	windowTransparency = 0.06,
	sidebarTransparency = 0.45,
	contentTransparency = 0.02,
	sectionOpacity = 0.86,
	popupTransparency = 0.02,
})

ThemeDefinitions.Mica = makeTheme({
	window = { 243, 243, 246 },
	sidebar = { 234, 233, 238 },
	content = { 249, 249, 251 },
	input = { 233, 232, 238 },
	popup = { 251, 251, 253 },
	primary = { 92, 72, 156 },
	secondary = { 212, 202, 228 },
	accent = { 118, 90, 192 },
	text = { 25, 23, 32 },
	muted = { 92, 88, 102 },
	control = { 62, 52, 88 },
	activeTab = { 224, 215, 240 },
	contrast = { 0, 106, 106 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.46,
	contentTransparency = 0.06,
	sectionOpacity = 0.54,
	inputTransparency = 0.05,
	activeTabTransparency = 0.86,
	strokeTransparency = 0.82,
})

-- Celadon: pale sage ceramic light with forest greens and a copper contrast.
ThemeDefinitions.Celadon = makeTheme({
	window = { 223, 235, 226 },
	sidebar = { 210, 227, 213 },
	content = { 230, 240, 231 },
	input = { 200, 220, 204 },
	popup = { 227, 239, 229 },
	primary = { 51, 111, 85 },
	secondary = { 173, 206, 183 },
	accent = { 92, 158, 124 },
	text = { 24, 42, 32 },
	muted = { 79, 104, 86 },
	control = { 43, 70, 54 },
	activeTab = { 196, 224, 204 },
	contrast = { 196, 111, 64 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.5,
	contentTransparency = 0.04,
	sectionOpacity = 0.5,
	activeTabTransparency = 0.86,
})

-- Loden: midnight navy with ember-orange component cards and golden accents.
ThemeDefinitions.Loden = makeTheme({
	window = { 6, 16, 46 },
	sidebar = { 4, 20, 62 },
	content = { 5, 17, 50 },
	input = { 8, 26, 68 },
	popup = { 6, 20, 55 },
	primary = { 255, 122, 28 },
	secondary = { 146, 58, 23 },
	accent = { 255, 188, 72 },
	text = { 247, 241, 231 },
	muted = { 158, 170, 191 },
	control = { 255, 228, 177 },
	component = { 202, 90, 28 },
	componentTransparency = 0.64,
	contrast = { 96, 178, 255 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.2,
	contentTransparency = 0.42,
	sectionOpacity = 0.78,
	inputTransparency = 0.12,
})

ThemeDefinitions.Cobalt = makeTheme({
	window = { 20, 22, 38 },
	sidebar = { 27, 30, 52 },
	content = { 22, 25, 43 },
	input = { 36, 42, 72 },
	popup = { 25, 28, 48 },
	primary = { 122, 162, 247 },
	secondary = { 61, 89, 161 },
	accent = { 187, 154, 247 },
	text = { 192, 202, 245 },
	muted = { 132, 146, 190 },
	control = { 205, 214, 250 },
	contrast = { 255, 158, 100 },
	windowTransparency = 0.14,
	sidebarTransparency = 0.64,
	contentTransparency = 0.06,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Mirage = makeTheme({
	window = { 29, 26, 45 },
	sidebar = { 38, 32, 58 },
	content = { 31, 27, 48 },
	input = { 52, 42, 78 },
	popup = { 35, 30, 53 },
	primary = { 54, 249, 246 },
	secondary = { 176, 132, 235 },
	accent = { 255, 126, 219 },
	text = { 246, 238, 255 },
	muted = { 164, 148, 198 },
	control = { 255, 238, 250 },
	contrast = { 254, 222, 93 },
	windowTransparency = 0.16,
	sidebarTransparency = 0.24,
	contentTransparency = 0.46,
	sectionOpacity = 0.78,
	inputTransparency = 0.1,
	activeTabTransparency = 0.82,
})

ThemeDefinitions.Juniper = makeTheme({
	window = { 15, 27, 23 },
	sidebar = { 21, 38, 32 },
	content = { 17, 31, 26 },
	input = { 28, 50, 42 },
	popup = { 19, 34, 29 },
	primary = { 45, 213, 183 },
	secondary = { 58, 112, 86 },
	accent = { 140, 211, 203 },
	text = { 205, 210, 178 },
	muted = { 132, 152, 137 },
	control = { 222, 224, 190 },
	contrast = { 210, 104, 156 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.62,
	contentTransparency = 0.04,
	sectionOpacity = 0.82,
})

ThemeDefinitions.Harbor = makeTheme({
	window = { 31, 41, 49 },
	sidebar = { 38, 50, 59 },
	content = { 33, 43, 51 },
	input = { 50, 64, 75 },
	popup = { 36, 47, 56 },
	primary = { 130, 170, 255 },
	secondary = { 68, 96, 122 },
	accent = { 137, 221, 255 },
	text = { 232, 246, 252 },
	muted = { 138, 160, 174 },
	control = { 226, 240, 248 },
	contrast = { 240, 113, 120 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.46,
	contentTransparency = 0.36,
	sectionOpacity = 0.74,
})

-- Lichen: deep blue with honey-amber accents and orange component cards.
ThemeDefinitions.Lichen = makeTheme({
	window = { 4, 16, 46 },
	sidebar = { 5, 22, 60 },
	content = { 4, 18, 48 },
	input = { 7, 28, 68 },
	popup = { 5, 21, 54 },
	primary = { 255, 176, 48 },
	secondary = { 162, 79, 28 },
	accent = { 255, 124, 40 },
	text = { 252, 242, 228 },
	muted = { 164, 173, 190 },
	control = { 255, 233, 184 },
	component = { 190, 96, 30 },
	componentTransparency = 0.66,
	contrast = { 255, 96, 70 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.16,
	contentTransparency = 0.4,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Zinc = makeTheme({
	window = { 22, 24, 27 },
	sidebar = { 30, 33, 37 },
	content = { 24, 26, 29 },
	input = { 42, 46, 52 },
	popup = { 28, 31, 35 },
	primary = { 132, 144, 158 },
	secondary = { 70, 78, 88 },
	accent = { 196, 210, 224 },
	text = { 236, 240, 244 },
	muted = { 156, 166, 176 },
	control = { 230, 234, 240 },
	vibrance = 0.06,
	contrast = { 120, 180, 210 },
	windowTransparency = 0.12,
	sidebarTransparency = 0.58,
	contentTransparency = 0.04,
	sectionOpacity = 0.8,
})

ThemeDefinitions.Iron = makeTheme({
	window = { 26, 25, 24 },
	sidebar = { 35, 33, 31 },
	content = { 28, 27, 26 },
	input = { 48, 45, 42 },
	popup = { 32, 31, 29 },
	primary = { 138, 128, 118 },
	secondary = { 78, 72, 66 },
	accent = { 200, 186, 170 },
	text = { 240, 236, 230 },
	muted = { 166, 158, 148 },
	control = { 236, 230, 222 },
	vibrance = 0.05,
	contrast = { 214, 142, 98 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.22,
	contentTransparency = 0.44,
	sectionOpacity = 0.82,
	inputTransparency = 0.1,
})

ThemeDefinitions.Nickel = makeTheme({
	window = { 38, 38, 40 },
	sidebar = { 49, 48, 51 },
	content = { 41, 41, 44 },
	input = { 62, 61, 65 },
	popup = { 45, 44, 47 },
	primary = { 158, 158, 168 },
	secondary = { 92, 91, 100 },
	accent = { 214, 212, 220 },
	text = { 244, 242, 246 },
	muted = { 174, 171, 180 },
	control = { 240, 236, 244 },
	vibrance = 0.05,
	contrast = { 190, 168, 216 },
	windowTransparency = 0.18,
	sidebarTransparency = 0.12,
	contentTransparency = 0.52,
	sectionOpacity = 0.76,
})

ThemeDefinitions.Ink = makeTheme({
	window = { 12, 14, 20 },
	sidebar = { 18, 21, 30 },
	content = { 14, 16, 23 },
	input = { 28, 33, 46 },
	popup = { 16, 19, 27 },
	primary = { 96, 118, 168 },
	secondary = { 48, 60, 90 },
	accent = { 158, 188, 236 },
	text = { 238, 242, 250 },
	muted = { 154, 164, 186 },
	control = { 228, 236, 248 },
	vibrance = 0.08,
	contrast = { 196, 154, 112 },
	windowTransparency = 0.1,
	sidebarTransparency = 0.6,
	contentTransparency = 0.02,
	sectionOpacity = 0.84,
})

-- VS Code themes: the editor palettes run through the standard accent tint,
-- saturation lift and window wash, with near-opaque panes keeping them readable.

ThemeDefinitions.AyuLight = makeTheme({
	window = { 235, 238, 240 },
	sidebar = { 248, 249, 250 },
	content = { 252, 252, 252 },
	input = { 252, 252, 252 },
	popup = { 250, 250, 250 },
	neutral = { 235, 238, 240 },
	under = { 235, 238, 240 },
	search = { 248, 249, 250 },
	primary = { 242, 151, 24 },
	secondary = { 34, 164, 230 },
	accent = { 242, 151, 24 },
	text = { 92, 97, 102 },
	muted = { 120, 125, 130 },
	tertiary = { 173, 174, 177 },
	control = { 92, 97, 102 },
	activeTab = { 227, 231, 234 },
	stroke = { 107, 125, 143 },
	divider = { 107, 125, 143 },
	contrast = { 34, 164, 230 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.8,
	dividerTransparency = 0.76,
})

ThemeDefinitions.AyuDark = makeTheme({
	window = { 10, 19, 37 },
	sidebar = { 9, 22, 48 },
	content = { 13, 23, 44 },
	input = { 16, 28, 53 },
	popup = { 15, 26, 48 },
	neutral = { 21, 37, 68 },
	under = { 10, 19, 37 },
	search = { 16, 28, 53 },
	primary = { 230, 180, 80 },
	secondary = { 89, 194, 255 },
	accent = { 230, 180, 80 },
	text = { 191, 189, 182 },
	muted = { 127, 138, 153 },
	tertiary = { 90, 102, 115 },
	control = { 191, 189, 182 },
	activeTab = { 27, 31, 41 },
	stroke = { 27, 31, 41 },
	divider = { 27, 31, 41 },
	contrast = { 89, 194, 255 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.MonokaiLight = makeTheme({
	window = { 237, 231, 229 },
	sidebar = { 250, 244, 242 },
	content = { 250, 244, 242 },
	input = { 250, 244, 242 },
	popup = { 237, 231, 229 },
	neutral = { 211, 205, 204 },
	under = { 211, 205, 204 },
	search = { 237, 231, 229 },
	primary = { 225, 71, 117 },
	secondary = { 225, 96, 50 },
	accent = { 204, 122, 10 },
	text = { 41, 36, 42 },
	muted = { 112, 107, 110 },
	tertiary = { 145, 140, 142 },
	control = { 41, 36, 42 },
	activeTab = { 211, 205, 204 },
	stroke = { 211, 205, 204 },
	divider = { 211, 205, 204 },
	contrast = { 28, 140, 168 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.3,
	dividerTransparency = 0.25,
})

ThemeDefinitions.MonokaiDark = makeTheme({
	-- Bases are cool-shifted so the yellow accent tint lands back on
	-- Monokai Pro charcoal (#19181a/#221f22/#2d2a2e) instead of brown.
	window = { 14, 15, 24 },
	sidebar = { 9, 10, 25 },
	content = { 34, 33, 44 },
	input = { 23, 23, 38 },
	popup = { 20, 19, 31 },
	neutral = { 47, 49, 63 },
	under = { 22, 22, 38 },
	search = { 25, 25, 40 },
	primary = { 255, 97, 136 },
	secondary = { 252, 152, 103 },
	accent = { 255, 216, 102 },
	text = { 252, 252, 250 },
	muted = { 147, 146, 147 },
	tertiary = { 87, 93, 119 },
	control = { 252, 252, 250 },
	activeTab = { 64, 62, 65 },
	stroke = { 43, 45, 63 },
	divider = { 43, 45, 63 },
	contrast = { 120, 220, 232 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.OneLight = makeTheme({
	window = { 240, 240, 240 },
	sidebar = { 246, 246, 246 },
	content = { 250, 250, 250 },
	input = { 240, 240, 240 },
	popup = { 246, 246, 246 },
	neutral = { 229, 229, 230 },
	under = { 229, 229, 230 },
	search = { 240, 240, 240 },
	primary = { 64, 120, 242 },
	secondary = { 1, 132, 188 },
	accent = { 64, 120, 242 },
	text = { 56, 58, 66 },
	muted = { 105, 108, 119 },
	tertiary = { 160, 161, 167 },
	control = { 56, 58, 66 },
	activeTab = { 229, 229, 230 },
	stroke = { 211, 211, 211 },
	divider = { 211, 211, 211 },
	contrast = { 193, 132, 1 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.35,
	dividerTransparency = 0.3,
})

ThemeDefinitions.OneDark = makeTheme({
	window = { 33, 37, 43 },
	sidebar = { 33, 37, 43 },
	content = { 40, 44, 52 },
	input = { 29, 31, 35 },
	popup = { 33, 37, 43 },
	neutral = { 62, 68, 82 },
	under = { 29, 31, 35 },
	search = { 29, 31, 35 },
	primary = { 97, 175, 239 },
	secondary = { 86, 182, 194 },
	accent = { 97, 175, 239 },
	text = { 171, 178, 191 },
	muted = { 127, 132, 142 },
	tertiary = { 92, 99, 112 },
	control = { 171, 178, 191 },
	activeTab = { 62, 68, 82 },
	stroke = { 24, 26, 31 },
	divider = { 24, 26, 31 },
	contrast = { 229, 192, 123 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.CatppuccinLatte = makeTheme({
	window = { 220, 224, 232 },
	sidebar = { 230, 233, 239 },
	content = { 239, 241, 245 },
	input = { 204, 208, 218 },
	popup = { 230, 233, 239 },
	neutral = { 188, 192, 204 },
	under = { 204, 208, 218 },
	search = { 204, 208, 218 },
	primary = { 30, 102, 245 },
	secondary = { 136, 57, 239 },
	accent = { 30, 102, 245 },
	text = { 76, 79, 105 },
	muted = { 92, 95, 119 },
	tertiary = { 140, 143, 161 },
	control = { 76, 79, 105 },
	activeTab = { 188, 192, 204 },
	stroke = { 188, 192, 204 },
	divider = { 188, 192, 204 },
	contrast = { 23, 146, 153 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.35,
	dividerTransparency = 0.3,
})

ThemeDefinitions.CatppuccinMocha = makeTheme({
	window = { 17, 17, 27 },
	sidebar = { 24, 24, 37 },
	content = { 30, 30, 46 },
	input = { 49, 50, 68 },
	popup = { 24, 24, 37 },
	neutral = { 69, 71, 90 },
	under = { 49, 50, 68 },
	search = { 49, 50, 68 },
	primary = { 137, 180, 250 },
	secondary = { 203, 166, 247 },
	accent = { 137, 180, 250 },
	text = { 205, 214, 244 },
	muted = { 166, 173, 200 },
	tertiary = { 127, 132, 156 },
	control = { 205, 214, 244 },
	activeTab = { 49, 50, 68 },
	stroke = { 49, 50, 68 },
	divider = { 49, 50, 68 },
	contrast = { 148, 226, 213 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.TokyoNightLight = makeTheme({
	window = { 214, 216, 223 },
	sidebar = { 214, 216, 223 },
	content = { 230, 231, 237 },
	input = { 230, 231, 237 },
	popup = { 218, 220, 227 },
	neutral = { 193, 194, 199 },
	under = { 193, 194, 199 },
	search = { 218, 220, 227 },
	primary = { 41, 89, 170 },
	secondary = { 123, 67, 186 },
	accent = { 41, 89, 170 },
	text = { 52, 59, 88 },
	muted = { 94, 102, 132 },
	tertiary = { 112, 114, 139 },
	control = { 52, 59, 88 },
	activeTab = { 193, 194, 199 },
	stroke = { 193, 194, 199 },
	divider = { 193, 194, 199 },
	contrast = { 0, 108, 134 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.TokyoNightDark = makeTheme({
	window = { 22, 22, 30 },
	sidebar = { 22, 22, 30 },
	content = { 26, 27, 38 },
	input = { 20, 20, 27 },
	popup = { 22, 22, 30 },
	neutral = { 41, 46, 66 },
	under = { 20, 20, 27 },
	search = { 20, 20, 27 },
	primary = { 61, 89, 161 },
	secondary = { 187, 154, 247 },
	accent = { 122, 162, 247 },
	text = { 192, 202, 245 },
	muted = { 120, 124, 153 },
	tertiary = { 86, 95, 137 },
	control = { 192, 202, 245 },
	activeTab = { 41, 46, 66 },
	stroke = { 41, 46, 66 },
	divider = { 41, 46, 66 },
	contrast = { 125, 207, 255 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
})

ThemeDefinitions.GitHubLight = makeTheme({
	window = { 246, 248, 250 },
	sidebar = { 246, 248, 250 },
	content = { 255, 255, 255 },
	input = { 250, 251, 252 },
	popup = { 246, 248, 250 },
	neutral = { 225, 228, 232 },
	under = { 225, 228, 232 },
	search = { 250, 251, 252 },
	primary = { 21, 151, 57 },
	secondary = { 111, 66, 193 },
	accent = { 3, 102, 214 },
	text = { 36, 41, 46 },
	muted = { 88, 96, 105 },
	tertiary = { 106, 115, 125 },
	control = { 36, 41, 46 },
	activeTab = { 225, 228, 232 },
	stroke = { 225, 228, 232 },
	divider = { 225, 228, 232 },
	contrast = { 227, 98, 9 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.25,
	dividerTransparency = 0.2,
})

ThemeDefinitions.GitHubDark = makeTheme({
	window = { 13, 17, 23 },
	sidebar = { 22, 27, 34 },
	content = { 13, 17, 23 },
	input = { 22, 27, 34 },
	popup = { 22, 27, 34 },
	neutral = { 33, 38, 45 },
	under = { 22, 27, 34 },
	search = { 22, 27, 34 },
	primary = { 23, 111, 44 },
	secondary = { 68, 77, 86 },
	accent = { 121, 184, 255 },
	text = { 225, 228, 232 },
	muted = { 149, 157, 165 },
	tertiary = { 106, 115, 125 },
	control = { 225, 228, 232 },
	activeTab = { 33, 38, 45 },
	stroke = { 27, 31, 35 },
	divider = { 27, 31, 35 },
	contrast = { 179, 146, 240 },
	windowTransparency = 0.04,
	sidebarTransparency = 0.05,
	contentTransparency = 0.02,
	inputTransparency = 0.06,
	popupTransparency = 0.02,
	searchTransparency = 0.08,
	sectionOpacity = 0.12,
	activeTabTransparency = 0.8,
	strokeTransparency = 0.4,
	dividerTransparency = 0.35,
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

local function deriveWash(def)
	local accent = def.AccentColor or def.PrimaryColor or Color3.fromRGB(108, 140, 255)
	local base = def.WindowColor or Color3.fromRGB(20, 20, 22)
	local dark = luminance(base) < 0.4
	local tint = if def.neutralSurfaces then 0 else WASH_TINT
	local top = dark and WASH_TOP_DARK or WASH_TOP_LIGHT
	def.WindowWashTop = Color3.new(top, top, top):Lerp(accent, tint)
	def.WindowWashBottom = Color3.new(1, 1, 1):Lerp(accent, tint * 0.3)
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
	if not isTheme(def) or def.componentOverride then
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
	Graphite = "rbxassetid://78571206882561",
	Sable = "rbxassetid://115522235143965",
	Abyss = "rbxassetid://109231090161705",
	Riptide = "rbxassetid://85954609663151",
	Lazuli = "rbxassetid://70539523986472",
	Dahlia = "rbxassetid://123426667538728",
	Carmine = "rbxassetid://72605119770564",
	Saffron = "rbxassetid://137553642692779",
	Malachite = "rbxassetid://130064103528870",
	Lagoon = "rbxassetid://96626512037843",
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
	Loden = "rbxassetid://107226085836022", -- Cinder wallpaper
	Cobalt = "rbxassetid://113814270892695",
	Mirage = "rbxassetid://118999372194647",
	Juniper = "rbxassetid://78546907572724",
	Harbor = "rbxassetid://106481052621573",
	Lichen = "rbxassetid://137553642692779", -- Saffron wallpaper
	Zinc = "rbxassetid://115096750851662",
	Iron = "rbxassetid://73091855072670",
	Nickel = "rbxassetid://100463430064038",
	Ink = "rbxassetid://130405650612553",
	Alabaster = "rbxassetid://122068744051506",
	Wheat = "rbxassetid://79919740896238",
	Glacier = "rbxassetid://139815794627784",
	Blossom = "rbxassetid://86604477366669",
	Apricot = "rbxassetid://103323953441583",
	Mica = "rbxassetid://84410083508795",
	Celadon = "rbxassetid://78546907572724", -- Juniper wallpaper
	AyuLight = "rbxassetid://84120523395389", -- Cognac wallpaper
	AyuDark = "rbxassetid://130405650612553", -- Ink wallpaper
	MonokaiLight = "rbxassetid://86604477366669", -- Blossom wallpaper
	MonokaiDark = "rbxassetid://97862601821306", -- Obsidian wallpaper
	OneLight = "rbxassetid://139815794627784", -- Glacier wallpaper
	OneDark = "rbxassetid://105983713878141", -- Basalt wallpaper
	CatppuccinLatte = "rbxassetid://84410083508795", -- Mica wallpaper
	CatppuccinMocha = "rbxassetid://113814270892695", -- Cobalt wallpaper
	TokyoNightLight = "rbxassetid://106481052621573", -- Harbor wallpaper
	TokyoNightDark = "rbxassetid://109231090161705", -- Abyss wallpaper
	GitHubLight = "rbxassetid://100463430064038", -- Nickel wallpaper
	GitHubDark = "rbxassetid://115096750851662", -- Zinc wallpaper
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
