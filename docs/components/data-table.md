# Data Table

A compact borderless field card for changing records. Clicking it opens a responsive glass modal popup (61.1% of the popup layer plus 90 px wide, clamped to 410-458 px) with the rows, a search field and sortable column headers; the card itself shows the name and the current row and column counts. The card, accent icon tile, glyph, title, subtitle and chevron repaint live when the theme switches, and hover brightens only the fill and chevron opacity. Columns share the row width by weight, so they fit the card without a fixed-pixel width option.

```lua
local table = section:DataTable({
	Name = "Tracked players",
	MaxRows = 6,
	SortBy = "Score",
	SortDescending = true,
	Columns = {
		{ Key = "Name", Label = "PLAYER", Weight = 2 },
		{ Key = "Score", Label = "SCORE", Align = "right", Format = "number" },
		{ Key = "Status", Label = "STATUS", Color = function(value)
			return value == "Farming" and Color3.fromRGB(74, 200, 120) or nil
		end },
	},
	Action = {
		Label = "Kick",
		Callback = function(id, row)
			table:RemoveRow(id)
		end,
	},
})

table:SetRows({
	{ id = "alpha", Name = "Alpha", Score = 18450, Status = "Farming" },
	{ id = "bravo", Name = "Bravo", Score = 9200, Status = "Idle" },
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label on the field card and in the popup header. |
| `Columns` | table | Array of column definitions. |
| `MaxRows` | number | Rows visible before the popup body scrolls. Default `10`. |
| `RowHeight` | number | Pixel height of one popup row. Default `32`. |
| `RowGap` | number | Space between popup rows. Default `2`. |
| `ShowHeader` | boolean | Show the sortable column header in the popup. On by default. |
| `Striped` | boolean | Alternate row shading. On by default. |
| `EmptyText` | string | Text shown when there are no rows. |
| `RowColorTransparency` | number | Transparency of a colour set with `:SetRowColor`. Default `0.82`. |
| `SortBy` | string | Column key to sort by on creation. |
| `SortDescending` | boolean | Sort high to low. |
| `Action` | table | Optional per-row action button: `{ Label, Callback(id, row) }`. |
| `Actions` | table | Array of per-row buttons: `{ { Label = "Edit", Callback = function(id, row) end }, ... }`. Takes priority over `Action`; when supplied, `Action` is ignored. |
| `MaxActions` | number | Maximum buttons rendered per row. Default `4`, capped at `8`. Extra actions are dropped with a one-time warning naming the table. |
| `ActionWidth` | number | Pixel width of each action button. Default `56`, clamped to `44..80`. |
| `MinColumnWidth` | number | Minimum pixel width of a data column. Default `86`, clamped to `60..240`. The body scrolls horizontally when the weighted columns cannot fit. |
| `Selectable` | boolean | Clicking a row selects it. Off by default. |
| `SelectedColor` | Color3 | Fill for the selected row. Defaults to a subtle accent tint built from the theme. |
| `OnRowClick` | function | `function(id, row)`, fired on every row click whether `Selectable` is on or off. Action-button clicks do not fire it. |
| `OnSelectionChanged` | function | `function(id, row)`, fired only when the selected id actually changes. `id` and `row` are `nil` when the selection clears. |

The popup is a glass card (20 px corners, tinted header tile, accent divider) sized from the shared `PopupSurface.FitShell` shell then widened by 90 px: centered at 61.1% of the popup layer plus 90 px, clamped to 410-458 px wide and at most 480 px tall. The shell height is set explicitly to the header/footer chrome plus the scrolling frame's visible row area (not `AutomaticSize`, which the off-screen row canvas would inflate), up to the 480 px cap, so there is no empty space below the body; the rows fill that area up to `MaxRows` and then scroll. Its header splits title and search responsively (title 116-164 px, search 176 px), and width changes recompute the column layout and rebuild the column bar and rows cleanly without leaving old rows behind. Clicking a column label in the header bar sorts by it; clicking the active column again flips the direction. The search field sits in the header and matches the Hub/Plugins search bar (field fill with a 1 px stroke, brighter fill and stroke focus, and a clear button that appears once text is entered, drawn with an undo glyph); it filters across every column's formatted text after a short debounce. The round close button in the header, click-off and the tab switch all dismiss the popup; the body scrolls on both axes, the column bar stays synced to the horizontal position, and opening the popup plays the shared popup sound. When the columns or row actions overflow horizontally, two small circular neutral chevron hints float at the body's left and right edges: the right one shows while more content lies to the right, the left one appears once scrolled, and both hide when everything fits or the matching end is reached. Rows and sort buttons are borderless neutral pills, and action buttons are borderless pills tinted with the theme accent.

### Actions

`Action` is shorthand for a one-item `Actions` list. Both forms render right-aligned in each row using the same button style, and callbacks receive `(id, row)` exactly like `Action` always has. `Actions` renders up to `MaxActions` buttons (four by default); a missing or empty list renders none. If both options are supplied, `Actions` wins and `Action` is ignored, so a table never shows duplicate buttons. When more actions are supplied than the cap allows, the extra entries are dropped with a single warning that names the table and the dropped count. Use `:SetActions(actions)` to replace the list live and `:SetAction(action)` to go back to a single button.

Four actions fit at the default width; five need either `MaxActions = 5` or an overflow design supplied by the caller. `ActionWidth` can shrink buttons to `44` px when space is tight, and the table body scrolls horizontally rather than crushing the columns.

### Columns

| Key | Type | Description |
| --- | --- | --- |
| `Key` | string | Row field this column reads. Required. |
| `Label` | string | Header text. Defaults to the key. |
| `Weight` | number | Share of the row width. `1` is an equal share, `2` is twice the space. Default `1`. |
| `Align` | string | `"left"` (default), `"center"` or `"right"`. |
| `Format` | string or function | `"number"`, `"percent"`, `"studs"`, `"time"`, or a function that returns the cell text. |
| `Color` | Color3, string or function | Static colour, hex string, or a function `(value, row) -> Color3`. |
| `EmptyText` | string | Text for a `nil` value. Defaults to an em dash. |

Columns are weighted, never pixel-sized: every row is divided by the total weight across the popup's inner width (410-458 px shell minus 32 px of side padding). If the weighted result would fall below `MinColumnWidth`, columns keep that minimum and the body scrolls horizontally and shows the chevron scroll hints.

## Rows

Each row is a plain table with one field per column `Key`. Every row needs a stable unique identifier in `id` (or `Id`); if neither is present the library uses its position, which can change when rows are added or removed.

The popup updates incrementally. `:UpdateRow()` patches only the live row frame, `:SetRowColor()` repaints only that row, and `:SetSelected()` repaints only the old and new selection. `:SetRows()` diffs by id, reuses row frames and preserves the scroll position; identical data is a no-op. A sort-key change is the only `:UpdateRow()` case that re-sorts the table. When the popup is closed these methods update internal state only, so a background data refresh does not build rows.

### Selection

Set `Selectable = true` to let clicks select a row. Selection is keyed by the stable row id: sorting and searching never change it, clicking the already-selected row keeps it selected but still fires `OnRowClick`, and `:SetRows()` keeps the selection while that id exists and clears it otherwise. Removing the selected row (or calling `:ClearRows()`) clears the selection and fires `OnSelectionChanged(nil)`. A selected row uses `SelectedColor`; when it is cleared the row returns to its own `:SetRowColor` value, if any. Action-button clicks never select the row or fire `OnRowClick`.

```lua
local records = section:DataTable({
	Name = "Records",
	Selectable = true,
	OnRowClick = function(id, row)
		print("clicked", id, row.Name)
	end,
	OnSelectionChanged = function(id, row)
		print("selected", id, row and row.Name or "none")
	end,
	Columns = {
		{ Key = "Name", Label = "NAME", Weight = 2 },
		{ Key = "Status", Label = "STATUS" },
	},
	Actions = {
		{ Label = "Edit", Callback = function(id, row) openEditor(row) end },
		{ Label = "Delete", Callback = function(id) records:RemoveRow(id) end },
	},
})

