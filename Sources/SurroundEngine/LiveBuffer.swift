import SurroundCore
import Synchronization

/// Sound arriving live from one device's clock and played on another's.
///
/// It holds a small cushion so late deliveries aren't heard. The two clocks never agree exactly,
/// so the cushion slowly grows or shrinks; it is corrected one frame at a time, stretched over
/// 10 ms. Between corrections the sound passes through unchanged.
///
/// `@unchecked Sendable`: one thread writes and one renders. Each owns its side; they share only
/// the two counters, and samples are published by the release/acquire pair on `written`.
public final class LiveBuffer: SoundSource, @unchecked Sendable {
    public let layout: SpeakerLayout
    public let sampleRate: Double

    private static let capacity = 1 << 17
    private static let mask = capacity - 1
    private static let slideFrames = 480
    private static let fadeFrames = 256

    private let storage: ChannelStorage
    private var stored: ChannelBuffers { storage.channels }
    /// The channels that only surround sound uses.
    private let isSurround: [Bool]
    private let written = Atomic(0)
    private let consumed = Atomic(0)
    private let sound = Atomic(false)
    /// Where surround sound was last heard; negative if never.
    private let lastSurround = Atomic(-1)
    private let gapCount = Atomic(0)

    private let cushion: Int
    private let tolerance: Double
    private let excess: Int

    // Owned by the rendering thread.
    private var isFlowing = false
    private var averageHeld = 0.0
    private var slide = 0
    private var slideProgress = 0
    private var fadeIn = 0
    private var fadingFrom = 0

    public init(layout: SpeakerLayout = .stereo, sampleRate: Double, cushion seconds: Double = 0.04) {
        self.layout = layout
        isSurround = layout.speakers.map { layout.channelCount > 2 && $0 != .left && $0 != .right }
        self.sampleRate = sampleRate
        cushion = Int(seconds * sampleRate)
        tolerance = 0.002 * sampleRate
        excess = Int(0.1 * sampleRate)
        storage = ChannelStorage(channels: layout.channelCount, frames: Self.capacity)
    }

    /// Anything but digital silence has arrived.
    public var hasHeardSound: Bool { sound.load(ordering: .relaxed) }
    /// Speakers other than left and right had sound in the last ten seconds.
    public var isSurroundHeard: Bool {
        let last = lastSurround.load(ordering: .relaxed)
        return last >= 0 && Double(written.load(ordering: .relaxed) - last) < 10 * sampleRate
    }
    /// How often the sound ran out while playing.
    public var gaps: Int { gapCount.load(ordering: .relaxed) }
    public var hasReceivedAnything: Bool { written.load(ordering: .relaxed) > 0 }

    /// Called on the capturing thread. `offsets` says where in a frame of `stride` samples each
    /// channel of the layout is.
    public func write(_ samples: UnsafePointer<Float>, stride: Int, offsets: [Int], count: Int) {
        let start = written.load(ordering: .relaxed)
        // Leave room for the few frames before the reading point that `slide` looks at.
        let room = Self.capacity - 1_024 - (start - consumed.load(ordering: .acquiring))
        let frames = min(count, max(0, room))
        for (c, channel) in stored.enumerated() {
            let from = samples + offsets[c]
            var peak: Float = 0
            for i in 0..<frames {
                let sample = from[i * stride]
                channel[(start + i) & Self.mask] = sample
                peak = max(peak, abs(sample))
            }
            if peak > 0 { sound.store(true, ordering: .relaxed) }
            if peak > 1e-5, isSurround[c] { lastSurround.store(start + frames, ordering: .relaxed) }
        }
        written.store(start + frames, ordering: .releasing)
    }

    public func render(_ count: Int, into output: ChannelBuffers) {
        let end = written.load(ordering: .acquiring)
        var position = consumed.load(ordering: .relaxed)
        let newest = end - cushion - count

        if !isFlowing {
            guard newest >= position else { return silence(output, from: 0, count) }
            isFlowing = true
            position = newest
            fadingFrom = -1
            restart()
        } else if newest - position > excess {
            // Nobody was listening for a while: join the present.
            fadingFrom = position
            position = newest
            restart()
        }

        let frames = min(count, end - position)
        for i in 0..<frames {
            if slide != 0 {
                let part = Float(slideProgress) / Float(Self.slideFrames) * Float(slide)
                for c in 0..<stored.count { output[c][i] = between(stored[c], position, part, end) }
                slideProgress += 1
                if slideProgress == Self.slideFrames {
                    position += slide
                    slide = 0
                }
            } else {
                for c in 0..<stored.count { output[c][i] = stored[c][position & Self.mask] }
            }
            if fadeIn > 0 {
                let old = Float(fadeIn) / Float(Self.fadeFrames)
                for c in 0..<stored.count {
                    let from = fadingFrom < 0 ? 0 : stored[c][fadingFrom & Self.mask]
                    output[c][i] += (from - output[c][i]) * old
                }
                if fadingFrom >= 0 { fadingFrom += 1 }
                fadeIn -= 1
            }
            position += 1
        }
        position = min(position, end)

        if frames < count {
            let tail = min(frames, 64)
            for i in 0..<tail {
                let gain = Float(tail - 1 - i) / Float(tail)
                for c in 0..<stored.count { output[c][frames - tail + i] *= gain }
            }
            silence(output, from: frames, count)
            isFlowing = false
            gapCount.add(1, ordering: .relaxed)
        }
        consumed.store(position, ordering: .releasing)
        correctDrift(held: end - position, count)
    }

    private func restart() {
        averageHeld = Double(cushion)
        slide = 0
        fadeIn = Self.fadeFrames
    }

    private func correctDrift(held: Int, _ count: Int) {
        averageHeld += (Double(held) - averageHeld) * min(1, Double(count) / sampleRate)
        guard slide == 0 else { return }
        let error = averageHeld - Double(cushion)
        guard abs(error) > tolerance else { return }
        slide = error > 0 ? 1 : -1
        slideProgress = 0
        averageHeld -= Double(slide)
    }

    /// The value `part` of a frame (−1…1) away from `position`, on a smooth curve (Catmull–Rom).
    private func between(_ samples: UnsafeMutablePointer<Float>, _ position: Int, _ part: Float, _ end: Int) -> Float {
        let base = part < 0 ? position - 1 : position
        let t = part < 0 ? part + 1 : part
        func at(_ index: Int) -> Float { samples[min(max(index, 0), end - 1) & Self.mask] }
        let a = at(base - 1), b = at(base), c = at(base + 1), d = at(base + 2)
        return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
    }

    private func silence(_ output: ChannelBuffers, from start: Int, _ count: Int) {
        for channel in output { (channel + start).update(repeating: 0, count: count - start) }
    }
}
