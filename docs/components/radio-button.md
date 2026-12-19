# Radio Button

A single on/off choice. Use it on its own for one option, or add it to a [Radio Button Group](radio-button-group.md) for a set.

Clicking anywhere on the row selects the option, not just the radio control. The control is borderless with no `UIStroke` and no `UIScale`: hover and press brighten the holder fill in place, while the selected check fades in and expands to 1.2x on hover, so rendered text never snaps. A wallpaper sheen thumb sits behind the selected fill. The label, holder, button fill, check and sheen repaint live on theme switches, and `ApplyTheme(theme?)` reapplies the same treatment.

```lua
section:RadioButton({
	Name = "Enable mode",
	Default = false,
	Callback = function(selected)
		print(selected)
	end,
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label for the choice. |
| `Default` | boolean | Start selected. Off by default. |
| `Icon` | string | Asset id shown instead of the default dot. |
| `Callback` | function | Runs with the new state when clicked. |

## Methods

| Method | Description |
| --- | --- |
| `:SetSelected(bool)` | Select or deselect. |
| `:GetSelected()` | Returns whether it is selected. |
| `:SetName(string)` | Change the label. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:EnableSpinning(bool)` | Turn the fill animation on or off. |
| `:ApplyTheme(theme?)` | Reapply theme colours, the wallpaper sheen thumb and the current selected state. |
| `:Destroy()` | Remove the button and its live theme hook. |

## Screenshot

![Radio Buttons](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/RadioButtons.png)
