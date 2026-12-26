# Utilities

The utility modules are the internal engine of Aetheris, and each one can be required on its own.

| Utility | What it does |
| --- | --- |
| [Tween](utilities/tween.md) | Central tween registry and spin manager, every animation in the library routes through it. |
| [Sound](utilities/sound.md) | One reusable Sound per named asset, all on a single SoundGroup so one volume covers the UI. |
| [Video Fade](utilities/video-fade.md) | Attaches the UIGradient a bare VideoFrame fades through, because VideoFrame.Transparency does nothing. |
| [Icons](utilities/icons.md) | Icon resolution through `Aetheris.IconProvider`: Molto's Fluent provider when available, the local Lucide catalogue (`Aetheris.Icons`) and embedded essentials as fallback. |
| [Odometer](utilities/odometer.md) | Per digit slot reel number roll, used by LiveStat. |
| [Page Fade](utilities/page-fade.md) | Page transitions on top of Fade, with no CanvasGroup texture blur. |
| [Fade](utilities/fade.md) | The one fade engine: captures every opacity in a subtree and animates it on one timeline. |
| [KeybindDispatcher](utilities/keybinddispatcher.md) | One shared input listener for every Keybind row. |

## Requiring a utility

The utilities live in `src/Utils`, apart from the generated local icon catalogue in `src/Assets`. With the source in `ReplicatedStorage.Aetheris` you require them by relative path:

```lua
local Tween = require(ReplicatedStorage.Aetheris.Utils.Tween)
```
