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

/// A slide's text drawn ahead of time, with where it goes on the canvas.
public struct RenderedSlide: @unchecked Sendable {
    public let image: CGImage
    /// Position inside the canvas, in pixels with a bottom-left origin.
    public let frame: CGRect

    var byteCount: Int { image.bytesPerRow * image.height }
}

/// Draws a slide's text with Core Text. Pure drawing code with no layer or
/// window involved, so it can run off the main thread and later feed thumbnails.
public enum SlideTextRenderer {
    /// Empty band on each side of the text, as a fraction of the width.
    public static let horizontalMargin: CGFloat = 0.05

    /// Renders `slide` for a canvas of `size` points at `scale`. The bitmap
    /// covers only the area the text, outline and shadow can touch.
    public static func render(_ slide: Slide, size: CGSize, scale: CGFloat) -> RenderedSlide? {
        let canvas = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard canvas.width > 0, canvas.height > 0, !slide.text.isEmpty,
            let layout = Layout(slide: slide, canvas: canvas)
        else { return nil }

        let crop = layout.inkBounds
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard
            let context = CGContext(
                data: nil,
                width: Int(crop.width),
                height: Int(crop.height),
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        else { return nil }

        context.translateBy(x: -crop.minX, y: -crop.minY)
        draw(layout, in: context)
        guard let image = context.makeImage() else { return nil }
        return RenderedSlide(image: image, frame: crop)
    }

    /// Where the text goes on a canvas measured in pixels with a bottom-left origin.
    private struct Layout {
        let style: TextStyle
        let text: String
        let fontSize: CGFloat
        let attributes: [NSAttributedString.Key: Any]
        let fillSetter: CTFramesetter
        /// Text box: full usable width, fitted height, centered vertically.
        let box: CGRect
        /// Whole-pixel area that text, outline and shadow can touch.
        let inkBounds: CGRect

        init?(slide: Slide, canvas: CGSize) {
            let style = slide.style ?? .default
            let fontSize = CGFloat(style.relativeSize) * canvas.height
            guard fontSize > 0 else { return nil }

            let attributes: [NSAttributedString.Key: Any] = [
                key(kCTFontAttributeName): CTFontCreateWithName(style.fontName as CFString, fontSize, nil),
                key(kCTParagraphStyleAttributeName): paragraphStyle(for: style.alignment),
            ]
            var fillAttributes = attributes
            fillAttributes[key(kCTForegroundColorAttributeName)] = style.color.cgColor
            let fillSetter = CTFramesetterCreateWithAttributedString(
                NSAttributedString(string: slide.text, attributes: fillAttributes)
            )

            let boxWidth = canvas.width * (1 - 2 * horizontalMargin)
            let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
                fillSetter,
                CFRange(location: 0, length: 0),
                nil,
                CGSize(width: boxWidth, height: .greatestFiniteMagnitude),
                nil
            )
            let boxHeight = min(fitted.height.rounded(.up) + 2, canvas.height)
            let box = CGRect(
                x: (canvas.width - boxWidth) / 2,
                y: (canvas.height - boxHeight) / 2,
                width: boxWidth,
                height: boxHeight
            )

            // Room around the glyphs for the outline, the shadow and glyph overhang.
            var padding = fontSize * 0.25
            if let outline = style.outline {
                padding += CGFloat(outline.relativeWidth) * fontSize
            }
            if let shadow = style.shadow {
                let offset = max(abs(shadow.relativeOffsetX), abs(shadow.relativeOffsetY))
                padding += CGFloat(offset + shadow.relativeBlur) * fontSize
            }
            let inkWidth = min(fitted.width.rounded(.up), boxWidth)
            let inkMinX: CGFloat =
                switch style.alignment {
                case .leading: box.minX
                case .center: box.midX - inkWidth / 2
                case .trailing: box.maxX - inkWidth
                }
            let inkBounds = CGRect(x: inkMinX, y: box.minY, width: inkWidth, height: box.height)
                .insetBy(dx: -padding, dy: -padding)
                .integral
                .intersection(CGRect(origin: .zero, size: canvas))
            guard !inkBounds.isEmpty else { return nil }

            self.style = style
            self.text = slide.text
            self.fontSize = fontSize
            self.attributes = attributes
            self.fillSetter = fillSetter
            self.box = box
            self.inkBounds = inkBounds
        }
    }

