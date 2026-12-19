# Button

A row you click. Nothing else to it. It is a borderless neutral row with colour-only hover feedback, a subtle accent fingerprint glyph, a short click bounce on the background surface (the label text stays crisp and never scales) and a primary colour flash on click; every animation uses the Tween library and the theme repaints it live.

```lua
section:Button({
	Name = "Reset",
	Callback = function()
		print("clicked")
	end,
})
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label on the button. |
| `Callback` | function | Runs on click. |

## Methods

| Method | Description |
| --- | --- |
| `:Click()` | Fire the callback as if the player clicked. |
| `:SetName(string)` | Change the label. |
| `:SetVisible(bool)` | Show or hide. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the button. |

## Screenshot

![Button](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Button.png)
