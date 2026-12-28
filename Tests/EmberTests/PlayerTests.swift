import AppleMusic
import Foundation
import SurroundCore
@testable import Ember
import Testing

/// Runs the real player with a made-up Mac and Music app.
@Suite struct PlayerTests {
    let demo = DemoServices()
    let store = UserDefaults(suiteName: "test.\(UUID())")!

    private func makePlayer() -> Player { makePlayer(pause: .zero) }
    private func makePlayer(pause: Duration) -> Player {
        Player(demo.all, settings: Settings(store), pauseBeforeLettingGo: pause, otherApps: SteadySign(onAfter: .zero, offAfter: .zero))
    }

    /// Waits for something that takes a moment, but never for long.
    private func until(_ isTrue: () -> Bool) async throws {
        for _ in 0..<300 where !isTrue() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(isTrue())
    }

    private func playing() async throws -> Player {
        let player = makePlayer()
        player.start()
        try await until { player.activity == .playing && player.soundKind != nil && player.music.isPlaying != nil }
        return player
    }

    @Test func `it connects by itself when Music plays`() async throws {
        let player = try await playing()
        #expect(demo.log == ["listen in 5.1", "borrow the Mac's output", "play on AirPods Pro"])
        #expect(player.soundKind == .realSurround && player.title == "Midnight City" && player.isMusicPlaying)
    }

    @Test func `while Music is paused, the Mac's sound is left alone`() async throws {
        demo.music.now.isPlaying = false
        let player = makePlayer()
        player.start()
        try await until { player.music.track != nil }
        #expect(player.activity == .stopped && demo.log.isEmpty && !player.isMusicPlaying)
    }

    @Test func `Play listens first, so Music isn't heard by itself`() async throws {
        demo.music.now.isPlaying = false
        let player = makePlayer()
        player.start()
        try await until { player.music.isPlaying == false }
        player.playOrPause()
        try await until { demo.log.contains("play") }
        #expect(demo.log == ["listen in 5.1", "borrow the Mac's output", "play on AirPods Pro", "play"])
        #expect(player.isMusicPlaying && player.activity == .playing)
    }

    @Test func `Pause pauses Music, and only later gives the Mac's output back`() async throws {
        let player = try await playing()
        player.playOrPause()
        try await until { player.activity == .stopped }
        #expect(demo.log.contains("pause") && !player.isMusicPlaying)
        #expect(demo.log.suffix(2) == ["stop listening", "give the Mac's output back"])
        #expect(demo.devices.playback?.isRunning == false)
    }

    @Test func `a short pause keeps the connection`() async throws {
        let player = Player(demo.all, settings: Settings(store))
        player.start()
        try await until { player.activity == .playing && player.isMusicPlaying }
        player.playOrPause()
        try await until { demo.log.contains("pause") }
        player.playOrPause()
        try await until { demo.log.contains("play") }
        #expect(player.activity == .playing && !demo.log.contains("stop listening"))
    }

    @Test func `playing and pausing in the Music app itself works too`() async throws {
        let player = try await playing()
        demo.music.now.isPlaying = false
        try await until { player.activity == .stopped && !demo.route.isActive }
        demo.music.now.isPlaying = true
        try await until { player.activity == .playing && demo.route.isActive }
    }

    @Test func `it opens Music when needed, and notices when it quits`() async throws {
        demo.music.isAvailable = false
        let player = try await playing()
        #expect(demo.log.first == "open Music")
        demo.music.openOrQuit(isAvailable: false)
        #expect(player.activity == .stopped && !demo.route.isActive)
        try await until { player.notice?.remedy == .openMusic }
    }

    @Test func `speakers that get nothing from a stereo song are explained`() async throws {
        demo.music.sendsSurround = false
        let player = try await playing()
        player.spreadsStereo = false
        #expect(player.notice == nil)
        player.toggle(.left)
        player.toggle(.right)
        let remedy = try #require(player.notice?.remedy)
        #expect(remedy == .spreadStereo)
        player.apply(remedy)
        #expect(player.notice == nil && player.isSpreading)
    }

