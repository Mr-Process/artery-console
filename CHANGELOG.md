# Changelog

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
