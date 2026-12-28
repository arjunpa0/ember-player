import SurroundCore
import Testing

let wired51: [Speaker: Int] = [.left: 0, .right: 1, .center: 2, .subwoofer: 3, .surroundLeft: 4, .surroundRight: 5]

func device(_ id: String = "id", headphones: Bool = false, channels: Int = 2, wired: [Speaker: Int] = [:]) -> OutputDevice {
    OutputDevice(id: id, name: id, isHeadphones: headphones, channelCount: channels, speakerChannels: wired)
}

struct OutputDeviceTests {
    @Test func `headphones get spatial sound mixed in 5.1, or stereo`() {
        let modes = device(headphones: true).renderModes
        #expect(modes == [.spatial, .speakers(.stereo)])
        #expect(modes[0].mixLayout == .surround51)
    }

    @Test func `a headset in mono call mode gets mono`() {
        #expect(device(headphones: true, channels: 1).renderModes == [.speakers(.mono)])
    }

    @Test func `stereo speakers never get headphone processing`() {
        #expect(device().renderModes == [.mixdown])
        #expect(device(wired: [.left: 0, .right: 1]).renderModes == [.mixdown])
    }

    @Test func `a mono speaker gets mono`() {
        #expect(device(channels: 1).renderModes == [.speakers(.mono)])
    }

    @Test(arguments: [6, 16])
    func `a configured surround system gets real channels`(channels: Int) {
        #expect(device(channels: channels, wired: wired51).renderModes == [.speakers(.surround51), .speakers(.stereo)])
    }

    @Test func `speakers wired in another order get the right channels`() {
        let d = device(channels: 8, wired: [.left: 6, .right: 7, .center: 0, .surroundLeft: 2, .surroundRight: 3])
        #expect(d.speakerLayout.speakers == [.center, .surroundLeft, .surroundRight, .left, .right])
        #expect(d.channels(for: d.speakerLayout) == [0, 2, 3, 6, 7])
    }

    @Test func `an interface with spare outputs is treated as stereo`() {
        #expect(device(channels: 16).renderModes == [.mixdown])
    }

    @Test func `wiring to channels that don't exist is ignored`() {
        #expect(device(channels: 2, wired: wired51).renderModes == [.mixdown])
    }

    @Test(arguments: [([2, 3], [2, 3]), ([5, 6], [0, 1]), ([0], [0, 1]), ([], [0, 1])])
    func `stereo uses the device's own pair when it's valid`(given: [Int], used: [Int]) {
        let d = OutputDevice(id: "", name: "", isHeadphones: false, channelCount: 4, stereoChannels: given)
        #expect(d.channels(for: .stereo) == used)
    }
}

struct OutputPreferencesTests {
    let mac = device("mac"), pods = device("pods", headphones: true), receiver = device("receiver", channels: 8, wired: wired51)

    @Test func `follows the Mac's output unless one is chosen`() {
        var p = OutputPreferences()
        #expect(p.resolve(connected: [mac, pods], macOutputID: "pods")?.device == pods)
        p.deviceID = "mac"
        #expect(p.resolve(connected: [mac, pods], macOutputID: "pods")?.device == mac)
    }

    @Test func `a chosen device is used again when it comes back`() {
        var p = OutputPreferences()
        p.deviceID = "receiver"
        #expect(p.resolve(connected: [mac], macOutputID: "mac")?.device == mac)
        #expect(p.resolve(connected: [mac, receiver], macOutputID: "mac")?.device == receiver)
    }

    @Test func `no devices, no output`() {
        #expect(OutputPreferences().resolve(connected: [], macOutputID: nil) == nil)
    }

    @Test func `plain stereo is remembered per device`() {
        var p = OutputPreferences()
        p.plainStereo = ["receiver"]
        #expect(p.resolve(connected: [receiver], macOutputID: nil)?.mode == .speakers(.stereo))
        #expect(p.resolve(connected: [pods], macOutputID: nil)?.mode == .spatial)
    }

    @Test func `a wrong guess about headphones can be corrected`() {
        var p = OutputPreferences()
        p.isHeadphones = ["mac": true, "pods": false]
        #expect(p.resolve(connected: [mac], macOutputID: nil)?.mode == .spatial)
        #expect(p.resolve(connected: [pods], macOutputID: nil)?.mode == .mixdown)
    }

    @Test func `only losing headphones pauses`() throws {
        let onPods = try #require(OutputPreferences().resolve(connected: [pods], macOutputID: nil))
        let onReceiver = try #require(OutputPreferences().resolve(connected: [receiver], macOutputID: nil))
        #expect(onPods.shouldPause(whenConnectedAre: [mac]))
        #expect(!onPods.shouldPause(whenConnectedAre: [mac, pods]))
        #expect(!onReceiver.shouldPause(whenConnectedAre: [mac]))
    }

    @Test func `the Mac's own speakers are never headphones, whatever was chosen`() {
        let speakers = device("BuiltInSpeakerDevice")
        var p = OutputPreferences()
        p.isHeadphones[speakers.id] = true
        #expect(p.resolve(connected: [speakers], macOutputID: nil)?.mode == .mixdown)
    }
}
