--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.12.0"

UIChangelog.Entries = {
	{
		Title = "One scrollbar everywhere",
		Description = "Every scrolling frame now draws the same thin custom bar. Its thumb is clamped so it can never fill the track or run past the frame, it can be dragged, clicking the track pages towards the click, and it fades out when idle. The squeezed native bars are gone, including the collapsed pill list and the settings pages.",
		Icon = "move-vertical",
		Tint = "blue",
	},
	{
		Title = "Minimize fades the whole window",
		Description = "Hiding the window now fades every component, not just the page: data tables, radio buttons, sliders with their reset buttons, images, chevrons and section chrome all go with it, and each returns to exactly the opacity it had before. Sliders and other components also re-lay-out on minimize and restore, not only on a tab switch.",
		Icon = "minimize-2",
		Tint = "purple",
	},
	{
		Title = "Search puts everything back",
		Description = "Cancelling a search restores every paragraph, code block line and chevron it hid, and narrowed sections shrink back to their real height. Sections with no match collapse instead of leaving an empty gap.",
		Icon = "search",
		Tint = "teal",
	},
	{
		Title = "Loading screen and sizing",
		Description = "A window with no key system still shows the loading screen unless it is explicitly disabled. CreateWindow accepts a start size in pixels or UDim2, and a start size larger than the screen is clamped, so a desktop-sized window still fits on a phone.",
		Icon = "loader",
		Tint = "orange",
	},
	{
		Title = "Smoother drag and resize",
		Description = "Dragging and resizing now write once per frame instead of on every input event, and the window shadow is parked while moving, which removes the stutter on integrated graphics. Carousel also accepts local image files, and images no longer wait for a file API before they load.",
		Icon = "move",
		Tint = "yellow",
	},
	{
		Title = "New themes and fixes",
		Description = "Aetheris now ships 40 themes, adding Solstice, Belladonna, Mica and Vapor with matching 4K art. This release also fixes page bleed on heavy tabs, wallpaper visibility persistence, popovers while minimized, DataTable scrolling and shadow fades, explicit theme second hues being ignored, config auto-loading, and controls staying pressed or mid-flash after a quick minimize.",
		Icon = "palette",
		Tint = "blue",
	},
}

return UIChangelog
