// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public extension AppModel {

    // MARK: Cascade

    func startTask() {
        let spec = taskDraft
        guard !spec.steps.isEmpty else {
            log("task", "Add at least one step.", level: "error")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: paths.cascade) else {
            log("task", "cascade binary not found at \(paths.cascade).", level: "error")
            return
        }
        ensureDirectories()
        let dir = paths.runsDirectory + "/tasks"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let stamp = Self.stamp()
        let taskPath = "\(dir)/task-\(stamp).json"
        let logPath = "\(dir)/task-\(stamp).log.jsonl"
        try? spec.jsonString().write(toFile: taskPath, atomically: true, encoding: .utf8)
        let run = CascadeRun(id: logPath, name: spec.name, state: .running, log: [], output: "",
                             startedAt: Date(), elapsed: 0, logPath: logPath)
        tasks.insert(run, at: 0)
        selectedTaskID = run.id

        let cascade = paths.cascade
        let task = RunningTask(executable: cascade, arguments: ["run", taskPath, logPath])
        runningTasks[run.id] = task
        pollTasks[run.id] = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.readTaskLog(id: run.id)
                try? await Task.sleep(nanoseconds: 120_000_000)
                if let r = self.tasks.first(where: { $0.id == run.id }), r.state != .running { break }
            }
        }
        do {
            try task.start { [weak self] result in
                Task { @MainActor in await self?.finishTask(id: run.id, result: result) }
            }
            log("task", "cascade started · \(spec.name) · \(spec.steps.count) steps")
        } catch {
            updateTask(run.id) { $0.state = .failed; $0.output = error.localizedDescription }
            log("task", "Could not start cascade: \(error.localizedDescription)", level: "error")
        }
    }

    func updateTask(_ id: String, _ change: (inout CascadeRun) -> Void) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        change(&tasks[i])
    }

    func readTaskLog(id: String) {
        guard let run = tasks.first(where: { $0.id == id }),
              let text = try? String(contentsOfFile: run.logPath, encoding: .utf8) else { return }
        let records = BloodParse.cascadeLog(text)
        updateTask(id) { t in
            if t.log.count != records.count { t.log = records }
            if t.state == .running { t.elapsed = Date().timeIntervalSince(t.startedAt) }
        }
    }

    func finishTask(id: String, result: ProcessResult) async {
        pollTasks[id]?.cancel()
        pollTasks[id] = nil
        runningTasks[id] = nil
        readTaskLog(id: id)
        let ok = result.stdout.contains("result: ok")
        updateTask(id) { t in
            t.state = result.exitCode == 0 && ok ? .done : .failed
            t.output = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            t.elapsed = Date().timeIntervalSince(t.startedAt)
        }
        log("task", "cascade finished · \(ok ? "ok" : "failed") · \(String(format: "%.1f", result.duration))s", level: ok ? "ok" : "error")
    }

    // MARK: assay

    func runEval() {
        let cases = evalCases.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cases.isEmpty else {
            evalError = "Pick a cases JSONL file first."
            return
        }
        guard FileManager.default.isExecutableFile(atPath: paths.assay) else {
            evalError = "assay binary not found at \(paths.assay)."
            return
        }
        evalRunning = true
        evalError = nil
        let journal = evalJournal.trimmingCharacters(in: .whitespacesAndNewlines)
        let corpus = evalCorpus.trimmingCharacters(in: .whitespacesAndNewlines)
        let engine = self.engine
        Task {
            let r = await engine.evaluate(cases: cases, journal: journal.isEmpty ? nil : journal, corpus: corpus.isEmpty ? nil : corpus)
            self.evalRunning = false
            self.evalOutput = r.stdout + (r.stderr.isEmpty ? "" : "\n" + r.stderr)
            if let report = BloodParse.assayReport(r.stdout) {
                self.evalReport = report
                self.evalError = nil
                self.log("eval", "assay · \(report.summary)", level: report.failed == 0 ? "ok" : "info")
            } else {
                self.evalReport = nil
                self.evalError = "assay produced no report: \(r.stderr.prefix(200))"
                self.log("eval", "assay failed · \(r.stderr.prefix(120))", level: "error")
            }
        }
    }
}
