# Key System

Passing a `KeySystem` table to `CreateWindow` gates the window behind a key. Before anything builds, Aetheris shows a combined loading and key card: it warms the UI assets and sounds, starts your key services, checks for a saved key, then asks for one if needed.

```lua
local window = Aetheris:CreateWindow({
	Title = "My Script",
	KeySystem = {
		Key = "hello",
		SaveKey = true,
		URL = "https://example.com/getkey",
		Discord = { Link = "https://dsc.gg/saintx", Id = "1234567890" },
	},
})
```

If the card is closed without a valid key, `CreateWindow` returns `nil` and your window never opens — check the result if your script needs to know.

## Options

| Key | Type | What it does |
| --- | --- | --- |
| `Key` | string, table or function | One key, a list of keys, or `function(key) return valid, reason end`. |
| `API` | table | Key services to validate against. See below. |
| `URL` | string | Link the "Get a key" button copies when no service provides one. |
| `Discord` | string or table | Invite the Discord card copies. A table can add `Id` for live member counts and `Image` for a logo shown in the card's tile. |
| `SaveKey` | boolean | Remember an accepted key and skip the prompt next launch. |
| `Background` | string or number | Artwork that fades from the left edge across the card, cropped to the full height and drawn untinted (white) so its colours stay as uploaded. Must be an Image asset id (not a Decal id). Without it the left half keeps the brand mark from `CreateWindow`'s `BrandImage`. |
| `Premium` | string or table | Purchase card under the key column. A string is the link; a table can add `Title` and `Description`. |

`Background`, `Discord.Image` and `Premium` accept a numeric asset id or a full `rbxassetid://` string. Artwork fields need an Image asset id, not a Decal id.

The card itself takes the window's `Title`, `Theme` and `DragStyle`, is draggable (the loading-only screen follows `DragStyle` too), and has an X in the top-right corner to bail out. The brand marks and wallpaper are drawn untinted (white), so the uploaded artwork keeps its own colours.

## Side cards

The key phase puts a stack of translucent cards down the left side, themed from the live theme's neutral, accent and text colours:

- **Executor card** — a terminal tile, the detected executor name and a capability pill (`Full`, `Limited` or `Restricted`) tinted in its status colour, with a short hint underneath.
- **Discord card** (when `Discord` is set) — a 64 px tile (your `Image` or the Discord glyph), the server name, live online/member counts and a refresh button that re-fetches stats; clicking the card copies the invite.
- **Premium card** (when `Premium` is set) — a gold crown tile, your `Title`/`Description` and a circular arrow; clicking the card copies the purchase link.

## Key services

Each `API` entry has a `Type`:

| Type | Fields | Notes |
| --- | --- | --- |
| `"Platoboost"` | `ServiceId`, `Secret` | `UseNonce = false` opts out of nonce checking. |
| `"Panda"` | `ServiceId` | |
| `"Custom"` | `Validate`, `GetLink` | `Validate(key)` returns `valid, reason`; `GetLink()` returns the key URL. |
| `"Stub"` | — | Never validates; useful while wiring things up. |

```lua
KeySystem = {
	API = {
		{ Type = "Platoboost", ServiceId = 1234, Secret = "..." },
		{ Type = "Custom", Validate = function(key)
			return key == "admin", "ask in discord"
		end },
	},
}
```

A key is accepted if any source says it's valid — the static `Key` or any service.

## Saved keys

With `SaveKey = true` an accepted key is written to `Aetheris/Keys/<placeId>.json` and re-checked on the next launch. If it's no longer valid the card says so and asks for a new one. The record also tracks how many checks passed and failed, visible from the Information card.

Without a file API the record can't be stored, so the key is asked for every launch.

## The loading card

The loading phase does real work and reports it on the progress bar:

1. **Preparing wallpapers** — preloads every gallery thumbnail plus the active theme's full Roblox wallpaper, so the Themes tab and shell open without a cold decode.
2. **Loading assets** — preloads the icons and images the UI paints with.
3. **Loading sounds** — preloads every UI sound.
4. **Starting key services** — initialises each entry in `API`.
5. **Checking saved key** — re-validates a stored key, if any.

The card shows the running step in a status row (step icon, title, step counter and a solid accent high-contrast percent chip), a thin progress rail with a moving highlight, and a task list whose rows fill in as each step finishes: a tinted tile and `Working`, then a check and `Done`. The list is built from the same steps, so it always matches what is actually running.

The left splash shows the untinted brand mark, the window title and, when `Version` is set, a high-contrast accent version pill.

If you configured a `KeySystem` with nothing to validate against, the card runs the loading phase and then continues straight into the window.
