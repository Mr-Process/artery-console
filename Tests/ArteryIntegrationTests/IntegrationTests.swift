// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import XCTest
import ArteryCore
@testable import ArteryUI

/// End-to-end checks that drive the same AppModel methods the UI calls and
/// run the real Blood binaries against local Ollama. No stubs.
@MainActor
final class IntegrationTests: XCTestCase {

    private static let defaultModel = "qwen35-9b-abliterate:32k"

    private func makeModel() -> AppModel {
        let model = AppModel(loadsState: false)
        var paths = EnginePaths.detect()
        let tmp = NSTemporaryDirectory() + "artery-it-\(UUID().uuidString)"
        paths.runsDirectory = tmp + "/runs"
        paths.sessionsDirectory = tmp + "/sessions"
        paths.logsDirectory = tmp + "/logs"
        model.config.paths = paths
        model.config.defaultModel = Self.defaultModel
        model.ensureDirectories()
        return model
    }

    private func waitUntil(_ timeout: TimeInterval = 240, _ cond: @escaping () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cond() { return true }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return cond()
    }

    private func requireOllama() async throws {
        let models = try await OllamaClient(endpoint: EnginePaths.detect().ollamaEndpoint).models()
        try XCTSkipUnless(models.contains { $0.name == Self.defaultModel }, "\(Self.defaultModel) not in Ollama")
    }

