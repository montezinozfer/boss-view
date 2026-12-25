import BossViewCore
import BossViewRender
import SwiftUI

struct ContentView: View {
    @Bindable var model: SpikeModel
    @FocusState private var slidesFocused: Bool

    var body: some View {
        HSplitView {
            controls
                .frame(minWidth: 300, idealWidth: 340, maxWidth: 440)
            slides
                .frame(minWidth: 380)
        }
        .frame(minWidth: 760, minHeight: 500)
    }

    // MARK: Left column

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Salida").font(.headline)
                Picker("Pantalla", selection: outputTarget) {
                    Text("Oculta").tag(OutputWindowController.Target.hidden)
                    Text("Ventana").tag(OutputWindowController.Target.windowed)
                    ForEach(model.displays.displays) { display in
                        Text(verbatim: label(for: display))
                            .tag(OutputWindowController.Target.display(display.id))
                    }
                }
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Fondo").font(.headline)
                HStack {
                    Button("Elegir video…") { model.chooseVideo() }
                    Text(verbatim: model.backgroundName ?? "—")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Letra").font(.headline)
                TextEditor(text: $model.lyrics)
                    .font(.body)
                    .frame(minHeight: 160)
                    .border(.separator)
                Text("Separa los slides con una línea en blanco o una línea con un guion (-).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Cargar letra") {
                    model.loadLyrics()
                    slidesFocused = true
                }
                .disabled(model.lyrics.isEmpty)
            }

            if let message = model.errorMessage {
                Text(verbatim: message)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Toggle("Mostrar tiempos", isOn: $model.showsTimings)
            if model.showsTimings, let milliseconds = model.lastTriggerMilliseconds {
                Text(verbatim: String(format: "%.2f ms", milliseconds))
                    .monospacedDigit()
                    .foregroundStyle(milliseconds < 16 ? Color.secondary : Color.red)
            }
        }
        .padding()
    }

    private var outputTarget: Binding<OutputWindowController.Target> {
        Binding(
            get: { model.outputTarget },
            set: { model.setOutputTarget($0) }
        )
    }

    private func label(for display: Display) -> String {
        let size = "\(Int(display.size.width))×\(Int(display.size.height))"
        return display.isMain ? "\(display.name) (\(size), principal)" : "\(display.name) (\(size))"
    }

    // MARK: Right column

    private var slides: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Limpiar slide") { model.clear(.slide) }
                    .keyboardShortcut("1", modifiers: .command)
                    .help("⌘1")
                Button("Limpiar fondo") { model.clear(.background) }
                    .keyboardShortcut("2", modifiers: .command)
                    .help("⌘2")
                Button("Limpiar todo") { model.clearAll() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .help("Esc")
                Spacer()
            }
            .padding(10)

            Divider()

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(model.live.slides.enumerated()), id: \.element.id) { index, slide in
                        slideRow(slide, index: index)
                    }
                }
                .padding(10)
            }
            .focusable()
            .focused($slidesFocused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.rightArrow, .downArrow, .space]) { _ in
                model.next()
                return .handled
            }
            .onKeyPress(keys: [.leftArrow, .upArrow]) { _ in
                model.previous()
                return .handled
            }
        }
    }

    private func slideRow(_ slide: Slide, index: Int) -> some View {
        let isOnAir = model.live.state.slide?.id == slide.id
        let isCurrent = model.live.currentIndex == index
        return Button {
            model.go(index)
            slidesFocused = true
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(verbatim: "\(index + 1)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 24, alignment: .trailing)
                Text(verbatim: slide.text)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isOnAir ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isCurrent ? Color.accentColor : Color.clear, lineWidth: 2)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
