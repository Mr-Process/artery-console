// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit
import ArteryCore

// MARK: - Tasks (cascade)

public struct TasksView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Tasks", "cascade runs ordered steps, retries failures, and logs every attempt.", palette: p)
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    composer
                    if !model.tasks.isEmpty {
                        ForEach(model.tasks) { task in
                            taskRun(task)
                        }
                    } else {
                        Text("No task has run yet. Press Run task to start the draft below.")
                            .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                    }
                }
                .padding(26)
            }
        }
    }

    private var composer: some View {
        Card(p, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Task").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                    InputBox("name", text: $model.taskDraft.name, font: ArteryFont.mono(12), padding: 5)
                        .frame(width: 180)
                    Spacer()
                    GhostButton("Add step", symbol: "plus", palette: p) {
                        model.taskDraft.steps.append(TaskStep(name: "step-\(model.taskDraft.steps.count + 1)", command: "/bin/sh", args: ["-c", "echo ok"]))
                    }
                    PrimaryButton("Run task", symbol: "play.fill", palette: p,
                                  enabled: !model.taskDraft.steps.isEmpty) { model.startTask() }
                }
                ForEach($model.taskDraft.steps) { $step in
                    HStack(spacing: 8) {
                        InputBox("step name", text: $step.name, font: ArteryFont.mono(11), padding: 5)
                            .frame(width: 92)
                        InputBox("command", text: $step.command, font: ArteryFont.mono(11), padding: 5)
                            .frame(width: 130)
                        InputBox("args (one per line, or -c …)", text: Binding(
                            get: { step.args.joined(separator: "\u{1F}") },
                            set: { step.args = $0.components(separatedBy: "\u{1F}") }
                        ), font: ArteryFont.mono(11), padding: 5)
                        HStack(spacing: 4) {
                            Button { step.retries = max(0, step.retries - 1) } label: { Image(systemName: "minus.circle").foregroundStyle(p.faint) }.buttonStyle(.plain)
                            Text("retries \(step.retries)").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint).frame(width: 58)
                            Button { step.retries = min(5, step.retries + 1) } label: { Image(systemName: "plus.circle").foregroundStyle(p.faint) }.buttonStyle(.plain)
                        }
                        InputBox("ms", text: Binding(
                            get: { String(step.timeoutMs) },
                            set: { step.timeoutMs = Int($0) ?? 0 }
                        ), font: ArteryFont.mono(10), padding: 5)
                        .frame(width: 56)
                        Button {
                            model.taskDraft.steps.removeAll { $0.id == step.id }
                        } label: {
                            Image(systemName: "minus.circle").foregroundStyle(p.faint)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Each line becomes a step object: name, command, args, retries, timeout_ms. Timeout 0 means none.")
                    .font(ArteryFont.label(10)).foregroundStyle(p.faint)
            }
        }
    }

    private func taskRun(_ task: CascadeRun) -> some View {
        Card(p, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Dot(task.state == .running ? p.warn : (task.state == .done ? p.ok : p.danger), size: 7)
                    Text(task.name).font(.system(size: 13, weight: .semibold))
                    Text(URL(fileURLWithPath: task.logPath).lastPathComponent).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                    Spacer()
                    StatBlock("\(task.log.count)", "attempts", palette: p)
                    StatBlock(String(format: "%.1f s", task.elapsed), "elapsed", palette: p)
                }
                if task.log.isEmpty {
                    if task.state == .running {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("Waiting for the first attempt…").font(ArteryFont.mono(10.5)).foregroundStyle(p.dim)
                        }
                    }
                } else {
                    ForEach(task.log) { rec in
                        HStack(alignment: .top, spacing: 8) {
                            Badge(rec.status, color: rec.ok ? p.ok : (rec.skipped ? p.faint : (rec.timedOut ? p.warn : p.danger)))
                            Text(rec.step).font(ArteryFont.mono(11.5))
                            Text("attempt \(rec.attempt)/\(rec.maxAttempts)").font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                            Text("exit \(rec.exitCode)").font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                            Text("\(rec.elapsedMs) ms").font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                            Spacer()
                            if !rec.stdout.isEmpty {
                                Text(rec.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
                                    .font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(p.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                if !task.output.isEmpty {
                    Text(task.output).font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(4).textSelection(.enabled)
                }
            }
        }
    }
}

// MARK: - Evals (assay)

public struct EvalsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Evals", "assay scores outputs against expected values, or grades a journal's final answer.", palette: p)
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    Card(p, padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            field("Cases JSONL", text: $model.evalCases, placeholder: "~/Dev/active/blood-eval-harness/cases.jsonl")
                            field("Journal (optional)", text: $model.evalJournal, placeholder: "grade the final answer of a trail journal")
                            field("Corpus dir (optional)", text: $model.evalCorpus, placeholder: "check [path:line] citations")
                            HStack {
                                Spacer()
                                PrimaryButton("Run assay", symbol: "checkmark.seal", palette: p, enabled: !model.evalRunning) {
                                    model.runEval()
                                }
                            }
                        }
                    }
                    if let report = model.evalReport {
                        Card(p, padding: 16) {
                            HStack(alignment: .center, spacing: 18) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(report.passRatePercent)%").font(.system(size: 40, weight: .semibold)).monospacedDigit()
                                        .foregroundStyle(report.failed == 0 ? p.ok : p.warn)
                                    Text("pass rate").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.6)
                                }
                                PulseRule(color: report.failed == 0 ? p.ok : p.warn, height: 22).frame(width: 140)
                                Spacer()
                                StatBlock("\(report.passed)", "passed", palette: p, color: p.ok)
                                StatBlock("\(report.failed)", "failed", palette: p, color: report.failed == 0 ? p.dim : p.danger)
                                StatBlock("\(report.total)", "cases", palette: p)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(report.results) { row in
                                HStack(spacing: 8) {
                                    Badge(row.passed ? "PASS" : "FAIL", color: row.passed ? p.ok : p.danger)
                                    Text(row.id).font(ArteryFont.mono(11)).frame(width: 60, alignment: .leading)
                                    Text(row.mode).font(ArteryFont.mono(10)).foregroundStyle(p.faint).frame(width: 66, alignment: .leading)
                                    Text("expected “\(row.expected.prefix(40))”").font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(1)
                                    Spacer()
                                    Text("actual “\(row.actual.prefix(60))”").font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(1)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(p.panel, in: RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(p.border, lineWidth: 1))
                            }
                        }
                    }
                    if let err = model.evalError {
                        Card(p) {
                            Text(err).font(ArteryFont.mono(11)).foregroundStyle(p.danger)
                        }
                    }
                    if !model.evalOutput.isEmpty {
                        DisclosureGroup("assay output") {
                            Text(model.evalOutput).font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 6)
                        }
                        .font(ArteryFont.label(10))
                    }
                }
                .padding(26)
            }
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(ArteryFont.label(10)).foregroundStyle(p.dim)
            InputBox(placeholder, text: text, font: ArteryFont.mono(11), padding: 7)
        }
    }
}

