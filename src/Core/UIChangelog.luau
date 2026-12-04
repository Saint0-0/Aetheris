--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.10.0"

UIChangelog.Entries = {
	{
		Title = "New themes and fixes",
		Description = "Aetheris now ships 40 themes, adding Solstice, Belladonna, Mica and Vapor with matching 4K art. This release also fixes page bleed on heavy tabs, wallpaper visibility persistence, popovers while minimized, DataTable scrolling and shadow fades, explicit theme second hues being ignored, config auto-loading, and controls staying pressed or mid-flash after a quick minimize.",
		Icon = "palette",
		Tint = "blue",
	},
}

return UIChangelog
