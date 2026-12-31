# Coverage checklist

Every capability in `blood-vs-hermes.md` and every item in
`agentic-gaps-and-solutions.md`, mapped to the app, to a Blood engine, or deferred
with the reason. Written 2026-12-30 (America/Chicago).

Legend: **In app** — a pane/control does it; **Blood backend** — a Blood engine does
it and the app exposes it; **Deferred** — not built here, reason given.

## Hermes capabilities (blood-vs-hermes.md comparison)

| Hermes capability | Where it lives here | Status |
|---|---|---|
| Agent loop | trail `chat` / `session` / `guard` / `budget`; Chat + Runs panes | In app + Blood backend |
| Audit / replay | trail hash-chained JSONL, `verify`, `replay`, `console`; Runs detail + Board | In app + Blood backend |
| Tools (40+ in Hermes) | trail: 8 tools (echo, count, upper, read_file, write_file, list, search, fetch) with schema hashes; Tools pane | Blood backend (narrower set) |
| Channels | Channels pane: local webhook gateway `POST /inbound/<channel>`; parsers + reply builders for all six | **In app** (Telegram/Discord/Slack/WhatsApp/Signal/Email built; outbound needs the channel credential) |
| Memory | trail session facts JSONL, `--continue`, context trim; Memory + Sessions panes | In app + Blood backend |
| Skills | `SkillLoader` (SKILL.md frontmatter + body), Skills pane, load into chat prompt | **In app** |
| Scheduling | blood-jobs Worker cron `*/15`, `/schedules`; Schedules pane | In app + Blood backend |
| Subagents | trail `spawn` child loop, parent records child hash; Subagents pane | In app + Blood backend |
| Model routing / fallbacks | local Ollama list + ordered fallback in the model arg (`m1,m2`); Models pane | In app + Blood backend |
| Guards / approvals | trail `guard` policy, deny-by-default, `approval` record with `schema_hash`; Approvals pane | In app + Blood backend |
| Terminal backends | local process, SSH; Sandboxes pane adapters for Docker, Modal, Daytona, Vercel Sandbox | **In app** (Docker runs through Colima on Mr.32; cloud backends need their env credential) |
| MCP | blood-mcp server exists; `MCPClient` stdio JSON-RPC client + MCP pane | **In app** |
| Eval | assay scoring, journal grading, ligand citation check; Evals pane | In app + Blood backend |
| UI | this macOS app, trail console HTML, gated web console | In app |
| Portability | static Blood binaries, no runtime deps | Blood backend |
| Web side | blood-jobs Worker + gated consoles; Board pane reads runs | In app + Blood backend |

BH1–BH8 from `blood-vs-hermes.md` — all shipped earlier and surfaced here:
BH1 console (Runs → Export console HTML), BH2 memory (Chat/Sessions/Memory),
BH3 guards (Approvals), BH4 task + schedule (Tasks/Schedules), BH5 routing (Models),
BH6 subagents (Subagents), BH7 web console (Board), BH8 tools (Tools).

## agentic-gaps-and-solutions.md — Hermes gaps H1–H9

| # | Gap | Here | Status |
|---|---|---|---|
| H1 | Remembered "Always" approval survives a tool schema change | Approvals pane builds a deny-by-default policy pinned to each tool's `schema_hash`; a changed schema does not match the grant | **In app** (trail `guard`) |
| H2 | Gateway turn can hang silently | `TurnWatchdog` (ArteryCore) heartbeat every 15 s with a 120 s progress timeout; a running turn with no new journal record is escalated once, stopped, and marked failed; trail `resume` continues from the last verified step; Runs → Resume | **In app** (watchdog in the run poller) |
| H3 | Transient provider failure looks like a real failure at exit code | `ExitCodeMap` classifies 0 / 75 (EX_TEMPFAIL) / 124 (timeout) / 429 as transient-retryable and 126 / 127 / 130 / 137 / 143 as terminal; failed runs and chat turns show the classification, and `retryableCodes(optIn:)` is the opt-in set | **In app** |
| H4 | Single-key endpoint never backs off on 429 | `RetryingHTTP` backs off exponentially on 429/503 (honouring Retry-After, capped at 30 s), used by the local Ollama client and channel replies — no credential pool required | **In app** |
| H5 | Background compaction can lose a summary | trail session context trim keeps last 24 per prompt / 200 on disk; Memory pane edits facts | **Blood backend** (no background compaction to lose) |
| H6 | Routine notifications good-news-only | `RunTray.newestFailed` feeds the menu-bar tray card (`TrayCardView`): the newest failed run shows its exit classification and offers Retry when retryable, whether or not a later run succeeded | **In app** |
| H7 | Profile refresh deletes another account's shared login | no accounts or OAuth in this stack | **Not applicable** |
| H8 | In-process guards are not boundaries | design keeps approvals journaled and the backend local; boundary stays the OS | **By design** |
| H9 | Shared-gateway eval has no unified driver | assay is the single eval driver the Evals pane calls | **Blood backend** |

## agentic-gaps-and-solutions.md — struggles B1–B5 and the Blood solutions

| # | Struggle | Smallest Blood piece | App surface | Status |
|---|---|---|---|---|
| B1 | Prompt injection / stale tool authority | trail `guard`: policy file, `schema_hash` in `approval` record; mismatch forces re-approval | Approvals pane; Approvals test counter in sidebar | **In app** |
| B2 | Long-horizon reliability, silent hangs | cascade step timeout + `trail resume` from verified journal | Tasks pane; Runs → Resume | **In app** |
| B3 | Cost and runaway loops | trail `--budget` (blast BPE tokenizer); `budget_exceeded` record | Runs → Budget switch / token count per step | **In app** |
| B4 | Non-determinism, evaluation, trust | assay scoring + journal grading + ligand `[path:line]` citation check | Evals pane | **In app** |
| B5 | Observability, memory/forgetting | trail console HTML, chain verdict, Board upload; memory facts file | Runs detail, Export console, Board, Memory | **In app** |

## Deliberately not in the app

- No embedded LLM, no ML framework, no keys: every model call goes to local Ollama.
- No in-process scheduler: cron stays on the blood-jobs Worker.
- Container isolation is available through the Docker adapter (Colima VM on Mr.32); local process (and SSH via a cascade step) remains the default boundary.
- Channel replies need the channel credential in the environment (TELEGRAM_BOT_TOKEN, DISCORD_BOT_TOKEN, SLACK_BOT_TOKEN, WHATSAPP_TOKEN + WHATSAPP_PHONE_NUMBER_ID, SIGNAL_ACCOUNT, EMAIL_FROM); the gateway runs on 127.0.0.1 only.
