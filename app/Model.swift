import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tools

enum Tool: String, CaseIterable, Identifiable {
    case compress, merge, split, pages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compress: return "ضغط"
        case .merge: return "دمج"
        case .split: return "تقسيم"
        case .pages: return "حذف صفحات"
        }
    }

    var subtitle: String {
        switch self {
        case .compress: return "صغّر حجم الملف"
        case .merge: return "اجمع عدة ملفات في واحد"
        case .split: return "قسّم الملف لعدة ملفات"
        case .pages: return "احذف أو دوّر صفحات"
        }
    }

    var symbol: String {
        switch self {
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .merge: return "arrow.triangle.merge"
        case .split: return "scissors"
        case .pages: return "trash"
        }
    }

    var setupTitle: String {
        switch self {
        case .compress: return "ضغط الملفات"
        case .merge: return "دمج الملفات"
        case .split: return "تقسيم ملف"
        case .pages: return "حذف وتدوير الصفحات"
        }
    }

    var workingTitle: String {
        switch self {
        case .compress: return "جاري الضغط"
        case .merge: return "جاري الدمج"
        case .split: return "جاري التقسيم"
        case .pages: return "جاري الحفظ"
        }
    }

    var doneTitle: String {
        switch self {
        case .compress: return "تم الضغط"
        case .merge: return "تم الدمج"
        case .split: return "تم التقسيم"
        case .pages: return "تم الحفظ"
        }
    }

    /// Whether the tool works on several files at once.
    var multiple: Bool { self == .compress || self == .merge }
    var minimumFiles: Int { self == .merge ? 2 : 1 }

    var dropHint: String {
        multiple ? "اسحب ملفات PDF وأفلتها هنا" : "اسحب ملف PDF وأفلته هنا"
    }
}

enum Level: String, CaseIterable, Identifiable {
    case light, medium, strong

    var id: String { rawValue }

    var choice: Choice {
        switch self {
        case .light: return Choice(id: rawValue, symbol: "dial.low", title: "خفيف", subtitle: "للطباعة", detail: "200 dpi")
        case .medium: return Choice(id: rawValue, symbol: "dial.medium", title: "متوسط", subtitle: "للإرسال والعرض", detail: "150 dpi")
        case .strong: return Choice(id: rawValue, symbol: "dial.high", title: "قوي", subtitle: "أصغر حجم", detail: "100 dpi")
        }
    }
}

enum SplitMode: String, CaseIterable, Identifiable {
    case each, every, ranges

    var id: String { rawValue }

    var choice: Choice {
        switch self {
        case .each: return Choice(id: rawValue, symbol: "doc.on.doc", title: "كل صفحة", subtitle: "ملف لكل صفحة", detail: nil)
        case .every: return Choice(id: rawValue, symbol: "square.stack.3d.up", title: "كل عدة صفحات", subtitle: "مجموعات متساوية", detail: nil)
        case .ranges: return Choice(id: rawValue, symbol: "list.number", title: "صفحات محددة", subtitle: "أنت تختار النطاقات", detail: nil)
        }
    }
}

/// One selectable card in a row of options.
struct Choice: Identifiable, Equatable {
    let id: String
    let symbol: String
    let title: String
    let subtitle: String
    let detail: String?
}

// MARK: - Files

struct PDFItem: Identifiable, Equatable {
    enum State: Equatable {
        case waiting
        case reading
        case working(done: Int, total: Int)
        case done(out: URL, old: Int64, new: Int64, changed: Int, total: Int)
        case unchanged(size: Int64, noImages: Bool)
        case failed(String)
        case cancelled
    }

    let id = UUID()
    let url: URL
    let size: Int64
    var state: State = .waiting

    var name: String { url.lastPathComponent }
    /// File name without ".pdf", which reads cleaner next to Arabic text.
    var title: String { url.deletingPathExtension().lastPathComponent }

    var isFinished: Bool {
        switch state {
        case .waiting, .reading, .working: return false
        default: return true
        }
    }

