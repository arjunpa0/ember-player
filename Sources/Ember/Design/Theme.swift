import SwiftUI

/// The colors of the design, each for light and for dark mode.
extension Color {
    static let paper = Color(0xFAF9F6, dark: 0x1C1B1A)
    static let panel = Color(0xF4F3F0, dark: 0x232221)
    static let ring = Color(0xEFEEEB, dark: 0x2C2B29)
    /// Small signs, buttons and handles that lie on top.
    static let card = Color(0xFFFFFF, dark: 0x31302E)
    static let line = Color(0xDBDAD7, dark: 0x454341)
    static let ink = Color(0x1B1C1A, dark: 0xF1EFEB)
    static let softInk = Color(0x5F5E5E, dark: 0xACA9A5)
    static let brownInk = Color(0x5A4139, dark: 0xD8BCB2)
    static let brownLine = Color(0x8F7067, dark: 0xA08278)
    static let off = Color(0xE3E2DF, dark: 0x3A3937)
    /// The one accent: a speaker that is on, and the main button.
    static let accent = Color(0xD34107, dark: 0xD34107)
    /// The accent on the Boost slider, a little lighter.
    static let boost = Color(0xE8501A, dark: 0xF26B38)
    static let accentEdge = Color(0xAA3000, dark: 0xF0794A)
    static let accentTint = Color(0xFFDBD0, dark: 0x7A3014)
    static let accentTintEdge = Color(0xE3BFB4, dark: 0x8A4A33)
    /// The record is black in any light.
    static let vinyl = Color(0x1B1C1A, dark: 0x0E0E0D)
    static let hub = Color(0xF4F3F0, dark: 0xE4E2DE)

    private init(_ light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
    }
}

extension View {
    /// All text is in the Mac's own font, with its own spacing.
    func signText() -> some View { font(.system(size: 11, weight: .medium)).lineLimit(1) }
    func buttonText() -> some View { font(.system(size: 12, weight: .medium)).lineLimit(1) }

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
                .plate(.card, edge: .ink, radius: 4)
        }
        .buttonStyle(PressableStyle())
    }
}
