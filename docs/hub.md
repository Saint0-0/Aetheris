# Plugins & Scripts Hub

A native catalog page for the three installable Hub item kinds: **Plugin**, **Script** and **UIConfig**. It has near-square vertical Forge-style cards with full-width fading images in a responsive grid, a searchable and filterable catalog, a persistent personal library, and a multi-source catalog that can load from inline data, JSON URLs, GitHub or a custom provider.

The Hub page only creates these three kinds. Regular Aetheris components such as `Dropdown`, `Button` or `Slider` are not Hub items; a definition with any other `Kind` is rejected with `Kind must be 'plugin', 'script' or 'uiconfig'`.

```lua
local page = window:Plugins("Plugins", Aetheris.Icons.plug, {
	Title = "Plugins & Scripts",
	Sources = {
		{
			Id = "my-catalog",
			Name = "My catalog",
			Type = "json",
			Url = "https://raw.githubusercontent.com/me/catalog/main/catalog.json",
		},
	},
})
```

`window:Plugins` creates a full-width tab and returns a page controller. Pass `AutoRefresh = false` if you want to add sources with `page:AddSource` before the first fetch; otherwise the page refreshes as soon as it is built. A live page also refreshes itself every 10 minutes while the **Auto Refresh Plugins Every 10 Minutes** toggle in UI Settings is on (the default); turning the toggle off stops those automatic refreshes, and manual **Refresh** always fetches on demand.

## Options

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | Heading above the grid. Defaults to `Plugins & Scripts`. |
| `Description` | string | Subtitle under the heading. |
| `GameId` | string or number | Game the page installs and scopes for. Defaults to `game.PlaceId`. |
| `AppVersion` | string | Aetheris version used for `MinAppVersion` checks. Defaults to the current library version. |
| `Root` | string | Data folder prefix. Defaults to `aetheris`. |
| `Sources` | array | Catalog sources added before the initial refresh. |
| `AutoRefresh` | boolean | Fetch the catalog when the page is created. Defaults to `true`. |
| `Timeout` | number | Per-source fetch timeout in seconds. Defaults to `10`. |
| `PageSize` | number | Cards rendered per page, clamped to 1–96. Defaults to `16`. |
| `Store` | table | Advanced: use an existing `HubStore` instance. |
| `Catalog` | table | Advanced: use an existing `HubCatalog` instance. |
| `Runner` | table | Advanced: use an existing `HubRunner` instance. |

## Adding items

`page:Plugin(def)`, `page:Script(def)`, `page:UIConfig(def)` and `page:AddItem(def)` add an item to the current page. They return the normalized definition, or `nil` plus an error message. `Plugin`, `Script` and `UIConfig` reject a definition whose `Kind` does not match the method; `AddItem` uses the definition's `Kind` field. Plugins are written to disk by **Install** or **Update** (save-only); **Load** applies the saved config. UI configs are written and applied by **Apply**. Scripts are never installed or saved to disk by the Hub UI: **Run** resolves the code and runs it after consent.

### Definition fields

