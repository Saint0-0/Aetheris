# Color Picker

A colour swatch that opens the picker popup when clicked. The label and chevron repaint live when the theme switches; the swatch is a borderless circle with a soft colour-matched glow and textless press feedback. The swatch, glow, chevron and label reassert their resting opacity after search, theme switches and popup close, so the chosen colour and transparency stay visible.

```lua
section:ColorPicker({
	Name = "Accent colour",
	Default = Color3.fromRGB(108, 140, 255),
	Alpha = 255,
	Callback = function(color, alpha)
		print(color.R, color.G, color.B, alpha)
	end,
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label for the row, also the popup title. |
| `Flag` | string | Stable config key that replaces `Name` when saving. |
| `Default` | Color3 | Starting colour. Red if omitted. |
| `Alpha` | number | Starting opacity, `0`-`255`. Fully opaque if omitted. |
| `Callback` | function | Fires with `(color, alpha)` after Confirm. `alpha` is `0`-`255`. |

The popup is a glass card with a tinted header tile, a saturation/value square with a borderless target ring, hue and alpha pill bars with ring handles, a filled hex field with a live swatch, filled RGB fields (they highlight on hover or focus), preset and recent swatches, and an original → new pair beside the Cancel and Confirm buttons in the footer. It is themed with the rest of the window, so it follows your theme automatically. It uses the shared responsive shell (61.1% width clamped to 320–368 px, height fits the content up to 480 px): the right column stays 154 px and the left colour area takes the remaining width. In the footer, the old/new wells sit at the left while Cancel and Confirm are pinned to the right edge in a right-aligned horizontal `UIListLayout` (7 px gap, 12 px side padding, Cancel `LayoutOrder = 1`, Confirm `LayoutOrder = 2`), the same recipe as `UINotification`.

The hex field accepts `#abc`, `abc`, `#AABBCC` and `#AABBCCAA` (the last two set alpha too). Clicking outside the popup confirms the edit, and opening any other popup resolves it the same way. Preset and recent swatches glide the picker to their colour instead of snapping.

## Methods

| Method | Description |
| --- | --- |
| `:GetColor()` | Returns the current colour. |
| `:SetColor(Color3, silent?)` | Set the colour. Pass `true` to skip the callback. |
| `:GetAlpha()` | Returns the current alpha, `0`-`255`. |
| `:SetAlpha(number, silent?)` | Set the alpha. Pass `true` to skip the callback. |
| `:TogglePopup()` | Open or close the picker programmatically. |
| `:ClosePopup()` | Close it if open. |
| `:SetName(string)` | Change the label. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the picker and its popup hookups. |

Configs save the colour and alpha as `{ r, g, b, a }`; older three-value entries still load.

## Screenshot

![Color Picker](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Colorpicker(Closed).png)