// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation

/// One MCP server the app can spawn over stdio. Stored in
/// `~/Library/Application Support/Artery/mcp-servers.json`.
public struct MCPServerConfig: Codable, Hashable, Identifiable, Sendable {
    public var name: String
    public var command: String
    public var args: [String]
    public var env: [String: String]

    public var id: String { name }

    public init(name: String, command: String, args: [String] = [], env: [String: String] = [:]) {
        self.name = name
        self.command = command
        self.args = args
        self.env = env
    }
}

public struct MCPTool: Identifiable, Hashable, Sendable {
    public let name: String
    public let description: String
    public let inputSchema: String

    public var id: String { name }

    public init(name: String, description: String, inputSchema: String) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

public struct MCPToolResult: Hashable, Sendable {
    public let text: String
    public let isError: Bool

    public init(text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }
}

public enum MCPError: Error, LocalizedError, Sendable {
    case notStarted
    case rpc(Int, String)
    case invalidResponse(String)
    case timeout
    case processExited(String)

    public var errorDescription: String? {
        switch self {
        case .notStarted: return "MCP server is not running."
        case .rpc(let code, let message): return "MCP error \(code): \(message)"
        case .invalidResponse(let detail): return "MCP response was not valid: \(detail)"
        case .timeout: return "MCP server did not answer in time."
        case .processExited(let detail): return "MCP server exited: \(detail)"
        }
    }
}

/// A small MCP client over stdio: newline-delimited JSON-RPC 2.0. It spawns
/// the configured server command, does `initialize`, then `tools/list` and
/// `tools/call`. Local processes only; no network, no keys of its own.
public final class MCPClient: @unchecked Sendable {
    public let config: MCPServerConfig

    private let queue = DispatchQueue(label: "artery.mcp.state")
    private var process: Process?
    private var stdinHandle: FileHandle?
    private var stdoutHandle: FileHandle?
    private var nextID = 1
    private var pending: [Int: CheckedContinuation<[String: Any], Error>] = [:]
    private var closed = false

    public init(config: MCPServerConfig) {
        self.config = config
    }

    deinit {
        stop()
    }

    // MARK: Lifecycle

    public func start() throws {
        guard process == nil else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: config.command)
        p.arguments = config.args
        var env = ProcessInfo.processInfo.environment
        for (k, v) in config.env { env[k] = v }
        p.environment = env
        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = errPipe
        try p.run()
        process = p
        stdinHandle = inPipe.fileHandleForWriting
        stdoutHandle = outPipe.fileHandleForReading

