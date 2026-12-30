import BossViewCore
import SwiftUI

/// Left column: the playlist in use on top, the library with search below.
struct SidebarView: View {
    @Bindable var model: AppModel
    var onNewSong: () -> Void

    @State private var prompt: TextPrompt?
    @State private var promptText = ""
    @State private var presentationToDelete: Presentation?
    @State private var playlistToDelete: Playlist?

    /// A request for a line of text: a new name or a new title.
    private enum TextPrompt: Equatable {
        case newPlaylist
        case renamePlaylist(UUID)
        case newHeader
        case renameHeader(UUID)
        case renamePresentation(UUID)
    }

    var body: some View {
        VSplitView {
            playlistSection
                .frame(minHeight: 140, idealHeight: 260)
            librarySection
                .frame(minHeight: 180)
        }
        .alert(promptTitle, isPresented: isPrompting) {
            TextField("Nombre", text: $promptText)
            Button("Aceptar") { commitPrompt() }
                .keyboardShortcut(.defaultAction)
            Button("Cancelar", role: .cancel) { prompt = nil }
        }
        .confirmationDialog(
            deletePresentationTitle,
            isPresented: Binding(
                get: { presentationToDelete != nil },
                set: { if !$0 { presentationToDelete = nil } }
            )
        ) {
            Button("Borrar canción", role: .destructive) {
                if let id = presentationToDelete?.id {
                    model.deletePresentation(id)
                }
                presentationToDelete = nil
            }
            Button("Cancelar", role: .cancel) { presentationToDelete = nil }
        } message: {
            Text("Se quitará de la biblioteca y de todas las listas. El archivo se mueve a la papelera de la biblioteca.")
        }
        .confirmationDialog(
            deletePlaylistTitle,
            isPresented: Binding(
                get: { playlistToDelete != nil },
                set: { if !$0 { playlistToDelete = nil } }
            )
        ) {
            Button("Borrar lista", role: .destructive) {
                if let id = playlistToDelete?.id {
                    model.deletePlaylist(id)
                }
                playlistToDelete = nil
            }
            Button("Cancelar", role: .cancel) { playlistToDelete = nil }
        } message: {
            Text("Las canciones siguen en la biblioteca.")
        }
    }

    // MARK: Playlist

