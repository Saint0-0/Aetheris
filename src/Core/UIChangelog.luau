--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.18.4"

UIChangelog.Entries = {
	{
		Title = "VS Code themes",
		Description = "Twelve vibrant light and dark themes and Celadon join the roster.",
		Icon = "palette",
		Tint = "blue",
	},
	{
		Title = "Sections and search",
		Description = "Foldable section headers, per-page search and reworked theme cards.",
		Icon = "search",
		Tint = "purple",
	},
	{
		Title = "Toasts, key screen and slider",
		Description = "Glass toasts, a redesigned key screen, the classic slider and live theme repaints.",
		Icon = "layout-template",
		Tint = "orange",
	},
	{
		Title = "Locks, configs and resizing",
		Description = "Lockable and premium parts, config callbacks fixed, eased resizing and live link wrapping.",
		Icon = "shield-check",
		Tint = "yellow",
	},
}

return UIChangelog
