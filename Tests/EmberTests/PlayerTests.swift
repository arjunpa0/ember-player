import AppleMusic
import Foundation
import SurroundCore
@testable import Ember
import Testing

/// Runs the real player with a made-up Mac and Music app.
@Suite struct PlayerTests {
    let demo = DemoServices()
    let store = UserDefaults(suiteName: "test.\(UUID())")!

    init() { Settings(store).source = .appleMusic }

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

/// The listener's own files, next to the Music app.
@Suite struct FileTests {
    let demo = DemoServices()
    let store = UserDefaults(suiteName: "test.\(UUID())")!

    init() { Settings(store).source = .appleMusic }

    private func makePlayer() -> Player {
        Player(demo.all, settings: Settings(store), pauseBeforeLettingGo: .zero, otherApps: SteadySign(onAfter: .zero, offAfter: .zero))
    }

    private func until(_ isTrue: () -> Bool) async throws {
        for _ in 0..<300 where !isTrue() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(isTrue())
    }

    private func files(_ names: String...) -> [URL] { names.map { URL(filePath: "/Songs/\($0).ac3") } }

    /// Plays files while Music is paused.
    private func playing(_ names: String...) async throws -> Player {
        demo.music.now.isPlaying = false
        let player = makePlayer()
        player.start()
        player.open(names.map { URL(filePath: "/Songs/\($0).ac3") })
        try await until { player.activity == .playing && player.usesFiles }
        return player
    }

    @Test func `a file pauses Music first, gives the Mac's output back, and then plays`() async throws {
        let player = makePlayer()
        player.start()
        try await until { player.activity == .playing && player.isMusicPlaying }
        let before = demo.log.count
        player.open(files("Concert 5.1"))
        try await until { player.playlist.isPlaying }
        #expect(demo.log.dropFirst(before) == ["pause", "stop listening", "give the Mac's output back", "open Concert 5.1", "play on AirPods Pro"])
        #expect(player.title == "Concert 5.1" && player.subtitle == "Dolby Digital, 5.1" && player.isPlaying && player.progress?.duration == 200)
    }

    @Test func `the label says what the file is`() async throws {
        let player = try await playing("Concert 5.1")
        #expect(player.soundKind == .surroundFile("5.1") && player.soundKind?.label == "5.1" && player.speakers.count == 6)
        #expect(player.soundExplanation.contains("Dolby Digital") && !player.soundExplanation.contains("Atmos"))
        player.open(files("Old Song Stereo"))
        try await until { player.title == "Old Song Stereo" && player.playlist.isPlaying }
        #expect(player.soundKind == .simulatedSurround)
        player.spreadsStereo = false
        #expect(player.soundKind == .stereo && player.speakers == [.left, .right] && player.stereoReason?.contains("file") == true)
    }

    @Test func `Play and Pause only touch the file`() async throws {
        let player = try await playing("Concert 5.1")
        player.playOrPause()
        #expect(!player.isPlaying && player.activity == .stopped && demo.devices.playback?.isRunning == false)
        player.seek(to: 50)
        #expect(player.progress?.position == 50)
        player.playOrPause()
        #expect(player.isPlaying && player.activity == .playing && demo.files.sound?.position == 50 * 48_000)
        #expect(!demo.log.contains("play") && !demo.log.contains("pause"))
    }

    @Test func `files play one after another, and stop after the last`() async throws {
        let player = try await playing("One 5.1", "Two 7.1")
        #expect(player.canGoToNext)
        demo.files.sound?.isFinished = true
        try await until { player.title == "Two 7.1" && player.activity == .playing }
        #expect(!player.canGoToNext && player.soundKind?.label == "7.1")
        demo.files.sound?.isFinished = true
        try await until { !player.isPlaying }
        #expect(player.activity == .stopped && player.title == "Two 7.1" && player.progress?.position == 0)
    }

    @Test func `Previous goes to the beginning first`() async throws {
        let player = try await playing("One 5.1", "Two 5.1")
        player.goToNext()
        try await until { player.title == "Two 5.1" && player.isPlaying }
        player.seek(to: 60)
        player.goToPrevious()
        #expect(player.title == "Two 5.1" && player.progress?.position == 0)
        player.goToPrevious()
        try await until { player.title == "One 5.1" }
    }