// MARK: - Subagents

public struct SubagentsView: View {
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
            PaneHeader("Subagents", "trail spawn runs a child loop in its own journal and chains its final hash into a parent record.", palette: p)
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 14) {
                    Card(p, padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            InputBox("Child prompt…", text: $prompt, axis: .vertical, font: .system(size: 13), lines: 2...5, padding: 10)
                            HStack {
                                SelectBox(options: model.modelPickerOptions, selection: $modelName, width: 260)
                                Spacer()
                                PrimaryButton("Spawn subagent", symbol: "point.3.connected.trianglepath.dotted", palette: p,
                                              enabled: !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                    model.spawnSubagent(prompt: prompt, model: modelName)
                                    prompt = ""
                                }
                            }
                        }
                    }
                    ForEach(model.subagents) { run in
                        Card(p, padding: 13) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Dot(run.state == .running ? p.warn : (run.state == .done ? p.ok : p.danger), size: 7)
                                    Text(run.prompt).font(.system(size: 12.5, weight: .medium)).lineLimit(2)
                                    Spacer()
                                    if !run.childHash.isEmpty {
                                        Badge("child \(run.childHash.prefix(10))", color: p.violet)
                                    }
                                }
                                if !run.output.isEmpty {
                                    Text(run.output).font(ArteryFont.mono(11)).foregroundStyle(p.dim).lineLimit(5).textSelection(.enabled)
                                }
                                HStack(spacing: 8) {
                                    Text(run.model).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                    if run.childRecords > 0 {
                                        Text("\(run.childRecords) child records").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(26)
            }
        }
        .onAppear { if modelName.isEmpty { modelName = model.config.defaultModel } }
    }
}

