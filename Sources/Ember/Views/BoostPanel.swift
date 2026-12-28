import SwiftUI

/// Makes quiet speakers louder.
struct BoostPanel: View {
    @Bindable var player: Player

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Boost").foregroundStyle(Color.ink)
                Spacer()
                Text(value).foregroundStyle(player.boost > 0 ? Color.boost : .softInk).monospacedDigit()
            }
            .buttonText()
            .contentShape(.rect)
            // Here and not on the whole panel, where it would cover the slider.
            .help(isHeld ? "Held back, because more would be much louder than the song. Turn off the loud speakers to boost the quiet ones further."
                  : "Makes the speakers that are on louder. Turning on more speakers lowers it by itself.")
            Fader(value: $player.boost, range: Player.boostRange, name: "Boost", spokenValue: value)
        }
        .padding(.horizontal, 17).padding(.vertical, 9)
        .plate(.panel, edge: .line, radius: 4)
    }

    private var isHeld: Bool { player.activity == .playing && player.appliedBoost < player.boost.rounded() - 1 }

    private var value: String {
        let wanted = Int(player.boost.rounded())
        if wanted == 0 { return "Off" }
        return isHeld ? "+\(Int(player.appliedBoost)) of \(wanted) dB" : "+\(wanted) dB"
    }
}

/// A slider with a scale, as on a mixing desk: press anywhere on it, and drag. The up and down arrow
/// keys work too.
private struct Fader: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let name: String
    let spokenValue: String
    @FocusState private var isFocused: Bool
    private static let handle = CGSize(width: 14, height: 20)
    private static let tickCount = 13
    /// One tick of the scale.
    private var step: Double { length / Double(Self.tickCount - 1) }
    private var length: Double { range.upperBound - range.lowerBound }

    var body: some View {
        GeometryReader { geometry in
            let room = geometry.size.width - Self.handle.width
            let x = room * (value - range.lowerBound) / length
            ZStack(alignment: .leading) {
                ticks
                Capsule().fill(Color.line)
                    .overlay(alignment: .leading) { Rectangle().fill(Color.boost).frame(width: x + Self.handle.width / 2) }
                    .clipShape(.capsule)
                    .frame(height: 3)
                handle.offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged {
                set((range.lowerBound + ($0.location.x - Self.handle.width / 2) / room * length).rounded())
            })
        }
        .frame(height: 24)
        // A click in the trackpad for every decibel.
        .sensoryFeedback(.levelChange, trigger: value)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { set(value + step); return .handled }
        .onKeyPress(.downArrow) { set(value - step); return .handled }
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: step) { Text(name) }.accessibilityValue(spokenValue)
        }
    }

    private var ticks: some View {
        HStack(spacing: 0) {
            ForEach(0..<Self.tickCount, id: \.self) { i in
                if i > 0 { Spacer(minLength: 0) }
                let (height, opacity) = i % 6 == 0 ? (10.0, 0.5) : i % 3 == 0 ? (8, 0.4) : (6, 0.3)
                Rectangle().fill(Color.brownLine.opacity(opacity)).frame(width: 1, height: height)
            }
        }
        .padding(.horizontal, 2)
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 2).fill(Color.card).strokeBorder(isFocused ? Color.accentEdge : .ink)
            .overlay { Rectangle().fill(Color.ink).frame(width: 1, height: 12) }
            .frame(width: Self.handle.width, height: Self.handle.height)
            .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
    }

    private func set(_ new: Double) { value = min(max(range.lowerBound, new), range.upperBound) }
}