    /// 0...1 progress of this file (compress only).
    var fraction: Double {
        switch state {
        case .waiting: return 0
        case .reading: return 0.04
        case .working(let done, let total):
            return total > 0 ? 0.04 + 0.92 * Double(done) / Double(total) : 0.5
        default: return 1
        }
    }
}

/// A file produced by merge / split / pages.
struct OutputFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let size: Int64
    /// First and last page of the original that this file holds (split only).
    var pages: ClosedRange<Int>?

    var title: String { url.deletingPathExtension().lastPathComponent }
}

func fileSize(_ url: URL) -> Int64 {
    let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
    return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
}

/// Lets a background thread hand bytes back without tripping concurrency checks.
private final class DataBox: @unchecked Sendable {
    var data = Data()
}

// MARK: - App state

final class AppModel: ObservableObject, @unchecked Sendable {
    static let shared = AppModel()

    enum Phase { case home, setup, working, done }

    @Published var phase: Phase = .home
    @Published var tool: Tool = .compress
    @Published var items: [PDFItem] = []
    @Published var notice: String?

    // Options
    @Published var level: Level = .medium
    @Published var splitMode: SplitMode = .each
    @Published var splitEvery = 2
    @Published var splitRanges = ""
    /// Pages marked for deletion and extra rotation per page (1-based page numbers).
    @Published var removedPages: Set<Int> = []
    @Published var rotations: [Int: Int] = [:]
    /// Page count of the file being split or edited.
    @Published var pageCount = 0

    // Result of merge / split / pages
    @Published var jobDone = 0
    @Published var jobTotal = 0
    @Published var jobOutputs: [OutputFile] = []
    @Published var jobFolder: URL?
    @Published var jobError: String?

    private(set) var document: PDFDocument?
    private var thumbnails: [Int: NSImage] = [:]
    private let thumbnailQueue = DispatchQueue(label: "thumbnails", qos: .userInitiated)

    private var process: Process?
    private var buffer = Data()
    private var cancelled = false

    // MARK: Derived values

    var fraction: Double {
        if tool == .compress {
            return items.isEmpty ? 0 : items.map(\.fraction).reduce(0, +) / Double(items.count)
        }
        return jobTotal > 0 ? max(0.03, Double(jobDone) / Double(jobTotal)) : 0.03
    }

    var currentItem: PDFItem? {
        guard tool == .compress else { return items.first }
        return items.first { !$0.isFinished && $0.state != .waiting } ?? items.first { !$0.isFinished }
    }

    var stepText: String {
        switch tool {
        case .compress:
            guard let item = currentItem else { return "" }
            let position = items.count > 1 ? "ملف \((items.firstIndex(of: item) ?? 0) + 1) من \(items.count) · " : ""
            if case .working(let done, let total) = item.state, total > 0 {
                return position + "صورة \(min(done + 1, total)) من \(total)"
            }
            return position + "يقرأ الملف…"
        case .merge:
            if jobTotal == 0 { return "يقرأ الملفات…" }
            return jobDone < jobTotal - 1 ? "ملف \(jobDone + 1) من \(jobTotal - 1)" : "يكتب الملف الجديد…"
        case .split:
            return jobTotal > 0 ? "ملف \(min(jobDone + 1, jobTotal)) من \(jobTotal)" : "يقرأ الملف…"
        case .pages:
            return "يكتب الملف الجديد…"
        }
    }

    var workingTitle: String {
        if tool == .merge { return filesText(items.count) }
        return currentItem?.title ?? ""
    }

    /// Compress only: finished output files.
    var compressOutputs: [URL] {
        items.compactMap { if case .done(let out, _, _, _, _) = $0.state { return out } else { return nil } }
    }

    /// Compress only: bytes before / after across the files that were actually compressed.
    var totals: (old: Int64, new: Int64) {
        var old: Int64 = 0, new: Int64 = 0
        for item in items {
            if case .done(_, let o, let n, _, _) = item.state { old += o; new += n }
        }
        return (old, new)
    }

