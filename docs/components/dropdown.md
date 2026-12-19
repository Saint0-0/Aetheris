# Dropdown

A borderless closed row that opens a popup of choices. Set `MaxItemsChoosable = 1` for a plain select, or leave it high for multi-select. The row repaints live with the theme, hover brightens the accent chevron only, and a click plays the same short bounce on the background surface as the Button (the label and selected-values text stay crisp and never scale), a primary colour flash on the overlay and an accent flash on the chevron, all through the Tween library.

```lua
local items = {
	{ name = "Apple", value = "apple" },
	{ name = "Banana", value = "banana" },
	{ name = "Orange", value = "orange" },
}

section:Dropdown({
	Name = "Favourite fruit",
	Items = items,
	Default = { "apple" },
	MaxItemsChoosable = 1,
	Callback = function(selected)
		if selected[1] then
			print(selected[1].name)
		end
	end,
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label for the row, also the popup title. |
| `Flag` | string | Stable config key that replaces `Name` when saving. |
| `Items` | table | Array of `{ name, value }` tables. `icon` is optional. |
| `Default` | table | Array of values to preselect. |
| `MaxItemsChoosable` | number | Selection limit. `1` makes it single-select. |
| `Callback` | function | Fires with the selection after the player confirms. |

Each item is a table, not a string: `{ name = "Apple", value = "apple" }`. Adding `icon = Aetheris.Icons.apple` puts a glyph next to it in the popup. The callback runs on confirm, not per click, so cancelling leaves everything untouched.

The callback receives an array of the same `{ name, value }` tables, in the order the player picked them. The row shows the selected names beside the label, truncated from the end when they do not fit.

The popup search field matches the Hub and DataTable search bars (30 px field, 1 px stroke, 12 px Medium input, 14 px search icon at x 11) and shows a 26 px undo-icon clear button while text is entered. Select All sits beside Clear All; when `MaxItemsChoosable` is finite it stays visible but dimmed, and clicking it raises an alert explaining that Select All is unavailable because the dropdown has a selection limit. The popup uses the shared responsive shell (61.1% width clamped to 320–368 px, height fits the content up to 480 px). Its list owns a manual scroll canvas instead of relying on `AutomaticCanvasSize`: `syncListCanvas()` mirrors the sidebar tab-list fix, setting the canvas height from the list layout's `AbsoluteContentSize.Y` plus 2 px top padding and an 8 px trailing pad, then clamping `CanvasPosition.Y` so filtering or rebuilding the items never leaves stale scroll extent. It re-syncs when the layout size, list size or children change, and at the end of `_filterItems` and `_buildItems`. In the footer, Select All and Clear sit at the left while Cancel and Confirm are pinned to the right edge in a right-aligned horizontal `UIListLayout` (7 px gap, 12 px side padding, Cancel `LayoutOrder = 1`, Confirm `LayoutOrder = 2`), the same recipe as `UINotification`.

## Methods

| Method | Description |
| --- | --- |
| `:SetValues(table, keepSelection?)` | Replace the list, optionally keeping selections that still exist. |
| `:SetValue(valueOrList, silent?)` | Select by value. Pass `true` to skip the callback. |
| `:GetSelected()` | Returns the selected `{ name, value }` entries. |
| `:SetName(string)` | Change the label. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the dropdown and its popup hookups. |

## Screenshot

![Dropdown](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Dropdowns(Closed).png)