    @Test func `losing the headphones pauses, and Music stays quiet`() async throws {
        let player = try await playing()
        demo.route.macOutput = OutputDevice.demoMac.id
        demo.devices.connect([.demoMac, .demoLoopback])
        #expect(player.activity == .stopped && player.problem?.contains("AirPods Pro disconnected") == true)
        #expect(!demo.log.contains("stop listening") && !demo.log.contains("play on MacBook Pro Speakers"))
        try await until { demo.log.contains("pause") }
        player.playOrPause()
        try await until { player.activity == .playing }
        #expect(demo.log.contains("play on MacBook Pro Speakers"))
    }

    @Test func `a new output takes over while music plays`() async throws {
        let player = try await playing()
        player.outputs.chosenID = OutputDevice.demoMac.id
        #expect(player.activity == .playing && demo.log.last == "play on MacBook Pro Speakers")
        #expect(makePlayer().outputs.output?.device == .demoMac)
    }

    @Test func `a stereo song plays from left and right, whatever was off for surround`() async throws {
        let player = try await playing()
        player.spreadsStereo = false
        for speaker in [Speaker.left, .right, .center, .subwoofer] { player.toggle(speaker) }
        #expect(player.speakers.count == 6 && player.mutedSpeakers.count == 4)

        // Another app makes the song stereo, like a song without surround.
        demo.devices.isOtherAppPlaying = true
        try await until { player.soundKind == .stereo }
        #expect(player.speakers == [.left, .right] && demo.devices.playback?.muted == [])
        player.toggle(.left)
        #expect(demo.devices.playback?.muted == [.left])

        demo.devices.isOtherAppPlaying = false
        try await until { player.soundKind == .realSurround }
        #expect(player.speakers.count == 6 && demo.devices.playback?.muted == [.left, .right, .center, .subwoofer])
    }

    @Test func `a song without surround channels becomes stereo after a moment, and stays so in a pause`() async throws {
        demo.music.sendsSurround = false
        let player = makePlayer()
        player.spreadsStereo = false
        player.start()
        try await until { player.activity == .playing && player.hearsMusic }
        #expect(player.soundKind == nil && player.speakers.count == 6)
        try await until { player.soundKind == .stereo }
        #expect(player.speakers == [.left, .right])
        player.playOrPause()
        try await until { player.activity == .stopped }
        #expect(player.speakers == [.left, .right])
        player.spreadsStereo = true
        #expect(player.speakers.count == 6)
    }

    @Test func `one speaker alone, and then everything as it was`() async throws {
        let player = try await playing()
        player.toggle(.subwoofer)
        player.solo(.center)
        #expect(player.mutedSpeakers == [.left, .right, .subwoofer, .surroundLeft, .surroundRight])
        player.solo(.left)
        #expect(player.mutedSpeakers == [.right, .center, .subwoofer, .surroundLeft, .surroundRight])
        player.solo(.left)
        #expect(player.mutedSpeakers == [.subwoofer])
        // Already alone, without a choice before it: everything comes back.
        player.turnOnAllSpeakers()
        for speaker in player.speakers where speaker != .right { player.toggle(speaker) }
        player.solo(.right)
        #expect(player.mutedSpeakers.isEmpty)
    }

    @Test func `voices and echoes choose their speakers`() async throws {
        let player = try await playing()
        #expect(player.canChooseListening && player.listening == .all)
        player.listening = .voices
        #expect(demo.devices.playback?.muted == [.left, .right, .subwoofer, .surroundLeft, .surroundRight])
        player.listening = .echoes
        #expect(player.mutedSpeakers == [.left, .right, .center, .subwoofer] && player.listening == .echoes)
        player.toggle(.left)
        #expect(player.listening == nil)
    }

    @Test func `boost, speakers and size are remembered`() async throws {
        let player = try await playing()
        player.boost = 7
        player.toggle(.center)
        player.isCompact = true
        let next = makePlayer()
        #expect(next.boost == 7 && next.mutedSpeakers == [.center] && next.isCompact)
    }

    @Test func `it says why a song is only stereo`() async throws {
        demo.music.sendsSurround = false
        let player = try await playing()
        #expect(player.stereoReason == nil)
        player.spreadsStereo = false
        #expect(player.stereoReason?.contains("Dolby Atmos") == true)
        player.wantsRealSurround = false
        #expect(player.stereoReason?.contains("is off") == true)
    }

