// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

// MARK: - H3: exit-code mapping
//
// A one-shot caller needs to tell a transient provider failure (rate limit,
// overload, timeout) apart from a real failure. These are the classic sysexits
// codes; the app classifies a failed run so the UI can say "retryable".

public enum ExitClass: String, Equatable, Sendable {
    case success
    case transient
    case terminal
}

public struct ExitClassification: Equatable, Sendable {
    public let code: Int32
    public let kind: ExitClass
    public let name: String
    public let detail: String

    public var retryable: Bool { kind == .transient }

    public var label: String {
        switch kind {
        case .success: return "exit 0 · success"
        case .transient: return "exit \(code) · transient (retryable)"
        case .terminal: return "exit \(code) · terminal"
        }
    }
}

public enum ExitCodeMap {
    /// Codes a caller may safely retry without changing the request.
    public static let transientCodes: Set<Int32> = [75, 124, 429]

    public static func isTransient(_ code: Int32) -> Bool {
        transientCodes.contains(code) || code == 130
    }

    public static func classify(_ code: Int32) -> ExitClassification {
        switch Int(code) {
        case 0:
            return ExitClassification(code: code, kind: .success, name: "OK", detail: "The command finished cleanly.")
        case 75:
            return ExitClassification(code: code, kind: .transient, name: "EX_TEMPFAIL", detail: "Temporary failure; the provider may accept the same request shortly.")
        case 124:
            return ExitClassification(code: code, kind: .transient, name: "timeout", detail: "The command hit its time limit and was terminated.")
        case 429:
            return ExitClassification(code: code, kind: .transient, name: "rate limited", detail: "The endpoint refused with a rate limit; back off and retry.")
        case 126:
            return ExitClassification(code: code, kind: .terminal, name: "cannot execute", detail: "The file is not executable.")
        case 127:
            return ExitClassification(code: code, kind: .terminal, name: "command not found", detail: "The binary is missing or not on PATH.")
        case 130:
            return ExitClassification(code: code, kind: .transient, name: "SIGINT", detail: "Interrupted; safe to start again.")
        case 137:
            return ExitClassification(code: code, kind: .terminal, name: "SIGKILL", detail: "Killed (often out of memory or a hard stop).")
        case 143:
            return ExitClassification(code: code, kind: .terminal, name: "SIGTERM", detail: "Terminated by a stop request.")
        default:
            if code > 128 {
                return ExitClassification(code: code, kind: .terminal, name: "signal \(code - 128)", detail: "Ended by a signal.")
            }
            return ExitClassification(code: code, kind: .terminal, name: "failure", detail: "The command exited with an error.")
        }
    }

    /// `--retryable-exit-codes` behaviour: the codes a caller treats as
    /// retryable, or empty when the caller did not opt in.
    public static func retryableCodes(optIn: Bool) -> [Int32] {
        optIn ? transientCodes.sorted() : []
    }
}

// MARK: - H2: turn-loop heartbeat watchdog
//
// A long turn can freeze silently: the startup check is done and nothing
// notices the loop stopped making progress. The watchdog records progress,
// counts heartbeats, and escalates once when progress has been silent for the
// configured timeout.

public enum WatchdogState: String, Equatable, Sendable {
    case alive
    case stalled
}

public struct WatchdogTick: Equatable, Sendable {
    public let state: WatchdogState
    public let heartbeats: Int
    public let silentFor: TimeInterval
    /// True on the tick that first crosses the timeout, so the app escalates once.
    public let escalate: Bool
}

public struct TurnWatchdog: Sendable {
    public let progressTimeout: TimeInterval
    public let heartbeatEvery: TimeInterval
    private var lastProgress: Date
    private var lastHeartbeat: Date
    private var heartbeats = 0
    private var escalated = false

    public init(startedAt: Date = Date(), progressTimeout: TimeInterval = 120, heartbeatEvery: TimeInterval = 15) {
        self.progressTimeout = progressTimeout
        self.heartbeatEvery = heartbeatEvery
        self.lastProgress = startedAt
        self.lastHeartbeat = startedAt
    }

    public var beatCount: Int { heartbeats }

    public func silentFor(_ now: Date) -> TimeInterval {
        max(0, now.timeIntervalSince(lastProgress))
    }

    /// A new journal record (or any output) landed: reset the silence clock.
    public mutating func recordProgress(at now: Date = Date()) {
        lastProgress = now
        escalated = false
    }

    /// Poll the watchdog on a cadence. Returns the current state and, on the
    /// first tick past the timeout, `escalate == true`.
    public mutating func tick(at now: Date = Date()) -> WatchdogTick {
        let silent = max(0, now.timeIntervalSince(lastProgress))
        if silent >= progressTimeout {
            let fire = !escalated
            escalated = true
            return WatchdogTick(state: .stalled, heartbeats: heartbeats, silentFor: silent, escalate: fire)
        }
        if now.timeIntervalSince(lastHeartbeat) >= heartbeatEvery {
            lastHeartbeat = now
            heartbeats += 1
        }
        return WatchdogTick(state: .alive, heartbeats: heartbeats, silentFor: silent, escalate: false)
    }
}