// MARK: - Schedules (blood-jobs cron)

public struct SchedulesView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Schedules", "Cron lives on the blood-jobs Worker, every 15 minutes. The app reads the list.", palette: p) {
                GhostButton("Refresh", symbol: "arrow.clockwise", palette: p) {
                    Task { await model.refreshSchedules() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            if let err = model.schedulesError {
                EmptyPane("calendar.badge.exclamationmark", "Schedules not reachable", err, palette: p)
            } else if model.schedules.isEmpty {
                EmptyPane("calendar.badge.clock", "No schedules", "Schedules are created on the blood-jobs Worker (POST /schedules). Nothing is queued right now.", palette: p)
            } else {
                ScrollContainer {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.schedules) { s in
                            Card(p, padding: 12) {
                                HStack(spacing: 10) {
                                    Dot(s.enabled ? p.ok : p.faint, size: 7)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(s.name).font(.system(size: 12.5, weight: .semibold))
                                        Text("\(s.rabbit) · \(s.type)").font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                                    }
                                    Spacer()
                                    Badge(s.cadence, color: p.info)
                                    Text(s.dueAt).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                }
                            }
                        }
                    }
                    .padding(26)
                }
            }
        }
        .task { if model.schedules.isEmpty { await model.refreshSchedules() } }
    }
}

// MARK: - Board (blood-jobs runs)

