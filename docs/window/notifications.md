# Notifications

Two kinds: toasts that stack in the corner and dismiss themselves, and the modal dialog that waits for an answer.

## Toasts

```lua
window:Toast({ Title = "Saved", Description = "Config written to disk.", Duration = 4 })
window:Alert({ Title = "Heads up", Description = "Key expires soon." })
window:Error({ Title = "Request failed", Description = "Bad response from the API." })
```

The three wrappers only change the style: `Toast` is the neutral one, `Alert` the amber one, `Error` the red one. All of them take the same options.

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | Heading line. |
| `Description` | string | Body text, rich text allowed. |
| `Duration` | number | Seconds before it fades. |
| `Icon` | string | Asset id instead of the default glyph. |
| `IconColor` | Color3 | Tint the glyph. |
| `TitleColor` | Color3 | Tint the heading. |
| `GradientColor` | Color3 | Override the corner gradient wash. |
| `Actions` | table | Up to two `{ Text, Callback }` buttons. |
| `BackgroundImage` | string | Image behind the body text; defaults to the theme wallpaper when `ShowBackground` is on. |
| `ShowBackground` | boolean | Draw that backdrop behind the text. |

The card is a 20 px-corner glass panel with a vertical sheen, a 40 px blur shadow offset `(0, 12)` resting at `0.28`, a full-size 35° corner wash gradient and a dark-tinted icon tile with its own sheen. There is no `UIStroke`. `Actions` entries are `{ Text = "...", Callback = function() end }`; each keeps its compact 60×20 rounded-rectangle style (radius 4, `NotificationActionButtonColor` at `NotificationActionButtonTransparency`, 0.15 by default). Hover brightens the fill, press bounces the button to 0.96, and click flashes it before the callback runs and the toast closes. They stay clickable until the toast expires, so use them for "Undo" style prompts.

## Modal

```lua
window:UINotification({
	Title = "Delete config?",
	Description = "This cannot be undone.",
	ConfirmText = "Delete",
	CancelText = "Cancel",
	OnConfirm = function()
		print("confirmed")
	end,
	OnCancel = function() end,
})
```

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | Heading line. |
| `Description` | string | Body text. |
| `TitleColor` | Color3 | Tint the heading. |
| `ConfirmText` | string | Confirm button label. |
| `CancelText` | string | Cancel button label. |
| `OnConfirm` | function | Runs when the player confirms. |
| `OnCancel` | function | Runs on cancel or escape. |

Cancel sits on the left and Confirm on the right. The dialog is a soft 20 px-corner glass card with a sheen, a tinted circular header tile, a left-aligned title and wrapped description, a 1 px accent divider and pill buttons; Confirm uses the theme `PrimaryColor` with contrast text and an accent glow on hover. It has no `UIStroke`.

Only one modal shows at a time; `window:HidePopups()` closes it early.

## Screenshot

![Notifications](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Notifications.png)
