#if DEBUG
import LucyCore
import SwiftUI

/// Pictures every state of the window without the internet or Apple Music. Never part of a released Lucy.
/// Run with LUCY_DEMO=<folder for pictures>.
@MainActor enum Demo {
    static let folder = ProcessInfo.processInfo.environment["LUCY_DEMO"].map { URL(filePath: $0) }
    static let form: SongForm? = folder.map { _ in SongForm(lookup: Lookup(), adder: adder, delay: .zero) }
    static let adder = Adder()
    static var picker: CoverPicker?

    struct Lookup: SongLookup {
        func videoTitle(for link: URL) async throws -> String {
            if link.absoluteString.contains("offline") { throw LucyError.offline }
            return link.absoluteString.contains("unsure") ? "Somebody New Song Idea" : "Sample Artist - Midnight Drive (Demo) (Unreleased)"
        }
        func artistNames(matching text: String) async -> [String] {
            ["Sample Artist", "Sampha", "Sam Smith", "Sam Fender", "Samara Joy"].filter { $0.lowercased().hasPrefix(text.lowercased()) }
        }
    }
    final class Adder: SongAdding, @unchecked Sendable {
        var error: LucyError?
        var isHeld = false
        func makeFile(link: URL, details: SongDetails, cover: Data, stage: @escaping @Sendable (AddStage) -> Void) async throws -> URL {
            stage(.downloading(0.42))
            while isHeld { try await Task.sleep(for: .milliseconds(20)) }
            if let error { throw error }
            return URL(filePath: "/dev/null")
        }
        func addToMusic(_ file: URL) async throws {}
    }

