// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import XCTest
@testable import ArteryCore

final class ArteryCoreTests: XCTestCase {

    private func fixture(_ name: String) throws -> String {
        let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
        guard let url = Bundle.module.url(forResource: "Fixtures/\(parts[0])", withExtension: parts.count > 1 ? parts[1] : nil) else {
            throw XCTSkip("fixture \(name) missing")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: Journal

    func testJournalParsesRecordsAndLinks() throws {
        let records = BloodParse.journal(try fixture("journal.jsonl"))
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records[0].kind, "tool")
        XCTAssertEqual(records[0].tool, "count")
        XCTAssertEqual(records[0].result, "5")
        XCTAssertEqual(records[0].prev, "genesis")
        XCTAssertFalse(records[0].hash.isEmpty)
        XCTAssertEqual(records[1].prev, records[0].hash)
        XCTAssertTrue(BloodParse.chainLooksLinked(records))
    }

    func testJournalRejectsGarbageAndIgnoresBlanks() {
        let text = "\nnot json\n{\"step\":0,\"kind\":\"final\",\"result\":\"ok\",\"hash\":\"abc\",\"prev\":\"genesis\"}\n"
        let records = BloodParse.journal(text)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].kind, "final")
    }

    func testTamperedChainDoesNotLink() throws {
        var records = BloodParse.journal(try fixture("journal.jsonl"))
        XCTAssertTrue(BloodParse.chainLooksLinked(records))
        let broken = JournalRecord(step: records[0].step, kind: records[0].kind, model: records[0].model,
                                   tool: records[0].tool, args: records[0].args, result: records[0].result,
                                   prev: "tampered", hash: records[0].hash)
        records[0] = broken
        XCTAssertFalse(BloodParse.chainLooksLinked(records))
    }

    // MARK: trail verify

    func testVerifyVerdictParses() throws {
        let v = BloodParse.verify(try fixture("verify.txt"))
        XCTAssertEqual(v?.records, 2)
        XCTAssertEqual(v?.chainProblems, 0)
        XCTAssertEqual(v?.replayProblems, 0)
        XCTAssertEqual(v?.ok, true)
    }

    func testVerifyVerdictFail() {
        let v = BloodParse.verify("records: 3\nchain problems: 1\nreplay problems: 0\nFAIL\n")
        XCTAssertEqual(v?.ok, false)
        XCTAssertEqual(v?.chainProblems, 1)
    }

    // MARK: schema + policy

    func testToolSpecsParseAllEight() throws {
        let specs = BloodParse.toolSpecs(try fixture("schema.txt"))
        XCTAssertEqual(specs.map(\.name), ["echo", "count", "upper", "read_file", "write_file", "list", "search", "fetch"])
        XCTAssertTrue(specs.allSatisfy { $0.schemaHash.count == 64 })
        let count = specs.first { $0.name == "count" }
        XCTAssertEqual(count?.schemaHash, "9924231c0c89321d1704483db4c1fd73b5fc34c61710e221a0a37cc360f6d79b")
    }

    func testPolicyContainsOnlyApprovedToolsPinnedToHash() throws {
        let specs = BloodParse.toolSpecs(try fixture("schema.txt"))
        let policy = BloodParse.policy(specs: specs, approved: ["count", "read_file"])
        let lines = policy.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasPrefix("count 9924231c"))
        XCTAssertTrue(lines[1].hasPrefix("read_file 28147b10"))
        XCTAssertEqual(BloodParse.policy(specs: specs, approved: []), "")
    }

    // MARK: cascade

    func testCascadeLogParses() throws {
        let log = BloodParse.cascadeLog(try fixture("cascade.log.jsonl"))
        XCTAssertGreaterThan(log.count, 0)
        XCTAssertTrue(log.allSatisfy { !$0.step.isEmpty && !$0.status.isEmpty })
    }

    func testTaskSpecRoundTrip() throws {
        let parsed = TaskSpec.parse(json: try fixture("task.json"))
        XCTAssertEqual(parsed?.name, "cascade-demo")
        XCTAssertEqual(parsed?.steps.count, 3)
        XCTAssertEqual(parsed?.steps[1].name, "flaky-build")
        XCTAssertEqual(parsed?.steps[1].retries, 2)
        let again = TaskSpec.parse(json: parsed?.jsonString() ?? "")
        XCTAssertEqual(again?.steps.count, 3)
        XCTAssertEqual(again?.steps[1].timeoutMs, 5000)
    }

    // MARK: assay

    func testAssayReportParses() throws {
        let report = BloodParse.assayReport(try fixture("assay-out.txt"))
        XCTAssertEqual(report?.total, 3)
        XCTAssertEqual(report?.passed, 2)
        XCTAssertEqual(report?.failed, 1)
        XCTAssertEqual(report?.passRatePercent, 66)
        XCTAssertEqual(report?.results.count, 3)
        XCTAssertEqual(report?.results[2].passed, false)
    }

    // MARK: Ollama

    func testOllamaTagsParse() throws {
        let data = try Data(contentsOf: urlFor("Fixtures/ollama-tags.json"))
        let models = BloodParse.ollamaModels(data)
        XCTAssertGreaterThan(models.count, 0)
        XCTAssertTrue(models.contains { $0.name.contains("abliterate") })
    }

    // MARK: config

    func testConfigRoundTrip() throws {
        let paths = EnginePaths.detect()
        let cfg = ArteryConfig(paths: paths, defaultModel: "m", fallbackModels: ["a"], approvedTools: ["count"], maxSteps: 6, budgetTokens: 0, guardByDefault: true)
        let data = try JSONEncoder().encode(cfg)
        let back = try JSONDecoder().decode(ArteryConfig.self, from: data)
        XCTAssertEqual(back, cfg)
        XCTAssertTrue(paths.trail.hasSuffix("blood_agent_journal_cli"))
    }

    // MARK: Integration against the real trail binary

    func testRealTrailVerifyOnFixture() async throws {
        let paths = EnginePaths.detect()
        guard FileManager.default.isExecutableFile(atPath: paths.trail) else {
            throw XCTSkip("trail binary not present")
        }
        let url = urlFor("Fixtures/journal.jsonl")
        let verdict = await BloodEngine(paths: paths).verify(journalPath: url.path)
        XCTAssertEqual(verdict?.ok, true)
        XCTAssertEqual(verdict?.records, 2)
    }

    private func urlFor(_ name: String) -> URL {
        let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
        return Bundle.module.url(forResource: parts[0], withExtension: parts.count > 1 ? parts[1] : nil)!
    }
}
