// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit
import ArteryCore

// MARK: - Chat

public struct ChatView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Chat", "A conversation trail remembers: every turn is appended to a session file.", palette: p) {
                HStack(spacing: 8) {
                    if !model.chatSessionPath.isEmpty {
                        Text(URL(fileURLWithPath: model.chatSessionPath).lastPathComponent)
                            .font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                    }
                    GhostButton("New chat", symbol: "plus", palette: p) { model.newChatSession() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)

            if model.chatMessages.isEmpty {
                EmptyPane("bubble.left.and.bubble.right",
                          "Start a conversation",
                          "Each turn runs `trail session` against \(model.config.defaultModel.isEmpty ? "a local model" : model.config.defaultModel) and appends to the session JSONL. Facts you save in Memory ride along.",
                          palette: p)
            } else {
                ScrollViewReader { proxy in
                    ScrollContainer {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(model.chatMessages) { message in
                                messageBubble(message).id(message.id)
                            }
                            if model.chatRunning {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.mini)
                                    Text("trail is thinking…").font(ArteryFont.mono(10.5)).foregroundStyle(p.dim)
                                }
                                .padding(.leading, 4)
                            }
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 16)
                    }
                    .onChange(of: model.chatMessages.count) { _, _ in
                        if let last = model.chatMessages.last {
                            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }
            }

            Rectangle().fill(p.border).frame(height: 1)
            HStack(alignment: .bottom, spacing: 10) {
                InputBox("Message trail…", text: $model.chatInput, axis: .vertical, font: .system(size: 13), lines: 1...5, padding: 10)
                PrimaryButton("Send", symbol: "arrow.up", palette: p,
                              enabled: !model.chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.chatRunning) {
                    model.sendChat()
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.role == "user" { Spacer(minLength: 80) }
            VStack(alignment: .leading, spacing: 4) {
                Text(message.role == "user" ? "You" : (message.role == "note" ? "Note" : "trail"))
                    .font(ArteryFont.label(9.5))
                    .foregroundStyle(message.role == "user" ? p.accent : (message.role == "note" ? p.warn : p.ok))
                Text(message.text)
                    .font(.system(size: 13))
                    .foregroundStyle(p.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(message.role == "user" ? p.accent.opacity(0.13) : p.panel,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(message.role == "user" ? p.accent.opacity(0.25) : p.border, lineWidth: 1))
            if message.role != "user" { Spacer(minLength: 80) }
        }
    }
}

// MARK: - Sessions

public struct SessionsView: View {
    @ObservedObject var model: AppModel
    let p: Palette
    @State private var selectedPath: String = ""

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    private var selected: ChatSessionFile? {
        model.chatSessionFiles.first(where: { $0.path == selectedPath }) ?? model.chatSessionFiles.first
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Sessions", "Trail's session store. Every chat turn lands here, newest first.", palette: p) {
                GhostButton("Refresh", symbol: "arrow.clockwise", palette: p) { model.loadChatSessions() }
            }
            Rectangle().fill(p.border).frame(height: 1)
            if model.chatSessionFiles.isEmpty {
                EmptyPane("clock.arrow.circlepath", "No sessions yet", "Send a message in Chat and the session file appears here.", palette: p)
            } else {
                HStack(spacing: 0) {
                    ScrollContainer {
                        VStack(spacing: 3) {
                            ForEach(model.chatSessionFiles) { file in
                                let on = file.path == (selected?.path ?? "")
                                Button {
                                    selectedPath = file.path
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(file.title).font(.system(size: 12, weight: on ? .semibold : .medium)).lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text("\(file.entries) entries").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                            Text("·").foregroundStyle(p.faint)
                                            Text("\(file.promptCount) prompts").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                            Spacer()
                                            Text(RunsView.relative(file.updatedAt)).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                        }
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? p.accent.opacity(0.12) : Color.clear))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                    }
                    .frame(width: 300)
                    Rectangle().fill(p.border).frame(width: 1)
                    sessionDetail
                }
            }
        }
    }

    private var sessionDetail: some View {
        let entries = selected.map { AppModel.readSessionEntries($0.path) } ?? []
        return VStack(alignment: .leading, spacing: 0) {
            if let file = selected {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(file.path).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer()
                    GhostButton("Open in Chat", symbol: "bubble.left", palette: p) {
                        model.openChatSession(path: file.path)
                        model.section = .chat
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                Rectangle().fill(p.border).frame(height: 1)
                ScrollContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.role).font(ArteryFont.label(9.5)).foregroundStyle(entry.role == "user" ? p.accent : p.ok)
                                Text(entry.content).font(.system(size: 12.5)).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(p.panel, in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(p.border, lineWidth: 1))
                        }
                    }
                    .padding(20)
                }
            } else {
                Spacer()
            }
        }
    }
}