    private var playlistSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                playlistMenu
                Spacer(minLength: 0)
                Button {
                    ask(.newHeader, initial: "")
                } label: {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                }
                .buttonStyle(.borderless)
                .help("Añadir cabecera")
                .disabled(model.workspace.playlist == nil)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            if model.workspace.playlistEntries.isEmpty {
                emptyHint("Añade canciones desde la biblioteca con doble clic.")
            } else {
                List(selection: playlistSelection) {
                    ForEach(model.workspace.playlistEntries) { entry in
                        playlistRow(entry)
                            .tag(entry.id)
                    }
                    .onMove { offsets, destination in
                        model.movePlaylistItems(fromOffsets: offsets, toOffset: destination)
                    }
                }
                .listStyle(.inset)
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let itemID = ids.first {
                        playlistRowMenu(itemID)
                    }
                }
            }
        }
    }

    private var playlistMenu: some View {
        Menu {
            ForEach(model.workspace.library.playlists) { playlist in
                Button {
                    model.selectPlaylist(playlist.id)
                } label: {
                    if playlist.id == model.workspace.playlistID {
                        Label(title(of: playlist), systemImage: "checkmark")
                    } else {
                        Text(verbatim: title(of: playlist))
                    }
                }
            }
            Divider()
            Button("Nueva lista…") { ask(.newPlaylist, initial: "") }
            if let playlist = model.workspace.playlist {
                Button("Renombrar lista…") { ask(.renamePlaylist(playlist.id), initial: playlist.title) }
                Button("Borrar lista…", role: .destructive) { playlistToDelete = playlist }
            }
        } label: {
            Text(verbatim: model.workspace.playlist.map(title(of:)) ?? String(localized: "Lista"))
                .font(.headline)
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Lista del servicio")
    }

    private var playlistSelection: Binding<UUID?> {
        Binding(
            get: { model.workspace.selection?.itemID },
            set: { newValue in
                // Headers and missing rows cannot be chosen; the model ignores them.
                if let newValue {
                    model.selectPlaylistItem(newValue)
                }
            }
        )
    }

    @ViewBuilder
    private func playlistRow(_ entry: PlaylistEntry) -> some View {
        switch entry.content {
        case .header(let text):
            Text(verbatim: text.isEmpty ? String(localized: "Cabecera") : text)
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .selectionDisabled()
        case .presentation(let presentation):
            presentationLabel(presentation)
        case .missing:
            Label("Canción borrada", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.secondary)
                .selectionDisabled()
        case .media(let media):
            Label {
                Text(verbatim: media.url.lastPathComponent)
            } icon: {
                Image(systemName: "film")
            }
            .foregroundStyle(.secondary)
            .selectionDisabled()
        }
    }

    @ViewBuilder
    private func playlistRowMenu(_ itemID: UUID) -> some View {
        if let entry = model.workspace.playlistEntries.first(where: { $0.id == itemID }) {
            if case .header(let text) = entry.content {
                Button("Renombrar cabecera…") { ask(.renameHeader(itemID), initial: text) }
            }
            Button("Quitar de la lista") { model.removePlaylistItem(itemID) }
        }
    }

    // MARK: Library

    private var librarySection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("Biblioteca").font(.headline)
                Spacer(minLength: 0)
                Button(action: onNewSong) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Nueva canción")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            TextField("Buscar por título o letra", text: $model.searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)

            let results = model.workspace.libraryResults
            if results.isEmpty {
                emptyHint(
                    model.searchText.isEmpty
                        ? "Todavía no hay canciones. Crea la primera con el botón +."
                        : "Ninguna canción coincide con la búsqueda."
                )
            } else {
                List(selection: librarySelection) {
                    ForEach(results) { presentation in
                        presentationLabel(presentation)
                            .tag(presentation.id)
                    }
                }
                .listStyle(.inset)
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let id = ids.first, let presentation = model.workspace.library.presentation(id) {
                        Button("Añadir a la lista") { model.addToPlaylist(id) }
                            .disabled(model.workspace.playlist == nil)
                        Button("Renombrar…") { ask(.renamePresentation(id), initial: presentation.title) }
                        Divider()
                        Button("Borrar…", role: .destructive) { presentationToDelete = presentation }
                    }
                } primaryAction: { ids in
                    // Double click.
                    if let id = ids.first {
                        model.addToPlaylist(id)
                    }
                }
            }
        }
    }

    private var librarySelection: Binding<UUID?> {
        Binding(
            get: {
                // A song chosen from the playlist is highlighted there, not here.
                guard let selection = model.workspace.selection, selection.itemID == nil else { return nil }
                return selection.presentationID
            },
            set: { newValue in
                if let newValue {
                    model.selectPresentation(newValue)
                }
            }
        )
    }

    // MARK: Shared pieces

    private func presentationLabel(_ presentation: Presentation) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: title(of: presentation))
                .lineLimit(1)
            Spacer(minLength: 0)
            if model.workspace.onAirPresentationID == presentation.id {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundStyle(.red)
                    .help("Al aire")
            }
        }
    }

    private func emptyHint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func title(of presentation: Presentation) -> String {
        presentation.title.isEmpty ? String(localized: "Sin título") : presentation.title
    }

    private func title(of playlist: Playlist) -> String {
        playlist.title.isEmpty ? String(localized: "Sin título") : playlist.title
    }

    // MARK: Text prompt

    private func ask(_ request: TextPrompt, initial: String) {
        promptText = initial
        prompt = request
    }

    private var isPrompting: Binding<Bool> {
        Binding(
            get: { prompt != nil },
            set: { if !$0 { prompt = nil } }
        )
    }

    private var promptTitle: LocalizedStringKey {
        switch prompt {
        case .newPlaylist: "Nueva lista"
        case .renamePlaylist: "Renombrar lista"
        case .newHeader: "Nueva cabecera"
        case .renameHeader: "Renombrar cabecera"
        case .renamePresentation: "Renombrar canción"
        case nil: ""
        }
    }

    private func commitPrompt() {
        let text = promptText
        switch prompt {
        case .newPlaylist: model.createPlaylist(title: text)
        case .renamePlaylist(let id): model.renamePlaylist(id, to: text)
        case .newHeader: model.addHeader(text)
        case .renameHeader(let itemID): model.renameHeader(itemID, to: text)
        case .renamePresentation(let id): model.renamePresentation(id, to: text)
        case nil: break
        }
        prompt = nil
    }

    private var deletePresentationTitle: Text {
        Text("¿Borrar \"\(presentationToDelete.map(title(of:)) ?? "")\"?")
    }

    private var deletePlaylistTitle: Text {
        Text("¿Borrar la lista \"\(playlistToDelete.map(title(of:)) ?? "")\"?")
    }
}
