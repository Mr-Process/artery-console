// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import XCTest
@testable import ArteryCore

final class HermesGapTests: XCTestCase {

    // MARK: Skills loader

    func testSkillParserReadsFrontmatterAndBody() throws {
        let md = """
        ---
        name: nano-pdf
        description: "Edit text in existing PDFs via natural-language prompts."
        requires:
          bins: [uv, pip]
        ---

        # nano-pdf

        Edit PDFs using natural-language instructions.
        """
        let skill = try XCTUnwrap(SkillLoader.parse(markdown: md, fallbackName: "nano-pdf", path: "/tmp/nano-pdf/SKILL.md"))
        XCTAssertEqual(skill.name, "nano-pdf")
        XCTAssertEqual(skill.description, "Edit text in existing PDFs via natural-language prompts.")
        XCTAssertEqual(skill.requiresBins, ["uv", "pip"])
        XCTAssertTrue(skill.body.contains("Edit PDFs using natural-language instructions."))
        XCTAssertFalse(skill.body.contains("description:"))
    }

    func testSkillLoaderLoadsDirectoryAndSearches() throws {
        let dir = NSTemporaryDirectory() + "artery-skills-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: dir + "/alpha", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: dir + "/beta", withIntermediateDirectories: true)
        try "---\nname: alpha\ndescription: First skill\n---\n\nAlpha body.\n"
            .write(toFile: dir + "/alpha/SKILL.md", atomically: true, encoding: .utf8)
        try "---\nname: beta\ndescription: Second skill\n---\n\nBeta body about spreadsheets.\n"
            .write(toFile: dir + "/beta/SKILL.md", atomically: true, encoding: .utf8)
        // A directory without SKILL.md is skipped, not an error.
        try FileManager.default.createDirectory(atPath: dir + "/empty", withIntermediateDirectories: true)

        let skills = SkillLoader.load(directory: dir)
        XCTAssertEqual(skills.map(\.name), ["alpha", "beta"])
        XCTAssertEqual(SkillLoader.search(skills, query: "spreadsheet").map(\.name), ["beta"])
        XCTAssertEqual(SkillLoader.search(skills, query: "").count, 2)
        XCTAssertTrue(SkillLoader.prompt(for: skills[0]).contains("Alpha body."))
        XCTAssertEqual(skills[0].requiresLabel, "No binaries required")
    }

    func testSkillLoaderReadsInstalledSkillsWhenPresent() {
        let dir = SkillLoader.defaultDirectory()
        guard FileManager.default.fileExists(atPath: dir) else {
            return // optional: only runs where the user has skills installed
        }
        let skills = SkillLoader.load(directory: dir)
        XCTAssertGreaterThan(skills.count, 0, "expected SKILL.md files under \(dir)")
        for skill in skills.prefix(5) {
            XCTAssertFalse(skill.name.isEmpty)
            XCTAssertFalse(skill.description.isEmpty)
        }
    }

    // MARK: MCP client

    private static let mockServer = """
    import sys, json
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        msg = json.loads(line)
        method = msg.get("method", "")
        if "id" not in msg:
            continue
        if method == "initialize":
            resp = {"jsonrpc": "2.0", "id": msg["id"], "result": {"protocolVersion": "2025-06-18",
                    "capabilities": {"tools": {}}, "serverInfo": {"name": "mock-mcp", "version": "0.0.1"}}}
        elif method == "tools/list":
            resp = {"jsonrpc": "2.0", "id": msg["id"], "result": {"tools": [
                {"name": "echo", "description": "Echo text",
                 "inputSchema": {"type": "object", "properties": {"text": {"type": "string"}}}}]}}
        elif method == "tools/call":
            args = msg.get("params", {}).get("arguments", {})
            if msg.get("params", {}).get("name") == "boom":
                resp = {"jsonrpc": "2.0", "id": msg["id"], "result": {
                    "content": [{"type": "text", "text": "kaboom"}], "isError": True}}
            else:
                resp = {"jsonrpc": "2.0", "id": msg["id"], "result": {
                    "content": [{"type": "text", "text": "echo: " + str(args.get("text", ""))}]}}
        else:
            resp = {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": "method not found"}}
        sys.stdout.write(json.dumps(resp) + "\\n")
        sys.stdout.flush()
    """

