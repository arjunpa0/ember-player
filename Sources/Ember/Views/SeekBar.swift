import SwiftUI

struct SeekBar: View {
    let position: Double
    /// `nil` when nothing can be sought.
    let duration: Double?
    let seek: (Double) -> Void
    /// Where the listener is dragging to; the song only jumps when they let go.
    @State private var target: Double?
    private static let tickCount = 10
    private static let handle = CGSize(width: 14, height: 22)

    var body: some View {
        let end = duration ?? 0
        let shown = min(target ?? position, end)
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let room = geometry.size.width - Self.handle.width
                let x = end > 0 ? room * shown / end : 0
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.line).frame(height: 2)
                    Rectangle().fill(Color.accent).frame(width: x, height: 2)
                    ticks
                    handle.offset(x: x)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { target = min(max(0, ($0.location.x - Self.handle.width / 2) / room), 1) * end }
                    .onEnded { _ in
                        if let target { seek(target) }
                        target = nil
                    })
            }
            .frame(height: 20)
            // A click in the trackpad at every tick, but only while dragging.
            .sensoryFeedback(.alignment, trigger: passedTicks) { $0 != nil && $1 != nil }
            HStack {
                Text(clock(shown))
                Spacer()
                Text(clock(end))
            }
            .signText().monospacedDigit().foregroundStyle(Color.softInk)
        }
        .padding(.top, 4)
        .opacity(duration == nil ? 0.4 : 1)
        .disabled(duration == nil)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { shown }, set: { seek($0) }), in: 0...max(end, 1)) { Text("Position in the song") }
                .accessibilityValue(clock(shown))
                .disabled(duration == nil)
        }
    }

    /// How many ticks the handle is past while it is dragged. The first counts only once it is left.
    private var passedTicks: Int? {
        guard let target, let duration, duration > 0 else { return nil }
        return target <= 0 ? 0 : 1 + Int(target / duration * Double(Self.tickCount - 1))
    }

    private var ticks: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<Self.tickCount, id: \.self) { i in
                if i > 0 { Spacer(minLength: 0) }
                Rectangle().fill(Color.brownLine.opacity(i % 3 == 0 ? 0.4 : 0.3)).frame(width: 1, height: i % 3 == 0 ? 8 : 6)
            }
        }
        .padding(.horizontal, 2)
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 2).fill(Color.ink)
            .overlay { RoundedRectangle(cornerRadius: 2).inset(by: 1).strokeBorder(Color.card, lineWidth: 2) }
            .frame(width: Self.handle.width, height: Self.handle.height)
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
