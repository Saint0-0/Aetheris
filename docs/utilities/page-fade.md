# Page Fade

The page-level facade over the [Fade](fade.md) engine.

A page layer is a plain transparent `Frame` that owns its page content. The fade lives on the descendants: Fade captures every opacity target when the layer hides and restores the settled values when it returns. There is no page-wide `CanvasGroup`, so nothing is rasterised into a 1024px texture and text stays sharp as the window grows.

```lua
local PageFade = require(ReplicatedStorage.Aetheris.Utils.PageFade)

local layer = PageFade.Layer(parent, "Page1")
-- reparent the page content into layer
PageFade.Show(layer)
PageFade.Hide(layer)
PageFade.Crossfade(oldLayer, newLayer, function()
    print("done")
end)
```

## Constants

| Name | Value | Description |
| --- | --- | --- |
| `TIME` | `0.2` | The shared page transition duration, so every fade in the library matches. |
| `PRESET` | `"Fast"` | Preset name used for fades, routed through the Tween registry. |
| `WINDOW_PRESET` | `"WindowFade"` | Longer preset used for the whole window minimize, restore and close. |

## Methods

| Method | Description |
| --- | --- |
| `Layer(parent, name?)` | Create a full size transparent Frame under `parent`, register it with Fade and start it marked hidden. Page content goes inside it. |
| `Snap(layer, transparency)` | Set the fade at once and cancel anything in flight. |
| `Show(layer, instant?, onComplete?, preset?)` | Fade the page in. `instant` snaps instead of tweening, `onComplete` runs when the fade finishes. |
| `Hide(layer, instant?, onComplete?, preset?)` | Fade the page out, with the same optional arguments. |
| `Crossfade(outgoing, incoming, onComplete?)` | Fade the outgoing layer out while the incoming one fades in, both over `TIME`. `onComplete` runs when the outgoing fade finishes, so a fast second switch cannot leave the old layer visible; a fade that is superseded because the page was re-selected is discarded. |
| `FadeDecorations(group, hidden, instant?, preset?)` | Fade `UIStroke` and `UIShadow` on a CanvasGroup. Kept for the minimize pill and popups, which still composite with `GroupTransparency`. |
| `InvalidateDecorationBases()` | Mark the decoration list dirty so a theme change is picked up on the next fade. |
| `ReassertHidden()` | Put every hidden layer back to its hidden values after a theme writes them instantly. Called by `ThemeManager.ApplyTheme`. |

## Window layers

The window shell is also a Fade root, but it is marked `SkipFadeRoots` so a shell fade never touches page layers inside it. Minimize, restore and close handle the page layer they are showing separately; that keeps page crossfades and window fades from overwriting each other.

## Caller contract for page switches

When a tab switch crossfades two layers, activate the incoming page (`PageAwareness.SetActiveIn(scope, true, true)`) and settle its page-level features before `Snap(incoming, 1)` captures it. Deactivate the outgoing page only after the outgoing fade completes, or instantly before hiding it. Sliders, steppers, toggles and value readouts no longer subscribe to `PageAwareness`; they keep showing their current values and do not replay a reopen animation. The page lifecycle still drives Video, Viewport, Carousel, Graph and Themes. Hidden page switches should clear the old layer's state with `Snap(old, 0)` while it is invisible instead of capturing a dim look.
