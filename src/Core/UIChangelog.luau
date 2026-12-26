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
		Title = "Closing and resizing hold up",
		Description = "Window teardown now cancels toast timers, running tweens, interaction resets and key-screen polling, and guarded task callbacks do not fire after teardown. Resizing coalesces its layout work once per frame and ignores re-entrant resize events, so dragging an edge no longer stacks events or throws. The bundled Locale helper was removed, so library copy is English only.",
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
		Title = "Collapsible sections, search across tabs and theme cards",
		Description = "Sections with a title fold from their header with an animated chevron. Pass Collapsible or Collapsed to change the default, and call SetCollapsed, Collapse, Expand, ToggleCollapsed or IsCollapsed from code. The sidebar search now filters every tab in the active scope, the main tabs and settings pages each keep their own query while you swap between them, and a collapsed section opens while a query matches its rows. Theme cards in the Themes page keep the wallpaper preview behind a bottom fade, with a clearer border, active ring and hover lift.",
		Icon = "search",
		Tint = "purple",
	},
	{
		Title = "Redesigned toast, slider, theme preview and key screen",
		Description = "Toasts use a split layout with an accent progress bar, the slider keeps its spinning glow while you drag it, and the theme preview popup is centred and larger with roomier spacing. The key and loading cards have stronger info cards, clearer spacing and a centred splash title with a version pill under it. Every component, card and popup repaints on a live theme switch.",
		Icon = "layout-template",
		Tint = "orange",
	},
	{
		Title = "Premium mode and lockable components",
		Description = "KeySystem.Premium can run an optional Init step during loading and a Check(key) after a key is accepted, with verdicts cached for the session; window:IsPremium() reports the result. Components, tabs and settings pages marked Premium = true follow window:IsPremiumMode() and window:SetPremiumMode(enabled), and every component and tab can also be locked with Lock, Unlock, IsLocked and LockReason. These locks are presentation conveniences, never access control: the client owns the UI and can flip them, so check window:IsPremium() inside callbacks for anything that matters.",
		Icon = "shield-check",
		Tint = "yellow",
	},
}

return UIChangelog
