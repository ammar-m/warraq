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
            case .home:
                HomeScreen(model: model, targeted: dropTargeted).padding(24).transition(screenChange)
            case .setup:
                SetupScreen(model: model, targeted: dropTargeted).padding(24).transition(screenChange)
            case .working:
                WorkingScreen(model: model).padding(24).transition(screenChange)
            case .done:
                if model.tool == .compress {
                    CompressDoneScreen(model: model).padding(24).transition(screenChange)
                } else {
                    JobDoneScreen(model: model).padding(24).transition(screenChange)
                }
            }

            if dropTargeted && showsDropOverlay {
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

    /// The home screen and empty tool screens have their own drop zone that reacts instead.
    private var showsDropOverlay: Bool {
        switch model.phase {
        case .home, .working: return false
        case .setup: return !model.items.isEmpty
        case .done: return true
        }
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

// MARK: - 1. Home: pick a tool

struct HomeScreen: View {
    @ObservedObject var model: AppModel
    var targeted: Bool

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(spacing: 16) {
            Header(
                title: "ورّاق",
                subtitle: model.items.isEmpty ? "أدوات PDF على جهازك: اختر أداة أو اسحب ملفاتك" : "اختر وش تسوي بالملفات",
                symbol: "doc.fill"
            )
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Tool.allCases) { tool in
                    ToolCard(tool: tool, dimmed: !model.items.isEmpty && !model.items.contains { tool.extensions.contains($0.fileExtension) }) {
                        model.choose(tool)
                    }
                }
            }
            HomeDropArea(model: model, targeted: targeted)
        }
    }
}

struct ToolCard: View {
    var tool: Tool
    /// The waiting files are of a type this tool cannot open.
    var dimmed = false
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(symbol: tool.symbol, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(Theme.text)
                    Text(tool.subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.subtle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 66)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(hovering ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.stroke), lineWidth: hovering ? 2 : 1)
            )
            .shadow(color: .black.opacity(hovering ? 0.10 : 0), radius: 14, y: 8)
            .scaleEffect(hovering ? 1.025 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(dimmed ? 0.4 : 1)
        .onHover { inside in withAnimation(Theme.quickSpring) { hovering = inside } }
    }
}

/// Bottom of the home screen: a drop zone, or the files waiting for a tool.
struct HomeDropArea: View {
    @ObservedObject var model: AppModel
    var targeted: Bool
    @State private var marching = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.card.opacity(targeted ? 0.95 : 0.55))
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    targeted || !model.items.isEmpty ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.subtle.opacity(0.45)),
                    style: StrokeStyle(lineWidth: targeted ? 3 : 2, lineCap: .round, dash: [10, 9], dashPhase: marching ? -38 : 0)
                )
                .animation(.linear(duration: targeted ? 0.7 : 2.4).repeatForever(autoreverses: false), value: marching)

            if model.items.isEmpty {
                HStack(spacing: 4) {
                    DocStack(targeted: targeted)
                        .scaleEffect(0.62)
                        .frame(width: 150, height: 120)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(targeted ? "أفلتها الحين" : "اسحب ملفاتك وأفلتها هنا")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text("ملفات PDF أو Word أو صور")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.subtle)
                        Button("اختر ملفات") { model.pickFiles() }
                            .buttonStyle(SoftButtonStyle())
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
            } else {
                VStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white, Theme.success)
                    Text(filesText(model.items.count) + " جاهزة")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(model.items.map(\.title).prefix(3).joined(separator: "، ") + (model.items.count > 3 ? "…" : ""))
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.subtle)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 24)
                    Text("اختر الأداة من فوق")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.accentA)
                    Button("إلغاء الملفات") { model.goHome() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.subtle)
                }
                .padding(.vertical, 10)
            }
        }
        .frame(maxHeight: .infinity)
        .scaleEffect(targeted ? 1.015 : 1)
        .onAppear { marching = true }
    }
}

struct DropZone: View {
    var targeted: Bool
    var hint: String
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
                Text(targeted ? "أفلتها الحين" : hint)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("أو")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.subtle)
                Button("اختر من الجهاز", action: choose)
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

