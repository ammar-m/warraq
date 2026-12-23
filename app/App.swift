import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        // Developer tool: `PDFCompress --snapshot <folder>` writes a PNG of every screen and quits.
        if let flag = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > flag + 1 {
            Snapshot.run(into: CommandLine.arguments[flag + 1])
            return
        }
        PDFCompressApp.main()
    }
}

struct PDFCompressApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("ضغط PDF", id: "main") {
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

        let empty = AppModel()

        let ready = AppModel()
        ready.items = [file("عرض المشروع النهائي.pdf", 18.6), file("Brand Guidelines 2026.pdf", 42.3), file("فاتورة ديسمبر.pdf", 0.4)]
        ready.phase = .ready

        let working = AppModel()
        working.items = ready.items
        working.items[0].state = .done(out: output("عرض المشروع النهائي-مضغوط.pdf"), old: 19_503_513, new: 1_258_291, changed: 14, total: 15)
        working.items[1].state = .working(done: 22, total: 61)
        working.phase = .working

        let done = AppModel()
        done.items = ready.items
        done.items[0].state = .done(out: output("عرض المشروع النهائي-مضغوط.pdf"), old: 19_503_513, new: 1_258_291, changed: 14, total: 15)
        done.items[1].state = .done(out: output("Brand Guidelines 2026-مضغوط.pdf"), old: 44_354_764, new: 6_920_601, changed: 58, total: 61)
        done.items[2].state = .unchanged(size: 419_430, noImages: true)
        done.phase = .done

        let nothing = AppModel()
        nothing.items = [file("كتاب محمي.pdf", 3.2), file("فاتورة ديسمبر.pdf", 0.4)]
        nothing.items[0].state = .failed("الملف محمي بكلمة سر")
        nothing.items[1].state = .unchanged(size: 419_430, noImages: true)
        nothing.phase = .done

        return [("1-empty", empty), ("2-ready", ready), ("3-working", working), ("4-done", done), ("5-nothing", nothing)]
    }
}
