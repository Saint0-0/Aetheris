<p align="center">
  <img src="assets/banner rectangular.png" alt="Aetheris" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/Saint0-0/Aetheris/releases/latest"><img src="https://img.shields.io/github/v/release/Saint0-0/Aetheris?include_prereleases&label=release" alt="Latest release" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MPL--2.0-blue" alt="License: MPL-2.0" /></a>
  <a href="https://dsc.gg/saintx"><img src="https://img.shields.io/badge/Discord-Join-5865F2?logo=discord&logoColor=white" alt="Discord" /></a>
</p>

Aetheris is a UI library for Roblox, styled after WinUI3, maclib and Fluent.

## Download

**[Latest release ->](https://github.com/Saint0-0/Aetheris/releases/latest)**

Each release includes two files:

- **Aetheris.luau** - the single-file build, loaded with `loadstring`.
- **Aetheris.rbxm** - a Roblox model with an `Aetheris` folder and an `Init` ModuleScript. Place it in `ReplicatedStorage` and require `Aetheris.Init`.

## Quick start

A demo script is available in [`example/`](example).

```lua
local Aetheris = loadstring(game:HttpGet("https://github.com/Saint0-0/Aetheris/releases/latest/download/Aetheris.luau"))()

local window = Aetheris:CreateWindow({
	Title = "My Script",
	Theme = "Basalt",
	MinimizeKey = "LeftControl", -- press to minimize / restore
})

local home = window:Tab("Home", Aetheris.Icons.home)
local section = home:Section({ Name = "Combat" })

section:Toggle({
	Name = "Auto farm",
	Default = false,
	Callback = function(on)
		print("toggled", on)
	end,
})

section:Slider({
	Name = "Walk speed",
	Min = 16,
	Max = 100,
	Default = 16,
	Precision = 1,
	Callback = function(value) end,
})

section:Button({ Name = "Reset", Callback = function() end })

window:Toast({ Title = "Ready", Description = "Everything loaded.", Duration = 4 })
```

## What's inside

**Window** - tabs and sections with optional left and right columns, sidebar search, compact mode, a minimize pill with per-tab buttons and tooltips, drag, resize, maximize, tag pills, sounds and live theme switching.

**Components** - Button, Toggle, Slider, Stepper, Keybind, TextInput, Dropdown, ColorPicker, RadioButton / RadioButtonGroup, Label, Paragraph, Divider, Status, ProgressBar, ValueReadout, LiveStat, Console, CodeView, Video, Viewport, Carousel, DataTable and Graph.

**Notifications** - self-dismissing toasts via `window:Alert()`, `window:Error()` and `window:Toast()`, modal confirm dialogs via `window:UINotification()`, and anchored menus via `window:Popover()`.

**Key system** - optional gate in `CreateWindow` with a loading screen. Supports static keys, Platoboost and Panda auth (retrying transient failures with a fallback key link), per-place key saving, a full-panel loading-card `Background` option on `CreateWindow` and a Discord card with live member counts:

```lua
Background = 70539523986472,
KeySystem = {
	API = {
		{ Type = "platoboost", ServiceId = "...", Secret = "...", Link = "https://example.com/getkey" },
	},
	SaveKey = true,
}
```

**Theming** - 58 built-in themes, all repainted on switch. Custom themes merge over `Base`, so one key is enough to restyle everything. `Aetheris.SetAuroraTexture(id)` replaces the window glow.

**Plugins & Scripts Hub** - a native `window:Plugins` catalog with inline, JSON and GitHub sources, installable plugin configs, a saved/favorite library and consent-gated scripts. See [docs/hub.md](docs/hub.md).

**Extras** - per-game configs, saved user settings, custom settings pages, custom fonts, UI scale and `AETHERIS_SECUREMODE` for hidden `gethui` or CoreGui parenting.

## Documentation

Setup, theming, the component API and examples are in the docs:

**[Aetheris documentation ->](https://saint-3.gitbook.io/aetheris)**

The demo in [`example/Aetheris_Test.client.luau`](example/Aetheris_Test.client.luau) covers every component and includes a benchmark tab with DataTable stress, memory, page switch, fade and static pure-helper runs. Pure modules have Lune tests and benchmark baselines under `tests/`.

## Credits

- **WinUI3** by Microsoft, for the visual language Aetheris is built around.
- **[maclib](https://brady-xyz.gitbook.io/maclib-ui-library)** by brady-xyz, for inspiration.
- **[Fluent](https://github.com/dawid-scripts/Fluent)** by dawid-scripts, for inspiration, and for the build tooling.
- **[RayField Gen-2](https://github.com/SiriusSoftwareLtd/rayfield-gen2)** by Shlex, for inspiration (Live Stat Element and Compact Mode)

## License

MPL-2.0 - see [LICENSE](LICENSE) or <https://mozilla.org/MPL/2.0/>.

Copyright (c) 2026 Saint0-0
