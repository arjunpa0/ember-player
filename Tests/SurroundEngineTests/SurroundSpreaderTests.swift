import Foundation
import SurroundCore
import SurroundEngine
import Testing

private final class Generated: SoundSource, @unchecked Sendable {
    let layout: SpeakerLayout
    let sampleRate = 48_000.0
    private let make: (Int, Int) -> Float
    private var position = 0
    init(_ layout: SpeakerLayout, _ make: @escaping (_ channel: Int, _ frame: Int) -> Float) {
        self.layout = layout
        self.make = make
    }
    func render(_ count: Int, into channels: ChannelBuffers) {
        for (c, channel) in channels.enumerated() { for i in 0..<count { channel[i] = make(c, position + i) } }
        position += count
    }
}

/// Repeatable noise, different for each seed.
private func noise(_ seed: Int, _ frame: Int) -> Float {
    var x = UInt64(truncatingIfNeeded: frame &* 6_364_136_223 &+ seed &* 1_442_695_040_888) &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    return Float(Int32(truncatingIfNeeded: x >> 32)) / Float(Int32.max) * 0.3
}

private func tone(_ hertz: Double, _ frame: Int) -> Float { Float(0.3 * sin(2 * .pi * hertz * Double(frame) / 48_000)) }

struct SurroundSpreaderTests {
    private let left = 0, right = 1, center = 2, sub = 3, surroundLeft = 4, surroundRight = 5

    private func play(_ source: SurroundSpreader, _ total: Int, block: Int = 1_000) -> [[Float]] {
        var result = [[Float]](repeating: [], count: 6)
        let buffers = UnsafeMutableBufferPointer<UnsafeMutablePointer<Float>>.allocate(capacity: 6)
        for i in 0..<6 { buffers.initializeElement(at: i, to: .allocate(capacity: block)) }
        defer { buffers.forEach { $0.deallocate() }; buffers.deallocate() }
        while result[0].count < total {
            source.render(block, into: ChannelBuffers(buffers))
            for c in 0..<6 { result[c] += Array(UnsafeBufferPointer(start: buffers[c], count: block)) }
        }
        return result
    }

    private func level(_ samples: [Float], from: Int = 24_000) -> Float {
        let part = samples.dropFirst(from)
        return 10 * log10(part.reduce(0) { $0 + $1 * $1 } / Float(part.count) + 1e-12)
    }

    @Test func `folded back to stereo it is the original song, only later and 2 dB quieter`() {
        let song: (Int, Int) -> Float = { c, i in tone(220, i) + noise(9, i) * 0.5 + noise(c, i) * 0.5 + (c == 0 ? tone(1_000, i) : 0) }
        for block in [1_000, 512, 37] {
            let out = play(SurroundSpreader(Generated(.stereo, song), hasSubwoofer: false), 40_000, block: block)
            var worst: Float = 0
            for i in 8_000..<38_000 {
                let l = out[left][i] + 0.70710678 * (out[center][i] + out[surroundLeft][i])
                let r = out[right][i] + 0.70710678 * (out[center][i] + out[surroundRight][i])
                worst = max(worst, abs(l - SurroundSpreader.headroom * song(0, i - SurroundSpreader.delay)), abs(r - SurroundSpreader.headroom * song(1, i - SurroundSpreader.delay)))
            }
            #expect(worst < 1e-4, "\(block): \(worst)")
        }
    }

    @Test func `what both sides share, such as a voice, comes from the center`() {
        let out = play(SurroundSpreader(Generated(.stereo) { _, i in noise(1, i) }), 96_000)
        #expect(level(out[center]) > level(out[left]) + 25, "\(out.map { level($0) })")
        #expect(level(out[center]) > level(out[surroundLeft]) + 25)
    }

    @Test func `once on, it stays fully on`() {
        let out = play(SurroundSpreader(Generated(.stereo) { _, i in tone(400, i) }), 96_000)
        #expect(out[left][8_000...].allSatisfy { abs($0) < 1e-4 })
    }

    @Test func `echo that differs between the sides goes to the surrounds`() {
        let out = play(SurroundSpreader(Generated(.stereo) { c, i in noise(c, i) }), 96_000)
        #expect(level(out[surroundLeft]) > level(out[center]) + 3)
        #expect(level(out[surroundLeft]) > level(out[left]))
        #expect(abs(level(out[surroundLeft]) - level(out[surroundRight])) < 0.5)
    }