    // 1 — chat session through trail session memory
    func test01ChatSessionMemory() async throws {
        try await requireOllama()
        let m = makeModel()
        m.newChatSession()
        m.chatInput = "My name is Jon and I am testing session memory."
        m.sendChat()
        let done = await waitUntil { !m.chatRunning && m.chatMessages.count >= 2 }
        XCTAssertTrue(done, "chat turn did not finish: \(m.logs.prefix(3).map(\.message))")
        XCTAssertEqual(m.chatMessages.first?.role, "user")
        XCTAssertEqual(m.chatMessages.last?.role, "assistant")
        XCTAssertFalse(m.chatMessages.last?.text.isEmpty ?? true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: m.chatSessionPath))
        let entries = AppModel.readSessionEntries(m.chatSessionPath)
        XCTAssertEqual(entries.count, 2, "trail session should hold user + assistant")
    }

    // 2 — trail chat run, live journal, verify, console export, resume
    func test02RunLiveJournalVerifyResume() async throws {
        try await requireOllama()
        let m = makeModel()
        m.startRun(prompt: "Use the count tool on the text hello, then answer with the number.",
                   model: Self.defaultModel)
        XCTAssertEqual(m.runs.first?.state, .running, "run should be live immediately")

        // Live journal: at least one record should appear while the run is still running.
        var sawLive = false
        let liveDeadline = Date().addingTimeInterval(60)
        while Date() < liveDeadline {
            if let run = m.runs.first, run.records.count > 0, run.state == .running { sawLive = true; break }
            if m.runs.first?.state != .running { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        let finished = await waitUntil(240) { m.runs.first?.state != .running }
        XCTAssertTrue(finished, "run did not finish")
        let run = try XCTUnwrap(m.runs.first)
        XCTAssertEqual(run.state, .done, "trail exit/error: \(run.errorText)")
        XCTAssertGreaterThanOrEqual(run.records.count, 2)
        XCTAssertEqual(run.verdict?.ok, true, "verdict: \(String(describing: run.verdict))")
        XCTAssertFalse(run.finalAnswer.isEmpty)
        XCTAssertTrue(run.records.contains(where: { $0.kind == "tool" && $0.tool == "count" }), "count tool should have run")
        print("LIVE_JOURNAL_OBSERVED=\(sawLive) records=\(run.records.count) verdict=\(run.verdict?.summary ?? "nil")")

        // Verify through the app action.
        await m.verifyRun(id: run.id)
        XCTAssertEqual(m.runs.first?.verdict?.ok, true)

        // Console HTML export.
        m.exportConsole(id: run.id)
        let exported = await waitUntil(30) { m.runs.first?.consolePath != nil }
        XCTAssertTrue(exported, "trail console did not produce HTML")
        if let html = m.runs.first?.consolePath {
            let size = (try? FileManager.default.attributesOfItem(atPath: html)[.size] as? Int) ?? 0
            XCTAssertGreaterThan(size ?? 0, 1000)
        }

        // Resume from the verified journal.
        let before = m.runs.first?.records.count ?? 0
        m.resumeRun(id: run.id, prompt: "Now answer with the number doubled.")
        let resumed = await waitUntil(240) { m.runs.first?.state != .running }
        XCTAssertTrue(resumed, "resume did not finish")
        let after = m.runs.first?.records.count ?? 0
        XCTAssertGreaterThan(after, before, "resume should append records")
        XCTAssertEqual(m.runs.first?.verdict?.ok, true, "resumed journal must verify")
    }

    // 3 — guarded run: approved tool allowed, schema hash recorded
    func test03GuardedApprovalAllowed() async throws {
        try await requireOllama()
        let m = makeModel()
        m.toolSpecs = await m.engine.toolSpecs()
        XCTAssertFalse(m.toolSpecs.isEmpty)
        let countHash = try XCTUnwrap(m.toolSpecs.first(where: { $0.name == "count" })?.schemaHash)
        m.approvedTools = ["count"]
        m.startRun(prompt: "Use the count tool on the text hello, then answer with the number.",
                   model: Self.defaultModel, guarded: true)
        _ = await waitUntil(240) { m.runs.first?.state != .running }
        let run = try XCTUnwrap(m.runs.first)
        XCTAssertEqual(run.state, .done, "guarded run error: \(run.errorText)")
        let approval = try XCTUnwrap(run.records.first(where: { $0.kind == "approval" }))
        XCTAssertEqual(approval.result, "allowed")
        XCTAssertEqual(approval.schemaHash, countHash, "approval must carry the count schema hash")
        XCTAssertEqual(approval.tool, "count")
        XCTAssertTrue(run.records.contains(where: { $0.kind == "tool" && $0.tool == "count" }))
        XCTAssertTrue(run.guarded)
    }

    // 4 — guarded run: unlisted tool refused with an approval record
    func test04GuardedRefusalOfUnlistedTool() async throws {
        try await requireOllama()
        let m = makeModel()
        m.toolSpecs = await m.engine.toolSpecs()
        m.approvedTools = []
        m.startRun(prompt: "Use the count tool on the text hello, then answer with the number.",
                   model: Self.defaultModel, guarded: true)
        _ = await waitUntil(240) { m.runs.first?.state != .running }
        let run = try XCTUnwrap(m.runs.first)
        let approval = try XCTUnwrap(run.records.first(where: { $0.kind == "approval" }))
        XCTAssertTrue(approval.result.hasPrefix("denied"), "expected denied, got: \(approval.result)")
        XCTAssertEqual(approval.tool, "count")
        XCTAssertFalse(approval.schemaHash.isEmpty, "denied approval still records the schema hash")
        XCTAssertFalse(run.records.contains(where: { $0.kind == "tool" && $0.tool == "count" }),
                       "a denied tool must not run")
        XCTAssertEqual(run.verdict?.ok, true)
    }

    // 5 — token budget stops with a budget_exceeded record
    func test05TokenBudgetExceeded() async throws {
        try await requireOllama()
        let m = makeModel()
        m.startRun(prompt: "Use the count tool on the text hello, then answer with the number.",
                   model: Self.defaultModel, budget: 1)
        _ = await waitUntil(120) { m.runs.first?.state != .running }
        let run = try XCTUnwrap(m.runs.first)
        XCTAssertEqual(run.state, .done, "budget run error: \(run.errorText)")
        XCTAssertTrue(run.records.contains(where: { $0.kind == "budget_exceeded" }),
                      "expected a budget_exceeded record, got kinds: \(run.records.map(\.kind))")
        XCTAssertEqual(run.verdict?.ok, true)
    }

    // 6 — cascade: retry, step timeout, skipped tail, step log
    func test06CascadeRetryTimeoutAndStepLog() async throws {
        let m = makeModel()
        let marker = NSTemporaryDirectory() + "artery-marker-\(UUID().uuidString)"
        m.taskDraft = TaskSpec(name: "it-task", steps: [
            TaskStep(name: "prepare", command: "/bin/sh", args: ["-c", "echo prepare"], retries: 0, timeoutMs: 0),
            TaskStep(name: "flaky", command: "/bin/sh",
                     args: ["-c", "if [ -f \(marker) ]; then echo cache-hit; exit 0; else touch \(marker); exit 3; fi"],
                     retries: 2, timeoutMs: 5000),
            TaskStep(name: "slow", command: "/bin/sh", args: ["-c", "sleep 5"], retries: 0, timeoutMs: 300),
            TaskStep(name: "verify", command: "/bin/sh", args: ["-c", "echo green"], retries: 0, timeoutMs: 0),
        ])
        m.startTask()
        _ = await waitUntil(60) { m.tasks.first?.state != .running }
        let task = try XCTUnwrap(m.tasks.first)
        XCTAssertEqual(task.state, .failed, "task stops at the timed-out step")
        let log = task.log
        XCTAssertEqual(log.first(where: { $0.step == "prepare" })?.status, "ok")
        XCTAssertEqual(log.filter { $0.step == "flaky" }.map(\.status), ["failed", "ok"])
        XCTAssertEqual(log.first(where: { $0.step == "slow" })?.status, "timeout")
        XCTAssertEqual(log.first(where: { $0.step == "verify" })?.status, "skipped")
        XCTAssertTrue(task.output.contains("result: failed"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: task.logPath))
        try? FileManager.default.removeItem(atPath: marker)
    }

    // 7 — assay: score, journal grading, citation check
    func test07AssayScoreAndCitationCheck() async throws {
        let m = makeModel()
        let dir = NSTemporaryDirectory() + "artery-eval-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let cases = dir + "/cases.jsonl"
        let casesText = [
            "{\"id\":\"c1\",\"mode\":\"exact\",\"expected\":\"5\",\"actual\":\"5\"}",
            "{\"id\":\"c2\",\"mode\":\"contains\",\"expected\":\"5\",\"actual\":\"the answer is 5\"}",
            "{\"id\":\"c3\",\"mode\":\"prefix\",\"expected\":\"The\",\"actual\":\"the answer\"}",
        ].joined(separator: "\n") + "\n"
        try casesText.write(toFile: cases, atomically: true, encoding: .utf8)
        m.evalCases = cases
        m.runEval()
        _ = await waitUntil(60) { !m.evalRunning }
        let report = try XCTUnwrap(m.evalReport)
        XCTAssertEqual(report.total, 3)
        XCTAssertEqual(report.passed, 2)
        XCTAssertEqual(report.failed, 1)
        XCTAssertEqual(report.passRatePercent, 66)

        // Journal grading + citation check through assay CASES JOURNAL CORPUS.
        try FileManager.default.createDirectory(atPath: dir + "/corpus", withIntermediateDirectories: true)
        try "hello corpus\n".write(toFile: dir + "/corpus/README.md", atomically: true, encoding: .utf8)
        let journal = dir + "/run.jsonl"
        let journalText = "{\"step\":0,\"kind\":\"final\",\"model\":\"m\",\"tool\":\"\",\"args\":\"\",\"result\":\"The answer is [README.md:1]\",\"prev\":\"genesis\",\"hash\":\"abc\"}\n"
        try journalText.write(toFile: journal, atomically: true, encoding: .utf8)
        m.evalJournal = journal
        m.evalCorpus = dir + "/corpus"
        m.runEval()
        _ = await waitUntil(60) { !m.evalRunning }
        XCTAssertNotNil(m.evalReport, "graded journal should produce a report")
        XCTAssertTrue(m.evalOutput.contains("citation problems: 0"), "output: \(m.evalOutput.suffix(200))")

        let badJournal = dir + "/bad.jsonl"
        let badText = "{\"step\":0,\"kind\":\"final\",\"model\":\"m\",\"tool\":\"\",\"args\":\"\",\"result\":\"Made up [ghost.md:9]\",\"prev\":\"genesis\",\"hash\":\"abc\"}\n"
        try badText.write(toFile: badJournal, atomically: true, encoding: .utf8)
        m.evalJournal = badJournal
        m.runEval()
        _ = await waitUntil(60) { !m.evalRunning }
        XCTAssertTrue(m.evalOutput.contains("citation problems: 1"), "output: \(m.evalOutput.suffix(200))")
    }

    // 8 — subagent spawn with a child hash
    func test08SubagentSpawn() async throws {
        try await requireOllama()
        let m = makeModel()
        m.spawnSubagent(prompt: "Reply with exactly one word: pong", model: Self.defaultModel)
        let done = await waitUntil(240) { m.subagents.first?.state != .running }
        XCTAssertTrue(done, "subagent did not finish")
        let run = try XCTUnwrap(m.subagents.first)
        XCTAssertEqual(run.state, .done, "subagent error: \(run.output)")
        XCTAssertFalse(run.childHash.isEmpty, "child hash should be recorded")
        XCTAssertGreaterThanOrEqual(run.childRecords, 1)
        XCTAssertFalse(run.output.isEmpty)
    }

    // 9 — blood-jobs: board runs and schedules (needs the team token file)
    func test09BoardRunsAndSchedules() async throws {
        let m = makeModel()
        guard BloodJobsClient.tokenFromEnvironment() != nil else {
            throw XCTSkip("no blood-jobs token")
        }
        await m.refreshBoard()
        XCTAssertNil(m.boardError, "board: \(m.boardError ?? "")")
        if let first = m.boardRuns.first {
            await m.openBoardRun(first.id)
            XCTAssertFalse(m.boardJournal.isEmpty, "run detail should return its journal")
        }
        await m.refreshSchedules()
        XCTAssertNil(m.schedulesError, "schedules: \(m.schedulesError ?? "")")
    }

    // 10 — ligand: demo with citation check, and search over a local corpus
    func test10LigandCitations() async throws {
        let paths = EnginePaths.detect()
        let demo = await ProcessRunner.run(executable: paths.ligand, arguments: ["demo"], timeout: 30)
        XCTAssertEqual(demo.exitCode, 0)
        XCTAssertTrue(demo.stdout.contains("problems: 0"), demo.stdout)
        XCTAssertTrue(demo.stdout.contains("[docs/runbook.md:2]"), demo.stdout)

        let dir = NSTemporaryDirectory() + "artery-corpus-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try "The scheduler retries a failed step up to three times.\n".write(toFile: dir + "/runbook.md", atomically: true, encoding: .utf8)
        let search = await ProcessRunner.run(executable: paths.ligand, arguments: ["search", dir, "retries"], timeout: 30)
        XCTAssertEqual(search.exitCode, 0)
        XCTAssertTrue(search.stdout.contains("runbook.md"), search.stdout)
    }

    // 11 — blast: tokenizer round trip, stats, embedding index + search
    func test11BlastTokenizerAndEmbeddingSearch() async throws {
        let paths = EnginePaths.detect()
        let dir = NSTemporaryDirectory() + "artery-blast-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let text = dir + "/corpus.txt"
        try String(repeating: "The artery carries blood through the body. The agent writes a hash-chained journal. ", count: 20)
            .write(toFile: text, atomically: true, encoding: .utf8)

        let train = await ProcessRunner.run(executable: paths.blast, arguments: ["train-bpe", text, "300", dir + "/vocab.json"], timeout: 60)
        XCTAssertEqual(train.exitCode, 0, train.stderr)
        XCTAssertTrue(train.stdout.contains("tokens:"), train.stdout)

        let stats = await ProcessRunner.run(executable: paths.blast, arguments: ["stats", dir + "/records.jsonl", dir + "/vocab.json"], timeout: 30)
        let records = dir + "/records.jsonl"
        try "{\"text\":\"hello world\"}\n{\"text\":\"hash chained journal\"}\n".write(toFile: records, atomically: true, encoding: .utf8)
        let stats2 = await ProcessRunner.run(executable: paths.blast, arguments: ["stats", records, dir + "/vocab.json"], timeout: 30)
        XCTAssertEqual(stats2.exitCode, 0, "stats: \(stats2.stderr) \(stats.stdout)")

        let docs = dir + "/docs.txt"
        try "The artery carries blood.\nThe journal is hash chained.\nThe task runner retries failed steps.\n"
            .write(toFile: docs, atomically: true, encoding: .utf8)
        // blast takes the full Ollama embed endpoint, not the base URL.
        let embedEndpoint = (paths.ollamaEndpoint.hasSuffix("/api/embed") ? paths.ollamaEndpoint : paths.ollamaEndpoint + "/api/embed")
        let embed = await ProcessRunner.run(executable: paths.blast,
                                            arguments: ["embed", dir + "/index.jsonl", "nomic-embed-text:latest", docs, embedEndpoint],
                                            timeout: 120)
        try XCTSkipUnless(embed.exitCode == 0, "embedding model unavailable: \(embed.stderr.prefix(160))")
        let search = await ProcessRunner.run(executable: paths.blast,
                                            arguments: ["search", dir + "/index.jsonl", "nomic-embed-text:latest", "hash chained journal", "2", embedEndpoint],
                                            timeout: 60)
        XCTAssertEqual(search.exitCode, 0, search.stderr)
        XCTAssertTrue(search.stdout.lowercased().contains("journal"), search.stdout)
    }

    // 12 — the real Docker sandbox adapter: plan, then run a command in a container
    func test12DockerSandboxRuns() async throws {
        let plan = SandboxPlanner.plan(backend: .docker, command: "echo artery sandbox ok")
        try XCTSkipUnless(plan.ready, "docker CLI not installed: \(plan.missing)")
        let receipt = await SandboxPlanner.execute(plan, timeout: 180)
        XCTAssertTrue(receipt.contains("artery sandbox ok"), receipt)
    }
}
