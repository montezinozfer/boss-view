import AppKit
import BossViewCore
import BossViewRender
import Observation
import UniformTypeIdentifiers

/// The app's state: a `Workspace` plus the things it cannot hold because they
/// touch the screen or the disk (output window, library on disk, autosave).
///
/// Every command is applied to the workspace and its live state is sent to the
/// output in the same main-thread turn. Disk work happens later, off the main thread.
@MainActor
@Observable
final class AppModel {
    private(set) var workspace = Workspace()
    /// The library list, filtered by the search text. Kept here so that live
    /// commands do not run the search again.
    private(set) var libraryResults: [Presentation] = []
    /// `false` until the library has been read from disk.
    private(set) var isLoaded = false
    private(set) var outputTarget: OutputWindowController.Target = .hidden
    private(set) var backgroundName: String?
    private(set) var errorMessage: String?
    private(set) var lastTriggerMilliseconds: Double?

    var showsTimings = false

    let displays = DisplayManager()

    @ObservationIgnored private let compositor: OutputCompositor
    @ObservationIgnored private let output: OutputWindowController
    @ObservationIgnored private let store: LibraryStore
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var presentationSaver: Autosaver<Presentation>?
    @ObservationIgnored private var playlistSaver: Autosaver<Playlist>?
    /// Disk work in the order it was asked for.
    @ObservationIgnored private var persistence: Task<Void, Never>?
    /// What the output was last told to draw ahead of time.
    @ObservationIgnored private var preparedSlides: [Slide] = []
    /// Where the output was last shown, to bring it back there.
    @ObservationIgnored private var lastVisibleTarget: OutputWindowController.Target?
    @ObservationIgnored private var openPanel: NSOpenPanel?