| Key | Type | Description |
| --- | --- | --- |
| `Id` | string | Stable ID. If omitted, Aetheris builds `<kind>:<slug(Name)>`. |
| `Name` | string | Display name. Required. `Title` is accepted as an alias. |
| `Kind` | `"plugin"`, `"script"` or `"uiconfig"` | Set automatically by `Plugin`, `Script` and `UIConfig`; `AddItem` uses this field. `Type` is accepted as an alias; aliases such as `ui-config`, `ui_config` and `uiconfigs` normalize to `uiconfig`. |
| `Description` | string | Card description. `Desc` is accepted as an alias. |
| `Author` | string | Shown in the card author row. `Creator` is accepted as an alias. |
| `AuthorSubtitle` | string | Short optional label after the author name, capped at 48 characters. `AuthorTag` and `AuthorTitle` are accepted as aliases. |
| `Verified` | boolean | Shows the blue badge-check in the card's top-right controls (same center Y as the copy button) and a `Verified` chip. |
| `Image` | number or string | Full-bleed top image spanning the card width and fading out toward the bottom. Numbers and numeric strings become `rbxassetid://<id>`; `rbxassetid://`, `rbxasset://` and `rbxthumb://` values are kept. When unset or invalid, a game-specific item uses the game thumbnail (`rbxthumb://type=GameThumbnail&id=<first numeric gameId>&w=480&h=270`); universal items fall back to `rbxassetid://129285684257756`. `ImageId`, `Banner`, `BannerImage`, `Thumbnail` and `Cover` are accepted as aliases. |
| `Icon` | string | Any key from [Icons](utilities/icons.md). Falls back to a package icon for plugins, a code icon for scripts and a sliders icon for UI configs. |
| `Version` | string | Version string. Defaults to `0.0.0`. |
| `Category` | string | Used by the category filter. `Group` is accepted as an alias. |
| `Tags` | array | Searchable tags, normalized and deduplicated. |
| `GameIds` | array | Game IDs the item works on. Empty or omitted means universal. `Games` and `Game` are accepted as aliases (a single number or string is also accepted). See [Targeting games](#targeting-games-gameids--universal). |
| `Universal` | boolean | Make the item available in every game. `Universal = true` wins over a non-empty `GameIds`. |
| `AddedAt` / `UpdatedAt` | number or string | Unix time or a `YYYY-MM-DD` date. `Updated` is accepted as an alias. |
| `Dependencies` | array | IDs this item depends on. `Depends` is accepted as an alias. |
| `MinAppVersion` | string | Minimum Aetheris version, for example `1.16.0`. |
| `Changelog` | array | Short changelog lines. `Changes` is accepted as an alias. |
| `Checksum` | string | SHA-256 hex digest of `Code`. `SHA256` and `Hash` are accepted as aliases. Scripts only; code fields are cleared for plugins and UI configs. |
| `Code` | string | Script source. Required for a script unless `CodeUrl` is set. |
| `CodeUrl` | string | HTTP(S) URL to download the script source from. |
| `Config` | table | Default plugin config or the UI settings for a UIConfig. For plugins it must be a JSON object and may hold a `UI` block plus game keys such as `Spots`; for UI configs it may wrap the flat settings in `UI`, `UISettings` or `Ui`, list valid flat UI keys directly, or carry ConfigManager keys (`_theme` and dotted control keys such as `Interface.UI Scale`). `DefaultConfig` and `Data` are accepted as aliases; a UIConfig also accepts `UIConfig`, `UISettings` or `UI` at the definition top level. |
| `Aliases` | array | Old IDs or names that should still resolve to this item. `OldNames` and `RenamedFrom` are accepted. |
| `Supersedes` | array | Old IDs to remove from the catalog while keeping them as aliases. |

IDs are stable and case-insensitive. Two different items may share a display name, but both are flagged **DUPLICATE NAME** and they remain separate. A filename collision between different IDs is rejected during install.

```lua
local gameId = game.PlaceId

page:Plugin({
	Id = "plugin:my-helper",
	Name = "My Helper",
	Description = "A small plugin for this game.",
	Version = "1.0.0",
	GameIds = { gameId },
	Config = { enabled = true },
})

page:Script({
	Id = "script:hello",
	Name = "Hello",
	Description = "Prints once after you confirm the Run prompt.",
	Version = "1.0.0",
	GameIds = { gameId },
	Code = [[
print("[My Script] hello from the hub")
return function()
	print("[My Script] cleanup")
end
]],
})

page:UIConfig({
	Id = "uiconfig:compact-obsidian",
	Name = "Compact Obsidian",
	Description = "Sets the Aetheris window to Obsidian with a compact layout.",
	Version = "1.0.0",
	GameIds = { gameId },
	Config = {
		UI = {
			Theme = "Obsidian",
			UIScale = 1.1,
			CompactMode = "always",
			SpinsEnabled = false,
		},
	},
})
```

## Targeting games (GameIds / Universal)

Each item carries a list of game IDs it works on. The page compares them with its own `GameId`, which defaults to the running game's `game.PlaceId`:

- `GameIds = { 1234567890 }` (or `Game = 1234567890`, or `Games = { 1234567890, "987654321" }`): the item is scoped to those games. Numeric and string IDs are both accepted and normalized to strings. The card meta line shows `Game 1234567890`, and the **Scope** filter treats it as this game only when the IDs match the page.
- `GameIds = {}` or omitted: the item is universal and available in every game.
- `Universal = true`: also makes the item available in every game. It wins even when `GameIds` is non-empty, so `{ GameIds = { 123 }, Universal = true }` is universal.
- When the item's games do not include the page's `GameId`, it is still listed in the **All** scope, but its primary action (**Install**, **Run** or **Apply**) is disabled with `Not available for this game`, and installs return `game-mismatch`.

Inside your own game script, `GameIds = { game.PlaceId }` always matches the page default and uses the current game's thumbnail when `Image` is unset. For a catalog shared with other players, write the target place IDs as literal numbers instead - the IDs the target game passes to `game.PlaceId` (and what the page shows as `GameId` if you pass `GameId = ...` explicitly). Universal utilities omit `GameIds` or set `Universal = true`.

## UI Configs

A **UIConfig** is a Hub item that imports JSON UI settings and applies them to the current Aetheris window. It is not a regular Aetheris component. Install stores its normalized JSON config in the game's plugin folder under `Kind = "uiconfig"` (records with an older `Kind = "plugin"` also apply their ConfigManager keys through the same path). The primary button always reads **Apply**: when the config is not installed yet, or a newer version is available, pressing it installs/updates the record and applies it; when the installed version is current, pressing it re-applies the saved config. UI configs carry either a flat `UI` settings block (see [Built-in UI keys](#built-in-ui-keys)) or ConfigManager keys (`_theme` and dotted section keys such as `Interface.UI Scale`, `Compact Mode.RadioButtonGroup` and `Visuals.Aurora Transparency`), or both.

```json
{
	"uiconfigs": [
		{
			"Id": "uiconfig:compact-obsidian",
			"Name": "Compact Obsidian",
			"Version": "1.0.0",
			"GameIds": [1234567890],
			"Author": "Me",
			"Description": "Sets the Aetheris window to Obsidian with a compact layout.",
			"Config": {
				"UI": {
					"Theme": "Obsidian",
					"UIScale": 1.1,
					"CompactMode": "always",
					"SpinsEnabled": false
				}
			}
		}
	]
}
```

`HubSchema.NormalizeUIConfigConfig` accepts the config wrapped in `UI`, `UISettings` or `Ui`, as a table of flat UI keys directly, or as ConfigManager keys (`_theme` plus dotted keys). Flat UI keys are canonicalized into `{ UI = ... }`: only the built-in UI keys listed under [Built-in UI keys](#built-in-ui-keys) are kept, unknown flat keys are dropped, numbers are clamped, choices are lowercased and single-character `MinimizeKey` values are uppercased. `_theme` and every dotted key are deep-cloned and preserved so the Hub can pass them to `window.ConfigManager:Apply`. A config with no valid UI setting and no valid ConfigManager key is rejected with `UIConfig Config has no valid UI settings`. UI configs never ask for script consent, never carry script code and never receive game keys such as `Spots`; applying one runs the built-in `UI` applier and the ConfigManager bridge, and skips `OnApplyPlugin` subscribers.

## Catalog sources

A source is a table with an `Id` and a `Type`. The source types are:

| Type | Required fields | What it loads |
| --- | --- | --- |
| `inline` | `Items` | A list or manifest already in memory. `Entries` and `Data` are accepted as aliases. |
| `json` | `Url` | A JSON list, single definition or manifest from an HTTP(S) URL. |
| `raw` | `Url` | Alias for `json`, for a raw JSON endpoint. |
| `manifest` | `Url` | A JSON object with `plugins`, `scripts`, `uiconfigs` or `items` lists. |
| `github` | `Repo` | Raw JSON files from a repository. Set `Branch`, `Path` or `Paths`; without a path it lists the branch root and reads its `.json` files. |
| `custom` | `Fetch` | Entries returned by your own function. |

A JSON catalog can be a top-level list, a single definition, or a manifest:

```json
{
	"plugins": [
		{
			"Id": "plugin:speed",
			"Name": "Speed",
			"Version": "1.0.0",
			"GameIds": [1234567890],
			"Config": { "speed": 24 }
		}
	],
	"scripts": [
		{
			"Id": "script:hello",
			"Name": "Hello",
			"Version": "1.0.0",
			"GameIds": [1234567890],
			"Code": "print('hi')"
		}
	],
	"uiconfigs": [
		{
			"Id": "uiconfig:compact-obsidian",
			"Name": "Compact Obsidian",
			"Version": "1.0.0",
			"GameIds": [1234567890],
			"Config": { "UI": { "Theme": "Obsidian", "CompactMode": "always" } }
		}
	]
}
```

Manifest list aliases: `plugins`/`Plugins`, `scripts`/`Scripts`, `uiconfigs`/`UIConfigs`/`UiConfigs`/`ui-configs`/`ui_configs`, and `items`/`Items`/`entries`/`Entries`. Entries in a named list get that list's `Kind` when they do not set one.

### Registering a source

```lua
page:AddSource({
	Id = "community",
	Name = "Community catalog",
	Type = "json",
	Url = "https://example.com/aetheris/catalog.json",
})

page:Refresh(function(result)
	print("catalog status:", result.status, "items:", #result.defs)
end)
```

`AddSource` only registers the source; it does not fetch it. `RemoveSource` removes it and refreshes the page. `Refresh` accepts an optional options table and a callback:

```lua
page:Refresh({
	Force = true, -- ignore a fresh cache entry
	SourceId = "community", -- refresh one source
	Timeout = 8,
}, function(result)
	for _, issue in ipairs(result.issues) do
		warn(issue.code, issue.message)
	end
end)
```

The catalog reports `ready`, `partial`, `error`, `empty`, `cancelled` or `loading`. Each source is isolated: one failing source does not hide the others, and a failed fetch falls back to its last cached copy when one exists.

### Custom providers

A `custom` source can return entries directly:

```lua
page:AddSource({
	Id = "my-api",
	Type = "custom",
	Fetch = function(ctx)
		local body = ctx.Fetch("https://example.com/catalog.json")
		return ctx.Json.decode(body)
	end,
})
```

The function receives a context with `Fetch(url, headers)`, `Json`, `Now`, `AppVersion` and `GameId`. Return a list of definitions, or `entries, issues` when you also want to report non-fatal problems. Advanced code can register a named provider once:

```lua
Aetheris.HubCatalog.RegisterProvider("my-api", function(ctx)
	return ctx.Json.decode(ctx.Fetch("https://example.com/catalog.json"))
end)

page:AddSource({ Id = "my-api", Type = "my-api" })
```

### Caching and offline behaviour

Source data is cached under `aetheris/cache/sources/`. A cache entry is reused for up to 24 hours by default; pass `Force = true` to bypass it, `NoCache = true` to skip writing a new cache, or `MaxCacheAge` to change the age limit. On startup the page hydrates from cache before the first fetch, so an offline client still shows the last known catalog.

## Page controller

| Method | Description |
| --- | --- |
| `:Plugin(def)` | Add or replace a local plugin definition. Returns the normalized definition or `nil, err`. |
| `:Script(def)` | Add or replace a local script definition. Returns the normalized definition or `nil, err`. |
| `:UIConfig(def)` | Add or replace a local UI config definition. Returns the normalized definition or `nil, err`. |
| `:AddItem(def)` | Add any of the three kinds, using `Kind` to decide. Returns the normalized definition or `nil, err`. |
| `:AddSource(def)` | Register a source. Returns the source or `nil, err`; call `:Refresh()` to fetch it. |
| `:RemoveSource(id)` | Remove a source and refresh the page. Returns whether it existed. |
| `:Refresh(callback?)` | Force a catalog refresh. The callback receives the catalog result. |
| `:GetInstalledPlugins()` | The plugin records installed for this game. |
| `:GetInstalledUIConfigs()` | The UIConfig records installed for this game. |
| `:GetScripts()` | Legacy installed script records; the Hub UI no longer installs or saves scripts. |
| `:GetLibrary()` | The bookmark/favorite/recent/install library. |
| `:GetRunner()` | The `HubRunner` that owns consent and running scripts. |
| `:GetStore()` | The `HubStore` that owns the files on disk. |
| `:GetCatalog()` | The `HubCatalog` that owns sources and caching. |
| `:GetState()` | A snapshot of definitions, filters, issues, library, sources and install state (including `InstalledUIConfigs` and `InstalledUIConfigsById`). |
| `:OnChange(fn)` | Subscribe to page changes. `fn(page, snapshot)` runs after a change; returns an unsubscribe function. |
| `:ApplyPlugin(def, config?)` | Normalize and apply a plugin or UIConfig config. Every config runs the built-in flat `UI` applier first; plugins then notify every `OnApplyPlugin` subscriber. The ConfigManager bridge (`_theme` and dotted keys) runs for UI configs, and for plugins when no subscriber is registered. Uses the saved config when `config` is omitted. Returns `true, settings, info` or `false, err, settings?, info?`. |
| `:OnApplyPlugin(fn)` | Subscribe to plugin applies. `fn(def, settings, page)` runs after the built-in UI settings are applied for plugins; a subscriber error fails the apply and is reported. UI configs do not notify subscribers. Returns an unsubscribe function. |
| `:Destroy()` | Stop scripts, cancel the catalog, disconnect callbacks and destroy the page. |

## What gets stored

| Path | Contents |
| --- | --- |
| `aetheris/games/<gameId>/plugins/<name>.json` | Installed plugin or UIConfig metadata (`Kind` is `plugin` or `uiconfig`) and its current `Config`. |
| `aetheris/scripts/<name>.json` | Legacy script records from before Run-only scripts; the Hub UI no longer writes or reads these to run. |
| `aetheris/library/library.json` | Bookmark, favorite, last-used and install bookkeeping. Installing, updating, restoring, using or favoriting an item does not bookmark it automatically; only the bookmark circle (or `HubStore:SetSaved`) changes the bookmark flag. |
| `aetheris/cache/sources/<key>.json` | Last successful catalog data per source. |
| `aetheris/archive/...` | Removed plugin and UI config records kept for recovery (legacy script archives remain readable). |

Writes go through a temporary file, a verified readback and a backup copy; a malformed file is moved aside as `.corrupt` and a `.tmp` or `.bak` copy is recovered when possible. File names are derived from the item name with traversal characters and unsafe characters removed. Without an executor file API, installs and saves return an error instead of crashing. Shared folder scans report records with an unknown `Kind` as `invalid-kind` issues instead of loading them as plugins.

## Running scripts safely

Pressing **Run** never installs or saves a script: the script's code is resolved in memory (`Code`, or downloaded from `CodeUrl`) and executed through `HubRunner` with the current `GameId` and `AppVersion`. The button reads **Run** on idle cards and **Stop** while the script is running. **Run** checks the game scope, `MinAppVersion` and checksum, then asks through `window:UINotification` before executing anything.

- Consent is stored per script ID and per SHA-256 hash of the exact code. A changed or updated code requires a new confirmation.
- `CodeUrl` sources are downloaded on each run, so the checksum and consent apply to the bytes that will run.
- Compile, runtime, checksum, compatibility and consent failures are reported with the failing phase and, where available, a traceback.
- **Stop** cancels a running script. A script may return a cleanup function, or a table with `Destroy`, `Cleanup`, `Stop` or `Disconnect`, which runs after a successful completion.
- If the executor does not expose `loadstring`, the script is not run and the page reports the compile failure.
- Running a script records its last-used time in the library without bookmarking it.

Scripts execute with the same permissions as the UI. Only run catalogs you trust.

## Plugin and UIConfig configs

Plugins and UI configs store a JSON config. Installing or updating a plugin only saves its record and config in the game's plugin folder; updating to a newer catalog version replaces the saved config with the new catalog `Config` (same-version updates and `SavePluginConfig` keep the installed config), and pressing **Load** on an installed plugin applies the saved config through `page:ApplyPlugin`, as does calling `page:ApplyPlugin` directly. A UI config always shows **Apply**: an uninstalled or outdated UI config is saved with the new catalog config and applied, and a current one is re-applied from its saved record. Applying runs in these steps:

1. The raw config is validated: `HubSchema.NormalizePluginSettings(rawConfig)` for plugins, `HubSchema.NormalizeUIConfigConfig(rawConfig)` for UI configs.
2. Known flat `UI` keys are applied to the current Aetheris window and `SettingsStore`, and flushed to disk.
3. For plugins only, every subscriber registered with `page:OnApplyPlugin(fn)` receives `(def, settings, page)`. Game integrations use this step for their own keys, such as Exulus smart-farm `Spots` and ConfigManager settings. UI configs skip this step.
4. ConfigManager keys (`_theme` and dotted keys such as `Interface.UI Scale` or `Compact Mode.RadioButtonGroup`) are encoded and passed to `window.ConfigManager:Apply` so registered settings controls update and run their callbacks. This bridge always runs for UI configs and for plugins that have no `OnApplyPlugin` subscriber; when a game subscriber is registered it receives the same settings and is responsible for applying them (Exulus calls `window.ConfigManager:Apply` itself), avoiding duplicate theme sounds or settings toasts.

`NormalizePluginSettings` accepts the UI block under `UI`, `UISettings` or `Ui` and canonicalizes it to `UI`. Unknown UI keys and invalid values are dropped, numbers are clamped, choices are lowercased and single-character `MinimizeKey` values are uppercased. Any other keys, including `Spots` and ConfigManager dotted keys and `_theme`, are deep-cloned and passed through untouched (cycles, non-finite numbers and tables deeper than 20 are dropped). A `Config.Spots` table is promoted to top-level `Spots` when top-level `Spots` is absent. `ConfigManager` accepts a bare string, number or boolean for a `Dropdown` as a single selected value, and `RadioButtonGroup` matches the exact button name first with a case-insensitive fallback.

### Built-in UI keys

| Key | Type / values | Effect |
| --- | --- | --- |
| `Theme` | theme name or `Default` | `window:SetTheme` |
| `UIScale` | number 0.8–1.25 | Scales the main window and stores `UIScale` |
| `Font` | `Constants.FontChoices` value or name | `window:SetFont` |
| `CompactMode` | `auto`, `always`, `never` | Stores `CompactMode` and re-resolves window compaction |
| `PillPosition` | `right`, `left`, `top`, `bottom` | Moves the window pill |
| `MinimizeKey` | string up to 32 characters | Sets the minimize hotkey |
| `Volume` | number 0–1 | Sets UI sound volume |
| `SpinsEnabled` | boolean | `Tween.SetSpinsEnabled` |
| `ConfirmClose` | boolean | Stores `ConfirmClose` |
| `AutoRefreshPlugins` | boolean | Enables or disables the 10-minute automatic Plugins page refresh |
| `MaskDisplayName` | boolean | Mask display name setting (`window:SetMaskEnabled`) |
| `AutoSaveConfigs` | boolean | Stores `AutoSaveConfigs` |
| `AutoLoadConfig` | boolean | Stores `AutoLoadConfig` |
| `AuroraEnabled` | boolean | Stores `AuroraEnabled` and toggles `window.Aurora` |
| `AuroraTransparency` | number 0.1–0.95 | Stores and applies Aurora transparency |
| `WindowWallpaperEnabled` | boolean | Toggles the window wallpaper |
| `ContentWallpaperEnabled` | boolean | Toggles the content wallpaper |
| `WallpaperTransparency` | number 0–1 | Sets wallpaper transparency |

```lua
page:Plugin({
	Id = "plugin:my-helper",
	Name = "My Helper",
	Description = "A small plugin for this game.",
	Version = "1.0.0",
	GameIds = { game.PlaceId },
	Config = {
		enabled = true,
		UI = { CompactMode = "auto", SpinsEnabled = true },
		Spots = {
			["Demo Boss"] = {
				cheese = { x = 0, y = 10, z = 0 },
				safe = { x = 0, y = 10, z = 6 },
			},
		},
	},
})

page:OnApplyPlugin(function(def, settings)
	if type(settings.Spots) ~= "table" then
		return
	end
	-- In Exulus this calls cfg.smartConfigApply(settings.Spots, "Plugin: " .. def.Name, true).
	print("Applying spots for", def.Name)
end)
```

`page:ApplyPlugin(def, config?)` can be called directly with an explicit config or without one to re-apply the saved record. It accepts plugin definitions and UI config definitions (scripts are refused). It returns `true, settings, info` on success, or `false, err, settings?, info?` when the UI applier, a plugin subscriber or the ConfigManager bridge errors (subscriber errors are pcall-isolated and joined into `err`). `info` carries `UISettingsApplied`, `UISettingsSkipped`, `ConfigManagerApplied`, `ConfigManagerSkipped` and `Subscribers`; for UI configs `Subscribers` is always 0. The card status line reports the applied summary (including the number of config settings applied) or a warning with the error text.

## UI

The page is built around the current theme and repaints on a live theme switch. Cards keep the Forge gradient look with a near-square vertical shape: a rounded 16 px gradient card with a hover lift and **no** `UIStroke`, **no Views/Likes/Runs stats**. A full-bleed top image spans the card width and fades out into the card background toward the bottom; the item title sits on the faded image and spans the full inner width, with the author row below. Optional Aetheris `AuthorSubtitle` and `Verified` badges are kept.

The grid is responsive with **3 to 5 columns** (`MIN_COLUMNS = 3`, `MAX_COLUMNS = 5`): columns are `clamp(floor((gridWidth + 10) / (190 + 10)), 3, 5)`. The cell width is the available width divided by columns, rounded down to a multiple of 8 with a 144 px minimum; the grid gap is 10 px. The card height is `max(cellWidth + 12, 208)` (near-square: 232 -> 244, 192 -> 208), with `titleTop = cardHeight - 170` and image height `min(cardHeight, titleTop + 36)`. The grid re-renders when the column/cell layout bucket changes, and a width change waits `0.12` s (`LAYOUT_SETTLE_SECONDS`) after the resize settles before rebuilding the cards, so dragging the resize handle does not flicker card rebuilds. The image covers the top full width (`x = 0`, size `(1, 0, 0, imageHeight)`) inside a transparent 16 px-corner clipped holder with a matching 16 px corner on the `ImageLabel` itself, uses `ScaleType.Crop`, and fills with `Image` (or the game-thumbnail / default fallback). A vertical `UIGradient` fades the image alpha toward the bottom (`Transparency` keypoints `0 -> 0`, `0.3 -> 0.04`, `0.55 -> 0.38`, `0.8 -> 0.85`, `1 -> 1`), so it blends into the card gradient behind the title and author area.

The body block is 170 px tall and is positioned at `(padding, titleTop)` so the title overlays the faded image. It contains, from top (y offsets inside the body):

- **Coords from top:** header 0–24, author 27–43, meta 45–57, chips 60–76, description 80–116, inline error 118–130, actions 134–160, with 10 px bottom padding.
- **Header:** the title is a transparent clickable button filling the full inner width over the faded image, vertically centered, and opens the item's details toast/status when pressed. The 24 px circular copy/ID button sits top-right over the image at `UDim2.new(1, -12, 0, 12)` (center y = 24) and copies the item ID, or shows it in the status line when `setclipboard` is unavailable. When `Verified = true`, a 14 px blue badge-check sits to the left of the copy button (6 px gap, right edge at `x = 1, -42`, center y = 24), so the verified icon and copy button share the exact same center Y. The author mini verified check stays in the author row.
- **Author row:** a 16 px round avatar, author name, optional mini verified check and `AuthorSubtitle`.
- **Meta line:** `Universal, updated 1y ago` or `Game 1234567890, updated ...`.
- **Chips:** up to four status/tag chips (`Verified`, install/update/running state, `#tag`).
- **Description and error:** a three-line description that shortens on narrow cells and an inline error line.
- **Action row:** the primary pill is a compact fixed-width pill, never stretched full width: 84 px wide (74 px when the body inner width is below 200 px), 26 px tall, 13 px radius, fixed left 11 px icon and truncating label. It uses the light variant for plugins and a tinted variant in the kind colour for scripts (sky blue) and UI configs (purple). Labels are Install -> Update -> Load (plugin: Install saves, Update replaces the record and saved config with the newer catalog version, Load applies the saved config); Run <-> Stop while running (script: Run resolves code and executes with consent, never installing or saving); Apply always (UIConfig: installs/applies when missing or newer, re-applies the saved config when current). Circular buttons sit to the right of the pill and hold at most three actions: favorite heart, bookmark, and either a trash/remove button when the item is installed (plugin or UI config) or an info button otherwise (shows details). Installing or updating a plugin still only saves it; press **Load** to apply. Circle sizes step 24/4 when the body inner width is at least 200 px, 22/4 from 180 px, else 20/4, with 14/12/11 px icons. The row fits when `primaryWidth + 4 + count*size + (count-1)*gap <= innerWidth`; otherwise optional circles are dropped in order favorite, bookmark, info, trash until it fits (trash is always kept last when present).

Card buttons — the primary pill and the circular buttons — play hover/press `UIScale` animations (`HoverIn` 1.03, `PressIn` 0.96, `HoverOut` and `PressOut`) alongside their existing color tweens. Shell buttons (search clear, Sort, Refresh, Filters, Clear filters, Load more) are borderless `Modern` buttons: no `UIStroke` and no `UIScale`; hover and press tween fill colour and transparency toward a light tint of the theme text colour, so rendered text never snaps. The search glyph brightens on focus (image transparency 0.25 -> 0.08) alongside the fill/stroke focus recipe. Filter popup controls (header close, segmented controls, quick toggles, facets and footer actions) use colour-only hover so rendered text never snaps.

Search covers IDs, names, descriptions, authors, author subtitles, categories, tags, versions, game IDs, aliases, dependencies and changelogs. The toolbar keeps Search, Sort, Refresh and Filters. Active filter chips appear under the status/source line with a `Clear all` chip, and the popup controls stay in sync. Sort options are recently added, recently updated, alphabetical, recently used and favorites first. Large catalogs are paginated with a **Load more** button (`PageSize` cards per page, default 16). Dynamic renders only replace `GuiObject` children so the chip row, filter grids and card grid keep their layouts.

Filters open from the **Filters** button as a centered popup in `Window.PopUpsFolder` in the Novoline glass style: opaque at rest with a 20 px corner, vertical sheen, accent aura, 40 px blur shadow offset (0, 12) resting at 0.28, a circular 30 px accent-tinted header tile with a `list-filter` glyph and circular corner, a 14 px SemiBold title at `(56, 8)`, an 11 px Medium muted subtitle `Narrow down the catalog.` at `(56, 26)`, the divider at y 50 under a 58 px header, and a 30 px circular neutral close button (0.55 rest / 0.4 hover, 14 px `x` glyph 0.3 rest / 0). It keeps the responsive 0.611x0.8 scale with a 320x0..368x480 constraint (the same shell width and height cap as UINotification) and has no backdrop. Opening plays `Sound.Play("Notification")`, runs `PopupSurface.ChromeIn`, tweens the popup and shadow in with `Tween.Play(..., "Fast")` and brings the shadow to 0.28. Closing runs `PopupSurface.ChromeOut`, fades the shadow to 1 and destroys the popup after a 0.35 s delay guarded by a close token so reopening cancels the pending close. The footer is a neutral 0.82 strip with bottom corners and a top accent divider, holding right-aligned 92x30 full-radius pills in a transparent `HubFilterFooterButtons` row frame (`Position` 16 px side inset, 7 px gap, horizontal right-aligned `UIListLayout` ordered by `LayoutOrder`): Reset first (neutral fill 0.25 / hover 0.10, text 0.15..0.4 rest / title hover) and Done second (PrimaryColor fill, contrast text, white-to-grey 90 deg sheen, UIShadow blur 22 offset (0, 3) at 0.84 rest / blur 32 at 0.32 hover). Rail headings are 10 px uppercase muted labels; segmented controls use 11 px labels with a stronger accent tint when active; quick toggles are 26 px high with 9 px corners, an 8 px dot and 11 px labels; facets use 9 px corners, accent tint on active, and colour-only hover; the search bar clears with an undo glyph button.

Outside-click closing uses the same recipe as `UINotification`: a `UserInputService.InputBegan` connection handles `MouseButton1` and `Touch`, ignores `gameProcessed` input, hit-tests the popup rectangle, and falls back to `PlayerGui:GetGuiObjectsAtPosition`. Clicks inside the Filters button rectangle are ignored so the button toggles the popup instead of closing and reopening it. The connection is disconnected when the popup closes, when the page is destroyed and on a theme rebuild, and it is removed entirely with the backdrop. The popup contains Type (`All`, `Plugins`, `Scripts`, `UI Configs`) and Scope segmented controls, quick filters (Bookmarked, Favorites, Installed, Update available, Verified, Recently added, Recently updated), and scrollable Categories and Tags grids with `ScrollBar.Attach` and cleanup through `ScrollBar.Destroy`, with Reset and Done in the footer. The quick filter grid lays out two columns, 26 px rows and 6 px gaps, sizing its frame to seven items (122 px) and growing with more. Active filters appear as removable chips (`Bookmarked`, `Favorites only`, `Installed only`, `Update available`, `Verified only`, etc.) next to `Clear all`. Bookmarked matches `Saved` (also accepted as `state.Bookmarked` in `HubSchema.MatchesState`); Installed matches items with an install record for the current `GameId` (scripts never match); Update available matches installed plugins/UI configs whose catalog version is newer than the installed version.

Scrollbars are guarded against the destroyed/locked-parent crash (`The Parent property of ScrollBar_30 is locked, current parent: NULL, new parent HubFilterPopup`): `ScrollBar.Attach` tracks its connections and the holder's `Destroying` signal, every update checks destroyed/holder-destroyed guards, and parent assignment runs in a `pcall` that tears the scrollbar down safely if the holder is locked or gone. `ScrollBar.Destroy` is idempotent and cancels linger and drag connections. `ScrollBar.DismissAll()` fades every visible scrollbar out (and cancels drag/linger), and `ScrollBar.RestoreAll()` brings them back; `Window:minimizeWindow` calls `DismissAll()` and `Window:restoreWindow` calls `RestoreAll()`, so scrollbars fade out when the UI is minimized while visible.

## Tests

The pure Hub and support modules have Lune coverage for schema normalization (including UIConfig kinds/config normalization, flat and ConfigManager dotted keys, and game-thumbnail fallback), plugin settings validation, checksums, filtering and sorting (including Bookmarked, Installed, Update available and Verified), storage recovery, bookmark/favorite/used semantics, plugin/UIConfig separation, catalog caching/manifests/timeouts, runner consent and errors, `IconProvider` fallback and Fluent data, `SearchStore` scope separation and `PremiumMode` verification and lock sources:

```powershell
.\tools\lune.exe run tests\hub_test.luau
```

`tests/bench.luau` benchmarks those pure modules (Hub schema helpers, `IconProvider`, `SearchStore` and `PremiumMode`) against recorded baselines and exits non-zero when a result is wrong or a run exceeds its budget:

```powershell
.\tools\lune.exe run tests\bench.luau
```

Studio-only behaviour — Instance counts, GC heap, popup layout and fade timings — is not covered by these Lune runs; the Benchmark tab in `example/Aetheris_Test.client.luau` reports those numbers in a live session.

See [API Reference](api-reference.md) for the exported Hub modules and [Window](window.md) for `window:Plugins`.
