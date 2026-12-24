import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        // Developer tool: `Warraq --snapshot <folder>` writes a PNG of every screen and quits.
        if let flag = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > flag + 1 {
            Snapshot.run(into: CommandLine.arguments[flag + 1])
            return
        }
        // Developer tool: `Warraq --engine-info` reports which Python the engine will run on.
        if CommandLine.arguments.contains("--engine-info") {
            exit(EngineInfo.run())
        }
        WarraqApp.main()
    }
}

struct WarraqApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("ورّاق", id: "main") {
            RootView(model: .shared)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("فتح ملفات…") { AppModel.shared.pickFiles() }
                    .keyboardShortcut("o")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Files dropped on the Dock icon or opened with "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        AppModel.shared.add(urls)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.cancel()
    }
}

// MARK: - Engine check

enum EngineInfo {
    /// Prints the interpreter and library versions; returns 0 when the engine can run.
    static func run() -> Int32 {
        print("python: \(enginePython.url.path) (\(enginePython.bundled ? "packed inside the app" : "system"))")
        guard let script = Bundle.main.url(forResource: "pdf_compress", withExtension: "py") else {
            print("engine: missing")
            return 1
        }
        let check = "import sys; sys.path.insert(0, sys.argv[1]); import pdf_compress, PIL, pypdf; "
            + "print('versions: python', sys.version.split()[0], '| Pillow', PIL.__version__, '| pypdf', pypdf.__version__)"
        let task = Process()
        task.executableURL = enginePython.url
        task.arguments = ["-B", "-c", check, script.deletingLastPathComponent().path]
        task.environment = engineEnvironment()
        do {
            try task.run()
        } catch {
            print("engine: cannot start Python (\(error.localizedDescription))")
            return 1
        }
        task.waitUntilExit()
        print(task.terminationStatus == 0 ? "engine: ok" : "engine: FAILED")
        return task.terminationStatus
    }
}

// MARK: - Screen snapshots (for checking the design without clicking through the app)

