// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

/// Parsers for the line formats the Blood CLIs print. Pure functions, so the
/// test target can pin them against real output.
public enum BloodParse {

    // MARK: Journal JSONL

    public static func journal(_ text: String) -> [JournalRecord] {
        var out: [JournalRecord] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if let rec = journalRecord(line) { out.append(rec) }
        }
        return out
    }

    public static func journalRecord(_ line: String) -> JournalRecord? {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let step = intValue(obj["step"]) ?? 0
        let kind = stringValue(obj["kind"])
        return JournalRecord(
            step: step,
            kind: kind,
            model: stringValue(obj["model"]),
            tool: stringValue(obj["tool"]),
            args: stringValue(obj["args"]),
            result: stringValue(obj["result"]),
            prev: stringValue(obj["prev"]),
            hash: stringValue(obj["hash"]),
            tokens: obj["tokens"].flatMap { intValue($0) },
            schemaHash: stringValue(obj["schema_hash"]),
            childHash: stringValue(obj["child_hash"])
        )
    }

    /// A local consistency check for display only. The authoritative verdict is
    /// `trail verify`, which recomputes the BLAKE3 chain.
    public static func chainLooksLinked(_ records: [JournalRecord]) -> Bool {
        guard !records.isEmpty else { return true }
        var prev = "genesis"
        for r in records {
            if r.prev != prev { return false }
            prev = r.hash
        }
        return true
    }

    // MARK: trail verify

    public static func verify(_ stdout: String) -> VerifyVerdict? {
        var records = 0, chain = 0, replay = 0
        var sawAny = false
        var ok = false
        for raw in stdout.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("records:") {
                records = Int(line.dropFirst("records:".count).trimmingCharacters(in: .whitespaces)) ?? 0
                sawAny = true
            } else if line.hasPrefix("chain problems:") {
                chain = Int(line.dropFirst("chain problems:".count).trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line.hasPrefix("replay problems:") {
                replay = Int(line.dropFirst("replay problems:".count).trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line == "OK" {
                ok = true
            } else if line == "FAIL" {
                ok = false
            }
        }
        guard sawAny else { return nil }
        return VerifyVerdict(records: records, chainProblems: chain, replayProblems: replay, ok: ok)
    }

    // MARK: trail schema

    public static func toolSpecs(_ stdout: String) -> [ToolSpec] {
        var out: [ToolSpec] = []
        for raw in stdout.split(whereSeparator: \.isNewline) {
            let parts = raw.split(separator: " ").map(String.init)
            guard parts.count >= 2 else { continue }
            out.append(ToolSpec(name: parts[0], schemaHash: parts[1]))
        }
        return out
    }

    /// Lines of the policy file for an allow-list: only the tools the operator
    /// approved are written, each pinned to the schema hash it was approved for.
    public static func policy(specs: [ToolSpec], approved: Set<String>) -> String {
        specs.filter { approved.contains($0.name) }
            .map { "\($0.name) \($0.schemaHash)" }
            .joined(separator: "\n") + (specs.contains { approved.contains($0.name) } ? "\n" : "")
    }

    // MARK: cascade

    public static func cascadeLog(_ text: String) -> [CascadeStepRecord] {
        var out: [CascadeStepRecord] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty,
                  let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            out.append(CascadeStepRecord(
                task: stringValue(obj["task"]),
                step: stringValue(obj["step"]),
                attempt: intValue(obj["attempt"]) ?? 0,
                maxAttempts: intValue(obj["max_attempts"]) ?? 0,
                status: stringValue(obj["status"]),
                exitCode: intValue(obj["exit_code"]) ?? 0,
                elapsedMs: intValue(obj["elapsed_ms"]) ?? 0,
                stdout: stringValue(obj["stdout"]),
                stderr: stringValue(obj["stderr"])
            ))
        }
        return out
    }

    // MARK: assay

    /// assay prints human lines then one report JSON line. Reads that JSON.
    public static func assayReport(_ stdout: String) -> AssayReport? {
        for raw in stdout.split(whereSeparator: \.isNewline).reversed() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("{"), let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            guard obj["total"] != nil else { continue }
            let rows = (obj["results"] as? [[String: Any]] ?? []).map { r in
                AssayCaseResult(
                    id: stringValue(r["id"]),
                    mode: stringValue(r["mode"]),
                    passed: boolValue(r["passed"]),
                    expected: stringValue(r["expected"]),
                    actual: stringValue(r["actual"])
                )
            }
            return AssayReport(
                total: intValue(obj["total"]) ?? 0,
                passed: intValue(obj["passed"]) ?? 0,
                failed: intValue(obj["failed"]) ?? 0,
                passRatePercent: intValue(obj["pass_rate_percent"]) ?? 0,
                results: rows
            )
        }
        return nil
    }

    // MARK: Ollama /api/tags

    public static func ollamaModels(_ data: Data) -> [OllamaModel] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["models"] as? [[String: Any]] else { return [] }
        return list.compactMap { m in
            let name = stringValue(m["name"])
            guard !name.isEmpty else { return nil }
            var params: String?
            if let details = m["details"] as? [String: Any] { params = stringValue(details["parameter_size"]) }
            return OllamaModel(name: name, sizeBytes: int64Value(m["size"]), parameterSize: params)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: blood-jobs

    public static func boardRuns(_ data: Data) -> [BloodJobRun] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["runs"] as? [[String: Any]] else { return [] }
        return list.map(runFrom)
    }

    public static func boardRun(_ data: Data) -> BloodJobRun? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let r = obj["run"] as? [String: Any] else { return nil }
        return runFrom(r)
    }

    private static func runFrom(_ r: [String: Any]) -> BloodJobRun {
        BloodJobRun(
            id: stringValue(r["id"]),
            rabbit: stringValue(r["rabbit"]),
            source: stringValue(r["source"]),
            model: stringValue(r["model"]),
            records: intValue(r["records"]) ?? 0,
            tokens: intValue(r["tokens"]) ?? 0,
            chainOk: boolValue(r["chain_ok"]),
            createdAt: stringValue(r["created_at"]),
            htmlUrl: r["html_url"] as? String,
            journal: r["journal"] as? String
        )
    }

    public static func schedules(_ data: Data) -> [ScheduleItem] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["schedules"] as? [[String: Any]] else { return [] }
        return list.map { s in
            ScheduleItem(
                id: stringValue(s["id"]),
                name: stringValue(s["name"]),
                rabbit: stringValue(s["rabbit"]),
                type: stringValue(s["type"]),
                everyMinutes: s["every_minutes"].flatMap { intValue($0) },
                dueAt: stringValue(s["due_at"]),
                enabled: enabledValue(s["enabled"])
            )
        }
    }

    // MARK: value helpers

    private static func stringValue(_ v: Any?) -> String {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    private static func intValue(_ v: Any?) -> Int? {
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    private static func int64Value(_ v: Any?) -> Int64? {
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String { return Int64(s) }
        return nil
    }

    private static func enabledValue(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.intValue != 0 }
        if let s = v as? String { return s == "true" || s == "1" }
        return true
    }

    private static func boolValue(_ v: Any?) -> Bool {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "true" || s == "1" }
        return false
    }
}
