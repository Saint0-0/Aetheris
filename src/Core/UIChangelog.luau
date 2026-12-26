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
		Description = "Window teardown cancels toast timers, running tweens, interaction resets and key-screen polling, and guarded task callbacks do not fire after teardown. Resizing coalesces its layout work once per frame, the sidebar tab list sizes itself after its layout settles instead of re-entering on every size change, and dragging back above the compact threshold restores the expanded sidebar. Key screens resolve once on a plain flag instead of a cyclic table. The bundled Locale helper was removed, so library copy is English only.",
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
		Title = "Collapsible sections, search across pages and theme cards",
		Description = "Sections with a title fold from the header: rows clip while the body collapses, the chevron turns, and Collapsible, Collapsed, SetCollapsed, Collapse, Expand, ToggleCollapsed and IsCollapsed work from code. The search box now filters every tab, or every settings page, in the active scope; matches from other pages show on the current page in an 'Also found on other pages' board with highlighted labels while the page header summarizes the count. A collapsed section opens while a query matches its rows. Theme cards keep the wallpaper preview behind a bottom fade with a chip border, active ring and hover lift.",
		Icon = "search",
		Tint = "purple",
	},
	{
		Title = "Redesigned toast, slider, theme preview and key screen",
		Description = "Toasts are glass cards with a corner accent wash, soft shadow, tinted icon tile, timer bar and Button-style action pills that dim on hover, bounce on press and flash before closing. The slider follows the Rayfield row: title and bare value readout on the left, a pill track with the spinning wallpaper sheen and a glowing handle on the right, and a stacked layout under 300 px. The theme preview popup is centred with more room, and the key and loading cards are more opaque and borderless with a centred splash title and version pill. Every component, card and popup repaints on a live theme switch.",
		Icon = "layout-template",
		Tint = "orange",
	},
	{
		Title = "Premium mode and lockable components",
		Description = "KeySystem.Premium can run an optional Init step during loading and a Check(key) after a key is accepted, with verdicts cached for the session; window:IsPremium() reports the result. Components, tabs, settings pages and the Plugins page marked Premium = true follow window:IsPremiumMode() and window:SetPremiumMode(enabled), and components, tabs, Plugins pages and settings pages can be locked through Locked, LockReason, Lock, Unlock, IsLocked and LockReason. These locks are presentation conveniences, never access control: the client owns the UI and can flip them, so check window:IsPremium() inside callbacks for anything that matters.",
		Icon = "shield-check",
		Tint = "yellow",
	},
}

return UIChangelog
