--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.18.2"

UIChangelog.Entries = {
	{
		Title = "New Celadon theme",
		Description = "Celadon is a pale sage light theme with deep forest greens and a copper contrast. It joins the roster as the 51st built-in theme and reuses the Juniper wallpaper.",
		Icon = "palette",
		Tint = "teal",
	},
	{
		Title = "Sections, search and theme cards",
		Description = "Titled sections fold from their header, and search now filters only the page on screen. Theme cards keep the wallpaper preview behind a bottom fade, with an active ring and hover lift.",
		Icon = "search",
		Tint = "purple",
	},
	{
		Title = "Refreshed toasts, key screen and slider",
		Description = "Toasts are glass cards now, with tinted icon tiles, timer bars and compact action buttons. The theme preview and key screen were redesigned, the classic slider is back, and live theme switches repaint every component.",
		Icon = "layout-template",
		Tint = "orange",
	},
	{
		Title = "Locks, premium mode and smoother resizing",
		Description = "Sections and components can be locked or marked premium, with rounded scrims and a golden glass pill. Config loads fire callbacks again on unlocked controls. Resizing batches layout work and re-wraps linked text live, hidden pages pause their loops, and closed windows clean up timers and tweens.",
		Icon = "shield-check",
		Tint = "yellow",
	},
}

return UIChangelog
