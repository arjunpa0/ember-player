import AudioToolbox
import SurroundCore
import Testing
@testable import MacAudio

@Suite struct ChannelMapTests {
    private let left = kAudioChannelLabel_Left, right = kAudioChannelLabel_Right, center = kAudioChannelLabel_Center
    private let bass = kAudioChannelLabel_LFEScreen, sideLeft = kAudioChannelLabel_LeftSurround, sideRight = kAudioChannelLabel_RightSurround

    private func targets(_ map: ChannelMap) -> [[Speaker]] { map.sends.map { $0.map { map.layout.speakers[$0.channel] } } }

    @Test func `Dolby's channel order ends up on the right speakers`() throws {
        let map = try #require(ChannelMap([left, center, right, sideLeft, sideRight, bass], channelCount: 6))
        #expect(map.layout == .surround51 && map.name == "5.1")
        #expect(targets(map) == [[.left], [.center], [.right], [.surroundLeft], [.surroundRight], [.subwoofer]])
    }

    @Test func `a file that doesn't name its channels has the usual order`() throws {
        let map = try #require(ChannelMap([], channelCount: 6))
        #expect(targets(map) == SpeakerLayout.surround51.speakers.map { [$0] })
        #expect(ChannelMap([], channelCount: 2)?.layout == .stereo && ChannelMap([], channelCount: 13) == nil)
        let numbered = (0..<6).map { kAudioChannelLabel_Discrete_0 | $0 }
        #expect(ChannelMap(numbered, channelCount: 6)?.name == "5.1")
    }

    @Test func `both kinds of 7.1 keep side and rear apart`() throws {
        let wave = [left, right, center, bass, sideLeft, sideRight, kAudioChannelLabel_LeftSurroundDirect, kAudioChannelLabel_RightSurroundDirect]
        let map = try #require(ChannelMap(wave, channelCount: 8))
        #expect(map.layout == .surround71 && map.name == "7.1")
        #expect(targets(map).suffix(4) == [[.rearLeft], [.rearRight], [.surroundLeft], [.surroundRight]])

        let other = wave.prefix(6) + [kAudioChannelLabel_RearSurroundLeft, kAudioChannelLabel_RearSurroundRight]
        #expect(targets(try #require(ChannelMap(Array(other), channelCount: 8))) == SpeakerLayout.surround71.speakers.map { [$0] })
    }

    @Test func `rear speakers without side speakers are ordinary 5.1`() throws {
        let map = try #require(ChannelMap([left, right, center, bass, kAudioChannelLabel_RearSurroundLeft, kAudioChannelLabel_RearSurroundRight], channelCount: 6))
        #expect(map.layout == .surround51 && targets(map) == SpeakerLayout.surround51.speakers.map { [$0] })
    }

    @Test func `sound from above isn't lost`() throws {
        let above = [kAudioChannelLabel_LeftTopFront, kAudioChannelLabel_RightTopFront, kAudioChannelLabel_LeftTopRear, kAudioChannelLabel_RightTopRear]
        let map = try #require(ChannelMap([left, right, center, bass, sideLeft, sideRight] + above, channelCount: 10))
        #expect(map.name == "5.1" && targets(map).suffix(4) == [[.left], [.right], [.surroundLeft], [.surroundRight]])
        #expect(map.sends.suffix(4).allSatisfy { $0[0].gain < 0.71 })
    }

    @Test func `one channel plays from left and right, as loud as before`() throws {
        let map = try #require(ChannelMap([center], channelCount: 1))
        #expect(map.layout == .stereo && map.name == "Mono" && targets(map) == [[.left, .right]])
        #expect(abs(map.sends[0].reduce(0) { $0 + $1.gain * $1.gain } - 1) < 1e-6)
    }

    @Test func `a missing speaker is not claimed`() throws {
        #expect(ChannelMap([left, right, sideLeft, sideRight], channelCount: 4)?.name == "4.0")
        // Ambisonics are no speakers at all.
        #expect(ChannelMap((0..<4).map { kAudioChannelLabel_HOA_ACN_0 | $0 }, channelCount: 4) == nil)
    }
}
