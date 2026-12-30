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
                    delegate.beforeQuit = { [model] in
                        await model.flush()
                    }
                    await model.load()
                }
        }
    }
}

/// Holds the app open at quit until unsaved changes are on disk.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var beforeQuit: (@MainActor () async -> Void)?
    private var isQuitting = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let beforeQuit else { return .terminateNow }
        guard !isQuitting else { return .terminateLater }
        isQuitting = true
        Task {
            await beforeQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