    static func cover(_ width: Int, _ height: Int) -> Data {
        let art = Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [.orange, .pink, .indigo]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.fill(Path(ellipseIn: CGRect(x: size.width * 0.3, y: size.height * 0.2, width: size.height * 0.4, height: size.height * 0.4)), with: .color(.yellow.opacity(0.8)))
        }
        let renderer = ImageRenderer(content: art.frame(width: CGFloat(width), height: CGFloat(height)))
        return NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
    }

    static func run(_ form: SongForm) {
        Task {
            try? await Task.sleep(for: .seconds(1))
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            try? await Task.sleep(for: .seconds(1))
            print("in front:", NSApp.isActive)
            setlinebuf(stdout)
            if let engine = ProcessInfo.processInfo.environment["LUCY_SEARCH"].flatMap(ImageSearch.init) { await search(form, engine); exit(0) }
            if ProcessInfo.processInfo.environment["LUCY_SIZES"] != nil { await sizes(form); exit(0) }
            window?.setContentSize(WindowLayout.usual)
            if ProcessInfo.processInfo.environment["LUCY_KEYS"] == nil { for look in [NSAppearance.Name.darkAqua, .aqua] {
                NSApp.appearance = NSAppearance(named: look)
                await pictures(form, look == .aqua ? "light" : "dark")
            } }
            NSApp.activate(ignoringOtherApps: true)
            await keyboard(form)
            exit(0)
        }
    }

    private static func fill(_ form: SongForm) async {
        form.addAnother()
        try? await Task.sleep(for: .milliseconds(200))
        form.link = "https://youtu.be/aaaaaaaaaaa"
        try? await Task.sleep(for: .milliseconds(400))
        form.isFindingCover = false
        form.album = "Unreleased"
        form.useCover(cover(600, 600))
    }

    private static func sizes(_ form: SongForm) async {
        await fill(form)
        adder.error = .musicNotAllowed
        await form.add()
        for (name, size) in [("tiny", CGSize(width: 300, height: 200)), ("wide", CGSize(width: 1500, height: 560)),
                             ("tall", CGSize(width: 800, height: 900)), ("big", CGSize(width: 1500, height: 900))] {
            window?.setContentSize(size)
            await shoot("size-\(name)")
            print(name, window?.contentLayoutRect.size as Any)
        }
        form.useCover(cover(900, 500))
        await shoot("size-crop")
    }

    private static func pictures(_ form: SongForm, _ look: String) async {
        form.addAnother()
        await shoot("\(look)-empty")
        form.link = "hello"
        await shoot("\(look)-badlink")
        form.link = "https://youtu.be/offline-aaa"
        await shoot("\(look)-offline")
        await fill(form)
        await shoot("\(look)-filled")
        adder.isHeld = true
        Task { await form.add() }
        await shoot("\(look)-working")
        adder.error = .musicNotAllowed; adder.isHeld = false
        await shoot("\(look)-failed")
        adder.error = nil
        await form.tryAgain()
        await shoot("\(look)-added")
        form.addAnother()
        form.link = "https://youtu.be/unsure-aaaa"
        try? await Task.sleep(for: .milliseconds(400))
        form.isFindingCover = false
        await shoot("\(look)-unsure")
        form.song = String(repeating: "A Very Long Song Name ", count: 6)
        form.artist = "Sam"
        focusArtist()
        await shoot("\(look)-long-suggestions")
        form.useCover(cover(900, 500))
        await shoot("\(look)-crop")
        form.cancelCrop()
        try? await Task.sleep(for: .milliseconds(600))
    }

    /// Picks the first picture from a real search.
    private static func search(_ form: SongForm, _ engine: ImageSearch) async {
        UserDefaults.standard.set(engine.rawValue, forKey: "imageSearch")
        form.artist = "SZA"; form.song = "Ctrl"
        for script in ["window.lucyUseFirst()", "document.images.length && (() => { const i = [...document.images].find(i => i.clientWidth >= 90 && i.clientHeight >= 90 && i.getBoundingClientRect().top > 0 && i.getBoundingClientRect().bottom < innerHeight); const r = i.getBoundingClientRect(); i.dispatchEvent(new DragEvent('dragstart', {bubbles: true, clientX: r.left + 40, clientY: r.top + 40})); window.lucyUseDragged(); return 'drag' })()"] {
            form.isFindingCover = true
            try? await Task.sleep(for: .seconds(5))
            await shoot("search-\(engine.rawValue)")
            guard let picker else { return print("no picker") }
            if picker.isAskingForPerson { return print("asked for a person") }
            let found = try? await picker.web.evaluateJavaScript(script, in: nil, contentWorld: .defaultClient)
            let started = Date()
            while form.isFindingCover, form.coverToCrop == nil, form.coverProblem == nil, Date().timeIntervalSince(started) < 15 {
                try? await Task.sleep(for: .milliseconds(100))
            }
            let size = form.coverToCrop?.pixelSize ?? form.cover.flatMap { try? CoverImage(data: $0) }?.pixelSize
            print(engine.rawValue, "found:", found ?? "nil", "got:", size as Any, "needs crop:", form.coverToCrop != nil, "problem:", form.coverProblem ?? "none",
                  "in", String(format: "%.1f s", Date().timeIntervalSince(started)))
            if form.coverToCrop != nil { form.finishCrop(form.coverToCrop!.centeredSquare) }
            try? await Task.sleep(for: .seconds(1))
        }
        UserDefaults.standard.removeObject(forKey: "imageSearch")
    }

    // MARK: Keys

    private static var window: NSWindow? { NSApp.windows.first { $0.isVisible && $0.sheetParent == nil && $0.title == "Lucy" } }

    private static func press(_ code: UInt16, _ text: String) async {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window!.windowNumber, context: nil, characters: text,
                                         charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
            NSApp.sendEvent(event)
        }
        try? await Task.sleep(for: .milliseconds(250))
    }
    /// Clicks the artist field, found by where it is in the window.
    private static func focusArtist() {
        guard let window else { return }
        let at = NSPoint(x: 640, y: window.frame.height - 260)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
        }
    }

    private static func keyboard(_ form: SongForm) async {
        await fill(form)
        try? await Task.sleep(for: .milliseconds(600))
        focusArtist()
        try? await Task.sleep(for: .milliseconds(300))
        form.artist = "sam"
        try? await Task.sleep(for: .milliseconds(300))
        print("suggestions:", form.suggestions)
        await press(125, "\u{F701}"); await press(125, "\u{F701}")
        await shoot("keyboard-list")
        await press(36, "\r")
        print("down down return ->", form.artist, form.phase)
        form.artist = "sam"
        try? await Task.sleep(for: .milliseconds(300))
        await press(53, "\u{1B}")
        print("escape ->", form.suggestions, form.artist)
        NSApp.activate(ignoringOtherApps: true)
        try? await Task.sleep(for: .milliseconds(400))
        await press(48, "\t")
        await press(36, "\r")
        try? await Task.sleep(for: .milliseconds(300))
        print("tab return ->", form.phase, form.canAdd, "in front:", NSApp.isActive)
        // Closing the window while adding must ask first.
        form.addAnother(); await fill(form)
        adder.isHeld = true
        Task { await form.add() }
        try? await Task.sleep(for: .milliseconds(300))
        answerQuestion(1)
        window?.performClose(nil)
        try? await Task.sleep(for: .milliseconds(1500))
        print("keep adding ->", form.phase, "window visible:", window != nil)
        answerQuestion(2)
        NSApp.terminate(nil)
        try? await Task.sleep(for: .seconds(5))
        print("still running, which is wrong")
    }

    private static func answerQuestion(_ button: Int) {
        let timer = Timer(timeInterval: 0.6, repeats: false) { _ in
            MainActor.assumeIsolated {
                print("asked:", NSApp.modalWindow != nil)
                NSApp.stopModal(withCode: button == 1 ? .alertFirstButtonReturn : .alertSecondButtonReturn)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func shoot(_ name: String) async {
        try? await Task.sleep(for: .milliseconds(900))
        guard let folder, let window else { return print("no window for", name) }
        let target = window.attachedSheet ?? window
        let process = Process()
        process.executableURL = URL(filePath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", "\(target.windowNumber)", folder.appending(path: "\(name).png").path]
        try? process.run()
        process.waitUntilExit()
    }
}
#endif