enum Snapshot {
    static func run(into folder: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            for (name, model) in samples() {
                let host = NSHostingView(rootView: RootView(model: model))
                host.frame = NSRect(origin: .zero, size: windowSize)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance)
                window.contentView = host
                window.setFrameOrigin(NSPoint(x: -30000, y: -30000))  // far off-screen
                window.orderBack(nil)
                RunLoop.main.run(until: Date().addingTimeInterval(2.2))  // let the entrance animations settle
                host.layoutSubtreeIfNeeded()
                if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let file = directory.appendingPathComponent("\(name)-\(suffix).png")
                    try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
                }
                window.close()
            }
        }
    }

    private static func samples() -> [(String, AppModel)] {
        func file(_ name: String, _ megabytes: Double) -> PDFItem {
            PDFItem(url: URL(fileURLWithPath: "/Users/example/Documents/" + name), size: Int64(megabytes * 1_048_576))
        }
        func output(_ name: String) -> URL {
            URL(fileURLWithPath: "/Users/example/Documents/" + name)
        }
        let three = [file("عرض المشروع النهائي.pdf", 18.6), file("Brand Guidelines 2026.pdf", 42.3), file("فاتورة ديسمبر.pdf", 0.4)]

        let home = AppModel()

        let pending = AppModel()
        pending.items = three

        let compress = AppModel()
        compress.items = three
        compress.choose(.compress)
        compress.compressTargetKB = 1024
        compress.compressGray = true

        let merge = AppModel()
        merge.items = three
        merge.choose(.merge)

        // A real 12-page file so the split and page screens show true page counts and previews.
        let sample = samplePDF(pages: 12)
        let single = [PDFItem(url: sample, size: fileSize(sample))]

        let split = AppModel()
        split.items = single
        split.choose(.split)
        split.splitMode = .ranges
        split.splitRanges = "1-3, 5, 8-12"

        let pages = AppModel()
        pages.items = single
        pages.choose(.pages)
        pages.removedPages = [2, 7]
        pages.rotations = [4: 90]

        let working = AppModel()
        working.items = three
        working.tool = .compress
        working.items[0].state = .done(out: output("عرض المشروع النهائي-مضغوط.pdf"), old: 19_503_513, new: 1_258_291, changed: 14, total: 15)
        working.items[1].state = .working(done: 22, total: 61)
        working.phase = .working

        let done = AppModel()
        done.items = three
        done.tool = .compress
        done.items[0].state = .done(out: output("عرض المشروع النهائي-مضغوط.pdf"), old: 19_503_513, new: 1_258_291, changed: 14, total: 15)
        done.items[1].state = .done(out: output("Brand Guidelines 2026-مضغوط.pdf"), old: 44_354_764, new: 6_920_601, changed: 58, total: 61)
        done.items[2].state = .unchanged(size: 419_430, noImages: true)
        done.phase = .done

        let merged = AppModel()
        merged.items = three
        merged.tool = .merge
        merged.jobOutputs = [OutputFile(url: output("عرض المشروع النهائي-مدموج.pdf"), size: 64_300_000)]
        merged.phase = .done

        let splitDone = AppModel()
        splitDone.items = single
        splitDone.tool = .split
        splitDone.jobFolder = output("العقد-تقسيم")
        splitDone.jobOutputs = [("العقد-جزء 1.pdf", 1...3), ("العقد-جزء 2.pdf", 5...5), ("العقد-جزء 3.pdf", 8...12)]
            .map { OutputFile(url: output($0.0), size: 380_000, pages: $0.1) }
        splitDone.phase = .done

        let failed = AppModel()
        failed.items = single
        failed.tool = .split
        failed.jobError = "النطاق «\u{2066}14-20\u{2069}» خارج صفحات الملف (الملف فيه 12 صفحة)"
        failed.phase = .done

        let toWord = AppModel()
        toWord.items = [three[0]]
        toWord.choose(.toWord)

        let toPDF = AppModel()
        toPDF.items = [file("خطة التسويق.docx", 1.2), file("Pitch Deck.pptx", 8.4)]
        toPDF.tool = .toPDF
        toPDF.jobOutputs = [OutputFile(url: output("خطة التسويق.pdf"), size: 640_000), OutputFile(url: output("Pitch Deck.pdf"), size: 5_200_000)]
        toPDF.phase = .done

        let fromImages = AppModel()
        fromImages.items = [file("IMG_2041.heic", 2.8), file("IMG_2042.heic", 3.1), file("شعار المتجر.png", 0.2), file("scan-page-3.jpg", 1.4)]
        fromImages.choose(.fromImages)

        let toImages = AppModel()
        toImages.items = single
        toImages.choose(.toImages)

        return [
            ("14-from-images", fromImages), ("15-to-images", toImages),
            ("12-to-word", toWord), ("13-to-pdf-done", toPDF),
            ("01-home", home), ("02-home-files", pending), ("03-compress", compress), ("04-merge", merge),
            ("05-split", split), ("06-pages", pages), ("07-working", working), ("08-compress-done", done),
            ("09-merge-done", merged), ("10-split-done", splitDone), ("11-failed", failed),
        ]
    }

    /// Writes a small numbered PDF to the temporary folder for the snapshots.
    private static func samplePDF(pages: Int) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("العقد.pdf")
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return url }
        for page in 1...pages {
            context.beginPDFPage(nil)
            context.setFillColor(NSColor(hex: 0xEE4238).cgColor)
            context.fill(CGRect(x: 60, y: 700, width: 475, height: 60))
            context.setFillColor(NSColor(white: 0.82, alpha: 1).cgColor)
            for line in 0..<9 {
                context.fill(CGRect(x: 60, y: 620 - line * 42, width: line % 3 == 2 ? 300 : 475, height: 16))
            }
            let text = NSAttributedString(string: "\(page)", attributes: [.font: NSFont.boldSystemFont(ofSize: 150), .foregroundColor: NSColor(white: 0.25, alpha: 1)])
            let line = CTLineCreateWithAttributedString(text)
            context.textPosition = CGPoint(x: 230, y: 90)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }
}
