# Popover

A small, non-modal menu that hangs off a point, a GUI element or a world position. Use it for quick actions that shouldn't block the window: context menus, row shortcuts, "more" buttons.

```lua
local popover = window:Popover({
	Title = "Quick actions",
	Anchor = section.Frame,
	Offset = Vector2.new(16, 48),
	Width = 240,
	Items = {
		{
			Label = "Refresh data",
			Description = "Reload the current page.",
			Icon = "refresh-cw",
			Callback = function()
				print("refresh")
			end,
		},
		{
			Label = "Copy invite",
			Icon = "copy",
			Callback = function()
				print("copied")
			end,
		},
		{
			Label = "Unavailable",
			Icon = "lock",
			Disabled = true,
		},
	},
	OnClose = function()
		print("popover closed")
	end,
})
```

`window:Popover()` opens the popover immediately and returns it.

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Anchor` | Vector2, GuiObject, function or table | Where the popover points. A `GuiObject` tracks its absolute position; a function is called on every frame and must return a `Vector2`; a table with `WorldPosition` tracks a `Vector3` in the world. |
| `Offset` | Vector2 | Gap between the anchor and the popover. Default `Vector2.new(8, 8)`. |
| `Width` | number | Pixel width, clamped to `180..420`. Default `240`. |
| `Title` | string | Optional heading above the items. |
| `Items` | array | The rows, described below. |
| `OnClose` | function | Called once when the popover closes. Not called when the window hides it or `HidePopups` dismisses it. |

### Items

| Key | Type | Description |
| --- | --- | --- |
| `Label` | string | Row text. Required. |
| `Description` | string | Optional second line, which makes the row taller. |
| `Icon` | string | Optional `Aetheris.Icons` key shown before the label. |
| `Disabled` | boolean | Dims the row and ignores clicks. |
| `Callback` | function | `function(item, index)`, fired after the popover closes. |

## Behaviour

* Only one popover is open at a time. Opening another closes the previous one.
* Opening plays the shared popup cue, the same sound used by notifications and the changelog.
* The popover flips above the anchor when it would run past the bottom, flips left when it would run past the right, and clamps to the screen edges.
* Clicking outside it, pressing Escape, minimizing the window, hiding the window or calling `window:HidePopups()` closes it.
* A moving anchor is followed while the popover is open. World anchors hide the popover when the point leaves the screen.
* The popover follows the active theme, including live theme switches.
* The popover follows the window's UI Scale setting, including live changes, so its card and text stay matched to the rest of the UI.
* It renders in a screen-wide layer above the window, so it can extend past the window's bounds.

## Methods

| Method | Description |
| --- | --- |
| `:Close()` | Fade out, fire `OnClose` and clean up. |
| `:Hide()` | Close without firing `OnClose`. Used by the window. |
| `:Dismiss()` | Alias for `:Close()`. |
| `:Destroy()` | Remove it immediately without callbacks. |
| `IsOpen` | Whether it is currently showing. |

The returned object also carries the popup root as `.Popup`, but you shouldn't need to touch it.

## Anchors

```lua
-- A GUI element (tracks scrolling and resizing):
window:Popover({ Anchor = someSection.Frame, Items = { ... } })

-- A screen point:
window:Popover({ Anchor = Vector2.new(400, 300), Items = { ... } })

-- A world position, e.g. an NPC's head:
window:Popover({
	Anchor = { WorldPosition = npc.Head.Position },
	Items = { ... },
})

-- A moving point, sampled every frame:
window:Popover({
	Anchor = function()
		return UserInputService:GetMouseLocation()
	end,
	Items = { ... },
})
```

Screen points are relative to the popover layer, which spans the whole screen. For a `GuiObject`, the popover uses its absolute position, so the top-left corner is the anchor; add an offset to place it beside the element.

## Theming

Popover rows use the standard popup keys:

| Key | What it drives |
| --- | --- |
| `PopupBackgroundColor` / `PopupBackgroundTransparency` | The card. |
| `PopupTextColor` / `PopupTextTransparency` | Item labels. |
| `SecondaryTextColor` / `SecondaryTextTransparency` | The title and descriptions. |
| `PopupNeutralColor` | Row hover fill. |
| `PopupShadowColor` | The drop shadow. |
| `StrokeColor` / `StrokeTransparency` | The border. |
| `AccentColor` | Item icons. |

See [Custom Themes](../theming/custom-themes.md) for the full palette.
