# Themes

Aetheris ships with 40 hand-tuned themes. Every component follows the active one automatically — you never theme a component by hand.

## The roster

**Neutrals:** Basalt, Pewter, Tungsten, Flint, Obsidian, Marl, Onyx, Graphite, Sable, Verdant.

**Vibrant darks:** Abyss, Riptide, Lazuli, Murex, Dahlia, Carmine, Kiln, Saffron, Malachite, Lagoon, Chartreuse, Umbra, Solstice, Belladonna, Vapor.

**Warm darks:** Bordeaux, Cognac, Sienna, Rosewood, Cinder.

**Transparency studies:** Mist (clear content), Haze (clear sidebar), Lucent (both clear), Plinth (solid surfaces).

**Lights:** Alabaster, Wheat, Glacier, Blossom, Apricot, Mica.

`Basalt` is the default. `"Default"` in code always means the launch theme, whatever that ends up being.

`Vapor` is the neon outlier: near-neutral black surfaces under electric azure and ice-cyan highlights.

## Setting a theme

Pass the name when you create the window:

```lua
local window = Aetheris:CreateWindow({ Theme = "Alabaster" })
```

Or switch at runtime:

```lua
window:SetTheme("Riptide")
```

If the player picked a theme in the settings window, that wins over both on the next launch.

## What a theme controls

Colours for every surface (window, sidebar, inputs, sections, popups, notifications), text colours, stroke colours and per-surface transparencies. Each theme also gets:

* A subtle accent tint blended into its surfaces, so everything feels like one palette.
* Tinted component cards instead of a flat white wash.
* A small saturation lift on primary, secondary, accent and contrast colours, so muted palettes read richer without changing their hue or value. Pewter uses a gentler lift to stay neutral.
* Notification accents — alert and error toasts keep their warning and danger read but shift toward the theme's accent.

Transparency varies per theme too: some ship a see-through sidebar over an opaque content area, some the other way round, and a few are fully opaque. The same code can look like a solid app or a frosted overlay depending on the theme.

## Wallpapers

Every native theme carries its own Roblox wallpaper asset id, named for that theme. Nothing is downloaded at runtime. The gallery loads small `rbxthumb://` crops near the viewport, while the live shell and preview popup use the full asset; leaving the Themes page releases the card art. Base keeps the neutral slate fallback because it has no dedicated art.

Set `Wallpaper` to a local file in `Aetheris/Wallpapers/`, an asset id, or another theme name to override the art. `WallpaperEnabled = false` hides the wallpaper without changing the palette. The JPGs under `assets/wallpapers/` are kept as source art only — builds no longer read them.
