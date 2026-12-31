// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public enum SidebarSection: String, CaseIterable, Identifiable {
    case chat, sessions, runs, tasks, evals
    case approvals, tools, models, subagents, schedules
    case board, channels, memory
    case skills, mcp, sandboxes
    case config, logs, settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .chat: return "Chat"
        case .sessions: return "Sessions"
        case .runs: return "Runs"
        case .tasks: return "Tasks"
        case .evals: return "Evals"
        case .approvals: return "Approvals"
        case .tools: return "Tools"
        case .models: return "Models"
        case .subagents: return "Subagents"
        case .schedules: return "Schedules"
        case .board: return "Board"
        case .channels: return "Channels"
        case .memory: return "Memory"
        case .skills: return "Skills"
        case .mcp: return "MCP"
        case .sandboxes: return "Sandboxes"
        case .config: return "Config"
        case .logs: return "Logs"
        case .settings: return "Settings"
        }
    }

    public var symbol: String {
        switch self {
        case .chat: return "bubble.left.and.bubble.right"
        case .sessions: return "clock.arrow.circlepath"
        case .runs: return "waveform.path.ecg"
        case .tasks: return "chart.bar.doc.horizontal"
        case .evals: return "checkmark.seal"
        case .approvals: return "checkmark.shield"
        case .tools: return "wrench.and.screwdriver"
        case .models: return "cpu"
        case .subagents: return "point.3.connected.trianglepath.dotted"
        case .schedules: return "calendar.badge.clock"
        case .board: return "rectangle.stack"
        case .channels: return "antenna.radiowaves.left.and.right"
        case .memory: return "brain"
        case .skills: return "book"
        case .mcp: return "cable.connector"
        case .sandboxes: return "shippingbox"
        case .config: return "doc.badge.gearshape"
        case .logs: return "list.bullet.rectangle"
        case .settings: return "gearshape"
        }
    }

    public var group: String {
        switch self {
        case .chat, .sessions, .runs, .tasks, .evals: return "Work"
        case .approvals, .tools, .models, .subagents, .schedules, .skills, .sandboxes: return "Control"
        case .board, .channels, .memory, .mcp: return "Connect"
        default: return "System"
        }
    }

    public var keyHint: String {
        let index = SidebarSection.allCases.firstIndex(of: self) ?? 0
        return index < 9 ? "⌘\(index + 1)" : ""
    }
}

public enum RunState: String, Sendable {
    case running, done, failed, stopped
}

public struct RunSession: Identifiable, Hashable {
    public var id: String
    public var prompt: String
    public var model: String
    public var startedAt: Date
    public var state: RunState
    public var records: [JournalRecord]
    public var verdict: VerifyVerdict?
    public var output: String
    public var errorText: String
    public var guarded: Bool
    public var budget: Int
    public var journalPath: String
    public var elapsed: TimeInterval
    public var consolePath: String?
    /// Process exit code when the run finished as a subprocess (H3).
    public var exitCode: Int32?

    public init(prompt: String, model: String, startedAt: Date = Date(), state: RunState = .running,
                records: [JournalRecord] = [], verdict: VerifyVerdict? = nil, output: String = "",
                errorText: String = "", guarded: Bool = false, budget: Int = 0,
                journalPath: String, elapsed: TimeInterval = 0) {
        self.id = journalPath
        self.prompt = prompt
        self.model = model
        self.startedAt = startedAt
        self.state = state
        self.records = records
        self.verdict = verdict
        self.output = output
        self.errorText = errorText
        self.guarded = guarded
        self.budget = budget
        self.journalPath = journalPath
        self.elapsed = elapsed
        self.consolePath = nil
    }

    public var title: String {
        if !prompt.isEmpty { return prompt }
        if let last = records.last, !last.result.isEmpty { return last.result }
        return URL(fileURLWithPath: journalPath).lastPathComponent
    }

    public var totalTokens: Int { records.compactMap(\.tokens).reduce(0, +) }

    public var chainOK: Bool? { verdict?.ok }

    /// Exit classification for a finished run (H3); nil while it runs.
    public var exitClassification: ExitClassification? {
        exitCode.map { ExitCodeMap.classify($0) }
    }

    public var finalAnswer: String {
        if !output.isEmpty { return output }
        return records.last(where: { $0.kind == "final" })?.result ?? ""
    }
}

public struct ChatMessage: Identifiable, Hashable {
    public let id = UUID()
    public var role: String      // user | assistant | note
    public var text: String
    public var date: Date
    public var journalPath: String?
}

public struct ChatSessionFile: Identifiable, Hashable {
    public var id: String { path }
    public let path: String
    public var title: String
    public var entries: Int
    public var updatedAt: Date
    public var promptCount: Int
}

