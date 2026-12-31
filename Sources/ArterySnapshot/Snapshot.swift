// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit
import ArteryCore
import ArteryUI

/// Offscreen SwiftUI renders for docs. Runs the same RootView the app shows,
/// with the real trail binary's tool schema hashes and (when given) a real
/// journal on disk.
@main
struct SnapshotMain {
    @MainActor
    static func main() async {
        let args = CommandLine.arguments
        let outDir = value(after: "--out", in: args) ?? "docs"
        let journalPath = value(after: "--journal", in: args)
        let dir = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let model = AppModel(loadsState: false)
        model.config.paths = EnginePaths.detect()
        model.toolSpecs = await model.engine.toolSpecs()
        model.approvedTools = ["read_file", "list", "search"]
        model.models = [
            OllamaModel(name: "qwen4-35b-a3b-abliterate:32k", sizeBytes: 21_300_000_000, parameterSize: "35B"),
            OllamaModel(name: "qwen35-9b-abliterate:32k", sizeBytes: 6_100_000_000, parameterSize: "9B"),
            OllamaModel(name: "gemma4-12b-abliterate:32k", sizeBytes: 8_000_000_000, parameterSize: "12B"),
        ]
        model.config.defaultModel = "qwen35-9b-abliterate:32k"
        model.config.fallbackModels = ["qwen4-35b-a3b-abliterate:32k"]

        var records: [JournalRecord] = []
        var verdict: VerifyVerdict?
        if let journalPath, let text = try? String(contentsOfFile: journalPath, encoding: .utf8) {
            records = BloodParse.journal(text)
            verdict = await model.engine.verify(journalPath: journalPath)
        }
        if records.isEmpty {
            records = demoRecords()
            verdict = VerifyVerdict(records: records.count, chainProblems: 0, replayProblems: 0, ok: true)
        }

        var run = RunSession(prompt: "Read README.md, count the lines in it, then answer with the number.",
                             model: model.config.defaultModel, state: .done, records: records,
                             verdict: verdict, output: records.last(where: { $0.kind == "final" })?.result ?? "",
                             guarded: records.contains(where: { $0.kind == "approval" }),
                             budget: 0, journalPath: journalPath ?? "run-demo.jsonl", elapsed: 4.2)
        run.startedAt = Date().addingTimeInterval(-120)
        model.runs = [run]
        model.selectedRunID = run.id
        model.section = .runs
        model.logs = [
            LogEntry(date: Date(), category: "run", message: "Finished · \(verdict?.summary ?? "") · 4.2s", level: "ok"),
            LogEntry(date: Date().addingTimeInterval(-60), category: "verify", message: "run-demo.jsonl: chain ok", level: "ok"),
            LogEntry(date: Date().addingTimeInterval(-120), category: "app", message: "Artery opened. \(model.toolSpecs.count) trail tools, 3 Ollama models.", level: "ok"),
        ]

        let dark = ColorScheme.dark
        render(RootView(model: model), name: "runs.png", paletteScheme: dark, dir: dir)

        model.selectedRunID = nil
        render(RootView(model: model), name: "composer.png", paletteScheme: dark, dir: dir)

        model.section = .approvals
        render(RootView(model: model), name: "approvals.png", paletteScheme: dark, dir: dir)

        model.section = .tasks
        model.tasks = [demoTask()]
        render(RootView(model: model), name: "tasks.png", paletteScheme: dark, dir: dir)

        model.section = .tools
        render(RootView(model: model), name: "tools.png", paletteScheme: dark, dir: dir)

        model.section = .channels
        render(RootView(model: model), name: "channels.png", paletteScheme: dark, dir: dir)

        model.section = .skills
        model.skills = [
            Skill(id: "nano-pdf", name: "nano-pdf",
                  description: "Edit text in existing PDFs via natural-language prompts.",
                  path: "~/.os3/skills/nano-pdf/SKILL.md",
                  body: "# nano-pdf\n\nEdit PDFs using natural-language instructions.\n\n## Usage\n\nnano-pdf edit <file.pdf> <page_number> \"<instruction>\"",
                  requiresBins: ["uv", "pip"]),
            Skill(id: "github", name: "github",
                  description: "Work with GitHub issues, pull requests and repositories.",
                  path: "~/.os3/skills/github/SKILL.md",
                  body: "Use the gh CLI for issues, pull requests and checks.",
                  requiresBins: ["gh"]),
            Skill(id: "ffmpeg", name: "ffmpeg",
                  description: "Audio/video processing with ffmpeg: convert, extract, compress, trim.",
                  path: "~/.os3/skills/ffmpeg/SKILL.md",
                  body: "Translate, convert and trim media with ffmpeg."),
        ]
        model.skillsQuery = ""
        model.selectedSkillID = "nano-pdf"
        render(RootView(model: model), name: "skills.png", paletteScheme: dark, dir: dir)

        model.section = .mcp
        model.mcpServers = [
            MCPServerConfig(name: "filesystem", command: "npx", args: ["-y", "@modelcontextprotocol/server-filesystem", "/tmp"]),
            MCPServerConfig(name: "blood", command: "blood-mcp", args: ["--stdio"]),
        ]
        model.mcpConnectedServer = "filesystem"
        model.mcpTools = [
            MCPTool(name: "read_file", description: "Read a file from the allowed directory.",
                    inputSchema: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}}}"),
            MCPTool(name: "list_directory", description: "List a directory.",
                    inputSchema: "{\"type\":\"object\",\"properties\":{\"path\":{\"type\":\"string\"}}}"),
        ]
        model.mcpSelectedTool = "read_file"
        model.mcpArguments = "{\"path\":\"/tmp/runbook.md\"}"
        model.mcpResult = "The scheduler retries a failed step up to three times."
        model.mcpStatus = "Connected to filesystem · 2 tools"
        render(RootView(model: model), name: "mcp.png", paletteScheme: dark, dir: dir)

        model.section = .sandboxes
        model.sandboxBackend = .docker
        model.sandboxCommand = "echo artery sandbox ok"
        model.sandboxPlanSummary = "docker run --rm -i --network none alpine:3.20 sh -lc \"echo artery sandbox ok\""
        model.sandboxMissing = []
        model.sandboxResult = "artery sandbox ok"
        render(RootView(model: model), name: "sandboxes.png", paletteScheme: dark, dir: dir)

        render(IconView(), name: "icon_1024.png", width: 1024, height: 1024, paletteScheme: dark, dir: dir)
        print("snapshots written to \(dir.path)")
    }

    static func value(after flag: String, in args: [String]) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    @MainActor
    static func render<V: View>(_ view: V, name: String, width: CGFloat = 1440, height: CGFloat = 900,
                                paletteScheme: ColorScheme, dir: URL) {
        let content = view
            .environment(\.colorScheme, paletteScheme)
            .environment(\.arterySnapshot, true)
            .frame(width: width, height: height)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        guard let cg = renderer.cgImage else {
            print("render failed: \(name)")
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        if let data = rep.representation(using: .png, properties: [:]) {
            let url = dir.appendingPathComponent(name)
            try? data.write(to: url)
            print("wrote \(name) \(Int(width))x\(Int(height)) \(data.count) B")
        }
    }

    static func demoRecords() -> [JournalRecord] {
        [
            JournalRecord(step: 0, kind: "approval", model: "qwen35-9b-abliterate:32k", tool: "read_file",
                          args: "{\"path\":\"README.md\"}", result: "allowed", prev: "genesis",
                          hash: "9a1c4c0e7b6f5b0a1d3e5f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4",
                          tokens: 0, schemaHash: "28147b101628baac64618a164293b493f6a15f6dda310970b3fd0f8195ba8653"),
            JournalRecord(step: 1, kind: "tool", model: "qwen35-9b-abliterate:32k", tool: "read_file",
                          args: "{\"path\":\"README.md\"}", result: "# trail — a hash-chained agent loop journal in Blood …",
                          prev: "9a1c4c0e7b6f5b0a1d3e5f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4",
                          hash: "b7d2e4f6a8c0e1d3f5a7b9c1d2e4f6a8b0c2d4e6f8a1b3c5d7e9f0a2b4c6d8e0",
                          tokens: 212),
            JournalRecord(step: 2, kind: "final", model: "qwen35-9b-abliterate:32k", result: "README.md has 141 lines.",
                          prev: "b7d2e4f6a8c0e1d3f5a7b9c1d2e4f6a8b0c2d4e6f8a1b3c5d7e9f0a2b4c6d8e0",
                          hash: "c1e3a5b7d9f0a2c4e6b8d0f2a4c6e8b0d2f4a6c8e0b2d4f6a8c0e2b4d6f8a0c2",
                          tokens: 310),
        ]
    }

    static func demoTask() -> CascadeRun {
        CascadeRun(id: "demo", name: "artery-task", state: .done, log: [
            CascadeStepRecord(task: "artery-task", step: "prepare", attempt: 1, maxAttempts: 1, status: "ok", exitCode: 0, elapsedMs: 4, stdout: "preparing workspace", stderr: ""),
            CascadeStepRecord(task: "artery-task", step: "flaky-build", attempt: 1, maxAttempts: 3, status: "failed", exitCode: 3, elapsedMs: 12, stdout: "", stderr: "transient"),
            CascadeStepRecord(task: "artery-task", step: "flaky-build", attempt: 2, maxAttempts: 3, status: "ok", exitCode: 0, elapsedMs: 8, stdout: "cache-hit", stderr: ""),
            CascadeStepRecord(task: "artery-task", step: "verify", attempt: 1, maxAttempts: 1, status: "ok", exitCode: 0, elapsedMs: 3, stdout: "all green", stderr: ""),
        ], output: "result: ok  steps logged: 4", startedAt: Date().addingTimeInterval(-30), elapsed: 0.4,
            logPath: "task-demo.log.jsonl")
    }
}

/// The app icon: a crimson drop over obsidian with a pulse through it.
struct IconView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 210, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1A0A10), Color(hex: 0x09080A)], startPoint: .top, endPoint: .bottom))
            RadialGradient(colors: [Color(hex: 0xFF3B5C, opacity: 0.42), .clear], center: .init(x: 0.5, y: 0.36), startRadius: 10, endRadius: 520)
            VStack(spacing: 34) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 300, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFF5C77), Color(hex: 0xC2123A)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Color(hex: 0xFF3B5C, opacity: 0.45), radius: 60, y: 20)
                PulseRule(color: Color(hex: 0xFFB3C0), height: 92).frame(width: 520)
            }
        }
        .frame(width: 1024, height: 1024)
        .clipShape(RoundedRectangle(cornerRadius: 210, style: .continuous))
        .padding(44)
    }
}
