# Project context: lat/dashboard (Noctalia plugin)

## What it is

A full-screen dashboard overlay for Noctalia v5 (`plugin_api 43`), written in Luau with two Python helpers. Plugin ID `lat/dashboard`, by lxdi (GitHub `lxdi1882`). The environment is Arch Linux, fish shell, Umbriel compositor, Philippines (UTC+8). It opens on Mod+M and shows a GitHub graph, calendar, screen time, to-do, system stats, and a header with clock and uptime.

## Architecture

Two runtimes are declared in `plugin.toml`:

- `service.luau` is a headless service that is always running and polls every 5 seconds. It collects data, owns the open/closed flag, and handles IPC (`toggle`, `show`, `hide`, `refresh`).
- `dashboard.luau` is the overlay layer (`overlay`, all anchors, `exclusive_zone = -1`). It renders and edits the to-do file directly. It redraws every second and is destroyed on hide, so its state resets each time it opens.

They communicate only through `noctalia.state`.

- The service publishes `gh`, `gh_commits`, `gh_done`, `todo`, `screen`, `events`, `uptime`, `profile`, `visible`, and `anim_close`.
- The layer requests actions by writing timestamps to `close_req`, `refresh_req`, `gh_req`, and `screen_more_req`.

## Files

| File | Role |
| --- | --- |
| `plugin.toml` | Manifest with 7 settings, 1 service, and 1 layer |
| `service.luau` | Data collection, IPC, orchestration |
| `dashboard.luau` | All UI |
| `lib/todo.luau` | Shared to-do load and mutate logic, including priority weights, ID matching, and JSON write-back |
| `screentime.py` | Parses `~/.local/state/noctalia/screen_time.json` without assuming a fixed structure. Takes a file path and an app limit (12 by default, 40 on “show more”). |
| `githubgraph.py` | Scrapes the contribution graph from github.com. The service falls back to the jogruber API if scraping fails. |
| `translations/en.json` | Setting labels |
| `README.md` | CPU governor setup instructions |
| `.gitignore` | Ignores `*.bak`, `*.bak2`, `*.bak3`, and `__pycache__/` |
| `*.bak*` | Old snapshots of `dashboard.luau`, `service.luau`, and `screentime.py`. Git ignores these backups. |

## Settings

`name_override`, `avatar_path`, `github_user`, `graph_palette` (`theme`/`github`), `window_size` (`compact`/`normal`/`large`), `graph_size` (`large`/`compact`), and `todo_file` (default `~/Documents/Todo/todo.json`).

## Features

- **Header** — Avatar, time-based greeting, uptime and screen-time chips, clock, and close button.
- **GitHub card** — Contribution graph, hover details, clickable days that open on GitHub, streak/longest/best day/commits stats, and a refresh button with a loading state. Data is cached to disk.
- **Calendar** — The next 10 days grouped by day, with clickable meeting links.
- **Screen time** — Today/3d/14d toggle, single-color bars, click a bar to see that day, app list with icons and progress bars, “show more apps,” and an expand-to-fill view with percentage share.
- **To-do** — Add, toggle, cycle priority, and delete. Compatible with the `nightwatch75/todo` format.
- **System** — CPU/RAM/disk meters, temperature, load, and CPU governor buttons.
- **Animation** — Clock-driven 150 ms fade and slide, with a 2.5 s force-hide safety net in the service.

## Workflow

- Edit in `~/Documents/projecrts/personal/dashboard` (the typo is real). `~/dev/noctalia-plugins/dashboard` is a symlink to it.
- Reload with `dashreload`, a fish function that disables and enables the plugin, sleeps for 1 second, then toggles it.
- Use `noctalia msg plugin lat/dashboard:data all toggle` for IPC. The `all` target is required.
- Stage specific files only, then push to `main`.

## How to deliver changes

The user doesn't hand-edit. Deliver changes as a Python patch script that:

1. Lists `(old, new)` pairs.
2. Verifies that each `old` appears exactly once. Otherwise, it prints `NOT FOUND` and changes nothing.
3. Saves a `.bak`, applies the edits, and prints `patched <file>`.

Heredocs don't work in fish, so run `bash` first and exit after. Use `&&` instead of `and`. Avoid backslashes before quotes inside `'''` strings. Give one command at a time with short replies. Don't invent Noctalia API names or UI props. Check `docs.noctalia.dev` or flag guesses.

## Known constraints and lessons

- Each VM callback has a small CPU budget. Send heavy work to Python via `runAsync`. Too many icon lookups caused “data stopped responding.” Setting `iconBudget = 6` fixed it.
- “screen hit too many errors 3” means the layer crashed three times, usually because a local function was used before its definition. Luau requires the definition above the use.
- `onKey` is panel-only, so the layer has no Escape-to-close. Close with X, click outside, or press Mod+M.
- Hourly screen time is available only for today.
- The “Commits” stat uses GitHub commit search (default branches, public repos), so it won't match the graph total.
- CPU governor buttons require a root-owned `/usr/local/bin/set-governor` and a sudoers rule. Governor changes reset on reboot.
- Cost is about +7 MB RAM and ~5% of one core while open, near zero when closed.

## Things I noticed in the files you sent

- The service comment in `plugin.toml` and the header in `service.luau` say `all toggle`, consistent with the IPC note.
- The docstring in `screentime.py` says “last 7 dates,” but the code scans 14.
- `service.luau` has an unused `copyList` helper. The stale comment “the layer edits the to-do file itself” sits above the `screen_more_req` watcher.
- `dashboard.luau` has some leftover blank lines and an unused `ghLoadingSince` edge case if `gh_done` never fires. The 15 s timeout covers it.
