--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.16.5"

UIChangelog.Entries = {
	{
		Title = "One shared fade engine",
		Description = "Pages and windows now fade through a single shared engine. It records the opacity of each target in one pass, moves them together on one timeline and restores the recorded values exactly, covering images, strokes, gradients, text placeholders, viewports and video so nothing trails behind the window or snaps back afterwards. A matching coverage audit fails the test suite and names any opacity the engine missed, and section cards are plain frames again, without the group texture or corner wash, so their text stays crisp at any window size.",
		Icon = "sparkles",
		Tint = "blue",
	},
	{
		Title = "Glass popups with responsive sizing",
		Description = "The confirmation dialog, Changelog, dropdown, colour picker, data table, theme preview, popover and Hub filter popup now share the same glass card design. Centred popups take their size from the window, stay within fixed limits and keep their footer buttons aligned to the right. The DataTable popup is wider, fits its visible rows without empty space below them, shows chevron hints when columns overflow and no longer leaves duplicate rows behind after a rebuild.",
		Icon = "layout-template",
		Tint = "purple",
	},
	{
		Title = "Lighter surfaces and the Plugins & Scripts Hub",
		Description = "Borders and heavy background washes have been removed from component cards across the library, leaving flat, translucent surfaces that repaint cleanly with the active theme. Floating panels, including labels, paragraphs, code views, tooltips, status cards and media containers, now use one soft shadow, and the sidebar search bar shows the same shadow only while it has focus. This release also introduces the Plugins and Scripts Hub, a native catalog page available through window:Plugins that accepts inline, JSON and GitHub sources and keeps a bookmarked, favorite and recent library. Plugins install and update as saved configurations, and updating to a newer catalog version replaces the saved config with the new catalog config while same-version saves keep their edits, apply their settings when Load is pressed, UI configs always apply and support both flat UI settings and ConfigManager keys such as the theme key and dotted control names, and scripts run in memory with per-code-hash consent without being installed or saved. Cards expose at most three circular actions, the title opens item details, and quick filters cover Bookmarked, Favorites, Installed, Update available, Verified, Recently added and Recently updated. Game thumbnails on catalog cards now request a valid widescreen size, so game artwork loads without an invalid thumbnail size error, and the Hub targets games by PlaceId, matching how the library saves configs. UI Settings gains an Auto Refresh Plugins Every 10 Minutes toggle, on by default, so live Plugins pages fetch fresh catalog data every ten minutes until the user turns it off.",
		Icon = "puzzle",
		Tint = "teal",
	},
	{
		Title = "Fifty themes and key screen options",
		Description = "The built-in roster now contains 50 themes. Ten new dark palettes arrive with layered-wave wallpapers, the existing themes have been retuned for a better balance of opaque and translucent surfaces, and Loden and Lichen now pair midnight navy windows with ember-orange and honey-amber component cards using the Cinder and Saffron wallpapers. Saved custom themes are loaded before the window is built so they apply from the first frame. The landscape key and loading card has redesigned left-hand cards and untinted brand artwork, smooth dragging now applies to both the window and the card, and CreateWindow accepts a custom BrandImage and KeySystem.Background artwork.",
		Icon = "palette",
		Tint = "orange",
	},
}

return UIChangelog
