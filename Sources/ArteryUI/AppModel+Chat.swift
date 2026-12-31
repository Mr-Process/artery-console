// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public extension AppModel {

    // MARK: Sessions on disk

    func loadChatSessions() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: paths.sessionsDirectory) else { return }
        var out: [ChatSessionFile] = []
        for name in files where name.hasSuffix(".jsonl") {
            let path = paths.sessionsDirectory + "/" + name
            let entries = Self.readSessionEntries(path)
            let firstUser = entries.first(where: { $0.role == "user" })?.content ?? name
            out.append(ChatSessionFile(
                path: path,
                title: String(firstUser.prefix(120)),
                entries: entries.count,
                updatedAt: fileDate(path),
                promptCount: entries.filter { $0.role == "user" }.count
            ))
        }
        out.sort { $0.updatedAt > $1.updatedAt }
        chatSessionFiles = out
    }

    struct SessionEntry {
        var role: String
        var content: String
    }

    static func readSessionEntries(_ path: String) -> [SessionEntry] {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        var out: [SessionEntry] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            guard let data = raw.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let role = obj["role"] as? String ?? "assistant"
            let content = obj["content"] as? String ?? ""
            out.append(SessionEntry(role: role, content: content))
        }
        return out
    }

    func loadMemory() {
        guard !chatSessionPath.isEmpty else { memoryText = ""; return }
        memoryText = (try? String(contentsOfFile: chatSessionPath + ".facts", encoding: .utf8)) ?? ""
    }

    func saveMemory() {
        guard !chatSessionPath.isEmpty else { return }
        try? memoryText.write(toFile: chatSessionPath + ".facts", atomically: true, encoding: .utf8)
        log("memory", "Facts saved for \(URL(fileURLWithPath: chatSessionPath).lastPathComponent).", level: "ok")
    }

    // MARK: Chat

    /// Start a fresh chat session file. The file name carries the time so the
    /// Sessions list stays ordered.
    func newChatSession() {
        ensureDirectories()
        let path = paths.sessionsDirectory + "/chat-\(Self.stamp()).jsonl"
        FileManager.default.createFile(atPath: path, contents: Data(), attributes: nil)
        chatSessionPath = path
        chatSelectedSession = path
        chatMessages = []
        memoryText = ""
        loadChatSessions()
    }

    func openChatSession(path: String) {
        chatSessionPath = path
        chatSelectedSession = path
        chatMessages = Self.readSessionEntries(path).map {
            ChatMessage(role: $0.role, text: $0.content, date: fileDate(path))
        }
        loadMemory()
    }

    /// One chat turn through trail's session memory: `trail session FILE PROMPT ENDPOINT MODEL`.
    func sendChat() {
        let text = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !chatRunning else { return }
        if chatSessionPath.isEmpty { newChatSession() }
        let model = config.defaultModel
        guard !model.isEmpty else {
            log("chat", "Pick a model first.", level: "error")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: paths.trail) else {
            log("chat", "trail binary not found at \(paths.trail).", level: "error")
            return
        }
        chatInput = ""
        chatMessages.append(ChatMessage(role: "user", text: text, date: Date()))
        chatRunning = true
        let args = ["session", chatSessionPath, text, paths.chatEndpoint, model]
        let path = chatSessionPath
        let trail = paths.trail
        Task {
            let result = await ProcessRunner.run(executable: trail, arguments: args, timeout: 300)
            self.chatRunning = false
            if result.exitCode == 0 {
                var answer = ""
                for line in result.stdout.split(whereSeparator: \.isNewline) {
                    let s = String(line)
                    if s.hasPrefix("session:") { continue }
                    answer += (answer.isEmpty ? "" : "\n") + s
                }
                let clean = answer.trimmingCharacters(in: .whitespacesAndNewlines)
                self.chatMessages.append(ChatMessage(role: "assistant", text: clean.isEmpty ? "(no answer)" : clean, date: Date()))
                self.log("chat", "Turn complete · \(String(format: "%.1f", result.duration))s · \(model)")
            } else {
                let err = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                let cls = ExitCodeMap.classify(result.exitCode)
                let retry = cls.retryable ? " — retryable" : ""
                self.chatMessages.append(ChatMessage(role: "note", text: "trail session failed (\(cls.label)\(retry)): \(err.isEmpty ? "exit \(result.exitCode)" : String(err.prefix(300)))", date: Date()))
                self.log("chat", "trail session failed · \(cls.label)\(retry)", level: "error")
            }
            self.loadChatSessions()
            _ = path
            self.loadMemory()
        }
    }
}