// MARK: - Tools

public struct ToolsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Tools", "Each trail tool is pinned by the hash of its definition. Approvals match the hash, not the name.", palette: p) {
                HStack(spacing: 8) {
                    Badge("\(model.toolSpecs.count) trail tools", color: p.accent)
                    GhostButton("Reload", symbol: "arrow.clockwise", palette: p) {
                        Task {
                            let specs = await model.engine.toolSpecs()
                            if !specs.isEmpty { model.toolSpecs = specs }
                        }
                    }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 18) {
                    if model.toolSpecs.isEmpty {
                        Card(p) {
                            Text("No tool schemas loaded. Check the trail binary path in Settings.")
                                .font(ArteryFont.body(12)).foregroundStyle(p.dim)
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                            ForEach(model.toolSpecs) { spec in
                                toolCard(spec)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Engines").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
                        ForEach(EngineKind.allCases) { kind in
                            engineRow(kind)
                        }
                    }
                }
                .padding(26)
            }
        }
    }

    private func toolCard(_ spec: ToolSpec) -> some View {
        Card(p, padding: 13) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7).fill(p.accent.opacity(0.13)).frame(width: 26, height: 26)
                        Image(systemName: spec.symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(p.accent)
                    }
                    Text(spec.name).font(ArteryFont.mono(12.5)).foregroundStyle(p.text)
                    Spacer()
                    if model.approvedTools.contains(spec.name) {
                        Badge("approved", color: p.ok)
                    } else {
                        Badge("not approved", color: p.faint)
                    }
                }
                Text(spec.blurb).font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                VStack(alignment: .leading, spacing: 2) {
                    Text("schema_hash").font(ArteryFont.label(9)).foregroundStyle(p.faint)
                    Text(spec.schemaHash).font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 7))
            }
        }
    }

    private func engineRow(_ kind: EngineKind) -> some View {
        let check = model.engineChecks[kind]
        let available = model.paths.isAvailable(kind)
        return Card(p, padding: 10) {
            HStack(spacing: 10) {
                Dot(available ? p.ok : p.danger, size: 7)
                Image(systemName: kind.symbol).font(.system(size: 11)).foregroundStyle(p.dim).frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(kind.label).font(ArteryFont.mono(12)).foregroundStyle(p.text)
                    Text(kind.purpose).font(ArteryFont.body(11)).foregroundStyle(p.dim)
                }
                Spacer()
                Text(model.paths.path(for: kind)).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                    .lineLimit(1).truncationMode(.middle).frame(maxWidth: 300, alignment: .trailing)
                if let check, !check.ok {
                    Badge("missing", color: p.danger)
                }
            }
        }
    }
}

// MARK: - Models

