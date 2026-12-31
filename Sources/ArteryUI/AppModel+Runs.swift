// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public struct RunMeta: Codable {
    public var prompt: String
    public var model: String
    public var startedAt: Date
    public var guarded: Bool
    public var budget: Int
}

public extension AppModel {

    // MARK: Paths

    func newRunPaths() -> (journal: String, meta: String, policy: String) {
        let stamp = Self.stamp()
        let dir = paths.runsDirectory
        return (
            "\(dir)/run-\(stamp).jsonl",
            "\(dir)/run-\(stamp).meta.json",
            "\(dir)/run-\(stamp).policy.txt"
        )
    }

    static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }

    // MARK: Run

    /// Run a trail session: `chat`, `guard`, or `budget` depending on the
    /// switches. The journal is rewritten after every step (trail 0.4.1), so
    /// the poller shows each record as it lands.
    func startRun(prompt: String, model: String, fallbacks: [String] = [],
                  guarded: Bool = false, budget: Int = 0) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let chosen = model.isEmpty ? config.defaultModel : model
        guard !chosen.isEmpty else {
            log("run", "No model selected. Pick one in Models.", level: "error")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: paths.trail) else {
            log("run", "trail binary not found at \(paths.trail). Fix the path in Settings.", level: "error")
            return
        }
        ensureDirectories()
        let target = newRunPaths()
        let modelArg = ([chosen] + fallbacks.filter { $0 != chosen }).joined(separator: ",")
        let endpoint = paths.chatEndpoint

        var args: [String]
        var guardedFlag = guarded
        if guarded {
            let policy = BloodParse.policy(specs: toolSpecs, approved: approvedTools)
            try? policy.write(toFile: target.policy, atomically: true, encoding: .utf8)
            args = ["guard", modelArg, trimmed, target.policy, endpoint, target.journal]
        } else if budget > 0 {
            args = ["budget", modelArg, trimmed, String(budget), endpoint, target.journal]
            guardedFlag = false
        } else {
            args = ["chat", modelArg, trimmed, endpoint, target.journal]
            guardedFlag = false
        }

        var session = RunSession(prompt: trimmed, model: modelArg, state: .running,
                                 guarded: guardedFlag, budget: budget, journalPath: target.journal)
        session.startedAt = Date()
        runs.insert(session, at: 0)
        selectedRunID = session.id
        writeMeta(target.meta, prompt: trimmed, model: modelArg, startedAt: session.startedAt,
                  guarded: guardedFlag, budget: budget)

        let task = RunningTask(executable: paths.trail, arguments: args)
        runningTasks[session.id] = task
        watchdogs[session.id] = TurnWatchdog(startedAt: session.startedAt,
                                             progressTimeout: TimeInterval(max(1, watchdogSeconds)))
        startRunPolling(id: session.id, journalPath: target.journal)
        do {
            try task.start { [weak self] result in
                Task { @MainActor in await self?.finishRun(id: session.id, result: result) }
            }
            log("run", "Started trail \(args[0]) · \(modelArg) · \(URL(fileURLWithPath: target.journal).lastPathComponent)")
        } catch {
            updateRun(session.id) { $0.state = .failed; $0.errorText = error.localizedDescription }
            log("run", "Could not start trail: \(error.localizedDescription)", level: "error")
        }
    }

    func writeMeta(_ path: String, prompt: String, model: String, startedAt: Date, guarded: Bool, budget: Int) {
        let meta = RunMeta(prompt: prompt, model: model, startedAt: startedAt, guarded: guarded, budget: budget)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(meta) { try? data.write(to: URL(fileURLWithPath: path), options: .atomic) }
    }

    func readMeta(_ path: String) -> RunMeta? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(RunMeta.self, from: data)
    }

    func updateRun(_ id: String, _ change: (inout RunSession) -> Void) {
        guard let i = runs.firstIndex(where: { $0.id == id }) else { return }
        change(&runs[i])
    }

    func startRunPolling(id: String, journalPath: String) {
        pollTasks[id]?.cancel()
        pollTasks[id] = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.readRunJournal(id: id, path: journalPath)
                if let run = self.runs.first(where: { $0.id == id }), run.state != .running { break }
                self.tickWatchdog(id: id)
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }
    }

    func readRunJournal(id: String, path: String) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        let records = BloodParse.journal(text)
        let previous = runs.first(where: { $0.id == id })?.records.count ?? 0
        updateRun(id) { run in
            if run.records.count != records.count { run.records = records }
            if run.state == .running { run.elapsed = Date().timeIntervalSince(run.startedAt) }
        }
        if records.count > previous { watchdogs[id]?.recordProgress() }
    }

    /// H2: one watchdog tick for a running run. After the progress timeout
    /// with no new record, escalate once (log), stop the process, and mark the
    /// run failed with a timeout message instead of letting it hang silently.
    func tickWatchdog(id: String) {
        guard var dog = watchdogs[id] else { return }
        let tick = dog.tick()
        watchdogs[id] = dog
        guard tick.escalate else { return }
        let seconds = Int(tick.silentFor.rounded())
        log("watchdog", "No progress from run \(URL(fileURLWithPath: id).lastPathComponent) for \(seconds)s — stopping it.", level: "error")
        runningTasks[id]?.terminate()
        pollTasks[id]?.cancel()
        pollTasks[id] = nil
        runningTasks[id] = nil
        watchdogs[id] = nil
        updateRun(id) { run in
            run.state = .failed
            run.errorText = "watchdog: no progress for \(seconds)s"
            run.elapsed = Date().timeIntervalSince(run.startedAt)
        }
        refreshTray()
    }


    func finishRun(id: String, result: ProcessResult) async {
        pollTasks[id]?.cancel()
        pollTasks[id] = nil
        runningTasks[id] = nil
        watchdogs[id] = nil
        readRunJournal(id: id, path: runs.first(where: { $0.id == id })?.journalPath ?? "")
        var output = ""
        for line in result.stdout.split(whereSeparator: \.isNewline) {
            let s = String(line)
            if s.hasPrefix("journal:") { continue }
            if s.hasPrefix("stopped: last record") { continue }
            output += (output.isEmpty ? "" : "\n") + s
        }
        let state: RunState = result.exitCode == 0 ? .done : .failed
        let classification = ExitCodeMap.classify(result.exitCode)
        // Verify before publishing the terminal state, so a caller that waits
        // for `state != .running` always sees the verdict in the same update.
        var verdict: VerifyVerdict?
        if state == .done, let path = runs.first(where: { $0.id == id })?.journalPath {
            verdict = await engine.verify(journalPath: path)
        }
        updateRun(id) { run in
            run.state = state
            run.exitCode = result.exitCode
            run.output = output
            run.errorText = result.exitCode == 0 ? "" : (result.stderr.isEmpty ? "trail exited \(result.exitCode)" : result.stderr)
            run.elapsed = Date().timeIntervalSince(run.startedAt)
            if let verdict { run.verdict = verdict }
        }
        if state == .done {
            log("run", "Finished · \(verdict?.summary ?? "no verdict") · \(String(format: "%.1f", result.duration))s", level: verdict?.ok == true ? "ok" : "error")
        } else {
            log("run", "Failed (\(classification.label)): \(result.stderr.prefix(200))", level: "error")
        }
        refreshTray()
    }

    /// H6: rebuild the newest-failed-run card for the tray. A failed run is
    /// shown whether or not any other run succeeded.
    func refreshTray() {
        let candidates = runs.map { run in
            TraysCandidate(id: run.id, title: run.title, startedAt: run.startedAt,
                           failed: run.state == .failed, exitCode: run.exitCode,
                           journalPath: run.journalPath)
        }
        trayCard = RunTray.newestFailed(candidates)
    }

    func stopRun(id: String) {
        runningTasks[id]?.terminate()
        log("run", "Stop requested.", level: "info")
    }

    /// Continue a finished journal from its last verified step: `trail resume`.
    /// trail verifies the chain first and refuses a broken one.
    func resumeRun(id: String, prompt: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let run = runs.first(where: { $0.id == id }) else { return }
        guard FileManager.default.isExecutableFile(atPath: paths.trail) else {
            log("resume", "trail binary not found.", level: "error")
            return
        }
        updateRun(id) { r in
            r.state = .running
            r.errorText = ""
            r.startedAt = Date()
            r.elapsed = 0
        }
        let args = ["resume", run.journalPath, trimmed, paths.chatEndpoint, config.defaultModel]
        let task = RunningTask(executable: paths.trail, arguments: args)
        runningTasks[id] = task
        startRunPolling(id: id, journalPath: run.journalPath)
        do {
            try task.start { [weak self] result in
                Task { @MainActor in await self?.finishRun(id: id, result: result) }
            }
            log("resume", "trail resume · \(URL(fileURLWithPath: run.journalPath).lastPathComponent)")
        } catch {
            updateRun(id) { $0.state = .failed; $0.errorText = error.localizedDescription }
            log("resume", "Could not start trail resume: \(error.localizedDescription)", level: "error")
        }
    }

    func verifyRun(id: String) async {
        guard let run = runs.first(where: { $0.id == id }) else { return }
        guard FileManager.default.fileExists(atPath: run.journalPath) else {
            log("verify", "Journal file is not on disk.", level: "error")
            return
        }
        let verdict = await engine.verify(journalPath: run.journalPath)
        updateRun(id) { $0.verdict = verdict }
        if let v = verdict {
            log("verify", "\(URL(fileURLWithPath: run.journalPath).lastPathComponent): \(v.summary) · \(v.ok ? "OK" : "FAIL")", level: v.ok ? "ok" : "error")
        } else {
            log("verify", "trail verify returned no verdict.", level: "error")
        }
    }

    func exportConsole(id: String) {
        guard let run = runs.first(where: { $0.id == id }) else { return }
        let out = URL(fileURLWithPath: run.journalPath).deletingPathExtension().appendingPathExtension("console.html").path
        let journal = run.journalPath
        let engine = self.engine
        Task {
            let r = await engine.consoleHTML(journalPath: journal, outPath: out)
            if r.exitCode == 0 {
                updateRun(id) { $0.consolePath = out }
                log("console", r.stdout.trimmingCharacters(in: .whitespacesAndNewlines), level: "ok")
            } else {
                log("console", "trail console failed: \(r.stderr.prefix(160))", level: "error")
            }
        }
    }

    func loadRunsFromDisk() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: paths.runsDirectory) else { return }
        let journals = files.filter { $0.hasSuffix(".jsonl") }
        let running = Set(runs.filter { $0.state == .running }.map(\.id))
        var loaded: [RunSession] = []
        for name in journals {
            let path = paths.runsDirectory + "/" + name
            if running.contains(path) { continue }
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
            let records = BloodParse.journal(text)
            let stem = String(name.dropLast(".jsonl".count))
            let meta = readMeta(paths.runsDirectory + "/" + stem + ".meta.json")
            var s = RunSession(
                prompt: meta?.prompt ?? "",
                model: meta?.model ?? (records.first?.model ?? ""),
                startedAt: meta?.startedAt ?? fileDate(path),
                state: .done,
                records: records,
                output: records.last(where: { $0.kind == "final" })?.result ?? "",
                guarded: meta?.guarded ?? records.contains(where: { $0.kind == "approval" }),
                budget: meta?.budget ?? 0,
                journalPath: path
            )
            s.verdict = nil
            loaded.append(s)
        }
        loaded.sort { $0.startedAt > $1.startedAt }
        let live = runs.filter { $0.state == .running }
        let existingLive = live.filter { s in !loaded.contains { $0.journalPath == s.journalPath } }
        runs = existingLive + loaded + live
        // de-duplicate by id
        var seen = Set<String>()
        runs = runs.filter { seen.insert($0.id).inserted }
    }

    func fileDate(_ path: String) -> Date {
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        return (attrs?[.modificationDate] as? Date) ?? Date()
    }

    /// File → Open Journal. Adds an external journal to the run list.
    func openJournal(path: String) -> Bool {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        let records = BloodParse.journal(text)
        guard !records.isEmpty else { return false }
        let s = RunSession(prompt: "", model: records.first?.model ?? "", startedAt: fileDate(path),
                           state: .done, records: records,
                           output: records.last(where: { $0.kind == "final" })?.result ?? "",
                           journalPath: path)
        if let i = runs.firstIndex(where: { $0.journalPath == path }) {
            runs[i] = s
        } else {
            runs.insert(s, at: 0)
        }
        selectedRunID = s.id
        section = .runs
        log("run", "Opened journal \(URL(fileURLWithPath: path).lastPathComponent) · \(records.count) records.")
        return true
    }
}