    func testMCPClientListsAndCallsTools() async throws {
        let python = try XCTUnwrap(SandboxPlanner.findExecutable("python3") ?? SandboxPlanner.findExecutable("python"))
        let script = NSTemporaryDirectory() + "artery-mcp-mock-\(UUID().uuidString).py"
        try Self.mockServer.write(toFile: script, atomically: true, encoding: .utf8)

        let client = MCPClient(config: MCPServerConfig(name: "mock", command: python, args: [script]))
        try client.start()
        defer { client.stop() }

        let serverName = try await client.initialize()
        XCTAssertEqual(serverName, "mock-mcp")

        let tools = try await client.listTools()
        XCTAssertEqual(tools.map(\.name), ["echo"])
        XCTAssertTrue(tools[0].inputSchema.contains("properties"))

        let result = try await client.callTool(name: "echo", argumentsJSON: "{\"text\":\"hi\"}")
        XCTAssertEqual(result.text, "echo: hi")
        XCTAssertFalse(result.isError)

        let failed = try await client.callTool(name: "boom", argumentsJSON: "{}")
        XCTAssertTrue(failed.isError)
        XCTAssertEqual(failed.text, "kaboom")
    }

    func testMCPClientRejectsNonObjectArguments() async throws {
        let python = try XCTUnwrap(SandboxPlanner.findExecutable("python3") ?? SandboxPlanner.findExecutable("python"))
        let script = NSTemporaryDirectory() + "artery-mcp-mock-\(UUID().uuidString).py"
        try Self.mockServer.write(toFile: script, atomically: true, encoding: .utf8)
        let client = MCPClient(config: MCPServerConfig(name: "mock", command: python, args: [script]))
        try client.start()
        defer { client.stop() }
        _ = try await client.initialize()
        do {
            _ = try await client.callTool(name: "echo", argumentsJSON: "[1,2]")
            XCTFail("array arguments should be rejected")
        } catch is MCPError {
            // expected
        }
    }

