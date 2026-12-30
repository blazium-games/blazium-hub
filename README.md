<p align="center">
  <img src="docs/media/banner.png" alt="Blazium Hub: install editors, start from templates, manage projects and publish to Blazium Games" width="100%">
</p>

<p align="center">
  <a href="https://blazium.app/download"><b>Download</b></a> ·
  <a href="https://docs.blazium.app">Docs</a> ·
  <a href="https://blazium.app/chat">Discord</a> ·
  <a href="https://blazium.games">Blazium Games</a> ·
  <a href="docs/media/hub_tour.mp4">Watch the 3-minute tour</a>
</p>

<p align="center">
  <img alt="Platforms: Windows and Linux" src="https://img.shields.io/badge/platforms-Windows%20%7C%20Linux-7b3fa0">
  <img alt="Architectures: x86_64 and x86_32" src="https://img.shields.io/badge/arch-x86__64%20%7C%20x86__32-7b3fa0">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-7b3fa0">
</p>

# Blazium Hub

**Blazium Hub is the home screen for making games with [Blazium](https://blazium.app).** Open it and you can pick up any of your projects, start a new game from a ready-made template, install or switch editor versions, read the latest engine news, and, once you sign in to Blazium Games, publish builds and handle crash reports and bug tickets from your players.

It's free, open source (MIT) and runs on Windows and Linux. The interface is in English, Japanese, Chinese (Simplified and Traditional), Korean, Russian, Ukrainian, Spanish (Mexico and Spain), Portuguese (Brazil), German, French, Polish, Vietnamese, and Filipino. Pick a language from the header, or from Settings. The Hub remembers the choice on this computer.

<p align="center">
  <img src="docs/media/clip_projects.gif" alt="The Projects page: hover a project, reveal its full path, change its editor version" width="760">
</p>

## What you can do

### Keep all your projects in one place

Every project you've opened is listed with its folder, the editor version it uses, when you last opened it and its git branch. **Open Project** starts the editor, **Run** plays the game, and the ⋮ menu has everything else: show in folder, open in a terminal or code editor, tags, launch options, duplicate, connect to Blazium Games, publish, or remove from the list. Favourites stay on top, and search finds a project as you type.

Paths are shortened to `****/<folder>` so screenshots and streams don't leak your folders: click the eye to see the full path. Click the version to switch the project to another installed editor.

<img src="docs/media/shot_projects.png" alt="Projects page" width="49%"> <img src="docs/media/shot_projects_version_picker.png" alt="Choosing a project's editor version" width="49%">

### Start from a template

Browse ready-made starters (2D, 3D, mobile and web) with screenshots and descriptions, then create your own copy in one step: pick a name and a folder and the Hub downloads it, registers it and offers to open it. Templates load in the background and are cached, so the page opens instantly and only new images are downloaded.

<p align="center">
  <img src="docs/media/clip_templates.gif" alt="Browsing templates and opening one" width="760">
</p>

### Install and switch editors

See which Blazium editors are on your computer and which are available to download, from the Stable, Preview or Nightly channels. Pick one to install or uninstall it. Each project can use its own version.

<img src="docs/media/shot_editors.png" alt="Editors page" width="100%">

### Read the news

Engine release notes and Blazium Games posts appear as cards with header images, newest first, and open right inside the Hub. The page opens on Engine news, with Blazium Games and Jams one click away.

<p align="center">
  <img src="docs/media/clip_news.gif" alt="News cards and reading an article" width="760">
</p>

### Add-ons, docs and AI agents

**Add-ons** lists first-party and community add-ons, with a details panel, and adds them to a project. **Learn** searches the docs, links to examples, and lists the coding clients available in your installed Blazium CLI. Pick all projects or select one registered project. Check a client to install the Engine skill. Use **Configure editor MCP** to connect the selected clients. Provide `BLAZIUM_MCP_TOKEN` through the client's private environment. Removing a skill leaves its MCP settings alone.

The [Blazium Games developer and player servers](https://docs.blazium.games/docs/mcp) use a separate OAuth sign-in. The Games link in Learn opens those instructions.

<img src="docs/media/shot_addons.png" alt="Add-ons page" width="49%"> <img src="docs/media/shot_learn.png" alt="Learn page" width="49%">

### Publish and run your game on Blazium Games

The **Dashboard** is for developers who sell or share games on [Blazium Games](https://blazium.games). It stays locked until you sign in. Once you do, it has:

- **Overview**: the live version, release channels, recent builds and store page checks.
- **Publish**: a step-by-step checklist (Ready / To do / Optional), export presets, release channel and notes, then **Export & publish**. Put any earlier build back live or roll a channel back.
- **Crashes** and **Bug Tickets**: searchable lists from your players. Click one and it opens **in its own window**, so you can keep several side by side: the stack trace with your game's lines highlighted, the player's log and screenshot, and buttons to mark it fixed, close or reopen it, or copy it as Markdown for an issue.
- **Analytics**: daily players, sessions, retention, custom events by build and by day, achievements and stats in plain words.

<p align="center">
  <img src="docs/media/clip_sign_in_dashboard.gif" alt="Signing in and opening the Dashboard" width="760">
</p>

<img src="docs/media/shot_dashboard_publish.png" alt="Publishing a build" width="49%"> <img src="docs/media/shot_dashboard_bug_tickets.png" alt="Bug tickets" width="49%">

<p align="center">
  <img src="docs/media/clip_bug_window.gif" alt="A bug ticket in its own window" width="49%">
  <img src="docs/media/clip_crash_window.gif" alt="A crash report in its own window" width="49%">
</p>

### And the little things

- Fits any window from 800x520 up: the top bar folds pages into a **More** menu on narrow windows.
- `blazium://` links from the website open projects, install editors or focus the Hub.
- On Windows it can keep running in the system tray, with your recent projects one click away.
- Errors are shown in plain language. The full detail goes to the activity log in Settings, with one-click **Copy** for bug reports.

<details>
<summary><b>More screenshots</b></summary>

| | |
|---|---|
| <img src="docs/media/shot_templates_detail.png" alt="Template details"> Template details | <img src="docs/media/shot_news_article.png" alt="Reading an article"> Reading an article |
| <img src="docs/media/shot_dashboard_signed_out.png" alt="Dashboard before sign-in"> Dashboard before you sign in | <img src="docs/media/shot_dashboard_overview.png" alt="Dashboard overview"> Dashboard overview |
| <img src="docs/media/shot_dashboard_analytics.png" alt="Analytics"> Analytics | <img src="docs/media/shot_settings.png" alt="Settings"> Settings |
| <img src="docs/media/shot_window_bug.png" alt="Bug ticket window"> Bug ticket window | <img src="docs/media/shot_window_crash.png" alt="Crash window"> Crash window |

</details>

> Screenshots and clips use the Hub's demo mode (`--demo`), so the projects, games and players in them are made up.

## Install

| Platform | How |
|---|---|
| **Windows** (x86_64, x86_32) | Download the installer from [blazium.app/download](https://blazium.app/download). It installs Blazium Hub, `blazium-cli` and the crash reporter, adds Start Menu and desktop shortcuts, and registers `blazium://` links. |
| **Linux** (x86_64, x86_32) | Install the Debian package from [the Hub download page](https://blazium.app/download/hub). It registers the `blazium://` handler. x86_64 also has a portable AppImage on that page. |

The Hub uses **[blazium-cli](https://github.com/blazium-games/blazium-cli)** to install editors and manage projects. The installers include it. If you installed it yourself somewhere else, point the Hub at it in **Settings**.

## Portable Linux download

Linux x86_64 (.deb) installs the application and registers the desktop link handler. Linux x86_64 (AppImage) runs without a system installation. For a portable copy, make the AppImage executable and run it. Download a new copy to update.

Use the version shown on the download page in place of VERSION. Compare the SHA-256 checksum before running the file. The detached signature has the same filename with `.sig` appended.

```sh
chmod +x BlaziumHub-VERSION-x86_64.AppImage
./BlaziumHub-VERSION-x86_64.AppImage
```

If FUSE is unavailable, run `./BlaziumHub-VERSION-x86_64.AppImage --appimage-extract-and-run`.

## First steps

1. Open **Editors** and install the newest Stable version.
2. Go to **Templates**, pick one and press **Use this template**, or use **New Project** / **Add existing** on **Projects**.
3. Press **Open Project** to start building.
4. When you're ready to ship, sign in from the top bar and open **Dashboard → Publish**.

Stuck? Ask in [Discord](https://blazium.app/chat) or read the [docs](https://docs.blazium.app).

## Client connections

<!-- generated from games_docs/connectors.json -->
[Blazium Engine connectors](https://blazium.app/connectors) use a local editor and a private token. The table describes the CLI profiles. Plugin installation and agent rosters have separate client requirements.

| Local editor | Client setup |
| --- | --- |
| Project MCP | [Claude Code](https://docs.blazium.games/docs/connectors#claude), [Codex CLI](https://docs.blazium.games/docs/connectors#codex), [Cursor](https://docs.blazium.games/docs/connectors#cursor), [VS Code with Copilot](https://docs.blazium.games/docs/connectors#vscode), [GitHub Copilot CLI](https://docs.blazium.games/docs/connectors#copilot), [Grok Build](https://docs.blazium.games/docs/connectors#grok), [Antigravity](https://docs.blazium.games/docs/connectors#antigravity), [OpenCode V2](https://docs.blazium.games/docs/connectors#opencode), [OpenCode V1](https://docs.blazium.games/docs/connectors#opencode-v1), [Devin Desktop and CLI](https://docs.blazium.games/docs/connectors#devin), [Kiro](https://docs.blazium.games/docs/connectors#kiro), [Gemini CLI](https://docs.blazium.games/docs/connectors#gemini), [Zed](https://docs.blazium.games/docs/connectors#zed), [Amp](https://docs.blazium.games/docs/connectors#amp), [Roo Code](https://docs.blazium.games/docs/connectors#roo) |
| User-wide MCP only | [Goose](https://docs.blazium.games/docs/connectors#goose), [Cline CLI](https://docs.blazium.games/docs/connectors#cline), [Hermes Agent](https://docs.blazium.games/docs/connectors#hermes), [OpenClaw](https://docs.blazium.games/docs/connectors#openclaw) |
| ACP presets | [Claude Code](https://docs.blazium.games/docs/connectors#claude), [Codex CLI](https://docs.blazium.games/docs/connectors#codex), [GitHub Copilot CLI](https://docs.blazium.games/docs/connectors#copilot), [Grok Build](https://docs.blazium.games/docs/connectors#grok), [Antigravity](https://docs.blazium.games/docs/connectors#antigravity), [OpenCode V2](https://docs.blazium.games/docs/connectors#opencode), [OpenCode V1](https://docs.blazium.games/docs/connectors#opencode-v1), [Kiro](https://docs.blazium.games/docs/connectors#kiro), [Hermes Agent](https://docs.blazium.games/docs/connectors#hermes), [Gemini CLI](https://docs.blazium.games/docs/connectors#gemini) |

For store pages, builds and libraries, use the separate [Blazium Games connectors](https://docs.blazium.games/docs/connectors).
<!-- end generated connectors -->

## The Blazium ecosystem

| Product | Role | Release |
|---------|------|---------|
| [Engine](https://github.com/blazium-games/blazium) | The editor. Two lines: `blazium-dev` (Godot 4.3+) and `blazium_4.8` (Godot 4.8+). Hub, crash reporter, skills, and subagents track `blazium_4.8`. | [blazium.app/download](https://blazium.app/download) |
| [CLI](https://github.com/blazium-games/blazium-cli) | Install editors, projects, remote control, Steam and itch.io deploy. Not the Games uploader. | Linux and Windows, x86_64 and x86_32. Catalog: [cli.json](https://cdn.blazium.app/cli/cli.json) |
| [Starters](https://github.com/blazium-games/blazium-templates) | Project starters the CLI and Hub can download. Each catalog entry includes the GitHub URL for a clone. Export templates stay on `blazium-cli templates`. | Catalog: [starters.json](https://cdn.blazium.app/starters/starters.json) |
| [BlaziumHub](https://github.com/blazium-games/blazium-hub) | Desktop program at `{autopf}\Blazium\Engine`. The installer bundles the CLI in `{autopf}\Blazium` and can download BlaziumLauncher. Engine builds track `blazium_4.8`. | Linux and Windows, x86_64 and x86_32. |
| [Crash reporter](https://github.com/blazium-games/blazium_crash_reporter) | Sidecar UI for engine and Hub crash reports. Engine builds track `blazium_4.8`. | Linux and Windows, x86_64 and x86_32. Catalog: [crash_reporter.json](https://cdn.blazium.app/crash_reporter/crash_reporter.json) |
| [Toolchain](https://github.com/blazium-games/blazium-toolchain) | PS1, PS2, N64, and Interactive DVD. `ps3` and `ps4` are reserved and do not ship. | Linux and Windows, x86_64 and x86_32. Catalog: [toolchain.json](https://cdn.blazium.app/toolchain/toolchain.json) |
| [Skills](https://github.com/blazium-games/blazium-skills) | Engine instructions for compatible assistants. See the [client guide](https://blazium.app/connectors) for local MCP settings. Own semver, separate from the 0.8.x API baseline. | Catalog: [skills.json](https://cdn.blazium.online/skills/skills.json) |
| [Subagents](https://github.com/blazium-games/blazium-subagents) | Studio roster that loads those skills. Own semver. | Catalog: [subagents.json](https://cdn.blazium.online/subagents/subagents.json) |
| [Blazium Games](https://blazium.games) | Separate store. BlaziumLauncher is installed at `{autopf}\Blazium\Games` by either installer. Store links go there, not to BlaziumHub. Upload with chauffeur (`@blazium-games/cli`). | Site [blazium.games](https://blazium.games), docs [docs.blazium.games](https://docs.blazium.games). |

How this engine differs from Godot, Redot, Unity, and Unreal is in the [engine README](https://github.com/blazium-games/blazium).

## Community

- Website: [blazium.app](https://blazium.app/)
- Discord: [blazium.app/chat](https://blazium.app/chat)
- IndieDB: [Blazium Engine](https://www.indiedb.com/engines/blazium-engine)
- Docs: [docs.blazium.app](https://docs.blazium.app) · [docs.blazium.games](https://docs.blazium.games)

[Blazium Engine](https://blazium.app) is the free MIT game engine. [Blazium Games](https://blazium.games) is a separate store, operated by Divine Games, Inc., for playing and publishing games, applications, mods and assets. A game there doesn't have to be made with Blazium, and Blazium doesn't require that store.

## For developers

The Hub is a Blazium project itself (a 2D UI app in GDScript). Install location: `BlaziumHub.exe` in `{autopf}\Blazium\Engine`, with shared tools and the `BLAZIUM` variable in `{autopf}\Blazium`. Settings shared with the CLI live in `%APPDATA%\blazium\hub.json` / `~/.config/blazium/hub.json`.

### Run it from source

1. Open this folder in the Blazium editor (optionally apply `config/hub_low_end.profile`).
2. Make sure `blazium-cli` is on `PATH`, or set it in Settings.
3. Run `scenes/main.tscn`. Add `-- --demo` to the run arguments to try everything with made-up data.

The images in this README live in [`docs/media`](docs/media). They're made from demo mode: screenshots with `--demo-tour`, clips cut from a `--demo-showcase=full` recording, and `social_preview.png` (1280x640) is ready for the repository's social preview setting.

### Demo mode and visual checks

`BlaziumHub --demo` (from the editor: `<editor> --path . -- --demo`) fills every page with dummy projects, editors and a signed-in Blazium Games account so the UI can be checked without blazium-cli, an account, or side effects. Demo mode never runs the CLI or chauffeur, never launches editors, keeps its own settings in `user://demo/`, and never reads or clears the saved session. Templates and News still use the public CDN.

`--demo-tour=<folder>` adds an automatic pass: every page and Dashboard section (plus the bug ticket and crash windows, at their default and minimum sizes) at 800x520, 1100x720, 1366x768 and 1920x1080, a PNG of each in `<folder>`, and `layout_report.txt` listing any control wider or taller than the window (exit code 2 when something overflows).

`--demo-audit=<folder>` checks every control on every page, Dashboard section, dialog and detail window: that it says what it is (text, tooltip or a label next to it), that something handles it, that a disabled control says why, that it looks different on hover and when toggled, and that it shows the hand cursor. It then presses the controls whose effect can be checked safely (page tabs, filters, the path eye, the version picker, search, Mark fixed / Reopen, sign-out closing windows) and checks the result. It writes `controls.md` (every control and its state) and `problems.txt` (exit code 2 when there are problems).

`--demo-showcase=signed_out`, `signed_in` or `full` (signed out, then signed in, in one take) plays a scripted walk through the Hub with an on-screen cursor and captions, then quits. To record it, run the editor with Movie Maker: `--resolution 1280x720 --fixed-fps 30 --write-movie <file.avi> -- --demo --demo-showcase=signed_in`.

### Tests

Headless Autowork suites cover Hub GDScript behavior and companion Luau scripts:

```powershell
.\tools\validate_all.ps1
# or: blazium --headless --path . -s run_tests.gd
```

CI in [`.github/workflows/cicd.yml`](.github/workflows/cicd.yml) downloads the newest published `blazium_4.8` Linux editor (Autowork + Luau) and runs the same entrypoint. The Hub is compiled from the commit of that same build.

<details>
<summary><b>Feature reference</b> (how each page works under the hood)</summary>

- **Projects** — list / add / remove / open the editor / run the game via `blazium-cli --json`; New Project creates an empty project (validated name + folder) and links to Templates
- **Templates** — browse the starters in [`starters.json`](https://cdn.blazium.app/starters/starters.json) (search, 2D / 3D / Mobile & Web filters, friendly titles and tags, "Start editing at" scene), then create a project from one: pick a name and folder, Hub downloads it with `blazium-cli starters download`, sets `config/name`, registers it, and offers *Open in editor* / *Go to Projects* / *Show folder*. Optional catalog fields `header` (1280x640 PNG banner), `screenshot` (PNG) and `video` (MP4/WebM) must be `https://cdn.blazium.app/starters/…`. Cards show header → screenshot → placeholder; the detail view shows the header as a wide banner above the screenshot (one image alone becomes the large image). The catalog and images load in the background when Hub starts: the last catalog (`user://cache/starters.json`) and cached images show at once, the CDN is checked for changes, and the grid is only rebuilt when the catalog changed. Image URLs carry a version folder, so only URLs Hub has never seen are downloaded (four at a time, decoded off the main thread), resized (headers 960 px, screenshots 640 px) and cached in `user://starter_thumbs` (24 MB cap, oldest evicted). Templates without images get a themed placeholder; videos open in the browser (*Watch preview*). Logic lives in [`hub_starters.gd`](scripts/gdscript/hub_starters.gd)
- **Editors** — CDN catalogs (Stable / Preview / Nightly) + CLI install/uninstall, with the activity log tucked behind *Show activity log* and less-used tools (local build, components, health check) in the ⋮ menu
- **News** — Blazium Engine articles (`cdn.blazium.app/articles/rss.xml`) and Blazium Games posts (`cdn.blazium.online/articles/rss.xml`) as cards with header images, newest first, opening on the Engine filter, readable in-app (BBCode body + external `hosts` links from each article’s `meta.json`). Covers (PNG, JPEG, SVG) load and cache like template images (`user://news_covers`); the saved list shows at once and the feeds are re-checked in the background
- **Dashboard** — everything Blazium Games (Overview, Publish, Crashes, Bug Tickets, Analytics) behind a Blazium Games sign-in; signed out, the page is a sign-in card. Clicking a bug ticket or crash opens it in its own window (status actions, report, searchable attached log, screenshot; or the stack trace, every reported field, copy/save as Markdown), and several can be open side by side
- **Settings** — CLI path, editor install path, close-to-tray (Windows), privacy, update check, activity log
- **Plain-language messages** — raw CLI/CDN errors are logged in full and shown to people through [`hub_text.gd`](scripts/gdscript/hub_text.gd)
- **System tray** (Windows) — show, recent projects, quit
- **URI scheme** `blazium://` — registered by Windows/Linux installers

</details>

<details>
<summary><b>Links, security and build details</b></summary>

### `blazium://` links

| URI | Action |
|-----|--------|
| `blazium://hub` | Launch/focus Hub via CLI remote_control |
| `blazium://open?path=…` | Open the project in the editor via CLI |
| `blazium://load?path=…` | Open the project in the editor (full profile) via CLI |
| `blazium://project/<encoded-path>` | Shorthand for opening the project in the editor |
| `blazium://install?version=…` | Install editor via CLI |
| `blazium://register?path=…` | Register a local editor binary via CLI |

Flow: OS protocol handler → **`blazium-cli handle-uri`** → Hub or editor over authenticated `remote_control` (CLI launches the target if needed and waits until healthy).

#### Hub remote secret (`hub_remote.json`)

CLI↔Hub auth uses port `39218` and a shared token file.

**Load order:** (1) user `%APPDATA%\blazium\hub_remote.json` / `~/.config/blazium/hub_remote.json`, then (2) machine `%ProgramData%\blazium\hub_remote.json` / `/etc/blazium/hub_remote.json`. Create only when neither is valid (runtime creates the **user** file).

**Installers always ensure the machine file** (idempotent; never rotates a valid token):

- Windows Inno (`[Code]` post-install, exit codes ignored): prefers bundled `blazium-cli hub-remote ensure` (machine `--path` under `{commonappdata}`, user via `ExecAsOriginalUser`), then falls back to Hub `--headless --ensure-hub-remote`.
- Linux postinst: Hub ensure to `/etc/blazium/hub_remote.json` (falls back to `blazium-cli hub-remote ensure --path …`); failures do not fail package configure.

Headless ensure: `BlaziumHub --headless --ensure-hub-remote [--hub-remote-path=<abs>] --quit`.

**Windows fresh vs upgrade:** Setup sets `HKLM\SOFTWARE\Blazium\Hub` → `InstallKind`=`fresh`|`upgrade`, `InstallVersion`, and on upgrade `PreviousVersion` when available. Uninstall wipes user and machine `blazium` secret dirs.

### Input hardening

Untrusted ingress (CDN, News BBCode/`hosts`, SingleInstance IPC, `hub_remote.json`, CLI JSON, URIs, settings paths) goes through [`scripts/gdscript/hub_sanitize.gd`](scripts/gdscript/hub_sanitize.gd):

- **CDN fetches** — `https://cdn.blazium.app` only, with response size caps (starter screenshots/videos additionally limited to `/starters/`, starter names to `[a-z0-9_-]`, GitHub links to `https://github.com/`)
- **External opens** — `https` only (no `javascript:` / credentials); BBCode tags allowlisted before display
- **remote_control** — bind host forced to loopback even if config is poisoned
- **SingleInstance / URIs** — only `SHOW` or `blazium:` messages; non-scheme URIs rejected

### Low-end build

Hub is a **2D UI app**. Runtime settings use `gl_compatibility`, low processor mode, and no XR/3D effects ([`project.godot`](project.godot)).

When editing Hub in a full Blazium editor, import [`config/hub_low_end.profile`](config/hub_low_end.profile) via **Editor → Manage Feature Profiles…** to hide 3D/asset-lib clutter.

**CI builds a custom Blazium editor + `template_release`** from the newest published `blazium_4.8` build of `blazium-games/blazium`, release or nightly, for Linux and Windows, x86_64 and x86_32, using the allowlist in [`ci/hub_scons.env`](ci/hub_scons.env). [`ci/resolve_engine_build.py`](ci/resolve_engine_build.py) picks that build and stops when it cannot tell:

- `modules_enabled_by_default=no` + GDScript, freetype, text_server_fb, svg, mbedtls, **httpserver**, **remote_control**, **crash_reporter**, **analytics**
- Export-tool editor: baked `editor_app_id=blazium-hub` (do not pass `--app-id` / `--build-id` to the engine)
- Templates: `disable_3d=yes`, `hub_build=yes`, locked `template_app_id=blazium-hub` plus official crash/analytics URLs, `vulkan=no`, `openxr=no`, `d3d12=no`, `optimize=size`, `lto=full`
- **No** `template_debug`, tests, Mono, Luau, or JustAMCP in the shipped binary
- Runners: **`ubuntu-22.04`** and **`windows-2022`** (oldest supported GitHub-hosted images)

See [`ci/README.md`](ci/README.md) for editor vs template flag rules.

### `production.env` (admins)

Script encryption for release exports:

1. Copy [`production.env.example`](production.env.example) → `production.env` (gitignored).
2. Set `SCRIPT_ENCRYPTION_KEY` to a 64-char hex value (`openssl rand -hex 32`).
3. Paste the **same file contents** into the GitHub Actions repository secret **`PRODUCTION_ENV`** so CI can materialize `production.env` at export time (never committed, scrubbed after jobs).

Rotate the key by updating local `production.env` and the `PRODUCTION_ENV` secret together.

### Packaging and CDN

- **Windows:** Inno Setup — [`packaging/windows/blazium-hub.iss`](packaging/windows/blazium-hub.iss). Setup requires **admin** (machine-wide `{autopf}\Blazium`, no `/CURRENTUSER`) and grants Users modify on that folder. `BlaziumHub.exe` is installed in `{autopf}\Blazium\Engine` and stays a normal process, so the finish page, Start Menu, and desktop shortcut launch without a UAC prompt. `blazium-cli.exe` and `crash_reporter.exe` stay in `{autopf}\Blazium`. The Start Menu folder `Blazium` contains BlaziumHub, Uninstall, [blazium.app](https://blazium.app), and [Blazium Docs](https://docs.blazium.app). Registers `blazium://` to `blazium-cli`. An optional task downloads BlaziumLauncher into `{autopf}\Blazium\Games`.
- **Linux:** nfpm `.deb` — [`packaging/linux/nfpm.yaml`](packaging/linux/nfpm.yaml) + `x-scheme-handler/blazium`. x86_64 also builds `BlaziumHub-<version>-x86_64.AppImage` with [`packaging/linux/build_appimage.sh`](packaging/linux/build_appimage.sh). The `.deb` stays the package Cerebro registers, so `blazium-cli update apply --product hub` still installs it. The download page reads `appimage.json` beside the image on the CDN.

CI (`.github/workflows/cicd.yml`) builds Linux and Windows installers for x86_64 and x86_32. CDN upload runs only after every required build exists, then signing, then Spaces and Cerebro.

Installers: [cdn.blazium.app](https://cdn.blazium.app) · `/dev-tools/download?tool=hub`.

</details>

## License

MIT. See [LICENSE](LICENSE).
