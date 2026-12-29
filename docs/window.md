# Window

The window is the frame everything else lives in: title bar, sidebar, tabs, the settings gear, and the minimize pill.

```lua
local window = Aetheris:CreateWindow({
	Title = "My Script",
	Theme = "Basalt",
	MinimizeKey = "LeftControl",
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | Shown in the title bar. |
| `BrandImage` | string or number | Artwork used for the sidebar tile, key card marks and theme preview logo. Must be an Image asset id (not a Decal id). The loading/key card draws it untinted (white). Defaults to the Aetheris logo. |
| `Theme` | string | Starting theme name. `"Default"` uses the launch theme. |
| `MinimizeKey` | string | Key that hides and restores the window. Defaults to `M`. |
| `Tags` | table | Up to three pills under the title. See [Tags](window/tags.md). |
| `SettingsPages` | table | Custom pages for the settings window. See [Settings Pages](window/settings-pages.md). |
| `DefaultSettingsPage` | string | Page the settings window opens on. |
| `AnimationStyle` | string | `"Smooth"` (default) or `"Snappy"`. Picks the minimize/restore, layout reset and close fade timing. |
| `DragStyle` | string | `"Smooth"` eases the window and the loading/key card behind the pointer; `"Instant"` (default) snaps to it. |
| `DisplayOrder` | number | Z-order of the gui. |
| `Parent` | Instance | Put the gui somewhere specific instead of the default. |
| `ScreenGuiName` | string | Name of the ScreenGui when not in secure mode. |
| `IgnoreGuiInset` | boolean | Let the window sit under the topbar. |
| `AETHERIS_SECUREMODE` | boolean | Parent through `gethui` and rename to UUIDs. |
| `KeySystem` | table | Gate the window behind a key. See [Key System](key-system.md). |
| `Version` | string | Version for the script's own changelog. |
| `Changelog` | table | Array of `{ Title, Description, Icon, Tint }` entries. |

A saved setting always beats the value you pass here: if the player changed the theme or minimize key in the settings window, that wins on the next launch.

## Methods

| Method | Description |
| --- | --- |
| `:Tab(name, icon, opts)` | Add a sidebar page. Returns the tab. `opts` can set `Active`, `Locked` and `LockReason`. |
| `:Plugins(name, icon, opts)` | Add a full-width Plugins & Scripts catalog page. Returns its controller. See [Plugins & Scripts Hub](hub.md). |
| `:Divider()` | Separator between tabs. |
| `:SetTitle(string)` | Change the title text. |
| `:SetTheme(string, silent?)` | Repaint everything to another theme. Pass `true` to skip the switch sound. |
| `:SetFont(asset)` | Swap the font family. |
| `:SetCompact(bool)` | Collapse the sidebar into the pill row. |
| `:SetPillPosition(...)` | Move the minimized pill. |
| `:ToggleMinimize()` | Minimize or restore. |
| `:Toast(settings)` | Short self-dismissing message. |
| `:Alert(settings)` | Alert-style notification. |
| `:Error(settings)` | Error-style notification. |
| `:UINotification(settings)` | Modal confirm/cancel dialog. |
| `:DropdownPopUp(id, settings)` | Open a dropdown popup directly. |
| `:ColorPickerPopUp(id, settings)` | Open a picker popup directly. |
| `:HidePopups()` | Close any open popup. |
| `:NavigateTo(name)` | Open a settings page, then a sidebar tab, by name. Locked tabs are skipped. |
| `:IsPremium()` | `true` when the accepted key passed `KeySystem.Premium.Check`. |
| `:IsPremiumMode()` | Whether the client premium locks are open. Starts as `:IsPremium()`. |
| `:SetPremiumMode(enabled)` | Lock or unlock every section and component marked `Premium = true`. Returns the new state, or `false` when turning it on without a verified premium key. |
| `:CopyToClipboard(text, label)` | Copy text and show a toast. Returns whether it worked. |
| `:OnDestroy(callback)` | Run something when the window is destroyed, before its tabs and state are torn down. |
| `:Close()` | Close the window from code. Same as `:Destroy()`. |
| `:Destroy()` | Tear the window down. |

## Premium mode

`window:IsPremium()` reports whether the accepted key passed `KeySystem.Premium.Check`. The window only accepts an opaque grant issued by the key screen for that result, so `SetPremiumMode(true)` returns `false` unless the key actually passed; turning premium mode off is always allowed. `window:IsPremiumMode()` starts equal to `:IsPremium()`, and `window:SetPremiumMode(enabled)` locks or unlocks every section and component that has `Premium = true`. Locked sections cover their card with a centred badge, locked components dim and ignore pointer input, and callbacks stay quiet while locked. Locking an item also cancels interactions in progress. Manual `Locked` locks on tabs and settings pages still work: locked tabs cannot be selected, `NavigateTo` skips them, and if the active tab gets manually locked the window switches to an unlocked one. A locked tab or settings page also locks its sections and rows.

These locks are convenience only. The client owns the UI and can undo them, and key checks run on the client, so check `window:IsPremium()` inside your callbacks and enforce anything real on the server. See [Locking](components.md#locking).

## Plugins & Scripts Hub

`window:Plugins` is the shortcut for a full-width catalog page. It returns a page controller with `Plugin`, `Script`, `AddSource`, `Refresh` and the rest of the Hub API:

```lua
local page = window:Plugins("Plugins", Aetheris.Icons.plug, {
	Title = "Plugins & Scripts",
	Sources = {
		{ Id = "my-catalog", Type = "json", Url = "https://example.com/catalog.json" },
	},
})
```

The full options, item definition and source format live in [Plugins & Scripts Hub](hub.md).

## Changelog

Two changelogs share one popup. `Version` and `Changelog` are the script's own release notes: they open once per version string, then stay quiet until that string changes. Aetheris keeps its own list in the same popup, keyed on the library version, and `Settings > Actions > Aetheris Changelog` re-opens it; `window.AetherisChangelog:Show()` does the same from code, while `window.Changelog:Show()` re-opens the script's list.

Entries take an optional `Icon` (any key from [Icons](utilities/icons.md)) and `Tint` (`blue`, `purple`, `teal`, `orange`, `red`, `yellow`). Without a tint, entries cycle through the palette in order.

```lua
local window = Aetheris:CreateWindow({
	Title = "My Script",
	Version = "2.1.0",
	Changelog = {
		{ Title = "Faster startup", Description = "Cached theme lookups shave a frame off the first paint.", Tint = "blue" },
		{ Title = "New configs page", Description = "Save, load and overwrite presets without leaving Settings.", Icon = "save" },
	},
})
```

## Notifications in one line each

```lua
window:Toast({ Title = "Saved", Duration = 4 })
window:Alert({ Title = "Heads up", Description = "Key expires soon." })
window:Error({ Title = "Request failed", Description = "Bad response from the API." })
window:UINotification({
	Title = "Delete config?",
	Description = "This cannot be undone.",
	OnConfirm = function() end,
	OnCancel = function() end,
})
```

Toasts stack in the corner and dismiss themselves. `UINotification` blocks until the player picks one. Full options live in [Notifications](window/notifications.md).

## Layout

The window drags, resizes and maximizes from its edges. Corner resizing retargets a short 0.08 s ease toward the latest pointer position, so the frame follows smoothly while the clamp applies on every move. Heavy layout waits until the resize settles, then flushes once; linked text still re-wraps live without disappearing while you drag. The search box filters only the page on screen as you type, showing and hiding matching rows instantly with no fade tweens. Switching tabs clears the page you leave and applies the same query to the tab you open, so each page filters on its own content without cross-page boards or result summaries. The search panel fades in with a floating halo shadow while the box is focused and fades back out when it loses focus. A collapsed section opens automatically while a query matches its rows, then folds back when the query is cleared. Selecting a sidebar tab plays a short bounce on the tab base while the label and icon keep their size.

Compact mode has three choices on the UI Settings page: **Auto** (default), **Always** and **Never**. In Auto the sidebar collapses when the window narrows under 672 px and expands again past 712 px, rechecked while you drag as well as at startup so the layout switches mid-resize. `SetCompact(true)` switches the sidebar into the pill row of tabs, which is the mobile-friendly view. The sidebar tab list sizes its scroll canvas from the tab layout's measured content with 8 px of trailing padding (vertical in expanded mode, horizontal in compact mode after the compact left pad), coalesced once per frame, so scrolling stops just past the last tab instead of overshooting when tabs, modes or window sizes change. Everything repaints live on `SetTheme`. Viewport orbit and carousel progress loops stop while their page is hidden or the window is minimized, and graph redraws wait until the page is visible again.

Tabs and sections are covered in [Core Concepts](core-concepts.md).

## Screenshot

![Window](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Main%20UI.png)
