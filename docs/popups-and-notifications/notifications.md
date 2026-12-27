# Notifications

Toasts are small cards that slide into the bottom-right corner, count down and destroy themselves. There are three flavours:

```lua
window:Alert({ Title = "Heads up", Description = "Your key expires soon." })
window:Error({ Title = "Failed", Description = "Could not reach the server." })
window:Toast({ Title = "Saved", Description = "Settings written to disk." })
```

Each returns the notification, and each plays the notification sound unless the UI volume is muted.

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | The bold line at the top. |
| `Description` | string | The body text; wraps as needed. |
| `Duration` | number | Seconds before it dismisses itself. Default 5. |
| `Icon` | string | Image id, replacing the flavour's default icon. |
| `IconColor` | Color3 | Overrides the icon tint. |
| `GradientColor` | Color3 | Overrides the corner wash gradient behind the content. |
| `ShowBackground` | boolean | Show the theme wallpaper (or `BackgroundImage`) behind the text, faded into the card. |
| `BackgroundImage` | string | Image id for that backdrop instead of the theme wallpaper. |
| `Actions` | table | Up to two `{ Text, Callback }` buttons. |

```lua
window:Toast({
	Title = "Update available",
	Description = "Version 2.0 is ready to install.",
	Duration = 8,
	Actions = {
		{ Text = "Install", Callback = function() print("installing") end },
		{ Text = "Later", Callback = function() end },
	},
})
```

Clicking an action runs its callback and closes the toast. The timer bar along the bottom shows what's left; the X dismisses early.

## Card design

The toast is a 20 px-corner glass card with a vertical sheen, a 40 px blur shadow offset `(0, 12)` at `0.28` and a full-size 35° corner gradient wash behind the content. The icon sits on a 40 px dark-tinted tile with its own vertical sheen, the timer bar runs along the bottom under the text, and there is no `UIStroke`. Action buttons keep their compact 60×20 rounded-rectangle shape (radius 4), filled from `NotificationActionButtonColor` at `NotificationActionButtonTransparency` (0.15 by default). They borrow only [Button](../components/button.md)'s animation: hover brightens the fill, press bounces the button to 0.96, and a click flashes it before the callback runs and the card closes.

## Colours

Alerts are amber, errors are red, toasts are green — but the exact shade comes from the theme. `NotificationAlertAccent`, `NotificationErrorAccent` and `NotificationVariableAccent` are tinted toward each theme's accent, so a toast in Dahlia doesn't look identical to one in Glacier. The corner wash uses `NotificationAlertAurora` and `NotificationErrorAurora` (toasts use `NotificationVariableAccent`), which sit deeper in the theme so an alert reads as themed first and alarming second. The wash, tile, glyph and timer bar all match the flavour accent, and everything recolours live if the theme switches while the toast is up.

## The confirm dialog

`window:UINotification` is the one modal: a centre-screen card that asks for a decision.

```lua
window:UINotification({
	Title = "Delete save?",
	Description = "This cannot be undone.",
	ConfirmText = "Delete",
	CancelText = "Keep",
	OnConfirm = function() print("confirmed") end,
	OnCancel = function() print("cancelled") end,
})
```

Only one dialog can be open at a time — opening another closes the first.

The dialog is a glass card: 20 px corners, a soft shadow, a vertical sheen, a subtle accent bloom in the corner, a tinted circular header tile with an accent glyph, a left-aligned title with a wrapped muted description, a 1 px accent divider and pill buttons. Cancel sits on the left and Confirm on the right in a right-aligned horizontal `UIListLayout` (`Padding` 8 px, Cancel `LayoutOrder = 1`, Confirm `LayoutOrder = 2`); Confirm uses the theme `PrimaryColor` with contrast text and an accent glow on hover. There is no `UIStroke`.

The confirm dialog grows and shrinks with the window: it is centered, 61.1% of the popup layer wide, and its height fits the content, clamped to 320–368 px wide and at most 480 px tall (`PopupSurface.FitShell`). The same shell contract applies to `Changelog`, `ColorPickerPopUp`, `DropdownPopUp`, `DataTablePopUp`, `ThemePreviewPopUp` and the Hub filter popup; `DataTablePopUp` is the one exception to the width clamp - it keeps the 61.1% scale plus 90 px, clamped to 410-458 px - and sets its shell height explicitly to chrome plus visible row area instead of `AutomaticSize`, which its off-screen row canvas would inflate.
