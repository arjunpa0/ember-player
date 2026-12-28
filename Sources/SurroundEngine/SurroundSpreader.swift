import Accelerate
import SurroundCore
import Synchronization

/// Simulated surround: spreads a stereo song over 5.1 speakers.
///
/// Many times a second it compares left and right, note by note. What both share goes to the
/// center, what differs between them (echo, wide sounds) to the surrounds, and part of the deep
/// bass to the subwoofer. Nothing is added: folded back to stereo, it is the original again, only
/// `headroom` quieter.
///
/// A source that has its own surround sound passes through unchanged. Either way the sound comes
/// `delay` frames later, the same for every speaker.
///
/// `@unchecked Sendable`: one audio thread renders and owns the plain state; the rest is atomic.
public final class SurroundSpreader: SoundSource, @unchecked Sendable {
    public let layout = SpeakerLayout.surround51
    public var sampleRate: Double { source.sampleRate }
    public static let delay = size
    /// Spread sound is 2 dB quieter. A loud voice from both sides is too much for the center alone,
    /// and the limiter would keep turning the whole song down and up.
    public static let headroom: Float = 0.794
    private static let subwooferShare: Float = 0.4

    private static let size = 2_048, hop = 512, half = 1_024, log2Size = vDSP_Length(11)
    private static let channels = 6
    /// Above this another channel has sound of its own.
    private static let silence: Float = 1e-5

    private let source: any SoundSource
    private let hasSubwoofer: Bool
    /// The 5.1 channel of each channel of the source.
    private let places: [Int]
    private let fft: FFTSetup
    private let window: Buffer
    private let bassShare: Buffer

    // Owned by the audio thread.
    private let history: Buffer          // channels × size, the newest frames last
    private let pending: Buffer          // channels × size, overlapping results being added up
    private let ready: Buffer            // channels × hop
    private let inputs: ChannelStorage
    private let real: Buffer, imaginary: Buffer      // left and right, then each result: 8 × half
    private let work: Buffer
    private let powers: Buffer           // left, right, shared real, shared imaginary: 4 × half
    /// For each band: energy of the song, of the surrounds, both now and lately, and the gain.
    private let bands: Buffer
    /// The band of each bin, and its position between two band centers.
    private let bandOf: Buffer, bandPosition: Buffer
    private static let bandEdges: [Double] = [150, 500, 2_000, 5_000, 10_000]
    private static let bandCount = 6, referenceBand = 2
    private var fill = 0
    private var amount: Float
    private var quietFrames = 0
    private var quietNeeded: Int

    private let enabled: Atomic<Bool>
    private let clearing = Atomic(false)
    private let ownSurround: Atomic<Bool>
    private let newSong = Atomic(false)

    private final class Buffer {
        let start: UnsafeMutablePointer<Float>
        init(_ count: Int) {
            start = .allocate(capacity: count)
            start.initialize(repeating: 0, count: count)
        }
        deinit { start.deallocate() }
    }

