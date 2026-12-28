import SurroundCore
import Testing

let layouts: [SpeakerLayout] = [.mono, .stereo, .surround51, .surround71]

func isClose(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 1e-5 }

struct SpeakerLayoutTests {
    @Test func `rejects layouts that can't play everything`() {
        #expect(SpeakerLayout([]) == nil)
        #expect(SpeakerLayout([.left]) == nil)
        #expect(SpeakerLayout([.left, .left, .right]) == nil)
        #expect(SpeakerLayout([.left, .right, .subwoofer]) != nil)
    }

    @Test func `5.1 channel order is the one Core Audio's MPEG 5.1 A uses`() {
        #expect(SpeakerLayout.surround51.speakers == [.left, .right, .center, .subwoofer, .surroundLeft, .surroundRight])
    }

    @Test(arguments: layouts)
    func `a recording plays unchanged on its own layout`(layout: SpeakerLayout) {
        let m = MixMatrix.playing(layout, on: layout)
        for o in 0..<layout.channelCount {
            for i in 0..<layout.channelCount { #expect(m[output: o, input: i] == (o == i ? 1 : 0)) }
        }
    }

    @Test func `5.1 folds to stereo by the standard downmix`() {
        let m = MixMatrix.playing(.surround51, on: .stereo)
        let left = (0..<6).map { m[output: 0, input: $0] }
        let right = (0..<6).map { m[output: 1, input: $0] }
        for (a, b) in zip(left, [1, 0, 0.70711, 0, 0.70711, 0] as [Float]) { #expect(isClose(a, b)) }
        for (a, b) in zip(right, [0, 1, 0.70711, 0, 0, 0.70711] as [Float]) { #expect(isClose(a, b)) }
    }

    @Test func `stereo on 5.1 uses only the front pair`() {
        let m = MixMatrix.playing(.stereo, on: .surround51)
        #expect(m.gain(from: 0, to: .left) == 1)
        #expect(m.gain(from: 1, to: .right) == 1)
        #expect(m.gains.filter { $0 != 0 }.count == 2)
    }

    @Test func `7.1 rears move to the 5.1 surrounds`() {
        let m = MixMatrix.playing(.surround71, on: .surround51)
        #expect(isClose(m.gain(from: 6, to: .surroundLeft), 0.70711))
        #expect(isClose(m.gain(from: 7, to: .surroundRight), 0.70711))
    }
}