    @Test func `an instrument on one side stays in front on that side`() {
        let out = play(SurroundSpreader(Generated(.stereo) { c, i in c == 0 ? noise(1, i) : 0 }), 96_000)
        for other in [right, center, surroundLeft, surroundRight] { #expect(level(out[left]) > level(out[other]) + 25, "\(other)") }
    }

    @Test func `only deep bass reaches the subwoofer`() {
        let bass = play(SurroundSpreader(Generated(.stereo) { _, i in tone(50, i) }), 96_000)
        let voice = play(SurroundSpreader(Generated(.stereo) { _, i in tone(400, i) }), 96_000)
        #expect(level(bass[sub]) > level(bass[center]) - 10)
        #expect(level(voice[sub]) < level(voice[center]) - 50)
    }

    @Test func `a real surround song passes through untouched`() {
        let song: (Int, Int) -> Float = { c, i in noise(c, i) * (c < 2 ? 1 : 0.1) }
        let source = SurroundSpreader(Generated(.surround51, song))
        let out = play(source, 96_000)
        #expect(!source.isSpreading)
        for c in 0..<6 { for i in stride(from: 4_000, to: 90_000, by: 7) { #expect(out[c][i] == song(c, i - SurroundSpreader.delay)) } }
    }

    @Test func `stereo in a surround stream is spread, and real surround takes over before it is heard`() {
        let starts = 150_000
        let source = SurroundSpreader(Generated(.surround51) { c, i in c < 2 ? noise(c, i) : i >= starts ? noise(c, i) : 0 })
        _ = play(source, 48_000)
        #expect(source.isSpreading)
        let out = play(source, 144_000)
        #expect(!source.isSpreading)
        let first = starts + SurroundSpreader.delay - 48_000
        for i in stride(from: first, to: 140_000, by: 5) { #expect(out[center][i] == noise(2, i + 48_000 - SurroundSpreader.delay)) }
    }

    @Test func `a quiet passage doesn't count as stereo, but a new song may`() {
        let source = SurroundSpreader(Generated(.surround51) { c, i in c < 2 || i < 48_000 ? noise(c, i) : 0 })
        _ = play(source, 48_000 * 6)
        #expect(!source.isSpreading)
        source.expectNewSong()
        _ = play(source, 48_000)
        #expect(!source.isSpreading)
        _ = play(source, 48_000 * 2)
        #expect(source.isSpreading)
    }

    @Test func `surrounds heard alone become as bright as the song`() {
        // Dull echo on the sides, while the treble is mostly shared.
        let song: (Int, Int) -> Float = { c, i in
            let dull = (0..<8).reduce(Float(0)) { $0 + noise(c, i - $1) } / 8
            return dull + (noise(9, i) - noise(9, i - 1)) * 0.4 + (noise(c + 3, i) - noise(c + 3, i - 1)) * 0.1
        }
        func brightness(_ samples: [Float]) -> Float { level(zip(samples, samples.dropFirst()).map { $1 - $0 }) - level(samples) }
        func surrounds(clear: Bool) -> Float {
            let source = SurroundSpreader(Generated(.stereo, song))
            source.clearsSurrounds = clear
            return brightness(Array(play(source, 192_000)[surroundLeft].dropFirst(96_000)))
        }
        let whole = brightness((0..<96_000).map { song(0, $0) }), dull = surrounds(clear: false), clear = surrounds(clear: true)
        #expect(dull < whole - 2 && clear > dull + 2 && clear < whole + 2, "song \(whole), before \(dull), after \(clear)")
    }

    @Test func `switched off it changes nothing, and switching has no click`() {
        let source = SurroundSpreader(Generated(.stereo) { c, i in tone(c == 0 ? 220 : 330, i) }, isEnabled: false)
        let off = play(source, 48_000)
        for i in stride(from: 4_000, to: 47_000, by: 3) { #expect(off[left][i] == tone(220, i - SurroundSpreader.delay)) }
        #expect(off[center].allSatisfy { $0 == 0 })
        source.isEnabled = true
        let on = play(source, 48_000)
        // A 330 Hz tone of this size never moves further than this from one sample to the next.
        for channel in on { for i in 1..<channel.count { #expect(abs(channel[i] - channel[i - 1]) < 0.03) } }
    }

    @Test func `it is far faster than playback`() {
        let source = SurroundSpreader(Generated(.surround51) { _, _ in 0.1 })
        let time = ContinuousClock().measure { _ = play(source, 480_000) }
        #expect(time < .seconds(5))
    }
}
