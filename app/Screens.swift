import AppKit
import SwiftUI

let windowSize = CGSize(width: 520, height: 660)

struct RootView: View {
    @ObservedObject var model: AppModel
    @State private var dropTargeted = false

    private let screenChange = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .scale(scale: 0.96)).combined(with: .offset(y: 14)),
        removal: .opacity.combined(with: .scale(scale: 1.03))
    )

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            BackgroundGlow()

            switch model.phase {
            case .empty:
                EmptyScreen(model: model, targeted: dropTargeted).padding(24).transition(screenChange)
            case .ready:
                ReadyScreen(model: model).padding(24).transition(screenChange)
            case .working:
                WorkingScreen(model: model).padding(24).transition(screenChange)
            case .done:
                DoneScreen(model: model).padding(24).transition(screenChange)
            }

            if dropTargeted && model.phase != .empty && model.phase != .working {
                DropOverlay().transition(.opacity)
            }

            if let notice = model.notice {
                VStack {
                    Spacer()
                    Text(notice)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 26)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: windowSize.width, height: windowSize.height)
        .environment(\.layoutDirection, .rightToLeft)
        .dropDestination(for: URL.self) { urls, _ in
            guard model.phase != .working else { return false }
            model.add(urls)
            return true
        } isTargeted: { targeted in
            withAnimation(Theme.quickSpring) { dropTargeted = targeted }
        }
        .onOpenURL { model.add([$0]) }
    }
}

struct DropOverlay: View {
    var body: some View {
        ZStack {
            Theme.background.opacity(0.88)
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [10, 8]))
                .padding(18)
            VStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Theme.accent)
                Text("أفلت الملفات هنا")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.text)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 1. Empty: drop zone

struct EmptyScreen: View {
    @ObservedObject var model: AppModel
    var targeted: Bool

    var body: some View {
        VStack(spacing: 22) {
            Header(title: "ضغط PDF", subtitle: "صغّر حجم ملفاتك وخلّ جودتها واضحة")
            DropZone(targeted: targeted) { model.pickFiles() }
            HStack(spacing: 8) {
                Chip(symbol: "lock.fill", text: "كل شيء على جهازك")
                Chip(symbol: "textformat", text: "النص يبقى نصاً")
                Chip(symbol: "doc.on.doc.fill", text: "الأصل ما ينلمس")
            }
        }
    }
}

struct Chip: View {
    var symbol: String
    var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.accentA)
            Text(text).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.subtle).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(Capsule().fill(Theme.card.opacity(0.75)))
        .overlay(Capsule().strokeBorder(Theme.stroke.opacity(0.8)))
    }
}

struct DropZone: View {
    var targeted: Bool
    var choose: () -> Void
    @State private var marching = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.card.opacity(targeted ? 0.95 : 0.6))
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(
                    targeted ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.subtle.opacity(0.45)),
                    style: StrokeStyle(lineWidth: targeted ? 3 : 2, lineCap: .round, dash: [10, 9], dashPhase: marching ? -38 : 0)
                )
                .animation(.linear(duration: targeted ? 0.7 : 2.4).repeatForever(autoreverses: false), value: marching)

            VStack(spacing: 16) {
                DocStack(targeted: targeted)
                    .frame(height: 170)
                Text(targeted ? "أفلتها الحين" : "اسحب ملفات PDF وأفلتها هنا")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("أو")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.subtle)
                Button("اختر ملفات", action: choose)
                    .buttonStyle(AccentButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.vertical, 24)
        }
        .frame(maxHeight: .infinity)
        .scaleEffect(targeted ? 1.02 : 1)
        .onAppear { marching = true }
    }
}

