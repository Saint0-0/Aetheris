# Test Script

The repository ships with a single demo that builds **every** component at least once. It's the fastest way to see the whole library working and to check your install is correct.

## The script

`example/Aetheris_Test.client.luau`. It's self-contained — everything is built with `Instance.new`, so there are no assets to download first.

## How to run it

**In Studio:** drop the file into `StarterPlayerScripts` as a `LocalScript`, then press Play.

**In an executor:** paste the file contents while the game is running.

The bootstrap at the top uses `ReplicatedStorage.Aetheris` when the model is installed and otherwise downloads the latest release from GitHub, so the same file runs in Studio and in an executor without edits.

## What it covers

* **Window** — `CreateWindow`, tabs, dividers, sections, the settings tab, and a dropdown that switches themes live.
* **Plugins & Scripts Hub** — a full-width `window:Plugins` page with an inline demo source, a plugin and two sample scripts. Nothing runs until you install a script and confirm the Run prompt.
* **Components** — toggle (including a confirm prompt), slider, stepper, keybind, text input, dropdown (single, multi and uncapped), colour picker, radio group, status list, progress bars, buttons, labels, paragraphs, dividers, video, console, live stats and code views.
* **Popups** — alert, error and rich toasts, plus the confirm/cancel `UINotification` dialog.
* **Premium mode** — a `Premium` tab, button and paragraph marked `Premium = true` that lock or unlock with the **Premium mode** toggle; the toggle itself stays unmarked so it can always unlock them again.
* **Executor detection** — a section that reads the current executor and what it can do.
* **Benchmark tab** — the 200-row DataTable stress run, memory test, page switch test, fade test and a static benchmark for library load, catalogue counts, pure-helper loops and a scratch heap delta.

Every settings table is spelled out inline, so the file doubles as a working reference for each component's options.

## Benchmarks and Studio-only checks

The Benchmark tab times its checks with `os.clock()` and is meant to be read in a live Studio or executor session. Heap (`gcinfo`), live `Instance` counts, popup layout and fade timings depend on the client runtime, so the repository's static checks cannot verify them; treat those numbers as informational until you run a live session.

The pure modules have their own Lune benchmark with recorded baselines in `tests/bench.luau`:

```powershell
.\tools\lune.exe run tests\bench.luau
```

Each row prints the run time, recorded baseline and a budget of `max(baseline × 8, 150 ms)` rounded up to 50 ms; a wrong result or an over-budget run exits non-zero. `tests/hub_test.luau` covers correctness for the same pure modules (Hub schema/store/catalog/runner, `IconProvider`, `SearchStore` and `PremiumMode`).
