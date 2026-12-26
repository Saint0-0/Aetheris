# Icons

Aetheris resolves icon names through `Aetheris.IconProvider`. Molto's Fluent provider is tried once, lazily, when `game:HttpGet` and `loadstring` are available; any name it does not answer falls back to the local Lucide set, so icons still render offline, in Studio or without executor functions.

## Using icons

`Aetheris.Icons` is still the flat local Lucide table of lowercase kebab-case name to `rbxassetid://`, with about 1700 entries. It stays for compatibility; new code can pass a name and let the provider resolve it.

```lua
local home = window:Tab("Home", Aetheris.IconProvider.Get("house"))
```

Names are lowercased, spaces and underscores become dashes, and repeated dashes collapse. Raw `rbxassetid://`, `rbxasset://` and `http(s)://` strings pass straight through.

`IconProvider.Get(name, ...)` returns the first URL that resolves, trying any extra arguments as fallback names. It returns `nil` when nothing matches.

`IconProvider.Apply(imageInstance, ...)` sets `.Image` on an ImageLabel or ImageButton from the first name that resolves, applies or clears sprite rects, and returns the descriptor. If nothing resolves, the instance is left alone.

`IconProvider.Resolve(name)` returns a descriptor or `nil`:

| Field | Description |
| --- | --- |
| `IconName` | The normalized name or raw URI that was asked for. |
| `Provider` | `"fluent"`, `"lucide"` or `"uri"`. |
| `Url` | The image asset URL. |
| `ImageRectSize` / `ImageRectOffset` | `{ width, height }` and `{ x, y }` for a sprite from a sheet. Lucide icons omit both. |

Fluent aliases are followed up to eight hops. Malformed sprites or rects are ignored, so a bad provider entry falls through to the local icon with the same name.

## Local fallback

`src/Assets/Icons.luau` is generated, so new icons come from regenerating that file rather than hand editing it. The provider also embeds the essential shell and popup icons in code, which keeps the window usable if the catalogue is ever missing from a bundle.

`Aetheris.IconProvider` exposes `Resolve`, `Get`, `Apply`, `LocalIcons`, `NormalizeName`, `ParseFluent` and `InstallFluentData`. `LocalIcons()` returns the same flat table as `Aetheris.Icons`.

```lua
local function ico(name)
	return Aetheris.IconProvider.Get(name, "crosshair")
end
```
