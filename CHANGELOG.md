# Changelog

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
