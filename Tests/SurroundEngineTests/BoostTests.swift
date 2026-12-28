import SurroundCore
import SurroundEngine
import Testing

/// Loud front speakers, and surrounds 20 dB below them, as in many songs.
private final class QuietSurrounds: SoundSource, @unchecked Sendable {
    let layout = SpeakerLayout.surround51
    let sampleRate = 48_000.0
    var scale: Float
    init(scale: Float = 1) { self.scale = scale }
    func render(_ count: Int, into channels: ChannelBuffers) {
        for (i, channel) in channels.enumerated() {
            for frame in 0..<count { channel[frame] = (i < 4 ? 0.2 : 0.02) * scale * (frame % 2 == 0 ? 1 : -1) }
        }
    }
}

struct BoostTests {
    private let front: Set<Speaker> = [.left, .right, .center, .subwoofer]

    /// The loudest sample on each speaker.
    private func peaks(_ mixer: Mixer, _ count: Int) -> [Float] {
        let buffers = (0..<6).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: count) }
        defer { buffers.forEach { $0.deallocate() } }
        mixer.render(count) { buffers[$0] }
        return buffers.map { b in (0..<count).reduce(0) { max($0, abs(b[$1])) } }
    }

    @Test func `quiet surrounds get the full 20 dB on their own`() {
        let mixer = Mixer(source: QuietSurrounds(), output: .surround51, muted: front, boost: 10)
        _ = peaks(mixer, 48_000)
        let loud = peaks(mixer, 4_800)
        #expect(abs(loud[4] - 0.2) < 0.002 && abs(loud[5] - 0.2) < 0.002 && loud[0] == 0, "\(loud)")
    }

    @Test func `turning the loud speakers back on never blasts`() {
        let mixer = Mixer(source: QuietSurrounds(), output: .surround51, muted: front, boost: 10)
        _ = peaks(mixer, 48_000)
        mixer.mute([])
        let first = peaks(mixer, 4_800), later = peaks(mixer, 48_000)
        #expect(first.max()! < 0.2 * 2.6, "\(first)")
        #expect(later.max()! < 0.2 * 2.05 && mixer.appliedBoost < 2.05, "\(later)")
    }

    @Test func `a loud start after silence is not a blast either`() {
        let source = QuietSurrounds(scale: 0)
        let mixer = Mixer(source: source, output: .surround51, boost: 10)
        _ = peaks(mixer, 96_000)
        source.scale = 1
        #expect(peaks(mixer, 4_800).max()! < 0.2 * 2.05)
    }

    @Test func `turning on only the subwoofer doesn't blast`() {
        let mixer = Mixer(source: QuietSurrounds(), output: .surround51, muted: front, boost: 10)
        _ = peaks(mixer, 48_000)
        mixer.mute(front.subtracting([.subwoofer]))
        _ = peaks(mixer, 4_800)
        // As loud as twice the whole front, now from one speaker.
        #expect(peaks(mixer, 48_000)[3] < 0.2 * 4.1)
    }

    @Test func `no boost leaves the sound exactly as it was`() {
        let mixer = Mixer(source: QuietSurrounds(), output: .surround51)
        _ = peaks(mixer, 4_800)
        #expect(peaks(mixer, 4_800) == [0.2, 0.2, 0.2, 0.2, 0.02, 0.02])
    }

    @Test func `boosted sound never goes over full scale`() {
        let mixer = Mixer(source: QuietSurrounds(scale: 4), output: .surround51, boost: 10)
        #expect(peaks(mixer, 96_000).max()! <= 1)
    }
}
