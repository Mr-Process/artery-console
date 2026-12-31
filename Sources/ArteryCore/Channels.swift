// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import Foundation
import Network

public enum ChannelKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case telegram, discord, slack, whatsapp, signal, email

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .telegram: return "Telegram"
        case .discord: return "Discord"
        case .slack: return "Slack"
        case .whatsapp: return "WhatsApp"
        case .signal: return "Signal"
        case .email: return "Email"
        }
    }

    public var symbol: String {
        switch self {
        case .telegram: return "paperplane"
        case .discord: return "message"
        case .slack: return "number"
        case .whatsapp: return "phone.bubble"
        case .signal: return "lock.bubble"
        case .email: return "envelope"
        }
    }

    /// The environment variable that carries this channel's credential.
    public var credentialEnv: String {
        switch self {
        case .telegram: return "TELEGRAM_BOT_TOKEN"
        case .discord: return "DISCORD_BOT_TOKEN"
        case .slack: return "SLACK_BOT_TOKEN"
        case .whatsapp: return "WHATSAPP_TOKEN"
        case .signal: return "SIGNAL_ACCOUNT"
        case .email: return "EMAIL_FROM"
        }
    }

    public var credentialHint: String {
        switch self {
        case .telegram: return "BotFather bot token; inbound webhook POSTs to /inbound/telegram."
        case .discord: return "Bot token with Send Messages; inbound webhook POSTs to /inbound/discord."
        case .slack: return "Bot token (chat:write); inbound Events payload POSTs to /inbound/slack."
        case .whatsapp: return "Cloud API token + WHATSAPP_PHONE_NUMBER_ID; inbound webhook POSTs to /inbound/whatsapp."
        case .signal: return "signal-cli account number (E.164); inbound envelope POSTs to /inbound/signal, replies go through signal-cli send."
        case .email: return "From address; inbound JSON POSTs to /inbound/email, replies go through local sendmail."
        }
    }
}

/// A normalized incoming chat message from any channel.
public struct ChannelMessage: Hashable, Sendable {
    public let kind: ChannelKind
    public let sender: String
    public let text: String
    public let replyTarget: String
    public let account: String

    public init(kind: ChannelKind, sender: String, text: String, replyTarget: String, account: String = "") {
        self.kind = kind
        self.sender = sender
        self.text = text
        self.replyTarget = replyTarget
        self.account = account
    }
}

public enum ChannelParseError: Error, LocalizedError, Sendable {
    case badPayload(String)

    public var errorDescription: String? {
        switch self {
        case .badPayload(let detail): return "Unrecognized \(detail) payload."
        }
    }
}

/// Turn a provider's webhook payload into a `ChannelMessage`. Returns nil when
/// the payload is not a user message (bot replies, edits, health checks).
public enum ChannelInbound {
    public static func parse(kind: ChannelKind, payload: Data) -> ChannelMessage? {
        guard let root = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else {
            return kind == .email ? parsePlainEmail(payload) : nil
        }
        switch kind {
        case .telegram: return parseTelegram(root)
        case .discord: return parseDiscord(root)
        case .slack: return parseSlack(root)
        case .whatsapp: return parseWhatsApp(root)
        case .signal: return parseSignal(root)
        case .email: return parseEmailJSON(root)
        }
    }

    private static func idString(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        if let i = value as? Int { return String(i) }
        return nil
    }

    private static func parseTelegram(_ root: [String: Any]) -> ChannelMessage? {
        let message = (root["message"] as? [String: Any])
            ?? (root["edited_message"] as? [String: Any])
            ?? (root["channel_post"] as? [String: Any])
        guard let message else { return nil }
        let chat = message["chat"] as? [String: Any]
        let from = message["from"] as? [String: Any]
        guard let target = idString(chat?["id"]) else { return nil }
        let text = (message["text"] as? String) ?? (message["caption"] as? String) ?? ""
        guard !text.isEmpty else { return nil }
        let sender = (from?["first_name"] as? String)
            ?? (from?["username"] as? String)
            ?? (chat?["title"] as? String)
            ?? "telegram"
        return ChannelMessage(kind: .telegram, sender: sender, text: text, replyTarget: target)
    }

