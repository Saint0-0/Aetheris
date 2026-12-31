# API Reference

What requiring Aetheris gives you.

```lua
local Aetheris = loadstring(game:HttpGet("https://github.com/Saint0-0/Aetheris/releases/latest/download/Aetheris.luau"))()
```

Everything hangs off that one table, so day to day work never needs a deep require.

## Facade

| Member | Type | Description |
| --- | --- | --- |
| `Aetheris:CreateWindow(Settings)` | function | Build a window, the entry point for everything else. Returns nil plus a reason when a key system is closed before a key is accepted. |
| `Aetheris.Icons` | table | Flat local Lucide icon table, name to `rbxassetid://`. Kept for compatibility; names resolve through `IconProvider`. |
| `Aetheris.IconProvider` | table | Icon resolution: `Resolve`, `Get`, `Apply`, `LocalIcons`, `NormalizeName`, `ParseFluent` and `InstallFluentData`. See [Icons](utilities/icons.md). |
| `Aetheris.Window` | table | The Window module itself, for advanced use such as reading `Window.DragStyle`. |
| `Aetheris.ThemeManager` | table | Theme lookup and bindings: `GetTheme`, `ApplyTheme`, `Bind`, `BindColor`, `BindTransparency`, `Unbind`. `GetDebugStats` reports the binding array length, live count, dropped count and compaction threshold for benchmarks. |
| `Aetheris.ThemeDefinitions` | table | The named theme tables, one entry per theme. |
| `Aetheris.Interaction` | table | Transient interaction reset registry: `Register` and `ResetUnder`. `GetDebugStats` reports the number of roots currently holding a reset for benchmarks. |
| `Aetheris.HubSchema` | table | Pure Hub definitions: normalization, stable IDs, SHA-256 checksums, compatibility, library helpers, search and filter/sort. |
| `Aetheris.HubStore` | table | Hub persistence: per-game plugin configs, script records, library, source cache and archive. |
| `Aetheris.HubCatalog` | table | Hub catalog sources, providers, timeout handling, caching and offline fallback. |
| `Aetheris.HubRunner` | table | Consent-gated script execution, stop and run-state tracking. |
| `Aetheris.SetAuroraTexture(id)` | function | Point the aurora glow at an uploaded texture. Pass nil to go back to the built in glow. |

## CreateWindow settings

| Key | Type | Description |
| --- | --- | --- |
| `Title` | string | Window title, also used to name the close prompt. |
| `BrandImage` | string or number | Artwork used wherever the Aetheris brand mark appears (sidebar tile, loading/key card marks, theme preview). Must be an Image asset id (not a Decal id). The loading/key card draws it untinted (white). Defaults to the Aetheris logo. |
| `Background` | string, number or `false` | Artwork for the loading/key card, centred and fitted in the left panel and drawn untinted (white). Works with or without a key system. Falls back to `KeySystem.Background` when nil; a non-nil value such as `false` or an empty string disables the legacy image. |
| `Theme` | string | Theme name, defaults to `Basalt`. A theme saved by the user wins over this. |
| `AnimationStyle` | string | `"Smooth"` (default) or `"Snappy"`, chooses the minimize/restore, layout reset and close fade timing. |
| `DragStyle` | string | `"Smooth"` or `"Instant"` (default). Smooth eases the window and the loading/key card behind the pointer instead of snapping. |
| `MinimizeKey` | string | Key that minimizes the window. A single letter is uppercased, anything else must match `Enum.KeyCode.Name`. Defaults to `"M"`. |
| `Tags` | array | Up to 3 pills under the title, as plain strings or `{ Name, BackgroundColor, TextColor, AccentColor }`. |
| `SettingsPages` | array | Extra settings pages, each `{ Name, Icon, Active, Locked, LockReason, Build }`. `Build(window, tab)` fills the page. `Locked = true` blocks selection with an optional `LockReason`; sections and components inside the page can carry `Premium = true`. |
| `DefaultSettingsPage` | string | Settings page that opens first. |
| `KeySystem` | table or `true` | Key card shown before the window opens. |
| `AETHERIS_SECUREMODE` | boolean | Hardened instance naming and parenting, false by default. |
| `ScreenGuiName` | string | Name of the ScreenGui, defaults to `Aetheris`. |
| `DisplayOrder` | number | ScreenGui display order. |
| `IgnoreGuiInset` | boolean | ScreenGui ignore inset, false by default. |
| `Parent` | instance | Where the ScreenGui is parented. Without it the window uses PlayerGui, then CoreGui. |

