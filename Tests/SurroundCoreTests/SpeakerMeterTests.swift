import SurroundCore
import Testing

struct SpeakerMeterTests {
    @Test func `levels rise at once and fall gently`() {
        var meter = SpeakerMeter()
        meter.showPeaks([1, 0], of: [.left, .right])
        #expect(meter.levels == [.left: 1, .right: 0])
        meter.showPeaks([0, 0], of: [.left, .right])
        #expect(meter.levels[.left] == 0.85)
    }

    @Test func `a speaker the song doesn't use is noticed after some seconds`() {
        var meter = SpeakerMeter()
        for _ in 0..<125 { meter.noteSound(on: [.left], of: [.left, .center]) }
        #expect(meter.silent.isEmpty)
        meter.noteSound(on: [.left], of: [.left, .center])
        #expect(meter.silent == [.center])
        meter.noteSound(on: [.left, .center], of: [.left, .center])
        #expect(meter.silent.isEmpty)
    }

    @Test func `a pause says nothing about any speaker`() {
        var meter = SpeakerMeter()
        for _ in 0..<500 { meter.noteSound(on: [], of: [.left, .center]) }
        #expect(meter.silent.isEmpty)
    }
}
