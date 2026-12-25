/// A layer of the output, back to front.
public enum OutputLayer: String, Codable, Sendable, CaseIterable {
    case background
    case slide
}

/// What is on air right now, one entry per layer.
///
/// This is the only contract between BossViewCore and the renderer:
/// the compositor receives an `OutputState` and makes the screen match it.
public struct OutputState: Codable, Sendable, Equatable {
    public var background: MediaReference?
    public var slide: Slide?

    public init(background: MediaReference? = nil, slide: Slide? = nil) {
        self.background = background
        self.slide = slide
    }

    /// Nothing on any layer: the output is black.
    public static let empty = OutputState()

    public var isEmpty: Bool {
        background == nil && slide == nil
    }
}
