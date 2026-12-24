import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tools

enum Tool: String, CaseIterable, Identifiable {
    case compress, merge, split, pages, toPDF, toWord, fromImages, toImages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compress: return "ضغط"
        case .merge: return "دمج"
        case .split: return "تقسيم"
        case .pages: return "حذف صفحات"
        case .toPDF: return "من Word إلى PDF"
        case .toWord: return "من PDF إلى Word"
        case .fromImages: return "من صور إلى PDF"
        case .toImages: return "من PDF إلى صور"
        }
    }

    var subtitle: String {
        switch self {
        case .compress: return "صغّر حجم الملف"
        case .merge: return "اجمع عدة ملفات في واحد"
        case .split: return "قسّم الملف لعدة ملفات"
        case .pages: return "احذف أو دوّر صفحات"
        case .toPDF: return "وكذلك PowerPoint وExcel"
        case .toWord: return "نص قابل للتعديل"
        case .fromImages: return "اجمع صورك في ملف واحد"
        case .toImages: return "صورة لكل صفحة"
        }
    }

    var symbol: String {
        switch self {
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .merge: return "arrow.triangle.merge"
        case .split: return "scissors"
        case .pages: return "trash"
        case .toPDF: return "doc.text.fill"
        case .toWord: return "textformat"
        case .fromImages: return "photo.on.rectangle.angled"
        case .toImages: return "photo.fill"
        }
    }

    var setupTitle: String {
        switch self {
        case .compress: return "ضغط الملفات"
        case .merge: return "دمج الملفات"
        case .split: return "تقسيم ملف"
        case .pages: return "حذف وتدوير الصفحات"
        case .toPDF: return "تحويل إلى PDF"
        case .toWord: return "تحويل إلى Word"
        case .fromImages: return "تحويل صور إلى PDF"
        case .toImages: return "تحويل PDF إلى صور"
        }
    }

    var workingTitle: String {
        switch self {
        case .compress: return "جاري الضغط"
        case .merge: return "جاري الدمج"
        case .split: return "جاري التقسيم"
        case .pages: return "جاري الحفظ"
        case .toPDF, .toWord, .fromImages, .toImages: return "جاري التحويل"
        }
    }

    var doneTitle: String {
        switch self {
        case .compress: return "تم الضغط"
        case .merge: return "تم الدمج"
        case .split: return "تم التقسيم"
        case .pages: return "تم الحفظ"
        case .toPDF, .toWord, .fromImages, .toImages: return "تم التحويل"
        }
    }

    /// Whether the tool works on several files at once.
    var multiple: Bool { self != .split && self != .pages && self != .toImages }
    var minimumFiles: Int { self == .merge ? 2 : 1 }
    /// The order of the files matters, so the list shows numbers and arrows.
    var ordered: Bool { self == .merge || self == .fromImages }
    /// Tools that open their single file to count and preview its pages.
    var readsPages: Bool { self == .split || self == .pages || self == .toImages }

    /// Lower-case file extensions the tool accepts.
    var extensions: [String] {
        switch self {
        case .toPDF: return ["docx", "doc", "rtf", "odt", "pptx", "ppt", "xlsx", "xls"]
        case .fromImages: return ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp", "bmp", "gif"]
        default: return ["pdf"]
        }
    }

    static let allExtensions = Set(Tool.allCases.flatMap(\.extensions))

    /// The two conversion tools run LibreOffice, which must be installed separately.
    var needsLibreOffice: Bool { self == .toPDF || self == .toWord }

    var dropHint: String {
        if self == .toPDF { return "اسحب ملفات Word وأفلتها هنا" }
        if self == .fromImages { return "اسحب الصور وأفلتها هنا" }
        return multiple ? "اسحب ملفات PDF وأفلتها هنا" : "اسحب ملف PDF وأفلته هنا"
    }
}

