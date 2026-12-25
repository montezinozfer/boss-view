import BossViewCore
import CoreGraphics
import CoreText
import Foundation
import QuartzCore

extension RGBAColor {
    var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

/// Draws a slide's text with Core Text. Pure drawing code with no layer or
/// window involved, so the same output can later feed thumbnails.
public enum SlideTextRenderer {
    /// Empty band on each side of the text, as a fraction of the width.
    public static let horizontalMargin: CGFloat = 0.05

    /// Renders `slide` into a transparent bitmap of `size` points at `scale`.
    public static func image(for slide: Slide, size: CGSize, scale: CGFloat) -> CGImage? {
        let width = Int((size.width * scale).rounded())
        let height = Int((size.height * scale).rounded())
        guard width > 0, height > 0, !slide.text.isEmpty else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        else { return nil }

        draw(slide, in: context, size: CGSize(width: width, height: height))
        return context.makeImage()
    }

    /// Draws `slide` centered in a canvas of `size` pixels with a bottom-left origin.
    public static func draw(_ slide: Slide, in context: CGContext, size: CGSize) {
        let style = slide.style
        let fontSize = CGFloat(style.relativeSize) * size.height
        guard fontSize > 0 else { return }

        let base: [NSAttributedString.Key: Any] = [
            key(kCTFontAttributeName): CTFontCreateWithName(style.fontName as CFString, fontSize, nil),
            key(kCTParagraphStyleAttributeName): paragraphStyle(for: style.alignment),
        ]

        var fillAttributes = base
        fillAttributes[key(kCTForegroundColorAttributeName)] = style.color.cgColor
        let fillSetter = CTFramesetterCreateWithAttributedString(
            NSAttributedString(string: slide.text, attributes: fillAttributes)
        )

        let boxWidth = size.width * (1 - 2 * horizontalMargin)
        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
            fillSetter,
            CFRange(location: 0, length: 0),
            nil,
            CGSize(width: boxWidth, height: .greatestFiniteMagnitude),
            nil
        )
        let boxHeight = min(fitted.height.rounded(.up) + 2, size.height)
        let box = CGRect(
            x: (size.width - boxWidth) / 2,
            y: (size.height - boxHeight) / 2,
            width: boxWidth,
            height: boxHeight
        )
        let path = CGPath(rect: box, transform: nil)
        let wholeText = CFRange(location: 0, length: 0)

        context.saveGState()
        defer { context.restoreGState() }
        context.textMatrix = .identity
        context.setLineJoin(.round)

        if let shadow = style.shadow {
            context.setShadow(
                offset: CGSize(
                    width: CGFloat(shadow.relativeOffsetX) * fontSize,
                    height: -CGFloat(shadow.relativeOffsetY) * fontSize
                ),
                blur: CGFloat(shadow.relativeBlur) * fontSize,
                color: shadow.color.cgColor
            )
        }
        // One transparency layer so the shadow is cast by outline and fill together.
        context.beginTransparencyLayer(auxiliaryInfo: nil)

        if let outline = style.outline, outline.relativeWidth > 0 {
            // The stroke is centered on the glyph edge, so it is drawn at twice
            // the width and the fill on top hides its inner half.
            var strokeAttributes = base
            strokeAttributes[key(kCTForegroundColorAttributeName)] = outline.color.cgColor
            strokeAttributes[key(kCTStrokeColorAttributeName)] = outline.color.cgColor
            strokeAttributes[key(kCTStrokeWidthAttributeName)] = outline.relativeWidth * 2 * 100
            let strokeSetter = CTFramesetterCreateWithAttributedString(
                NSAttributedString(string: slide.text, attributes: strokeAttributes)
            )
            CTFrameDraw(CTFramesetterCreateFrame(strokeSetter, wholeText, path, nil), context)
        }

        CTFrameDraw(CTFramesetterCreateFrame(fillSetter, wholeText, path, nil), context)
        context.endTransparencyLayer()
    }

    private static func key(_ name: CFString) -> NSAttributedString.Key {
        NSAttributedString.Key(name as String)
    }

    private static func paragraphStyle(for alignment: TextAlignment) -> CTParagraphStyle {
        var ctAlignment: CTTextAlignment =
            switch alignment {
            case .leading: .left
            case .center: .center
            case .trailing: .right
            }
        return withUnsafePointer(to: &ctAlignment) { pointer in
            let setting = CTParagraphStyleSetting(
                spec: .alignment,
                valueSize: MemoryLayout<CTTextAlignment>.size,
                value: pointer
            )
            return CTParagraphStyleCreate([setting], 1)
        }
    }
}

/// Slide layer of the output: shows one slide's text and crossfades between slides.
@MainActor
final class SlideTextLayer {
    let layer = CALayer()

    private var slide: Slide?
    private var scale: CGFloat = 1

    init() {
        layer.contentsGravity = .resize
    }

    /// Shows `slide`, or nothing, crossfading from what was there.
    func show(_ slide: Slide?, duration: TimeInterval) {
        self.slide = slide
        if duration > 0 {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = duration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "slide-fade")
        }
        render()
    }

    /// Resizes the layer and redraws the current slide at the new size, without a transition.
    func setFrame(_ frame: CGRect, scale: CGFloat) {
        self.scale = scale
        layer.frame = frame
        layer.contentsScale = scale
        render()
    }

    private func render() {
        // Disables the implicit animation only; an explicit fade added in show() still runs.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contents = slide.flatMap {
            SlideTextRenderer.image(for: $0, size: layer.bounds.size, scale: scale)
        }
        CATransaction.commit()
    }
}
