import SurroundCore
import Testing

@Suite(.serialized) struct SpeakerLevelTests {
    @Test func `no speaker is quieter than the others in 3D`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: true, channelCount: 2)
        let loudness = try [Speaker.left, .right, .center, .surroundLeft, .surroundRight].map { speaker in
            let ears = try deviceLevels(speaker, on: d)
            return (ears[0] * ears[0] + ears[1] * ears[1]).squareRoot()
        }
        #expect(loudness.min()! > loudness.max()! * 0.5, "\(loudness)")
    }
}
