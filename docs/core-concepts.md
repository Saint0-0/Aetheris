# Core Concepts

Four ideas: the window, tabs, sections, and the theme that paints all of them.

## Window

`Aetheris:CreateWindow(settings)` builds everything at runtime with `Instance.new` and returns one object that owns the gui, the settings store and the popups. Nothing is pre-built, so there are no image assets to import beyond the icon ids.

```lua
local window = Aetheris:CreateWindow({ Title = "My Script" })
```

## Tabs

Tabs are the sidebar entries. Each one is a page with its own sections, and the search box filters every page in the active scope at once.

```lua
local home = window:Tab("Home", Aetheris.Icons.house)
local combat = window:Tab("Combat", Aetheris.Icons.swords)
window:Divider() -- thin separator between tabs
```

The first tab opens active. Pass `Active = true` to pick a different starting tab. A tab takes `Locked = true` with an optional `LockReason` for a permanent lock, or `Premium = true` to follow `window:SetPremiumMode()`. Locked tabs cannot be selected and the window falls back to an unlocked one if the active tab gets locked.

Search covers every page in the active scope, so a match on another page is not hidden: it shows up on the current page in an **Also found on other pages** board, and the page title summarizes the result count across pages. The main tabs and the settings pages each keep their own query while you switch between them.

## Sections

A section is the card inside a tab that holds your components. Tabs have two columns, so a section takes `Side = "Left"` (default) or `"Right"`.

```lua
local section = home:Section({ Name = "Combat" })
```

Sections with a title fold from the header: click it to collapse or expand the rows while the content clips to the new height and the chevron turns. Pass `Collapsible = true` or `false` to override that default, and `Collapsed = true` to start folded. A section can also take `Premium = true` to follow premium mode. Its methods are `:SetCollapsed(bool, instant)`, `:Collapse(instant)`, `:Expand(instant)`, `:ToggleCollapsed(instant)` and `:IsCollapsed()`; a section opened by a search match reports collapsed again once the query is cleared.

```lua
local advanced = home:Section({ Name = "Advanced", Collapsed = true })
advanced:Expand(true) -- skip the fold animation
```

Sections can opt out of config saving with `NoSave = true`, which is what the settings pages do so game configs never capture UI state.

## Components

Rows go into sections: toggles, sliders, keybinds, dropdowns, and the rest. See [Components](components.md) for the full list with options and methods.

```lua
section:Toggle({ Name = "Auto farm", Callback = function(on) end })
```

Two shared rules hold everywhere:

- Every component exposes `:SetName()`, `:SetVisible()`, `:GetVisible()`, `:Destroy()`, `:Lock(reason)`, `:Unlock()`, `:IsLocked()` and `:LockReason()`. `Premium = true` ties an item to premium mode; see [Locking](components.md#locking).
- Values you set in code and values the player changes both live in memory. Window-level settings (theme, scale, volume) persist between sessions; per-component values do not persist yet.

## Themes

One theme table drives the whole window. Changing it repaints every component with a colour fade instead of a rebuild.

```lua
window:SetTheme("Riptide")
```

Custom themes merge over `Base`, so you only define the keys you want to change. See [Theming](theming.md).

## The rest

- [Window](window.md) for the frame, its options and methods.
- [Popups & Notifications](popups-and-notifications.md) for toasts, dialogs and tooltips.
- [Utilities](utilities.md) for the modules underneath: tween, sound, icons, odometer.
- [API Reference](api-reference.md) for what `require`ing Aetheris exposes.
