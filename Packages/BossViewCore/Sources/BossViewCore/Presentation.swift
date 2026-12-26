import Foundation

/// A reusable look for slides.
public struct Theme: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var style: TextStyle

    public init(id: UUID = UUID(), name: String = "Default", style: TextStyle = .default) {
        self.id = id
        self.name = name
        self.style = style
    }
}

/// A song or any other sequence of slides shown together.
public struct Presentation: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    public var author: String?
    public var copyright: String?
    /// Look of every slide that has no style of its own.
    public var theme: Theme
    public var slides: [Slide]
    public var modifiedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        copyright: String? = nil,
        theme: Theme = Theme(),
        slides: [Slide] = [],
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.copyright = copyright
        self.theme = theme
        self.slides = slides
        self.modifiedAt = modifiedAt
    }

    /// Builds a presentation from pasted lyrics, one slide per block of text.
    public init(title: String, lyrics: String, theme: Theme = Theme()) {
        self.init(title: title, theme: theme, slides: LyricsParser.slides(from: lyrics))
    }

    /// The slides as they go on air: each one carries a style,
    /// its own if it has one and the theme's otherwise.
    public var resolvedSlides: [Slide] {
        slides.map { slide in
            var resolved = slide
            resolved.style = slide.style ?? theme.style
            return resolved
        }
    }
}