public struct ModelsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Models", "Local Ollama models at \(model.paths.ollamaEndpoint). No cloud, no keys.", palette: p) {
                HStack(spacing: 8) {
                    Badge("\(model.models.count) models", color: p.info)
                    GhostButton("Refresh", symbol: "arrow.clockwise", palette: p) {
                        Task { await model.refreshModels() }
                    }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 14) {
                    if let error = model.modelsError {
                        Card(p) {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warn)
                                Text("Ollama did not answer: \(error)").font(ArteryFont.body(12)).foregroundStyle(p.dim)
                            }
                        }
                    }
                    Card(p, padding: 12) {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Default model").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                                Text(model.config.defaultModel.isEmpty ? "none selected" : model.config.defaultModel)
                                    .font(ArteryFont.mono(12)).foregroundStyle(p.text)
                            }
                            Spacer()
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Fallback chain").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                                Text(model.config.fallbackModels.isEmpty ? "none" : model.config.fallbackModels.joined(separator: " → "))
                                    .font(ArteryFont.mono(11)).foregroundStyle(p.dim).lineLimit(2)
                            }
                        }
                    }
                    ForEach(model.models) { m in
                        modelRow(m)
                    }
                }
                .padding(26)
            }
        }
    }

    private func modelRow(_ m: OllamaModel) -> some View {
        let isDefault = model.config.defaultModel == m.name
        let isFallback = model.config.fallbackModels.contains(m.name)
        return Card(p, padding: 10) {
            HStack(spacing: 10) {
                Button {
                    model.setDefaultModel(m.name)
                } label: {
                    Image(systemName: isDefault ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(isDefault ? p.accent : p.faint)
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.name).font(ArteryFont.mono(12)).foregroundStyle(p.text)
                    HStack(spacing: 6) {
                        if !m.sizeLabel.isEmpty { Text(m.sizeLabel).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint) }
                        if let params = m.parameterSize, !params.isEmpty {
                            Text(params).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                        }
                    }
                }
                Spacer()
                if isDefault { Badge("default", color: p.accent) }
                Button {
                    model.toggleFallback(m.name)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isFallback ? "arrow.triangle.branch" : "plus")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(isFallback ? "in fallback" : "fallback").font(ArteryFont.label(10))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .foregroundStyle(isFallback ? p.info : p.dim)
                    .background((isFallback ? p.info : p.border).opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Approvals

public struct ApprovalsView: View {
    @ObservedObject var model: AppModel
    let p: Palette
    @State private var prompt = ""
    @State private var modelName = ""

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Approvals", "Approve a tool definition, not a name. Change the schema and the grant drifts.", palette: p) {
                Badge("\(model.approvedTools.count) of \(model.toolSpecs.count) approved", color: p.accent)
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    Card(p, padding: 14) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.shield.fill").foregroundStyle(p.accent).font(.system(size: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Schema-pinned grants").font(.system(size: 12.5, weight: .semibold))
                                Text("The policy file written for trail lists `tool schema_hash`. A tool that is not in the policy is denied; a tool whose definition changed fails with `drift:`; both become an `approval` record in the journal with the new hash.")
                                    .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tools").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.7)
                            ForEach(model.toolSpecs) { spec in
                                approvalRow(spec)
                            }
                            if model.toolSpecs.isEmpty {
                                Text("No tool schemas. Reload from Tools.").font(ArteryFont.body(11)).foregroundStyle(p.dim)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Policy file").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.7)
                            let policy = BloodParse.policy(specs: model.toolSpecs, approved: model.approvedTools)
                            Text(policy.isEmpty ? "# No tools approved. Every tool call will be denied." : policy)
                                .font(ArteryFont.mono(10))
                                .foregroundStyle(policy.isEmpty ? p.faint : p.text.opacity(0.86))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                                .padding(10)
                                .background(p.raised, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.border, lineWidth: 1))
                            Text("Deny by default: only the lines above are granted.")
                                .font(ArteryFont.label(10)).foregroundStyle(p.faint)

                            Text("Run guarded").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.7).padding(.top, 6)
                            InputBox("Prompt for a guarded run…", text: $prompt, axis: .vertical, font: .system(size: 12.5), lines: 2...5, padding: 9)
                            HStack {
                                SelectBox(options: model.modelPickerOptions, selection: $modelName, width: 200)
                                Spacer()
                                PrimaryButton("Run guarded", symbol: "lock.shield", palette: p,
                                              enabled: !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                    model.startRun(prompt: prompt, model: modelName, fallbacks: model.config.fallbackModels, guarded: true, budget: 0)
                                    prompt = ""
                                    model.section = .runs
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(26)
            }
        }
        .onAppear { if modelName.isEmpty { modelName = model.config.defaultModel } }
    }

    private func approvalRow(_ spec: ToolSpec) -> some View {
        let on = model.approvedTools.contains(spec.name)
        return HStack(spacing: 10) {
            SwitchBox(isOn: Binding(
                get: { model.approvedTools.contains(spec.name) },
                set: { value in
                    if value { model.approvedTools.insert(spec.name) } else { model.approvedTools.remove(spec.name) }
                    model.saveConfig()
                }
            ))
            VStack(alignment: .leading, spacing: 1) {
                Text(spec.name).font(ArteryFont.mono(12)).foregroundStyle(p.text)
                Text(spec.schemaHash.prefix(24) + "…").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
            }
            Spacer()
            if on { Badge("granted", color: p.ok) } else { Badge("denied", color: p.faint) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(p.panel, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? p.accent.opacity(0.35) : p.border, lineWidth: 1))
    }
}
