// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import XCTest
@testable import ArteryCore

final class ResilienceTests: XCTestCase {

    // MARK: H3 — exit-code mapping

    func testExitCodeMapClassifiesTransientAndTerminal() {
        let ok = ExitCodeMap.classify(0)
        XCTAssertEqual(ok.kind, .success)
        XCTAssertFalse(ok.retryable)
        XCTAssertTrue(ok.label.contains("success"))

        let tempfail = ExitCodeMap.classify(75)
        XCTAssertEqual(tempfail.kind, .transient)
        XCTAssertTrue(tempfail.retryable)
        XCTAssertEqual(tempfail.name, "EX_TEMPFAIL")
        XCTAssertTrue(tempfail.label.contains("retryable"))

        let timeout = ExitCodeMap.classify(124)
        XCTAssertEqual(timeout.kind, .transient)
        XCTAssertTrue(timeout.retryable)

        let missing = ExitCodeMap.classify(127)
        XCTAssertEqual(missing.kind, .terminal)
        XCTAssertFalse(missing.retryable)
        XCTAssertEqual(missing.name, "command not found")

        let term = ExitCodeMap.classify(143)
        XCTAssertEqual(term.kind, .terminal)

        let generic = ExitCodeMap.classify(1)
        XCTAssertEqual(generic.kind, .terminal)

        let signal = ExitCodeMap.classify(139)
        XCTAssertEqual(signal.kind, .terminal)
        XCTAssertEqual(signal.name, "signal 11")
    }

    func testRetryableExitCodesOptIn() {
        XCTAssertTrue(ExitCodeMap.retryableCodes(optIn: false).isEmpty)
        XCTAssertEqual(ExitCodeMap.retryableCodes(optIn: true), [75, 124, 429])
        XCTAssertTrue(ExitCodeMap.isTransient(429))
        XCTAssertFalse(ExitCodeMap.isTransient(127))
    }

    // MARK: H2 — heartbeat watchdog

