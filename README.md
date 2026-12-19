# BlaziumHub

Desktop program for [Blazium](https://blazium.app): browse editor builds on the public CDN, manage projects and installs through **blazium-cli**, and handle **`blazium://`** deep links. The program is `BlaziumHub.exe` at `{autopf}\Blazium\Engine`. Shared tools and the `BLAZIUM` variable stay `{autopf}\Blazium`.

Requires **[blazium-cli](https://github.com/blazium-games/blazium-cli)** for install/open/project mutations (shared `%APPDATA%\blazium\hub.json` / `~/.config/blazium/hub.json`).

## Blazium Engine

[Blazium Engine](https://blazium.app) is the free MIT game engine. The editor and the tools in the table below belong to it. `blazium-cli` installs editors, manages projects, remote-controls a running editor, and deploys to Steam and itch.io. Two lines ship: `blazium-dev` is the Godot 4.3+ line, and `blazium_4.8` is the Godot 4.8+ line. Hub, the crash reporter, skills, and subagents track `blazium_4.8`.

## Blazium Games

[Blazium Games](https://blazium.games) is a separate store, operated by Divine Games, Inc. It is the platform for playing and publishing games, applications, mods, and assets. A game on that store does not have to be made with the Blazium engine, and the engine does not require that store. `chauffeur` is the only upload tool for Blazium Games. Docs are at [docs.blazium.games](https://docs.blazium.games).

## Community

- Official website: [https://blazium.app/](https://blazium.app/)
- IndieDB blog: [https://www.indiedb.com/engines/blazium-engine](https://www.indiedb.com/engines/blazium-engine)
- Official community: [Discord](https://blazium.app/chat)
- Docs: [docs.blazium.app](https://docs.blazium.app)

## Ecosystem

| Product | Role | Release |
|---------|------|---------|
| [Engine](https://github.com/blazium-games/blazium) | The editor. Two lines: `blazium-dev` (Godot 4.3+) and `blazium_4.8` (Godot 4.8+). Hub, crash reporter, skills, and subagents track `blazium_4.8`. | [blazium.app/download](https://blazium.app/download) |
| [CLI](https://github.com/blazium-games/blazium-cli) | Install editors, projects, remote control, Steam and itch.io deploy. Not the Games uploader. | Linux and Windows, x86_64 and x86_32. Catalog: [cli.json](https://cdn.blazium.app/cli/cli.json) |
| [Starters](https://github.com/blazium-games/blazium-templates) | Project starters the CLI and Hub can download. Each catalog entry includes the GitHub URL for a clone. Export templates stay on `blazium-cli templates`. | Catalog: [starters.json](https://cdn.blazium.app/starters/starters.json) |
| [BlaziumHub](https://github.com/blazium-games/blazium-hub) | Desktop program at `{autopf}\Blazium\Engine`. The installer bundles the CLI in `{autopf}\Blazium` and can download BlaziumLauncher. Engine builds track `blazium_4.8`. | Linux and Windows, x86_64 and x86_32. |
| [Crash reporter](https://github.com/blazium-games/blazium_crash_reporter) | Sidecar UI for engine and Hub crash reports. Engine builds track `blazium_4.8`. | Linux and Windows, x86_64 and x86_32. Catalog: [crash_reporter.json](https://cdn.blazium.app/crash_reporter/crash_reporter.json) |
| [Toolchain](https://github.com/blazium-games/blazium-toolchain) | PS1, PS2, N64, and Interactive DVD. `ps3` and `ps4` are reserved and do not ship. | Linux and Windows, x86_64 and x86_32. Catalog: [toolchain.json](https://cdn.blazium.app/toolchain/toolchain.json) |
| [Skills](https://github.com/blazium-games/blazium-skills) | Agent skill packs for Claude, Cursor, Codex, and Grok. Own semver, separate from the 0.8.x API baseline. | Catalog: [skills.json](https://cdn.blazium.app/skills/skills.json) |
| [Subagents](https://github.com/blazium-games/blazium-subagents) | Studio roster that loads those skills. Own semver. | Catalog: [subagents.json](https://cdn.blazium.app/subagents/subagents.json) |
| [Blazium Games](https://blazium.games) | Separate store. BlaziumLauncher is installed at `{autopf}\Blazium\Games` by either installer. Store links go there, not to BlaziumHub. Upload with chauffeur (`@blazium-games/cli`). | Site [blazium.games](https://blazium.games), docs [docs.blazium.games](https://docs.blazium.games). |

How this engine differs from Godot, Redot, Unity, and Unreal is in the [engine README](https://github.com/blazium-games/blazium).

## Features

- **Projects** — list / add / remove / open the editor / run the game via `blazium-cli --json`; New Project creates an empty project (validated name + folder) and links to Templates
- **Templates** — browse the starters in [`starters.json`](https://cdn.blazium.app/starters/starters.json) (search, 2D / 3D / Mobile & Web filters, friendly titles and tags, "Start editing at" scene), then create a project from one: pick a name and folder, Hub downloads it with `blazium-cli starters download`, sets `config/name`, registers it, and offers *Open in editor* / *Go to Projects* / *Show folder*. Optional catalog fields `header` (1280x640 PNG banner), `screenshot` (PNG) and `video` (MP4/WebM) must be `https://cdn.blazium.app/starters/…`. Cards show header → screenshot → placeholder; the detail view shows the header as a wide banner above the screenshot (one image alone becomes the large image). The catalog and images load in the background when Hub starts: the last catalog (`user://cache/starters.json`) and cached images show at once, the CDN is checked for changes, and the grid is only rebuilt when the catalog changed. Image URLs carry a version folder, so only URLs Hub has never seen are downloaded (four at a time, decoded off the main thread), resized (headers 960 px, screenshots 640 px) and cached in `user://starter_thumbs` (24 MB cap, oldest evicted). Templates without images get a themed placeholder; videos open in the browser (*Watch preview*). Logic lives in [`hub_starters.gd`](scripts/gdscript/hub_starters.gd)
- **Editors** — CDN catalogs (Stable / Preview / Nightly) + CLI install/uninstall, with the activity log tucked behind *Show activity log* and less-used tools (local build, components, health check) in the ⋮ menu
- **News** — Blazium Engine articles (`cdn.blazium.app/articles/rss.xml`) and Blazium Games posts (`cdn.blazium.online/articles/rss.xml`) as cards with header images, newest first, opening on the Engine filter, readable in-app (BBCode body + external `hosts` links from each article’s `meta.json`). Covers (PNG, JPEG, SVG) load and cache like template images (`user://news_covers`); the saved list shows at once and the feeds are re-checked in the background
- **Dashboard** — everything Blazium Games (Overview, Publish, Crashes, Bug Tickets, Analytics) behind a Blazium Games sign-in; signed out, the page is a sign-in card. Clicking a bug ticket or crash opens it in its own window (status actions, report, searchable attached log, screenshot; or the stack trace, every reported field, copy/save as Markdown), and several can be open side by side
- **Settings** — CLI path, editor install path, close-to-tray (Windows), privacy, update check, activity log
- **Plain-language messages** — raw CLI/CDN errors are logged in full and shown to people through [`hub_text.gd`](scripts/gdscript/hub_text.gd)
- **System tray** (Windows) — show, recent projects, quit
- **URI scheme** `blazium://` — registered by Windows/Linux installers

## Demo mode

`BlaziumHub --demo` (from the editor: `<editor> --path . -- --demo`) fills every page with dummy projects, editors and a signed-in Blazium Games account so the UI can be checked without blazium-cli, an account, or side effects. Demo mode never runs the CLI or chauffeur, never launches editors, keeps its own settings in `user://demo/`, and never reads or clears the saved session. Templates and News still use the public CDN.

`--demo-tour=<folder>` adds an automatic pass: every page and Dashboard section (plus the bug ticket and crash windows, at their default and minimum sizes) at 800x520, 1100x720, 1366x768 and 1920x1080, a PNG of each in `<folder>`, and `layout_report.txt` listing any control wider or taller than the window (exit code 2 when something overflows).

`--demo-audit=<folder>` checks every control on every page, Dashboard section, dialog and detail window: that it says what it is (text, tooltip or a label next to it), that something handles it, that a disabled control says why, that it looks different on hover and when toggled, and that it shows the hand cursor. It then presses the controls whose effect can be checked safely (page tabs, filters, the path eye, the version picker, search, Mark fixed / Reopen, sign-out closing windows) and checks the result. It writes `controls.md` (every control and its state) and `problems.txt` (exit code 2 when there are problems).

`--demo-showcase=signed_out`, `signed_in` or `full` (signed out, then signed in, in one take) plays a scripted walk through the Hub with an on-screen cursor and captions, then quits. To record it, run the editor with Movie Maker: `--resolution 1280x720 --fixed-fps 30 --write-movie <file.avi> -- --demo --demo-showcase=signed_in`.

## Input hardening

Untrusted ingress (CDN, News BBCode/`hosts`, SingleInstance IPC, `hub_remote.json`, CLI JSON, URIs, settings paths) goes through [`scripts/gdscript/hub_sanitize.gd`](scripts/gdscript/hub_sanitize.gd):

- **CDN fetches** — `https://cdn.blazium.app` only, with response size caps (starter screenshots/videos additionally limited to `/starters/`, starter names to `[a-z0-9_-]`, GitHub links to `https://github.com/`)
- **External opens** — `https` only (no `javascript:` / credentials); BBCode tags allowlisted before display
- **remote_control** — bind host forced to loopback even if config is poisoned
- **SingleInstance / URIs** — only `SHOW` or `blazium:` messages; non-scheme URIs rejected

## URI scheme

| URI | Action |
|-----|--------|
| `blazium://hub` | Launch/focus Hub via CLI remote_control |
| `blazium://open?path=…` | Open the project in the editor via CLI |
| `blazium://load?path=…` | Open the project in the editor (full profile) via CLI |
| `blazium://project/<encoded-path>` | Shorthand for opening the project in the editor |
| `blazium://install?version=…` | Install editor via CLI |
| `blazium://register?path=…` | Register a local editor binary via CLI |

Flow: OS protocol handler → **`blazium-cli handle-uri`** → Hub or editor over authenticated `remote_control` (CLI launches the target if needed and waits until healthy).

### Hub remote secret (`hub_remote.json`)

CLI↔Hub auth uses port `39218` and a shared token file.

**Load order:** (1) user `%APPDATA%\blazium\hub_remote.json` / `~/.config/blazium/hub_remote.json`, then (2) machine `%ProgramData%\blazium\hub_remote.json` / `/etc/blazium/hub_remote.json`. Create only when neither is valid (runtime creates the **user** file).

**Installers always ensure the machine file** (idempotent; never rotates a valid token):

- Windows Inno (`[Code]` post-install, exit codes ignored): prefers bundled `blazium-cli hub-remote ensure` (machine `--path` under `{commonappdata}`, user via `ExecAsOriginalUser`), then falls back to Hub `--headless --ensure-hub-remote`.
- Linux postinst: Hub ensure to `/etc/blazium/hub_remote.json` (falls back to `blazium-cli hub-remote ensure --path …`); failures do not fail package configure.

Headless ensure: `BlaziumHub --headless --ensure-hub-remote [--hub-remote-path=<abs>] --quit`.

**Windows fresh vs upgrade:** Setup sets `HKLM\SOFTWARE\Blazium\Hub` → `InstallKind`=`fresh`|`upgrade`, `InstallVersion`, and on upgrade `PreviousVersion` when available. Uninstall wipes user and machine `blazium` secret dirs.

## Low-end / minimal engine

Hub is a **2D UI app**. Runtime settings use `gl_compatibility`, low processor mode, and no XR/3D effects ([`project.godot`](project.godot)).

When editing Hub in a full Blazium editor, import [`config/hub_low_end.profile`](config/hub_low_end.profile) via **Editor → Manage Feature Profiles…** to hide 3D/asset-lib clutter.

**CI builds a custom Blazium editor + `template_release`** from `blazium-games/blazium` branch `blazium_4.8` (branch tip), for Linux and Windows, x86_64 and x86_32, using the allowlist in [`ci/hub_scons.env`](ci/hub_scons.env). [`ci/BLAZIUM_REF`](ci/BLAZIUM_REF) is only the fallback when resolving the nightly editor used by Autowork:

- `modules_enabled_by_default=no` + GDScript, freetype, text_server_fb, svg, mbedtls, regex, **httpserver**, **remote_control**, **crash_reporter**, **analytics**
- Export-tool editor: baked `editor_app_id=blazium-hub` (do not pass `--app-id` / `--build-id` to the engine)
- Templates: `disable_3d=yes`, `hub_build=yes`, locked `template_app_id=blazium-hub` plus official crash/analytics URLs, `vulkan=no`, `openxr=no`, `d3d12=no`, `optimize=size`, `lto=full`
- **No** `template_debug`, tests, Mono, Luau, or JustAMCP in the shipped binary
- Runners: **`ubuntu-22.04`** and **`windows-2022`** (oldest supported GitHub-hosted images)

See [`ci/README.md`](ci/README.md) for editor vs template flag rules.

## Autowork tests

Headless Autowork suites cover Hub GDScript behavior and companion Luau scripts:

```powershell
.\tools\validate_all.ps1
# or: blazium --headless --path . -s run_tests.gd
```

CI in [`.github/workflows/cicd.yml`](.github/workflows/cicd.yml) downloads the published nightly Linux editor (Autowork + Luau) and runs the same entrypoint. Engine compiles stay on `blazium_4.8`.

## production.env (admins)

Script encryption for release exports:

1. Copy [`production.env.example`](production.env.example) → `production.env` (gitignored).
2. Set `SCRIPT_ENCRYPTION_KEY` to a 64-char hex value (`openssl rand -hex 32`).
3. Paste the **same file contents** into the GitHub Actions repository secret **`PRODUCTION_ENV`** so CI can materialize `production.env` at export time (never committed, scrubbed after jobs).

Rotate the key by updating local `production.env` and the `PRODUCTION_ENV` secret together.

## Develop

1. Open this folder in the Blazium editor (optionally apply `hub_low_end.profile`).
2. Ensure `blazium-cli` is on `PATH` (or set it in Settings).
3. Run the main scene `scenes/main.tscn`.

## Packaging & CDN

- **Windows:** Inno Setup — [`packaging/windows/blazium-hub.iss`](packaging/windows/blazium-hub.iss). Setup requires **admin** (machine-wide `{autopf}\Blazium`, no `/CURRENTUSER`) and grants Users modify on that folder. `BlaziumHub.exe` is installed in `{autopf}\Blazium\Engine` and stays a normal process, so the finish page, Start Menu, and desktop shortcut launch without a UAC prompt. `blazium-cli.exe` and `crash_reporter.exe` stay in `{autopf}\Blazium`. The Start Menu folder `Blazium` contains BlaziumHub, Uninstall, [blazium.app](https://blazium.app), and [Blazium Docs](https://docs.blazium.app). Registers `blazium://` to `blazium-cli`. An optional task downloads BlaziumLauncher into `{autopf}\Blazium\Games`.
- **Linux:** nfpm `.deb` — [`packaging/linux/nfpm.yaml`](packaging/linux/nfpm.yaml) + `x-scheme-handler/blazium`.

CI (`.github/workflows/cicd.yml`) builds Linux and Windows installers for x86_64 and x86_32. CDN upload runs only after every required build exists, then signing, then Spaces and Cerebro.

Installers: [cdn.blazium.app](https://cdn.blazium.app) · `/dev-tools/download?tool=hub`.

## License

Licensed under the MIT License — see [LICENSE](LICENSE).
