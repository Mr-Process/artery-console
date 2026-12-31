// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

// MARK: - Skills

public struct SkillsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Skills", "SKILL.md files from the skills directory. Pick one to load its instructions into Chat.", palette: p) {
                HStack(spacing: 8) {
                    Badge("\(model.skills.count) skills", color: p.accent)
                    GhostButton("Reload", symbol: "arrow.clockwise", palette: p) { model.loadSkills() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    InputBox("Search skills", text: $model.skillsQuery, padding: 8)
                    ScrollContainer {
                        VStack(alignment: .leading, spacing: 4) {
                            if model.filteredSkills.isEmpty {
                                Text("No skills found in \(model.skillsDirectory).")
                                    .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            ForEach(model.filteredSkills) { skill in
                                skillRow(skill)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(16)
                .frame(width: 300)
                Rectangle().fill(p.border).frame(width: 1)
                skillDetail
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func skillRow(_ skill: Skill) -> some View {
        let selected = model.selectedSkillID == skill.id
        return Button {
            model.selectedSkillID = skill.id
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(skill.name).font(ArteryFont.mono(12)).foregroundStyle(p.text).lineLimit(1)
                Text(skill.description).font(ArteryFont.body(10.5)).foregroundStyle(p.dim).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? p.accent.opacity(0.14) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var skillDetail: some View {
        if let skill = model.selectedSkill {
            ScrollContainer {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(skill.name).font(.system(size: 18, weight: .semibold))
                        Badge(skill.requiresBins.isEmpty ? "no binaries" : skill.requiresBins.joined(separator: " · "),
                              color: skill.requiresBins.isEmpty ? p.faint : p.warn)
                        Spacer()
                        PrimaryButton("Use in chat", symbol: "text.bubble", palette: p) {
                            model.useSkillInChat(skill)
                        }
                    }
                    Text(skill.description).font(ArteryFont.body(12.5)).foregroundStyle(p.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    Card(p, padding: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(skill.path).font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                                .textSelection(.enabled)
                            Rule(p.border)
                            Text(skill.body)
                                .font(ArteryFont.mono(11))
                                .foregroundStyle(p.text.opacity(0.9))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(20)
            }
        } else {
            EmptyPane("book", "No skill selected", "Run Reload to read SKILL.md files from the skills directory.", palette: p)
        }
    }
}

// MARK: - MCP client

public struct MCPView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("MCP", "Spawn a local MCP server over stdio, list its tools, and call one.", palette: p) {
                HStack(spacing: 8) {
                    if !model.mcpStatus.isEmpty {
                        Text(model.mcpStatus).font(ArteryFont.label(10)).foregroundStyle(p.dim).lineLimit(1)
                    }
                    GhostButton("List tools", symbol: "tray.and.arrow.down", palette: p, enabled: !model.mcpBusy) {
                        Task { await model.connectMCP() }
                    }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    serverSection
                    toolsSection
                    callSection
                }
                .padding(26)
            }
        }
        .onAppear { if model.mcpServers.isEmpty { model.loadMCPServers() } }
    }

    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Servers").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            if model.mcpServers.isEmpty {
                Card(p) {
                    Text("No MCP servers configured. Add a command below, for example: npx -y @modelcontextprotocol/server-filesystem /tmp")
                        .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(model.mcpServers) { server in
                HStack(spacing: 8) {
                    Button {
                        model.mcpConnectedServer = server.name
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: model.mcpConnectedServer == server.name ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(model.mcpConnectedServer == server.name ? p.accent : p.faint)
                            Text(server.name).font(ArteryFont.mono(12))
                            Text(([server.command] + server.args).joined(separator: " "))
                                .font(ArteryFont.mono(10.5)).foregroundStyle(p.faint).lineLimit(1)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    GhostButton("Remove", symbol: "minus.circle", palette: p) { model.removeMCPServer(server.name) }
                }
                .padding(10)
                .background(p.panel, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.border, lineWidth: 1))
            }
            HStack(spacing: 8) {
                InputBox("name", text: $model.mcpDraftName, padding: 8).frame(width: 150)
                InputBox("command args…", text: $model.mcpDraftCommand, padding: 8)
                GhostButton("Add server", symbol: "plus", palette: p) { model.addMCPServerFromDraft() }
            }
        }
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tools").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            if model.mcpTools.isEmpty {
                Text("Connect to a server to list its tools.")
                    .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
            } else {
                ForEach(model.mcpTools) { tool in
                    let selected = model.mcpSelectedTool == tool.name
                    Button {
                        model.mcpSelectedTool = tool.name
                        model.mcpArguments = tool.inputSchema
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(selected ? p.accent : p.faint)
                                .font(.system(size: 11))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.name).font(ArteryFont.mono(12)).foregroundStyle(p.text)
                                Text(tool.description).font(ArteryFont.body(11)).foregroundStyle(p.dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(p.panel, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? p.accent.opacity(0.5) : p.border, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var callSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Call").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            InputBox("arguments JSON", text: $model.mcpArguments, axis: .vertical, font: ArteryFont.mono(11), lines: 2...5, padding: 8)
            HStack {
                Text(model.mcpSelectedTool.isEmpty ? "Pick a tool" : model.mcpSelectedTool)
                    .font(ArteryFont.mono(11.5)).foregroundStyle(p.dim)
                Spacer()
                PrimaryButton("Call tool", symbol: "play.fill", palette: p, enabled: !model.mcpBusy && !model.mcpSelectedTool.isEmpty) {
                    Task { await model.callMCPTool() }
                }
            }
            if !model.mcpResult.isEmpty {
                Card(p, padding: 10) {
                    Text(model.mcpResult)
                        .font(ArteryFont.mono(11)).foregroundStyle(p.text)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Sandboxes

public struct SandboxesView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Sandboxes", "Run a command in Docker, Modal, Daytona or Vercel Sandbox. Each adapter shows the exact plan and what is missing.", palette: p) {
                HStack(spacing: 8) {
                    Badge(model.sandboxBackend.title, color: p.accent)
                    GhostButton("Plan", symbol: "list.bullet", palette: p) { model.planSandbox() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Backend").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], spacing: 10) {
                            ForEach(SandboxBackend.allCases) { backend in
                                backendCard(backend)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Command").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
                        InputBox("shell command", text: $model.sandboxCommand, axis: .vertical, font: ArteryFont.mono(11.5), lines: 1...3, padding: 8)
                        HStack {
                            Text(model.sandboxBackend.setupNote)
                                .font(ArteryFont.body(11)).foregroundStyle(p.dim)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            PrimaryButton("Run", symbol: "play.fill", palette: p, enabled: !model.sandboxBusy) {
                                Task { await model.runSandbox() }
                            }
                        }
                        if !model.sandboxPlanSummary.isEmpty {
                            Card(p, padding: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Plan").font(ArteryFont.label(9)).foregroundStyle(p.faint)
                                    Text(model.sandboxPlanSummary)
                                        .font(ArteryFont.mono(10.5)).foregroundStyle(p.text)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        if !model.sandboxMissing.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle").foregroundStyle(p.warn)
                                Text("Needs: " + model.sandboxMissing.joined(separator: ", "))
                                    .font(ArteryFont.body(11)).foregroundStyle(p.warn)
                            }
                        }
                        if !model.sandboxResult.isEmpty {
                            Card(p, padding: 10) {
                                Text(model.sandboxResult)
                                    .font(ArteryFont.mono(11)).foregroundStyle(p.text)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(26)
            }
        }
        .onAppear { model.planSandbox() }
    }

    private func backendCard(_ backend: SandboxBackend) -> some View {
        let selected = model.sandboxBackend == backend
        let plan = SandboxPlanner.plan(backend: backend, command: "true", credentials: ProcessInfo.processInfo.environment)
        return Button {
            model.sandboxBackend = backend
            model.sandboxResult = ""
            model.planSandbox()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: backend.symbol).font(.system(size: 12)).foregroundStyle(selected ? p.accent : p.dim)
                    Text(backend.title).font(.system(size: 12.5, weight: .medium))
                    Spacer()
                    Badge(plan.ready ? "ready" : "needs setup", color: plan.ready ? p.ok : p.faint)
                }
                Text(backend.setupNote).font(ArteryFont.body(10.5)).foregroundStyle(p.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.panel, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? p.accent.opacity(0.55) : p.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
