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

-- Only the current release is listed; the popup is a release note, not an
-- archive, so older versions are dropped once their entries ship.
UIChangelog.Entries = {
	{
		Title = "Soft-edge aurora and popup cue",
		Description = "The window aurora now reaches zero alpha before the shell's rounded edge, so the glow blends into the frame instead of ending on a visible inset line, and its drifting cores stay inside the 12px corner. Popover now plays the shared popup cue when it opens.",
		Icon = "sparkles",
		Tint = "teal",
	},
	{
		Title = "Thirty-six-theme overhaul",
		Description = "The native roster is rebuilt around ten neutrals, twelve vibrant darks, five warm darks, four transparency studies and five lights. Basalt is the new default, every theme has a fresh name and description, and the gallery follows the new groups. Onyx and Graphite add proper near-black variations, Umbra a violet noir, Cinder a smoked amber, Sable a black champagne and Verdant an emerald noir.",
		Icon = "palette",
		Tint = "purple",
	},
	{
		Title = "Palette-matched wallpapers",
		Description = "Every theme ships a 3840x2160 photographic wallpaper. Thirty-one free-license Pexels picks and five friend-made pieces (Sable and Alabaster share one) are assigned by dominant colour and depth instead of theme name, so each palette gets art that belongs to it. The Studio fallback registry keeps only the friend-made pieces for Graphite, Sable, Carmine, Alabaster, Blossom and Lucent.",
		Icon = "wallpaper",
		Tint = "teal",
	},
	{
		Title = "Tinted surfaces and visible toggles",
		Description = "Component cards blend each theme's surface toward its accent instead of washing white, so dark themes keep their colour. Toggle-off now uses a contrast-aware neutral mixed with the accent, so the thumb, track and stroke stay visible on every surface. Popover rims now fade with the card instead of popping out on close.",
		Icon = "sliders-horizontal",
		Tint = "blue",
	},
	{
		Title = "Transparency studies",
		Description = "Mist clears the content area, Haze clears the sidebar, Lucent clears both and Plinth stays fully opaque, giving each transparency style a dedicated theme to compare side by side.",
		Icon = "layers",
		Tint = "orange",
	},
	{
		Title = "Data Table action capacity",
		Description = "Rows now render four action buttons by default and up to eight with MaxActions; extra entries are dropped once with a warning that names the table. ActionWidth and MinColumnWidth keep buttons legible, and the popup body scrolls on both axes instead of crushing columns.",
		Icon = "table",
		Tint = "teal",
	},
	{
		Title = "Incremental Data Table updates",
		Description = "UpdateRow, SetRowColor and SetSelected now patch only the affected live rows, SetRows diffs by id and reuses every frame, and identical data is a no-op. Search debounces at 0.12s over pooled rows, sorting reuses frames, scroll survives updates, and GetDebugStats reports row and column-bar creation counts.",
		Icon = "zap",
		Tint = "blue",
	},
	{
		Title = "Cached table sorting",
		Description = "DataTable decorates sort keys once per content version and caches the ordered rows for each key and direction, so flipping a sort or re-selecting a key no longer re-ranks every row. Cold sorts and sort-key changes are covered by the benchmark suite.",
		Icon = "table",
		Tint = "blue",
	},
	{
		Title = "Theme helper isolation",
		Description = "Theme helpers now sit behind a private index, so iterating the theme table only yields theme definitions. Contrast and notification colour lookups are guarded during palette post-processing, fixing the 'attempt to index function' errors that could appear while switching themes.",
		Icon = "palette",
		Tint = "purple",
	},
	{
		Title = "Layered aurora and faster search",
		Description = "The window and key-screen aurora now stack four tinted glow images at different sizes and transparencies for a softer falloff. DataTable search builds a lowercased display index once per content change, so debounced filtering no longer reformats every cell on each keystroke, and a filter swap rebinds pooled rows in place with cached display text and colours.",
		Icon = "sparkles",
		Tint = "teal",
	},
	{
		Title = "Popover menus",
		Description = "window:Popover(settings) opens a small non-modal menu anchored to a point, a GuiObject or a world position. It flips and clamps at screen edges, follows a moving anchor, closes on an outside click or Escape, and follows the active theme. One is open at a time and the window takes it down when hidden.",
		Icon = "layers",
		Tint = "purple",
	},
	{
		Title = "Popover scale and startup fixes",
		Description = "Popovers now follow the UI Scale setting, including live changes, so the card and its text stay matched to the window. The demo no longer waits for the character before building, and key-screen asset preloads cap at 1.5 seconds so a cold cache cannot hold the UI back.",
		Icon = "zap",
		Tint = "orange",
	},
	{
		Title = "UI performance pass",
		Description = "Idle render loops stop off-page: graphs, carousels, viewport spin and stepper hovers sleep and wake with page awareness. Graphs decimate by width, the odometer uses two-label reels, toasts and dropdowns reuse their connections, and window resize, drag, search and fade paths were audited for wasted work.",
		Icon = "gauge",
		Tint = "orange",
	},
	{
		Title = "Key system refresh",
		Description = "The key card gains saved-key chips with inline removal, a paste button, a full-width Discord card with live member stats refreshed every minute, a compact history card and a two-step saved-key clear. The Platoboost host is cached across sessions and re-probed when a request fails.",
		Icon = "key-round",
		Tint = "teal",
	},
	{
		Title = "Stable config keys",
		Description = "Every configurable component accepts Flag, a stable key that replaces its display name in saved configs. Renaming or translating a label no longer orphans saved values, and loading older files still falls back to the previous name-based key.",
		Icon = "sliders-horizontal",
		Tint = "blue",
	},
	{
		Title = "Fade and theme fixes",
		Description = "Search transitions now use the window fade and restore matching components without flashes, first visits fade in instead of popping, page dimming captures a clean base, and Stepper, Toggle, Slider, key screen and popup surfaces restamp correctly after a theme switch. Slider and ProgressBar track shadows no longer darken the track while a page fades.",
		Icon = "sparkles",
		Tint = "yellow",
	},
}

return UIChangelog