/// Three paper sheets that float gently and fan out when a file is dragged over.
struct DocStack: View {
    var targeted: Bool
    @State private var floating = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.accentB.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: 110))
                .frame(width: 220, height: 220)
                .scaleEffect(targeted ? 1.15 : 1)

            Sheet(tint: Theme.accentB.opacity(0.55))
                .rotationEffect(.degrees(targeted ? -20 : -9))
                .offset(x: targeted ? -46 : -22, y: 6)
            Sheet(tint: Theme.accentA.opacity(0.55))
                .rotationEffect(.degrees(targeted ? 20 : 9))
                .offset(x: targeted ? 46 : 22, y: 6)
            Sheet(tint: nil)
                .overlay(alignment: .bottom) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 42, height: 42)
                        .overlay(
                            Image(systemName: "arrow.down")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(y: floating ? 2 : -2)
                        )
                        .shadow(color: Theme.accentA.opacity(0.4), radius: 8, y: 4)
                        .offset(y: 16)
                }
                .scaleEffect(targeted ? 1.08 : 1)
        }
        .offset(y: floating ? -7 : 5)
        .animation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: floating)
        .onAppear { floating = true }
    }
}

struct Sheet: View {
    var tint: Color?

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Theme.card)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint ?? .clear)
            )
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
            .overlay(alignment: .top) {
                if tint == nil {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("PDF")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.accent))
                        ForEach([58, 66, 44], id: \.self) { width in
                            Capsule().fill(Theme.stroke).frame(width: CGFloat(width), height: 5)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }
            }
            .frame(width: 96, height: 122)
            .shadow(color: .black.opacity(0.10), radius: 12, y: 6)
    }
}

// MARK: - 2. Ready: files + level

struct ReadyScreen: View {
    @ObservedObject var model: AppModel

    private let rowHeight: CGFloat = 58

    var body: some View {
        VStack(spacing: 16) {
            Header(title: "جاهز للضغط", subtitle: filesText(model.items.count) + " · " + sizeText(model.items.map(\.size).reduce(0, +)))

            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.items) { item in
                            FileRow(item: item) { model.remove(item) }
                                .frame(height: rowHeight)
                            if item.id != model.items.last?.id {
                                Divider().overlay(Theme.stroke.opacity(0.6)).padding(.horizontal, 14)
                            }
                        }
                    }
                }
                .frame(height: min(CGFloat(model.items.count) * rowHeight + CGFloat(max(0, model.items.count - 1)), 3 * rowHeight + 30))
                Divider().overlay(Theme.stroke)
                Button(action: model.pickFiles) {
                    VStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.accentA)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.accentA.opacity(0.12)))
                        Text("أضف ملفات أو اسحبها هنا")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.subtle)
                    }
                    .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                Text("قوة الضغط")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.subtle)
                LevelPicker(selection: $model.level)
            }

            Button(model.items.count == 1 ? "اضغط الملف" : "اضغط " + filesText(model.items.count)) { model.start() }
                .buttonStyle(AccentButtonStyle(wide: true))
                .keyboardShortcut(.defaultAction)
        }
    }
}

struct FileRow: View {
    var item: PDFItem
    var remove: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            PDFBadge()
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(sizeText(item.size))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.subtle)
            }
            Spacer(minLength: 8)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(hovering ? Theme.text : Theme.subtle)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.stroke.opacity(hovering ? 0.9 : 0.5)))
                }
                .buttonStyle(.plain)
                .help("إزالة من القائمة")
            }
        }
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

struct LevelPicker: View {
    @Binding var selection: Level
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Level.allCases) { level in
                let selected = level == selection
                Button {
                    withAnimation(Theme.quickSpring) { selection = level }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: level.symbol)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.subtle))
                            .frame(height: 28)
                            .scaleEffect(selected ? 1.12 : 1)
                        Text(level.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(level.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.subtle)
                            .lineLimit(1)
                        Text(level.detail)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(selected ? Theme.accentA : Theme.subtle)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.stroke.opacity(0.45)))
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 116)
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
                .accessibilityLabel(level.title + "، " + level.subtitle)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

// MARK: - 3. Working: progress

struct WorkingScreen: View {
    @ObservedObject var model: AppModel
    @State private var pulsing = false

