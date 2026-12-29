import AppKit

/// The app's logo, and a tag for the kind of sound that is heard. Real surround fills
/// the tag; everything else only has an outline. macOS colors both to suit the menu bar.
enum MenuBarIcon {
    private static let height = 18.0
    private static let font = NSFont.systemFont(ofSize: 9.5, weight: .bold)

    static func image(for kind: Player.SoundKind?) -> NSImage {
        let tag = kind.map { NSAttributedString(string: $0.shortLabel, attributes: [.font: font, .foregroundColor: NSColor.black]) }
        let tagWidth = tag.map { ceil($0.size().width) + 8 } ?? 0
        let width = tag == nil ? height : height + 4 + tagWidth
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            NSColor.black.set()
            drawLogo()
            guard let tag else { return true }
            let frame = NSRect(x: height + 4, y: 2.5, width: tagWidth, height: 13)
            let place = NSPoint(x: frame.minX + 4, y: frame.midY - font.capHeight / 2 + font.descender - 0.5)
            if kind == .realSurround {
                NSBezierPath(roundedRect: frame, xRadius: 3.5, yRadius: 3.5).fill()
                // The words are cut out of the tag.
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                tag.draw(at: place)
                NSGraphicsContext.current?.cgContext.endTransparencyLayer()
            } else {
                NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3).stroke()
                tag.draw(at: place)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = kind.map { "Ember, \($0.label)" } ?? "Ember"
        return image
    }

    /// The logo is a record's grooves as an "e". It has two here instead of three, which would blur at this size.
    private static func drawLogo() {
        let center = NSPoint(x: 9, y: 9)
        for radius in [7.4, 4.3] {
            let groove = NSBezierPath()
            groove.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 315)
            groove.lineWidth = 1.5
            groove.lineCapStyle = .round
            groove.stroke()
        }
        let bar = NSBezierPath()
        bar.move(to: NSPoint(x: 4.9, y: center.y))
        bar.line(to: NSPoint(x: 16.2, y: center.y))
        bar.lineWidth = 1.9
        bar.lineCapStyle = .round
        bar.stroke()
    }
}