    public init(_ source: any SoundSource, hasSubwoofer: Bool = true, isEnabled: Bool = true) {
        precondition(source.layout.contains(.left) && source.layout.contains(.right), "Spreading needs left and right")
        self.source = source
        self.hasSubwoofer = hasSubwoofer
        places = source.layout.speakers.map { SpeakerLayout.surround51.channel(of: $0) ?? -1 }
        fft = vDSP_create_fftsetup(Self.log2Size, FFTRadix(kFFTRadix2))!
        window = Buffer(Self.size)
        for i in 0..<Self.size { window.start[i] = Float(sin(Double.pi * Double(i) / Double(Self.size))) }
        bassShare = Buffer(Self.half)
        for bin in 0..<Self.half {
            let frequency = Double(bin) * source.sampleRate / Double(Self.size)
            bassShare.start[bin] = hasSubwoofer ? Float(0.5 * min(1, max(0, (140 - frequency) / 60))) : 0
        }
        bands = Buffer(5 * Self.bandCount)
        for band in 0..<Self.bandCount { bands.start[4 * Self.bandCount + band] = 1 }
        bandOf = Buffer(Self.half)
        bandPosition = Buffer(Self.half)
        let centers = [80.0, 270, 1_000, 3_200, 7_100, 13_000].map { log2($0) }
        for bin in 1..<Self.half {
            let frequency = Double(bin) * source.sampleRate / Double(Self.size), octave = log2(frequency)
            bandOf.start[bin] = Float(Self.bandEdges.count { frequency >= $0 })
            let above = centers.firstIndex { octave < $0 } ?? centers.count
            bandPosition.start[bin] = above == 0 ? 0 : above == centers.count ? Float(above - 1)
                : Float(Double(above - 1) + (octave - centers[above - 1]) / (centers[above] - centers[above - 1]))
        }
        history = Buffer(Self.channels * Self.size)
        pending = Buffer(Self.channels * Self.size)
        ready = Buffer(Self.channels * Self.hop)
        real = Buffer(8 * Self.half)
        imaginary = Buffer(8 * Self.half)
        work = Buffer(Self.size)
        powers = Buffer(4 * Self.half)
        inputs = ChannelStorage(channels: source.layout.channelCount, frames: Self.hop)
        let isStereo = source.layout.channelCount == 2
        amount = isStereo && isEnabled ? 1 : 0
        enabled = Atomic(isEnabled)
        ownSurround = Atomic(!isStereo)
        quietNeeded = isStereo ? 0 : Int(source.sampleRate / 2)
    }

    deinit { vDSP_destroy_fftsetup(fft) }

    /// Off, everything passes through unchanged. Switching fades, without a gap.
    public var isEnabled: Bool {
        get { enabled.load(ordering: .relaxed) }
        set { enabled.store(newValue, ordering: .relaxed) }
    }

    /// What is left for the surrounds is often duller than the song. For hearing them alone, this
    /// gives them the song's balance of low and high notes. With the other speakers on it would
    /// add something to the song, so it is off then.
    public var clearsSurrounds: Bool {
        get { clearing.load(ordering: .relaxed) }
        set { clearing.store(newValue, ordering: .relaxed) }
    }

    /// The source plays surround sound of its own, which is never touched.
    public var hasOwnSurround: Bool { ownSurround.load(ordering: .relaxed) }
    public var isSpreading: Bool { isEnabled && !hasOwnSurround }

    /// Another song began, so what the last one had in its surround channels no longer counts.
    public func expectNewSong() { newSong.store(true, ordering: .relaxed) }

    public func render(_ count: Int, into output: ChannelBuffers) {
        var done = 0
        while done < count {
            let frames = min(count - done, Self.hop - fill)
            source.render(frames, into: inputs.channels)
            for (i, place) in places.enumerated() where place >= 0 {
                (history.start + place * Self.size + Self.size - Self.hop + fill).update(from: inputs[i], count: frames)
            }
            for c in 0..<Self.channels { (output[c] + done).update(from: ready.start + c * Self.hop + fill, count: frames) }
            fill += frames
            done += frames
            if fill == Self.hop {
                step()
                fill = 0
            }
        }
    }

    /// One step of `hop` frames. The newest frames decide, the oldest are played, so a song's own
    /// surround sound is noticed before it is heard.
    private func step() {
        let isOwn = findOwnSurround()
        ownSurround.store(isOwn, ordering: .relaxed)
        let goal: Float = isOwn || !isEnabled ? 0 : 1
        let from = amount
        // Three steps down: that is how long the newest frames take to be played.
        amount = goal > amount ? min(goal, amount + 0.25) : max(goal, amount - 0.34)

        // Always analyzed, so that it is ready the moment it is needed.
        analyze()
        for c in 0..<Self.channels {
            let result = ready.start + c * Self.hop
            let original = history.start + c * Self.size, spread = pending.start + c * Self.size
            for i in 0..<Self.hop {
                let share = from + (amount - from) * Float(i) / Float(Self.hop)
                result[i] = original[i] * (1 - share) + spread[i] * share
            }
            memmove(original, original + Self.hop, (Self.size - Self.hop) * 4)
            memmove(spread, spread + Self.hop, (Self.size - Self.hop) * 4)
            vDSP_vclr(spread + Self.size - Self.hop, 1, vDSP_Length(Self.hop))
        }
    }

