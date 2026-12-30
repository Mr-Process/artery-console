// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

// MARK: - Journal

/// One record of a trail journal. The JSONL line is the source of truth; the
/// fields here are what the app needs to draw a step.
public struct JournalRecord: Identifiable, Hashable, Sendable {
    public let id: String
    public let step: Int
    public let kind: String
    public let model: String
    public let tool: String
    public let args: String
    public let result: String
    public let prev: String
    public let hash: String
    public let tokens: Int?
    public let schemaHash: String
    public let childHash: String

    public init(step: Int, kind: String, model: String = "", tool: String = "",
                args: String = "", result: String = "", prev: String = "",
                hash: String = "", tokens: Int? = nil, schemaHash: String = "",
                childHash: String = "") {
        self.id = "\(step)-\(kind)-\(hash.prefix(10))"
        self.step = step
        self.kind = kind
        self.model = model
        self.tool = tool
        self.args = args
        self.result = result
        self.prev = prev
        self.hash = hash
        self.tokens = tokens
        self.schemaHash = schemaHash
        self.childHash = childHash
    }

    public var shortHash: String { String(hash.prefix(10)) }
    public var shortPrev: String { prev == "genesis" ? "genesis" : String(prev.prefix(10)) }
    public var kindLabel: String {
        switch kind {
        case "tool": return "Tool"
        case "approval": return "Approval"
        case "final": return "Final"
        case "error": return "Error"
        case "budget_exceeded": return "Budget"
        case "subagent": return "Subagent"
        case "model": return "Model"
        default: return kind.isEmpty ? "Step" : kind.capitalized
        }
    }
    public var approved: Bool { kind == "approval" && result == "allowed" }
    public var denied: Bool { kind == "approval" && result.hasPrefix("denied") }
    public var drifted: Bool { kind == "approval" && result.hasPrefix("drift") }
}

/// Verdict from `trail verify FILE`: the real chain check, not a Swift reimplementation.
public struct VerifyVerdict: Hashable, Sendable {
    public let records: Int
    public let chainProblems: Int
    public let replayProblems: Int
    public let ok: Bool

    public init(records: Int, chainProblems: Int, replayProblems: Int, ok: Bool) {
        self.records = records
        self.chainProblems = chainProblems
        self.replayProblems = replayProblems
        self.ok = ok
    }

    public var summary: String {
        "\(records) records · \(chainProblems) chain problems · \(replayProblems) replay problems"
    }
}

/// One trail tool and the hash of its definition.
public struct ToolSpec: Identifiable, Hashable, Sendable {
    public let name: String
    public let schemaHash: String
    public var id: String { name }

    public init(name: String, schemaHash: String) {
        self.name = name
        self.schemaHash = schemaHash
    }

    public var shortHash: String { String(schemaHash.prefix(16)) + "…" }

    /// The one-line description shown beside the tool in the catalogue.
    public var blurb: String {
        switch name {
        case "echo": return "Return the text it was given."
        case "count": return "Count the bytes in a string."
        case "upper": return "Uppercase a string."
        case "read_file": return "Read a file from disk."
        case "write_file": return "Write text to a file."
        case "list": return "List a directory."
        case "search": return "Search a directory for a term."
        case "fetch": return "Fetch a URL over HTTP."
        default: return "Trail tool."
        }
    }

    public var symbol: String {
        switch name {
        case "echo": return "quote.bubble"
        case "count": return "number"
        case "upper": return "textformat.abc"
        case "read_file": return "doc.text"
        case "write_file": return "square.and.pencil"
        case "list": return "list.bullet"
        case "search": return "magnifyingglass"
        case "fetch": return "globe"
        default: return "wrench.and.screwdriver"
        }
    }
}

// MARK: - Cascade

public struct TaskStep: Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var command: String
    public var args: [String]
    public var retries: Int
    public var timeoutMs: Int

    public init(name: String = "", command: String = "/bin/sh", args: [String] = [],
                retries: Int = 0, timeoutMs: Int = 0) {
        self.name = name
        self.command = command
        self.args = args
        self.retries = retries
        self.timeoutMs = timeoutMs
    }
}

public struct TaskSpec: Hashable, Sendable {
    public var name: String
    public var steps: [TaskStep]

