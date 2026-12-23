import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Level: String, CaseIterable, Identifiable {
    case light, medium, strong

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "خفيف"
        case .medium: return "متوسط"
        case .strong: return "قوي"
        }
    }

    var subtitle: String {
        switch self {
        case .light: return "للطباعة"
        case .medium: return "للإرسال والعرض"
        case .strong: return "أصغر حجم"
        }
    }

    var detail: String {
        switch self {
        case .light: return "200 dpi"
        case .medium: return "150 dpi"
        case .strong: return "100 dpi"
        }
    }

    var symbol: String {
        switch self {
        case .light: return "dial.low"
        case .medium: return "dial.medium"
        case .strong: return "dial.high"
        }
    }
}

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

    /// 0...1 progress of this file.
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

/// Lets a background thread hand bytes back without tripping concurrency checks.
private final class DataBox: @unchecked Sendable {
    var data = Data()
}

final class AppModel: ObservableObject, @unchecked Sendable {
    static let shared = AppModel()

    enum Phase { case empty, ready, working, done }

    @Published var phase: Phase = .empty
    @Published var items: [PDFItem] = []
    @Published var level: Level = .medium
    @Published var notice: String?

    private var process: Process?
    private var buffer = Data()
    private var cancelled = false

    // MARK: Derived values

    var overallFraction: Double {
        items.isEmpty ? 0 : items.map(\.fraction).reduce(0, +) / Double(items.count)
    }

    var currentItem: PDFItem? {
        items.first { !$0.isFinished && $0.state != .waiting } ?? items.first { !$0.isFinished }
    }

    var outputs: [URL] {
        items.compactMap { if case .done(let out, _, _, _, _) = $0.state { return out } else { return nil } }
    }

    /// Bytes before / after across the files that were actually compressed.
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
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
            fresh.append(PDFItem(url: url, size: size))
        }
        guard !fresh.isEmpty else {
            if found.isEmpty { flash("هذي مو ملفات PDF") }
            return
        }
        withAnimation(Theme.screenSpring) {
            if startingOver { items = [] }
            items.append(contentsOf: fresh)
            phase = .ready
        }
    }

    func remove(_ item: PDFItem) {
        guard phase == .ready else { return }
        withAnimation(Theme.screenSpring) {
            items.removeAll { $0.id == item.id }
            if items.isEmpty { phase = .empty }
        }
    }

    func reset() {
        guard phase != .working else { return }
        withAnimation(Theme.screenSpring) {
            items = []
            phase = .empty
        }
    }

    func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "اختر"
        panel.message = "اختر ملف PDF أو أكثر"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func revealOutputs() {
        let urls = outputs
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    func reveal(_ item: PDFItem) {
        if case .done(let out, _, _, _, _) = item.state {
            NSWorkspace.shared.activateFileViewerSelecting([out])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([item.url])
        }
    }

    private func flash(_ message: String) {
        withAnimation(Theme.quickSpring) { notice = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard self?.notice == message else { return }
            withAnimation(Theme.quickSpring) { self?.notice = nil }
        }
    }

    // MARK: Engine

    func start() {
        guard phase == .ready, !items.isEmpty, process == nil else { return }
        guard let script = Bundle.main.url(forResource: "pdf_compress", withExtension: "py") else {
            flash("محرك الضغط ناقص من التطبيق")
            return
        }
        cancelled = false
        buffer = Data()
        withAnimation(Theme.screenSpring) {
            for index in items.indices { items[index].state = .waiting }
            phase = .working
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        task.arguments = ["-B", "-W", "ignore", script.path, "--json", "--level", level.rawValue] + items.map(\.url.path)
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONIOENCODING"] = "utf-8"
        task.environment = environment
        let output = Pipe(), errors = Pipe()
        task.standardOutput = output
        task.standardError = errors
        do {
            try task.run()
        } catch {
            finish(status: -1, stderr: "تعذّر تشغيل بايثون على هذا الجهاز")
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
            let status = task.terminationStatus
            let message = String(decoding: errorBox.data, as: UTF8.self)
            DispatchQueue.main.async { self.finish(status: status, stderr: message) }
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
        guard let index = event["index"] as? Int, items.indices.contains(index),
              let kind = event["event"] as? String else { return }
        func int64(_ key: String) -> Int64 { (event[key] as? NSNumber)?.int64Value ?? 0 }
        func int(_ key: String) -> Int { (event[key] as? NSNumber)?.intValue ?? 0 }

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

    private func finish(status: Int32, stderr: String) {
        process = nil
        let lastLine = stderr.split(separator: "\n").last.map(String.init) ?? ""
        withAnimation(Theme.screenSpring) {
            for index in items.indices where !items[index].isFinished {
                items[index].state = cancelled ? .cancelled : .failed(lastLine)
            }
            phase = .done
        }
    }
}