    @Test func `stereo is never called surround`() async throws {
        demo.music.sendsSurround = false
        let player = try await playing()
        #expect(player.soundKind == .simulatedSurround && player.soundExplanation.hasPrefix("Simulated"))
        player.spreadsStereo = false
        #expect(player.soundKind == .stereo)
    }

    @Test func `real surround makes way for another app, and returns after it`() async throws {
        let player = try await playing()
        let before = demo.log.count
        demo.devices.isOtherAppPlaying = true
        try await until { player.activity == .playing && player.makesWay && player.soundKind != nil }
        #expect(demo.log.dropFirst(before) == ["stop listening", "give the Mac's output back", "listen in stereo", "play on AirPods Pro"])
        #expect(player.soundKind != .realSurround && player.notice?.isWarning == false)
        demo.devices.isOtherAppPlaying = false
        try await until { player.activity == .playing && player.soundKind == .realSurround }
        #expect(!player.makesWay && player.notice == nil && demo.route.isActive)
    }

    @Test func `another app during a pause gets the Mac's output at once`() async throws {
        let player = makePlayer(pause: .seconds(60))
        player.start()
        try await until { player.activity == .playing && player.music.isPlaying != nil }
        player.playOrPause()
        demo.devices.isOtherAppPlaying = true
        try await until { player.activity == .stopped }
        #expect(!demo.route.isActive && demo.log.last == "give the Mac's output back")
    }

    @Test func `turning real surround off listens in stereo and frees the Mac's output`() async throws {
        let player = try await playing()
        player.wantsRealSurround = false
        try await until { player.activity == .playing }
        #expect(demo.log.contains("listen in stereo") && !demo.route.isActive)
        #expect(!Settings(store).wantsRealSurround)
    }

    @Test func `without the silent output's help it says so and doesn't keep trying`() async throws {
        demo.route.canBegin = false
        let player = makePlayer()
        player.start()
        try await until { player.problem != nil }
        await player.music.update()
        await player.music.update()
        #expect(player.activity == .stopped && demo.log.count { $0 == "listen in 5.1" } == 1)
    }

    @Test func `silence while Music plays explains the permission`() async throws {
        demo.music.isSilent = true
        demo.music.streamAge = .seconds(60)
        let player = makePlayer()
        player.start()
        try await until { player.hearsNothing }
        #expect(player.notice?.text.contains("Screen & System Audio Recording") == true && player.soundKind == nil)
    }

    @Test func `speakers and Boost reach the output, also after it changes`() async throws {
        let player = try await playing()
        player.toggle(.center)
        player.boost = 20
        #expect(demo.devices.playback?.muted == [.center] && demo.devices.playback?.appliedBoost == 10)
        player.outputs.chosenID = OutputDevice.demoMac.id
        #expect(demo.devices.playback?.muted == [.center] && demo.devices.playback?.appliedBoost == 10)
        player.turnOnAllSpeakers()
        #expect(demo.devices.playback?.muted == [])
    }

    @Test func `a speaker test ignores muted speakers and the music carries on after it`() async throws {
        let player = try await playing()
        player.toggle(.left)
        player.testSpeakers([.left])
        #expect(player.testedSpeaker == .left && demo.devices.playback?.muted == [])
        player.stopTest()
        #expect(player.activity == .playing && demo.devices.playback?.muted == [.left])
        #expect(!demo.log.contains("stop listening"))
    }

    @Test func `seeking stays inside the song and doesn't jump back`() async throws {
        let player = try await playing()
        player.music.seek(to: 9_999)
        #expect(player.music.progress?.position == 242)
        player.music.skip(by: -9_999)
        #expect(player.music.progress?.position == 0)
        try await until { demo.log.contains("seek(to: 0.0)") }
        await player.music.update()
        #expect(player.music.progress?.position == 0)
    }

    @Test func `the menu bar has room for every tag`() {
        let plain = MenuBarIcon.image(for: nil)
        #expect(plain.size.width == 18 && plain.isTemplate)
        for kind in [Player.SoundKind.realSurround, .simulatedSurround, .stereo] {
            let image = MenuBarIcon.image(for: kind)
            #expect(image.size.width > 30 && image.size.width < 86 && image.size.height == 18 && image.isTemplate)
            #expect(image.accessibilityDescription == "Ember, \(kind.label)")
        }
    }

    @Test func `every icon of the design is there`() {
        #expect(Icon.loaded.count == Icon.allCases.count)
    }
}
