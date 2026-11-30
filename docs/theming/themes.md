# Themes

Aetheris ships with 39 hand-tuned themes. Every component follows the active one automatically — you never theme a component by hand.

## The roster

**Neutrals:** Basalt, Pewter, Tungsten, Flint, Obsidian, Marl, Onyx, Graphite, Sable, Verdant.

**Vibrant darks:** Abyss, Riptide, Lazuli, Murex, Dahlia, Carmine, Kiln, Saffron, Malachite, Lagoon, Chartreuse, Umbra, Solstice, Belladonna.

**Warm darks:** Bordeaux, Cognac, Sienna, Rosewood, Cinder.

**Transparency studies:** Mist (clear content), Haze (clear sidebar), Lucent (both clear), Plinth (solid surfaces).

**Lights:** Alabaster, Wheat, Glacier, Blossom, Apricot, Mica.

`Basalt` is the default. `"Default"` in code always means the launch theme, whatever that ends up being.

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
* Notification accents — alert and error toasts keep their warning and danger read but shift toward the theme's accent.

Transparency varies per theme too: some ship a see-through sidebar over an opaque content area, some the other way round, and a few are fully opaque. The same code can look like a solid app or a frosted overlay depending on the theme.

## Wallpapers

Each theme name also names its wallpaper. Aetheris checks `Aetheris/Wallpapers/<name>`, then `assets/wallpapers/<name>.jpg` in the repository. Studio builds only bundle fallbacks for Graphite, Sable, Alabaster, Carmine, Blossom and Lucent; other themes use repository art when it loads. The set is matched by palette: 31 Pexels photographs, five friend-made pieces (Sable and Alabaster share one), and three generated low-poly scenes for Solstice, Belladonna and Mica. Set `Wallpaper` to a file name or asset id for a custom image, or `WallpaperEnabled = false` to hide the art.
