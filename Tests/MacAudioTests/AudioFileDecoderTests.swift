import AVFAudio
import SurroundCore
import SurroundEngine
import Testing
@testable import MacAudio

/// Writes real files with a different tone on every speaker, and listens to what comes back. The tones
/// are deep, because AAC keeps only those for the subwoofer.
@Suite struct AudioFileDecoderTests {
    private static let rate = 48_000.0, frames = 48_000

    private static func tone(_ channel: Int) -> Double { 30 + 15 * Double(channel) }

    private func write(_ format: AudioFormatID, _ ending: String, channels: Int, layout tag: AudioChannelLayoutTag?) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ember-\(UUID()).\(ending)")
        var settings: [String: Any] = [AVFormatIDKey: format, AVSampleRateKey: Self.rate, AVNumberOfChannelsKey: channels]
        if [kAudioFormatLinearPCM, kAudioFormatFLAC, kAudioFormatAppleLossless].contains(format) { settings[AVLinearPCMBitDepthKey] = 24 }
        var layout: AVAudioChannelLayout?
        if let tag {
            layout = AVAudioChannelLayout(layoutTag: tag)
            settings[AVChannelLayoutKey] = Data(bytes: layout!.layout, count: MemoryLayout<AudioChannelLayout>.size)
        }
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(Self.frames)))
        buffer.frameLength = AVAudioFrameCount(Self.frames)
        for c in 0..<channels {
            for i in 0..<Self.frames { buffer.floatChannelData![c][i] = Float(0.2 * sin(2 * .pi * Self.tone(c) * Double(i) / Self.rate)) }
        }
        try file.write(from: buffer)
        file.close()
        return url
    }

    /// Which tone each speaker plays.
    private func heard(_ decoder: any FileDecoder) throws -> [Int?] {
        let piece = ChannelStorage(channels: decoder.layout.channelCount, frames: 9_600)
        try decoder.seek(to: 9_600)
        var got = 0
        while got < 9_600 {
            let rest = piece.channels.map { $0 + got }
            let count = try rest.withUnsafeBufferPointer { try decoder.read(9_600 - got, into: $0) }
            try #require(count > 0)
            got += count
        }
        return piece.channels.map { channel in
            (0..<8).first { tone in
                var real = 0.0, imaginary = 0.0
                for i in 0..<9_600 {
                    let angle = 2 * .pi * Self.tone(tone) * Double(i) / Self.rate
                    real += Double(channel[i]) * cos(angle)
                    imaginary += Double(channel[i]) * sin(angle)
                }
                return (real * real + imaginary * imaginary).squareRoot() / 4_800 > 0.12
            }
        }
    }

    @Test(arguments: [
        (kAudioFormatLinearPCM, "wav", "Uncompressed"), (kAudioFormatFLAC, "flac", "FLAC"), (kAudioFormatAppleLossless, "m4a", "Apple Lossless"),
        (kAudioFormatMPEG4AAC, "m4a", "AAC"), (kAudioFormatLinearPCM, "caf", "Uncompressed"),
    ])
    func `5.1 files play every channel on its own speaker`(_ format: AudioFormatID, _ ending: String, _ name: String) throws {
        // AAC and Apple Lossless files begin with the center.
        let startsWithCenter = ending == "m4a"
        let url = try write(format, ending, channels: 6, layout: startsWithCenter ? kAudioChannelLayoutTag_MPEG_5_1_D : kAudioChannelLayoutTag_MPEG_5_1_A)
        defer { try? FileManager.default.removeItem(at: url) }
        let decoder = try SoundFileReader.open(url)
        #expect(decoder.layout == .surround51 && decoder.info.channels == "5.1" && decoder.info.format == name)
        #expect(decoder.sampleRate == Self.rate && abs(decoder.frameCount - Self.frames) < 3_000)
        #expect(try heard(decoder) == (startsWithCenter ? [1, 2, 0, 5, 3, 4] : [0, 1, 2, 3, 4, 5]))
    }

    @Test func `stereo stays stereo`() throws {
        let url = try write(kAudioFormatFLAC, "flac", channels: 2, layout: nil)
        defer { try? FileManager.default.removeItem(at: url) }
        let decoder = try SoundFileReader.open(url)
        #expect(decoder.layout == .stereo && decoder.info.channels == "Stereo")
        #expect(try heard(decoder) == [0, 1])
    }

    /// The same tones in DTS, as FFmpeg's encoder wrote them.
    private static func dts() throws -> [UInt8] {
        try Array(Data(contentsOf: #require(Bundle.module.url(forResource: "Sounds/tones", withExtension: "dts"))))
    }

    private static func swapped(_ bytes: [UInt8]) -> [UInt8] {
        stride(from: 0, to: bytes.count - 1, by: 2).flatMap { [bytes[$0 + 1], bytes[$0]] }
    }

    /// 14 bits in every two bytes, as on DTS CDs.
    private static func packed14(_ bytes: [UInt8]) -> [UInt8] {
        let size = 1 + Int(bytes[5] & 3) << 12 + Int(bytes[6]) << 4 + Int(bytes[7]) >> 4
        return stride(from: 0, to: bytes.count, by: size).flatMap { start in
            var bits = bytes[start..<min(start + size, bytes.count)].flatMap { byte in (0..<8).map { Int(byte >> (7 - $0) & 1) } }
            while bits.count % 14 != 0 { bits.append(0) }
            return stride(from: 0, to: bits.count, by: 14).flatMap { place in
                let value = bits[place..<place + 14].reduce(0) { $0 << 1 | $1 }, signed = value >= 1 << 13 ? value | 0xC000 : value
                return [UInt8(signed >> 8), UInt8(signed & 255)]
            }
        }
    }

    private func open(_ bytes: [UInt8], _ ending: String) throws -> any FileDecoder {
        let url = FileManager.default.temporaryDirectory.appending(path: "ember-\(UUID()).\(ending)")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(bytes).write(to: url)
        return try SoundFileReader.open(url)
    }

    @Test(arguments: ["big", "little", "big14", "little14", "wav"])
    func `DTS plays every channel on its own speaker, however it is written`(_ kind: String) throws {
        var bytes = try Self.dts()
        if kind.hasSuffix("14") { bytes = Self.packed14(bytes) }
        if kind != "big", kind != "big14" { bytes = Self.swapped(bytes) }
        if kind == "wav" { bytes = Array("RIFF....WAVEfmt ".utf8) + Array(repeating: 0, count: 4_000) + bytes }
        let decoder = try open(bytes, kind == "wav" ? "wav" : "dts")
        #expect(decoder.layout == .surround51 && decoder.info.channels == "5.1" && decoder.info.format == "DTS")
        #expect(decoder.sampleRate == Self.rate && abs(decoder.frameCount - 24_064) < 1_100)
        #expect(try heard(decoder) == [0, 1, 2, 3, 4, 5])
    }

    @Test func `after a jump, DTS goes on exactly as if it had played until there`() throws {
        let whole = try open(Self.dts(), "dts"), jumped = try open(Self.dts(), "dts")
        let start = 10_007, count = 4_000
        let expected = ChannelStorage(channels: 6, frames: start + count), piece = ChannelStorage(channels: 6, frames: count)
        #expect(try whole.read(start + count, into: expected.channels) == start + count)
        try jumped.seek(to: start)
        #expect(try jumped.read(count, into: piece.channels) == count)
        for c in 0..<6 {
            #expect((0..<count).allSatisfy { abs(piece.channels[c][$0] - expected.channels[c][start + $0]) < 0.001 })
        }
    }

    @Test func `damaged DTS stays in time, and ends`() throws {
        var bytes = try Self.dts()
        for i in 12_000..<14_000 { bytes[i] = UInt8(truncatingIfNeeded: i &* 37) }
        let decoder = try open(bytes + [1, 2, 3], "dts")
        let piece = ChannelStorage(channels: 6, frames: 50_000)
        #expect(try decoder.read(50_000, into: piece.channels) == decoder.frameCount)
        #expect(piece.channels.allSatisfy { channel in (0..<50_000).allSatisfy { channel[$0].isFinite } })
    }

    @Test func `nonsense that looks like DTS is refused`() throws {
        let frame: [UInt8] = [0x7F, 0xFE, 0x80, 0x01] + Array(repeating: 0x55, count: 1_002)
        #expect(throws: AudioFileError.self) { try open(frame + frame, "dts") }
    }

    @Test func `other files are refused in words`() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "ember-\(UUID()).flac")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a song".utf8).write(to: url)
        #expect(throws: AudioFileError.unreadable(url.lastPathComponent)) { try SoundFileReader.open(url) }
    }
}