    @Test func `a file that can't be played is skipped, and named`() async throws {
        let player = try await playing("Broken", "Two 5.1")
        #expect(player.title == "Two 5.1" && player.problem != nil)
    }

    @Test func `a click on a file that can't be played names it, and leaves the song alone`() async throws {
        let player = try await playing("One 5.1", "Broken")
        player.play(player.playlist.songs[1].id)
        try await until { player.problem != nil }
        #expect(player.title == "One 5.1" && player.isPlaying && player.playlist.songs[1].problem != nil && player.playlist.songs[0].problem == nil)
    }

    @Test func `Ember asks what to play the first time, and touches nothing until then`() async throws {
        Settings(store).source = nil
        demo.music.isAvailable = false
        let player = makePlayer()
        player.start()
        player.playOrPause()
        try await Task.sleep(for: .milliseconds(50))
        #expect(player.source == nil && demo.log.isEmpty && player.activity == .stopped)
        player.use(.appleMusic)
        try await until { player.activity == .playing }
        #expect(demo.log.first == "open Music" && makePlayer().source == .appleMusic)
    }

    @Test func `with My Files chosen, Music is neither opened nor asked`() async throws {
        Settings(store).source = .files
        demo.music.isAvailable = false
        let player = makePlayer()
        player.start()
        try await Task.sleep(for: .milliseconds(50))
        #expect(demo.log.isEmpty && player.title == "My Files" && !player.canPlay)
    }

    @Test func `only the listener changes the source, not Music`() async throws {
        let player = try await playing("Concert 5.1")
        demo.music.now.isPlaying = true
        await player.music.update()
        try await Task.sleep(for: .milliseconds(50))
        #expect(player.usesFiles && player.title == "Concert 5.1" && player.isPlaying)
    }

    @Test func `switching pauses one source, and keeps its place`() async throws {
        let player = makePlayer()
        player.start()
        try await until { player.soundKind == .realSurround && player.isMusicPlaying }
        player.open(files("Concert 5.1"))
        try await until { player.isPlaying && player.usesFiles }
        player.seek(to: 50)
        player.use(.appleMusic)
        #expect(player.title == "Midnight City" && player.activity == .stopped && player.soundKind == nil && demo.log.contains("pause"))
        try await until { player.music.isPlaying == false }
        player.playOrPause()
        try await until { player.soundKind == .realSurround }
        player.use(.files)
        #expect(player.title == "Concert 5.1" && player.progress?.position == 50 && !player.isPlaying)
        // At once, while Music is still being paused.
        player.playOrPause()
        try await until { player.isPlaying && player.activity == .playing }
        try await Task.sleep(for: .milliseconds(50))
        #expect(player.activity == .playing && !demo.route.isActive && player.soundKind == .surroundFile("5.1"))
    }

    @Test func `a folder becomes a playlist, and comes back the next time without a sound`() async throws {
        let folder = URL(filePath: "/Songs/Concerts")
        demo.files.folders[folder] = files("One 5.1", "Two 5.1", "Three Stereo")
        let player = makePlayer()
        player.open([folder], replacing: true)
        try await until { player.isPlaying }
        #expect(player.playlist.name == "Concerts" && player.playlist.songs.map(\.title) == ["One 5.1", "Two 5.1", "Three Stereo"])
        player.play(player.playlist.songs[2].id)
        try await until { player.title == "Three Stereo" }

        // A new song was put into the folder meanwhile.
        demo.files.folders[folder]? += files("Four 7.1")
        let next = makePlayer()
        next.start()
        try await until { next.title == "Three Stereo" }
        #expect(!next.isPlaying && next.activity == .stopped && next.playlist.songs.count == 4 && next.canGoToNext && next.usesFiles)
    }

