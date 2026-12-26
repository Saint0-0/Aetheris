# Test Script

The repository ships with a single demo that builds **every** component at least once. It's the fastest way to see the whole library working and to check your install is correct.

## The script

`example/Aetheris_Test.client.luau`. It's self-contained — everything is built with `Instance.new`, so there are no assets to download first.

## How to run it

**In Studio:** drop the file into `StarterPlayerScripts` as a `LocalScript`, then press Play.

**In an executor:** paste the file contents while the game is running.

The bootstrap at the top uses `ReplicatedStorage.Aetheris` when the model is installed and otherwise downloads the latest release from GitHub, so the same file runs in Studio and in an executor without edits.

## What it covers

* **Window & Home** — `CreateWindow`, tabs in sidebar order, dividers, sections, a theme dropdown that switches themes live, a resize/compact demo, clipboard copy, `NavigateTo` buttons, API notes and a confirm dialog.
* **Cross-page search** — the Home page points at search demos: searching `Quantum Anchor` reaches a collapsed section on Locks, and `Increment` finds the Controls sliders. Matches from other pages appear in the **Also found on other pages** board and the page title summarizes the count.
* **Controls & Inputs** — toggles (including a confirm prompt), sliders covering `Increment`, `Precision`, `SpinningEnabled` and `UpdateValue` / `GetValue` / `EnableSpinning`, stepper, keybind, text input, radio groups, single/multi/uncapped dropdowns and colour pickers.
* **Feedback, Media & Data** — status list, progress bars, download toggle and notifications (plain, alert, error, rich with two actions, wrapped title and a stacked pair); video player, carousel and viewport variants; live stat, data table, graph and their controls.
* **Settings** — buttons for all five built-in pages, custom `Keybinds`, `Macros` and a locked `Locked Page` in `SettingsPages`, lock/unlock buttons for that page, a theme switcher, changelog and window API actions (`SetTitle`, `CopyToClipboard`, minimize).
* **Locks & sections** — lockable toggle, button, slider, stepper, text input, dropdown, colour picker and radio group registered with the lock controls, programmatic setter checks while locked, a fold target with collapse/expand buttons, the searchable collapsed section, and the permanently locked Vault tab with its own unlock control.
* **Developer** — console and code view demos, plus executor detection that reports the executor name, version, capability groups and `RunService:IsStudio()`.
* **Premium mode** — a `Premium` tab, button and paragraph marked `Premium = true` that lock or unlock with the **Premium mode** toggle; the toggle itself stays unmarked so it can always unlock them again.
* **Plugins & Scripts Hub** — a full-width `window:Plugins` page with an inline demo source (one plugin and one script) plus a game-specific plugin, script and UI config added from code. Nothing runs until you install a script and confirm the Run prompt.
* **Benchmark tab** — the 200-row DataTable stress run, the static benchmark, memory test, page switch test and fade test.

Every settings table is spelled out inline, so the file doubles as a working reference for each component's options.

## Benchmarks and Studio-only checks

The Benchmark tab times its checks with `os.clock()` and is meant to be read in a live Studio or executor session. Heap (`gcinfo`), live `Instance` counts, popup layout and fade timings depend on the client runtime, so the repository's static checks cannot verify them; treat those numbers as informational until you run a live session.

The pure modules have their own Lune benchmark with recorded baselines in `tests/bench.luau`:

```powershell
.\tools\lune.exe run tests\bench.luau
```

Each row prints the run time, recorded baseline and a budget of `max(baseline × 8, 150 ms)` rounded up to 50 ms; a wrong result or an over-budget run exits non-zero. `tests/hub_test.luau` covers correctness for the same pure modules (Hub schema/store/catalog/runner, `IconProvider`, `SearchStore`, `SearchResults` and `PremiumMode`).
