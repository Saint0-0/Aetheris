# Video

An inline `VideoFrame` in a section, for previews and loops.

```lua
local video = section:Video({
	Name = "Preview",
	VideoId = "rbxassetid://5670794788",
	Height = 140,
})

video:Play()
```

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Name` | string | Label above the video. |
| `VideoId` | string | The video asset id. |
| `Loop` | boolean | Restart when it ends. On by default. |
| `Height` | number | Frame height in pixels. Defaults to `100`. |
| `Volume` | number | `0` to `1`. |

The video sits in a borderless panel with a floating halo shadow; the fill and shadow repaint live on theme switches, and `ApplyTheme(theme?)` reapplies them. The video starts playing on its own and fades with the page like every other component.

## Methods

| Method | Description |
| --- | --- |
| `:Play()` | Start playback. |
| `:Pause()` | Pause it. |
| `:Stop()` | Stop and rewind. |
| `:SetVideo(string)` | Swap the video asset. |
| `:SetVolume(number)` | Change the volume. |
| `:GetVolume()` | Returns the current volume. |
| `:SetLoop(bool)` | Turn looping on or off. |
| `:SetHeight(number)` | Resize the frame. |
| `:SetFade(number, duration?)` | Fade the video itself, `0` shown and `1` hidden. |
| `:SetVisible(bool)` | Show or hide. |
| `:ApplyTheme(theme?)` | Reapply the panel fill and shadow. |
| `:Destroy()` | Remove the video. |

## Screenshot

![Video](https://raw.githubusercontent.com/Saint0-0/Aetheris/main/assets/screenshots/Video.png)
