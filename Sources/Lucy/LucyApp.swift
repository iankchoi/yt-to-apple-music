import LucyCore
import SwiftUI

@main enum Main {
    @MainActor static func main() {
        // Used only by scripts/build-app.sh.
        if let option = CommandLine.arguments.firstIndex(of: "--write-icon"), CommandLine.arguments.count > option + 1 {
            do { try AppIcon.write(to: URL(filePath: CommandLine.arguments[option + 1])) } catch { print(error); exit(1) }
            return
        }
        LucyApp.main()
    }
}

struct LucyApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Lucy", id: "main") {
            SongView(form: delegate.form)
        }
        .defaultSize(WindowLayout.usual)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .help) {
                Button("Acknowledgements") {
                    if let notices = Bundle.main.url(forResource: "NOTICES", withExtension: "txt") { NSWorkspace.shared.open(notices) }
                }
            }
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let form: SongForm = {
        #if DEBUG
        if let demo = Demo.form { return demo }
        #endif
        return SongForm(lookup: WebLookup(), adder: InstalledAdder.shared)
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if Demo.form != nil { return Demo.run(form) }
        #endif
        Task { await InstalledAdder.shared.updateIfDue() }
    }

    /// Without this, Lucy refuses to quit while the cover panel is open.
    func applicationDidUpdate(_ notification: Notification) {
        for window in NSApp.windows { window.attachedSheet?.preventsApplicationTerminationWhenModal = false }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard case .working = form.phase else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Stop adding this song?"
        alert.addButton(withTitle: "Keep Adding")
        alert.addButton(withTitle: "Stop")
        if alert.runModal() == .alertFirstButtonReturn {
            // The question can follow closing the window, so bring it back.
            sender.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        // Tidy up first, then quit for real.
        Task {
            await form.stop()
            sender.terminate(nil)
        }
        return .terminateCancel
    }
}

/// The real thing. Setting up copies the downloader into place, so it happens away from the window.
struct InstalledAdder: SongAdding {
    static let shared = InstalledAdder()

    private let parts = Task.detached { () throws -> (adder: SongAdder, downloader: Downloader) in
        let tools = try Tools.installed(), runner = ToolRunner()
        let downloader = Downloader(tools: tools, runner: runner, defaults: .standard)
        return (SongAdder(downloader: downloader, converter: Converter(tools: tools, runner: runner),
                          files: .standard, music: MusicLibrary(runner: runner)), downloader)
    }

    func makeFile(link: URL, details: SongDetails, cover: Data, stage: @escaping @Sendable (AddStage) -> Void) async throws -> URL {
        try await adder().makeFile(link: link, details: details, cover: cover, stage: stage)
    }
    func addToMusic(_ file: URL) async throws { try await adder().addToMusic(file) }
    func updateIfDue() async { try? await parts.value.downloader.updateIfDue(now: Date()) }

    private func adder() async throws -> SongAdder {
        do { return try await parts.value.adder } catch { throw LucyError.cantSave(error.localizedDescription) }
    }
}
