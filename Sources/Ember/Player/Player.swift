import AppKit
import Observation
import SurroundCore
import SurroundEngine

/// Takes the sound of the Music app and plays it on the speakers the listener chose.
///
/// `outputs` knows where to play, `music` what is playing. This connects the two:
///
///     Music app → stream → spreader (stereo songs only) → speakers
///
/// It connects by itself whenever Music plays, and lets go a few seconds after Music pauses, so that
/// other apps can be heard again. When another app plays meanwhile, real surround makes way for it.
@Observable
final class Player {
    enum Activity {
        /// Music is paused or not open.
        case stopped
        /// Starting to listen. Takes long only while macOS asks for permission.
        case connecting
        case playing
        case testingSpeakers
    }

    let outputs: OutputPicker
    let music: MusicFollower

    private(set) var activity = Activity.stopped
    /// Something went wrong, in words for the listener.
    private(set) var problem: String?
    /// Music says it is playing, but only silence arrives: usually a missing permission.
    private(set) var hearsNothing = false
    /// Some sound has arrived.
    private(set) var hearsMusic = false
    /// The music has sound of its own for more than left and right.
    private(set) var isRealSurround = false

    private(set) var meter = SpeakerMeter()
    private(set) var testedSpeaker: Speaker?
    /// Speakers the listener turned off. A speaker test still plays on them.
    private(set) var mutedSpeakers: Set<Speaker> = [] {
        didSet {
            if activity == .playing { playback?.mute(mutedSpeakers) }
            spreader?.clearsSurrounds = areSurroundsAlone
        }
    }

    /// Extra loudness in decibels, for when only quiet speakers are on.
    static let boostRange = 0.0...24.0
    var boost = 0.0 { didSet { if activity == .playing { playback?.boost(by: boostFactor) } } }
    /// Less than `boost` when that would be much louder than the song itself.
    private(set) var appliedBoost = 0.0

    let services: Services
    private let settings: Settings
    private var watchers: [AnyObject] = []
    private var stream: (any MusicStream)?
    private var connecting: Task<Void, Never>?
    /// A device to take timing from, on Macs where listening alone never starts.
    private var clockDeviceID: String?
    private var spreader: SurroundSpreader?
    private var playback: (any Playback)?
    private var test: SpeakerTest?
    private var starting: Task<Void, Never>?
    /// Something went wrong, so don't connect again until the listener presses Play.
    private var waitsForListener = false
    private var pausedSince: ContinuousClock.Instant?
    private let pauseBeforeLettingGo: Duration
    private var otherApps: SteadySign
    /// Real surround would silence another app that is playing, so the song is stereo for now.
    private(set) var makesWay = false
    private var updating: Task<Void, Never>?
    private var updates = 0

    init(_ services: Services, settings: Settings = Settings(), pauseBeforeLettingGo: Duration = .seconds(5),
         otherApps: SteadySign = SteadySign(onAfter: .seconds(1), offAfter: .seconds(3))) {
        self.otherApps = otherApps
        self.pauseBeforeLettingGo = pauseBeforeLettingGo
        self.services = services
        self.settings = settings
        outputs = OutputPicker(services, settings: settings)
        music = MusicFollower(services.music)
        wantsRealSurround = settings.wantsRealSurround
        spreadsStereo = settings.spreadsStereo
        tracksHead = settings.tracksHead

        outputs.onChange = { [weak self] in self?.restartOutput() }
        outputs.onHeadphonesLost = { [weak self] in self?.pauseBecauseLost($0) }
        music.onNewTrack = { [weak self] in self?.spreader?.expectNewSong() }
        music.onUpdate = { [weak self] in self?.followMusic() }
        watchers = [
            services.devices.watch { [weak self] in self?.outputs.refresh() },
            services.music.watchAvailability { [weak self] in self?.followMusic() },
        ]
    }

    // MARK: Playing

    /// Opens Music if needed, and follows it from now on. Called when the app opens.
    func start() {
        Task {
            if !services.music.isAvailable { await openMusic(inFront: false) }
            music.start()
        }
    }

    private(set) var isOpeningMusic = false

    private func openMusic(inFront: Bool) async {
        isOpeningMusic = true
        await services.music.open(inFront: inFront)
        isOpeningMusic = false
    }

    func showMusicApp() { Task { await openMusic(inFront: true) } }

    /// Whether Music plays. Without permission to ask, having its output open is the best sign.
    var isMusicPlaying: Bool { music.isPlaying ?? services.music.isUsingSound }

    /// Plays or pauses the song in the Music app, and nothing else.
    func playOrPause() {
        starting?.cancel()
        if isMusicPlaying {
            Task { await music.send(.pause) }
            return
        }
        waitsForListener = false
        problem = nil
        starting = Task {
            music.start()
            if music.isPlaying == nil, !music.isDenied { await openMusic(inFront: false) }
            // A Music app that has just opened needs a moment before it answers.
            for _ in 0..<40 where music.isPlaying == nil && !music.isDenied && !Task.isCancelled {
                await music.update()
                try? await Task.sleep(for: .milliseconds(250))
            }
            // Before Music plays, or it would be heard by itself for a moment.
            if activity == .stopped, services.music.isAvailable { listen() }
            await connecting?.value
            guard !Task.isCancelled else { return }
            await music.send(.play)
        }
    }

