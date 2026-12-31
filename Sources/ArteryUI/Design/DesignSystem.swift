// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI
import AppKit

// MARK: - Glyphs

/// Loads the custom 24 px SVG icon set (embedded from docs/icons) as AppKit
/// template images so `.foregroundStyle` tints them in either scheme.
public enum ArteryGlyph {
    public static func image(_ name: String, pointSize: CGFloat = 24) -> NSImage? {
        guard let svg = ArteryIconData.svg[name], let img = NSImage(data: Data(svg.utf8)) else { return nil }
        img.isTemplate = true
        img.size = NSSize(width: pointSize, height: pointSize)
        return img
    }
}

/// A custom SVG glyph, falling back to the closest SF Symbol if the asset is
/// missing. Same 24 px grid, 1.75 stroke, round caps across the whole set.
public struct IconGlyph: View {
    let name: String
    let fallback: String
    var size: CGFloat = 14
    var weight: Font.Weight = .medium

    public init(_ name: String, fallback: String, size: CGFloat = 14, weight: Font.Weight = .medium) {
        self.name = name
        self.fallback = fallback
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        if let img = ArteryGlyph.image(name, pointSize: size) {
            Image(nsImage: img)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallback)
                .font(.system(size: size * 0.82, weight: weight))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - The Artery mark (geometry shared by the app and the launch view)

/// "The vessel that carries the agent": an open arterial ring, a pulse
/// flowing through its lumen and out the opening, and the agent as a gold
/// droplet leaving the vessel. Drawn on a 64-unit grid.
public enum ArteryMarkShape {
    static let grid: CGFloat = 64

    private static func fit(_ size: CGSize) -> CGAffineTransform {
        CGAffineTransform(scaleX: size.width / grid, y: size.height / grid)
    }

    public static func ring(in size: CGSize) -> Path {
        var p = Path()
        let c = CGPoint(x: 30, y: 32), r: CGFloat = 22
        let a0 = 22.0 * .pi / 180
        let a1 = 2 * .pi - a0
        let steps = 72
        for i in 0...steps {
            let a = a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p.applying(fit(size))
    }

    public static func pulse(in size: CGSize) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 13, y: 32))
        p.addLine(to: CGPoint(x: 22, y: 32))
        p.addLine(to: CGPoint(x: 26.5, y: 21))
        p.addLine(to: CGPoint(x: 32, y: 44))
        p.addLine(to: CGPoint(x: 36.5, y: 29))
        p.addLine(to: CGPoint(x: 44, y: 29))
        p.addCurve(to: CGPoint(x: 50.4, y: 21.2),
                   control1: CGPoint(x: 47, y: 29), control2: CGPoint(x: 48.4, y: 24.6))
        return p.applying(fit(size))
    }

    public static func drop(in size: CGSize) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 55.2, y: 7.2))
        p.addCurve(to: CGPoint(x: 60.6, y: 17.2),
                   control1: CGPoint(x: 55.2, y: 7.2), control2: CGPoint(x: 60.6, y: 13.6))
        p.addArc(center: CGPoint(x: 55.2, y: 17.2), radius: 5.4,
                 startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p.applying(fit(size))
    }
}

/// The Artery mark. `live` runs a gold comet along the pulse (a run is
/// streaming); `progress` draws the mark in for a launch. Reduce Motion and
/// the snapshot renderer both get a still frame.
public struct ArteryMark: View {
    public var size: CGFloat
    public var live: Bool
    public var progress: CGFloat

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arterySnapshot) private var snapshot

    public init(size: CGFloat = 32, live: Bool = false, progress: CGFloat = 1) {
        self.size = size
        self.live = live
        self.progress = progress
    }

    public var body: some View {
        let animate = live && !reduceMotion && !snapshot
        Group {
            if snapshot {
                frame(0, animate: false)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animate)) { ctx in
                    frame(ctx.date.timeIntervalSinceReferenceDate, animate: animate)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func frame(_ time: TimeInterval, animate: Bool) -> some View {
        let p = Palette.of(scheme)
        return Canvas { context, sz in
            let w = sz.width
            let h = sz.height

            // Vessel ring — draws in first.
            let ringProg = min(1, progress / 0.7)
            if ringProg > 0 {
                var stroke = StrokeStyle(lineWidth: w * 6 / 64, lineCap: .round)
                context.stroke(
                    ArteryMarkShape.ring(in: sz).trimmedPath(from: 0, to: ringProg),
                    with: .linearGradient(
                        Gradient(colors: [p.accentSoft, p.accent, p.accent.opacity(0.72)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: w, y: h)),
                    style: stroke)
                stroke.lineWidth = w * 6 / 64
            }

            // Pulse — draws through the lumen.
            let pulseProg = max(0, min(1, (progress - 0.2) / 0.6))
            if pulseProg > 0 {
                let pulse = ArteryMarkShape.pulse(in: sz)
                context.stroke(
                    pulse.trimmedPath(from: 0, to: pulseProg),
                    with: .color(p.text),
                    style: StrokeStyle(lineWidth: w * 3.2 / 64, lineCap: .round, lineJoin: .round))

                // Live: the agent travels the pulse as a gold comet.
                if animate {
                    let t = CGFloat((time * 0.55).truncatingRemainder(dividingBy: 1.0))
                    let seg = pulse.trimmedPath(from: t, to: min(1, t + 0.14))
                    context.stroke(
                        seg,
                        with: .color(p.warn),
                        style: StrokeStyle(lineWidth: w * 3.2 / 64, lineCap: .round, lineJoin: .round))
                }
            }

            // Agent droplet — lands last.
            let dropProg = max(0, min(1, (progress - 0.6) / 0.4))
            if dropProg > 0 {
                context.opacity = dropProg
                context.fill(
                    ArteryMarkShape.drop(in: sz),
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xFFE3A6), p.warn]),
                        startPoint: CGPoint(x: w * 0.78, y: 0),
                        endPoint: CGPoint(x: w, y: h * 0.36)))
                context.opacity = 1
            }
        }
    }
}

