import BossViewCore
import SwiftUI

/// Creates a song from a title and pasted lyrics.
struct NewSongSheet: View {
    var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var lyrics = ""
    @State private var addToPlaylist = true
    @FocusState private var titleFocused: Bool

    private var slideCount: Int {
        LyricsParser.slides(from: lyrics).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nueva canción").font(.title2.weight(.semibold))

            TextField("Título", text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)

            VStack(alignment: .leading, spacing: 4) {
                Text("Letra").font(.headline)
                TextEditor(text: $lyrics)
                    .font(.body)
                    .frame(minHeight: 220)
                    .border(.separator)
                Text("Separa los slides con una línea en blanco o una línea con un guion (-).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if let playlist = model.workspace.playlist {
                    Toggle(isOn: $addToPlaylist) {
                        Text("Añadir a la lista \"\(playlist.title)\"")
                    }
                }
                Spacer()
                Text("\(slideCount) slides")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Crear") {
                    model.createPresentation(title: title, lyrics: lyrics, addToPlaylist: addToPlaylist)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(slideCount == 0)
            }
        }
        .padding(20)
        .frame(minWidth: 480, idealWidth: 540, minHeight: 440)
        .onAppear { titleFocused = true }
    }
}