    private static func parseDiscord(_ root: [String: Any]) -> ChannelMessage? {
        let author = root["author"] as? [String: Any]
        if author?["bot"] as? Bool == true { return nil }
        guard let content = root["content"] as? String, !content.isEmpty else { return nil }
        guard let channel = idString(root["channel_id"]) else { return nil }
        let sender = (author?["username"] as? String) ?? "discord"
        return ChannelMessage(kind: .discord, sender: sender, text: content, replyTarget: channel)
    }

    private static func parseSlack(_ root: [String: Any]) -> ChannelMessage? {
        if root["challenge"] != nil { return nil } // URL verification handshake
        let event = root["event"] as? [String: Any] ?? root
        if event["bot_id"] != nil { return nil }
        if let subtype = event["subtype"] as? String, subtype != "message" { return nil }
        guard let text = event["text"] as? String, !text.isEmpty else { return nil }
        guard let channel = event["channel"] as? String else { return nil }
        let sender = (event["user"] as? String) ?? (event["username"] as? String) ?? "slack"
        return ChannelMessage(kind: .slack, sender: sender, text: text, replyTarget: channel)
    }

    private static func parseWhatsApp(_ root: [String: Any]) -> ChannelMessage? {
        let entries = root["entry"] as? [[String: Any]] ?? []
        for entry in entries {
            let changes = entry["changes"] as? [[String: Any]] ?? []
            for change in changes {
                let value = change["value"] as? [String: Any] ?? [:]
                let messages = value["messages"] as? [[String: Any]] ?? []
                guard let message = messages.first else { continue }
                let from = message["from"] as? String ?? ""
                guard !from.isEmpty else { continue }
                let textDict = message["text"] as? [String: Any]
                let text = (textDict?["body"] as? String)
                    ?? (message["button"] as? [String: Any])?["text"] as? String
                    ?? ""
                guard !text.isEmpty else { continue }
                let contacts = value["contacts"] as? [[String: Any]] ?? []
                let sender = (contacts.first?["profile"] as? [String: Any])?["name"] as? String ?? from
                let phoneID = (value["metadata"] as? [String: Any])?["phone_number_id"] as? String ?? ""
                return ChannelMessage(kind: .whatsapp, sender: sender, text: text,
                                      replyTarget: from, account: phoneID)
            }
        }
        return nil
    }

    private static func parseSignal(_ root: [String: Any]) -> ChannelMessage? {
        let envelope = root["envelope"] as? [String: Any] ?? root
        let data = envelope["dataMessage"] as? [String: Any]
        guard let text = data?["message"] as? String, !text.isEmpty else { return nil }
        guard let source = envelope["source"] as? String else { return nil }
        let sender = (envelope["sourceName"] as? String) ?? source
        return ChannelMessage(kind: .signal, sender: sender, text: text, replyTarget: source)
    }

    private static func parseEmailJSON(_ root: [String: Any]) -> ChannelMessage? {
        guard let from = root["from"] as? String, !from.isEmpty else { return nil }
        let text = (root["text"] as? String) ?? (root["body"] as? String) ?? ""
        guard !text.isEmpty else { return nil }
        let subject = root["subject"] as? String ?? ""
        return ChannelMessage(kind: .email, sender: from, text: text, replyTarget: from, account: subject)
    }

    /// A raw RFC 822 message (headers then a blank line then the body).
    private static func parsePlainEmail(_ payload: Data) -> ChannelMessage? {
        guard let raw = String(data: payload, encoding: .utf8) else { return nil }
        let parts = raw.components(separatedBy: "\n\n")
        guard parts.count >= 2 else { return nil }
        let headerBlock = parts[0]
        let body = parts.dropFirst().joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        var from = ""
        var subject = ""
        for line in headerBlock.components(separatedBy: "\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("from:") { from = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
            if lower.hasPrefix("subject:") { subject = String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces) }
        }
        guard !from.isEmpty else { return nil }
        return ChannelMessage(kind: .email, sender: from, text: body, replyTarget: from, account: subject)
    }
}

