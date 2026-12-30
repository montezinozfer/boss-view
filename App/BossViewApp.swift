import AppKit
import SwiftUI

@main
struct BossViewApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // A single control window: there is one output and one thing on air.
        Window("BossView", id: "control") {
            MainWindowView(model: model)
                .task {
                    delegate.isOutputVisible = { [model] in model.isOutputVisible }
                    delegate.beforeQuit = { [model] in
                        await model.flush()
                    }
                    await model.load()
                }
        }
    }
}

/// Guards quitting: asks first while the audience can see the output, and
/// holds the app open until unsaved changes are on disk.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Saves pending changes; `false` if something could not be saved.
    var beforeQuit: (@MainActor () async -> Bool)?
    var isOutputVisible: (@MainActor () -> Bool)?
    private var isQuitting = false

    /// Closing the control window must not take the output down with it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isQuitting else { return .terminateLater }
        if isOutputVisible?() == true {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: "La salida está visible")
            alert.informativeText = String(localized: "Si sales ahora, el público verá el escritorio.")
            alert.addButton(withTitle: String(localized: "Cancelar"))
            alert.addButton(withTitle: String(localized: "Salir"))
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        }
        guard let beforeQuit else { return .terminateNow }
        isQuitting = true
        Task {
            var shouldQuit = await beforeQuit()
            if !shouldQuit {
                let alert = NSAlert()
                alert.alertStyle = .critical
                alert.messageText = String(localized: "No se pudieron guardar los cambios")
                alert.informativeText = String(localized: "Si sales ahora, se perderán los últimos cambios.")
                alert.addButton(withTitle: String(localized: "Cancelar"))
                alert.addButton(withTitle: String(localized: "Salir sin guardar"))
                shouldQuit = alert.runModal() == .alertSecondButtonReturn
            }
            isQuitting = false
            sender.reply(toApplicationShouldTerminate: shouldQuit)
        }
        return .terminateLater
    }
}
