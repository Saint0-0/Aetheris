--[[
	Aetheris/Core/UIChangelog.luau

	Library release notes shown once per version, separate from the
	script-provided Changelog. Bump Version whenever entries ship.
	License: MPL-2.0 - https://mozilla.org/MPL/2.0/
	Copyright (c) 2026 Saint0-0
]]

local UIChangelog = {}

UIChangelog.Version = "1.17.0"

UIChangelog.Entries = {
	{
		Title = "Closing, resizing and compact mode hold up",
		Description = "Window teardown cancels toast timers, running tweens, interaction resets and key-screen polling, and guarded task callbacks do not fire after teardown. Dragging and resizing write the frame size at most once per rendered frame, compact mode rechecks its threshold during a resize, and hidden pages pause their viewport, carousel and graph loops. The sidebar tab list sizes itself after its layout settles instead of re-entering on every size change. Key screens resolve once on a plain flag instead of a cyclic table. The bundled Locale helper was removed, so library copy is English only.",
		Icon = "sparkles",
		Tint = "blue",
	},
	{
		Title = "One icon provider with an offline fallback",
		Description = "Icons now resolve through Aetheris.IconProvider. It tries Molto's Fluent provider once in the background when the executor allows it, caches every lookup and falls back to the bundled Lucide catalogue and embedded essentials, so shell and popup icons still draw in Studio, offline or without executor functions. Aetheris.Icons remains as the flat local table.",
		Icon = "boxes",
		Tint = "teal",
	},
	{
		Title = "Collapsible sections, page search and theme cards",
		Description = "Sections with a title fold from the header: rows clip while the body collapses, the chevron turns, and Collapsible, Collapsed, SetCollapsed, Collapse, Expand, ToggleCollapsed and IsCollapsed work from code. Search filters only the page on screen; switching tabs clears the page you leave and applies the same query to the tab you open, and clearing the box restores sections, components and highlighted labels. Matching rows show and hide instantly instead of fading. A collapsed section opens while a query matches its rows. Theme cards keep the wallpaper preview behind a bottom fade with a chip border, active ring and hover lift.",
		Icon = "search",
		Tint = "purple",
	},
	{
		Title = "Redesigned toast, theme preview and key screen, classic slider",
		Description = "Toasts are glass cards with a corner accent wash, soft shadow, tinted icon tile and timer bar; action buttons keep their compact 60x20 rounded shape and fill, borrowing Button's hover, press bounce and click flash. The slider keeps its classic row: title on the left, value field, percentage label and spinning reset button at the top right, and a centred 4 px track with a 35x15 accent handle that grows while held and carries the spinning wallpaper sheen. Selecting a sidebar tab bounces the tab base while the label and icon keep their size. Paragraph and Video share the same soft halo shadow recipe. The theme preview popup is centred with more room, and the key and loading cards are more opaque and borderless with a centred splash title and version pill. Every component, card and popup repaints on a live theme switch.",
		Icon = "layout-template",
		Tint = "orange",
	},
	{
		Title = "Premium mode and lockable components",
		Description = "KeySystem.Premium can run an optional Init step during loading and a Check(key) after a key is accepted, with verdicts cached for the session unless Premium.TTL is set. window:IsPremium() reports the result, and the window only accepts a key-screen grant for it, so SetPremiumMode(true) returns false without it. Sections and individual components marked Premium = true follow window:IsPremiumMode() and window:SetPremiumMode(enabled), and sections, components, tabs and settings pages can be locked manually through Locked, LockReason, Lock, Unlock, IsLocked and LockReason. A locked tab, settings page, section or radio group locks everything under it too: a section paints one scrim, callbacks stay quiet while programmatic setters still update values, and locking cancels interactions in progress. Lock overlays copy the target's corner radius, and their badge uses the same glass shell and golden 35 degree corner gradient as popups, with no UIStroke. Tabs stay manual-lock only; premium marks no longer lock whole pages. These locks are presentation conveniences, never access control: the client owns the UI and can flip them, so check window:IsPremium() inside callbacks for anything that matters.",
		Icon = "shield-check",
		Tint = "yellow",
	},
}

return UIChangelog