public struct BoardView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Board", "Trail journals uploaded to the blood-jobs Worker, newest first.", palette: p) {
                GhostButton("Refresh", symbol: "arrow.clockwise", palette: p) {
                    Task { await model.refreshBoard() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            if let err = model.boardError, model.boardRuns.isEmpty {
                EmptyPane("antenna.radiowaves.left.and.right", "Board not reachable", err, palette: p)
            } else if model.boardRuns.isEmpty {
                EmptyPane("rectangle.stack", "No runs uploaded", "Upload a journal with POST /runs on the blood-jobs Worker and it appears here.", palette: p)
            } else {
                HStack(spacing: 0) {
                    ScrollContainer {
                        VStack(spacing: 4) {
                            ForEach(model.boardRuns) { run in
                                let on = model.selectedBoardRunID == run.id
                                Button {
                                    Task { await model.openBoardRun(run.id) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Dot(run.chainOk ? p.ok : p.danger, size: 7)
                                            Text(run.id).font(ArteryFont.mono(11)).foregroundStyle(p.text)
                                            Spacer()
                                            Badge(run.chainOk ? "chain ok" : "chain broken", color: run.chainOk ? p.ok : p.danger)
                                        }
                                        Text("\(run.rabbit) · \(run.model)").font(ArteryFont.mono(9.5)).foregroundStyle(p.dim).lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text("\(run.records) records").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                            Text("· \(run.tokens) tok").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                            Spacer()
                                            Text(run.createdLabel).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                                        }
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? p.accent.opacity(0.12) : p.panel))
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? p.accent.opacity(0.4) : p.border, lineWidth: 1))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                    }
                    .frame(width: 340)
                    Rectangle().fill(p.border).frame(width: 1)
                    boardDetail
                }
            }
        }
    }

    private var boardDetail: some View {
        let run = model.boardRuns.first(where: { $0.id == model.selectedBoardRunID })
        return ScrollContainer {
            VStack(alignment: .leading, spacing: 12) {
                if let run {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(run.id).font(ArteryFont.mono(13)).foregroundStyle(p.text)
                            Text("\(run.rabbit) · \(run.model) · \(run.source.isEmpty ? "trail" : run.source)").font(ArteryFont.body(11)).foregroundStyle(p.dim)
                        }
                        Spacer()
                        if let url = model.jobsClient.consoleURL(runID: run.id) {
                            GhostButton("Open console HTML", symbol: "arrow.up.right.square", palette: p) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    HStack(spacing: 18) {
                        StatBlock("\(run.records)", "records", palette: p)
                        StatBlock("\(run.tokens)", "tokens", palette: p)
                        StatBlock(run.chainOk ? "ok" : "broken", "chain", palette: p, color: run.chainOk ? p.ok : p.danger)
                        StatBlock(run.createdLabel, "uploaded", palette: p)
                    }
                    if model.boardJournal.isEmpty {
                        Text("Loading journal…").font(ArteryFont.mono(10.5)).foregroundStyle(p.dim)
                    } else {
                        let records = BloodParse.journal(model.boardJournal)
                        ForEach(records) { rec in
                            Card(p, padding: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Badge(rec.kindLabel, color: p.kindColor(rec.kind))
                                        if !rec.tool.isEmpty { Text(rec.tool).font(ArteryFont.mono(11)) }
                                        Spacer()
                                        HashText(rec.shortHash, palette: p)
                                    }
                                    if !rec.args.isEmpty {
                                        Text(rec.args).font(ArteryFont.mono(10.5)).foregroundStyle(p.dim).lineLimit(4)
                                    }
                                    if !rec.result.isEmpty {
                                        Text(rec.result).font(ArteryFont.mono(10.5)).foregroundStyle(p.text.opacity(0.86)).lineLimit(5)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    EmptyPane("rectangle.stack", "Pick a run", "Select an uploaded journal on the left.", palette: p)
                }
            }
            .padding(22)
        }
    }
}

// MARK: - Channels + connections

public struct ChannelsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Channels", "A local webhook bridge feeds trail; each channel has an inbound parser and an outbound reply.", palette: p) {
                HStack(spacing: 8) {
                    if model.channelGatewayPort > 0 {
                        Badge("listening :\(model.channelGatewayPort)", color: p.ok)
                        GhostButton("Stop", symbol: "stop.fill", palette: p) { model.stopChannelGateway() }
                    } else {
                        GhostButton("Start gateway", symbol: "play.fill", palette: p) { model.startChannelGateway() }
                    }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 18) {
                    gatewaySection
                    capabilitySection("Channels", CapabilityMap.channels)
                    capabilitySection("MCP and terminal backends", CapabilityMap.connections)
                }
                .padding(26)
            }
        }
    }

    private var gatewaySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Local gateway").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            Card(p, padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    if model.channelGatewayPort > 0 {
                        Text("POST http://127.0.0.1:\(model.channelGatewayPort)/inbound/<channel>")
                            .font(ArteryFont.mono(11)).foregroundStyle(p.text).textSelection(.enabled)
                        Text("GET /health reports each channel and whether its credential is set.")
                            .font(ArteryFont.body(11)).foregroundStyle(p.dim)
                        ForEach(model.channelGatewayLog.prefix(5), id: \.self) { line in
                            Text(line).font(ArteryFont.mono(10.5)).foregroundStyle(p.dim)
                        }
                    } else {
                        Text("Not running. Start the gateway to accept provider payloads on 127.0.0.1.")
                            .font(ArteryFont.body(11.5)).foregroundStyle(p.dim)
                    }
                    HStack(spacing: 14) {
                        ForEach(model.channelCredentialState, id: \.kind) { entry in
                            HStack(spacing: 5) {
                                Dot(entry.present ? p.ok : p.faint, size: 6)
                                Text(entry.kind.title).font(ArteryFont.label(10)).foregroundStyle(p.dim)
                            }
                        }
                    }
                }
            }
        }
    }

    private func capabilitySection(_ title: String, _ rows: [CapabilityRow]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            ForEach(rows) { row in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: row.symbol).font(.system(size: 12)).foregroundStyle(color(row.status)).frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.name).font(.system(size: 12.5, weight: .medium))
                        Text(row.detail).font(ArteryFont.body(11)).foregroundStyle(p.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Badge(row.status, color: color(row.status))
                }
                .padding(10)
                .background(p.panel, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(p.border, lineWidth: 1))
            }
        }
    }

    private func color(_ status: String) -> Color {
        if status == "In app" { return p.ok }
        if status == "Blood backend" { return p.info }
        if status.hasPrefix("Built") { return p.accent }
        return p.faint
    }
}

