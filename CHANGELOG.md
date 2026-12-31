# Changelog

## 0.4.0 — 2026-12-31

The visual layer: logos, a full icon set, and motion.

- **Artery mark** — "the vessel that carries the agent": an open arterial ring
  with a pulse through its lumen and the agent as a gold droplet leaving the
  vessel. Dark + light SVGs and 512 PNGs, a 1200×300 banner, and lockups.
- **Blood mark** — the agentic surface: a droplet whose lumen carries the
  hash-chained journal (four nodes on a vein). Dark + light SVG/PNG and lockups.
- **App icon** — 1024 rounded square (824 at 185 radius, mark at 9.375×),
  dark (`docs/icon_1024.png`, used for `AppIcon.icns`) and light
  (`docs/icon_light_1024.png`). Menu-bar template at 18 px plus 36 px.
- **Icon set** — 24 icons: 19 panes (Chat, Sessions, Runs, Tasks, Evals,
  Approvals, Tools, Models, Subagents, Schedules, Board, Channels, Memory,
  Config, Logs, Settings, Skills, MCP, Sandboxes) and 5 states (running, done,
  failed, waiting, timeout). One 24 px grid, 1.75 stroke, round caps, embedded
  in the app (`IconGlyph`, SF Symbol fallback) and placed in `docs/icons/`.
- **Motion** — `ArteryMark(live:)` gold comet on the pulse while a run streams;
  `ArteryLaunchView` draw-in on launch; `.stepReveal` journal reveal;
  `ChainSeal` rim sweep on a verdict; `QuietBreath` empty state. All respect
  Reduce Motion, cap at ~30 fps, and never block.
- **Applied** — sidebar brand and nav use the new mark and icons; tray uses the
  template glyph; `bundle.sh` builds `AppIcon.icns` from the new icon; docs
  screenshots regenerated; README + docs/DESIGN.md added.
- `scripts/design_assets.py`, `scripts/gen_icon_data.py`, `scripts/svg2png.swift`
  regenerate every asset.

## 0.3.0 — 2026-12-30

The four agentic-gaps items that stayed deferred are built, and Docker runs.

- **H2 heartbeat watchdog** — `TurnWatchdog` (ArteryCore) counts heartbeats and
  watches progress. A running turn with no new journal record for 120 s is
  escalated once, its process is stopped, and the run is marked failed with a
  timeout message. The polling loop in `AppModel+Runs` drives it.
- **H3 exit-code mapping** — `ExitCodeMap` classifies exit codes: 0 success,
  75 (EX_TEMPFAIL), 124 (timeout) and 429 are transient and retryable; 126,
  127, 130, 137, 143 and other signals are terminal. Failed runs carry their
  exit code and classification; chat failures show `exit N · transient (retryable)`.
- **H4 429 backoff** — `RetryingHTTP` with `RetryPolicy` retries 429/503 with
  exponential backoff (honouring Retry-After, capped), for a single-key
  endpoint with no credential pool. Used by the local Ollama client and the
  channel reply senders.
- **H6 failed-run tray card** — `RunTray.newestFailed` picks the newest failed
  run and `TrayCardView` shows it in a menu-bar extra with its classification
  and a Retry action when retryable.
- **Docker sandbox** — Docker is installed on Mr.32 (Homebrew docker,
  docker-compose, docker-buildx; Colima 0.10.3 VM with the daemon). The
  Sandboxes Docker adapter now runs: `docker run --rm -i --network none
  alpine:3.20 sh -lc "echo artery sandbox ok"` returns `artery sandbox ok`.
- New `ResilienceTests` (10) in ArteryCoreTests; new integration test 12
  (Docker sandbox). ArteryCoreTests 34/34; integration tests 12/12.

## 0.2.0 — 2026-12-30

Hermes coverage completed. The four capabilities that 0.1.0 left deferred now ship.

- **Skills loader** — `SkillLoader` reads `SKILL.md` frontmatter (name, description,
  requires.bins) and body from `~/.os3/skills`; new Skills pane (search, detail,
  "Use in chat" copies the skill into the chat prompt). `ARTERY_SKILLS_DIR` overrides.
- **MCP client** — `MCPClient` speaks newline-delimited JSON-RPC 2.0 over stdio to a
  spawned server: `initialize`, `notifications/initialized`, `tools/list`, `tools/call`.
  New MCP pane stores servers in `~/Library/Application Support/Artery/mcp-servers.json`,
  connects, lists tools and calls one with JSON arguments.
- **Chat channels** — inbound parsers and outbound reply builders for Telegram, Discord,
  Slack, WhatsApp, Signal and Email; a loopback webhook gateway
  (`POST /inbound/<channel>`, `GET /health`) that runs each message through trail
  session memory. Credentials stay in environment variables; a missing credential is
  reported by name, never stored.
- **Sandbox backends** — Docker, Modal, Daytona and Vercel Sandbox adapters in the
  Sandboxes pane; each shows the exact command or HTTP request it would run and what
  is missing (CLI or env var).
- **blast embed/search** — the skipped test now passes: `nomic-embed-text:latest`
  is installed in local Ollama and the test passes the full `/api/embed` endpoint.
- **ProcessRunner** gained optional stdin.
- Core tests 24/24 (11 new in HermesGapTests); integration tests 11/11 pass.

## 0.1.0 — 2026-12-30

First release of Artery, the native macOS console for the Blood agent stack.

- SwiftUI/AppKit app with 16 panes: Chat, Sessions, Runs, Tasks, Evals, Approvals,
  Tools, Models, Subagents, Schedules, Board, Channels, Memory, Config, Logs, Settings.
- Engines wired: trail (session, chat, guard, budget, resume, verify, console, spawn,
  schema), cascade (run, step log), assay (score, journal grade, citation check),
  ligand (citations), blast (tokenizer, stats, embed, search), blood-jobs Worker
  (board runs, schedules), Ollama model picker.
- Snapshot-aware input controls so offscreen renders show the real UI; `ArterySnapshot`
  renders docs from the same `RootView`.
- App bundle script (`scripts/bundle.sh`) → `dist/Artery.app`.
- Core tests 13/13; integration tests drive live trail runs against local Ollama.

### Engine fixes found while testing

- trail: spawn output `child records` now parsed so subagent record count is shown.
- cascade: a timed-out child (`IoError.TimedOut`) is logged as `status: timeout`,
  `timed_out: true` instead of `failed / could not run`.
- App: `finishRun` now sets the chain verdict in the same update as the terminal
  state (no window where a finished run showed no verdict).
