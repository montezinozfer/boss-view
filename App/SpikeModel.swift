import AppKit
import BossViewCore
import BossViewRender
import Observation
import UniformTypeIdentifiers

/// Glue for the spike: owns the live controller, pushes its state to the output
/// and keeps the lyrics in the library on disk.
/// Throwaway code; the real app model arrives in M3.
@MainActor
@Observable
final class SpikeModel {
    private(set) var live = LiveController()
    private(set) var outputTarget: OutputWindowController.Target = .hidden
    private(set) var backgroundName: String?
    private(set) var errorMessage: String?
    private(set) var lastTriggerMilliseconds: Double?

    var lyrics = ""
    var showsTimings = false

    let displays = DisplayManager()

    @ObservationIgnored private let compositor: OutputCompositor
    @ObservationIgnored private let output: OutputWindowController
    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private var autosaver: Autosaver<Presentation>?
    /// The presentation the lyrics are saved as.
    @ObservationIgnored private var presentation: Presentation?

    init() {
        let compositor = OutputCompositor()
        self.compositor = compositor
        self.output = OutputWindowController(compositor: compositor)

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
        let store = LibraryStore(
            root: documents.appendingPathComponent("BossView", isDirectory: true),
            untitledName: String(localized: "Sin título")
        )
        self.store = store

        compositor.onError = { [weak self] error in
            self?.errorMessage = error.localizedDescription
        }
        autosaver = Autosaver<Presentation>(
            onFailure: { [weak self] _, error in
                Task { @MainActor in
                    self?.errorMessage = error.localizedDescription
                }
            },
            save: { presentation in
                _ = try await store.save(presentation)
            }
        )
    }

    // MARK: Library

    /// Loads the presentation saved last, if any. Reading happens off the main thread.
    func restore() async {
        let contents: LibraryStore.Contents
        do {
            contents = try await store.load()
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        if !contents.unreadable.isEmpty {
            let names = contents.unreadable.map(\.url.lastPathComponent).joined(separator: ", ")
            errorMessage = String(localized: "No se pudo leer: \(names)")
        }
        // Lyrics typed while the library was loading win over the saved ones.
        guard presentation == nil, lyrics.isEmpty,
              let latest = contents.presentations.max(by: { $0.modifiedAt < $1.modifiedAt })
        else { return }
        presentation = latest
        lyrics = latest.slides.map(\.text).joined(separator: "\n\n")
        live.load(latest)
        compositor.prepare(live.slides)
    }

    /// Writes pending changes now. Called before the app quits.
    func flush() async {
        await autosaver?.flush()
    }

    // MARK: Output

    func setOutputTarget(_ target: OutputWindowController.Target) {
        outputTarget = target
        output.setTarget(target)
    }

    // MARK: Content

    func loadLyrics() {
        let slides = LyricsParser.slides(from: lyrics)
        let firstLine = slides.first?.text.split(whereSeparator: \.isNewline).first.map(String.init)
        var updated = presentation ?? Presentation(title: "")
        updated.title = firstLine ?? ""
        updated.slides = slides
        updated.modifiedAt = Date()
        presentation = updated

        live.load(updated)
        compositor.prepare(live.slides)

        // Saved in the background shortly after; showing slides never waits for disk.
        if let autosaver {
            Task {
                await autosaver.schedule(updated)
            }
        }
    }

    func chooseVideo() {
        let panel = NSOpenPanel()
        // Any file can be picked on purpose: a non-video must fail safely.
        panel.allowedContentTypes = [.movie, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            await setBackground(url)
        }
    }

    private func setBackground(_ url: URL) async {
        do {
            try await BackgroundLayer.validate(url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        errorMessage = nil
        backgroundName = url.lastPathComponent
        perform { $0.setBackground(MediaReference(url: url)) }
    }

    // MARK: Live commands

    func go(_ index: Int) {
        perform { $0.go(index) }
    }

    func next() {
        perform { $0.next() }
    }

    func previous() {
        perform { $0.previous() }
    }

    func clear(_ layer: OutputLayer) {
        if layer == .background {
            backgroundName = nil
        }
        perform { $0.clear(layer) }
    }

    func clearAll() {
        backgroundName = nil
        perform { $0.clearAll() }
    }

    /// Runs a command and applies the new state to the output in the same
    /// main-thread turn, timing both together.
    private func perform(_ command: (inout LiveController) -> Void) {
        var controller = live
        let elapsed = Signposts.measure("trigger") {
            command(&controller)
            compositor.apply(controller.state)
        }
        live = controller
        lastTriggerMilliseconds = Signposts.milliseconds(elapsed)
    }
}
