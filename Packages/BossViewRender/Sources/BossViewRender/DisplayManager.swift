import AppKit
import Observation

/// A screen connected to the Mac.
public struct Display: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let name: String
    /// Size in points.
    public let size: CGSize
    /// The screen that holds the menu bar.
    public let isMain: Bool
}

extension NSScreen {
    /// Stable identifier of the physical display behind this screen.
    var bossViewDisplayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func bossViewScreen(for id: CGDirectDisplayID) -> NSScreen? {
        screens.first { $0.bossViewDisplayID == id }
    }
}

/// Lists connected displays and keeps the list current as screens come and go.
/// Meant to live for the whole life of the app.
@MainActor
@Observable
public final class DisplayManager {
    public private(set) var displays: [Display] = []

    @ObservationIgnored private var observer: NSObjectProtocol?

    public init() {
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }
    }

    public func refresh() {
        let mainID = CGMainDisplayID()
        let current = NSScreen.screens.compactMap { screen -> Display? in
            guard let id = screen.bossViewDisplayID else { return nil }
            return Display(
                id: id,
                name: screen.localizedName,
                size: screen.frame.size,
                isMain: id == mainID
            )
        }
        if current != displays {
            displays = current
        }
    }
}