        let reader = outPipe.fileHandleForReading
        let thread = Thread { [weak self] in
            var buffer = Data()
            while true {
                let chunk = reader.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = buffer.subdata(in: buffer.startIndex..<newline)
                    buffer.removeSubrange(buffer.startIndex...newline)
                    guard !line.isEmpty,
                          let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                    self?.receive(obj)
                }
            }
            self?.failPending(MCPError.processExited("stdout closed"))
        }
        thread.start()
    }

    public func stop() {
        queue.sync {
            closed = true
        }
        try? stdinHandle?.close()
        if let p = process, p.isRunning { p.terminate() }
        process = nil
        stdinHandle = nil
        stdoutHandle = nil
        failPending(MCPError.notStarted)
    }

    // MARK: Protocol

    /// Perform the MCP handshake and announce the client. Returns the server's
    /// reported name, if it sent one.
    @discardableResult
    public func initialize() async throws -> String {
        let result = try await request(method: "initialize", params: [
            "protocolVersion": "2025-06-18",
            "capabilities": [String: Any](),
            "clientInfo": ["name": "artery", "version": "0.2.0"],
        ])
        try notify(method: "notifications/initialized", params: [:])
        let info = result["serverInfo"] as? [String: Any]
        return info?["name"] as? String ?? config.name
    }

    public func listTools() async throws -> [MCPTool] {
        let result = try await request(method: "tools/list", params: [:])
        let raw = result["tools"] as? [[String: Any]] ?? []
        return raw.compactMap { tool in
            guard let name = tool["name"] as? String else { return nil }
            let desc = tool["description"] as? String ?? ""
            let schema = tool["inputSchema"] ?? [String: Any]()
            let schemaText: String
            if let data = try? JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys]),
               let text = String(data: data, encoding: .utf8) {
                schemaText = text
            } else {
                schemaText = "{}"
            }
            return MCPTool(name: name, description: desc, inputSchema: schemaText)
        }
    }

    public func callTool(name: String, argumentsJSON: String = "{}") async throws -> MCPToolResult {
        let trimmed = argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        let data = trimmed.isEmpty ? Data("{}".utf8) : Data(trimmed.utf8)
        guard let args = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MCPError.invalidResponse("arguments must be a JSON object")
        }
        let result = try await request(method: "tools/call", params: ["name": name, "arguments": args])
        let isError = result["isError"] as? Bool ?? false
        var parts: [String] = []
        if let content = result["content"] as? [[String: Any]] {
            for item in content {
                if let text = item["text"] as? String { parts.append(text) }
            }
        }
        if parts.isEmpty, let structured = result["structuredContent"],
           let d = try? JSONSerialization.data(withJSONObject: structured, options: [.sortedKeys]),
           let s = String(data: d, encoding: .utf8) {
            parts.append(s)
        }
        return MCPToolResult(text: parts.joined(separator: "\n"), isError: isError)
    }

    // MARK: Transport

    private func request(method: String, params: [String: Any]) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<[String: Any], Error>) in
            queue.async {
                if self.closed || self.stdinHandle == nil {
                    cont.resume(throwing: MCPError.notStarted)
                    return
                }
                let id = self.nextID
                self.nextID += 1
                self.pending[id] = cont
                let message: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
                if !self.writeLine(message) {
                    self.pending.removeValue(forKey: id)
                    cont.resume(throwing: MCPError.notStarted)
                }
                self.queue.asyncAfter(deadline: .now() + 30) {
                    if let waiting = self.pending.removeValue(forKey: id) {
                        waiting.resume(throwing: MCPError.timeout)
                    }
                }
            }
        }
    }

    private func notify(method: String, params: [String: Any]) throws {
        var message: [String: Any] = ["jsonrpc": "2.0", "method": method]
        if !params.isEmpty { message["params"] = params }
        var ok = false
        queue.sync { ok = writeLine(message) }
        if !ok { throw MCPError.notStarted }
    }

    private func writeLine(_ message: [String: Any]) -> Bool {
        guard let handle = stdinHandle,
              let data = try? JSONSerialization.data(withJSONObject: message) else { return false }
        var line = data
        line.append(0x0A)
        do {
            try handle.write(contentsOf: line)
            return true
        } catch {
            return false
        }
    }

    private func receive(_ obj: [String: Any]) {
        guard let id = obj["id"] as? Int else { return } // notifications have no id
        queue.async {
            guard let cont = self.pending.removeValue(forKey: id) else { return }
            if let error = obj["error"] as? [String: Any] {
                let code = error["code"] as? Int ?? -1
                let message = error["message"] as? String ?? "unknown error"
                cont.resume(throwing: MCPError.rpc(code, message))
            } else {
                cont.resume(returning: obj["result"] as? [String: Any] ?? [:])
            }
        }
    }

    private func failPending(_ error: Error) {
        queue.async {
            let waiting = self.pending
            self.pending.removeAll()
            for (_, cont) in waiting { cont.resume(throwing: error) }
        }
    }
}

/// The on-disk list of MCP servers configured for the app.
public enum MCPServerStore {
    public static func defaultURL() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/Application Support/Artery/mcp-servers.json")
    }

    public static func load(from url: URL) -> [MCPServerConfig] {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else { return [] }
        return list
    }

    public static func save(_ servers: [MCPServerConfig], to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(servers) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Parse a one-per-line `command arg arg` definition into a server config.
    public static func parseLine(name: String, line: String) -> MCPServerConfig? {
        let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let command = parts.first, !command.isEmpty else { return nil }
        return MCPServerConfig(name: name, command: command, args: Array(parts.dropFirst()))
    }
}
