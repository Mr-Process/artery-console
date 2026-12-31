// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public extension AppModel {

    var jobsClient: BloodJobsClient {
        BloodJobsClient(base: paths.bloodJobsBase, token: BloodJobsClient.tokenFromEnvironment())
    }

    // MARK: blood-jobs runs

    func refreshBoard() async {
        boardLoading = true
        defer { boardLoading = false }
        do {
            boardRuns = try await jobsClient.runs(limit: 50)
            boardError = nil
        } catch {
            boardError = error.localizedDescription
        }
    }

    func openBoardRun(_ id: String) async {
        selectedBoardRunID = id
        boardJournal = ""
        do {
            let run = try await jobsClient.run(id: id)
            boardJournal = run?.journal ?? ""
        } catch {
            boardError = error.localizedDescription
        }
    }

    // MARK: schedules

    func refreshSchedules() async {
        do {
            schedules = try await jobsClient.schedules()
            schedulesError = nil
        } catch {
            schedulesError = error.localizedDescription
        }
    }

    // MARK: subagents

    /// `trail spawn MODEL PROMPT [ENDPOINT] [JOURNAL]` — a child loop with its
    /// own journal, chained into a parent record that carries the child hash.
    func spawnSubagent(prompt: String, model: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let chosen = model.isEmpty ? config.defaultModel : model
        guard !chosen.isEmpty else {
            log("subagent", "Pick a model first.", level: "error")
            return
        }
        ensureDirectories()
        let journal = paths.runsDirectory + "/subagent-\(Self.stamp()).jsonl"
        var run = SubagentRun(prompt: trimmed, model: chosen, state: .running, output: "",
                              childHash: "", childRecords: 0, startedAt: Date())
        subagents.insert(run, at: 0)
        let subID = run.id
        let trail = paths.trail
        let args = ["spawn", chosen, trimmed, paths.chatEndpoint, journal]
        Task {
            let r = await ProcessRunner.run(executable: trail, arguments: args, timeout: 300)
            run.state = r.exitCode == 0 ? .done : .failed
            var out: [String] = []
            for line in r.stdout.split(whereSeparator: \.isNewline) {
                let s = String(line)
                if s.hasPrefix("child hash:") {
                    let parts = s.split(separator: " ").map(String.init)
                    if let hi = parts.firstIndex(of: "hash:"), hi + 1 < parts.count { run.childHash = parts[hi + 1] }
                    if let ci = parts.firstIndex(of: "records:"), ci + 1 < parts.count { run.childRecords = Int(parts[ci + 1]) ?? 0 }
                    continue
                }
                if s.hasPrefix("journal:") { continue }
                out.append(s)
            }
            run.output = out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if r.exitCode != 0 { run.output = r.stderr.isEmpty ? "spawn failed (exit \(r.exitCode))" : r.stderr }
            if let i = self.subagents.firstIndex(where: { $0.id == subID }) { self.subagents[i] = run }
            self.log("subagent", r.exitCode == 0 ? "Child finished · \(run.childRecords) records · hash \(run.childHash.prefix(10))" : "spawn failed", level: r.exitCode == 0 ? "ok" : "error")
            self.loadRunsFromDisk()
        }
    }
}

// MARK: - Capability map (Hermes coverage shown in the app)

public struct CapabilityRow: Identifiable, Hashable {
    public let id = UUID()
    public let name: String
    public let status: String   // "In app" | "Blood backend" | "Deferred"
    public let detail: String
    public let symbol: String
}