/// The Python that runs the engine: the one packed inside the app when there is one
/// (standalone build), otherwise the system's.
let enginePython: (url: URL, bundled: Bool) = {
    if let packed = Bundle.main.resourceURL?.appendingPathComponent("python/bin/python3"),
       FileManager.default.isExecutableFile(atPath: packed.path) {
        return (packed, true)
    }
    return (URL(fileURLWithPath: "/usr/bin/python3"), false)
}()

/// Environment for the engine. The packed Python must not pick up packages from the user's account.
func engineEnvironment() -> [String: String] {
    var environment = ProcessInfo.processInfo.environment
    environment["PYTHONIOENCODING"] = "utf-8"
    environment["PYTHONDONTWRITEBYTECODE"] = "1"
    if enginePython.bundled {
        environment["PYTHONNOUSERSITE"] = "1"
        environment.removeValue(forKey: "PYTHONPATH")
        environment.removeValue(forKey: "PYTHONHOME")
    }
    return environment
}

let libreOfficeInstalled: Bool = [
    "/Applications/LibreOffice.app/Contents/MacOS/soffice",
    NSHomeDirectory() + "/Applications/LibreOffice.app/Contents/MacOS/soffice",
].contains { FileManager.default.fileExists(atPath: $0) }

enum Level: String, CaseIterable, Identifiable {
    case light, medium, strong, extreme

    var id: String { rawValue }

    var choice: Choice {
        switch self {
        case .light: return Choice(id: rawValue, symbol: "dial.low", title: "خفيف", subtitle: "للطباعة", detail: "200 dpi")
        case .medium: return Choice(id: rawValue, symbol: "dial.medium", title: "متوسط", subtitle: "للإرسال", detail: "150 dpi")
        case .strong: return Choice(id: rawValue, symbol: "dial.high", title: "قوي", subtitle: "حجم صغير", detail: "100 dpi")
        case .extreme: return Choice(id: rawValue, symbol: "arrow.down.to.line", title: "أقصى", subtitle: "أصغر حجم", detail: "72 dpi")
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
    var fileExtension: String { url.pathExtension.lowercased() }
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
    /// Convert colour images to grayscale while compressing.
    @Published var compressGray = false
    /// Maximum size per file in KB; when set, the engine picks the quality itself and `level` is ignored.
    @Published var compressTargetKB: Int?
    /// Extra line shown under a compressed file (for example "did not reach the size asked for").
    @Published var notes: [UUID: String] = [:]
    @Published var splitMode: SplitMode = .each
    @Published var splitEvery = 2
    @Published var splitRanges = ""
    /// Pages marked for deletion and extra rotation per page (1-based page numbers).
    @Published var removedPages: Set<Int> = []
    @Published var rotations: [Int: Int] = [:]
    /// Page count of the file being split or edited.
    @Published var pageCount = 0
    /// Resolution of the exported images (PDF -> images).
    @Published var imageDPI = 150

    // Result of merge / split / pages
    @Published var jobDone = 0
    @Published var jobTotal = 0
    @Published var jobOutputs: [OutputFile] = []
    @Published var jobFolder: URL?
    @Published var jobError: String?
    /// Names of files a conversion could not handle.
    @Published var jobFailed: [String] = []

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
            if compressTargetKB != nil, case .working = item.state {
                return (items.count > 1 ? "ملف \((items.firstIndex(of: item) ?? 0) + 1) من \(items.count) · " : "") + "يدوّر على أفضل جودة للحجم المطلوب"
            }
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
        case .toPDF, .toWord:
            return items.count > 1 ? "ملف \(min(jobDone + 1, items.count)) من \(items.count)" : "يحوّل الملف…"
        case .fromImages:
            return jobDone < items.count ? "صورة \(jobDone + 1) من \(items.count)" : "يكتب الملف الجديد…"
        case .toImages:
            return jobTotal > 0 ? "صفحة \(min(jobDone + 1, jobTotal)) من \(jobTotal)" : "يقرأ الملف…"
        }
    }

