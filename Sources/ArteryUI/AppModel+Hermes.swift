// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

// MARK: - Skills, MCP client, sandbox backends and the local channel gateway

public extension AppModel {

    // MARK: Skills

    func loadSkills() {
        skills = SkillLoader.load(directory: skillsDirectory)
        if let id = selectedSkillID, !skills.contains(where: { $0.id == id }) {
            selectedSkillID = skills.first?.id
        }
        if selectedSkillID == nil { selectedSkillID = skills.first?.id }
        log("skills", "Loaded \(skills.count) skills from \(skillsDirectory).")
    }

    var filteredSkills: [Skill] {
        SkillLoader.search(skills, query: skillsQuery)
    }

    var selectedSkill: Skill? {
        guard let id = selectedSkillID else { return nil }
        return skills.first(where: { $0.id == id })
    }

    /// Put the selected skill's body into the chat box, then jump to Chat.
    func useSkillInChat(_ skill: Skill) {
        let prompt = SkillLoader.prompt(for: skill)
        chatInput = prompt.isEmpty ? skill.name : prompt
        section = .chat
        log("skills", "Loaded \(skill.name) into the chat prompt.", level: "ok")
    }

    // MARK: MCP client

    func loadMCPServers() {
        mcpServers = MCPServerStore.load(from: MCPServerStore.defaultURL())
        if mcpConnectedServer.isEmpty { mcpConnectedServer = mcpServers.first?.name ?? "" }
    }

    func addMCPServerFromDraft() {
        let name = mcpDraftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = mcpDraftCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let config = MCPServerStore.parseLine(name: name, line: line) else {
            mcpStatus = "Give the server a name and a command line."
            return
        }
        if let i = mcpServers.firstIndex(where: { $0.name == name }) {
            mcpServers[i] = config
        } else {
            mcpServers.append(config)
        }
        MCPServerStore.save(mcpServers, to: MCPServerStore.defaultURL())
        mcpDraftName = ""
        mcpDraftCommand = ""
        mcpConnectedServer = name
        mcpStatus = "Saved \(name). Connect to list its tools."
        log("mcp", "Saved server \(name).", level: "ok")
    }

    func removeMCPServer(_ name: String) {
        mcpServers.removeAll { $0.name == name }
        MCPServerStore.save(mcpServers, to: MCPServerStore.defaultURL())
        if mcpConnectedServer == name { mcpConnectedServer = mcpServers.first?.name ?? "" }
        if let client = mcpClient { client.stop(); mcpClient = nil }
        mcpTools = []
    }

    /// Spawn the selected server over stdio, handshake, and list its tools.
    func connectMCP() async {
        guard let config = mcpServers.first(where: { $0.name == mcpConnectedServer }) else {
            mcpStatus = "Pick a server first."
            return
        }
        mcpBusy = true
        defer { mcpBusy = false }
        if let old = mcpClient { old.stop() }
        let client = MCPClient(config: config)
        do {
            try client.start()
            let name = try await client.initialize()
            let tools = try await client.listTools()
            mcpClient = client
            mcpTools = tools
            mcpSelectedTool = tools.first?.name ?? ""
            mcpStatus = "Connected to \(name) · \(tools.count) tools"
            log("mcp", "Connected to \(config.name) · \(tools.count) tools", level: "ok")
        } catch {
            client.stop()
            mcpClient = nil
            mcpTools = []
            mcpStatus = error.localizedDescription
            log("mcp", "Connect failed: \(error.localizedDescription)", level: "error")
        }
    }

    func callMCPTool() async {
        guard let client = mcpClient, !mcpSelectedTool.isEmpty else {
            mcpResult = "Connect to a server and pick a tool first."
            return
        }
        mcpBusy = true
        defer { mcpBusy = false }
        do {
            let result = try await client.callTool(name: mcpSelectedTool, argumentsJSON: mcpArguments)
            mcpResult = result.text.isEmpty ? (result.isError ? "Tool returned an error." : "(empty)") : result.text
            if result.isError { mcpResult = "Error: " + mcpResult }
        } catch {
            mcpResult = error.localizedDescription
        }
    }

    // MARK: Sandbox backends

    func planSandbox() {
        let plan = SandboxPlanner.plan(backend: sandboxBackend, command: sandboxCommand, credentials: ProcessInfo.processInfo.environment)
        sandboxPlanSummary = plan.summary
        sandboxMissing = plan.missing
    }

    func runSandbox() async {
        planSandbox()
        sandboxBusy = true
        defer { sandboxBusy = false }
        let plan = SandboxPlanner.plan(backend: sandboxBackend, command: sandboxCommand, credentials: ProcessInfo.processInfo.environment)
        let receipt = await SandboxPlanner.execute(plan)
        sandboxResult = receipt
        log("sandbox", "\(sandboxBackend.title): \(receipt.prefix(120))", level: plan.ready ? "ok" : "error")
    }

    // MARK: Channel gateway

    /// Start the loopback webhook bridge. Each inbound message runs through
    /// trail's session memory for that sender; the reply returns locally and,
    /// when the channel's credential is in the environment, is sent back out.
    func startChannelGateway() {
        guard channelGateway == nil else { return }
        let trail = paths.trail
        let endpoint = paths.chatEndpoint
        let model = config.defaultModel
        let sessionsDir = paths.sessionsDirectory
        ensureDirectories()
        let reply: ChannelGateway.ReplyHandler = { message in
            guard !model.isEmpty, FileManager.default.isExecutableFile(atPath: trail) else {
                return "Artery has no model or trail binary configured."
            }
            let safe = message.sender.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
            let path = sessionsDir + "/channel-\(message.kind.rawValue)-\(safe).jsonl"
            if !FileManager.default.fileExists(atPath: path) {
                FileManager.default.createFile(atPath: path, contents: nil)
            }
            let result = await ProcessRunner.run(executable: trail,
                                                 arguments: ["session", path, message.text, endpoint, model],
                                                 timeout: 300)
            if result.exitCode == 0 {
                var answer: [String] = []
                for line in result.stdout.split(whereSeparator: \.isNewline) {
                    let s = String(line)
                    if s.hasPrefix("session:") { continue }
                    answer.append(s)
                }
                let text = answer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? "(no answer)" : text
            }
            return "trail failed (exit \(result.exitCode))"
        }
        let gateway = ChannelGateway(reply: reply)
        gateway.onEvent = { [weak self] line in
            Task { @MainActor in
                self?.channelGatewayLog.insert(line, at: 0)
                if (self?.channelGatewayLog.count ?? 0) > 60 { self?.channelGatewayLog.removeLast() }
            }
        }
        do {
            channelGatewayPort = try gateway.start()
            channelGateway = gateway
            log("channels", "Local gateway listening on 127.0.0.1:\(channelGatewayPort).", level: "ok")
        } catch {
            log("channels", "Gateway failed to start: \(error.localizedDescription)", level: "error")
        }
    }

    func stopChannelGateway() {
        channelGateway?.stop()
        channelGateway = nil
        channelGatewayPort = 0
        log("channels", "Local gateway stopped.")
    }

    /// The credential state per channel, for the Channels pane.
    var channelCredentialState: [(kind: ChannelKind, present: Bool)] {
        let env = ProcessInfo.processInfo.environment
        return ChannelKind.allCases.map { kind in
            (kind, !(env[kind.credentialEnv] ?? "").isEmpty)
        }
    }
}