records:SetRows({
	{ id = "alpha", Name = "Alpha", Status = "Open" },
	{ id = "bravo", Name = "Bravo", Status = "Closed" },
})

records:SetSelected("alpha")
local id, row = records:GetSelected()
```

## Methods

| Method | Description |
| --- | --- |
| `:Open()` | Open the table popup. |
| `:Close()` | Close the table popup. |
| `:SetRows(rows)` | Replace every row, reusing row frames and preserving scroll. Identical data is a no-op; duplicate identifiers keep the first row. |
| `:GetRows()` | Returns a copy of the rows. |
| `:GetRow(id)` | Returns a copy of one row, or `nil`. |
| `:AddRow(row)` | Append a row and return its identifier. |
| `:UpdateRow(id, patch)` | Merge fields into a row. Re-sorts only when the patch changes the active sort key. |
| `:RemoveRow(id)` | Delete a row. Returns whether it existed. |
| `:ClearRows()` | Remove every row. |
| `:SetRowColor(id, colour)` | Highlight one row. Pass `nil` to clear it. Repaints only that row while open. |
| `:GetRowColor(id)` | Returns that row's highlight, or `nil`. |
| `:SetSort(key, descending)` | Change the sort column. Leave `descending` off to keep the current direction. |
| `:GetSort()` | Returns the sort key and direction. |
| `:SetMaxRows(number)` | Change the visible row cap. |
| `:SetSearchQuery(text)` | Apply the popup filter immediately, bypassing the typing debounce. Returns `false` until the popup exists. |
| `:SetEmptyText(string)` | Change the empty-state text. |
| `:SetColumns(columns)` | Replace the columns and rebuild the header. |
| `:SetAction(action)` | Replace the row buttons with one action, or clear them with `nil`. |
| `:SetActions(actions)` | Replace the row buttons with a list of up to `MaxActions` actions. |
| `:SetMaxActions(number)` | Change the per-row button cap and re-apply it to the stored action list. |
| `:SetActionWidth(number)` | Change the pixel width of action buttons. |
| `:SetMinColumnWidth(number)` | Change the horizontal-scroll threshold for data columns. |
| `:SetSelected(id)` | Select a row by id. Returns `false` for an unknown id and leaves the current selection alone. |
| `:GetSelected()` | Returns the selected id and a copy of its row, or `nil`. |
| `:ClearSelected()` | Clear the selection and fire `OnSelectionChanged(nil)`. |
| `:SetHeaderVisible(bool)` | Show or hide the header. |
| `:GetDebugStats()` | Returns row/column build counters for profiling: `RowsCreated`, `RowRebinds`, `ColumnBarsBuilt`, `PoolSize`, `ActiveRows`, `RowCount`, `VisibleRows`. Returns `nil` before the popup is first opened. |
| `:ResetDebugStats()` | Zero the build counters. |
| `:SetName(string)` | Change the heading. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the table. |