// MARK: - Memory

public struct MemoryView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Memory", "Facts saved beside the active chat session are injected into every trail session prompt.", palette: p) {
                GhostButton("Save facts", symbol: "square.and.arrow.down", palette: p) {
                    model.saveMemory()
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            VStack(alignment: .leading, spacing: 10) {
                if model.chatSessionPath.isEmpty {
                    Card(p) {
                        Text("No active chat session. Open Chat or pick a session first; its `.facts` file is edited here.")
                            .font(ArteryFont.body(12)).foregroundStyle(p.dim)
                    }
                    Spacer()
                } else {
                    Card(p, padding: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text").foregroundStyle(p.dim)
                            Text(model.chatSessionPath + ".facts").font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text("trail session reads this file").font(ArteryFont.label(10)).foregroundStyle(p.faint)
                        }
                    }
                    TextEditor(text: $model.memoryText)
                        .font(ArteryFont.mono(11))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(p.panel, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
                        .frame(minHeight: 220)
                    Text("One fact per line. Trail trims the session to the last 24 entries per prompt and 200 on disk; facts are prepended as a “Known facts” block.")
                        .font(ArteryFont.body(11)).foregroundStyle(p.dim)
                }
            }
            .padding(26)
        }
    }
}

// MARK: - Config

public struct ConfigView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Config", "The Artery config file: engine paths, endpoints, defaults, approved tools.", palette: p) {
                HStack(spacing: 8) {
                    GhostButton("Reveal file", symbol: "folder", palette: p) {
                        NSWorkspace.shared.activateFileViewerSelecting([model.configURL])
                    }
                    PrimaryButton("Apply config", symbol: "checkmark", palette: p) { model.applyConfigText() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            VStack(alignment: .leading, spacing: 8) {
                Text(model.configURL.path).font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                TextEditor(text: $model.configText)
                    .font(ArteryFont.mono(11))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(p.panel, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border, lineWidth: 1))
            }
            .padding(26)
        }
    }
}

// MARK: - Logs