    var workingTitle: String {
        if tool == .merge { return filesText(items.count) }
        if tool == .fromImages { return imagesText(items.count) }
        if tool.needsLibreOffice, items.indices.contains(jobDone) { return items[jobDone].title }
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
        case .compress, .merge, .fromImages:
            return nil
        case .toImages:
            return pageCount == 0 ? "تعذّر قراءة الملف" : nil
        case .toPDF, .toWord:
            return libreOfficeInstalled ? nil : "يحتاج برنامج LibreOffice المجاني مثبّتاً على الجهاز"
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
        case .toPDF: return "حوّل إلى PDF"
        case .toWord: return "حوّل إلى Word"
        case .fromImages: return "اجمع " + imagesText(items.count) + " في PDF"
        case .toImages: return pageCount > 0 ? "حوّل " + pagesText(pageCount) + " إلى صور" : "حوّل إلى صور"
        case .pages:
            if removedPages.isEmpty { return rotatedCount > 0 ? "احفظ التدوير" : "احفظ التعديلات" }
            return "احذف " + pagesText(removedPages.count) + " واحفظ"
        }
    }

    // MARK: Navigation

    func choose(_ tool: Tool) {
        guard phase != .working else { return }
        let waiting = items.count
        withAnimation(Theme.screenSpring) {
            self.tool = tool
            items = items.filter { tool.extensions.contains($0.fileExtension) }
            if !tool.multiple, items.count > 1 { items = [items[0]] }
            resetStates()
            loadDocument()
            phase = .setup
        }
        if waiting > 0 && items.isEmpty { flash("الملفات اللي اخترتها ما تناسب هذي الأداة") }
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
        jobFailed = []
        notes = [:]
    }

    private func resetStates() {
        for index in items.indices { items[index].state = .waiting }
        clearJob()
    }

    // MARK: Files

    func add(_ urls: [URL]) {
        guard phase != .working else { return }
        // On the home screen any supported file is welcome; inside a tool only its own types.
        let accepted = phase == .home ? Tool.allExtensions : Set(tool.extensions)
        var found: [URL] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let inside = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
                found += inside.filter { accepted.contains($0.pathExtension.lowercased()) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            } else if accepted.contains(url.pathExtension.lowercased()) {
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
            if found.isEmpty {
                let wanted = tool == .toPDF ? "ملفات Word وPowerPoint وExcel" : (tool == .fromImages ? "الصور" : "ملفات PDF فقط")
                flash(phase == .home ? "نوع الملف غير مدعوم" : "هذي الأداة تقبل " + wanted)
            }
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
        let extensions = phase == .home ? Array(Tool.allExtensions) : tool.extensions
        panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = phase == .home || tool.multiple
        panel.canChooseDirectories = false
        panel.prompt = "اختر"
        panel.message = panel.allowsMultipleSelection ? "اختر ملفاً أو أكثر" : "اختر ملفاً"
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
        guard tool.readsPages, let url = items.first?.url else { return }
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
        if tool == .toImages {
            exportImages()
            return
        }
        guard let script = Bundle.main.url(forResource: "engine", withExtension: "py") else {
            flash("محرك التطبيق ناقص")
            return
        }
        var arguments = ["-B", "-W", "ignore", script.path]
        switch tool {
        case .compress:
            arguments += ["compress", "--level", level.rawValue]
            if compressGray { arguments.append("--gray") }
            if let target = compressTargetKB { arguments += ["--target-kb", "\(target)"] }
            arguments += items.map(\.url.path)
        case .merge:
            arguments += ["merge"] + items.map(\.url.path)
        case .split:
            arguments += ["split", "--mode", splitMode.rawValue, "--every", "\(splitEvery)", "--ranges", splitRanges, items[0].url.path]
        case .pages:
            arguments += ["pages", "--keep", keepSpec, items[0].url.path]
        case .toPDF:
            arguments += ["office", "--to", "pdf"] + items.map(\.url.path)
        case .toWord:
            arguments += ["office", "--to", "docx"] + items.map(\.url.path)
        case .fromImages:
            arguments += ["images"] + items.map(\.url.path)
        case .toImages:
            return
        }

        cancelled = false
        buffer = Data()
        withAnimation(Theme.screenSpring) {
            resetStates()
            phase = .working
        }

        let task = Process()
        task.executableURL = enginePython.url
        task.arguments = arguments
        task.environment = engineEnvironment()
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
        cancelled = true
        if let task = process, task.isRunning { task.terminate() }
    }

    // MARK: PDF -> images (done here with PDFKit; the Python engine cannot draw pages)

    private func exportImages() {
        guard let source = items.first?.url, let document else { return }
        let dpi = imageDPI
        let count = document.pageCount
        let stem = source.deletingPathExtension().lastPathComponent
        var folder = source.deletingLastPathComponent().appendingPathComponent(stem + "-صور", isDirectory: true)
        var attempt = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = source.deletingLastPathComponent().appendingPathComponent("\(stem)-صور-\(attempt)", isDirectory: true)
            attempt += 1
        }

        cancelled = false
        withAnimation(Theme.screenSpring) {
            resetStates()
            jobTotal = count
            phase = .working
        }

        DispatchQueue.global(qos: .userInitiated).async {
            var written: [URL] = []
            var failure: String?
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                let digits = String(count).count
                for index in 0..<count {
                    if self.cancelled { break }
                    try autoreleasepool {
                        guard let page = document.page(at: index), let data = Self.jpeg(of: page, dpi: dpi) else {
                            throw CocoaError(.fileWriteUnknown)
                        }
                        let number = String(repeating: "0", count: max(0, digits - String(index + 1).count)) + String(index + 1)
                        let file = folder.appendingPathComponent("\(stem)-\(number).jpg")
                        try data.write(to: file, options: .atomic)
                        written.append(file)
                    }
                    DispatchQueue.main.async {
                        withAnimation(.easeOut(duration: 0.3)) { self.jobDone = index + 1 }
                    }
                }
            } catch {
                failure = "تعذّر حفظ الصور"
            }
            let wasCancelled = self.cancelled
            if wasCancelled || failure != nil {
                // Leave nothing half-done behind.
                for file in written { try? FileManager.default.removeItem(at: file) }
                try? FileManager.default.removeItem(at: folder)
                written = []
            }
            let outputs = written.map { OutputFile(url: $0, size: fileSize($0)) }
            DispatchQueue.main.async {
                withAnimation(Theme.screenSpring) {
                    self.jobOutputs = outputs
                    self.jobFolder = outputs.isEmpty ? nil : folder
                    if outputs.isEmpty { self.jobError = wasCancelled ? "ألغيت العملية" : (failure ?? "تعذّر حفظ الصور") }
                    self.phase = .done
                }
            }
        }
    }

    /// Draws one page on white paper at the given resolution and returns it as a JPEG.
    private static func jpeg(of page: PDFPage, dpi: Int) -> Data? {
        let bounds = page.bounds(for: .cropBox)
        let sideways = page.rotation % 180 != 0
        let points = sideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        var scale = CGFloat(dpi) / 72
        scale = min(scale, 7000 / max(points.width, points.height, 1))  // keep huge pages within reason
        let width = max(1, Int((points.width * scale).rounded()))
        let height = max(1, Int((points.height * scale).rounded()))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        let picture = page.thumbnail(of: CGSize(width: width, height: height), for: .cropBox)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        picture.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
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
                    jobFailed = event["failed"] as? [String] ?? []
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
            if (event["reached"] as? Bool) == false { notes[items[index].id] = "ما وصل للحجم المطلوب" }
        case "unchanged":
            state = .unchanged(size: int64("size"), noImages: (event["reason"] as? String) == "no_images")
            if (event["reason"] as? String) == "under_target" { notes[items[index].id] = "أصغر من الحجم المطلوب أصلاً" }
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
