import AppKit

/// Borderless output window. It never takes keyboard focus away from the control window.
private final class FullScreenOutputWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Layer-hosting view that reports its size so the compositor can lay out its layers.
private final class OutputHostView: NSView {
    var onResize: ((CGSize, CGFloat) -> Void)?

    init(rootLayer: CALayer) {
        super.init(frame: .zero)
        let host = CALayer()
        host.backgroundColor = CGColor(gray: 0, alpha: 1)
        layer = host
        wantsLayer = true
        host.addSublayer(rootLayer)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        notify()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        notify()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        notify()
    }

    private func notify() {
        onResize?(bounds.size, window?.backingScaleFactor ?? 1)
    }
}

/// Owns the window that shows the compositor's layers to the audience.
@MainActor
public final class OutputWindowController {
    /// Where the output should be shown.
    public enum Target: Hashable, Sendable {
        case hidden
        /// A normal resizable 16:9 window, for working with a single screen.
        case windowed
        /// Full screen on a specific display.
        case display(CGDirectDisplayID)
    }

    public private(set) var target: Target = .hidden

    /// `false` while the target display is disconnected.
    public var isShowing: Bool { window != nil }

    private let compositor: OutputCompositor
    private var window: NSWindow?
    private var observer: NSObjectProtocol?

    public init(compositor: OutputCompositor) {
        self.compositor = compositor
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reconcile()
            }
        }
    }

    public func setTarget(_ newTarget: Target) {
        guard newTarget != target else { return }
        target = newTarget
        closeWindow()
        reconcile()
    }

    /// Makes the window match `target` and the screens that exist right now.
    /// If the target display is gone the output hides; it never moves to another screen.
    /// When the display comes back the output returns to it.
    private func reconcile() {
        switch target {
        case .hidden:
            closeWindow()
        case .windowed:
            if window == nil {
                present(makeWindowedWindow())
            }
        case .display(let id):
            guard let screen = NSScreen.bossViewScreen(for: id) else {
                closeWindow()
                return
            }
            if let window {
                if window.frame != screen.frame {
                    window.setFrame(screen.frame, display: true)
                }
            } else {
                present(makeFullScreenWindow(on: screen))
            }
        }
    }

    private func present(_ newWindow: NSWindow) {
        let host = OutputHostView(rootLayer: compositor.rootLayer)
        host.onResize = { [weak self] size, scale in
            self?.compositor.resize(to: size, scale: scale)
        }
        newWindow.contentView = host
        newWindow.isReleasedWhenClosed = false
        newWindow.hidesOnDeactivate = false
        window = newWindow
        newWindow.orderFrontRegardless()
    }

    private func closeWindow() {
        guard let window else { return }
        compositor.rootLayer.removeFromSuperlayer()
        window.orderOut(nil)
        window.contentView = nil
        self.window = nil
    }

    private func makeFullScreenWindow(on screen: NSScreen) -> NSWindow {
        let window = FullScreenOutputWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        // Above the menu bar and the Dock, so no system UI shows on the output.
        window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.setFrame(screen.frame, display: true)
        return window
    }

    private func makeWindowedWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
            styleMask: [.titled, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "BossView Output"
        window.contentAspectRatio = NSSize(width: 16, height: 9)
        window.backgroundColor = .black
        window.center()
        return window
    }
}