public struct LogsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Logs", "What the app did: runs, verifies, tasks, evals, board reads. Also written to ~/Library/Application Support/Artery/logs.", palette: p) {
                Badge("\(model.logs.count) entries", color: p.info)
            }
            Rectangle().fill(p.border).frame(height: 1)
            if model.logs.isEmpty {
                EmptyPane("list.bullet.rectangle", "No log entries", "Actions you take in Artery are recorded here.", palette: p)
            } else {
                ScrollContainer {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(model.logs) { entry in
                            HStack(alignment: .top, spacing: 8) {
                                Text(Self.time.string(from: entry.date)).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint).frame(width: 54, alignment: .leading)
                                Text(entry.category).font(ArteryFont.mono(9.5)).foregroundStyle(color(entry.level)).frame(width: 62, alignment: .leading)
                                Text(entry.message).font(ArteryFont.mono(10.5)).foregroundStyle(p.text.opacity(0.86))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private func color(_ level: String) -> Color {
        switch level {
        case "ok": return p.ok
        case "error": return p.danger
        default: return p.info
        }
    }
}

// MARK: - Settings

public struct SettingsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneHeader("Settings", "Where the engines live and which local model runs by default.", palette: p) {
                HStack(spacing: 8) {
                    GhostButton("Detect paths", symbol: "wand.and.stars", palette: p) {
                        model.config.paths = EnginePaths.detect()
                    }
                    GhostButton("Check engines", symbol: "checkmark.circle", palette: p) {
                        Task {
                            for kind in EngineKind.allCases { model.engineChecks[kind] = await model.engine.version(kind) }
                            await model.refreshModels()
                            model.log("settings", "Engine check finished.", level: "ok")
                        }
                    }
                    PrimaryButton("Save", symbol: "square.and.arrow.down", palette: p) { model.saveConfig() }
                }
            }
            Rectangle().fill(p.border).frame(height: 1)
            ScrollContainer {
                VStack(alignment: .leading, spacing: 16) {
                    section("Engine binaries") {
                        pathField("trail", $model.config.paths.trail, .trail)
                        pathField("cascade", $model.config.paths.cascade, .cascade)
                        pathField("assay", $model.config.paths.assay, .assay)
                        pathField("ligand", $model.config.paths.ligand, .ligand)
                        pathField("blast", $model.config.paths.blast, .blast)
                        pathField("blood", $model.config.paths.blood, .blood)
                    }
                    section("Endpoints and directories") {
                        simpleField("Ollama endpoint", $model.config.paths.ollamaEndpoint)
                        simpleField("blood-jobs base", $model.config.paths.bloodJobsBase)
                        simpleField("Runs directory", $model.config.paths.runsDirectory)
                        simpleField("Sessions directory", $model.config.paths.sessionsDirectory)
                        simpleField("Logs directory", $model.config.paths.logsDirectory)
                    }
                    section("Defaults") {
                        simpleField("Default model", $model.config.defaultModel)
                        HStack {
                            Toggle("Guard tools by default", isOn: $model.config.guardByDefault).toggleStyle(.switch).controlSize(.small)
                            Text("Uses the approved tools in Approvals.").font(ArteryFont.label(10)).foregroundStyle(p.faint)
                        }
                    }
                    Card(p, padding: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Artery 0.1.0").font(.system(size: 12, weight: .semibold))
                            Text("A native macOS console for the Blood agent stack. The Blood binaries are the brain; this app is the UI.").font(ArteryFont.body(11)).foregroundStyle(p.dim)
                            Text("MIT © NovaTerra Ventures LLC").font(ArteryFont.label(10)).foregroundStyle(p.faint)
                        }
                    }
                }
                .padding(26)
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.8)
            Card(p, padding: 12) {
                VStack(alignment: .leading, spacing: 8) { content() }
            }
        }
    }

    private func pathField(_ label: String, _ text: Binding<String>, _ kind: EngineKind) -> some View {
        let check = model.engineChecks[kind]
        return HStack(spacing: 8) {
            Dot(model.paths.isAvailable(kind) ? p.ok : p.danger, size: 6)
            Text(label).font(ArteryFont.mono(11)).foregroundStyle(p.dim).frame(width: 60, alignment: .leading)
            TextField("path", text: text)
                .textFieldStyle(.plain).font(ArteryFont.mono(10.5))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.border, lineWidth: 1))
            if let check {
                Text(check.ok ? "ok" : "missing").font(ArteryFont.label(9.5)).foregroundStyle(check.ok ? p.ok : p.danger)
                    .frame(width: 50, alignment: .trailing)
            }
        }
    }

    private func simpleField(_ label: String, _ text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(ArteryFont.mono(11)).foregroundStyle(p.dim).frame(width: 130, alignment: .leading)
            TextField("", text: text)
                .textFieldStyle(.plain).font(ArteryFont.mono(10.5))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.border, lineWidth: 1))
        }
    }
}
