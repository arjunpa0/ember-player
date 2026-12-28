import Foundation
import SurroundCore
import Synchronization

/// Plays a short sound from one speaker after another.
public final class SpeakerTest: SoundSource {
    public let layout: SpeakerLayout
    public let sampleRate: Double
    public let speakers: [Speaker]
    private let channels: [Int]
    private let stepFrames: Int
    private let noise: [Float]
    private let rumble: [Float]
    private let position = Atomic(0)

    /// Speakers that `layout` doesn't have are skipped.
    public init(_ speakers: [Speaker], layout: SpeakerLayout, sampleRate: Double = 48_000) {
        self.layout = layout
        self.sampleRate = sampleRate
        self.speakers = speakers.filter(layout.contains)
        channels = self.speakers.compactMap(layout.channel)
        let soundFrames = Int(0.9 * sampleRate)
        stepFrames = Int(1.2 * sampleRate)

        func shape(_ i: Int) -> Float {
            let t = Double(i) / sampleRate, left = 0.9 - t
            return Float(min(1, t / 0.02, max(0, left / 0.05)))
        }
        // Soft pink-ish noise: easy to locate, unlike a pure tone. A subwoofer gets a low tone.
        var state: UInt32 = 0x2545_F491, slow: Float = 0, mid: Float = 0
        noise = (0..<soundFrames).map { i in
            state ^= state << 13; state ^= state >> 17; state ^= state << 5
            let white = Float(state) / Float(UInt32.max) * 2 - 1
            slow += (white - slow) * 0.02
            mid += (white - mid) * 0.2
            return (slow * 1.2 + mid * 0.5 + white * 0.08) * 0.35 * shape(i)
        }
        rumble = (0..<soundFrames).map { Float(sin(2 * .pi * 55 * Double($0) / sampleRate)) * 0.4 * shape($0) }
    }

    /// The speaker sounding now; `nil` when the test is over.
    public var current: Speaker? {
        let step = position.load(ordering: .relaxed) / stepFrames
        return speakers.indices.contains(step) ? speakers[step] : nil
    }

    public func render(_ count: Int, into output: ChannelBuffers) {
        for channel in output { channel.update(repeating: 0, count: count) }
        let start = position.load(ordering: .relaxed)
        for i in 0..<count {
            let (step, frame) = (start + i).quotientAndRemainder(dividingBy: stepFrames)
            guard step < speakers.count else { break }
            guard frame < noise.count else { continue }
            output[channels[step]][i] = speakers[step] == .subwoofer ? rumble[frame] : noise[frame]
        }
        position.store(min(start + count, stepFrames * speakers.count), ordering: .relaxed)
    }
}
