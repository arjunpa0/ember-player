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
    private func heard(_ decoder: AudioFileDecoder) throws -> [Int?] {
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
        let decoder = try AudioFileDecoder(url)
        #expect(decoder.layout == .surround51 && decoder.info.channels == "5.1" && decoder.info.format == name)
        #expect(decoder.sampleRate == Self.rate && abs(decoder.frameCount - Self.frames) < 3_000)
        #expect(try heard(decoder) == (startsWithCenter ? [1, 2, 0, 5, 3, 4] : [0, 1, 2, 3, 4, 5]))
    }

    @Test func `stereo stays stereo`() throws {
        let url = try write(kAudioFormatFLAC, "flac", channels: 2, layout: nil)
        defer { try? FileManager.default.removeItem(at: url) }
        let decoder = try AudioFileDecoder(url)
        #expect(decoder.layout == .stereo && decoder.info.channels == "Stereo")
        #expect(try heard(decoder) == [0, 1])
    }

    @Test func `DTS is recognised, also inside a WAV file, and never played as noise`() throws {
        let mark: [UInt8] = [0x7F, 0xFE, 0x80, 0x01]
        let frame = mark + Array(repeating: 0x55, count: 1_002)
        let swapped = stride(from: 0, to: frame.count, by: 2).flatMap { [frame[$0 + 1], frame[$0]] }
        for (ending, bytes) in [("dts", frame + frame), ("wav", Array("RIFF....WAVEfmt ".utf8) + swapped + swapped)] {
            let url = FileManager.default.temporaryDirectory.appending(path: "ember-\(UUID()).\(ending)")
            defer { try? FileManager.default.removeItem(at: url) }
            try Data(bytes).write(to: url)
            #expect(throws: AudioFileError.dts(url.lastPathComponent)) { try AudioFileDecoder(url) }
        }
    }

    @Test func `other files are refused in words`() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "ember-\(UUID()).flac")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a song".utf8).write(to: url)
        #expect(throws: AudioFileError.unreadable(url.lastPathComponent)) { try AudioFileDecoder(url) }
    }
}
