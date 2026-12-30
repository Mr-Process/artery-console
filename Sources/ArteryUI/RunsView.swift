// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import ArteryCore

public struct RunsView: View {
    @ObservedObject var model: AppModel
    let p: Palette

    @State private var prompt = ""
    @State private var modelName = ""
    @State private var guardOn = false
    @State private var budgetText = ""

    public init(model: AppModel, p: Palette) {
        self.model = model
        self.p = p
    }

    public var body: some View {
        HStack(spacing: 0) {
            rail
            Rectangle().fill(p.border).frame(width: 1)
            Group {
                if let run = model.selectedRun {
                    RunDetailView(model: model, run: run, p: p)
                } else {
                    composer
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onAppear {
            if modelName.isEmpty { modelName = model.config.defaultModel }
            if !model.approvedTools.isEmpty && model.config.guardByDefault { guardOn = true }
        }
    }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Runs").font(ArteryFont.title(20))
                Spacer()
                Text("\(model.runs.count)").font(ArteryFont.mono(11)).foregroundStyle(p.dim)
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 4)
            Text("Hash-chained trail sessions.")
                .font(ArteryFont.body(11)).foregroundStyle(p.dim)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

            Button {
                model.selectedRunID = nil
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                    Text("New run").font(.system(size: 12, weight: .semibold))
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .foregroundStyle(p.text)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            if model.runs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No runs yet.").font(.system(size: 12, weight: .medium)).foregroundStyle(p.text.opacity(0.8))
                    Text("Start one on the right, or open a journal with ⌘O.")
                        .font(ArteryFont.body(11)).foregroundStyle(p.dim)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                Spacer()
            } else {
                ScrollContainer {
                    VStack(spacing: 3) {
                        ForEach(model.runs) { run in
                            runRow(run)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(width: 270)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.sidebar.opacity(0.4))
    }

    private func runRow(_ run: RunSession) -> some View {
        let selected = model.selectedRunID == run.id
        return Button {
            model.selectedRunID = run.id
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    stateDot(run.state)
                    Text(run.title.replacingOccurrences(of: "\n", with: " "))
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(p.text)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    Text(run.records.isEmpty ? "no records" : "\(run.records.count) records")
                        .font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                    if let ok = run.chainOK {
                        Text(ok ? "chain ok" : "chain broken").font(ArteryFont.mono(9.5)).foregroundStyle(ok ? p.ok : p.danger)
                    }
                    Spacer()
                    Text(Self.relative(run.startedAt)).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? p.accent.opacity(0.13) : Color.clear))
            .overlay(alignment: .leading) {
                if selected { Capsule().fill(p.accent).frame(width: 2.5, height: 22).offset(x: -1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func stateDot(_ state: RunState) -> some View {
        switch state {
        case .running: Dot(p.warn, size: 7)
        case .done: Dot(p.ok, size: 7)
        case .failed: Dot(p.danger, size: 7)
        case .stopped: Dot(p.faint, size: 7)
        }
    }

    static func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: Date())
    }

    // MARK: Composer

    private var composer: some View {
        ScrollContainer {
            VStack(alignment: .leading, spacing: 16) {
                PaneHeader("New run", "One prompt, a hash-chained journal, and a verdict you can check.", palette: p)
                    .padding(.horizontal, -26)

                Card(p, padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Prompt").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.7)
                            Spacer()
                            Text("trail chat").font(ArteryFont.mono(10)).foregroundStyle(p.faint)
                        }
                        InputBox("Ask the agent to read a file, count, search, fetch…", text: $prompt,
                                 axis: .vertical, font: .system(size: 14), lines: 4...10, padding: 12)

                        HStack(alignment: .top, spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Model").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                                SelectBox(options: model.modelPickerOptions, selection: $modelName, width: 280)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Token budget").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                                InputBox("none", text: $budgetText, font: ArteryFont.mono(12), padding: 6)
                                    .frame(width: 96)
                            }
                            Spacer()
                        }

                        HStack(spacing: 12) {
                            HStack(spacing: 8) {
                                SwitchBox(isOn: $guardOn)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Guard tools").font(.system(size: 12, weight: .medium))
                                    Text("Deny by default · policy from Approvals").font(ArteryFont.label(10)).foregroundStyle(p.dim)
                                }
                            }
                            Spacer()
                            GhostButton("Demo prompt", symbol: "sparkles", palette: p) {
                                prompt = "Use the count tool on the text hello, then answer with the number."
                            }
                            PrimaryButton("Run session", symbol: "play.fill", palette: p,
                                          enabled: !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                run()
                            }
                        }
                    }
                }

                HStack(alignment: .top, spacing: 14) {
                    stepExplainer("1", "trail runs the loop", "Model calls go to local Ollama. Tool calls run in the trail binary.", p)
                    stepExplainer("2", "journal chains each step", "BLAKE3 of prev + record. Written after every step, so this view updates live.", p)
                    stepExplainer("3", "verify proves it", "trail verify recomputes the chain and replays the tool calls.", p)
                }

                if let error = model.modelsError {
                    Card(p) {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warn)
                            Text("Ollama at \(model.paths.ollamaEndpoint): \(error)").font(ArteryFont.body(12)).foregroundStyle(p.dim)
                        }
                    }
                }

                if let run = model.runs.first {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Last run").font(ArteryFont.label(10)).foregroundStyle(p.dim).tracking(0.7)
                        Button {
                            model.selectedRunID = run.id
                        } label: {
                            Card(p, padding: 12) {
                                HStack(spacing: 10) {
                                    stateDot(run.state)
                                    Text(run.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Spacer()
                                    Text("\(run.records.count) records").font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                                    Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(p.faint)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 30)
        }
    }

    private func stepExplainer(_ index: String, _ title: String, _ body: String, _ p: Palette) -> some View {
        Card(p, padding: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(index).font(ArteryFont.mono(10)).foregroundStyle(p.accent)
                Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.text)
                Text(body).font(ArteryFont.body(11)).foregroundStyle(p.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func run() {
        let budget = Int(budgetText.trimmingCharacters(in: .whitespaces)) ?? 0
        model.startRun(prompt: prompt, model: modelName, fallbacks: model.config.fallbackModels,
                       guarded: guardOn, budget: budget)
        prompt = ""
    }
}

// MARK: - Run detail

public struct RunDetailView: View {
    @ObservedObject var model: AppModel
    let run: RunSession
    let p: Palette
    @State private var selectedStep: Int?
    @State private var showResume = false
    @State private var resumePrompt = ""

    public init(model: AppModel, run: RunSession, p: Palette) {
        self.model = model
        self.run = run
        self.p = p
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if showResume { resumeRow }
            verdictBar
            Rectangle().fill(p.border).frame(height: 1)
            if run.records.isEmpty {
                if run.state == .running {
                    VStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text("Waiting for the first journaled step…").font(ArteryFont.body(12)).foregroundStyle(p.dim)
                        Text("The journal file is written after every step.").font(ArteryFont.body(11)).foregroundStyle(p.faint)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyPane("waveform.path.ecg", "No records in this journal", run.errorText.isEmpty ? "The run finished without writing a step." : run.errorText, palette: p)
                }
            } else {
                timeline
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(run.prompt.isEmpty ? URL(fileURLWithPath: run.journalPath).lastPathComponent : run.prompt)
                    .font(ArteryFont.title(20))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Badge(stateLabel, color: stateColor)
                    Text(run.model).font(ArteryFont.mono(10.5)).foregroundStyle(p.dim).lineLimit(1)
                    Text("·").foregroundStyle(p.faint)
                    Text(URL(fileURLWithPath: run.journalPath).lastPathComponent).font(ArteryFont.mono(10.5)).foregroundStyle(p.faint)
                }
            }
            Spacer(minLength: 10)
            HStack(spacing: 7) {
                if run.state == .running {
                    GhostButton("Stop", symbol: "stop.fill", palette: p) { model.stopRun(id: run.id) }
                } else {
                    GhostButton("Resume", symbol: "arrow.uturn.forward", palette: p) { showResume.toggle() }
                }
                GhostButton("Verify", symbol: "checkmark.seal", palette: p) {
                    Task { await model.verifyRun(id: run.id) }
                }
                GhostButton("Console", symbol: "doc.richtext", palette: p) {
                    model.exportConsole(id: run.id)
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private var resumeRow: some View {
        Card(p, padding: 10) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.forward").font(.system(size: 11)).foregroundStyle(p.accent)
                TextField("Continue this journal from its last step…", text: $resumePrompt)
                    .textFieldStyle(.plain).font(.system(size: 12.5))
                    .onSubmit { submitResume() }
                GhostButton("Cancel", symbol: "xmark", palette: p) { showResume = false }
                PrimaryButton("Continue", symbol: "play.fill", palette: p,
                              enabled: !resumePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    submitResume()
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 10)
    }

    private func submitResume() {
        model.resumeRun(id: run.id, prompt: resumePrompt)
        resumePrompt = ""
        showResume = false
    }

    private var stateLabel: String {
        switch run.state {
        case .running: return "running"
        case .done: return "done"
        case .failed: return "failed"
        case .stopped: return "stopped"
        }
    }

    private var stateColor: Color {
        switch run.state {
        case .running: return p.warn
        case .done: return p.ok
        case .failed: return p.danger
        case .stopped: return p.dim
        }
    }

    private var verdictBar: some View {
        Card(p, padding: 12) {
            HStack(alignment: .center, spacing: 18) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill((run.verdict?.ok == true ? p.ok : p.dim).opacity(0.15)).frame(width: 32, height: 32)
                        Image(systemName: run.verdict?.ok == true ? "checkmark.seal.fill" : "seal")
                            .foregroundStyle(run.verdict?.ok == true ? p.ok : p.dim)
                            .font(.system(size: 14))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verdictTitle).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(p.text)
                        Text(verdictSub).font(ArteryFont.mono(10)).foregroundStyle(p.dim)
                    }
                    PulseRule(color: run.verdict?.ok == true ? p.ok : p.border, height: 16).frame(width: 70)
                }
                Spacer()
                StatBlock("\(run.records.count)", "steps", palette: p)
                if run.budget > 0 {
                    StatBlock("\(run.totalTokens)/\(run.budget)", "tokens / budget", palette: p,
                              color: run.totalTokens > run.budget ? p.warn : p.text)
                } else {
                    StatBlock("\(run.totalTokens)", "tokens", palette: p)
                }
                StatBlock(String(format: "%.1f s", run.elapsed), "elapsed", palette: p)
                StatBlock(run.guarded ? "guard" : "open", "policy", palette: p, color: run.guarded ? p.accent : p.text)
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 14)
    }

    private var verdictTitle: String {
        if run.state == .running { return "Streaming the journal" }
        if let v = run.verdict { return v.ok ? "Chain verified" : "Chain check failed" }
        return "Not verified yet"
    }

    private var verdictSub: String {
        if let v = run.verdict { return "\(v.records) records · \(v.chainProblems) chain · \(v.replayProblems) replay" }
        if run.state == .running { return "trail writes the journal after each step" }
        return "Run Verify to call trail verify"
    }

    private var timeline: some View {
        ScrollViewReader { proxy in
            ScrollContainer {
                VStack(alignment: .leading, spacing: 0) {
                    if !run.finalAnswer.isEmpty {
                        answerCard
                    }
                    ForEach(Array(run.records.enumerated()), id: \.element.id) { index, record in
                        stepRow(index: index, record: record)
                            .id(record.id)
                    }
                    if run.state == .running {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.mini)
                            Text("Next step…").font(ArteryFont.mono(10.5)).foregroundStyle(p.dim)
                        }
                        .padding(.leading, 46)
                        .padding(.vertical, 12)
                    }
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 16)
            }
            .onChange(of: run.records.count) { _, _ in
                if run.state == .running, let last = run.records.last {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    private var answerCard: some View {
        Card(p, padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble.fill").font(.system(size: 10)).foregroundStyle(p.ok)
                    Text("Answer").font(ArteryFont.label(10)).foregroundStyle(p.ok).tracking(0.6)
                }
                Text(run.finalAnswer)
                    .font(.system(size: 13))
                    .foregroundStyle(p.text)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 14)
    }

    private func stepRow(index: Int, record: JournalRecord) -> some View {
        let selected = selectedStep == index
        let kindColor = p.kindColor(record.kind)
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(kindColor.opacity(selected ? 0.28 : 0.13)).frame(width: 26, height: 26)
                    Text("\(record.step)").font(ArteryFont.mono(10)).foregroundStyle(kindColor)
                }
                Rectangle().fill(p.border).frame(width: 1).frame(maxHeight: .infinity)
                    .padding(.vertical, 2)
            }
            .frame(width: 26)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Badge(record.kindLabel, color: kindColor)
                    if !record.tool.isEmpty {
                        Text(record.tool).font(ArteryFont.mono(11.5)).foregroundStyle(p.text)
                    }
                    if !record.model.isEmpty {
                        Text(record.model).font(ArteryFont.mono(9.5)).foregroundStyle(p.faint).lineLimit(1)
                    }
                    if let t = record.tokens, t > 0 {
                        Text("\(t) tok").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                    }
                    Spacer(minLength: 4)
                    Text("\(record.shortPrev) → \(record.shortHash)").font(ArteryFont.mono(9.5)).foregroundStyle(p.faint)
                }
                if !record.args.isEmpty {
                    Text(record.args)
                        .font(ArteryFont.mono(11))
                        .foregroundStyle(p.dim)
                        .lineLimit(6)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.raised.opacity(0.8), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                if !record.result.isEmpty {
                    Text(record.result)
                        .font(ArteryFont.mono(11))
                        .foregroundStyle(record.kind == "final" ? p.text : (record.denied || record.drifted ? p.danger : p.text.opacity(0.86)))
                        .lineLimit(record.kind == "final" ? 12 : 6)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if record.kind == "approval" {
                    HStack(spacing: 6) {
                        Image(systemName: record.approved ? "checkmark.shield.fill" : "xmark.shield.fill")
                            .font(.system(size: 10)).foregroundStyle(record.approved ? p.ok : p.danger)
                        Text(record.approved ? "schema pinned" : "refused").font(ArteryFont.label(10)).foregroundStyle(record.approved ? p.ok : p.danger)
                        Text(record.schemaHash).font(ArteryFont.mono(10)).foregroundStyle(p.dim).lineLimit(1).truncationMode(.middle)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background((record.approved ? p.ok : p.danger).opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
                if !record.childHash.isEmpty {
                    Text("child hash \(record.childHash)").font(ArteryFont.mono(10)).foregroundStyle(p.violet)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? kindColor.opacity(0.6) : p.border, lineWidth: 1))
            .padding(.bottom, 10)
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedStep = index }
    }
}
