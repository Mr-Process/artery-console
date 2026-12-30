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
        CapabilityRow(name: "Telegram", status: "Deferred", detail: "No Blood gateway yet. The Worker queue can run jobs but has no inbound bot.", symbol: "paperplane"),
        CapabilityRow(name: "Discord", status: "Deferred", detail: "No Blood gateway yet.", symbol: "message"),
        CapabilityRow(name: "Slack", status: "Deferred", detail: "No Blood gateway yet.", symbol: "number"),
        CapabilityRow(name: "WhatsApp", status: "Deferred", detail: "No Blood gateway yet.", symbol: "phone.bubble"),
        CapabilityRow(name: "Signal", status: "Deferred", detail: "No Blood gateway yet.", symbol: "lock.bubble"),
        CapabilityRow(name: "Email", status: "Deferred", detail: "No inbound mail route in Blood; the blood-jobs Worker has no mail handler.", symbol: "envelope"),
    ]

    public static let connections: [CapabilityRow] = [
        CapabilityRow(name: "MCP server", status: "Blood backend", detail: "blood-mcp exposes a Blood MCP server over stdio (pkg/mcp).", symbol: "server.rack"),
        CapabilityRow(name: "MCP client", status: "Deferred", detail: "trail has no MCP client tool yet, so the app cannot call third-party MCP servers.", symbol: "cable.connector"),
        CapabilityRow(name: "Terminal: local", status: "Blood backend", detail: "trail tools and cascade run local commands on this Mac.", symbol: "macbook"),
        CapabilityRow(name: "Terminal: SSH", status: "Blood backend", detail: "A cascade step can run /usr/bin/ssh directly; no separate backend.", symbol: "network"),
        CapabilityRow(name: "Terminal: Docker / Modal / Daytona / Vercel", status: "Deferred", detail: "No container backend in Blood; the host process is the boundary.", symbol: "shippingbox"),
        CapabilityRow(name: "Terminal TUI", status: "Blood backend", detail: "trail console is a self-contained HTML timeline with j/k navigation; a full-screen TUI is deferred.", symbol: "keyboard"),
    ]
}
