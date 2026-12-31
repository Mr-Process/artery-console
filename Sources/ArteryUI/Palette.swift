// Copyright (c) 2026 NovaTerra Ventures LLC
// SPDX-License-Identifier: MIT

import SwiftUI

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

/// Artery's palette. Obsidian ground, warm ink, a crimson pulse; light mode
/// swaps to warm paper with the same accent.
public struct Palette {
    public let scheme: ColorScheme
    public let bg: Color
    public let sidebar: Color
    public let panel: Color
    public let raised: Color
    public let border: Color
    public let borderStrong: Color
    public let text: Color
    public let dim: Color
    public let faint: Color
    public let accent: Color
    public let accentSoft: Color
    public let ok: Color
    public let warn: Color
    public let danger: Color
    public let info: Color
    public let violet: Color

    public static func of(_ scheme: ColorScheme) -> Palette {
        if scheme == .dark {
            return Palette(
                scheme: scheme,
                bg: Color(hex: 0x09080A),
                sidebar: Color(hex: 0x0E0C10),
                panel: Color(hex: 0x131116),
                raised: Color(hex: 0x1A171D),
                border: Color(hex: 0x28222A),
                borderStrong: Color(hex: 0x3A303A),
                text: Color(hex: 0xF4EFEA),
                dim: Color(hex: 0x9E939C),
                faint: Color(hex: 0x6C626B),
                accent: Color(hex: 0xFF3B5C),
                accentSoft: Color(hex: 0xFF91A6),
                ok: Color(hex: 0x3DDC97),
                warn: Color(hex: 0xF2B84B),
                danger: Color(hex: 0xFF6B6B),
                info: Color(hex: 0x7DB8FF),
                violet: Color(hex: 0xB48CFF)
            )
        }
        return Palette(
            scheme: scheme,
            bg: Color(hex: 0xF7F4F2),
            sidebar: Color(hex: 0xF1ECEA),
            panel: Color(hex: 0xFFFDFC),
            raised: Color(hex: 0xFAF6F4),
            border: Color(hex: 0xE2D9D6),
            borderStrong: Color(hex: 0xCBBFBB),
            text: Color(hex: 0x1B1417),
            dim: Color(hex: 0x6E6266),
            faint: Color(hex: 0x998C90),
            accent: Color(hex: 0xD81E44),
            accentSoft: Color(hex: 0xB01436),
            ok: Color(hex: 0x0F8A5F),
            warn: Color(hex: 0xA05F00),
            danger: Color(hex: 0xC62828),
            info: Color(hex: 0x1F6FEB),
            violet: Color(hex: 0x6D40C4)
        )
    }

    public func kindColor(_ kind: String) -> Color {
        switch kind {
        case "tool": return info
        case "approval": return accent
        case "final": return ok
        case "error": return danger
        case "budget_exceeded": return warn
        case "subagent": return violet
        case "model": return accentSoft
        default: return dim
        }
    }
}

// MARK: - Type

public enum ArteryFont {
    public static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    public static func title(_ size: CGFloat = 22) -> Font { .system(size: size, weight: .semibold) }
    public static func body(_ size: CGFloat = 13) -> Font { .system(size: size) }
    public static func label(_ size: CGFloat = 11) -> Font { .system(size: size, weight: .medium) }
    public static func mono(_ size: CGFloat = 11) -> Font { .system(size: size, design: .monospaced) }
    public static func heavy(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .semibold) }
}

private struct ArterySnapshotKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// True only inside the snapshot renderer: scroll containers lay out as
    /// plain stacks so ImageRenderer draws their content.
    var arterySnapshot: Bool {
        get { self[ArterySnapshotKey.self] }
        set { self[ArterySnapshotKey.self] = newValue }
    }
}

/// A scroll view in the app, a plain stack in the snapshot renderer.
public struct ScrollContainer<Content: View>: View {
    @Environment(\.arterySnapshot) private var snapshot
    let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        if snapshot {
            content()
        } else {
            ScrollContainer { content() }.scrollIndicators(.hidden)
        }
    }
}