public struct CascadeRun: Identifiable, Hashable {
    public let id: String
    public var name: String
    public var state: RunState
    public var log: [CascadeStepRecord]
    public var output: String
    public var startedAt: Date
    public var elapsed: TimeInterval
    public var logPath: String

    public init(id: String, name: String, state: RunState, log: [CascadeStepRecord], output: String,
                startedAt: Date, elapsed: TimeInterval, logPath: String) {
        self.id = id
        self.name = name
        self.state = state
        self.log = log
        self.output = output
        self.startedAt = startedAt
        self.elapsed = elapsed
        self.logPath = logPath
    }
}

public struct SubagentRun: Identifiable, Hashable {
    public let id = UUID()
    public var prompt: String
    public var model: String
    public var state: RunState
    public var output: String
    public var childHash: String
    public var childRecords: Int
    public var startedAt: Date
}

public struct LogEntry: Identifiable, Hashable {
    public let id = UUID()
    public let date: Date
    public let category: String
    public let message: String
    public let level: String // info | ok | error

    public init(date: Date, category: String, message: String, level: String = "info") {
        self.date = date
        self.category = category
        self.message = message
        self.level = level
    }
}

@MainActor
public final class AppModel: ObservableObject {
    public static let shared = AppModel()

    @Published public var section: SidebarSection = .runs
    @Published public var config: ArteryConfig
    @Published public var toolSpecs: [ToolSpec] = []
    @Published public var models: [OllamaModel] = []
    @Published public var modelsError: String?
    @Published public var runs: [RunSession] = []
    @Published public var selectedRunID: String?
    @Published public var logs: [LogEntry] = []
    @Published public var engineChecks: [EngineKind: EngineCheck] = [:]
    @Published public var configText: String = ""
    @Published public var bootstrapped = false

    // Approvals
    @Published public var approvedTools: Set<String> = []

    // Tasks
    @Published public var tasks: [CascadeRun] = []
    @Published public var selectedTaskID: String?
    @Published public var taskDraft: TaskSpec = TaskSpec(name: "artery-task", steps: [TaskStep(name: "hello", command: "/bin/sh", args: ["-c", "echo artery task ok"])])

    // Evals
    @Published public var evalCases: String = ""
    @Published public var evalJournal: String = ""
    @Published public var evalCorpus: String = ""
    @Published public var evalReport: AssayReport?
    @Published public var evalOutput: String = ""
    @Published public var evalError: String?
    @Published public var evalRunning = false

    // Chat
    @Published public var chatMessages: [ChatMessage] = []
    @Published public var chatInput: String = ""
    @Published public var chatRunning = false
    @Published public var chatSessionPath: String = ""
    @Published public var chatSessionFiles: [ChatSessionFile] = []
    @Published public var chatSelectedSession: String = ""

    // Subagents
    @Published public var subagents: [SubagentRun] = []

    // Board / schedules
    @Published public var boardRuns: [BloodJobRun] = []
    @Published public var boardError: String?
    @Published public var boardLoading = false
    @Published public var selectedBoardRunID: String?
    @Published public var boardJournal: String = ""
    @Published public var schedules: [ScheduleItem] = []
    @Published public var schedulesError: String?

    // Memory
    @Published public var memoryText: String = ""

    // Skills
    @Published public var skills: [Skill] = []
    @Published public var skillsQuery: String = ""
    @Published public var selectedSkillID: String?
    @Published public var skillsDirectory: String = SkillLoader.defaultDirectory()

    // MCP client
    @Published public var mcpServers: [MCPServerConfig] = []
    @Published public var mcpDraftName: String = ""
    @Published public var mcpDraftCommand: String = ""
    @Published public var mcpConnectedServer: String = ""
    @Published public var mcpTools: [MCPTool] = []
    @Published public var mcpSelectedTool: String = ""
    @Published public var mcpArguments: String = "{}"
    @Published public var mcpResult: String = ""
    @Published public var mcpStatus: String = ""
    @Published public var mcpBusy = false

    // Sandbox backends
    @Published public var sandboxBackend: SandboxBackend = .docker
    @Published public var sandboxCommand: String = "echo artery sandbox ok"
    @Published public var sandboxPlanSummary: String = ""
    @Published public var sandboxMissing: [String] = []
    @Published public var sandboxResult: String = ""
    @Published public var sandboxBusy = false

    // Channel gateway
    @Published public var channelGatewayPort: UInt16 = 0
    @Published public var channelGatewayLog: [String] = []

    // H2: heartbeat watchdog. A run with no new journal record for this many
    // seconds is escalated once and stopped.
    @Published public var watchdogSeconds: Int = 120

