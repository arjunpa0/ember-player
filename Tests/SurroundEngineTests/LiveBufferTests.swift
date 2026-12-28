import Foundation
import SurroundCore
import SurroundEngine
import Testing

/// Plays the part of the two devices: one delivers blocks, the other asks for them, each on its own clock.
struct LiveSimulation {
    let buffer = LiveBuffer(sampleRate: 48_000)
    var sent = 0
    var heard: [Float] = []

    mutating func send(_ count: Int, _ value: (Int) -> Float) {
        let block = (0..<count).map { value(sent + $0) }
        block.withUnsafeBufferPointer { buffer.write($0.baseAddress!, stride: 1, offsets: [0, 0], count: count) }
        sent += count
    }

    mutating func play(_ count: Int) {
        let out = [0, 1].map { _ in UnsafeMutablePointer<Float>.allocate(capacity: count) }
        defer { out.forEach { $0.deallocate() } }
        out.withUnsafeBufferPointer { buffer.render(count, into: $0) }
        heard += UnsafeBufferPointer(start: out[0], count: count)
    }

    /// `drift` is how much faster the sender's clock is, in parts per million.
    mutating func run(seconds: Double, drift: Double, _ value: (Int) -> Float) {
        var nextSend = 0.0, nextPlay = 0.0
        while nextPlay < seconds {
            if nextSend <= nextPlay {
                send(512, value)
                nextSend += 512 / 48_000 / (1 + drift / 1e6)
            } else {
                play(480)
                nextPlay += 480 / 48_000
            }
        }
    }
}

struct LiveBufferTests {
    @Test func `sound passes through unchanged when the clocks agree`() throws {
        var live = LiveSimulation()
        // Every frame has its own value, so any lost, repeated or altered one shows.
        live.run(seconds: 5, drift: 0) { Float($0 % 65_536 + 1) / 131_072 }
        let settled = Array(live.heard[48_000 * 4..<48_000 * 5])
        let first = Int(settled[0] * 131_072) - 1
        #expect(settled.indices.allSatisfy { settled[$0] == Float((first + $0) % 65_536 + 1) / 131_072 })
        #expect(live.buffer.gaps == 0)
    }

    @Test(arguments: [-400.0, -60, 60, 400])
    func `two minutes of clock drift is never heard`(drift: Double) {
        var live = LiveSimulation()
        let step = 2 * Double.pi * 1_000 / 48_000
        live.run(seconds: 120, drift: drift) { Float(0.5 * sin(step * Double($0))) }
        #expect(live.buffer.gaps == 0)
        // A clean sine obeys x[n+1] = 2cos(w)·x[n] − x[n−1]; a click or skip breaks that.
        let k = Float(2 * cos(step))
        let x = live.heard
        var worst: Float = 0
        for n in 10_000..<x.count - 1 { worst = max(worst, abs(x[n + 1] - (k * x[n] - x[n - 1]))) }
        #expect(worst < 0.001, "worst jump \(worst)")
    }

    @Test func `running out fades to silence, and it starts again by itself`() {
        var live = LiveSimulation()
        live.run(seconds: 1, drift: 0) { _ in 0.5 }
        for _ in 0..<20 { live.play(480) }
        #expect(live.buffer.gaps == 1 && live.heard.last == 0)
        live.run(seconds: 1, drift: 0) { _ in 0.5 }
        #expect(live.heard.last == 0.5 && live.buffer.gaps == 1)
        #expect(zip(live.heard, live.heard.dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
    }

    @Test func `after a break it joins the present`() {
        var live = LiveSimulation()
        live.run(seconds: 1, drift: 0) { Float($0) / 1e6 }
        for _ in 0..<90 { live.send(512) { Float($0) / 1e6 } }
        live.play(480); live.play(480)
        let behind = Double(live.sent) - Double(live.heard.last!) * 1e6
        #expect(behind < 0.06 * 48_000)
    }

    @Test func `surround channels stay apart, and stereo isn't mistaken for surround`() {
        let live = LiveBuffer(layout: .surround51, sampleRate: 48_000)
        // A 16-channel device with its speakers in reverse order.
        let offsets = [5, 4, 3, 2, 1, 0]
        func send(_ value: (Int) -> Float) {
            let block = (0..<4_800).flatMap { _ in (0..<16).map(value) }
            live.write(block, stride: 16, offsets: offsets, count: 4_800)
        }
        send { $0 >= 4 ? 0.5 : 0 }
        #expect(live.hasHeardSound && !live.isSurroundHeard)
        send { Float($0 + 1) / 10 }
        #expect(live.isSurroundHeard)
        let out = (0..<6).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: 1_000) }
        defer { out.forEach { $0.deallocate() } }
        out.withUnsafeBufferPointer { live.render(1_000, into: $0) }
        for c in 0..<6 { #expect(abs(out[c][999] - Float(6 - c) / 10) < 1e-6) }
    }

    @Test func `knows silence from sound`() {
        var live = LiveSimulation()
        live.send(512) { _ in 0 }
        #expect(live.buffer.hasReceivedAnything && !live.buffer.hasHeardSound)
        live.send(512) { _ in 0.001 }
        #expect(live.buffer.hasHeardSound)
    }
}
