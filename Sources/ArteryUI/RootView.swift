// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public struct RootView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        let p = Palette.of(scheme)
        HStack(spacing: 0) {
            SidebarView(model: model, p: p)
                .frame(width: 232)
            Rectangle().fill(p.border).frame(width: 1)
            content(p)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(p.bg)
        }
        .background(p.bg)
        .foregroundStyle(p.text)
        .frame(minWidth: 1120, minHeight: 720)
    }

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        switch model.section {
        case .runs: RunsView(model: model, p: p)
        case .chat: ChatView(model: model, p: p)
        case .sessions: SessionsView(model: model, p: p)
        case .tasks: TasksView(model: model, p: p)
        case .evals: EvalsView(model: model, p: p)
        case .approvals: ApprovalsView(model: model, p: p)
        case .tools: ToolsView(model: model, p: p)
        case .models: ModelsView(model: model, p: p)
        case .subagents: SubagentsView(model: model, p: p)
        case .schedules: SchedulesView(model: model, p: p)
        case .board: BoardView(model: model, p: p)
        case .channels: ChannelsView(model: model, p: p)
        case .memory: MemoryView(model: model, p: p)
        case .skills: SkillsView(model: model, p: p)
        case .mcp: MCPView(model: model, p: p)
        case .sandboxes: SandboxesView(model: model, p: p)
        case .config: ConfigView(model: model, p: p)
        case .logs: LogsView(model: model, p: p)
        case .settings: SettingsView(model: model, p: p)
        }
    }
}

public struct SidebarView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    private let groups = ["Work", "Control", "Connect", "System"]

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
            ScrollContainer {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(groups, id: \.self) { group in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group)
                                .font(ArteryFont.label(10))
                                .foregroundStyle(p.faint)
                                .tracking(1.0)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 4)
                            ForEach(SidebarSection.allCases.filter { $0.group == group }) { item in
                                navRow(item)
                            }
                        }
                    }
                }
                .padding(.vertical, 10)
            }
            engineFooter
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(sidebarBackground)
    }

    private var sidebarBackground: some View {
        ZStack {
            p.sidebar
            RadialGradient(colors: [p.accent.opacity(0.12), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
        }
    }

    private var brand: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [p.accent, p.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "drop.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("Artery").font(.system(size: 17, weight: .semibold)).foregroundStyle(p.text)
                Text("Blood agent console").font(ArteryFont.label(10)).foregroundStyle(p.dim)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func navRow(_ item: SidebarSection) -> some View {
        let selected = model.section == item
        return Button {
            model.section = item
            if item == .board, model.boardRuns.isEmpty { Task { await model.refreshBoard() } }
            if item == .schedules, model.schedules.isEmpty { Task { await model.refreshSchedules() } }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 18)
                    .foregroundStyle(selected ? p.accent : p.dim)
                Text(item.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? p.text : p.text.opacity(0.86))
                Spacer(minLength: 4)
                if item == .runs, !model.runs.isEmpty {
                    Text("\(model.runs.count)").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                }
                if item == .approvals, !model.approvedTools.isEmpty {
                    Text("\(model.approvedTools.count)").font(ArteryFont.mono(9.5)).foregroundStyle(p.accent.opacity(0.9))
                }
                if !item.keyHint.isEmpty {
                    Text(item.keyHint).font(ArteryFont.mono(9)).foregroundStyle(p.faint.opacity(selected ? 0.9 : 0.45))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? p.accent.opacity(0.14) : Color.clear)
            )
            .overlay(alignment: .leading) {
                if selected {
                    Capsule().fill(p.accent).frame(width: 2.5, height: 16).offset(x: -4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
    }

    private var engineFooter: some View {
        let kinds = EngineKind.allCases
        let up = kinds.filter { model.engineChecks[$0]?.ok == true || model.paths.isAvailable($0) }.count
        return VStack(alignment: .leading, spacing: 8) {
            Rule(p.border)
            Button {
                model.section = .settings
            } label: {
                HStack(spacing: 5) {
                    ForEach(kinds) { kind in
                        Circle()
                            .fill(model.paths.isAvailable(kind) ? p.ok : p.faint.opacity(0.5))
                            .frame(width: 6, height: 6)
                    }
                    Spacer()
                    Text("\(up) of \(kinds.count) engines").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 5) {
                Dot(model.models.isEmpty ? p.warn : p.ok, size: 6)
                Text(model.models.isEmpty ? "Ollama not reachable" : "Ollama · \(model.models.count) models")
                    .font(ArteryFont.label(10)).foregroundStyle(p.dim)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .padding(.top, 4)
    }
}
