# Key System

Passing a `KeySystem` table to `CreateWindow` gates the window behind a key. Before anything builds, Aetheris shows a combined loading and key card: it warms the UI assets and sounds, starts your key services, checks for a saved key, then asks for one if needed.

```lua
local window = Aetheris:CreateWindow({
	Title = "My Script",
	Background = 70539523986472,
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
| `Background` | string or number or `false` | Legacy location (`KeySystem.Background`) for the loading-card artwork. `CreateWindow`'s top-level `Background` is preferred and wins when set; a non-nil top-level value also wins when it disables the image (`false` or empty). The artwork covers the left panel edge to edge with no right-side fade, and is drawn untinted (white) so its colours stay as uploaded. Must be an Image asset id (not a Decal id). Without it the left half keeps the brand mark from `CreateWindow`'s `BrandImage`. |
| `Premium` | string or table | Purchase card under the key column, plus optional premium verification. A string is the link; a table can add `Title`, `Description`, `Check`, `Init` and an optional `TTL` in seconds for cached verdicts. See [Premium access](#premium-access). |

`Background` can also be set directly on `CreateWindow`, and works for the loading-only card when no key system is configured:

```lua
local window = Aetheris:CreateWindow({
	Title = "My Script",
	Background = 70539523986472,
})
```

`Background`, `Discord.Image` and `Premium` accept a numeric asset id or a full `rbxassetid://` string. Artwork fields need an Image asset id, not a Decal id.

The card itself takes the window's `Title`, `Theme` and `DragStyle`, is draggable (the loading-only screen follows `DragStyle` too), and has an X in the top-right corner to bail out. The brand marks and wallpaper are drawn untinted (white), so the uploaded artwork keeps its own colours.

## Side cards

The key phase puts a stack of translucent cards down the left side, themed from the live theme's neutral, accent and text colours:

- **Executor card** — a terminal tile, the detected executor name and a capability pill (`Full`, `Limited` or `Restricted`) tinted in its status colour, with a short hint underneath.
- **Discord card** (when `Discord` is set) — a 68 px tile (your `Image` or the Discord glyph), the server name, live online/member counts and a refresh button that re-fetches stats; clicking the card copies the invite.
- **Premium card** (when `Premium` is set) — a gold crown tile, your `Title`/`Description` and a circular arrow; clicking the card copies the purchase link.

## Key services

Each `API` entry has a `Type`:

| Type | Fields | Notes |
| --- | --- | --- |
| `"Platoboost"` | `ServiceId`, `Secret` | `UseNonce = false` opts out of nonce checking. |
| `"Panda"` | `ServiceId` | Downloads the Panda library through the executor's HTTP APIs with one retry, retries transient validation failures (`NETWORK`, `RATE_LIMITED`, `PROTOCOL`, `CLOCK_SKEW`) up to three attempts, and keeps the permanent `https://ads.pandauth.com/getkey/<ServiceId>` link available when the library cannot load. |
| `"Custom"` | `Validate`, `GetLink` | `Validate(key)` returns `valid, reason`; `GetLink()` returns the key URL. |
| `"Stub"` | `Keys`, `Link` | Accepts any key listed in `Keys`; with `Keys` omitted it accepts any non-empty key. Useful while wiring things up. |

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

## Premium access

The `Premium` table draws the purchase card and, when it has a `Check` function, decides which accepted keys count as premium.

```lua
KeySystem = {
	API = {
		{ Type = "Stub", Keys = { "TEST", "PREMIUM" } },
	},
	Premium = {
		Link = "https://example.com/premium",
		Title = "Purchase premium",
		Description = "Unlocks the extra tools",
		Init = function()
			-- prepare your premium backend once
		end,
		Check = function(key)
			if key == "PREMIUM" then
				return true
			end
			return false, "Premium key required"
		end,
	},
}
```

`Check(key)` runs only after the key system accepts the key, and receives the trimmed key. Return `true` for a premium key, or `false` plus a reason string used as the lock label. Verdicts are cached for the session, rejections included, unless you set `TTL` (seconds) on the `Premium` table to expire them; a check that throws is not cached, so a flaky backend gets another try next time. A passing check changes the card's finish message to `"Premium active"` and makes `window:IsPremium()` return `true`. The key screen hands the window an opaque grant for that verified result, so the window does not accept a plain table or edited option as proof.

`Init()` is optional and runs during the loading phase as a "Starting premium services" step. If it throws, Aetheris logs a warning and keeps loading instead of rejecting the key. Non-function `Check` and `Init` values are ignored.

`window:IsPremiumMode()` starts as `window:IsPremium()`. `window:SetPremiumMode(enabled)` relocks or unlocks every section and component marked `Premium = true`, and returns `false` when asked to turn on without a verified premium key. See [Window](window.md#premium-mode) and [Components](components.md#locking) for those marks.

Premium marks and `:Lock()` are presentation conveniences, not access control: the client owns the UI and can flip its own locks, and the key check runs on the client. Gate real behaviour with `window:IsPremium()` inside your own callbacks, and never keep paid secrets or logic behind a client lock alone; enforce it on the server.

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

The left splash centers the window title with, when `Version` is set, a high-contrast accent version pill beneath it. When a `Background` is set, the artwork fills the left panel edge to edge; without one, the brand mark stays centred. The loading intro uses a thin rotating outline ring with no artwork in its centre.

If you configured a `KeySystem` with nothing to validate against, the card runs the loading phase and then continues straight into the window.
