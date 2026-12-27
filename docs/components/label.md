# Label

A line of text with an optional container. Use it for short readouts you want visually separated.

```lua
section:Label({
	Text = "Status: ready",
	TextSize = 14,
})
```

Labels are borderless. A label with a container uses the shared borderless panel fill with a soft floating `UIShadow` halo; the fill, shadow and text follow live theme switches. Setting `ShowContainer = false` hides the container and its shadow.

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Text` | string | The text shown. |
| `TextSize` | number | Font size. Defaults to `14`. |
| `FontWeight` | Enum.FontWeight | Font weight of the text. |
| `Padding` | number | Inner padding of the container. |
| `ShowContainer` | boolean | Draw the background box. On by default. |
| `ShowStroke` | boolean | Accepted for compatibility; no border is drawn. |
| `TextTransparency` | number | Fade the text, `0` to `1`. |

Setting `ShowContainer = false` leaves just the bare text, which reads better over a busy background.

## Links

Text can contain inline links using `{label:destination}`:

```lua
section:Label({
	Text = "Open {UI Settings:UI Settings} or {copy the repo:copy:https://github.com/Saint0-0/Aetheris}.",
	ShowContainer = false,
})
```

- `{label:page}` opens a settings page first, then a sidebar tab with that name.
- `{label:copy}` copies the label text.
- `{label:copy:value}` copies `value` instead.

Links are drawn in the theme accent with an underline and show a toast after copying. They re-wrap live while the window is resized.

## Methods

| Method | Description |
| --- | --- |
| `:SetName(string)` | Change the text. |
| `:SetTextTransparency(number)` | Fade the text in or out. |
| `:SetFontWeight(Enum.FontWeight)` | Change the weight. |
| `:SetShowContainer(bool)` | Show or hide the box. |
| `:SetShowStroke(bool)` | Accepted for compatibility; no border is drawn. |
| `:SetVisible(bool)` | Show or hide the whole row. |
| `:GetVisible()` | Returns whether it is showing. |
| `:Destroy()` | Remove the label. |

## Screenshot

![Label](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Labels.png)
