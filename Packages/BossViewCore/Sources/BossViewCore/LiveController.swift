import Foundation

/// State machine for what is on air.
///
/// Commands go in, an immutable `OutputState` comes out. It is a value type
/// with no side effects: it never touches disk, the network or the screen,
/// so every command is synchronous and safe to call while live.
public struct LiveController: Sendable, Equatable {
    /// Slides of the loaded presentation.
    public private(set) var slides: [Slide] = []

    /// The presentation the loaded slides come from, if they were loaded from one.
    public private(set) var presentationID: UUID?

    /// Index of the last slide sent to the output, if any.
    /// It survives `clear(.slide)` so `next()` continues from where the operator was.
    public private(set) var currentIndex: Int?

    /// What every layer shows right now.
    public private(set) var state: OutputState = .empty

    public init() {}

    /// Replaces the loaded slides. The output is left untouched:
    /// loading a presentation must never change what the audience sees.
    public mutating func load(_ slides: [Slide]) {
        self.slides = slides
        presentationID = nil
        currentIndex = nil
    }

    /// Replaces the loaded slides with those of `presentation`, with its theme
    /// applied, so every slide that goes on air carries a style.
    /// The output is left untouched.
    public mutating func load(_ presentation: Presentation) {
        load(presentation.resolvedSlides)
        presentationID = presentation.id
    }

    /// What a click on a slide does: sends slide `index` of `presentation` to the
    /// output, loading the presentation first if another one was loaded. If that
    /// slide is already on air it is taken off instead and the background stays.
    /// - Returns: `false` if `index` is out of range; nothing changes.
    @discardableResult
    public mutating func trigger(_ index: Int, of presentation: Presentation) -> Bool {
        let resolved = presentation.resolvedSlides
        guard resolved.indices.contains(index) else { return false }
        guard state.slide == resolved[index] else {
            return go(index, of: presentation)
        }
        // Keeps the position, so `next()` continues from here.
        if presentationID != presentation.id || slides != resolved {
            load(presentation)
        }
        currentIndex = index
        state.slide = nil
        return true
    }

    /// Sends slide `index` of `presentation` to the output, loading the
    /// presentation first if another one, or an older version of it, was loaded.
    /// - Returns: `false` if `index` is out of range; nothing changes.
    @discardableResult
    public mutating func go(_ index: Int, of presentation: Presentation) -> Bool {
        let resolved = presentation.resolvedSlides
        guard resolved.indices.contains(index) else { return false }
        if presentationID != presentation.id || slides != resolved {
            load(presentation)
        }
        return go(index)
    }

    /// Sends the slide at `index` to the output.
    /// - Returns: `false` if `index` is out of range; the output is unchanged.
    @discardableResult
    public mutating func go(_ index: Int) -> Bool {
        guard slides.indices.contains(index) else { return false }
        currentIndex = index
        state.slide = slides[index]
        return true
    }

    /// Advances one slide. With nothing sent yet it goes to the first slide.
    /// On the last slide it does nothing.
    @discardableResult
    public mutating func next() -> Bool {
        go(currentIndex.map { $0 + 1 } ?? 0)
    }

    /// Goes back one slide. On the first slide, or with nothing sent yet, it does nothing.
    @discardableResult
    public mutating func previous() -> Bool {
        guard let currentIndex else { return false }
        return go(currentIndex - 1)
    }

    /// Sets or removes the background.
    public mutating func setBackground(_ media: MediaReference?) {
        state.background = media
    }

    /// Empties one layer.
    public mutating func clear(_ layer: OutputLayer) {
        switch layer {
        case .background: state.background = nil
        case .slide: state.slide = nil
        }
    }

    /// Empties every layer: the output goes black.
    public mutating func clearAll() {
        state = .empty
    }
}
