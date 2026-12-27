# Components

Everything you can add to a section. Each page lists the options, the methods, and a short example.

Most components also share four methods: `:SetName(string)`, `:SetVisible(bool)`, `:GetVisible()`, and `:Destroy()`. Only the extras are listed on each page.

## Locking

Every component and section also has `:Lock(reason)`, `:Unlock()`, `:IsLocked()` and `:LockReason()`. A locked row dims behind a scrim rounded to the target corners and ignores pointer input; its pill badge uses the same glass shell and golden corner gradient as popups, with no stroke. Programmatic setters such as `UpdateValue`, `SetText`, `SetValue` and `SetBind` still update the value while locked, but their callbacks stay quiet. Loading a saved config does the same: values restore without firing callbacks, and a lock does not reject them.

Locks follow the tree. Locking a tab, settings page, section or radio group locks everything under it too; a section paints one scrim over its card and its children skip their own overlays. `Unlock()` clears only the manual lock, so a premium or ancestor lock stays in place, and a manual `LockReason` wins over other lock reasons. Locking an item cancels interactions in progress, such as a slider drag, an open dropdown or a pending confirm.

Pass `Premium = true` in a section's or component's options to tie it to `window:SetPremiumMode()`. A manually locked item stays locked when premium mode turns on or off, and tabs and settings pages accept `Locked = true` with an optional `LockReason`.

```lua
local section = home:Section({ Name = "Premium", Premium = true })
local button = section:Button({ Name = "Auto sell", Premium = true, Callback = function() end })
button:Lock("Not available in this area") -- manual lock, with its own label
```

Locks are presentation only, never access control. The client can call `:Unlock()` or edit its own state, so check `window:IsPremium()` or your own conditions inside callbacks instead of trusting a lock to protect anything, and keep real gating on the server.

| Component | What it does |
| --- | --- |
| [Toggle](components/toggle.md) | On/off switch, with an optional confirm dialog. |
| [Slider](components/slider.md) | Label, value readout, percentage and reset button with a draggable pill track and spinning gradient. |
| [Stepper](components/stepper.md) | Number with plus and minus buttons. |
| [Keybind](components/keybind.md) | Captures a keyboard key. |
| [Text Input](components/text-input.md) | Single-line text field. |
| [Dropdown](components/dropdown.md) | Popup list, single or multi select. |
| [Color Picker](components/color-picker.md) | Swatch that opens the picker popup. |
| [Radio Button Group](components/radio-button-group.md) | Mutually exclusive choices. |
| [Radio Button](components/radio-button.md) | One standalone choice. |
| [Progress Bar](components/progress-bar.md) | Filled bar for min-to-max values. |
| [Status](components/status.md) | Heading plus coloured status lines. |
| [Live Stat](components/live-stat.md) | Big rolling number with a change chip. |
| [Data Table](components/data-table.md) | Field card that opens a searchable, sortable table popup. |
| [Graph](components/graph.md) | Animated line graph for streaming values. |
| [Console](components/console.md) | Scrollback log panel. |
| [Code View](components/code-view.md) | Highlighted code block, optionally editable. |
| [Video](components/video.md) | Inline video frame. |
| [Carousel](components/carousel.md) | Crossfading image and video pages. |
| [Viewport](components/viewport.md) | Renders a player's character. |
| [Button](components/button.md) | A row you click. |
| [Label](components/label.md) | One line of text in a container. |
| [Paragraph](components/paragraph.md) | Title with a description block. |
| [Divider](components/divider.md) | Thin horizontal separator. |