## Window methods

| Method | Description |
| --- | --- |
| `:Tab(name, icon, opts)` | Create a tab and return it. `opts` can set `Active`, `Locked` and `LockReason`. |
| `:Plugins(name, icon, opts)` | Create a full-width Plugins & Scripts page and return its controller. See [Plugins & Scripts Hub](hub.md). |
| `:Divider()` | A sidebar divider between tabs. |
| `:SetTitle(text)` | Change the window title. |
| `:SetFont(asset)` | Swap the font family across the window and persist the choice. |
| `:SetTheme(theme, silent?)` | Switch theme at runtime, by name or by theme table. Named themes are saved. Pass `true` to skip the switch sound. |
| `:UINotification(settings)` | Show a modal confirm dialog. One at a time, the previous one is closed first. |
| `:Alert(settings)` | Neutral toast, same settings as `Toast`. |
| `:Error(settings)` | Red error toast, same settings as `Toast`. |
| `:Toast(settings)` | Toast with `Title`, `Description`, `Duration`, `Icon`, `IconColor`, `TitleColor`, `GradientColor`, `ShowBackground`, `BackgroundImage` and `Actions` (`{ Text, Callback }`). |
| `:DropdownPopUp(id, settings)` | Open the dropdown popup stored under `id`, creating it on first use. |
| `:ColorPickerPopUp(id, settings)` | Open the colour picker popup stored under `id`, creating it on first use. |
| `:Popover(settings)` | Open a non-modal anchored menu. See [Popover](popups-and-notifications/popover.md). |
| `:HidePopups()` | Close the open dialog, both popup types and any popover. |
| `:NavigateTo(name)` | Open a settings page by name first, then a sidebar tab. Returns `true` on a hit. Locked tabs are skipped. |
| `:IsPremium()` | Whether the accepted key passed `KeySystem.Premium.Check`. The window only accepts an opaque grant issued by the key screen. |
| `:IsPremiumMode()` | Whether the client premium locks are open. |
| `:SetPremiumMode(enabled)` | Lock or unlock every section and component marked `Premium = true`. Returns the new state, or `false` when enabling without a verified premium key. |
| `:CopyToClipboard(text, label)` | Copy `text` and show a confirmation toast. Returns whether the clipboard write worked. |
| `:OnDestroy(callback)` | Register cleanup that runs when the window closes, before the window tears down its tabs and state. Several callbacks can be registered. |
| `:Close()` | Close the window from code, the same teardown as the title-bar button. |
| `:Destroy()` | Run teardown hooks, fade the window out and destroy it. |

The window also carries helpers the library calls itself:

| Method | Description |
| --- | --- |
| `:ToggleMinimize()` | Minimize or restore from a stable state. |
| `:ResetLayout()` | Tween the window back to its default size and position. |
| `:SetPillPosition(side)` | Move the minimize pill and save the choice. |
| `:SetCompact(on)` | Collapse or expand the sidebar. |
| `:ApplyTheme(theme)` | Run a theme pass over the window shell. |
| `:GetActivePage()` | The page on screen: the active settings page while Settings is open, else the active tab content. |
| `:ApplySearch()` | Re-run the search box text against the current page, filtering its sections and components. |

## Plugins & Scripts Hub

`window:Plugins(...)` returns a page controller with `Plugin`, `Script`, `AddItem`, `AddSource`, `RemoveSource`, `Refresh`, `GetInstalledPlugins`, `GetScripts`, `GetLibrary`, `GetRunner`, `GetStore`, `GetCatalog`, `GetState`, `OnChange` and `Destroy`. Definitions, sources, storage and the consent flow are covered in [Plugins & Scripts Hub](hub.md).

See Components for the per component option tables and methods.
