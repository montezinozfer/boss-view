import Foundation

/// A color in sRGB with components in the 0...1 range.
public struct RGBAColor: Codable, Sendable, Equatable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0)
}

public enum TextAlignment: String, Codable, Sendable, CaseIterable {
    case leading
    case center
    case trailing
}

/// Stroke drawn around glyphs. `relativeWidth` is a fraction of the font size.
public struct TextOutline: Codable, Sendable, Equatable {
    public var color: RGBAColor
    public var relativeWidth: Double

    public init(color: RGBAColor = .black, relativeWidth: Double = 0.06) {
        self.color = color
        self.relativeWidth = relativeWidth
    }
}

/// Drop shadow behind glyphs. Offsets and blur are fractions of the font size.
public struct TextShadow: Codable, Sendable, Equatable {
    public var color: RGBAColor
    public var relativeOffsetX: Double
    public var relativeOffsetY: Double
    public var relativeBlur: Double

    public init(
        color: RGBAColor = RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.6),
        relativeOffsetX: Double = 0.03,
        relativeOffsetY: Double = 0.03,
        relativeBlur: Double = 0.08
    ) {
        self.color = color
        self.relativeOffsetX = relativeOffsetX
        self.relativeOffsetY = relativeOffsetY
        self.relativeBlur = relativeBlur
    }
}

/// How slide text looks. Sizes are resolution independent:
/// `relativeSize` is the font size as a fraction of the output height.
public struct TextStyle: Codable, Sendable, Equatable {
    public var fontName: String
    public var relativeSize: Double
    public var color: RGBAColor
    public var outline: TextOutline?
    public var shadow: TextShadow?
    public var alignment: TextAlignment

    public init(
        fontName: String = "Helvetica Neue Bold",
        relativeSize: Double = 0.08,
        color: RGBAColor = .white,
        outline: TextOutline? = TextOutline(),
        shadow: TextShadow? = TextShadow(),
        alignment: TextAlignment = .center
    ) {
        self.fontName = fontName
        self.relativeSize = relativeSize
        self.color = color
        self.outline = outline
        self.shadow = shadow
        self.alignment = alignment
    }

    public static let `default` = TextStyle()
}

/// One screen of text.
public struct Slide: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var text: String
    public var style: TextStyle

    public init(id: UUID = UUID(), text: String, style: TextStyle = .default) {
        self.id = id
        self.text = text
        self.style = style
    }
}

/// A pointer to a media file on disk.
public struct MediaReference: Codable, Sendable, Equatable {
    public var url: URL

    public init(url: URL) {
        self.url = url
    }
}
