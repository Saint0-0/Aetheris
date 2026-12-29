# Themes

Aetheris ships with 58 hand-tuned themes. Every component follows the active one automatically - you never theme a component by hand.

## The roster

**VS Code themes:** AyuLight, AyuDark, MonokaiLight, MonokaiDark, OneLight, OneDark, CatppuccinLatte, CatppuccinMocha, TokyoNightLight, TokyoNightDark, GitHubLight, GitHubDark. These vibrant takes on the twelve editor palettes are listed first in the Themes page.

**Neutrals:** Basalt, Pewter, Tungsten, Flint, Obsidian, Marl, Graphite, Sable.

**Vibrant darks:** Abyss, Riptide, Lazuli, Dahlia, Carmine, Saffron, Malachite, Lagoon, Umbra, Solstice, Belladonna, Vapor, Loden, Lichen.

**Warm darks:** Bordeaux, Cognac, Sienna, Rosewood, Cinder.

**Muted darks:** Cobalt, Mirage, Juniper, Harbor.

**Greys:** Zinc, Iron, Nickel, Ink.

**Transparency studies:** Mist (clear content), Haze (clear sidebar), Lucent (both clear), Plinth (solid surfaces).

**Lights:** Alabaster, Wheat, Glacier, Blossom, Apricot, Mica, Celadon.

`Basalt` is the default. `"Default"` in code always means the launch theme, whatever that ends up being.

`Vapor` is the neon outlier: near-neutral black surfaces under electric azure and ice-cyan highlights. `Loden` and `Lichen` pair midnight navy windows with ember-orange and honey-amber component cards.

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

Transparency varies per theme too: roughly a third ship an opaque-leaning sidebar over a translucent content area, most of the rest flip that (translucent sidebar over opaque content), the opacity studies take it further, and a few are fully opaque. Active tab text and icons stay nearly opaque (`0.06` and `0.08`) while inactive ones sit at `0.5`. Each new theme is described under `THEME_DESCRIPTIONS` in `src/Core/Settings/Themes.luau`.

The twelve VS Code themes keep their editor palettes and near-opaque panes, then run through the standard Aetheris treatment: accent-tinted surfaces, tinted component cards, the saturation lift and a gradient window wash. Their strokes and dividers use tuned transparencies over the palette border colours.

## Wallpapers

Every native theme in the original 40 carries its own Roblox wallpaper asset id, named for that theme. Nothing is downloaded at runtime. The gallery loads small `rbxthumb://` crops near the viewport, while the live shell and preview popup use the full asset; leaving the Themes page releases the card art. Base keeps the neutral slate fallback because it has no dedicated art.

The ten newer themes have dedicated 3840x2160 layered-wave JPGs under `assets/wallpapers/`, generated in the style of `Obsidian.jpg` by `assets/wallpapers/generate_wallpapers.ps1`. Cobalt, Mirage, Juniper, Harbor, Zinc, Iron, Nickel and Ink use their own uploaded asset ids; Loden and Lichen reuse the existing Cinder and Saffron wallpaper assets in `THEME_WALLPAPERS` to match their navy-and-ember palettes. Celadon, added after them, reuses the Juniper wallpaper asset to match its sage palette. The twelve VS Code themes reuse existing theme wallpapers: AyuLight uses Cognac, AyuDark Ink, MonokaiLight Blossom, MonokaiDark Obsidian, OneLight Glacier, OneDark Basalt, CatppuccinLatte Mica, CatppuccinMocha Cobalt, TokyoNightLight Harbor, TokyoNightDark Abyss, GitHubLight Nickel and GitHubDark Zinc. That script is a PowerShell 5.1 + inline C# `System.Drawing` renderer; running it without arguments rewrites the ten files, and `-Themes` / `-OutDir` target a subset or a test folder. The uploaded Roblox asset ids are wired into the same `THEME_WALLPAPERS` table as the original forty, and local `Aetheris/Wallpapers/<Name>.jpg` copies still override them when present.

Set `Wallpaper` to a local file in `Aetheris/Wallpapers/`, an asset id, or another theme name to override the art. `WallpaperEnabled = false` hides the wallpaper without changing the palette. The JPGs under `assets/wallpapers/` are kept as source art only — builds no longer read them.
