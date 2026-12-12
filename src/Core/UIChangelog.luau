--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.16.0"

UIChangelog.Entries = {
	{
		Title = "One fade engine",
		Description = "Every page and window fade now runs through a single engine: one pass captures the opacity of each target, one timeline moves them all together, and the captured values restore exactly. Images, strokes, gradients, text placeholders, viewports and video are included, so nothing trails behind the window or snaps back after a restore.",
		Icon = "sparkles",
		Tint = "blue",
	},
	{
		Title = "Sections are frames again",
		Description = "Section cards are plain frames now: no group texture and no corner gradient wash, so their text stays crisp at any window size and every card reads as one flat surface. The fade engine captures each child directly, which is what makes that safe.",
		Icon = "layers",
		Tint = "purple",
	},
	{
		Title = "Missed opacity is now a test failure",
		Description = "A coverage audit walks the same tree and names any opacity the engine did not pick up. The fade test reports it, so a new image, stroke or gradient that forgets to fade shows up as a FAIL with its full name instead of going unnoticed.",
		Icon = "scan",
		Tint = "teal",
	},
}

return UIChangelog