/// The request or command that delivers a reply to the channel.
public struct ChannelOutbound: Hashable, Sendable {
    public enum Transport: Hashable, Sendable {
        case http(method: String, url: String, headers: [String: String], body: String)
        case cli(executable: String, arguments: [String], stdin: String?)
    }

    public let kind: ChannelKind
    public let transport: Transport
    public let missing: [String]

    public var ready: Bool { missing.isEmpty }
    public var summary: String {
        switch transport {
        case .http(let method, let url, _, _):
            return "\(method) \(url)"
        case .cli(let exe, let args, _):
            return ([exe] + args).joined(separator: " ")
        }
    }
}

/// Builds the outbound request for each channel from a reply. Credentials come
/// from the environment only; nothing is stored in the repo or shown.
public enum ChannelOutboundBuilder {

    public static func reply(kind: ChannelKind, to message: ChannelMessage, text: String,
                             credentials: [String: String]) -> ChannelOutbound {
        switch kind {
        case .telegram:
            let token = credentials["TELEGRAM_BOT_TOKEN"] ?? ""
            let body = jsonString(["chat_id": message.replyTarget, "text": text])
            return ChannelOutbound(
                kind: kind,
                transport: .http(method: "POST",
                                 url: "https://api.telegram.org/bot\(token)/sendMessage",
                                 headers: ["Content-Type": "application/json"],
                                 body: body),
                missing: token.isEmpty ? ["TELEGRAM_BOT_TOKEN"] : [])
        case .discord:
            let token = credentials["DISCORD_BOT_TOKEN"] ?? ""
            let body = jsonString(["content": text])
            return ChannelOutbound(
                kind: kind,
                transport: .http(method: "POST",
                                 url: "https://discord.com/api/v10/channels/\(message.replyTarget)/messages",
                                 headers: ["Content-Type": "application/json",
                                           "Authorization": "Bot \(token)"],
                                 body: body),
                missing: token.isEmpty ? ["DISCORD_BOT_TOKEN"] : [])
        case .slack:
            let token = credentials["SLACK_BOT_TOKEN"] ?? ""
            let body = jsonString(["channel": message.replyTarget, "text": text])
            return ChannelOutbound(
                kind: kind,
                transport: .http(method: "POST",
                                 url: "https://slack.com/api/chat.postMessage",
                                 headers: ["Content-Type": "application/json",
                                           "Authorization": "Bearer \(token)"],
                                 body: body),
                missing: token.isEmpty ? ["SLACK_BOT_TOKEN"] : [])
        case .whatsapp:
            let token = credentials["WHATSAPP_TOKEN"] ?? ""
            let phoneID = credentials["WHATSAPP_PHONE_NUMBER_ID"] ?? message.account
            var missing: [String] = []
            if token.isEmpty { missing.append("WHATSAPP_TOKEN") }
            if phoneID.isEmpty { missing.append("WHATSAPP_PHONE_NUMBER_ID") }
            let body = jsonString([
                "messaging_product": "whatsapp",
                "to": message.replyTarget,
                "type": "text",
                "text": ["body": text],
            ])
            return ChannelOutbound(
                kind: kind,
                transport: .http(method: "POST",
                                 url: "https://graph.facebook.com/v21.0/\(phoneID)/messages",
                                 headers: ["Content-Type": "application/json",
                                           "Authorization": "Bearer \(token)"],
                                 body: body),
                missing: missing)
        case .signal:
            let account = credentials["SIGNAL_ACCOUNT"] ?? ""
            let cli = credentials["SIGNAL_CLI"] ?? "signal-cli"
            return ChannelOutbound(
                kind: kind,
                transport: .cli(executable: cli,
                                arguments: ["-u", account, "send", message.replyTarget, "-m", text],
                                stdin: nil),
                missing: account.isEmpty ? ["SIGNAL_ACCOUNT"] : [])
        case .email:
            let from = credentials["EMAIL_FROM"] ?? ""
            let subject = message.account.isEmpty ? "Artery reply" : "Re: \(message.account)"
            let raw = "From: \(from)\nTo: \(message.replyTarget)\nSubject: \(subject)\n\n\(text)\n"
            return ChannelOutbound(
                kind: kind,
                transport: .cli(executable: "/usr/sbin/sendmail", arguments: ["-t"], stdin: raw),
                missing: from.isEmpty ? ["EMAIL_FROM"] : [])
        }
    }

