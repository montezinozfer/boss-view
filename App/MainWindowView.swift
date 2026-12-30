import BossViewCore
import BossViewRender
import SwiftUI

/// The control window: sidebar, slide grid and a toolbar with the output,
/// the clear buttons and the background.
struct MainWindowView: View {
    @Bindable var model: AppModel
    @State private var showsNewSong = false
    @FocusState private var gridFocused: Bool

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model) { showsNewSong = true }
                .navigationSplitViewColumnWidth(min: 220, ideal: 270, max: 400)
        } detail: {
            VStack(spacing: 0) {
                SlideGridView(
                    model: model,
                    onNewSong: { showsNewSong = true },
                    onDidTrigger: { gridFocused = true }
                )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .focusable()
                    .focused($gridFocused)
                    .focusEffectDisabled()
                    .onKeyPress(keys: [.rightArrow, .downArrow, .space]) { _ in
                        model.next()
                        return .handled
                    }
                    .onKeyPress(keys: [.leftArrow, .upArrow]) { _ in
                        model.previous()
                        return .handled
                    }
                statusBar
            }
        }
        .frame(minWidth: 860, minHeight: 520)
        .toolbar { toolbar }
        .sheet(isPresented: $showsNewSong) {
            NewSongSheet(model: model)
        }
        .onChange(of: model.workspace.selection) {
            // After choosing a song the arrows drive its slides.
            gridFocused = true
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            outputMenu
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.chooseVideo()
            } label: {
                Label("Fondo", systemImage: "film")
            }
            .help(backgroundHelp)

            Button {
                model.clear(.slide)
            } label: {
                Label("Limpiar slide", systemImage: "text.badge.minus")
            }
            .keyboardShortcut("1", modifiers: .command)
            .help("Quitar la letra y dejar el fondo (⌘1)")

            Button {
                model.clear(.background)
            } label: {
                Label("Limpiar fondo", systemImage: "rectangle.slash")
            }
            .keyboardShortcut("2", modifiers: .command)
            .help("Quitar el fondo (⌘2)")

            Button {
                model.clearAll()
            } label: {
                Label("Limpiar todo", systemImage: "xmark.circle")
            }
            .keyboardShortcut(.escape, modifiers: [])
            .help("Dejar la salida en negro (Esc)")
        }
    }

    private var outputMenu: some View {
        Menu {
            Picker("Salida", selection: outputTarget) {
                Text("Oculta").tag(OutputWindowController.Target.hidden)
                Text("En una ventana").tag(OutputWindowController.Target.windowed)
                ForEach(model.displays.displays) { display in
                    Text(verbatim: label(for: display))
                        .tag(OutputWindowController.Target.display(display.id))
                }
            }
            .pickerStyle(.inline)
            Divider()
            Button(model.outputTarget == .hidden ? "Mostrar salida" : "Ocultar salida") {
                model.toggleOutput()
            }
        } label: {
            Label {
                Text(verbatim: outputTitle)
            } icon: {
                Image(systemName: model.outputTarget == .hidden ? "display.trianglebadge.exclamationmark" : "display")
            }
            .labelStyle(.titleAndIcon)
        }
        .help("Dónde se ve la salida")
    }

    private var outputTarget: Binding<OutputWindowController.Target> {
        Binding(
            get: { model.outputTarget },
            set: { model.setOutputTarget($0) }
        )
    }

    private var outputTitle: String {
        switch model.outputTarget {
        case .hidden:
            return String(localized: "Salida: oculta")
        case .windowed:
            return String(localized: "Salida: ventana")
        case .display(let id):
            let name = model.displays.displays.first { $0.id == id }?.name
            return name.map { String(localized: "Salida: \($0)") } ?? String(localized: "Salida: pantalla desconectada")
        }
    }

    private func label(for display: Display) -> String {
        let size = "\(Int(display.size.width))×\(Int(display.size.height))"
        return display.isMain
            ? String(localized: "\(display.name) (\(size), esta pantalla)")
            : "\(display.name) (\(size))"
    }

    private var backgroundHelp: Text {
        if let name = model.backgroundName {
            Text("Fondo actual: \(name). Clic para elegir otro video.")
        } else {
            Text("Elegir un video de fondo")
        }
    }

    // MARK: Status bar

    @ViewBuilder
    private var statusBar: some View {
        if model.errorMessage != nil || (model.showsTimings && model.lastTriggerMilliseconds != nil) {
            Divider()
            HStack(spacing: 8) {
                if let message = model.errorMessage {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(verbatim: message)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .textSelection(.enabled)
                    Button("Cerrar aviso") { model.dismissError() }
                        .buttonStyle(.borderless)
                }
                Spacer(minLength: 0)
                if model.showsTimings, let milliseconds = model.lastTriggerMilliseconds {
                    Text(verbatim: String(format: "%.2f ms", milliseconds))
                        .monospacedDigit()
                        .foregroundStyle(milliseconds < 16 ? Color.secondary : Color.red)
                }
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }
}