    var body: some View {
        VStack(spacing: 18) {
            Header(title: "جاري الضغط", subtitle: "لا تقفل النافذة، دقايق وتخلص")

            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.accentB.opacity(0.22), .clear], center: .center, startRadius: 40, endRadius: 130))
                    .frame(width: 260, height: 260)
                    .scaleEffect(pulsing ? 1.06 : 0.94)
                    .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulsing)
                Ring(fraction: model.overallFraction)
                    .frame(width: 168, height: 168)
                CountUp(value: model.overallFraction * 100) { "\(Int($0.rounded()))%" }
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
            }
            .frame(height: 230)
            .onAppear { pulsing = true }

            VStack(spacing: 4) {
                Text(model.currentItem?.title ?? "")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(stepText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.subtle)
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 0)

            if model.items.count > 1 {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.items) { item in
                            HStack(spacing: 10) {
                                StatusDot(state: item.state)
                                Text(item.title)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(item.isFinished ? Theme.subtle : Theme.text)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 0)
                            }
                            .frame(height: 30)
                            .padding(.horizontal, 14)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .frame(height: min(CGFloat(model.items.count) * 30 + 12, 132))
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card.opacity(0.8)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
            }

            Button("إلغاء") { model.cancel() }
                .buttonStyle(SoftButtonStyle(wide: true))
                .keyboardShortcut(.cancelAction)
        }
    }

    private var stepText: String {
        guard let item = model.currentItem else { return "" }
        let position = model.items.count > 1
            ? "ملف \((model.items.firstIndex(of: item) ?? 0) + 1) من \(model.items.count) · "
            : ""
        switch item.state {
        case .working(let done, let total) where total > 0:
            return position + "صورة \(min(done + 1, total)) من \(total)"
        default:
            return position + "يقرأ الملف…"
        }
    }
}

struct StatusDot: View {
    var state: PDFItem.State

    var body: some View {
        Group {
            switch state {
            case .waiting:
                Image(systemName: "clock").foregroundStyle(Theme.subtle)
            case .reading, .working:
                Spinner()
            case .done:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success)
            case .unchanged:
                Image(systemName: "equal.circle.fill").foregroundStyle(Theme.subtle)
            case .failed:
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.warning)
            case .cancelled:
                Image(systemName: "minus.circle.fill").foregroundStyle(Theme.subtle)
            }
        }
        .font(.system(size: 14, weight: .medium))
        .frame(width: 18, height: 18)
    }
}

// MARK: - 4. Done: results

struct DoneScreen: View {
    @ObservedObject var model: AppModel
    @State private var shown = false

    private var savedFraction: Double {
        let totals = model.totals
        return totals.old > 0 ? Double(totals.old - totals.new) / Double(totals.old) : 0
    }

    var body: some View {
        let totals = model.totals
        let anyOutput = !model.outputs.isEmpty

        VStack(spacing: 16) {
            Header(
                title: anyOutput ? "تم الضغط" : "ما تغيّر شيء",
                subtitle: anyOutput ? "الملفات الجديدة بجانب الأصلية" : summaryWhenNothing
            )

            ZStack {
                if anyOutput {
                    Ring(fraction: shown ? savedFraction : 0, lineWidth: 12)
                        .frame(width: 132, height: 132)
                    VStack(spacing: 0) {
                        CountUp(value: shown ? savedFraction * 100 : 0) { "\(Int($0.rounded()))%" }
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.text)
                        Text("أصغر")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.subtle)
                    }
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white, Theme.success)
                        .background(Circle().fill(Theme.background).padding(2))
                        .scaleEffect(shown ? 1 : 0.01)
                        .offset(x: -48, y: 48)
                        .animation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.95), value: shown)
                } else {
                    Circle().fill(Theme.card).frame(width: 120, height: 120)
                        .overlay(Circle().strokeBorder(Theme.stroke))
                    Image(systemName: model.failedCount == model.items.count ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(model.failedCount == model.items.count ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(Theme.subtle))
                        .scaleEffect(shown ? 1 : 0.4)
                }
            }
            .frame(height: 140)

            if anyOutput {
                VStack(spacing: 5) {
                    HStack(spacing: 6) {
                        Text("وفّرت")
                        CountUp(value: shown ? Double(totals.old - totals.new) : 0) { sizeText(Int64($0)) }
                    }
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.text)
                    BeforeAfter(old: totals.old, new: totals.new, fontSize: 13)
                }
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        ResultRow(item: item) { model.reveal(item) }
                            .opacity(shown ? 1 : 0)
                            .offset(y: shown ? 0 : 14)
                            .animation(Theme.screenSpring.delay(0.35 + 0.07 * Double(min(index, 8))), value: shown)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)

            HStack(spacing: 10) {
                Button("ملفات جديدة") { model.reset() }
                    .buttonStyle(SoftButtonStyle(wide: true))
                if anyOutput {
                    Button("أظهر في Finder") { model.revealOutputs() }
                        .buttonStyle(AccentButtonStyle(wide: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(0.25)) { shown = true }
        }
    }

    private var summaryWhenNothing: String {
        if model.failedCount == model.items.count { return "تعذّر ضغط الملفات" }
        if model.items.contains(where: { $0.state == .cancelled }) { return "ألغيت الضغط" }
        if model.failedCount > 0 { return "السبب مكتوب تحت كل ملف" }
        return "ملفاتك خفيفة أصلاً"
    }
}