// MARK: - 2. Setup: files + the tool's options

struct SetupScreen: View {
    @ObservedObject var model: AppModel
    var targeted: Bool

    var body: some View {
        VStack(spacing: 14) {
            Header(title: model.tool.setupTitle, subtitle: subtitle, symbol: model.tool.symbol) { model.goHome() }

            if model.items.isEmpty {
                DropZone(targeted: targeted, hint: model.tool.dropHint) { model.pickFiles() }
            } else {
                switch model.tool {
                case .compress:
                    FilesCard(model: model, ordered: false)
                    CompressOptions(model: model)
                case .merge:
                    FilesCard(model: model, ordered: true)
                    Text("الملفات تندمج بالترتيب اللي فوق. استخدم الأسهم لتغييره.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.subtle)
                case .fromImages:
                    FilesCard(model: model, ordered: true)
                    Text("كل صورة تصير صفحة، بالترتيب اللي فوق، وبجودتها الأصلية.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.subtle)
                case .toImages:
                    SingleFileCard(model: model)
                    OptionGroup(title: "دقة الصور") {
                        ChoiceCards(
                            choices: [
                                Choice(id: "100", symbol: "iphone", title: "خفيفة", subtitle: "للجوال والمشاركة", detail: "100 dpi"),
                                Choice(id: "150", symbol: "desktopcomputer", title: "عادية", subtitle: "للعرض على الشاشة", detail: "150 dpi"),
                                Choice(id: "300", symbol: "printer", title: "عالية", subtitle: "للطباعة", detail: "300 dpi"),
                            ],
                            selection: Binding(get: { "\(model.imageDPI)" }, set: { model.imageDPI = Int($0) ?? 150 })
                        )
                    }
                    InfoLine(text: "كل صفحة تطلع صورة JPG في مجلد جديد بجانب الملف.")
                    Spacer(minLength: 0)
                case .split:
                    SingleFileCard(model: model)
                    SplitOptions(model: model)
                    Spacer(minLength: 0)
                case .pages:
                    SingleFileCard(model: model)
                    PagesEditor(model: model)
                case .toPDF:
                    FilesCard(model: model, ordered: false)
                    NoteCard(symbol: "info.circle.fill", text: "ملف الـ PDF يطلع بجانب الأصلي وبنفس الاسم. التحويل يتم عبر LibreOffice في الخلفية.")
                case .toWord:
                    FilesCard(model: model, ordered: false)
                    NoteCard(symbol: "exclamationmark.triangle.fill", text: "النص يطلع قابلاً للتعديل لكن داخل مربعات نصية، والجداول والتنسيق المعقّد قد تتغيّر. الملفات الممسوحة ضوئياً (صور) ما يطلع منها نص.")
                }

                VStack(spacing: 6) {
                    Button(model.actionTitle) { model.start() }
                        .buttonStyle(AccentButtonStyle(wide: true))
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.blocker != nil)
                    if let blocker = model.blocker {
                        Text(blocker)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.subtle)
                            .transition(.opacity)
                    }
                }
            }
        }
    }

    private var subtitle: String {
        if model.items.isEmpty { return model.tool.subtitle }
        let size = sizeText(model.items.map(\.size).reduce(0, +))
        if model.tool == .fromImages { return imagesText(model.items.count) + " · " + size }
        if model.tool.multiple { return filesText(model.items.count) + " · " + size }
        return model.pageCount > 0 ? pagesText(model.pageCount) + " · " + size : size
    }
}

/// A short explanation shown above the action button.
struct NoteCard: View {
    var symbol: String
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Theme.warning)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.subtle)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }
}

struct OptionGroup<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.subtle)
            content
        }
    }
}

/// Compression: a level, or a size to fit, plus optional grayscale.
struct CompressOptions: View {
    @ObservedObject var model: AppModel

    private let targets: [(kb: Int?, label: String)] = [
        (nil, "بدون"), (500, "500 ك.ب"), (1024, "1 م.ب"), (2048, "2 م.ب"), (5120, "5 م.ب"),
    ]

