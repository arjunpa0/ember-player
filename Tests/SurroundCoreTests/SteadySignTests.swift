import SurroundCore
import Testing

@Suite struct SteadySignTests {
    let start = ContinuousClock.now

    @Test func `something short changes nothing`() {
        var sign = SteadySign(onAfter: .seconds(1), offAfter: .seconds(3))
        sign.note(true, at: start)
        sign.note(true, at: start + .seconds(0.5))
        sign.note(false, at: start + .seconds(0.9))
        sign.note(true, at: start + .seconds(1.5))
        #expect(!sign.isOn)
    }

    @Test func `it changes once the answer has held, sooner to yes than to no`() {
        var sign = SteadySign(onAfter: .seconds(1), offAfter: .seconds(3))
        sign.note(true, at: start)
        sign.note(true, at: start + .seconds(1))
        #expect(sign.isOn)
        sign.note(false, at: start + .seconds(2))
        sign.note(false, at: start + .seconds(4))
        #expect(sign.isOn)
        sign.note(false, at: start + .seconds(5))
        #expect(!sign.isOn)
    }
}
