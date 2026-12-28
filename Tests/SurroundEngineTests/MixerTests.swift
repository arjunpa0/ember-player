import SurroundCore
import SurroundEngine
import Testing

/// Plays the same value on every channel, or a ramp that shows if any frame is lost.
final class Steady: SoundSource, @unchecked Sendable {
    let layout: SpeakerLayout, sampleRate = 48_000.0, value: Float
    private(set) var pulled = 0
    init(_ layout: SpeakerLayout, _ value: Float) { self.layout = layout; self.value = value }
    func render(_ count: Int, into channels: ChannelBuffers) {
        for c in channels { c.update(repeating: value, count: count) }
        pulled += count
    }
}

func play(_ mixer: Mixer, _ count: Int) -> [[Float]] {
    var out = Array(repeating: [Float](repeating: .nan, count: count), count: mixer.output.channelCount)
    let buffers = out.indices.map { _ in UnsafeMutablePointer<Float>.allocate(capacity: count) }
    defer { buffers.forEach { $0.deallocate() } }
    mixer.render(count) { buffers[$0] }
    for c in out.indices { out[c] = Array(UnsafeBufferPointer(start: buffers[c], count: count)) }
    return out
}

struct MixerTests {
    @Test func `stereo on stereo is untouched, even at full level`() {
        let mixer = Mixer(source: Steady(.stereo, 1), output: .stereo)
        let out = play(mixer, 5_000)
        #expect(out.allSatisfy { $0[1_000...].allSatisfy { $0 == 1 } })
    }

    @Test func `a loud 5.1 song folded to stereo never clips`() {
        let mixer = Mixer(source: Steady(.surround51, 1), output: .stereo)
        let out = play(mixer, 48_000)
        #expect(out.allSatisfy { $0.allSatisfy { abs($0) <= 1.00001 } })
        #expect(out[0].last! > 0.99)
    }

    @Test func `starts and stops without a jump, then leaves the source alone`() {
        let source = Steady(.stereo, 0.8), mixer = Mixer(source: source, output: .stereo)
        var heard = play(mixer, 3_000)[0]
        mixer.close()
        heard += play(mixer, 3_000)[0]
        #expect(heard[0] < 0.01 && heard.last == 0)
        #expect(zip(heard, heard.dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
        _ = play(mixer, 1_024)
        #expect(mixer.isSilent)
        let pulled = source.pulled
        #expect(play(mixer, 1_024)[0].allSatisfy { $0 == 0 })
        #expect(source.pulled == pulled)
    }

    @Test func `peaks report each speaker once`() {
        let mixer = Mixer(source: Steady(.stereo, 0.5), output: .surround51)
        _ = play(mixer, 4_000)
        #expect(mixer.takePeaks() == [0.5, 0.5, 0, 0, 0, 0])
        #expect(mixer.takePeaks() == [0, 0, 0, 0, 0, 0])
    }

    @Test func `the speaker test plays one speaker at a time, in order, then ends`() {
        let order: [Speaker] = [.left, .center, .right, .surroundRight, .surroundLeft, .subwoofer]
        let test = SpeakerTest(order + [.rearLeft], layout: .surround51)
        let mixer = Mixer(source: test, output: .surround51)
        for speaker in order {
            #expect(test.current == speaker)
            let out = play(mixer, Int(1.2 * 48_000))
            let loud = out.indices.filter { out[$0].contains { abs($0) > 0.05 } }
            #expect(loud == [SpeakerLayout.surround51.channel(of: speaker)!])
            #expect(out.allSatisfy { $0.allSatisfy { abs($0) < 0.9 } })
        }
        #expect(test.current == nil)
    }
}
