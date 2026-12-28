import SurroundCore
import Testing

struct BorrowedOutputTests {
    private func devices(_ ids: String...) -> [OutputDevice] {
        ids.map { OutputDevice(id: $0, name: $0, isHeadphones: false, channelCount: 2) }
    }

    @Test func `the listener's own output is remembered and given back`() {
        var loan = BorrowedOutput(loopbackIDs: ["loop"])
        #expect(loan.output(macSays: "airpods") == "airpods")
        loan.borrow(from: "airpods")
        #expect(loan.output(macSays: "loop") == "airpods")
        #expect(loan.giveBack(connected: devices("loop", "airpods"), macSays: "loop") == "airpods")
        #expect(loan.originalID == nil)
    }

    @Test func `headphones that connect meanwhile become the output`() {
        var loan = BorrowedOutput(loopbackIDs: ["loop"])
        loan.borrow(from: "BuiltInSpeakerDevice")
        #expect(loan.output(macSays: "airpods") == "airpods")
        #expect(loan.output(macSays: "loop") == "airpods")
        #expect(loan.giveBack(connected: devices("loop", "airpods"), macSays: "loop") == "airpods")
    }

    @Test func `an output that is gone is replaced, never by the loopback`() {
        var loan = BorrowedOutput(loopbackIDs: ["loop"], originalID: "airpods")
        #expect(loan.giveBack(connected: devices("loop", "tv", "BuiltInSpeakerDevice"), macSays: "loop") == "BuiltInSpeakerDevice")
        loan = BorrowedOutput(loopbackIDs: ["loop"], originalID: "airpods")
        #expect(loan.giveBack(connected: devices("loop"), macSays: "loop") == nil)
    }

    @Test func `nothing changes when the listener already picked something else`() {
        var loan = BorrowedOutput(loopbackIDs: ["loop"], originalID: "airpods")
        #expect(loan.giveBack(connected: devices("loop", "airpods", "tv"), macSays: "tv") == nil)
        loan.borrow(from: "loop")
        #expect(loan.originalID == nil)
    }

    @Test func `headphones disconnecting never leaves the Mac on the loopback`() {
        let loan = BorrowedOutput(loopbackIDs: ["loop"]), left = devices("loop", "BuiltInSpeakerDevice")
        #expect(loan.rescue(connected: left, macSays: "loop", before: "airpods") == "BuiltInSpeakerDevice")
        // Choosing the loopback on purpose is respected.
        #expect(loan.rescue(connected: left, macSays: "loop", before: "BuiltInSpeakerDevice") == nil)
        #expect(loan.rescue(connected: left, macSays: "loop", before: nil) == nil)
    }

    @Test func `with two loopbacks, neither is ever given back`() {
        var loan = BorrowedOutput(loopbackIDs: ["loop", "old loop"])
        loan.borrow(from: "old loop")
        #expect(loan.originalID == nil)
        loan.borrow(from: "airpods")
        #expect(loan.output(macSays: "old loop") == "airpods")
        #expect(loan.giveBack(connected: devices("loop", "old loop", "tv"), macSays: "old loop") == "tv")
    }
}