    var body: some View {
        let fitting = model.compressTargetKB != nil
        VStack(alignment: .leading, spacing: 10) {
            Text(fitting ? "قوة الضغط: يختارها التطبيق حسب الحجم" : "قوة الضغط")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.subtle)
            ChoiceCards(
                choices: Level.allCases.map(\.choice),
                selection: Binding(get: { model.level.rawValue }, set: { model.level = Level(rawValue: $0) ?? .medium }),
                height: 104
            )
            .opacity(fitting ? 0.35 : 1)
            .disabled(fitting)

            HStack(spacing: 6) {
                Text("أقصى حجم")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.subtle)
                Spacer(minLength: 4)
                ForEach(targets, id: \.label) { target in
                    let selected = model.compressTargetKB == target.kb
                    Button {
                        withAnimation(Theme.quickSpring) { model.compressTargetKB = target.kb }
                    } label: {
                        Text(target.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selected ? Color.white : Theme.text)
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(Capsule().fill(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.card)))
                            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.stroke))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("أقصى حجم " + target.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            Toggle(isOn: $model.compressGray) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("حوّل الصور لرمادي")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Text("أصغر بكثير، ومناسب للمستندات والأوراق الممسوحة")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.subtle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Theme.accentA)
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
        }
    }
}

/// List of files with an "add more" area that fills the remaining height.
struct FilesCard: View {
    @ObservedObject var model: AppModel
    /// Shows position numbers and up / down arrows (merge).
    var ordered: Bool

    private let rowHeight: CGFloat = 58

    var body: some View {
        let count = model.items.count
        let visibleRows = ordered ? 6 : 2
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                        FileRow(
                            item: item,
                            position: ordered ? index + 1 : nil,
                            moveUp: ordered && index > 0 ? { model.move(item, by: -1) } : nil,
                            moveDown: ordered && index < count - 1 ? { model.move(item, by: 1) } : nil,
                            remove: { model.remove(item) }
                        )
                        .frame(height: rowHeight)
                        if index < count - 1 {
                            Divider().overlay(Theme.stroke.opacity(0.6)).padding(.horizontal, 14)
                        }
                    }
                }
            }
            .frame(height: min(CGFloat(count) * rowHeight + CGFloat(max(0, count - 1)), CGFloat(visibleRows) * rowHeight + 30))
            Divider().overlay(Theme.stroke)
            Button(action: model.pickFiles) {
                VStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.accentA)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.accentA.opacity(0.12)))
                    Text(model.tool == .fromImages ? "أضف صوراً أو اسحبها هنا" : "أضف ملفات أو اسحبها هنا")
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
    }
}

/// The one file a single-file tool works on.
struct SingleFileCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let item = model.items.first {
            FileRow(item: item, remove: { model.remove(item) })
                .frame(height: 58)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
        }
    }
}

struct FileRow: View {
    var item: PDFItem
    var position: Int?
    var moveUp: (() -> Void)?
    var moveDown: (() -> Void)?
    var remove: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            if let position {
                Text(verbatim: "\(position)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accentA)
                    .frame(width: 22)
            }
            PDFBadge(label: item.fileExtension)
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
            if position != nil {
                HStack(spacing: 4) {
                    RoundIconButton(symbol: "chevron.up", help: "قدّمه", action: moveUp)
                    RoundIconButton(symbol: "chevron.down", help: "أخّره", action: moveDown)
                }
            }
            if let remove {
                RoundIconButton(symbol: "xmark", help: "إزالة من القائمة", action: remove)
            }
        }
        .padding(.horizontal, 14)
        .contentShape(Rectangle())
    }
}

struct RoundIconButton: View {
    var symbol: String
    var help: String
    /// nil draws the button dimmed and inactive.
    var action: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        Button(action: { action?() }) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering && action != nil ? Theme.text : Theme.subtle)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.stroke.opacity(hovering && action != nil ? 0.9 : 0.5)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .opacity(action == nil ? 0.35 : 1)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: Split options

struct SplitOptions: View {
    @ObservedObject var model: AppModel

