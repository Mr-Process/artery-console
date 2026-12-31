<h1 align="left"><img src="docs/logo/artery-mark.svg" width="44" alt="Artery"> Artery</h1>

<p><img src="docs/logo/artery-lockup.svg" width="420" alt="Artery — Blood agent console"></p>

A native macOS console for the **Blood** agent stack. SwiftUI/AppKit interface, Blood
binaries as engines: **trail** (agent loop + BLAKE3 hash-chained journal), **cascade**
(task runner), **assay** (eval harness), **ligand** (corpus citations), **blast**
(tokenizer, stats, embeddings, search), and the blood-jobs Worker (board, schedules).

Built for macOS 14+ with Swift 6.4. Local Ollama only — no cloud keys, no accounts.

![Runs](docs/runs.png)

## Architecture

| Target | What it is |
|---|---|
| `ArteryCore` | Models, journal/cascade/assay parsers, Ollama client, process runner, engine-path detection |
| `ArteryUI` | SwiftUI views + `AppModel` actions; sidebar of 19 panes, snapshot-aware controls, `Design/` (mark geometry, `IconGlyph`, `ChainSeal`, `QuietBreath`, `StepReveal`, launch) |
| `Artery` | The app executable (`Artery.app`, hidden title bar, menus, keyboard shortcuts) |
| `ArterySnapshot` | Offscreen `ImageRenderer` docs renderer, runs the same `RootView` |

The app never embeds an agent loop. Every pane calls a Blood binary or the Worker:

| Pane | Engine | What it does |
|---|---|---|
| Chat | trail `session` | session-memory chat against local Ollama; facts injected from `*.facts` |
| Sessions | trail | JSONL session files in the sessions directory |
| Runs | trail `chat` / `guard` / `budget` / `resume` / `verify` / `console` | live journal polling, chain verdict, replay, console HTML, resume from last verified step |
| Tasks | cascade `run` | ordered steps, retries, per-step timeout, JSONL step log |
| Evals | assay | exact/contains/prefix scoring, journal grading, ligand citation check |
| Approvals | trail `guard` policy | deny-by-default policy file; grant pinned to the tool's `schema_hash` |
| Tools | trail `schema` | the eight trail tools with their schema hashes |
| Models | Ollama `/api/tags` | model picker and fallback list |
| Subagents | trail `spawn` | child run in its own journal, final hash recorded in the parent |
| Schedules | blood-jobs Worker | `GET/POST/DELETE /schedules`, cron `*/15` |
| Board | blood-jobs Worker | uploaded journals with chain verdict and console HTML |
| Channels | local webhook gateway | inbound parsers + outbound replies for Telegram, Discord, Slack, WhatsApp, Signal, Email; loopback `POST /inbound/<channel>` |
| Skills | SkillLoader | `SKILL.md` files from `~/.os3/skills`; search, read, load into the chat prompt |
| MCP | MCPClient | stdio JSON-RPC client: initialize, tools/list, tools/call |
| Sandboxes | SandboxPlanner | Docker (Colima on Mr.32), Modal, Daytona and Vercel Sandbox adapters with plan + missing setup |
| Memory | trail session facts | facts file edited beside the active chat session |
| Config / Logs / Settings | — | config file, app log, engine paths and defaults |

## Build and run

```sh
swift build               # debug
swift test                # unit + integration (integration needs local Ollama)
sh scripts/bundle.sh      # builds dist/Artery.app (release, ad-hoc signed)
open dist/Artery.app
```

Engine paths default to `~/Dev/active/<engine>/…` and can be overridden with
`ARTERY_TRAIL`, `ARTERY_CASCADE`, `ARTERY_ASSAY`, `ARTERY_LIGAND`, `ARTERY_BLAST`,
`ARTERY_BLOOD`, `ARTERY_OLLAMA`, or in the Config pane.

## Tests

`swift test --filter ArteryCoreTests` — 34/34 pass (parsers, policy hash pin, real
trail verify on a fixture, skills, MCP client, channel gateway, sandbox planners).

`swift test --filter ArteryIntegrationTests` — drives the same `AppModel` actions
the UI calls against the real Blood binaries and local Ollama
(`qwen35-9b-abliterate:32k`):

| Test | Result |
|---|---|
| test01ChatSessionMemory | pass |
| test02RunLiveJournalVerifyResume | pass |
| test03GuardedApprovalAllowed | pass |
| test04GuardedRefusalOfUnlistedTool | pass |
| test05TokenBudgetExceeded | pass |
| test06CascadeRetryTimeoutAndStepLog | pass |
| test07AssayScoreAndCitationCheck | pass |
| test08SubagentSpawn | pass |
| test09BoardRunsAndSchedules | pass |
| test10LigandCitations | pass |
| test11BlastTokenizerAndEmbeddingSearch | pass (tokenizer + stats + embed/search via nomic-embed-text:latest) |
| test12DockerSandboxRuns | pass (`docker run --rm -i --network none alpine:3.20 sh -lc "echo artery sandbox ok"` → `artery sandbox ok`) |

See [COVERAGE.md](COVERAGE.md) for the Hermes capability and agentic-gaps checklist.

## Design

The vessel that carries the agent: an open arterial ring, a pulse through its
lumen, and the agent as a gold droplet leaving the vessel. Dark and light
variants, a 1024 app icon, an 18 px menu-bar template, and a 24-icon custom set
(19 panes + 5 tray states) on one 24 px grid at 1.75 stroke.

| Artery mark | Blood surface | App icon | Light icon |
|---|---|---|---|
| ![Artery mark](docs/logo/artery-mark.png) | ![Blood mark](docs/logo/blood-mark.png) | ![App icon](docs/icon_1024.png) | ![Light icon](docs/icon_light_1024.png) |

Motion is short and meaningful: a gold comet on the mark while a run is live,
journal steps revealing as they arrive, the chain seal sweeping when a verdict
lands, the empty state breathing quietly, and a launch draw-in. All of it is
still under Reduce Motion. See [docs/DESIGN.md](docs/DESIGN.md) for the mark,
the full icon set (`docs/icons/`), and the motion table.

![Launch](docs/launch.png)

## Screenshots

| Chat | Approvals | Tasks |
|---|---|---|
| ![Chat](docs/composer.png) | ![Approvals](docs/approvals.png) | ![Tasks](docs/tasks.png) |

![Tools](docs/tools.png)

| Skills | MCP | Sandboxes |
|---|---|---|
| ![Skills](docs/skills.png) | ![MCP](docs/mcp.png) | ![Sandboxes](docs/sandboxes.png) |

## License

MIT © 2026 NovaTerra Ventures LLC — see [LICENSE](LICENSE).