/// Launch / loading: the vessel, the pulse and the agent draw in once, then
/// the wordmark appears.
public struct ArteryLaunchView: View {
    private var fixedProgress: CGFloat?

    @State private var progress: CGFloat = 0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(progress: CGFloat? = nil) {
        self.fixedProgress = progress
    }

    public var body: some View {
        let p = Palette.of(scheme)
        VStack(spacing: 16) {
            ArteryMark(size: 108, progress: progress)
            VStack(spacing: 3) {
                Text("Artery")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(p.text)
                Text("Waking the blood engines")
                    .font(ArteryFont.label(11))
                    .tracking(1.2)
                    .foregroundStyle(p.dim)
            }
            .opacity(Double(max(0, min(1, (progress - 0.42) / 0.4))))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(p.bg)
        .onAppear {
            if let fixedProgress { progress = fixedProgress; return }
            if reduceMotion { progress = 1; return }
            withAnimation(.easeInOut(duration: 0.9)) { progress = 1 }
        }
    }
}

// MARK: - Chain seal

/// The verdict seal. Its rim sweeps once when a chain is verified (or fails),
/// so the check reads as an event rather than a static glyph.
public struct ChainSeal: View {
    let ok: Bool?
    var size: CGFloat = 32

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arterySnapshot) private var snapshot
    @State private var sweep: CGFloat = 0

    public init(ok: Bool?, size: CGFloat = 32) {
        self.ok = ok
        self.size = size
    }

    private var color: Color {
        let p = Palette.of(scheme)
        if ok == true { return p.ok }
        if ok == false { return p.danger }
        return p.dim
    }

    public var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.14)).frame(width: size, height: size)
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size - 6, height: size - 6)
            IconGlyph(ok == true ? "state-done" : (ok == false ? "state-failed" : "state-waiting"),
                      fallback: ok == true ? "checkmark.seal.fill" : "seal",
                      size: size * 0.52)
                .foregroundStyle(color)
        }
        .onAppear { run() }
        .onChange(of: ok) { _, _ in run() }
    }

    private func run() {
        if reduceMotion || snapshot { sweep = 1; return }
        sweep = 0
        withAnimation(.easeOut(duration: 0.45)) { sweep = 1 }
    }
}

// MARK: - Journal reveal

/// A step slides up and fades in as the journal grows. Small, staggered,
/// capped so a long journal does not crawl.
public struct StepReveal: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arterySnapshot) private var snapshot
    @State private var shown = false

    public func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)
            .onAppear {
                if reduceMotion || snapshot { shown = true; return }
                withAnimation(.easeOut(duration: 0.22).delay(Double(min(index, 6)) * 0.035)) {
                    shown = true
                }
            }
    }
}

public extension View {
    /// Staggered journal-step reveal.
    func stepReveal(_ index: Int) -> some View { modifier(StepReveal(index: index)) }
}

// MARK: - Quiet breathing (empty states)

/// A slow, low-amplitude breath so an empty pane feels alive without pulling
/// the eye. Still under Reduce Motion.
public struct QuietBreath<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.arterySnapshot) private var snapshot
    @State private var inhale = false
    let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        content()
            .scaleEffect(inhale ? 1.045 : 1.0)
            .opacity(inhale ? 0.95 : 0.72)
            .onAppear {
                guard !reduceMotion, !snapshot else { return }
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { inhale = true }
            }
    }
}