// MARK: - H4: 429 backoff for a single-key endpoint
//
// The rate-limit retry lives outside any credential-pool branch, so a
// single-key endpoint backs off on 429 instead of failing at once.

public struct RetryPolicy: Equatable, Sendable {
    public var maxAttempts: Int
    public var baseDelay: TimeInterval
    public var maxDelay: TimeInterval
    public var multiplier: Double
    public var retryStatuses: Set<Int>

    public init(maxAttempts: Int = 3, baseDelay: TimeInterval = 0.5,
                maxDelay: TimeInterval = 30, multiplier: Double = 2,
                retryStatuses: Set<Int> = [429, 503]) {
        self.maxAttempts = maxAttempts
        self.baseDelay = baseDelay
        self.maxDelay = maxDelay
        self.multiplier = multiplier
        self.retryStatuses = retryStatuses
    }

    /// Exponential delay for a 1-based attempt number, honouring Retry-After.
    public func delay(attempt: Int, retryAfter: TimeInterval? = nil) -> TimeInterval {
        if let retryAfter, retryAfter >= 0 { return min(retryAfter, maxDelay) }
        let raw = baseDelay * pow(multiplier, Double(max(0, attempt - 1)))
        return min(raw, maxDelay)
    }

    public static func retryAfter(from headers: [AnyHashable: Any]) -> TimeInterval? {
        for (key, value) in headers {
            guard let name = key as? String, name.lowercased() == "retry-after" else { continue }
            if let s = value as? String, let seconds = TimeInterval(s.trimmingCharacters(in: .whitespaces)) {
                return max(0, seconds)
            }
            if let n = value as? NSNumber { return max(0, n.doubleValue) }
        }
        return nil
    }
}

public struct RetryOutcome: Sendable {
    public let data: Data
    public let status: Int
    public let attempts: Int
    public let delays: [TimeInterval]
}

public enum RetryingHTTP {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    public typealias Sleeper = @Sendable (TimeInterval) async throws -> Void

    public static func defaultSleeper(_ seconds: TimeInterval) async throws {
        if seconds > 0 { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
    }

    public static func urlSessionTransport(_ session: URLSession = .shared) -> Transport {
        { request in
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
                ?? HTTPURLResponse(url: request.url ?? URL(string: "http://127.0.0.1")!,
                                   statusCode: 0, httpVersion: nil, headerFields: nil)!
            return (data, http)
        }
    }

    /// Send a request, backing off and retrying on a retryable status. A
    /// successful (or non-retryable) response is returned after one attempt;
    /// the last response is returned when attempts run out.
    public static func send(_ request: URLRequest,
                            policy: RetryPolicy = RetryPolicy(),
                            transport: Transport,
                            sleep: Sleeper = defaultSleeper) async throws -> RetryOutcome {
        var delays: [TimeInterval] = []
        var attempt = 1
        while true {
            let (data, http) = try await transport(request)
            if !policy.retryStatuses.contains(http.statusCode) || attempt >= policy.maxAttempts {
                return RetryOutcome(data: data, status: http.statusCode, attempts: attempt, delays: delays)
            }
            let retryAfter = RetryPolicy.retryAfter(from: http.allHeaderFields)
            let wait = policy.delay(attempt: attempt, retryAfter: retryAfter)
            delays.append(wait)
            try await sleep(wait)
            attempt += 1
        }
    }
}

// MARK: - H6: failed-run notification card

/// Renders the newest failed run as a notification card, so a routine that
/// only reports good news cannot hide a failure.
public struct FailedRunCard: Equatable, Sendable {
    public let id: String
    public let title: String
    public let when: Date
    public let exitCode: Int32?
    public let exitLabel: String
    public let retryable: Bool
    public let journalPath: String

    public var headline: String { title.isEmpty ? "Run failed" : title }
    public var detail: String {
        var parts: [String] = []
        if !exitLabel.isEmpty { parts.append(exitLabel) }
        parts.append(retryable ? "retryable" : "not retryable")
        return parts.joined(separator: " · ")
    }
}

public struct TraysCandidate: Equatable, Sendable {
    public let id: String
    public let title: String
    public let startedAt: Date
    public let failed: Bool
    public let exitCode: Int32?
    public let journalPath: String

    public init(id: String, title: String, startedAt: Date, failed: Bool, exitCode: Int32?, journalPath: String) {
        self.id = id
        self.title = title
        self.startedAt = startedAt
        self.failed = failed
        self.exitCode = exitCode
        self.journalPath = journalPath
    }
}

public enum RunTray {
    /// Newest failed run regardless of other runs; nil when none failed.
    public static func newestFailed(_ runs: [TraysCandidate]) -> FailedRunCard? {
        guard let run = runs.filter(\.failed).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        let exit = run.exitCode.map { ExitCodeMap.classify($0) }
        return FailedRunCard(
            id: run.id,
            title: run.title,
            when: run.startedAt,
            exitCode: run.exitCode,
            exitLabel: exit?.label ?? "",
            retryable: exit?.retryable ?? false,
            journalPath: run.journalPath
        )
    }
}