    var failedCount: Int {
        items.filter { if case .failed = $0.state { return true } else { return false } }.count
    }

    /// Pages that stay, in order, with rotation, e.g. "1,3r90,4".
    var keepSpec: String {
        guard pageCount > 0 else { return "" }
        return (1...pageCount)
            .filter { !removedPages.contains($0) }
            .map { page in
                let rotation = ((rotations[page] ?? 0) % 360 + 360) % 360
                return rotation == 0 ? "\(page)" : "\(page)r\(rotation)"
            }
            .joined(separator: ",")
    }

    var rotatedCount: Int {
        rotations.filter { !removedPages.contains($0.key) && $0.value % 360 != 0 }.count
    }

    /// nil when the tool can run; otherwise a short reason shown under the button.
    var blocker: String? {
        if items.count < tool.minimumFiles {
            return tool == .merge ? "أضف ملفاً ثانياً على الأقل" : "أضف ملفاً"
        }
        switch tool {
        case .compress, .merge:
            return nil
        case .split:
            if pageCount == 0 { return "تعذّر قراءة الملف" }
            if pageCount < 2 { return "الملف صفحة واحدة، ما فيه شيء ينقسم" }
            if splitMode == .ranges && splitRanges.trimmingCharacters(in: .whitespaces).isEmpty {
                return "اكتب الصفحات المطلوبة"
            }
            if splitMode == .every && splitEvery >= pageCount { return "العدد أكبر من صفحات الملف" }
            return nil
        case .pages:
            if pageCount == 0 { return "تعذّر قراءة الملف" }
            if removedPages.count >= pageCount { return "ما يمكن حذف كل الصفحات" }
            if removedPages.isEmpty && rotatedCount == 0 { return "اضغط على الصفحات اللي تبغى تحذفها" }
            return nil
        }
    }

    var actionTitle: String {
        switch tool {
        case .compress: return items.count == 1 ? "اضغط الملف" : "اضغط " + filesText(items.count)
        case .merge: return "ادمج " + filesText(items.count)
        case .split: return "قسّم الملف"
        case .pages:
            if removedPages.isEmpty { return rotatedCount > 0 ? "احفظ التدوير" : "احفظ التعديلات" }
            return "احذف " + pagesText(removedPages.count) + " واحفظ"
        }
    }

    // MARK: Navigation

    func choose(_ tool: Tool) {
        guard phase != .working else { return }
        withAnimation(Theme.screenSpring) {
            self.tool = tool
            if !tool.multiple, items.count > 1 { items = [items[0]] }
            resetStates()
            loadDocument()
            phase = .setup
        }
    }

    func goHome() {
        guard phase != .working else { return }
        withAnimation(Theme.screenSpring) {
            items = []
            clearJob()
            loadDocument()
            phase = .home
        }
    }

    /// Same tool again with an empty list.
    func again() {
        guard phase != .working else { return }
        withAnimation(Theme.screenSpring) {
            items = []
            clearJob()
            loadDocument()
            phase = .setup
        }
    }

    private func clearJob() {
        jobDone = 0
        jobTotal = 0
        jobOutputs = []
        jobFolder = nil
        jobError = nil
    }

    private func resetStates() {
        for index in items.indices { items[index].state = .waiting }
        clearJob()
    }

    // MARK: Files