    private enum Key {
        static let playlist = "lastPlaylistID"
        static let presentation = "lastPresentationID"
        static let advancesAcross = "advancesAcrossPresentations"
    }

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
        presentationSaver = Autosaver<Presentation>(
            onFailure: { [weak self] _, error in
                Task { @MainActor in
                    self?.errorMessage = error.localizedDescription
                }
            },
            save: { presentation in
                _ = try await store.save(presentation)
            }
        )
        playlistSaver = Autosaver<Playlist>(
            onFailure: { [weak self] _, error in
                Task { @MainActor in
                    self?.errorMessage = error.localizedDescription
                }
            },
            save: { playlist in
                _ = try await store.save(playlist)
            }
        )
    }

    // MARK: Library on disk

    /// Reads the library. Runs once at launch; reading happens off the main thread.
    func load() async {
        guard !isLoaded else { return }
        let contents: LibraryStore.Contents
        do {
            contents = try await store.load()
        } catch {
            errorMessage = error.localizedDescription
            contents = LibraryStore.Contents()
        }
        if !contents.unreadable.isEmpty {
            let names = contents.unreadable.map(\.url.lastPathComponent).joined(separator: ", ")
            errorMessage = String(localized: "No se pudo leer: \(names)")
        }

        var loaded = Workspace(
            library: Library(presentations: contents.presentations, playlists: contents.playlists),
            playlistID: defaults.string(forKey: Key.playlist).flatMap(UUID.init(uuidString:)),
            selectedPresentationID: defaults.string(forKey: Key.presentation).flatMap(UUID.init(uuidString:))
        )
        loaded.advancesAcrossPresentations = defaults.bool(forKey: Key.advancesAcross)
        // A background chosen while the library was loading stays on air.
        loaded.setBackground(workspace.live.state.background)
        let changes = loaded.ensurePlaylist(title: String(localized: "Servicio"))

        workspace = loaded
        libraryResults = loaded.libraryResults
        isLoaded = true
        persist(changes)
        prepareOutput()
    }

    /// Writes pending changes now. Called before the app quits.
    /// - Returns: `false` if something could not be saved.
    func flush() async -> Bool {
        await persistence?.value
        let presentations = await presentationSaver?.flush() ?? []
        let playlists = await playlistSaver?.flush() ?? []
        return presentations.isEmpty && playlists.isEmpty
    }

    /// Whether the audience can see the output right now.
    var isOutputVisible: Bool {
        outputTarget != .hidden
    }

    /// Hands the documents an edit left behind to the autosavers and the store,
    /// keeping the order in which edits were made.
    private func persist(_ changes: WorkspaceChanges) {
        guard !changes.isEmpty else { return }
        let previous = persistence
        let store = store
        let presentationSaver = presentationSaver
        let playlistSaver = playlistSaver
        persistence = Task { [weak self] in
            await previous?.value
            for presentation in changes.savedPresentations {
                await presentationSaver?.schedule(presentation)
            }
            for playlist in changes.savedPlaylists {
                await playlistSaver?.schedule(playlist)
            }
            for id in changes.deleted {
                // Nothing pending may write the file again after it is gone.
                await presentationSaver?.discard(id)
                await playlistSaver?.discard(id)
                do {
                    _ = try await store.delete(id)
                } catch {
                    self?.errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: Output

    func setOutputTarget(_ target: OutputWindowController.Target) {
        if target != .hidden {
            lastVisibleTarget = target
        }
        outputTarget = target
        output.setTarget(target)
    }

    /// Hides the output, or brings it back where it was last shown.
    func toggleOutput() {
        if outputTarget == .hidden {
            setOutputTarget(lastVisibleTarget ?? .windowed)
        } else {
            setOutputTarget(.hidden)
        }
    }

    // MARK: Choosing (never changes the output)

    var searchText: String {
        get { workspace.searchText }
        set {
            workspace.searchText = newValue
            libraryResults = workspace.libraryResults
        }
    }

    var advancesAcrossPresentations: Bool {
        get { workspace.advancesAcrossPresentations }
        set {
            workspace.advancesAcrossPresentations = newValue
            defaults.set(newValue, forKey: Key.advancesAcross)
            prepareOutput()
        }
    }

    func selectPresentation(_ id: UUID) {
        choose { $0.selectPresentation(id) }
    }

    func selectPlaylistItem(_ itemID: UUID) {
        choose { $0.selectPlaylistItem(itemID) }
    }

    func selectPlaylist(_ id: UUID) {
        choose { $0.selectPlaylist(id) }
    }

    func selectNextPresentation() {
        choose { $0.selectNextPresentation() }
    }

    func selectPreviousPresentation() {
        choose { $0.selectPreviousPresentation() }
    }

    private func choose(_ command: (inout Workspace) -> Bool) {
        guard isLoaded else { return }
        _ = command(&workspace)
        didChangeSelection()
    }

    private func didChangeSelection() {
        defaults.set(workspace.playlistID?.uuidString, forKey: Key.playlist)
        defaults.set(workspace.selection?.presentationID.uuidString, forKey: Key.presentation)
        prepareOutput()
    }

    /// Tells the output which slides may be triggered next, so their text is
    /// drawn ahead of time.
    private func prepareOutput() {
        let slides = workspace.slidesToPrepare
        guard slides != preparedSlides else { return }
        preparedSlides = slides
        compositor.prepare(slides)
    }

    // MARK: Live commands

    func trigger(_ index: Int) {
        perform { $0.trigger(index) }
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

    /// Asks for a background video without blocking the window: slides can
    /// still be triggered while the file panel is open.
    func chooseVideo() {
        if let openPanel {
            openPanel.makeKeyAndOrderFront(nil)
            return
        }
        let panel = NSOpenPanel()
        // Any file can be picked on purpose: a non-video must fail safely.
        panel.allowedContentTypes = [.movie, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        openPanel = panel
        Task {
            let response = await panel.begin()
            openPanel = nil
            guard response == .OK, let url = panel.url else { return }
            await setBackground(url)
        }
    }

    func dismissError() {
        errorMessage = nil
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

    /// Runs a live command and applies the new state to the output in the same
    /// main-thread turn, timing both together.
    private func perform(_ command: (inout Workspace) -> Void) {
        // Before the library is read only the background can change.
        var updated = workspace
        let elapsed = Signposts.measure("trigger") {
            command(&updated)
            compositor.apply(updated.live.state)
        }
        let selectionChanged = updated.selection != workspace.selection
        workspace = updated
        lastTriggerMilliseconds = Signposts.milliseconds(elapsed)
        if selectionChanged {
            didChangeSelection()
        } else {
            prepareOutput()
        }
    }

    // MARK: Editing

    func createPresentation(title: String, lyrics: String, addToPlaylist: Bool) {
        edit { $0.createPresentation(title: title, lyrics: lyrics, addToPlaylist: addToPlaylist) }
    }

    func renamePresentation(_ id: UUID, to title: String) {
        edit { $0.renamePresentation(id, to: title) }
    }

    func deletePresentation(_ id: UUID) {
        edit { $0.deletePresentation(id) }
    }

    func createPlaylist(title: String) {
        edit { $0.createPlaylist(title: title) }
    }

    func renamePlaylist(_ id: UUID, to title: String) {
        edit { $0.renamePlaylist(id, to: title) }
    }

    func deletePlaylist(_ id: UUID) {
        edit {
            var changes = $0.deletePlaylist(id)
            // There is always a playlist to add songs to.
            let created = $0.ensurePlaylist(title: String(localized: "Servicio"))
            changes.savedPlaylists += created.savedPlaylists
            return changes
        }
    }

    func addToPlaylist(_ presentationID: UUID) {
        edit { $0.addToPlaylist(presentationID) }
    }

    func addHeader(_ title: String) {
        edit { $0.addHeader(title) }
    }

    func renameHeader(_ itemID: UUID, to title: String) {
        edit { $0.renameHeader(itemID, to: title) }
    }

    func movePlaylistItems(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        edit { $0.movePlaylistItems(fromOffsets: offsets, toOffset: destination) }
    }

    func removePlaylistItem(_ itemID: UUID) {
        edit { $0.removePlaylistItem(itemID) }
    }

    private func edit(_ command: (inout Workspace) -> WorkspaceChanges) {
        guard isLoaded else { return }
        let changes = command(&workspace)
        libraryResults = workspace.libraryResults
        persist(changes)
        didChangeSelection()
    }
}