    func testMCPServerStoreRoundTripAndParseLine() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory() + "artery-mcp-\(UUID().uuidString).json")
        let cfg = try XCTUnwrap(MCPServerStore.parseLine(name: "fs", line: "npx -y @modelcontextprotocol/server-filesystem /tmp"))
        XCTAssertEqual(cfg.command, "npx")
        XCTAssertEqual(cfg.args, ["-y", "@modelcontextprotocol/server-filesystem", "/tmp"])
        MCPServerStore.save([cfg], to: url)
        let loaded = MCPServerStore.load(from: url)
        XCTAssertEqual(loaded, [cfg])
    }

    // MARK: Channels

    func testChannelInboundParsers() {
        let telegram = #"{"message":{"chat":{"id":12345,"type":"private"},"from":{"first_name":"Ann"},"text":"hello"}}"#
        let tg = ChannelInbound.parse(kind: .telegram, payload: Data(telegram.utf8))
        XCTAssertEqual(tg?.replyTarget, "12345")
        XCTAssertEqual(tg?.text, "hello")
        XCTAssertEqual(tg?.sender, "Ann")

        let discord = #"{"content":"hi there","channel_id":"999","author":{"username":"ann","bot":false}}"#
        let dc = ChannelInbound.parse(kind: .discord, payload: Data(discord.utf8))
        XCTAssertEqual(dc?.replyTarget, "999")
        XCTAssertEqual(dc?.sender, "ann")
        // A bot's own message is ignored.
        let discordBot = #"{"content":"hi","channel_id":"999","author":{"username":"bot","bot":true}}"#
        XCTAssertNil(ChannelInbound.parse(kind: .discord, payload: Data(discordBot.utf8)))

        let slack = #"{"event":{"type":"message","text":"hello slack","user":"U1","channel":"C1"}}"#
        let sl = ChannelInbound.parse(kind: .slack, payload: Data(slack.utf8))
        XCTAssertEqual(sl?.replyTarget, "C1")
        XCTAssertNil(ChannelInbound.parse(kind: .slack, payload: Data(#"{"challenge":"abc"}"#.utf8)))

        let whatsapp = #"{"entry":[{"changes":[{"value":{"metadata":{"phone_number_id":"PN1"},"contacts":[{"profile":{"name":"Ann"}}],"messages":[{"from":"15551234","text":{"body":"wa hello"}}]}}]}]}"#
        let wa = ChannelInbound.parse(kind: .whatsapp, payload: Data(whatsapp.utf8))
        XCTAssertEqual(wa?.replyTarget, "15551234")
        XCTAssertEqual(wa?.account, "PN1")
        XCTAssertEqual(wa?.text, "wa hello")

        let signal = #"{"envelope":{"source":"+15551234","sourceName":"Ann","dataMessage":{"message":"sig hello"}}}"#
        let sg = ChannelInbound.parse(kind: .signal, payload: Data(signal.utf8))
        XCTAssertEqual(sg?.replyTarget, "+15551234")
        XCTAssertEqual(sg?.text, "sig hello")

        let email = #"{"from":"ann@example.com","subject":"Question","text":"mail hello"}"#
        let em = ChannelInbound.parse(kind: .email, payload: Data(email.utf8))
        XCTAssertEqual(em?.replyTarget, "ann@example.com")
        XCTAssertEqual(em?.account, "Question")

        let rawEmail = "From: ann@example.com\nSubject: Hi\n\nmail body\n"
        XCTAssertEqual(ChannelInbound.parse(kind: .email, payload: Data(rawEmail.utf8))?.text, "mail body")
    }

    func testChannelOutboundBuilders() {
        let tg = ChannelOutboundBuilder.reply(kind: .telegram,
            to: ChannelMessage(kind: .telegram, sender: "a", text: "x", replyTarget: "42"),
            text: "reply", credentials: ["TELEGRAM_BOT_TOKEN": "T"])
        XCTAssertTrue(tg.ready)
        guard case .http(let method, let url, _, let body) = tg.transport else { return XCTFail("telegram should be HTTP") }
        XCTAssertEqual(method, "POST")
        XCTAssertEqual(url, "https://api.telegram.org/botT/sendMessage")
        XCTAssertTrue(body.contains("\"chat_id\":\"42\""))

        let dc = ChannelOutboundBuilder.reply(kind: .discord,
            to: ChannelMessage(kind: .discord, sender: "a", text: "x", replyTarget: "999"),
            text: "reply", credentials: ["DISCORD_BOT_TOKEN": "D"])
        guard case .http(_, let dcURL, let dcHeaders, _) = dc.transport else { return XCTFail() }
        XCTAssertEqual(dcURL, "https://discord.com/api/v10/channels/999/messages")
        XCTAssertEqual(dcHeaders["Authorization"], "Bot D")

        let sl = ChannelOutboundBuilder.reply(kind: .slack,
            to: ChannelMessage(kind: .slack, sender: "a", text: "x", replyTarget: "C1"),
            text: "reply", credentials: ["SLACK_BOT_TOKEN": "S"])
        guard case .http(_, let slURL, let slHeaders, _) = sl.transport else { return XCTFail() }
        XCTAssertEqual(slURL, "https://slack.com/api/chat.postMessage")
        XCTAssertEqual(slHeaders["Authorization"], "Bearer S")

        let wa = ChannelOutboundBuilder.reply(kind: .whatsapp,
            to: ChannelMessage(kind: .whatsapp, sender: "a", text: "x", replyTarget: "1555", account: "PN1"),
            text: "reply", credentials: ["WHATSAPP_TOKEN": "W"])
        guard case .http(_, let waURL, _, _) = wa.transport else { return XCTFail() }
        XCTAssertEqual(waURL, "https://graph.facebook.com/v21.0/PN1/messages")
        XCTAssertTrue(wa.ready)

        let missing = ChannelOutboundBuilder.reply(kind: .telegram,
            to: ChannelMessage(kind: .telegram, sender: "a", text: "x", replyTarget: "42"),
            text: "reply", credentials: [:])
        XCTAssertEqual(missing.missing, ["TELEGRAM_BOT_TOKEN"])
        XCTAssertFalse(missing.ready)

        let sig = ChannelOutboundBuilder.reply(kind: .signal,
            to: ChannelMessage(kind: .signal, sender: "a", text: "x", replyTarget: "+1555"),
            text: "reply", credentials: ["SIGNAL_ACCOUNT": "+1000"])
        guard case .cli(let exe, let args, _) = sig.transport else { return XCTFail() }
        XCTAssertEqual(exe, "signal-cli")
        XCTAssertEqual(args, ["-u", "+1000", "send", "+1555", "-m", "reply"])

        let mail = ChannelOutboundBuilder.reply(kind: .email,
            to: ChannelMessage(kind: .email, sender: "a", text: "x", replyTarget: "ann@example.com", account: "Hi"),
            text: "reply", credentials: ["EMAIL_FROM": "bot@example.com"])
        guard case .cli(let mailExe, _, let stdin) = mail.transport else { return XCTFail() }
        XCTAssertEqual(mailExe, "/usr/sbin/sendmail")
        XCTAssertTrue(stdin?.contains("Subject: Re: Hi") ?? false)
    }

    func testChannelGatewayRoutesInboundOverLoopback() async throws {
        final class Box: @unchecked Sendable {
            var received: [ChannelMessage] = []
            let lock = NSLock()
            func add(_ m: ChannelMessage) { lock.lock(); received.append(m); lock.unlock() }
        }
        let box = Box()
        // No credentials: the reply is returned in the HTTP response (local bridge),
        // and outbound delivery reports which credential is missing.
        let gateway = ChannelGateway(credentials: { [:] }) { message in
            box.add(message)
            return "echo: \(message.text)"
        }
        let port = try gateway.start()
        defer { gateway.stop() }
        XCTAssertGreaterThan(port, 0)

        let base = "http://127.0.0.1:\(port)"
        let (healthData, _) = try await URLSession.shared.data(from: URL(string: base + "/health")!)
        let health = String(decoding: healthData, as: UTF8.self)
        XCTAssertTrue(health.contains("\"ok\":true"))
        XCTAssertTrue(health.contains("telegram"))

        var req = URLRequest(url: URL(string: base + "/inbound/telegram")!)
        req.httpMethod = "POST"
        req.httpBody = Data(#"{"message":{"chat":{"id":42},"from":{"first_name":"Ann"},"text":"ping"}}"#.utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let body = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(body.contains("echo: ping"), body)
        XCTAssertTrue(body.contains("needs credential"), body)
        XCTAssertEqual(box.received.count, 1)
        XCTAssertEqual(box.received.first?.sender, "Ann")
    }

    // MARK: Sandbox backends

    func testSandboxPlansForAllFourBackends() {
        let docker = SandboxPlanner.plan(backend: .docker, command: "echo hi", find: { _ in "/usr/local/bin/docker" })
        XCTAssertTrue(docker.ready)
        guard case .cli(let dExe, let dArgs, _, _) = docker.transport else { return XCTFail() }
        XCTAssertEqual(dExe, "/usr/local/bin/docker")
        XCTAssertEqual(Array(dArgs.prefix(5)), ["run", "--rm", "-i", "--network", "none"])
        XCTAssertEqual(dArgs.last, "echo hi")

        let dockerMissing = SandboxPlanner.plan(backend: .docker, command: "echo hi", find: { _ in nil })
        XCTAssertEqual(dockerMissing.missing, ["docker CLI"])

        let modal = SandboxPlanner.plan(backend: .modal, command: "echo hi",
                                        credentials: ["MODAL_TOKEN_ID": "id", "MODAL_TOKEN_SECRET": "s"],
                                        find: { _ in "/opt/homebrew/bin/modal" })
        XCTAssertTrue(modal.ready)
        guard case .cli(_, let mArgs, _, let files) = modal.transport else { return XCTFail() }
        XCTAssertEqual(mArgs.first, "run")
        XCTAssertTrue(files["artery-modal-sandbox.py"]?.contains("modal.App") ?? false)
        let missingModal = SandboxPlanner.plan(backend: .modal, command: "echo hi", find: { _ in nil })
        XCTAssertTrue(missingModal.missing.contains("modal CLI"))
        XCTAssertTrue(missingModal.missing.contains("MODAL_TOKEN_ID"))

        let daytona = SandboxPlanner.plan(backend: .daytona, command: "echo hi",
                                          credentials: ["DAYTONA_API_KEY": "k", "DAYTONA_SANDBOX_ID": "sb1"])
        XCTAssertTrue(daytona.ready)
        guard case .http(let method, let dURL, let dHeaders, let dBody) = daytona.transport else { return XCTFail() }
        XCTAssertEqual(method, "POST")
        XCTAssertEqual(dURL, "https://proxy.app.daytona.io/toolbox/sb1/process/execute")
        XCTAssertEqual(dHeaders["Authorization"], "Bearer k")
        XCTAssertTrue(dBody.contains("echo hi"))

        let vercel = SandboxPlanner.plan(backend: .vercel, command: "echo hi",
                                         credentials: ["VERCEL_TOKEN": "v", "VERCEL_SANDBOX_NAME": "sb"])
        XCTAssertTrue(vercel.ready)
        guard case .http(_, let vURL, let vHeaders, _) = vercel.transport else { return XCTFail() }
        XCTAssertEqual(vURL, "https://api.vercel.com/v3/sandboxes/sb/cmd")
        XCTAssertEqual(vHeaders["Authorization"], "Bearer v")

        let vercelMissing = SandboxPlanner.plan(backend: .vercel, command: "echo hi")
        XCTAssertEqual(vercelMissing.missing, ["VERCEL_TOKEN", "VERCEL_SANDBOX_NAME"])
    }

    func testSandboxMaterializesScriptAndRunsLocalCommand() async {
        let plan = SandboxPlanner.plan(backend: .modal, command: "echo hi",
                                       credentials: ["MODAL_TOKEN_ID": "id", "MODAL_TOKEN_SECRET": "s"],
                                       find: { _ in "/usr/bin/true" })
        let materialized = SandboxPlanner.materialize(plan)
        XCTAssertNotNil(materialized.tempDir)
        let scriptPath = try? XCTUnwrap(materialized.arguments.first(where: { $0.hasSuffix("artery-modal-sandbox.py") }))
        XCTAssertNotNil(scriptPath)
        if let scriptPath { XCTAssertTrue(FileManager.default.fileExists(atPath: scriptPath)) }

        // A local Docker-shaped plan that is "missing" reports rather than runs.
        let missing = SandboxPlanner.plan(backend: .docker, command: "echo hi", find: { _ in nil })
        let receipt = await SandboxPlanner.execute(missing)
        XCTAssertTrue(receipt.contains("Not ready"))
    }
}
