--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.18.5"

UIChangelog.Entries = {
	{
		Title = "Panda key checks",
		Description = "Panda Auth retries transient failures, loads over any executor HTTP API and keeps its key link available.",
		Icon = "key-round",
		Tint = "blue",
	},
	{
		Title = "Key screen background",
		Description = "A background now sits on CreateWindow itself, and loading art is centred and fitted in the card.",
		Icon = "layout-template",
		Tint = "purple",
	},
	{
		Title = "Cleaner loading ring",
		Description = "The loading ring is a thin rotating outline with the brand artwork removed from its centre.",
		Icon = "refresh-cw",
		Tint = "teal",
	},
	{
		Title = "Aligned controls",
		Description = "Slider readouts and progress titles line up with their rows instead of floating above them.",
		Icon = "sliders-horizontal",
		Tint = "orange",
	},
}

return UIChangelog