    /// Connects when Music plays, and lets go a while after it stopped.
    private func followMusic() {
        guard services.music.isAvailable else {
            if stream != nil || connecting != nil { stop() }
            return
        }
        otherApps.note(services.devices.isOtherAppPlaying)
        if isMusicPlaying {
            pausedSince = nil
            if activity == .stopped, !waitsForListener {
                listen()
            } else if activity == .playing, makesWay != shouldMakeWay {
                silence()
                listen()
            }
        } else {
            waitsForListener = false
            guard let stream, activity != .testingSpeakers else { return pausedSince = nil }
            let since = pausedSince ?? .now
            pausedSince = since
            if since.duration(to: .now) >= pauseBeforeLettingGo || (stream.isSurround && otherApps.isOn) { stop() }
        }
    }

    /// Plays the sound of Music here, starting to listen first if needed.
    private func listen() {
        // Listening on the loopback device itself leaves nothing to play to, so that stays stereo.
        makesWay = shouldMakeWay
        let loopback = wantsRealSurround && !makesWay && !outputs.isLoopback ? services.route.prepare() : nil
        if let stream, stream.isSurround == (loopback != nil) {
            playStream(stream)
        } else {
            endStream()
            connect(to: loopback)
        }
    }

    private var shouldMakeWay: Bool { wantsRealSurround && canGetRealSurround && otherApps.isOn }

    /// Lets go of everything. The Mac and the Music app get their own sound back.
    func stop() {
        silence()
        endStream()
        pausedSince = nil
    }

    private func fail(_ message: String) {
        stop()
        waitsForListener = true
        problem = message
    }

    // MARK: Listening to Music

    private func connect(to loopback: OutputDevice?) {
        problem = nil
        if activity != .playing { activity = .connecting }
        connecting?.cancel()
        connecting = Task {
            do {
                let stream = try await services.music.listen(from: loopback, clockDeviceID: clockDeviceID)
                guard !Task.isCancelled else { return stream.stop() }
                connecting = nil
                self.stream = stream
                // Only now, so the Mac is never silent while a question is on the screen.
                if stream.isSurround, !services.route.begin() {
                    return fail("Couldn't switch the Mac's output to the silent output. Turn off Real surround to listen in stereo.")
                }
                playStream(stream)
            } catch {
                guard !Task.isCancelled else { return }
                fail(error.localizedDescription)
            }
        }
    }

    private func playStream(_ stream: any MusicStream) {
        var source: any SoundSource = stream.buffer
        var spreader: SurroundSpreader?
        if canSpread, let mode = outputs.output?.mode {
            let new = SurroundSpreader(source, hasSubwoofer: mode != .mixdown && mode.mixLayout.contains(.subwoofer), isEnabled: spreadsStereo)
            new.clearsSurrounds = areSurroundsAlone
            source = new
            spreader = new
        }
        start(source, as: .playing)
        guard activity == .playing else {
            waitsForListener = true
            return endStream()
        }
        self.spreader = spreader
        if let output = outputs.output { services.route.passOnVolume(to: output.device.id) }
    }

    private func endStream() {
        connecting?.cancel()
        connecting = nil
        stream?.stop()
        stream = nil
        services.route.end()
        hearsNothing = false
        hearsMusic = false
        isRealSurround = false
    }

    /// Once a second: does the stream still work, and does it still fit?
    private func checkStream() {
        guard let stream, connecting == nil else { return }
        let isUsingSound = services.music.isUsingSound
        if stream.isOutdated {
            reconnect()
        } else if !stream.buffer.hasReceivedAnything, isUsingSound, clockDeviceID == nil, stream.age > .seconds(2) {
            clockDeviceID = outputs.macOutputID
            reconnect()
        }
        hearsNothing = isUsingSound && isMusicPlaying && stream.age > .seconds(5) && !stream.buffer.hasHeardSound
    }

    private func reconnect() {
        // Keeps the Mac's output where it is, or Music would play out loud for a moment.
        stream?.stop()
        stream = nil
        connect(to: services.route.isActive ? services.route.prepare() : nil)
    }

    // MARK: Surround

    /// Real surround needs the silent output, and takes over the Mac's output while it plays.
    var canGetRealSurround: Bool { outputs.hasLoopback }

    var wantsRealSurround: Bool {
        didSet {
            settings.wantsRealSurround = wantsRealSurround
            guard activity == .playing || activity == .connecting else { return }
            silence()
            listen()
        }
    }

