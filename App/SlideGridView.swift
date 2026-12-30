import BossViewCore
import SwiftUI

/// The slides of the chosen song. A click puts a slide on air; a click on the
/// one on air takes it off.
struct SlideGridView: View {
    var model: AppModel
    var onNewSong: () -> Void
    /// Called after a click on a slide, so the window can give the keyboard to the grid.
    var onDidTrigger: () -> Void = {}

    private let columns = [GridItem(.adaptive(minimum: 200, maximum: 320), spacing: 12)]

    var body: some View {
        if let presentation = model.workspace.selectedPresentation {
            let slides = model.workspace.slides
            if slides.isEmpty {
                ContentUnavailableView(
                    "Esta canción no tiene slides",
                    systemImage: "rectangle.dashed",
                    description: Text("Bórrala y créala de nuevo pegando su letra.")
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(verbatim: presentation.title.isEmpty ? String(localized: "Sin título") : presentation.title)
                                .font(.title2.weight(.semibold))
                                .lineLimit(1)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                                    SlideCell(
                                        slide: slide,
                                        number: index + 1,
                                        isOnAir: model.workspace.onAirSlideID == slide.id
                                    ) {
                                        model.trigger(index)
                                        onDidTrigger()
                                    }
                                    .id(slide.id)
                                }
                            }
                        }
                        .padding(16)
                    }
                    .onChange(of: model.workspace.onAirSlideID) { _, id in
                        // Keeps the slide the audience sees in view while using the keyboard.
                        if let id {
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo(id)
                            }
                        }
                    }
                }
            }
        } else if !model.isLoaded {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.workspace.library.presentations.isEmpty {
            ContentUnavailableView {
                Label("Crea tu primera canción", systemImage: "music.note.list")
            } description: {
                Text("Pega la letra y BossView la reparte en slides.")
            } actions: {
                Button("Nueva canción", action: onNewSong)
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView(
                "Elige una canción",
                systemImage: "hand.point.left",
                description: Text("Haz clic en una canción de la lista o de la biblioteca para ver sus slides.")
            )
        }
    }
}

/// One slide of the grid, with the proportions of the output.
private struct SlideCell: View {
    let slide: Slide
    let number: Int
    let isOnAir: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                ZStack {
                    Color.black
                    Text(verbatim: slide.text)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.5)
                        .padding(10)
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(isOnAir ? Color.red : Color.primary.opacity(0.15), lineWidth: isOnAir ? 3 : 1)
                )

                HStack(spacing: 6) {
                    Text(verbatim: "\(number)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    if let group = slide.group, !group.isEmpty {
                        Text(verbatim: group)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if isOnAir {
                        Text("AL AIRE")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.red)
                    }
                }
                .font(.caption)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isOnAir ? "Clic para quitarlo de la salida" : "Clic para ponerlo al aire")
    }
}