    private static func draw(_ layout: Layout, in context: CGContext) {
        let style = layout.style
        let fontSize = layout.fontSize
        let path = CGPath(rect: layout.box, transform: nil)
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
            var strokeAttributes = layout.attributes
            strokeAttributes[key(kCTForegroundColorAttributeName)] = outline.color.cgColor
            strokeAttributes[key(kCTStrokeColorAttributeName)] = outline.color.cgColor
            strokeAttributes[key(kCTStrokeWidthAttributeName)] = outline.relativeWidth * 2 * 100
            let strokeSetter = CTFramesetterCreateWithAttributedString(
                NSAttributedString(string: layout.text, attributes: strokeAttributes)
            )
            CTFrameDraw(CTFramesetterCreateFrame(strokeSetter, wholeText, path, nil), context)
        }

        CTFrameDraw(CTFramesetterCreateFrame(layout.fillSetter, wholeText, path, nil), context)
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
///
/// Slides announced with `prepare(_:)` are drawn in the background and kept, so
/// showing one only swaps an image. A slide that is not ready is drawn on the spot.
@MainActor
final class SlideTextLayer {
    let layer = CALayer()

    /// Most memory the kept bitmaps may use. Slides past it are drawn when shown.
    static let cacheLimit = 96 * 1024 * 1024

    private struct Entry {
        let slide: Slide
        let rendered: RenderedSlide?
    }

    private let imageLayer = CALayer()
    private var slide: Slide?
    private var scale: CGFloat = 1
    private var prepared: [Slide] = []
    private var cache: [UUID: Entry] = [:]
    private var cachedBytes = 0
    private var prerenderTask: Task<Void, Never>?

    init() {
        imageLayer.contentsGravity = .resize
        layer.addSublayer(imageLayer)
    }

    /// Announces the slides likely to be shown, so they are drawn ahead of time.
    func prepare(_ slides: [Slide]) {
        prepared = slides
        cache = cache.filter { slides.contains($0.value.slide) }
        cachedBytes = cache.values.reduce(0) { $0 + ($1.rendered?.byteCount ?? 0) }
        prerender()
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
        if frame.size != layer.bounds.size || scale != self.scale {
            // Kept bitmaps are for the old size.
            prerenderTask?.cancel()
            cache.removeAll()
            cachedBytes = 0
        }
        self.scale = scale
        layer.frame = frame
        render()
        prerender()
    }

    private func render() {
        var current: RenderedSlide?
        if let slide {
            current = rendered(for: slide)
        }
        // Disables the implicit animation only; an explicit fade added in show() still runs.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = current?.image
        if let current {
            imageLayer.frame = CGRect(
                x: current.frame.minX / scale,
                y: current.frame.minY / scale,
                width: current.frame.width / scale,
                height: current.frame.height / scale
            )
        }
        CATransaction.commit()
    }

    private func rendered(for slide: Slide) -> RenderedSlide? {
        if let entry = cache[slide.id], entry.slide == slide {
            return entry.rendered
        }
        let size = layer.bounds.size
        guard size.width > 0, size.height > 0 else { return nil }
        let fresh = SlideTextRenderer.render(slide, size: size, scale: scale)
        store(fresh, for: slide)
        return fresh
    }

    /// Keeps a bitmap unless it would pass the memory limit. Returns whether it was kept.
    @discardableResult
    private func store(_ rendered: RenderedSlide?, for slide: Slide) -> Bool {
        if let old = cache.removeValue(forKey: slide.id) {
            cachedBytes -= old.rendered?.byteCount ?? 0
        }
        let bytes = rendered?.byteCount ?? 0
        guard cachedBytes + bytes <= Self.cacheLimit else { return false }
        cache[slide.id] = Entry(slide: slide, rendered: rendered)
        cachedBytes += bytes
        return true
    }

    /// Draws the announced slides that are not kept yet, off the main thread.
    private func prerender() {
        prerenderTask?.cancel()
        let size = layer.bounds.size
        let scale = self.scale
        let pending = prepared.filter { cache[$0.id]?.slide != $0 }
        guard size.width > 0, size.height > 0, !pending.isEmpty else { return }

        prerenderTask = Task { [weak self] in
            for slide in pending {
                let drawn = await Task.detached(priority: .userInitiated) {
                    SlideTextRenderer.render(slide, size: size, scale: scale)
                }.value
                // Cancelled means the size or the slide list changed meanwhile.
                guard !Task.isCancelled, let self else { return }
                if self.cache[slide.id]?.slide == slide { continue }
                guard self.store(drawn, for: slide) else { return }
            }
        }
    }
}
