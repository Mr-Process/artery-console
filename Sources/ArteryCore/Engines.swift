// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

public enum EngineKind: String, CaseIterable, Identifiable, Sendable {
    case trail, cascade, assay, ligand, blast, blood
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .trail: return "trail"
        case .cascade: return "cascade"
        case .assay: return "assay"
        case .ligand: return "ligand"
        case .blast: return "blast"
        case .blood: return "blood"
        }
    }

    public var purpose: String {
        switch self {
        case .trail: return "Agent loop · hash-chained journal · guard · budget · session"
        case .cascade: return "Task runner · retries · timeouts · JSONL step log"
        case .assay: return "Eval harness · exact / contains / prefix · journal grading"
        case .ligand: return "Corpus search · cited answers · citation check"
        case .blast: return "Tokenizer · dataset tools · vector index · eval scorer"
        case .blood: return "The Blood compiler and package manager"
        }
    }

    public var symbol: String {
        switch self {
        case .trail: return "point.topleft.down.to.point.bottomright.curvepath"
        case .cascade: return "chart.bar.doc.horizontal"
        case .assay: return "checkmark.seal"
        case .ligand: return "text.magnifyingglass"
        case .blast: return "bolt"
        case .blood: return "drop"
        }
    }
}

/// Where the Blood binaries and the local endpoints live. Auto-detected, then
/// overridden by the saved config or `ARTERY_<KIND>` environment variables.
public struct EnginePaths: Codable, Hashable, Sendable {
    public var blood: String
    public var trail: String
    public var cascade: String
    public var assay: String
    public var ligand: String
    public var blast: String
    public var ollamaEndpoint: String
    public var bloodJobsBase: String
    public var runsDirectory: String
    public var sessionsDirectory: String
    public var logsDirectory: String

    public init(blood: String, trail: String, cascade: String, assay: String,
                ligand: String, blast: String, ollamaEndpoint: String,
                bloodJobsBase: String, runsDirectory: String,
                sessionsDirectory: String, logsDirectory: String) {
        self.blood = blood
        self.trail = trail
        self.cascade = cascade
        self.assay = assay
        self.ligand = ligand
        self.blast = blast
        self.ollamaEndpoint = ollamaEndpoint
        self.bloodJobsBase = bloodJobsBase
        self.runsDirectory = runsDirectory
        self.sessionsDirectory = sessionsDirectory
        self.logsDirectory = logsDirectory
    }

    public static func detect() -> EnginePaths {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let support = "\(home)/Library/Application Support/Artery"
        let env = ProcessInfo.processInfo.environment
        func pick(_ override: String, _ fallback: String) -> String {
            if let v = env[override], !v.isEmpty { return v }
            return fallback
        }
        return EnginePaths(
            blood: pick("ARTERY_BLOOD", "\(home)/.blood/bin/blood"),
            trail: pick("ARTERY_TRAIL", "\(home)/Dev/active/blood-agent-journal/blood_agent_journal_cli"),
            cascade: pick("ARTERY_CASCADE", "\(home)/Dev/active/blood-task-runner/blood_task_runner_cli"),
            assay: pick("ARTERY_ASSAY", "\(home)/Dev/active/blood-eval-harness/blood_eval_harness_cli"),
            ligand: pick("ARTERY_LIGAND", "\(home)/Dev/active/blood-corpus-cite/blood_corpus_cite_cli"),
            blast: pick("ARTERY_BLAST", "\(home)/Dev/active/blood-blast/blast"),
            ollamaEndpoint: pick("ARTERY_OLLAMA", "http://127.0.0.1:11434"),
            bloodJobsBase: pick("ARTERY_BLOOD_JOBS", "https://blood-jobs.jonathonpowell.workers.dev"),
            runsDirectory: pick("ARTERY_RUNS_DIR", "\(support)/runs"),
            sessionsDirectory: pick("ARTERY_SESSIONS_DIR", "\(support)/sessions"),
            logsDirectory: pick("ARTERY_LOGS_DIR", "\(support)/logs")
        )
    }

    public func path(for kind: EngineKind) -> String {
        switch kind {
        case .trail: return trail
        case .cascade: return cascade
        case .assay: return assay
        case .ligand: return ligand
        case .blast: return blast
        case .blood: return blood
        }
    }

    public func isAvailable(_ kind: EngineKind) -> Bool {
        FileManager.default.isExecutableFile(atPath: path(for: kind))
    }

    public var chatEndpoint: String {
        ollamaEndpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/v1/chat/completions"
    }
}

public struct EngineCheck: Hashable, Sendable {
    public let ok: Bool
    public let detail: String

    public init(ok: Bool, detail: String) {
        self.ok = ok
        self.detail = detail
    }
}

/// The typed surface over the Blood binaries. Every call shells out; the app
/// never reimplements the agent loop, chain check, or scoring.
public struct BloodEngine: Sendable {
    public var paths: EnginePaths

    public init(paths: EnginePaths) {
        self.paths = paths
    }

    public func toolSpecs() async -> [ToolSpec] {
        let r = await ProcessRunner.run(executable: paths.trail, arguments: ["schema"], timeout: 20)
        return BloodParse.toolSpecs(r.stdout)
    }

    public func verify(journalPath: String) async -> VerifyVerdict? {
        let r = await ProcessRunner.run(executable: paths.trail, arguments: ["verify", journalPath], timeout: 60)
        return BloodParse.verify(r.stdout)
    }

    public func consoleHTML(journalPath: String, outPath: String) async -> ProcessResult {
        await ProcessRunner.run(executable: paths.trail, arguments: ["console", journalPath, outPath], timeout: 60)
    }

    public func policyText() async -> String {
        let r = await ProcessRunner.run(executable: paths.trail, arguments: ["policy"], timeout: 20)
        return r.stdout
    }

    public func evaluate(cases: String, journal: String?, corpus: String?) async -> ProcessResult {
        var args = [cases]
        if let journal, !journal.isEmpty { args.append(journal) }
        if let corpus, !corpus.isEmpty { args.append(corpus) }
        return await ProcessRunner.run(executable: paths.assay, arguments: args, timeout: 120)
    }

    public func version(_ kind: EngineKind) async -> EngineCheck {
        let path = paths.path(for: kind)
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return EngineCheck(ok: false, detail: "not found at \(path)")
        }
        let args: [String] = kind == .blood ? ["--version"] : []
        let r = await ProcessRunner.run(executable: path, arguments: args, timeout: 15)
        if kind == .blood {
            let line = r.stdout.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            return EngineCheck(ok: r.ok, detail: line.isEmpty ? "present" : line)
        }
        // The Blood CLIs have no --version: a bare run prints their usage line.
        let usage = r.stdout.split(whereSeparator: \.isNewline).first.map(String.init) ?? "present"
        return EngineCheck(ok: FileManager.default.isExecutableFile(atPath: path), detail: String(usage.prefix(90)))
    }
}