    var body: some View {
        OptionGroup(title: "طريقة التقسيم") {
            ChoiceCards(
                choices: SplitMode.allCases.map(\.choice),
                selection: Binding(get: { model.splitMode.rawValue }, set: { model.splitMode = SplitMode(rawValue: $0) ?? .each }),
                height: 100
            )

            switch model.splitMode {
            case .each:
                InfoLine(text: model.pageCount > 0 ? "راح يطلع " + filesText(model.pageCount) + "، كل صفحة في ملف." : "")
            case .every:
                HStack(spacing: 12) {
                    Text("عدد الصفحات في كل ملف")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                    RoundIconButton(symbol: "minus", help: "أقل", action: model.splitEvery > 1 ? { model.splitEvery -= 1 } : nil)
                    Text(verbatim: "\(model.splitEvery)")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.text)
                        .frame(minWidth: 30)
                    RoundIconButton(symbol: "plus", help: "أكثر", action: model.splitEvery < max(1, model.pageCount - 1) ? { model.splitEvery += 1 } : nil)
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
                InfoLine(text: everySummary)
            case .ranges:
                TextField("مثال: 1-3, 5, 8-10", text: $model.splitRanges)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.stroke))
                    .onSubmit { model.start() }
                InfoLine(text: "كل نطاق يطلع في ملف مستقل. افصل بينها بفاصلة.")
            }
        }
    }

    private var everySummary: String {
        guard model.pageCount > 0, model.splitEvery > 0 else { return "" }
        let files = Int((Double(model.pageCount) / Double(model.splitEvery)).rounded(.up))
        return "راح يطلع " + filesText(files) + "."
    }
}

struct InfoLine: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.subtle)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Page grid (delete / rotate)

