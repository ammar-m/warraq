import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    /// A colour that follows the window's light / dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

enum Theme {
    static let background = Color(light: 0xF6F3EF, dark: 0x141416)
    static let card = Color(light: 0xFFFFFF, dark: 0x212124)
    static let stroke = Color(light: 0xE5DFD7, dark: 0x35353B)
    static let text = Color(light: 0x1D1B19, dark: 0xF4F2EF)
    static let subtle = Color(light: 0x7C766E, dark: 0x9D9992)
    static let accentA = Color(light: 0xEE4238, dark: 0xFF5C50)
    static let accentB = Color(light: 0xFF8A3D, dark: 0xFF9C55)
    static let success = Color(light: 0x1C9A5E, dark: 0x3FCB8A)
    static let warning = Color(light: 0xC77A0A, dark: 0xF0A93B)

    static let accent = LinearGradient(colors: [accentA, accentB], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let screenSpring = Animation.spring(response: 0.5, dampingFraction: 0.86)
    static let quickSpring = Animation.spring(response: 0.32, dampingFraction: 0.72)
}

// MARK: - Text helpers

func sizeText(_ bytes: Int64) -> String {
    let value = Double(bytes)
    if value < 1024 { return "\(bytes) بايت" }
    if value < 1024 * 1024 { return String(format: "%.0f ك.ب", value / 1024) }
    if value < 1024 * 1024 * 1024 { return String(format: "%.1f م.ب", value / 1_048_576) }
    return String(format: "%.2f ج.ب", value / 1_073_741_824)
}

/// Arabic plural for a number of files.
func filesText(_ count: Int) -> String {
    switch count {
    case 1: return "ملف واحد"
    case 2: return "ملفين"
    case 3...10: return "\(count) ملفات"
    default: return "\(count) ملف"
    }
}

/// Arabic plural for a number of pages.
func pagesText(_ count: Int) -> String {
    switch count {
    case 1: return "صفحة واحدة"
    case 2: return "صفحتين"
    case 3...10: return "\(count) صفحات"
    default: return "\(count) صفحة"
    }
}

/// Arabic plural for a number of images.
func imagesText(_ count: Int) -> String {
    switch count {
    case 1: return "صورة واحدة"
    case 2: return "صورتين"
    case 3...10: return "\(count) صور"
    default: return "\(count) صورة"
    }
}

// MARK: - Buttons

struct AccentButtonStyle: ButtonStyle {
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        AccentButtonBody(configuration: configuration, wide: wide)
    }
}

private struct AccentButtonBody: View {
    let configuration: ButtonStyle.Configuration
    var wide: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(height: 46)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent))
            .shadow(
                color: Theme.accentA.opacity(configuration.isPressed ? 0.18 : 0.32),
                radius: configuration.isPressed ? 4 : 12,
                y: configuration.isPressed ? 2 : 6
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.quickSpring, value: configuration.isPressed)
            .saturation(isEnabled ? 1 : 0.15)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

struct SoftButtonStyle: ButtonStyle {
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .frame(height: 46)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.quickSpring, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

// MARK: - Small animated pieces

/// A number that counts up or down smoothly when it changes inside an animation.
struct CountUp: View, Animatable {
    var value: Double
    var format: (Double) -> String

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(format(value)).monospacedDigit()
    }
}

struct Ring: View {
    var fraction: Double
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(Theme.stroke.opacity(0.7), lineWidth: lineWidth)
            ClockwiseCircle()
                .trim(from: 0, to: min(1, max(0.002, fraction)))
                .stroke(
                    AngularGradient(
                        colors: [Theme.accentB, Theme.accentA, Theme.accentB],
                        center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
        }
        // Progress always starts at 12 o'clock and runs clockwise, even in Arabic layout.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A circle whose path starts at the top and runs clockwise, so `trim` fills it like a clock.
struct ClockwiseCircle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false
        )
        return path
    }
}

struct Spinner: View {
    @State private var spinning = false

    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.78)
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .frame(width: 16, height: 16)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}

/// Soft colour blobs that drift slowly behind every screen.
struct BackgroundGlow: View {
    @State private var drift = false

    var body: some View {
        ZStack {
            blob(Theme.accentB, size: 420)
                .offset(x: drift ? -150 : -110, y: drift ? -250 : -290)
            blob(Theme.accentA, size: 380)
                .offset(x: drift ? 170 : 130, y: drift ? 290 : 250)
        }
        .animation(.easeInOut(duration: 7).repeatForever(autoreverses: true), value: drift)
        .onAppear { drift = true }
        .allowsHitTesting(false)
    }

    private func blob(_ color: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.20), color.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }
}

/// The little red "PDF" tile used beside file names.
struct PDFBadge: View {
    /// File extension shown on the tile ("pdf", "docx", ...).
    var label = "pdf"
    var size: CGFloat = 38

    var body: some View {
        let text = String((label.isEmpty ? "pdf" : label).uppercased().prefix(4))
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(Theme.accent)
            .frame(width: size, height: size)
            .overlay(
                Text(verbatim: text)
                    .font(.system(size: size * (text.count > 3 ? 0.235 : 0.29), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            )
    }
}

struct Header: View {
    var title: String
    var subtitle: String
    var symbol = "doc.fill"
    /// When set, a back button is shown before the title.
    var back: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let back {
                Button(action: back) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 42, height: 42)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("رجوع للرئيسية")
                .accessibilityLabel("رجوع للرئيسية")
            } else {
                IconTile(symbol: symbol)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.subtle)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if back != nil { IconTile(symbol: symbol) }
        }
    }
}

struct IconTile: View {
    var symbol: String
    var size: CGFloat = 42

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
            .fill(Theme.accent)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundStyle(.white)
            )
            .shadow(color: Theme.accentA.opacity(0.3), radius: 8, y: 4)
    }
}

/// A row of selectable cards (compression level, split mode, ...).
struct ChoiceCards: View {
    var choices: [Choice]
    @Binding var selection: String
    var height: CGFloat = 116
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 10) {
            ForEach(choices) { choice in
                let selected = choice.id == selection
                Button {
                    withAnimation(Theme.quickSpring) { selection = choice.id }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: choice.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.subtle))
                            .frame(height: 27)
                            .scaleEffect(selected ? 1.12 : 1)
                        Text(choice.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(choice.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.subtle)
                            .lineLimit(1)
                        if let detail = choice.detail {
                            Text(detail)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(selected ? Theme.accentA : Theme.subtle)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.stroke.opacity(0.45)))
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Theme.accentA.opacity(0.07))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2))
                                .matchedGeometryEffect(id: "selected", in: highlight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title + "، " + choice.subtitle)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
