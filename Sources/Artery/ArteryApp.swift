// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ArteryCore
import ArteryUI

final class ArteryAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct ArteryApp: App {
    @NSApplicationDelegateAdaptor(ArteryAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Artery") {
            ZStack {
                RootView(model: model)
                    .task {
                        if !model.bootstrapped { await model.bootstrap() }
                    }
                if !model.bootstrapped {
                    ArteryLaunchView()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.3), value: model.bootstrapped)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 920)
        .commands {
            ArteryCommands(model: model)
        }

        MenuBarExtra {
            TrayCardView(model: model)
        } label: {
            // 18 pt template glyph from the custom set; SF Symbol fallback.
            if let img = ArteryGlyph.image(model.trayCard == nil ? "menubar" : "state-failed", pointSize: 18) {
                Image(nsImage: img).renderingMode(.template)
            } else {
                Image(systemName: model.trayCard == nil ? "waveform.path.ecg" : "exclamationmark.triangle.fill")
            }
        }
        .menuBarExtraStyle(.window)
    }
}

struct ArteryCommands: Commands {
    @ObservedObject var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Run") {
                model.section = .runs
                model.selectedRunID = nil
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("New Chat") {
                model.section = .chat
                model.newChatSession()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Divider()

            Button("Open Journal…") { openJournal() }
                .keyboardShortcut("o", modifiers: .command)
        }

        CommandMenu("Run") {
            Button("Stop Run") { if let id = model.selectedRun?.id { model.stopRun(id: id) } }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(model.selectedRun?.state != .running)
            Divider()
            Button("Verify Chain") {
                if let id = model.selectedRun?.id { Task { await model.verifyRun(id: id) } }
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(model.selectedRun == nil)
            Button("Export Console HTML") {
                if let id = model.selectedRun?.id { model.exportConsole(id: id) }
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(model.selectedRun == nil)
            Divider()
            Button("Refresh Models") { Task { await model.refreshModels() } }
                .keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Refresh Board") { Task { await model.refreshBoard() } }
        }

        CommandMenu("Go") {
            ForEach(Array(SidebarSection.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) {
                    model.section = section
                }
                .keyboardShortcut(index < 9 ? KeyEquivalent(Character("\(index + 1)")) : KeyEquivalent(" "),
                                  modifiers: index < 9 ? .command : [.command, .option])
                .disabled(index >= 9)
            }
        }

        CommandGroup(replacing: .help) {
            Link("Artery on GitHub", destination: URL(string: "https://github.com/Mr-Process/artery-console")!)
            Link("Blood agent stack — trail", destination: URL(string: "https://github.com/Mr-Process/trail")!)
        }
    }

    private func openJournal() {
        let panel = NSOpenPanel()
        panel.title = "Open a trail journal"
        panel.allowedContentTypes = [UTType.json, UTType.plainText]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            _ = model.openJournal(path: url.path)
        }
    }
}