// MARK: - Building blocks

/// A raised card with a hairline border.
public struct Card<Content: View>: View {
    let palette: Palette
    var padding: CGFloat
    var radius: CGFloat
    @ViewBuilder let content: () -> Content

    public init(_ palette: Palette, padding: CGFloat = 14, radius: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.palette = palette
        self.padding = padding
        self.radius = radius
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}

public struct Badge: View {
    let text: String
    let color: Color
    var filled: Bool = false

    public init(_ text: String, color: Color, filled: Bool = false) {
        self.text = text
        self.color = color
        self.filled = filled
    }

    public var body: some View {
        Text(text)
            .font(ArteryFont.label(10))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(filled ? Color.black.opacity(0.85) : color)
            .background(color.opacity(filled ? 0.95 : 0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 0.5))
    }
}

public struct Dot: View {
    let color: Color
    var size: CGFloat = 7
    public init(_ color: Color, size: CGFloat = 7) {
        self.color = color
        self.size = size
    }
    public var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .overlay(Circle().strokeBorder(color.opacity(0.35), lineWidth: 2).blur(radius: 2))
    }
}

/// A hairline rule.
public struct Rule: View {
    let color: Color
    public init(_ color: Color) { self.color = color }
    public var body: some View {
        Rectangle().fill(color).frame(height: 1)
    }
}

/// The ECG-style pulse that marks a verified chain and the app's hero.
public struct PulseRule: View {
    let color: Color
    var height: CGFloat = 18

    public init(color: Color, height: CGFloat = 18) {
        self.color = color
        self.height = height
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                path.move(to: CGPoint(x: 0, y: h * 0.55))
                path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.55))
                path.addLine(to: CGPoint(x: w * 0.33, y: h * 0.22))
                path.addLine(to: CGPoint(x: w * 0.36, y: h * 0.86))
                path.addLine(to: CGPoint(x: w * 0.40, y: h * 0.42))
                path.addLine(to: CGPoint(x: w * 0.56, y: h * 0.42))
                path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.55))
                path.addLine(to: CGPoint(x: w, y: h * 0.55))
            }
            .stroke(color.opacity(0.75), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .frame(height: height)
    }
}

/// A small labelled stat used in headers.
public struct StatBlock: View {
    let palette: Palette
    let value: String
    let label: String
    let color: Color

    public init(_ value: String, _ label: String, palette: Palette, color: Color? = nil) {
        self.value = value
        self.label = label
        self.palette = palette
        self.color = color ?? palette.text
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 19, weight: .semibold)).monospacedDigit().foregroundStyle(color)
            Text(label).font(ArteryFont.label(10)).foregroundStyle(palette.dim).textCase(.uppercase).tracking(0.6)
        }
    }
}

/// Page header shared by every section.
public struct PaneHeader<Trailing: View>: View {
    let palette: Palette
    let title: String
    let subtitle: String
    @ViewBuilder let trailing: () -> Trailing

    public init(_ title: String, _ subtitle: String, palette: Palette, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.palette = palette
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(ArteryFont.title(24)).foregroundStyle(palette.text)
                Text(subtitle).font(ArteryFont.body(12)).foregroundStyle(palette.dim)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.horizontal, 26)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }
}

public extension PaneHeader where Trailing == EmptyView {
    init(_ title: String, _ subtitle: String, palette: Palette) {
        self.init(title, subtitle, palette: palette) { EmptyView() }
    }
}

/// Accent-filled primary button.
public struct PrimaryButton: View {
    let palette: Palette
    let title: String
    let symbol: String
    var enabled: Bool = true
    let action: () -> Void

