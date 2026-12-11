--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.15.0"

UIChangelog.Entries = {
	{
		Title = "Dark themes, lifted",
		Description = "Dark themes sat close to black, which made every border look drawn on. Each one now sits in a mid-dark range that keeps its own hue, and the borders on components, sections and notifications are quieter to match.",
		Icon = "moon",
		Tint = "blue",
	},
	{
		Title = "Sections fade in one piece",
		Description = "A section fades as a single surface now, so switching tabs or minimizing takes the whole card out together instead of walking through every child. Sliders, radio buttons, steppers and images keep their state behind the group, which is what stopped them snapping back after a restore. Dragging the window also keeps its shadow now, with only the blur tightening.",
		Icon = "layers",
		Tint = "purple",
	},
	{
		Title = "The line switch returns",
		Description = "The toggle is the thin line and round dot again, and this time it is built without a border. The track lights in the accent when on, the dot slides past both ends, it grows under the pointer and dips when pressed, and a soft bloom replaces the outline. Popups no longer draw a rim, and the scroll edge fade and its setting are gone.",
		Icon = "toggle-left",
		Tint = "teal",
	},
}

return UIChangelog
