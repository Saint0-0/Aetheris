--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.14.1"

UIChangelog.Entries = {
	{
		Title = "A loading screen with a face",
		Description = "The loader used to leave the left half of the landscape card empty. It now carries the brand lockup there, the mark, the product name and the version, and hands that space over to the card stack when the key screen takes over.",
		Icon = "loader",
		Tint = "teal",
	},
	{
		Title = "A landscape key screen",
		Description = "The key screen is a wide card now: artwork and the brand on the left, the key controls on the right. Three differently sized cards sit over the artwork, the executor, the Discord server and the premium link, and they lift in one after another. A configured background image fades from the left edge towards the key column, and the card keeps one size from prompt to success so nothing jumps.",
		Icon = "key-round",
		Tint = "blue",
	},
	{
		Title = "The Discord card shows real numbers",
		Description = "The Discord card reads the invite first and the widget second, so a server that hides its widget still reports its member count. When neither answers it says the stats are unavailable instead of showing a broken card, and a link-only Discord config no longer asks the API for an id it does not have.",
		Icon = "layout-panel-left",
		Tint = "purple",
	},
	{
		Title = "A hairline on every panel",
		Description = "Every popup now shares one shell: the same top-to-bottom wash and a 1 px rim in the popup text colour, so a panel still reads as a panel on a dark wallpaper. The changelog, colour picker, data table, dropdown, popover and confirm prompt all match, and the loading screen's brand mark is a square accent chip with the same rim instead of a stretched icon.",
		Icon = "frame",
		Tint = "blue",
	},
	{
		Title = "A tighter scroll edge",
		Description = "The edge fade was drawn as a gradient over as much as 45% of a list, so a scrolled panel read as hazy instead of faded. It is now a fixed 14 px band at the top and bottom, painted the same way on the sidebar, dropdowns, changelog and page scrollers, so content softens only where it meets the edge.",
		Icon = "move-vertical",
		Tint = "teal",
	},
	{
		Title = "A Rayfield-shaped switch",
		Description = "Toggles are now a 50 px pill with a rounded knob instead of a thin line and a dot. The knob fills with the accent when on and carries a soft bloom, the track keeps a faint rim and a depth wash, and light themes get a pale track with a near-white knob so the switch reads at a glance. A confirm prompt hidden by a tab switch also no longer leaves the switch stuck.",
		Icon = "toggle-left",
		Tint = "green",
	},
	{
		Title = "Gradient themes",
		Description = "Every theme now paints its accent into the window wash, section panels and component surfaces instead of layering one flat tint. Sections gain a 1 px accent rim and a touch more body, so a panel reads as a panel on a dark wallpaper.",
		Icon = "paintbrush",
		Tint = "purple",
	},
	{
		Title = "A smaller colour picker",
		Description = "The colour picker opened at roughly the size of the window it floated over. It now scales to the same density as the other popups, so the square, hue bar and presets sit in a panel instead of a second window.",
		Icon = "palette",
		Tint = "blue",
	},
	{
		Title = "One scrollbar everywhere",
		Description = "Every scrolling frame now draws the same 1 px custom bar. Its thumb is clamped so it can never fill the track or run past the frame, the strip beside it scrubs while you drag, and the bar fades out when idle. The squeezed native bars are gone, including the collapsed pill list and the settings pages.",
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