    private static func jsonString(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

/// A tiny localhost-only HTTP server for the inbound webhooks. No external
/// listener, no TLS: it is a loopback bridge the app (or a tunnel in front of
/// it) posts to.
public final class LocalWebhookServer: @unchecked Sendable {
    public struct Request: Sendable {
        public let method: String
        public let path: String
        public let body: Data
    }

    public typealias Handler = @Sendable (Request) async -> (status: Int, body: String)

    private let queue = DispatchQueue(label: "artery.webhook")
    private let handler: Handler
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    public init(handler: @escaping Handler) {
        self.handler = handler
    }

    /// Start on `port` (0 picks a free one) bound to 127.0.0.1. Returns the port.
    public func start(port: UInt16 = 0) throws -> UInt16 {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1",
                                                           port: NWEndpoint.Port(rawValue: port) ?? .any)
        let listener = try NWListener(using: params)
        let ready = DispatchSemaphore(value: 0)
        var assigned: UInt16 = 0
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                assigned = listener.port?.rawValue ?? 0
                ready.signal()
            case .failed, .cancelled:
                ready.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 5)
        guard assigned != 0 else {
            listener.cancel()
            throw ChannelParseError.badPayload("webhook server did not start")
        }
        self.listener = listener
        return assigned
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        queue.sync {
            for (_, c) in connections { c.cancel() }
            connections.removeAll()
        }
    }

