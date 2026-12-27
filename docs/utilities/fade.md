# Fade

The one fade engine in Aetheris. Page Fade, the minimize pill and video fades all run through it.

A fade walks a root once, records every opacity target and the value it should rest at, then animates all of them together on a single `Heartbeat` timeline. CanvasGroups are atomic: a group fades through `GroupTransparency` and its children are skipped. Nothing is rasterised into a group texture, so text and images stay sharp at any window size.

```lua
local Fade = require(ReplicatedStorage.Aetheris.Utils.Fade)

Fade.Set(root, true)  -- fade out, capturing the current look
Fade.Set(root, false, false, "Fast", function()
    print("restored")
end)
```

## What it fades

| Class | Properties |
| --- | --- |
| `GuiObject` | `BackgroundTransparency` |
| `TextLabel`, `TextButton` | `TextTransparency`, `TextStrokeTransparency` |
| `TextBox` | `TextTransparency`, `TextStrokeTransparency` |
| `ImageLabel`, `ImageButton` | `ImageTransparency` |
| `ViewportFrame` | `ImageTransparency` (the one opacity that reaches the rendered 3D image) |
| `ScrollingFrame` | `ScrollBarImageTransparency` |
| `UIStroke`, `UIShadow` | `Transparency` |
| `UIGradient` | `Transparency`, as a `NumberSequence`. Every gradient is captured, even while hidden or fully transparent, so a tag gradient restores after minimize. |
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
- Hiding a root that already has a state reuses it and reconciles the live shape: descendants added while hidden join the state at their current/rest value without a property write, surviving entries keep their rest values, and removed descendants are dropped. `Snap(root, true)` re-captures when no state exists and reconciles when one does.
- A fresh hide starts from the look that was on screen when the state is fresh and at rest, so a hovered control fades smoothly instead of snapping to its reset look first. Showing from a fully hidden root starts from the hidden endpoints instead, so nothing flashes before easing.
- `Interaction.ResetUnder` runs during capture, so the captured rest value is the settled one. Showing restores that value.
- When capture runs under a root that already controls the same property (for example a section hidden by search while a page fade is mid-flight), the engine does not adopt the currently visible hidden endpoint as rest. It reads the `ThemeLive_<prop>` attribute or the covering fade's trusted rest instead, and marks the entry untrusted until a trusted rest is known.
- Showing prefers the live value from a `ThemeLive_<prop>` number attribute when present (written by `ThemeManager` for bound properties and by components for their own visuals), so a change made while the root was hidden is not reverted by an older captured value. A refreshed theme value also promotes the entry back to trusted.
- Showing cancels every tween handle that touches a captured property, and a handle covers all properties it was started with. A multi-property handle that mixes a captured value with an uncaptured one (for example `BackgroundTransparency` and `Size`) must be snapped while the root is hidden, not tweened, or the uncaptured half is cancelled mid-flight.
- One `Heartbeat` connection drives every active fade in the process and disconnects itself when the last one finishes.
- Every `Set`/`Snap` bumps a generation, so a superseded fade cannot finish a callback or clear a newer state.
- A hidden root re-asserts its hidden values once after 50 ms, whether it was hidden by an animated `Set`, an instant `Set`, or `Snap(root, true)`, in case a `MouseLeave` handler repainted a hover value after the fade ended. `ReassertHidden` reconciles before writing.
- `skipRoots` makes a parent fade ignore registered child roots; this is how the window shell avoids clobbering page layers. Changing `skipRoots` on reuse recaptures the state.
- Sequences stay valid transparency sequences at every tick: values are clamped to 0–1 and each keypoint envelope is clamped to `min(envelope, value, 1 - value)`. Hiding collapses every keypoint to value 1 with envelope 0. Mixed rest/hidden sequences are sampled at the union of both keypoint times, with a 20-keypoint fallback table if the union would exceed Roblox's limit, so a gradient keeps its alpha pattern on restore instead of flattening to a single value.
