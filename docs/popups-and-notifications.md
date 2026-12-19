# Popups & Notifications

Beyond the inline components, Aetheris has a set of popup surfaces. They render above the window and follow the active theme.

* [Notifications](popups-and-notifications/notifications.md) — toasts for alerts, errors and updates, plus the confirm dialog.
* [Tooltip](popups-and-notifications/tooltip.md) — the hover label on sidebar tabs.
* [Popover](popups-and-notifications/popover.md) — a small anchored menu for quick actions.

Dropdown lists and colour pickers are popups too, but you rarely create them yourself — the dropdown and colour picker components open them for you. They're documented on their own component pages.

Everything here themes automatically. To restyle popups as a whole, use the `Popup*` and `Notification*` theme keys (see [Custom Themes](theming/custom-themes.md)).

## Popup sizing

Every centred popup (`UINotification`, `Changelog`, `ColorPickerPopUp`, `DropdownPopUp`, `DataTablePopUp`, `ThemePreviewPopUp` and the Hub filter popup) sizes itself from the window through the shared `PopupSurface.FitShell` contract:

* Centered (`0.5, 0.5` anchor and position), width `61.1%` of the popup layer, constrained to 320–368 px. `DataTablePopUp` keeps the same `61.1%` scale but adds 90 px, so it is constrained to 410-458 px.
* Height follows the content (`AutomaticSize.Y`), constrained to at most 480 px (`MinSize` 320x0, `MaxSize` 368x480); `DataTablePopUp` uses 410x0 and 458x480 and sets its shell height explicitly to chrome plus visible row area (not `AutomaticSize`, which its off-screen row canvas would inflate).
* `Changelog` also tracks the popup layer height (`clamp(layer * 0.82, 210, 460)`).
* `DataTablePopUp` adds the 90 px width bonus, sizes its shell to the header/footer chrome plus the visible scrolling row area (capped at 480 px, so no empty bottom space), shows circular chevron scroll hints when its columns overflow horizontally, and splits its title and search header responsively (title 116-164 px, search 176 px).
* `ThemePreviewPopUp` scales its textless miniature preview (`UIScale`, no rendered text) to the shell width.
* The Hub filter popup keeps an 80% height with the same 320–368 x 0–480 constraint.

`Popover` stays anchored to its trigger, toasts (`Notification`) keep their stack, and `KeyScreen` is not part of this contract.

Footer actions on the centered dialogs are pinned to the right edge the same way as `UINotification`: a transparent row frame inside the footer holds a horizontal `UIListLayout` (`HorizontalAlignment = Right`, `VerticalAlignment = Center`, `SortOrder = LayoutOrder`) with fixed 92x30 pill buttons — Cancel/Reset at `LayoutOrder = 1` and Confirm/Done at `LayoutOrder = 2`, 7 px apart. `DropdownPopUp` and `ColorPickerPopUp` inset the row 12 px from both sides; the Hub filter popup footer insets it 16 px. Left-side footer controls (Select All/Clear, old/new colour wells) sit outside that row, so there are no per-button absolute right insets to drift when the popup resizes.