    private func accept(_ connection: NWConnection) {
        let key = ObjectIdentifier(connection)
        queue.async { self.connections[key] = connection }
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }
            if let headerRange = buf.range(of: Data("\r\n\r\n".utf8)) {
                let headerData = buf.subdata(in: buf.startIndex..<headerRange.lowerBound)
                let headerText = String(decoding: headerData, as: UTF8.self)
                let contentLength = self.contentLength(headerText)
                let bodyStart = headerRange.upperBound
                let bodySoFar = buf.count - bodyStart
                if bodySoFar < contentLength && !isComplete {
                    self.receive(connection, buffer: buf)
                    return
                }
                let body = buf.subdata(in: bodyStart..<min(buf.endIndex, bodyStart + contentLength))
                let request = self.parseRequest(headerText, body: body)
                Task {
                    let (status, bodyText) = await self.handler(request)
                    self.respond(connection, status: status, body: bodyText)
                }
                return
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: buf)
        }
    }

    private func contentLength(_ header: String) -> Int {
        for line in header.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                return Int(line.dropFirst(15).trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        return 0
    }

    private func parseRequest(_ header: String, body: Data) -> Request {
        let lines = header.components(separatedBy: "\r\n")
        let first = lines.first?.components(separatedBy: " ") ?? []
        let method = first.count > 0 ? first[0] : "GET"
        let path = first.count > 1 ? first[1] : "/"
        return Request(method: method, path: path, body: body)
    }

    private func respond(_ connection: NWConnection, status: Int, body: String) {
        let reason = status == 200 ? "OK" : status == 204 ? "No Content" : "Error"
        let payload = Data(body.utf8)
        let head = "HTTP/1.1 \(status) \(reason)\r\n"
            + "Content-Type: application/json\r\n"
            + "Content-Length: \(payload.count)\r\n"
            + "Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(payload)
        connection.send(content: out, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

/// The Channel gateway: routes `POST /inbound/<channel>` payloads through the
/// channel parser to a reply handler and (when the credential is present)
/// sends the reply back out. `GET /health` reports what is wired.
public final class ChannelGateway: @unchecked Sendable {
    public typealias ReplyHandler = @Sendable (ChannelMessage) async -> String

    public private(set) var port: UInt16 = 0
    private let credentials: @Sendable () -> [String: String]
    public let reply: ReplyHandler
    public var onEvent: (@Sendable (String) -> Void)?
    private var router: LocalWebhookServer?

    public init(credentials: @escaping @Sendable () -> [String: String] = { ProcessInfo.processInfo.environment },
                reply: @escaping ReplyHandler) {
        self.credentials = credentials
        self.reply = reply
    }

    /// Start and route. Kept separate from `init` so the closure can capture self.
    public func start() throws -> UInt16 {
        let router = LocalWebhookServer { [weak self] request in
            guard let self else { return (500, "{\"ok\":false}") }
            return await self.route(request)
        }
        self.router = router
        let p = try router.start(port: 0)
        port = p
        return p
    }

    public func stop() {
        router?.stop()
        router = nil
        port = 0
    }

    private func route(_ request: LocalWebhookServer.Request) async -> (status: Int, body: String) {
        if request.method == "GET", request.path == "/health" {
            let channels = ChannelKind.allCases.map { kind -> [String: Any] in
                let hasCredential = !(credentials()[kind.credentialEnv] ?? "").isEmpty
                return ["channel": kind.rawValue, "credential": hasCredential]
            }
            return (200, json(["ok": true, "port": Int(port), "channels": channels]))
        }
        let prefix = "/inbound/"
        guard request.method == "POST", request.path.hasPrefix(prefix) else {
            return (404, json(["ok": false, "error": "POST /inbound/<channel> or GET /health"]))
        }
        let name = String(request.path.dropFirst(prefix.count)).split(separator: "?").first.map(String.init) ?? ""
        guard let kind = ChannelKind(rawValue: name) else {
            return (400, json(["ok": false, "error": "unknown channel \(name)"]))
        }
        guard let message = ChannelInbound.parse(kind: kind, payload: request.body) else {
            return (204, "")
        }
        let answer = await reply(message)
        let outbound = ChannelOutboundBuilder.reply(kind: kind, to: message, text: answer, credentials: credentials())
        var delivery = "not attempted"
        if outbound.ready {
            delivery = await Self.send(outbound)
        } else {
            delivery = "needs credential: " + outbound.missing.joined(separator: ", ")
        }
        onEvent?("\(kind.title) · \(message.sender) · \(delivery)")
        return (200, json(["ok": true, "channel": kind.rawValue, "reply": answer, "delivery": delivery]))
    }

    /// Deliver one outbound reply and report what happened.
    public static func send(_ outbound: ChannelOutbound) async -> String {
        switch outbound.transport {
        case .http(let method, let url, let headers, let body):
            guard let target = URL(string: url) else { return "bad URL" }
            var req = URLRequest(url: target)
            req.httpMethod = method
            req.timeoutInterval = 20
            if let data = body.data(using: .utf8) { req.httpBody = data }
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
            do {
                let outcome = try await RetryingHTTP.send(req, policy: RetryPolicy(maxAttempts: 3, baseDelay: 0.5, maxDelay: 8),
                                                          transport: RetryingHTTP.urlSessionTransport())
                let code = outcome.status
                return code >= 200 && code < 300 ? "sent (HTTP \(code))" : "failed (HTTP \(code))"
            } catch {
                return "failed: \(error.localizedDescription)"
            }
        case .cli(let executable, let arguments, let stdin):
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            let inPipe = Pipe()
            let outPipe = Pipe()
            process.standardInput = inPipe
            process.standardOutput = outPipe
            process.standardError = outPipe
            do {
                try process.run()
            } catch {
                return "failed: \(error.localizedDescription)"
            }
            if let stdin, let data = stdin.data(using: .utf8) {
                try? inPipe.fileHandleForWriting.write(contentsOf: data)
            }
            try? inPipe.fileHandleForWriting.close()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? "sent" : "failed (exit \(process.terminationStatus))"
        }
    }

    private func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}