    /// Plays stereo songs from all speakers. Songs with real surround sound are left alone.
    var spreadsStereo: Bool {
        didSet {
            settings.spreadsStereo = spreadsStereo
            spreader?.isEnabled = spreadsStereo
        }
    }

    /// The output has speakers to spread to.
    var canSpread: Bool { outputs.output?.mode.mixLayout.hasSurrounds ?? false }
    /// The speakers that are on get nothing, because the song is only stereo.
    var needsSpreading: Bool {
        activity == .playing && hearsMusic && isMusicPlaying && canSpread && !spreadsStereo && !isRealSurround
            && mutedSpeakers.isSuperset(of: [.left, .right])
    }
    /// What is heard now is simulated.
    var isSpreading: Bool { canSpread && spreadsStereo && !isRealSurround }

    /// Whether headphones that can tell should keep the speakers in place in the room.
    var tracksHead: Bool {
        didSet {
            guard tracksHead != oldValue else { return }
            settings.tracksHead = tracksHead
            // A fresh start also faces the room forwards again.
            if outputs.output?.mode == .spatial { restartOutput() }
        }
    }

    // MARK: Speakers

    func toggle(_ speaker: Speaker) { mutedSpeakers.formSymmetricDifference([speaker]) }
    func turnOnAllSpeakers() { mutedSpeakers = [] }

    private var areSurroundsAlone: Bool { mutedSpeakers.isSuperset(of: [.left, .right, .center]) }
    private var boostFactor: Float { Float(pow(10, boost / 20)) }

    /// Tests one speaker, or all of them in turn. The music waits and then carries on.
    func testSpeakers(_ speakers: [Speaker]) {
        guard let output = outputs.output else { return }
        let test = SpeakerTest(speakers, layout: output.mode.mixLayout)
        start(test, as: .testingSpeakers)
        guard activity == .testingSpeakers else { return }
        self.test = test
        testedSpeaker = test.current
    }

    func stopTest() {
        silence()
        followMusic()
    }

    // MARK: Output

    private func start(_ source: any SoundSource, as new: Activity) {
        silence()
        guard let output = outputs.output else {
            problem = "No speakers or headphones are connected."
            return
        }
        let isMusic = new == .playing
        do {
            playback = try services.devices.play(source, on: output, muted: isMusic ? mutedSpeakers : [], tracksHead: tracksHead,
                                                 boost: isMusic ? boostFactor : 1) { [weak self] in self?.recover() }
            activity = new
            problem = nil
            updating = Task { [weak self] in
                while !Task.isCancelled {
                    self?.update()
                    try? await Task.sleep(for: .seconds(1) / SpeakerMeter.updatesPerSecond)
                }
            }
        } catch {
            problem = "Couldn't play on \(output.device.name). \(error.localizedDescription)"
        }
    }

    /// Stops what is heard but keeps listening to Music.
    private func silence() {
        updating?.cancel()
        updating = nil
        playback?.stop()
        playback = nil
        spreader = nil
        test = nil
        testedSpeaker = nil
        meter.clearLevels()
        activity = .stopped
    }

    private func restartOutput() {
        switch activity {
        case .stopped, .connecting: break
        case .playing: listen()
        case .testingSpeakers: stopTest()  // it was made for the old output
        }
    }

    private func pauseBecauseLost(_ headphones: OutputDevice) {
        guard activity == .playing || activity == .testingSpeakers else { return }
        // Keeps the stream for now: letting go would let Music play out loud by itself.
        silence()
        guard stream != nil else { return }
        waitsForListener = true
        problem = "\(headphones.name) disconnected. Press Play to continue on another output."
        Task { await music.send(.pause) }
    }

    /// The device changed underneath us. Give it a moment to settle, then carry on.
    private func recover() {
        let interrupted = playback
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard let interrupted, playback === interrupted else { return }
            outputs.refresh()
            guard playback === interrupted, !interrupted.isRunning else { return }
            if activity == .playing { listen() } else { stopTest() }
        }
    }

    // MARK: The screen

    /// Brings what the screen shows up to date, 25 times a second.
    private func update() {
        guard let playback, let output = outputs.output else { return }
        updates += 1
        let speakers = output.mode.mixLayout.speakers
        meter.showPeaks(playback.takePeaks(), of: speakers)
        if services.route.isActive, updates % 3 == 0 { services.route.passOnVolume(to: output.device.id) }

        if let test {
            testedSpeaker = test.current
            if test.current == nil { stopTest() }
            return
        }
        meter.noteSound(on: playback.takeSounding(), of: speakers)
        // The spreader notices sooner that the next song is stereo.
        isRealSurround = stream?.buffer.isSurroundHeard == true && spreader?.hasOwnSurround != false
        hearsMusic = stream?.buffer.hasHeardSound ?? false
        let applied = (20 * log10(Double(playback.appliedBoost))).rounded()
        if applied != appliedBoost { appliedBoost = applied }
        if updates % SpeakerMeter.updatesPerSecond == 0 { checkStream() }
    }
}