    func add(_ urls: [URL]) {
        guard phase != .working else { return }
        var found: [URL] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let inside = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
                found += inside.filter { $0.pathExtension.lowercased() == "pdf" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            } else if url.pathExtension.lowercased() == "pdf" {
                found.append(url)
            }
        }
        let startingOver = phase == .done
        var known = Set(startingOver ? [] : items.map { $0.url.standardizedFileURL.path })
        var fresh: [PDFItem] = []
        for url in found where known.insert(url.standardizedFileURL.path).inserted {
            fresh.append(PDFItem(url: url, size: fileSize(url)))
        }
        guard !fresh.isEmpty else {
            if found.isEmpty { flash("هذي مو ملفات PDF") }
            return
        }
        withAnimation(Theme.screenSpring) {
            if startingOver {
                items = []
                clearJob()
                phase = .setup
            }
            if phase == .setup && !tool.multiple {
                items = [fresh[0]]
                if fresh.count > 1 { flash("هذي الأداة تشتغل على ملف واحد، أخذت الأول") }
            } else {
                items.append(contentsOf: fresh)
            }
            if phase == .setup { loadDocument() }
        }
    }

    func remove(_ item: PDFItem) {
        guard phase == .setup || phase == .home else { return }
        withAnimation(Theme.screenSpring) {
            items.removeAll { $0.id == item.id }
            loadDocument()
        }
    }

    func move(_ item: PDFItem, by offset: Int) {
        guard let index = items.firstIndex(of: item) else { return }
        let target = index + offset
        guard items.indices.contains(target) else { return }
        withAnimation(Theme.quickSpring) { items.swapAt(index, target) }
    }

    func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = phase == .home || tool.multiple
        panel.canChooseDirectories = false
        panel.prompt = "اختر"
        panel.message = panel.allowsMultipleSelection ? "اختر ملف PDF أو أكثر" : "اختر ملف PDF"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func reveal(_ urls: [URL]) {
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    func revealResults() {
        if tool == .compress {
            reveal(compressOutputs)
        } else if let folder = jobFolder {
            reveal([folder])
        } else {
            reveal(jobOutputs.map(\.url))
        }
    }

    func flash(_ message: String) {
        withAnimation(Theme.quickSpring) { notice = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard self?.notice == message else { return }
            withAnimation(Theme.quickSpring) { self?.notice = nil }
        }
    }

    // MARK: Pages (split / delete)

    /// Opens the single file of the split and pages tools to count and preview its pages.
    private func loadDocument() {
        document = nil
        thumbnails = [:]
        removedPages = []
        rotations = [:]
        pageCount = 0
        guard tool == .split || tool == .pages, let url = items.first?.url else { return }
        guard let opened = PDFDocument(url: url) else { return }
        if opened.isLocked && !opened.unlock(withPassword: "") { return }
        document = opened
        pageCount = opened.pageCount
    }

    func togglePage(_ page: Int) {
        withAnimation(Theme.quickSpring) {
            if removedPages.contains(page) { removedPages.remove(page) } else { removedPages.insert(page) }
        }
    }

    func rotatePage(_ page: Int) {
        withAnimation(Theme.quickSpring) { rotations[page] = (rotations[page] ?? 0) + 90 }
    }

    func undoPageEdits() {
        withAnimation(Theme.quickSpring) {
            removedPages = []
            rotations = [:]
        }
    }

    /// Small preview of one page (1-based), rendered off the main thread and cached.
    func thumbnail(for page: Int, completion: @escaping (NSImage?) -> Void) {
        if let cached = thumbnails[page] {
            completion(cached)
            return
        }
        guard let document, let pdfPage = document.page(at: page - 1) else {
            completion(nil)
            return
        }
        let source = document
        thumbnailQueue.async {
            let image = pdfPage.thumbnail(of: CGSize(width: 220, height: 300), for: .cropBox)
            DispatchQueue.main.async {
                if self.document === source { self.thumbnails[page] = image }
                completion(image)
            }
        }
    }

    // MARK: Engine

    func start() {
        guard phase == .setup, blocker == nil, process == nil else { return }
        guard let script = Bundle.main.url(forResource: "engine", withExtension: "py") else {
            flash("محرك التطبيق ناقص")
            return
        }
        var arguments = ["-B", "-W", "ignore", script.path, tool.rawValue]
        switch tool {
        case .compress:
            arguments += ["--level", level.rawValue] + items.map(\.url.path)
        case .merge:
            arguments += items.map(\.url.path)
        case .split:
            arguments += ["--mode", splitMode.rawValue, "--every", "\(splitEvery)", "--ranges", splitRanges, items[0].url.path]
        case .pages:
            arguments += ["--keep", keepSpec, items[0].url.path]
        }

        cancelled = false
        buffer = Data()
        withAnimation(Theme.screenSpring) {
            resetStates()
            phase = .working
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        task.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONIOENCODING"] = "utf-8"
        task.environment = environment
        let output = Pipe(), errors = Pipe()
        task.standardOutput = output
        task.standardError = errors
        do {
            try task.run()
        } catch {
            finish(stderr: "تعذّر تشغيل بايثون على هذا الجهاز")
            return
        }
        process = task

        // One reader thread keeps the events in order; stderr is drained on the side.
        DispatchQueue.global(qos: .userInitiated).async {
            let errorBox = DataBox()
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                errorBox.data = errors.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }
            let handle = output.fileHandleForReading
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { break }
                DispatchQueue.main.async { self.consume(chunk) }
            }
            task.waitUntilExit()
            group.wait()
            let message = String(decoding: errorBox.data, as: UTF8.self)
            DispatchQueue.main.async { self.finish(stderr: message) }
        }
    }

    func cancel() {
        guard let task = process, task.isRunning else { return }
        cancelled = true
        task.terminate()
    }

    private func consume(_ chunk: Data) {
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<newline)
            buffer.removeSubrange(buffer.startIndex...newline)
            guard let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            handle(event)
        }
    }

    private func handle(_ event: [String: Any]) {
        guard let kind = event["event"] as? String else { return }
        func int64(_ key: String) -> Int64 { (event[key] as? NSNumber)?.int64Value ?? 0 }
        func int(_ key: String) -> Int { (event[key] as? NSNumber)?.intValue ?? 0 }

        // merge / split / pages: one job, no per-file index
        guard let index = event["index"] as? Int else {
            withAnimation(.easeOut(duration: 0.3)) {
                switch kind {
                case "progress":
                    jobDone = int("done")
                    jobTotal = int("total")
                case "result":
                    let paths = event["outputs"] as? [String] ?? []
                    let ranges = event["ranges"] as? [[Int]] ?? []
                    jobOutputs = paths.enumerated().map { index, path in
                        let url = URL(fileURLWithPath: path)
                        var pages: ClosedRange<Int>?
                        if ranges.indices.contains(index), ranges[index].count == 2, ranges[index][0] <= ranges[index][1] {
                            pages = ranges[index][0]...ranges[index][1]
                        }
                        return OutputFile(url: url, size: fileSize(url), pages: pages)
                    }
                    jobFolder = (event["folder"] as? String).map { URL(fileURLWithPath: $0, isDirectory: true) }
                case "error":
                    jobError = event["message"] as? String ?? ""
                default:
                    break
                }
            }
            return
        }

        // compress: one state per file
        guard items.indices.contains(index) else { return }
        let state: PDFItem.State
        switch kind {
        case "start":
            state = .reading
        case "progress":
            state = .working(done: int("done"), total: int("total"))
        case "done":
            state = .done(
                out: URL(fileURLWithPath: event["out"] as? String ?? ""),
                old: int64("old"), new: int64("new"), changed: int("changed"), total: int("total")
            )
        case "unchanged":
            state = .unchanged(size: int64("size"), noImages: (event["reason"] as? String) == "no_images")
        case "error":
            state = .failed(event["message"] as? String ?? "")
        default:
            return
        }
        withAnimation(.easeOut(duration: 0.3)) { items[index].state = state }
    }

    private func finish(stderr: String) {
        process = nil
        let lastLine = stderr.split(separator: "\n").last.map(String.init) ?? ""
        withAnimation(Theme.screenSpring) {
            if tool == .compress {
                for index in items.indices where !items[index].isFinished {
                    items[index].state = cancelled ? .cancelled : .failed(lastLine)
                }
            } else if jobOutputs.isEmpty && jobError == nil {
                jobError = cancelled ? "ألغيت العملية" : (lastLine.isEmpty ? "توقّف المحرك بدون نتيجة" : lastLine)
            }
            phase = .done
        }
    }
}
