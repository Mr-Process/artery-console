// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

public enum ClientError: Error, LocalizedError {
    case badURL(String)
    case http(Int, String)
    case noToken(String)

    public var errorDescription: String? {
        switch self {
        case .badURL(let s): return "Bad URL: \(s)"
        case .http(let code, let body): return "HTTP \(code): \(body.prefix(200))"
        case .noToken(let where_): return where_
        }
    }
}

/// Local Ollama: list the models on this Mac. No cloud, no key.
public struct OllamaClient: Sendable {
    public let endpoint: String

    public init(endpoint: String) {
        self.endpoint = endpoint
    }

    public func models() async throws -> [OllamaModel] {
        let base = endpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/api/tags") else { throw ClientError.badURL(base) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        // A single local endpoint still backs off on 429 instead of failing at once (H4).
        let outcome = try await RetryingHTTP.send(req, policy: RetryPolicy(maxAttempts: 3, baseDelay: 0.25, maxDelay: 2),
                                                  transport: RetryingHTTP.urlSessionTransport())
        if outcome.status >= 400 {
            throw ClientError.http(outcome.status, String(decoding: outcome.data, as: UTF8.self))
        }
        return BloodParse.ollamaModels(outcome.data)
    }
}

/// blood-jobs Worker: uploaded trail journals and the cron schedules. The
/// bearer token is read from the environment or the team token file and is
/// never stored in the app or shown.
public struct BloodJobsClient: Sendable {
    public let base: String
    public let token: String?

    public init(base: String, token: String?) {
        self.base = base.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.token = token
    }

    public static func tokenFromEnvironment() -> String? {
        let env = ProcessInfo.processInfo.environment
        if let t = env["BLOOD_JOBS_TOKEN"], !t.isEmpty { return t }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for candidate in ["\(home)/OS3/rabbit-team/.blood-jobs.token", "\(home)/.blood-jobs.token"] {
            if let text = try? String(contentsOfFile: candidate, encoding: .utf8) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    private func get(_ path: String) async throws -> Data {
        guard let token, !token.isEmpty else {
            throw ClientError.noToken("No blood-jobs token. Set BLOOD_JOBS_TOKEN or keep the team token file in place.")
        }
        guard let url = URL(string: base + path) else { throw ClientError.badURL(base + path) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw ClientError.http(http.statusCode, String(decoding: data, as: UTF8.self))
        }
        return data
    }

    public func runs(limit: Int = 50) async throws -> [BloodJobRun] {
        try BloodParse.boardRuns(try await get("/runs?limit=\(limit)"))
    }

    public func run(id: String) async throws -> BloodJobRun? {
        try BloodParse.boardRun(try await get("/runs/\(id)"))
    }

    public func schedules() async throws -> [ScheduleItem] {
        try BloodParse.schedules(try await get("/schedules"))
    }

    public func consoleURL(runID: String) -> URL? {
        URL(string: base + "/runs/\(runID)/html")
    }
}

/// The small JSON file Artery keeps on disk for settings and the approved tools.
public struct ArteryConfig: Codable, Hashable, Sendable {
    public var paths: EnginePaths
    public var defaultModel: String
    public var fallbackModels: [String]
    public var approvedTools: [String]
    public var maxSteps: Int
    public var budgetTokens: Int
    public var guardByDefault: Bool

    public init(paths: EnginePaths, defaultModel: String = "", fallbackModels: [String] = [],
                approvedTools: [String] = [], maxSteps: Int = 6, budgetTokens: Int = 0,
                guardByDefault: Bool = false) {
        self.paths = paths
        self.defaultModel = defaultModel
        self.fallbackModels = fallbackModels
        self.approvedTools = approvedTools
        self.maxSteps = maxSteps
        self.budgetTokens = budgetTokens
        self.guardByDefault = guardByDefault
    }

    public static func load(from url: URL) -> ArteryConfig {
        let detected = EnginePaths.detect()
        guard let data = try? Data(contentsOf: url),
              let cfg = try? JSONDecoder().decode(ArteryConfig.self, from: data) else {
            return ArteryConfig(paths: detected)
        }
        return cfg
    }

    public func save(to url: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