    public init(_ title: String, symbol: String = "play.fill", palette: Palette, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.palette = palette
        self.enabled = enabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12.5, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(enabled ? Color.white : palette.faint)
            .background(enabled ? palette.accent : palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.accent.opacity(enabled ? 0.0 : 0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

public struct GhostButton: View {
    let palette: Palette
    let title: String
    let symbol: String
    var enabled: Bool = true
    let action: () -> Void

    public init(_ title: String, symbol: String, palette: Palette, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.palette = palette
        self.enabled = enabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(enabled ? palette.text : palette.faint)
            .background(palette.raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Mono hash with a copy affordance.
public struct HashText: View {
    let text: String
    let palette: Palette
    var size: CGFloat = 10.5

    public init(_ text: String, palette: Palette, size: CGFloat = 10.5) {
        self.text = text
        self.palette = palette
        self.size = size
    }

    public var body: some View {
        Text(text)
            .font(ArteryFont.mono(size))
            .foregroundStyle(palette.dim)
            .textSelection(.enabled)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

/// Empty state used across panes.
public struct EmptyPane: View {
    let palette: Palette
    let symbol: String
    let title: String
    let message: String

    public init(_ symbol: String, _ title: String, _ message: String, palette: Palette) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.palette = palette
    }

    public var body: some View {
        VStack(spacing: 10) {
            QuietBreath {
                Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(palette.accent.opacity(0.85))
            }
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.text)
            Text(message).font(ArteryFont.body(12)).foregroundStyle(palette.dim)
                .multilineTextAlignment(.center).frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}

// MARK: - Snapshot-aware controls
// AppKit-backed controls (TextField, Picker, Toggle) do not draw in
// ImageRenderer, so the snapshot renderer swaps in drawn equivalents.

public struct InputBox: View {
    @Environment(\.arterySnapshot) private var snapshot
    @Environment(\.colorScheme) private var scheme
    let placeholder: String
    @Binding var text: String
    var axis: Axis = .horizontal
    var font: Font = ArteryFont.body(13)
    var lines: ClosedRange<Int> = 1...1
    var padding: CGFloat = 10

    public init(_ placeholder: String, text: Binding<String>, axis: Axis = .horizontal,
                font: Font = ArteryFont.body(13), lines: ClosedRange<Int> = 1...1, padding: CGFloat = 10) {
        self.placeholder = placeholder
        self._text = text
        self.axis = axis
        self.font = font
        self.lines = lines
        self.padding = padding
    }

    public var body: some View {
        let p = Palette.of(scheme)
        Group {
            if snapshot {
                Text(text.isEmpty ? placeholder : text)
                    .font(font)
                    .foregroundStyle(text.isEmpty ? p.faint : p.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                TextField(placeholder, text: $text, axis: axis)
                    .textFieldStyle(.plain)
                    .font(font)
                    .lineLimit(lines)
            }
        }
        .padding(padding)
        .background(p.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.border, lineWidth: 1))
    }
}

public struct SelectBox: View {
    @Environment(\.arterySnapshot) private var snapshot
    @Environment(\.colorScheme) private var scheme
    let options: [String]
    @Binding var selection: String
    var width: CGFloat? = 240

    public init(options: [String], selection: Binding<String>, width: CGFloat? = 240) {
        self.options = options
        self._selection = selection
        self.width = width
    }

    public var body: some View {
        let p = Palette.of(scheme)
        Group {
            if snapshot {
                HStack(spacing: 6) {
                    Text(selection.isEmpty ? (options.first ?? "select") : selection)
                        .font(ArteryFont.mono(11.5)).foregroundStyle(p.text).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8)).foregroundStyle(p.faint)
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(p.raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(p.border, lineWidth: 1))
            } else {
                Picker("", selection: $selection) {
                    ForEach(options, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}

/// A drawn switch: real Toggle in the app, capsule in the snapshot.
public struct SwitchBox: View {
    @Environment(\.arterySnapshot) private var snapshot
    @Environment(\.colorScheme) private var scheme
    @Binding var isOn: Bool

    public init(isOn: Binding<Bool>) {
        self._isOn = isOn
    }

    public var body: some View {
        let p = Palette.of(scheme)
        if snapshot {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? p.accent : p.borderStrong.opacity(0.6)).frame(width: 30, height: 17)
                Circle().fill(Color.white.opacity(0.95)).frame(width: 13, height: 13).padding(2)
            }
            .frame(width: 30, height: 17)
        } else {
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}