    private func findOwnSurround() -> Bool {
        guard places.count > 2 else { return false }
        if newSong.exchange(false, ordering: .relaxed) {
            quietFrames = 0
            quietNeeded = Int(sampleRate * 2)
        }
        var peak: Float = 0
        for c in 2..<Self.channels {
            var loudest: Float = 0
            vDSP_maxmgv(history.start + c * Self.size + Self.size - Self.hop, 1, &loudest, vDSP_Length(Self.hop))
            peak = max(peak, loudest)
        }
        if peak > Self.silence {
            quietFrames = 0
            // A quiet passage of a surround song is still a surround song.
            quietNeeded = Int(sampleRate * 10)
        } else {
            quietFrames = min(quietFrames + Self.hop, 1 << 40)
        }
        return quietFrames < quietNeeded
    }

    private func analyze() {
        let half = Self.half
        for c in 0..<2 {
            vDSP_vmul(history.start + c * Self.size, 1, window.start, 1, work.start, 1, vDSP_Length(Self.size))
            var bins = split(c)
            work.start.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                vDSP_ctoz($0, 2, &bins, 1, vDSP_Length(half))
            }
            vDSP_fft_zrip(fft, &bins, 1, Self.log2Size, FFTDirection(FFT_FORWARD))
        }
        let lr = real.start, li = imaginary.start, rr = lr + half, ri = li + half
        let pl = powers.start, pr = pl + half, sr = pr + half, si = sr + half
        // Each result starts at 2 + its channel.
        func out(_ channel: Int) -> (UnsafeMutablePointer<Float>, UnsafeMutablePointer<Float>) {
            (real.start + (2 + channel) * half, imaginary.start + (2 + channel) * half)
        }
        let (outLr, outLi) = out(0), (outRr, outRi) = out(1), (cr, ci) = out(2), (wr, wi) = out(3)
        let (slr, sli) = out(4), (srr, sri) = out(5)
        let plus3dB = Float(2).squareRoot()
        let songNow = bands.start, aroundNow = songNow + Self.bandCount, bandGain = songNow + 4 * Self.bandCount
        vDSP_vclr(songNow, 1, vDSP_Length(2 * Self.bandCount))

