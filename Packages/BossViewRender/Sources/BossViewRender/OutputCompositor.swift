import BossViewCore
import QuartzCore

/// Makes the output layers match an `OutputState`. It is the only type that touches them.
@MainActor
public final class OutputCompositor {
    /// Root of the output layer tree. Host it in a window with `OutputWindowController`.
    public let rootLayer = CALayer()

    /// Crossfade length for slide and background changes, in seconds.
    public var transitionDuration: TimeInterval = 0.3

    /// Called when a layer cannot show what the state asks for. The output is left as it was.
    public var onError: (@MainActor (any Error) -> Void)?

    private let background = BackgroundLayer()
    private let text = SlideTextLayer()
    private var applied = OutputState.empty
    private var size = CGSize.zero
    private var scale: CGFloat = 1

    public init() {
        rootLayer.backgroundColor = CGColor(gray: 0, alpha: 1)
        rootLayer.masksToBounds = true
        rootLayer.addSublayer(background.layer)
        rootLayer.addSublayer(text.layer)
    }

    /// Announces the slides that may be shown next, so their text is drawn ahead
    /// of time and showing one does not wait for drawing.
    public func prepare(_ slides: [Slide]) {
        text.prepare(slides)
    }

    /// Updates only the layers whose content changed since the last call.
    /// Slide changes are synchronous; a new background loads asynchronously.
    public func apply(_ state: OutputState) {
        if state.slide != applied.slide {
            Signposts.measure("slide") {
                text.show(state.slide, duration: transitionDuration)
            }
        }
        if state.background != applied.background {
            let duration = transitionDuration
            if let media = state.background {
                Task { [background, weak self] in
                    do {
                        try await background.play(media.url, fadeDuration: duration)
                    } catch {
                        self?.onError?(error)
                    }
                }
            } else {
                background.clear(fadeDuration: duration)
            }
        }
        applied = state
    }

    /// Lays the layers out for a host of `size` points at `scale`.
    public func resize(to newSize: CGSize, scale newScale: CGFloat) {
        guard newSize != size || newScale != scale else { return }
        size = newSize
        scale = newScale
        let bounds = CGRect(origin: .zero, size: newSize)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rootLayer.frame = bounds
        background.layer.frame = bounds
        text.setFrame(bounds, scale: newScale)
        CATransaction.commit()
    }
}