    public init(name: String, steps: [TaskStep]) {
        self.name = name
        self.steps = steps
    }

    /// The task JSON cascade reads: `{name, steps:[{name, command, args, retries, timeout_ms}]}`.
    public func jsonString() -> String {
        let dict: [String: Any] = [
            "name": name,
            "steps": steps.map { step -> [String: Any] in
                [
                    "name": step.name,
                    "command": step.command,
                    "args": step.args,
                    "retries": step.retries,
                    "timeout_ms": step.timeoutMs,
                ]
            },
        ]
        let data = (try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    public static func parse(json: String) -> TaskSpec? {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let name = obj["name"] as? String ?? "task"
        let rawSteps = obj["steps"] as? [[String: Any]] ?? []
        let steps = rawSteps.map { s -> TaskStep in
            TaskStep(
                name: s["name"] as? String ?? "",
                command: s["command"] as? String ?? "",
                args: (s["args"] as? [Any])?.map { "\($0)" } ?? [],
                retries: s["retries"] as? Int ?? 0,
                timeoutMs: s["timeout_ms"] as? Int ?? 0
            )
        }
        return TaskSpec(name: name, steps: steps)
    }
}

public struct CascadeStepRecord: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let task: String
    public let step: String
    public let attempt: Int
    public let maxAttempts: Int
    public let status: String
    public let exitCode: Int
    public let elapsedMs: Int
    public let stdout: String
    public let stderr: String

    public init(task: String, step: String, attempt: Int, maxAttempts: Int, status: String,
                exitCode: Int, elapsedMs: Int, stdout: String, stderr: String) {
        self.task = task
        self.step = step
        self.attempt = attempt
        self.maxAttempts = maxAttempts
        self.status = status
        self.exitCode = exitCode
        self.elapsedMs = elapsedMs
        self.stdout = stdout
        self.stderr = stderr
    }

    public var ok: Bool { status == "ok" }
    public var skipped: Bool { status == "skipped" }
    public var timedOut: Bool { status == "timeout" }
}

// MARK: - Assay

public struct AssayCaseResult: Identifiable, Hashable, Sendable {
    public let id: String
    public let mode: String
    public let passed: Bool
    public let expected: String
    public let actual: String
}

public struct AssayReport: Hashable, Sendable {
    public let total: Int
    public let passed: Int
    public let failed: Int
    public let passRatePercent: Int
    public let results: [AssayCaseResult]

    public var summary: String { "\(passed)/\(total) passed · \(passRatePercent)%" }
}

// MARK: - Ollama

public struct OllamaModel: Identifiable, Hashable, Sendable {
    public let name: String
    public let sizeBytes: Int64?
    public let parameterSize: String?
    public var id: String { name }

    public init(name: String, sizeBytes: Int64? = nil, parameterSize: String? = nil) {
        self.name = name
        self.sizeBytes = sizeBytes
        self.parameterSize = parameterSize
    }

    public var sizeLabel: String {
        guard let sizeBytes, sizeBytes > 0 else { return "" }
        let gb = Double(sizeBytes) / 1_073_741_824
        return gb >= 1 ? String(format: "%.1f GB", gb) : String(format: "%.0f MB", Double(sizeBytes) / 1_048_576)
    }
}

// MARK: - blood-jobs

public struct BloodJobRun: Identifiable, Hashable, Sendable {
    public let id: String
    public let rabbit: String
    public let source: String
    public let model: String
    public let records: Int
    public let tokens: Int
    public let chainOk: Bool
    public let createdAt: String
    public let htmlUrl: String?
    public let journal: String?

    public var createdLabel: String {
        // "2026-12-30T12:34:56.000Z" → "2026-12-30 12:34"
        guard createdAt.count >= 16 else { return createdAt }
        let date = String(createdAt.prefix(10))
        let time = String(createdAt.dropFirst(11).prefix(5))
        return "\(date) \(time)"
    }
}

public struct ScheduleItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let rabbit: String
    public let type: String
    public let everyMinutes: Int?
    public let dueAt: String
    public let enabled: Bool

    public var cadence: String {
        if let every = everyMinutes { return "every \(every) min" }
        return dueAt.isEmpty ? "once" : dueAt
    }
}
