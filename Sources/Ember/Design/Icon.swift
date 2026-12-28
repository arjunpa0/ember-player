import SwiftUI

/// The icons of the design. They take the color of the text around them.
enum Icon: String, CaseIterable {
    case speaker, volume, surround, subwoofer, muted
    case previous, pause, next
    case headphones

    var image: Image { Image(nsImage: Self.loaded[self] ?? NSImage()) }

    /// Among the resources of the finished app, and next to the program while developing or testing.
    /// (`Bundle.module` would only look in the second place, and crash in a finished app.)
    private static let resources: Bundle? = {
        final class Marker {}
        let folders = [Bundle.main.resourceURL, Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()]
        return folders.lazy.compactMap { $0 }
            .compactMap { Bundle(url: $0.appending(path: "Ember_Ember.bundle")) }.first
    }()

    static let loaded: [Icon: NSImage] = Dictionary(uniqueKeysWithValues: allCases.compactMap { icon in
        guard let file = resources?.url(forResource: icon.rawValue, withExtension: "svg", subdirectory: "Icons"),
              let image = NSImage(contentsOf: file) else { return nil }
        image.isTemplate = true
        return (icon, image)
    })
}