        for k in 1..<half {
            let a = lr[k], b = li[k], c = rr[k], d = ri[k]
            pl[k] += (a * a + b * b - pl[k]) * 0.15
            pr[k] += (c * c + d * d - pr[k]) * 0.15
            sr[k] += (a * c + b * d - sr[k]) * 0.15
            si[k] += (b * c - a * d - si[k]) * 0.15

            let both = pl[k] + pr[k] + 1e-12, product = (pl[k] * pr[k]).squareRoot()
            let alike = min(1, (sr[k] * sr[k] + si[k] * si[k]).squareRoot() / (product + 1e-12))
            // 1 when the same in both, 0 when only in one or unrelated.
            let middle = max(0, 2 * sr[k] / both)
            let toCenter = middle * middle
            // Sound in one ear only is a placed instrument, not echo: it stays in front.
            let toSurround = min(0.8, (1 - alike) * 2.5) * min(1, 2 * product / both)

            let mr = (a + c) * 0.5 * toCenter, mi = (b + d) * 0.5 * toCenter
            let restLr = a - mr, restLi = b - mi, restRr = c - mr, restRi = d - mi
            outLr[k] = restLr * (1 - toSurround); outLi[k] = restLi * (1 - toSurround)
            outRr[k] = restRr * (1 - toSurround); outRi[k] = restRi * (1 - toSurround)
            // +3 dB, because folding back takes 3 dB off.
            let back = plus3dB * toSurround
            let band = Int(bandOf.start[k]), lower = min(Int(bandPosition.start[k]), Self.bandCount - 2)
            let clearer = bandGain[lower] + (bandGain[lower + 1] - bandGain[lower]) * (bandPosition.start[k] - Float(lower))
            songNow[band] += a * a + b * b + c * c + d * d
            aroundNow[band] += back * back * (restLr * restLr + restLi * restLi + restRr * restRr + restRi * restRi)
            slr[k] = restLr * back * clearer; sli[k] = restLi * back * clearer
            srr[k] = restRr * back * clearer; sri[k] = restRi * back * clearer
            let bass = bassShare.start[k]
            cr[k] = mr * plus3dB * (1 - bass); ci[k] = mi * plus3dB * (1 - bass)
            // Subwoofer channels are played louder than the others by custom.
            wr[k] = mr * plus3dB * bass * Self.subwooferShare; wi[k] = mi * plus3dB * bass * Self.subwooferShare
        }
        followBands()
        // The first bin holds the two ends of the spectrum, which follow their neighbors.
        func share(_ k: Int) -> Float {
            let middle = max(0, 2 * sr[k] / (pl[k] + pr[k] + 1e-12))
            return middle * middle
        }
        let lowest = (lr[0] + rr[0]) * 0.5 * share(1), highest = (li[0] + ri[0]) * 0.5 * share(half - 1)
        outLr[0] = lr[0] - lowest; outRr[0] = rr[0] - lowest
        outLi[0] = li[0] - highest; outRi[0] = ri[0] - highest
        cr[0] = lowest * plus3dB; ci[0] = highest * plus3dB
        wr[0] = 0; wi[0] = 0; slr[0] = 0; sli[0] = 0; srr[0] = 0; sri[0] = 0

        // Two for the overlapping windows, 2 × size for the transforms.
        var scale = Self.headroom / Float(4 * Self.size)
        for c in 0..<Self.channels {
            var bins = split(2 + c)
            vDSP_fft_zrip(fft, &bins, 1, Self.log2Size, FFTDirection(FFT_INVERSE))
            work.start.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                vDSP_ztoc(&bins, 1, $0, 2, vDSP_Length(half))
            }
            vDSP_vsmul(work.start, 1, &scale, work.start, 1, vDSP_Length(Self.size))
            let sum = pending.start + c * Self.size
            vDSP_vma(work.start, 1, window.start, 1, sum, 1, sum, 1, vDSP_Length(Self.size))
        }
    }

    /// Slowly moves the gain of each band to where the surrounds sound like the whole song.
    private func followBands() {
        let count = Self.bandCount, now = bands.start, lately = now + 2 * count, gain = now + 4 * count
        for i in 0..<2 * count { lately[i] += (now[i] - lately[i]) * 0.02 }
        let song = lately, around = lately + count, reference = Self.referenceBand
        let wanted = isSpreading && clearsSurrounds && around[reference] > 1e-6 && song[reference] > 1e-6
        for band in 0..<count {
            var target: Float = 1
            if wanted, around[band] > 1e-9 {
                target = (song[band] / song[reference] * around[reference] / around[band]).squareRoot()
                // At most 9 dB up, or the noise comes up too. Never more deep bass.
                target = min(band == 0 ? 1 : 2.8, max(0.5, target))
            }
            gain[band] += (target - gain[band]) * 0.04
        }
    }

    private func split(_ index: Int) -> DSPSplitComplex {
        DSPSplitComplex(realp: real.start + index * Self.half, imagp: imaginary.start + index * Self.half)
    }
}