/// "18.6 م.ب ← 1.2 م.ب": old size struck through, then the new one.
struct BeforeAfter: View {
    var old: Int64
    var new: Int64
    var fontSize: CGFloat = 11.5

    var body: some View {
        HStack(spacing: 5) {
            Text(sizeText(old)).strikethrough().foregroundStyle(Theme.subtle)
            Image(systemName: "arrow.left").font(.system(size: fontSize - 2.5, weight: .bold)).foregroundStyle(Theme.subtle)
            Text(sizeText(new)).fontWeight(.semibold).foregroundStyle(Theme.text)
        }
        .font(.system(size: fontSize))
    }
}

struct ResultRow: View {
    var item: PDFItem
    var reveal: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            PDFBadge()
            VStack(alignment: .leading, spacing: 3) {
                Text(displayName)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                detail
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card.opacity(hovering ? 1 : 0.85)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(hovering ? Theme.accentA.opacity(0.5) : Theme.stroke))
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
        .onTapGesture(perform: reveal)
        .onDrag { NSItemProvider(object: fileToDrag as NSURL) }
        .help(helpText)
    }

    private var fileToDrag: URL {
        if case .done(let out, _, _, _, _) = item.state { return out }
        return item.url
    }

    private var displayName: String {
        if case .done(let out, _, _, _, _) = item.state { return out.deletingPathExtension().lastPathComponent }
        return item.title
    }

    private var helpText: String {
        switch item.state {
        case .done: return "اضغط لإظهاره في Finder، أو اسحبه لأي مكان"
        case .failed(let message): return message
        default: return item.url.path
        }
    }

    @ViewBuilder private var detail: some View {
        switch item.state {
        case .done(_, let old, let new, _, _):
            BeforeAfter(old: old, new: new)
        case .unchanged(let size, let noImages):
            Text((noImages ? "ما فيه صور" : "صوره مضغوطة أصلاً") + " · " + sizeText(size))
                .font(.system(size: 11.5)).foregroundStyle(Theme.subtle)
        case .failed(let message):
            Text(message.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } ? message : "تعذّر ضغط هذا الملف")
                .font(.system(size: 11.5)).foregroundStyle(Theme.warning).lineLimit(1)
        case .cancelled:
            Text("أُلغي قبل ما يبدأ").font(.system(size: 11.5)).foregroundStyle(Theme.subtle)
        default:
            Text(sizeText(item.size)).font(.system(size: 11.5)).foregroundStyle(Theme.subtle)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch item.state {
        case .done(_, let old, let new, _, _):
            // The left-to-right mark keeps the minus sign in front of the number in Arabic layout.
            Text(verbatim: "\u{200E}-\(Int((Double(old - new) / Double(max(old, 1)) * 100).rounded()))%")
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.success)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(Theme.success.opacity(0.14)))
        default:
            StatusDot(state: item.state)
        }
    }
}