    @Test func `added songs go to the end, and none is there twice`() async throws {
        let player = try await playing("One 5.1", "Two 5.1")
        player.open(files("Two 5.1", "Three 5.1"))
        try await until { player.title == "Two 5.1" }
        #expect(player.playlist.songs.map(\.title) == ["One 5.1", "Two 5.1", "Three 5.1"])
        player.open(files("Four 5.1"), replacing: true)
        try await until { player.title == "Four 5.1" }
        #expect(player.playlist.songs.count == 1)
    }

    @Test func `a dropped file doesn't lose the playlist of the last time`() async throws {
        Settings(store).playlist = SavedPlaylist(name: "", sources: files("One 5.1", "Two 5.1"), song: nil)
        let player = makePlayer()
        player.open(files("Three 5.1"))
        try await until { player.isPlaying }
        #expect(player.title == "Three 5.1" && player.playlist.songs.count == 3)
    }

    @Test func `repeating goes around, or plays one song again`() async throws {
        let player = try await playing("One 5.1", "Two 5.1")
        player.playlist.repeating = .one
        demo.files.sound?.position = 48_000 * 200
        demo.files.sound?.isFinished = true
        try await until { player.progress?.position == 0 }
        #expect(player.title == "One 5.1" && player.isPlaying)
        player.playlist.repeating = .all
        player.goToPrevious()
        try await until { player.title == "Two 5.1" && player.isPlaying }
        demo.files.sound?.isFinished = true
        try await until { player.title == "One 5.1" && player.isPlaying }
    }

    @Test func `shuffle plays every song once`() async throws {
        let names = (1...8).map { "Song \($0) 5.1" }
        demo.music.now.isPlaying = false
        let player = makePlayer()
        player.open(names.map { URL(filePath: "/Songs/\($0).ac3") })
        try await until { player.isPlaying }
        player.playlist.shuffles = true
        var heard = [player.title]
        while player.canGoToNext, heard.count < 20 {
            player.goToNext()
            try await until { player.title != heard.last && player.isPlaying }
            heard.append(player.title)
        }
        #expect(heard.count == 8 && Set(heard) == Set(names) && heard[0] == "Song 1 5.1")
        #expect(player.playlist.songs.map(\.title) == names)
    }

    @Test func `removing the song that plays stops it, and clearing removes all`() async throws {
        let player = try await playing("One 5.1", "Two 5.1", "Three 5.1")
        player.remove(player.playlist.songs[1].id)
        #expect(player.isPlaying && player.playlist.songs.count == 2)
        player.remove(player.playlist.songs[0].id)
        #expect(!player.isPlaying && player.activity == .stopped && player.file == nil && player.canPlay)
        player.playOrPause()
        try await until { player.title == "Three 5.1" && player.isPlaying }
        player.clearPlaylist()
        #expect(player.activity == .stopped && !player.canPlay && Settings(store).playlist == nil)
    }

    @Test func `the list says how long songs are, and which can't be played`() async throws {
        let player = try await playing("One 5.1", "Broken")
        player.playlist.songs.forEach(player.playlist.lookUp)
        try await until { player.playlist.songs[1].problem != nil }
        #expect(player.playlist.songs[0].duration == 200 && player.playlist.songs[0].channels == "5.1")
    }

    @Test func `losing the headphones pauses the file`() async throws {
        let player = try await playing("Concert 5.1")
        demo.route.macOutput = OutputDevice.demoMac.id
        demo.devices.connect([.demoMac, .demoLoopback])
        #expect(!player.isPlaying && player.activity == .stopped && player.problem?.contains("disconnected") == true)
        player.playOrPause()
        #expect(player.isPlaying && demo.log.last == "play on MacBook Pro Speakers")
    }

    @Test func `a new output and a speaker test keep the file`() async throws {
        let player = try await playing("Concert 5.1")
        player.outputs.chosenID = OutputDevice.demoMac.id
        #expect(player.isPlaying && demo.log.last == "play on MacBook Pro Speakers")
        player.testSpeakers([.left])
        #expect(player.activity == .testingSpeakers)
        player.stopTest()
        #expect(player.isPlaying && player.activity == .playing && player.title == "Concert 5.1")
    }
}
