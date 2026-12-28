import AppKit

/// The record of the app's icon, and a tag for the kind of sound that is heard. Real surround fills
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
            record.fill()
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

    private static let record: NSBezierPath = {
        let shape = NSBezierPath()
        shape.windingRule = .evenOdd
        for (radius, y) in [(8.0, 9.0), (2.3, 9.0), (1.2, 14.4)] {
            shape.appendOval(in: NSRect(x: 9 - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }
        return shape
    }()
}
