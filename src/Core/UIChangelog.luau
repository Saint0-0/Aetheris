--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

-- Compared against the stored UIChangeLogVersion to gate the auto-show.
UIChangelog.Version = "1.9.0"

-- Only the current release is listed; older entries are dropped once they ship.
UIChangelog.Entries = {
	{
		Title = "Themes and wallpapers",
		Description = "Aetheris now ships 36 themes across five groups: neutrals, vibrant darks, warm darks, transparency studies and lights. Each theme has a 4K wallpaper matched to its palette, with friend-made fallbacks for Graphite, Sable, Alabaster, Carmine, Blossom and Lucent. Basalt is the default, and component cards and toggles follow the new surfaces.",
		Icon = "palette",
		Tint = "purple",
	},
	{
		Title = "Aurora and fade fixes",
		Description = "The window and key-screen aurora keep their glow inside the rounded shell, and slider and progress tracks no longer flash dark during page fades. Popovers now play the shared open cue and follow the UI scale.",
		Icon = "sparkles",
		Tint = "teal",
	},
	{
		Title = "Data Table updates",
		Description = "Rows support up to eight actions, incremental updates patch only the affected rows, and sort results are cached per key and direction. Search swaps reuse pooled rows and cached cell text and colours, and the benchmark tab measures the hot paths.",
		Icon = "table",
		Tint = "blue",
	},
	{
		Title = "Performance and stability",
		Description = "Off-page render loops now sleep, theme helpers are isolated from the theme registry, config keys stay stable when labels change, and the key screen prefetches wallpapers with a capped warm-up. Popovers, fades and startup paths received smaller fixes.",
		Icon = "gauge",
		Tint = "orange",
	},
}

return UIChangelog