    func testWatchdogCountsHeartbeatsWhileAlive() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        var dog = TurnWatchdog(startedAt: t0, progressTimeout: 100, heartbeatEvery: 10)
        XCTAssertEqual(dog.tick(at: t0.addingTimeInterval(5)).state, .alive)
        XCTAssertEqual(dog.tick(at: t0.addingTimeInterval(10)).heartbeats, 1)
        XCTAssertEqual(dog.tick(at: t0.addingTimeInterval(25)).heartbeats, 2)
        XCTAssertEqual(dog.beatCount, 2)
        XCTAssertFalse(dog.tick(at: t0.addingTimeInterval(30)).escalate)
    }

    func testWatchdogEscalatesOnceAfterSilence() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        var dog = TurnWatchdog(startedAt: t0, progressTimeout: 100, heartbeatEvery: 10)
        let first = dog.tick(at: t0.addingTimeInterval(101))
        XCTAssertEqual(first.state, .stalled)
        XCTAssertTrue(first.escalate)
        XCTAssertEqual(first.silentFor, 101, accuracy: 0.001)

        let second = dog.tick(at: t0.addingTimeInterval(110))
        XCTAssertEqual(second.state, .stalled)
        XCTAssertFalse(second.escalate, "escalates only once per silence")

        // A new journal record resets the silence clock and re-arms escalation.
        dog.recordProgress(at: t0.addingTimeInterval(120))
        let recovered = dog.tick(at: t0.addingTimeInterval(130))
        XCTAssertEqual(recovered.state, .alive)
        let later = dog.tick(at: t0.addingTimeInterval(221))
        XCTAssertTrue(later.escalate)
    }

    // MARK: H4 — 429 backoff

    private func makeResponse(_ status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "http://127.0.0.1:11434/api/tags")!,
                        statusCode: status, httpVersion: nil, headerFields: headers)!
    }

    func testRetryBacksOffOn429ThenSucceeds() async throws {
        let counter = Counter()
        let transport: RetryingHTTP.Transport = { _ in
            let n = counter.next()
            if n < 3 { return (Data(), self.makeResponse(429)) }
            return (Data("ok".utf8), self.makeResponse(200))
        }
        var slept: [TimeInterval] = []
        let sleeper: RetryingHTTP.Sleeper = { seconds in slept.append(seconds) }

        let outcome = try await RetryingHTTP.send(
            URLRequest(url: URL(string: "http://127.0.0.1:11434/api/tags")!),
            policy: RetryPolicy(maxAttempts: 3, baseDelay: 0.5, maxDelay: 30),
            transport: transport, sleep: sleeper)

        XCTAssertEqual(outcome.status, 200)
        XCTAssertEqual(outcome.attempts, 3)
        XCTAssertEqual(slept, [0.5, 1.0])
        XCTAssertEqual(outcome.delays, [0.5, 1.0])
    }

    func testRetryHonoursRetryAfterHeader() async throws {
        let counter = Counter()
        let transport: RetryingHTTP.Transport = { _ in
            let n = counter.next()
            if n == 1 { return (Data(), self.makeResponse(429, headers: ["Retry-After": "2"])) }
            return (Data(), self.makeResponse(200))
        }
        var slept: [TimeInterval] = []
        let sleeper: RetryingHTTP.Sleeper = { seconds in slept.append(seconds) }

        let outcome = try await RetryingHTTP.send(
            URLRequest(url: URL(string: "http://127.0.0.1:11434/api/tags")!),
            policy: RetryPolicy(maxAttempts: 3, baseDelay: 0.5),
            transport: transport, sleep: sleeper)
        XCTAssertEqual(outcome.status, 200)
        XCTAssertEqual(slept, [2.0])
    }

    func testRetryDoesNotRetryATerminalStatusAndStopsAtMaxAttempts() async throws {
        let terminalCount = Counter()
        let terminal: RetryingHTTP.Transport = { _ in
            _ = terminalCount.next()
            return (Data(), self.makeResponse(500))
        }
        var slept: [TimeInterval] = []
        let outcome = try await RetryingHTTP.send(
            URLRequest(url: URL(string: "http://127.0.0.1:11434/api/tags")!),
            policy: RetryPolicy(maxAttempts: 3),
            transport: terminal, sleep: { slept.append($0) })
        XCTAssertEqual(outcome.status, 500)
        XCTAssertEqual(outcome.attempts, 1)
        XCTAssertTrue(slept.isEmpty)

        let limitedCount = Counter()
        let limited: RetryingHTTP.Transport = { _ in
            _ = limitedCount.next()
            return (Data(), self.makeResponse(429))
        }
        let exhausted = try await RetryingHTTP.send(
            URLRequest(url: URL(string: "http://127.0.0.1:11434/api/tags")!),
            policy: RetryPolicy(maxAttempts: 3, baseDelay: 1, maxDelay: 4),
            transport: limited, sleep: { _ in })
        XCTAssertEqual(exhausted.status, 429)
        XCTAssertEqual(exhausted.attempts, 3)
        XCTAssertEqual(exhausted.delays, [1.0, 2.0])
    }

    func testRetryPolicyDelayCapsAtMax() {
        let policy = RetryPolicy(maxAttempts: 5, baseDelay: 1, maxDelay: 3, multiplier: 2)
        XCTAssertEqual(policy.delay(attempt: 1), 1)
        XCTAssertEqual(policy.delay(attempt: 2), 2)
        XCTAssertEqual(policy.delay(attempt: 3), 3)
        XCTAssertEqual(policy.delay(attempt: 4, retryAfter: 100), 3)
    }

    // MARK: H6 — failed-run tray card

    func testTrayShowsNewestFailedRunRegardlessOfSuccesses() {
        let t = Date(timeIntervalSince1970: 2_000)
        let runs: [TraysCandidate] = [
            TraysCandidate(id: "done-newest", title: "Succeeded later", startedAt: t.addingTimeInterval(300), failed: false, exitCode: 0, journalPath: "/runs/a.jsonl"),
            TraysCandidate(id: "failed-old", title: "Old failure", startedAt: t, failed: true, exitCode: 75, journalPath: "/runs/b.jsonl"),
            TraysCandidate(id: "failed-new", title: "Newest failure", startedAt: t.addingTimeInterval(200), failed: true, exitCode: 124, journalPath: "/runs/c.jsonl"),
            TraysCandidate(id: "running", title: "Still running", startedAt: t.addingTimeInterval(400), failed: false, exitCode: nil, journalPath: "/runs/d.jsonl"),
        ]
        let card = RunTray.newestFailed(runs)
        XCTAssertEqual(card?.id, "failed-new")
        XCTAssertEqual(card?.headline, "Newest failure")
        XCTAssertTrue(card?.retryable ?? false)
        XCTAssertTrue(card?.detail.contains("exit 124") ?? false)
        XCTAssertTrue(card?.detail.contains("retryable") ?? false)
    }

    func testTrayIsEmptyWhenNothingFailed() {
        let runs = [TraysCandidate(id: "a", title: "OK", startedAt: Date(), failed: false, exitCode: 0, journalPath: "/x")]
        XCTAssertNil(RunTray.newestFailed(runs))
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int {
        lock.lock(); defer { lock.unlock() }
        value += 1
        return value
    }
}
