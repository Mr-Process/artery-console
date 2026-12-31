// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit
import ArteryCore

/// H6: the menu-bar tray card. It shows the newest failed run — good news or
/// not — with its exit classification and a way to open or retry it.
public struct TrayCardView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        let p = Palette.of(scheme)
        VStack(alignment: .leading, spacing: 10) {
            if let card = model.trayCard {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        IconGlyph("state-failed", fallback: "exclamationmark.triangle.fill", size: 12)
                            .foregroundStyle(p.danger)
                        Text("Newest failed run")
                            .font(ArteryFont.label(10))
                            .foregroundStyle(p.dim)
                        Spacer()
                    }
                    Text(card.headline)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(p.text)
                        .lineLimit(2)
                    Text(card.detail)
                        .font(ArteryFont.mono(10))
                        .foregroundStyle(card.retryable ? p.warn : p.danger)
                    HStack(spacing: 6) {
                        if card.retryable {
                            Button("Retry") {
                                model.resumeRun(id: card.id, prompt: card.headline)
                            }
                            .controlSize(.small)
                        }
                        Button("Open") {
                            model.selectedRunID = card.id
                            model.section = .runs
                            model.openWindow()
                        }
                        .controlSize(.small)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    IconGlyph("state-done", fallback: "checkmark.circle", size: 13)
                        .foregroundStyle(p.ok)
                    Text("No failed runs.")
                        .font(.system(size: 12))
                        .foregroundStyle(p.dim)
                }
            }
            Divider()
            Button("Open Artery") {
                model.openWindow()
            }
            .keyboardShortcut("o", modifiers: .command)
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(12)
        .frame(width: 260)
        .background(p.bg)
    }
}

public extension AppModel {
    /// Bring the main window forward from the tray.
    func openWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        for window in NSApplication.shared.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
            break
        }
    }
}