    // H6: newest failed run, for the tray card.
    @Published public var trayCard: FailedRunCard?

    var mcpClient: MCPClient?
    var channelGateway: ChannelGateway?

    // Memory
    var runningTasks: [String: RunningTask] = [:]
    var pollTasks: [String: Task<Void, Never>] = [:]
    var watchdogs: [String: TurnWatchdog] = [:]

    public let configURL: URL
    public let supportDirectory: URL

    public init(loadsState: Bool = true) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let support = home.appendingPathComponent("Library/Application Support/Artery", isDirectory: true)
        supportDirectory = support
        configURL = support.appendingPathComponent("config.json")
        let cfg = ArteryConfig.load(from: configURL)
        config = cfg
        approvedTools = Set(cfg.approvedTools)
        configText = Self.prettyConfig(cfg)
        if loadsState { Task { await bootstrap() } }
    }

    public var engine: BloodEngine { BloodEngine(paths: config.paths) }
    public var paths: EnginePaths { config.paths }

    public var selectedRun: RunSession? {
        guard let id = selectedRunID else { return nil }
        return runs.first(where: { $0.id == id })
    }

    public var workingRun: RunSession? { runs.first(where: { $0.state == .running }) }

    // MARK: Bootstrap

    public func bootstrap() async {
        ensureDirectories()
        for kind in EngineKind.allCases {
            let check = await engine.version(kind)
            engineChecks[kind] = check
        }
        let specs = await engine.toolSpecs()
        if !specs.isEmpty { toolSpecs = specs }
        await refreshModels()
        loadRunsFromDisk()
        loadChatSessions()
        loadMemory()
        if !bootstrapped {
            log("app", "Artery opened. \(toolSpecs.count) trail tools, \(models.count) Ollama models.", level: "ok")
            bootstrapped = true
        }
        if section != .board { await refreshBoard() }
    }

    public func ensureDirectories() {
        let fm = FileManager.default
        for dir in [paths.runsDirectory, paths.sessionsDirectory, paths.logsDirectory] {
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        }
        try? fm.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
    }

    // MARK: Config + logging

    public func saveConfig() {
        config.approvedTools = Array(approvedTools).sorted()
        config.save(to: configURL)
        configText = Self.prettyConfig(config)
    }

    public func applyConfigText() {
        guard let data = configText.data(using: .utf8),
              let cfg = try? JSONDecoder().decode(ArteryConfig.self, from: data) else {
            log("config", "Config text is not valid Artery JSON.", level: "error")
            return
        }
        config = cfg
        approvedTools = Set(cfg.approvedTools)
        saveConfig()
        log("config", "Config applied.", level: "ok")
        Task { await bootstrap() }
    }

    public static func prettyConfig(_ c: ArteryConfig) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(c) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    public func log(_ category: String, _ message: String, level: String = "info") {
        let entry = LogEntry(date: Date(), category: category, message: message, level: level)
        logs.insert(entry, at: 0)
        if logs.count > 400 { logs.removeLast(logs.count - 400) }
        let fmt = ISO8601DateFormatter()
        let line = "\(fmt.string(from: entry.date)) [\(category)] \(message)\n"
        let file = paths.logsDirectory + "/artery.log"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: file),
               let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: file)) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            } else {
                try? FileManager.default.createDirectory(atPath: paths.logsDirectory, withIntermediateDirectories: true)
                try? data.write(to: URL(fileURLWithPath: file), options: .atomic)
            }
        }
    }

    // MARK: Models

    public func refreshModels() async {
        do {
            let list = try await OllamaClient(endpoint: paths.ollamaEndpoint).models()
            models = list
            modelsError = nil
            if config.defaultModel.isEmpty || !list.contains(where: { $0.name == config.defaultModel }) {
                let preferred = list.first(where: { $0.name.contains("abliterate") })?.name ?? list.first?.name ?? ""
                if !preferred.isEmpty {
                    config.defaultModel = preferred
                    saveConfig()
                }
            }
        } catch {
            modelsError = error.localizedDescription
        }
    }

    public var modelPickerOptions: [String] {
        var names = models.map(\.name)
        if !config.defaultModel.isEmpty && !names.contains(config.defaultModel) {
            names.insert(config.defaultModel, at: 0)
        }
        return names
    }

    public func setDefaultModel(_ name: String) {
        config.defaultModel = name
        saveConfig()
        log("models", "Default model set to \(name).")
    }

    public func toggleFallback(_ name: String) {
        if let i = config.fallbackModels.firstIndex(of: name) {
            config.fallbackModels.remove(at: i)
        } else {
            config.fallbackModels.append(name)
        }
        saveConfig()
    }
}
