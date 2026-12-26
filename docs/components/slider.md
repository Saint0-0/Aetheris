# Slider

A Rayfield-style slider row: the name sits over a bare value readout on the left, and a pill track with a glowing handle sits on the right. Click anywhere on the track to jump, drag the handle, or click the readout to type a value. Under 300 px the title and readout move onto one line above a full-width track.

The track fill carries the spinning wallpaper sheen by default, and the handle grows while held. Hovering lightens the track.

```lua
section:Slider({
	Name = "Walk speed",
	Min = 16,
	Max = 100,
	Default = 16,
	Precision = 1,
	Callback = function(value)
		print(value)
	end,
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label above the readout. |
| `Flag` | string | Stable config key that replaces `Name` when saving. |
| `Min` | number | Low end of the range. Defaults to `0`. |
| `Max` | number | High end of the range. Defaults to `100`. |
| `Increment` | number | Amount per step. Defaults to `1`. |
| `Default` | number | Starting value. Defaults to `50`. |
| `Precision` | number | Decimal places shown. Defaults to the increment's decimals. |
| `Callback` | function | Fires with the value when it is set or changes, including the starting value on creation. |
| `SpinningEnabled` | boolean | Animated wallpaper sheen inside the fill. On by default. |

`Precision = 0` gives whole numbers, `Precision = 1` gives one decimal place. The callback fires as the player drags, so keep it light or gate the expensive work behind your own debounce.

## Methods

| Method | Description |
| --- | --- |
| `:UpdateValue(number)` | Set the value with the snap animation. |
| `:GetValue()` | Returns the current value. |
| `:EnableSpinning(bool)` | Turn the fill sheen on or off. |
| `:ApplyTheme(theme)` | Repaint the row with a theme. |
| `:SetName(string)` | Change the label. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the slider and its bindings. |

## Screenshot

![Slider](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Slider.png)