struct PagesEditor: View {
    @ObservedObject var model: AppModel

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(summary)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(model.removedPages.isEmpty ? Theme.subtle : Theme.accentA)
                Spacer(minLength: 0)
                if !model.removedPages.isEmpty || model.rotatedCount > 0 {
                    Button("تراجع عن الكل") { model.undoPageEdits() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.subtle)
                }
            }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(stride(from: 1, through: max(model.pageCount, 1), by: 1)), id: \.self) { page in
                        if page <= model.pageCount {
                            PageCell(model: model, page: page)
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var summary: String {
        if model.pageCount == 0 { return "تعذّر فتح الملف" }
        if model.removedPages.isEmpty {
            return model.rotatedCount > 0 ? "دوّرت " + pagesText(model.rotatedCount) : "اضغط على الصفحة لحذفها، وعلى السهم لتدويرها"
        }
        return "راح تنحذف " + pagesText(model.removedPages.count) + " من \(model.pageCount)"
    }
}

struct PageCell: View {
    @ObservedObject var model: AppModel
    var page: Int
    @State private var image: NSImage?
    @State private var hovering = false

    var body: some View {
        let removed = model.removedPages.contains(page)
        let rotation = Double(model.rotations[page] ?? 0)

        VStack(spacing: 5) {
            // The page itself is a real button (click = mark for deletion) so it also works
            // with the keyboard and VoiceOver; the rotate button sits on top of it.
            Button { model.togglePage(page) } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white)
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(3)
                            .rotationEffect(.degrees(rotation))
                            .scaleEffect(Int(rotation) % 180 == 0 ? 1 : 0.74)
                    }
                    if removed {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accentA.opacity(0.78))
                        Image(systemName: "trash.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                // Arabic layout mirrors rotation; the preview must turn the same way the saved page will.
                .environment(\.layoutDirection, .leftToRight)
                .aspectRatio(0.72, contentMode: .fit)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(removed ? Theme.accentA : (hovering ? Theme.accentB : Theme.stroke), lineWidth: removed || hovering ? 2 : 1)
                )
                .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                .scaleEffect(removed ? 0.94 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(removed ? "صفحة \(page)، ستُحذف" : "صفحة \(page)")
            .help(removed ? "اضغط للتراجع عن حذفها" : "اضغط لحذف الصفحة")
            .overlay(alignment: .topLeading) {
                if !removed {
                    Button { model.rotatePage(page) } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.black.opacity(hovering ? 0.75 : 0.45)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(4)
                    .accessibilityLabel("دوّر صفحة \(page)")
                    .help("دوّر الصفحة")
                }
            }

            Text(verbatim: "\(page)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(removed ? Theme.accentA : Theme.subtle)
                .accessibilityHidden(true)
        }
        .onHover { hovering = $0 }
        .onAppear {
            model.thumbnail(for: page) { image = $0 }
        }
    }
}

// MARK: - 3. Working: progress

struct WorkingScreen: View {
    @ObservedObject var model: AppModel
    @State private var pulsing = false

    var body: some View {
        VStack(spacing: 18) {
            Header(title: model.tool.workingTitle, subtitle: "لا تقفل النافذة لين يخلص", symbol: model.tool.symbol)

            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.accentB.opacity(0.22), .clear], center: .center, startRadius: 40, endRadius: 130))
                    .frame(width: 260, height: 260)
                    .scaleEffect(pulsing ? 1.06 : 0.94)
                    .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulsing)
                Ring(fraction: model.fraction)
                    .frame(width: 168, height: 168)
                CountUp(value: model.fraction * 100) { "\(Int($0.rounded()))%" }
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
            }
            .frame(height: 230)
            .onAppear { pulsing = true }

            VStack(spacing: 4) {
                Text(model.workingTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(model.stepText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.subtle)
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 0)

            if model.tool == .compress && model.items.count > 1 {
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

// MARK: - 4a. Done: compress results

struct CompressDoneScreen: View {
    @ObservedObject var model: AppModel
    @State private var shown = false

    /// A file was compressed as far as possible but is still above the size asked for.
    private var missedTarget: Bool {
        model.items.contains { item in
            if case .done = item.state { return model.notes[item.id] != nil }
            return false
        }
    }

    private var savedFraction: Double {
        let totals = model.totals
        return totals.old > 0 ? Double(totals.old - totals.new) / Double(totals.old) : 0
    }

    var body: some View {
        let totals = model.totals
        let anyOutput = !model.compressOutputs.isEmpty

        VStack(spacing: 16) {
            Header(
                title: anyOutput ? "تم الضغط" : "ما تغيّر شيء",
                subtitle: anyOutput ? (missedTarget ? "بعض الملفات ما وصلت للحجم المطلوب" : "الملفات الجديدة بجانب الأصلية") : summaryWhenNothing,
                symbol: model.tool.symbol
            ) { model.goHome() }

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
                        ResultRow(item: item, note: model.notes[item.id]) {
                            if case .done(let out, _, _, _, _) = item.state { model.reveal([out]) } else { model.reveal([item.url]) }
                        }
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 14)
                        .animation(Theme.screenSpring.delay(0.35 + 0.07 * Double(min(index, 8))), value: shown)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)

            DoneButtons(model: model, canReveal: anyOutput)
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

struct DoneButtons: View {
    @ObservedObject var model: AppModel
    var canReveal: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button("مرة ثانية") { model.again() }
                .buttonStyle(SoftButtonStyle(wide: true))
            if canReveal {
                Button("أظهر في Finder") { model.revealResults() }
                    .buttonStyle(AccentButtonStyle(wide: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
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

/// Card used for every finished file: click to reveal in Finder, or drag it out.
struct FileCard<Detail: View, Trailing: View>: View {
    var name: String
    var url: URL
    var help: String
    @ViewBuilder var detail: Detail
    @ViewBuilder var trailing: Trailing
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            PDFBadge(label: url.pathExtension)
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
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
        .onDrag { NSItemProvider(object: url as NSURL) }
        .help(help)
    }
}

struct ResultRow: View {
    var item: PDFItem
    /// Extra remark from the engine, e.g. that the size asked for was not reached.
    var note: String?
    var reveal: () -> Void

    var body: some View {
        FileCard(name: displayName, url: fileToDrag, help: helpText) {
            detail
        } trailing: {
            trailing
        }
        .onTapGesture(perform: reveal)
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
            HStack(spacing: 6) {
                BeforeAfter(old: old, new: new)
                if let note {
                    Text("· " + note).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.warning).lineLimit(1)
                }
            }
        case .unchanged(let size, let noImages):
            Text((note ?? (noImages ? "ما فيه صور" : "صوره مضغوطة أصلاً")) + " · " + sizeText(size))
                .font(.system(size: 11.5)).foregroundStyle(Theme.subtle)
        case .failed(let message):
            Text(arabicOrGeneric(message, fallback: "تعذّر ضغط هذا الملف"))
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

/// Engine errors written in Arabic are shown as they are; anything else gets a plain Arabic line.
func arabicOrGeneric(_ message: String, fallback: String) -> String {
    message.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } ? message : fallback
}

// MARK: - 4b. Done: merge / split / pages results

struct JobDoneScreen: View {
    @ObservedObject var model: AppModel
    @State private var shown = false

    var body: some View {
        let failed = model.jobOutputs.isEmpty

        VStack(spacing: 16) {
            Header(
                title: failed ? "ما تمت العملية" : model.tool.doneTitle,
                subtitle: failed ? "ملفاتك الأصلية ما تغيّرت" : "الأصل ما تغيّر",
                symbol: model.tool.symbol
            ) { model.goHome() }

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [(failed ? Theme.warning : Theme.success).opacity(0.25), .clear], center: .center, startRadius: 20, endRadius: 90))
                    .frame(width: 180, height: 180)
                    .scaleEffect(shown ? 1 : 0.6)
                Image(systemName: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 76))
                    .foregroundStyle(.white, failed ? Theme.warning : Theme.success)
                    .scaleEffect(shown ? 1 : 0.01)
                    .animation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.2), value: shown)
            }
            .frame(height: 130)

            VStack(spacing: 5) {
                Text(headline)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                if !failed {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.subtle)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if !failed && !model.jobFailed.isEmpty {
                    Text("تعذّر تحويل: " + model.jobFailed.joined(separator: "، "))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.warning)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 12)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(Array(model.jobOutputs.enumerated()), id: \.element.id) { index, file in
                        FileCard(name: file.title, url: file.url, help: "اضغط لإظهاره في Finder، أو اسحبه لأي مكان") {
                            Text(pagesLabel(file) + sizeText(file.size)).font(.system(size: 11.5)).foregroundStyle(Theme.subtle)
                        } trailing: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.subtle)
                        }
                        .onTapGesture { model.reveal([file.url]) }
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 14)
                        .animation(Theme.screenSpring.delay(0.3 + 0.06 * Double(min(index, 8))), value: shown)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: .infinity)

            DoneButtons(model: model, canReveal: !failed)
        }
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.15)) { shown = true }
        }
    }

    private var headline: String {
        if model.jobOutputs.isEmpty {
            return arabicOrGeneric(model.jobError ?? "", fallback: "صار خطأ غير متوقع")
        }
        switch model.tool {
        case .merge: return "دمجت " + filesText(model.items.count) + " في ملف واحد"
        case .split: return "طلع " + filesText(model.jobOutputs.count)
        case .pages:
            if model.removedPages.isEmpty { return "حفظت التدوير في ملف جديد" }
            return "حذفت " + pagesText(model.removedPages.count)
        case .toPDF: return "حوّلت " + filesText(model.jobOutputs.count) + " إلى PDF"
        case .toWord: return "حوّلت " + filesText(model.jobOutputs.count) + " إلى Word"
        case .fromImages: return "جمعت " + imagesText(model.items.count) + " في ملف PDF"
        case .toImages: return "طلعت " + imagesText(model.jobOutputs.count)
        case .compress: return ""
        }
    }

    /// "الصفحات 1 إلى 3 · " for split results; empty for the other tools.
    private func pagesLabel(_ file: OutputFile) -> String {
        guard let pages = file.pages else { return "" }
        if pages.count == 1 { return "صفحة \(pages.lowerBound) · " }
        return "الصفحات \(pages.lowerBound) إلى \(pages.upperBound) · "
    }

    private var detail: String {
        if let folder = model.jobFolder { return "في مجلد «" + folder.lastPathComponent + "» بجانب الأصلي" }
        return sizeText(model.jobOutputs.map(\.size).reduce(0, +)) + " · بجانب الملف الأصلي"
    }
}
