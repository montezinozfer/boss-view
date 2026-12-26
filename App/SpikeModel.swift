import AppKit
import BossViewCore
import BossViewRender
import Observation
import UniformTypeIdentifiers

/// Glue for the M1 spike: owns the live controller and pushes its state to the output.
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

    init() {
        let compositor = OutputCompositor()
        self.compositor = compositor
        self.output = OutputWindowController(compositor: compositor)
        compositor.onError = { [weak self] error in
            self?.errorMessage = error.localizedDescription
        }
    }

    // MARK: Output

    func setOutputTarget(_ target: OutputWindowController.Target) {
        outputTarget = target
        output.setTarget(target)
    }

    // MARK: Content

    func loadLyrics() {
        live.load(LyricsParser.slides(from: lyrics))
        compositor.prepare(live.slides)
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
