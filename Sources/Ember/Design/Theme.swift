import SwiftUI

/// The colors of the design. It has one look, so they are the same in light and dark mode.
extension Color {
    static let paper = Color(hex: 0xFAF9F6)
    static let panel = Color(hex: 0xF4F3F0)
    static let ring = Color(hex: 0xEFEEEB)
    static let line = Color(hex: 0xDBDAD7)
    static let ink = Color(hex: 0x1B1C1A)
    static let softInk = Color(hex: 0x5F5E5E)
    static let brownInk = Color(hex: 0x5A4139)
    static let brownLine = Color(hex: 0x8F7067)
    static let off = Color(hex: 0xE3E2DF)
    /// The one accent: a speaker that is on, and the main button.
    static let accent = Color(hex: 0xD34107)
    /// The accent on the Boost slider, a little lighter.
    static let boost = Color(hex: 0xE8501A)
    static let accentEdge = Color(hex: 0xAA3000)
    static let accentTint = Color(hex: 0xFFDBD0)
    static let accentTintEdge = Color(hex: 0xE3BFB4)

    private init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// SF Compact, the design's font for signs and the song. It comes with macOS, but not under a name
    /// that apps can ask for, so it is read from its file. Without the file, the system's font steps in.
    static func compact(_ size: CGFloat, medium: Bool = true) -> Font {
        guard let style = medium ? compactMedium : compactRegular else { return .system(size: size, weight: medium ? .medium : .regular) }
        return Font(CTFontCreateWithFontDescriptor(style, size, nil))
    }

    private static let compactMedium = compactStyle("Medium")
    private static let compactRegular = compactStyle("Regular")

    private static func compactStyle(_ name: String) -> CTFontDescriptor? {
        let file = URL(filePath: "/System/Library/Fonts/SFCompact.ttf")
        let styles = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]
        return styles?.first { (CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String)?.hasSuffix("-" + name) == true }
    }
}

extension View {
    /// Small capitals with wide spacing, as on the front of a machine.
    func signText() -> some View { font(.compact(10)).tracking(1.2).textCase(.uppercase).lineLimit(1) }
    func buttonText() -> some View { font(.system(size: 11, weight: .semibold)).tracking(1.1).lineLimit(1) }

    /// A filled shape with a thin edge, which nearly everything in the design is.
    func plate(_ fill: Color, edge: Color, radius: CGFloat, dash: [CGFloat] = []) -> some View {
        background(fill, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(edge, style: StrokeStyle(lineWidth: 1, dash: dash)) }
    }
}

/// Gives way a little while it is pressed.
struct PressableStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A button with words on it.
struct TextButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).buttonText().foregroundStyle(Color.ink)
                .padding(.horizontal, 13)
                .frame(height: 24)
                .plate(.white, edge: .ink, radius: 4)
        }
        .buttonStyle(PressableStyle())
    }
}