public enum CapabilityMap {
    public static let channels: [CapabilityRow] = [
        CapabilityRow(name: "macOS chat", status: "In app", detail: "This app's Chat pane runs trail's session memory against local Ollama.", symbol: "bubble.left.and.bubble.right"),
        CapabilityRow(name: "CLI", status: "Blood backend", detail: "trail, cascade, assay, ligand, blast and blood all run from the terminal.", symbol: "terminal"),
        CapabilityRow(name: "Local webhook bridge", status: "In app", detail: "POST /inbound/<channel> on 127.0.0.1 routes a provider payload through trail and returns the reply.", symbol: "arrow.triangle.branch"),
        CapabilityRow(name: "Telegram", status: "Built · needs credential", detail: "Inbound webhook to /inbound/telegram; reply via sendMessage. Set TELEGRAM_BOT_TOKEN.", symbol: "paperplane"),
        CapabilityRow(name: "Discord", status: "Built · needs credential", detail: "Inbound webhook to /inbound/discord; reply via the channel messages API. Set DISCORD_BOT_TOKEN.", symbol: "message"),
        CapabilityRow(name: "Slack", status: "Built · needs credential", detail: "Inbound Events payload to /inbound/slack; reply via chat.postMessage. Set SLACK_BOT_TOKEN.", symbol: "number"),
        CapabilityRow(name: "WhatsApp", status: "Built · needs credential", detail: "Cloud API webhook to /inbound/whatsapp; reply via the messages endpoint. Set WHATSAPP_TOKEN and WHATSAPP_PHONE_NUMBER_ID.", symbol: "phone.bubble"),
        CapabilityRow(name: "Signal", status: "Built · needs credential", detail: "Inbound envelope to /inbound/signal; reply via signal-cli send. Set SIGNAL_ACCOUNT (and SIGNAL_CLI if not on PATH).", symbol: "lock.bubble"),
        CapabilityRow(name: "Email", status: "Built · needs credential", detail: "Inbound JSON or RFC 822 POST to /inbound/email; reply via local sendmail. Set EMAIL_FROM.", symbol: "envelope"),
    ]

    public static let connections: [CapabilityRow] = [
        CapabilityRow(name: "Skills loader", status: "In app", detail: "Reads SKILL.md files (frontmatter + body) from ~/.os3/skills and loads one into the chat prompt.", symbol: "book"),
        CapabilityRow(name: "MCP server", status: "Blood backend", detail: "blood-mcp exposes a Blood MCP server over stdio (pkg/mcp).", symbol: "server.rack"),
        CapabilityRow(name: "MCP client", status: "In app", detail: "MCP pane spawns a stdio server, calls initialize, tools/list and tools/call over JSON-RPC.", symbol: "cable.connector"),
        CapabilityRow(name: "Terminal: local", status: "Blood backend", detail: "trail tools and cascade run local commands on this Mac.", symbol: "macbook"),
        CapabilityRow(name: "Terminal: SSH", status: "Blood backend", detail: "A cascade step can run /usr/bin/ssh directly; no separate backend.", symbol: "network"),
        CapabilityRow(name: "Terminal: Docker", status: "In app", detail: "Sandboxes pane builds docker run --rm -i --network none <image> sh -lc <command>; runs through Colima on this Mac.", symbol: "shippingbox"),
        CapabilityRow(name: "Terminal: Modal", status: "Built · needs credential", detail: "Sandboxes pane runs a generated modal sandbox script; needs the modal CLI, MODAL_TOKEN_ID and MODAL_TOKEN_SECRET.", symbol: "cloud"),
        CapabilityRow(name: "Terminal: Daytona", status: "Built · needs credential", detail: "Sandboxes pane POSTs to the Daytona toolbox process/execute endpoint; needs DAYTONA_API_KEY and DAYTONA_SANDBOX_ID.", symbol: "bolt.horizontal.cloud"),
        CapabilityRow(name: "Terminal: Vercel Sandbox", status: "Built · needs credential", detail: "Sandboxes pane POSTs to the Vercel Sandbox cmd endpoint; needs VERCEL_TOKEN and VERCEL_SANDBOX_NAME.", symbol: "triangle"),
        CapabilityRow(name: "Terminal TUI", status: "Blood backend", detail: "trail console is a self-contained HTML timeline with j/k navigation.", symbol: "keyboard"),
        CapabilityRow(name: "Heartbeat watchdog (H2)", status: "In app", detail: "A running turn with no new journal record for 120 s is escalated once, stopped, and marked failed with a timeout message.", symbol: "heart.text.square"),
        CapabilityRow(name: "Exit-code mapping (H3)", status: "In app", detail: "Finished runs and chat turns classify their exit code: 75/124/429 are transient and retryable; 127/137/143 are terminal.", symbol: "arrow.triangle.branch"),
        CapabilityRow(name: "429 backoff (H4)", status: "In app", detail: "HTTP calls retry on 429/503 with exponential backoff, honouring Retry-After, including a single-key local Ollama endpoint.", symbol: "clock.arrow.2.circlepath"),
        CapabilityRow(name: "Failed-run tray card (H6)", status: "In app", detail: "The menu-bar card shows the newest failed run with its exit classification, and offers Retry when it is retryable.", symbol: "menubar.rectangle"),
    ]
}
