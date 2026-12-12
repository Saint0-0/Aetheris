# Fade

The one fade engine in Aetheris. Tree Fade, Page Fade, the minimize pill and video fades all run through it.

A fade walks a root once, records every opacity target and the value it should rest at, then animates all of them together on a single `Heartbeat` timeline. CanvasGroups are atomic: a group fades through `GroupTransparency` and its children are skipped. Nothing is rasterised into a group texture, so text and images stay sharp at any window size.

```lua
local Fade = require(ReplicatedStorage.Aetheris.Utils.Fade)

Fade.Set(root, true)  -- fade out, capturing the current look
Fade.Set(root, false, false, "Fast", function()
    print("restored")
end)
```

`Utils/TreeFade` returns this same module, so existing requires keep working.

## What it fades

| Class | Properties |
| --- | --- |
| `GuiObject` | `BackgroundTransparency` |
| `TextLabel`, `TextButton` | `TextTransparency`, `TextStrokeTransparency` |
| `TextBox` | `TextTransparency`, `TextStrokeTransparency`, `PlaceholderTransparency` |
| `ImageLabel`, `ImageButton` | `ImageTransparency` |
| `ViewportFrame` | `ImageTransparency` (the one opacity that reaches the rendered 3D image) |
| `ScrollingFrame` | `ScrollBarImageTransparency` |
| `UIStroke`, `UIShadow` | `Transparency` |
| `UIGradient` | `Transparency`, as a `NumberSequence`; only gradients whose alpha actually renders get an entry |
| `CanvasGroup` | `GroupTransparency`; children are skipped, and a direct `UIStroke`/`UIShadow`/`UIGradient` is faded too because group transparency does not reach it |
| `VideoFrame` | The tagged `FadeGradient` `UIGradient`; a `VideoFrame` has no transparency property of its own |
| Tagged fade veil | `BackgroundTransparency`, inverted: opaque when the root is hidden, invisible when it is shown |

A custom Aetheris scrollbar (`AetherisScrollBar`) is skipped because it fades its own thumb.

## Methods

| Method | Description |
| --- | --- |
| `Set(root, hidden, instant?, preset?, onComplete?, skipRoots?)` | Hide or show. Hiding captures the current look and the settled rest value; showing restores them. |
| `Snap(root, hidden, skipRoots?)` | Apply the end state at once. |
| `Targets(root, skipRoots?, hidden?)` | The captured entries for a root, each with `Instance`, `Property`, `Mode`, `Live` and `Rest`; used by the example fade test. |
| `Unmanaged(root, skipRoots?)` | Coverage audit: every opacity target in the tree that the engine did not capture. An empty list is a complete fade. |
| `MarkRoot(root)` | Register a root owned by another fade so a parent can skip it. |
| `IsRoot(root)` | Whether a root was registered. |
| `IsHidden(inst)` | Whether this instance or an ancestor is marked hidden. |
| `ReassertHidden()` | Re-apply the hidden endpoint to every root that is hidden. Called after a theme writes values instantly. |
| `Decorations(group, hidden, instant?, preset?)` | Fade `UIStroke`/`UIShadow` on a CanvasGroup by hand, for popups and the minimize pill. |
| `InvalidateDecorations()` | Mark the decoration list dirty. |
| `AttachVideo(videoFrame)` | Create or return the tagged `FadeGradient` a bare `VideoFrame` fades through. |

`Fade.Mode` names the three entry kinds: `Value` (a number), `Sequence` (a `NumberSequence`) and `Veil` (inverted background).

## Behaviour notes

- State is stored per root, not per instance, and is cleared once a show completes or snaps.
- Hiding a root that already has a state reuses it instead of capturing half-faded values. A fresh hide starts from the look that was on screen, so a hovered control fades smoothly instead of snapping to its reset look first.
- `Interaction.ResetUnder` runs during capture, so the captured rest value is the settled one. Showing restores that value.
- Showing prefers the live theme value (`ThemeLive_*`) for number properties, so a theme switch made while the root was hidden is not reverted by an older captured value.
- One `Heartbeat` connection drives every active fade in the process and disconnects itself when the last one finishes.
- Every `Set`/`Snap` bumps a generation, so a superseded fade cannot finish a callback or clear a newer state.
- A finished hide re-asserts its hidden values once after 50 ms, in case a `MouseLeave` handler repainted a hover value after the fade ended.
- `skipRoots` makes a parent fade ignore registered child roots; this is how the window shell avoids clobbering page layers.
- Sequences mix keypoint by keypoint, so a gradient keeps its alpha pattern on restore instead of flattening to a single value.
