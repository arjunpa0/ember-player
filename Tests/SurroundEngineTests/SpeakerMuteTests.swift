import SurroundCore
import SurroundEngine
import Testing

private final class SteadySurround: SoundSource {
    let layout = SpeakerLayout.surround51
    let sampleRate = 48_000.0
    private let empty: Int?
    init(leavingOut speaker: Speaker? = nil) { empty = speaker.flatMap(SpeakerLayout.surround51.channel(of:)) }
    func render(_ count: Int, into channels: ChannelBuffers) {
        // As faint as what Music sends in a channel that a song doesn't use.
        for (i, channel) in channels.enumerated() { channel.update(repeating: i == empty ? 3e-7 : 0.5, count: count) }
    }
}

struct SpeakerMuteTests {
    private func play(_ mixer: Mixer, _ count: Int) -> [[Float]] {
        let buffers = (0..<mixer.output.channelCount).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: count) }
        defer { buffers.forEach { $0.deallocate() } }
        mixer.render(count) { buffers[$0] }
        return buffers.map { Array(UnsafeBufferPointer(start: $0, count: count)) }
    }

    @Test func `turning a speaker off and on affects only that one, without clicks`() {
        let mixer = Mixer(source: SteadySurround(), output: .surround51)
        var out = play(mixer, 2_000)
        mixer.mute([.center])
        let off = play(mixer, 2_000)
        mixer.mute([])
        let on = play(mixer, 2_000)
        for c in 0..<6 { out[c] += off[c] + on[c] }
        for c in 0..<6 {
            #expect(off[c].last == (c == 2 ? 0 : 0.5) && on[c].last == 0.5)
            #expect(zip(out[c], out[c].dropFirst()).allSatisfy { abs($0 - $1) < 0.01 })
        }
    }

    @Test func `a speaker counts as sent sound even while it is off, but not when the music leaves it empty`() {
        let all = Mixer(source: SteadySurround(), output: .surround51, muted: [.center])
        _ = play(all, 2_000)
        #expect(all.takeSounding() == Set(SpeakerLayout.surround51.speakers))
        #expect(all.takeSounding().isEmpty)
        let noCenter = Mixer(source: SteadySurround(leavingOut: .center), output: .surround51)
        _ = play(noCenter, 2_000)
        #expect(noCenter.takeSounding() == Set(SpeakerLayout.surround51.speakers).subtracting([.center]))
    }

    @Test func `a speaker that starts off is never heard`() {
        let out = play(Mixer(source: SteadySurround(), output: .surround51, muted: [.left, .rearLeft]), 2_000)
        #expect(out[0].allSatisfy { $0 == 0 } && out[1].last == 0.5)
    }
}
