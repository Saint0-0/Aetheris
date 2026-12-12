# Video Fade

Attaches the gradient a bare `VideoFrame` fades through.

`VideoFrame.Transparency` does not affect the rendered video, so an attached `UIGradient` named `FadeGradient` carries the fade instead. The gradient is tagged with `IsVideoFade`, and the [Fade](tree-fade.md) engine picks it up automatically: it captures the `NumberSequence`, mixes it keypoint by keypoint, and restores it with the rest of the page.

```lua
local VideoFade = require(ReplicatedStorage.Aetheris.Utils.VideoFade)

local grad = VideoFade.attach(videoFrame)
-- Fade.Set on any ancestor now fades the video too.
```

## Methods

| Method | Description |
| --- | --- |
| `attach(videoFrame)` | Create or return the tagged `FadeGradient` UIGradient. |
| `ATTRIBUTE` | The attribute name that marks the gradient. |

The built-in `Video` component still wraps its player in a CanvasGroup, because a CanvasGroup is the one container whose `GroupTransparency` reaches a playing video. `Video` also keeps a `FadeGradient` attached for code that owns a bare frame. `Carousel` video pages use a group for the same reason.
