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
///
/// Or the listener chooses their own files, which `playlist` has:
///
///     file → spreader (stereo files only) → speakers
///
/// Only the listener changes this `source`. With their files, the Music app is left alone.
@Observable
final class Player {
    enum Source: String, CaseIterable { case appleMusic, files }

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
    let playlist: Playlist

    /// `nil` until the listener chose, the first time Ember is open.
    private(set) var source: Source? { didSet { settings.source = source } }
    var usesFiles: Bool { source == .files }
    /// The listener's file, if that is what they listen to.
    var file: SoundFile? { usesFiles ? playlist.current : nil }

    private(set) var activity = Activity.stopped
    /// Something went wrong, in words for the listener.
    private(set) var problem: String?
    /// Music says it is playing, but only silence arrives: usually a missing permission.
    private(set) var hearsNothing = false
    /// Some sound has arrived.
    private(set) var hearsMusic = false
    /// The music has sound of its own for more than left and right.
    private(set) var isRealSurround = false
    /// Whether that is certain yet. The surround channels may arrive a moment after left and right.
    private(set) var isSoundKnown = false
    /// The last song that was heard is only stereo. Kept during a pause.
    private var isSongStereo = false { didSet { if isSongStereo != oldValue { solo = nil; applyMutes() } } }
    /// How long nothing but left and right was heard, in updates.
    private var updatesInStereo = 0

    private(set) var meter = SpeakerMeter()
    private(set) var testedSpeaker: Speaker?
    /// Speakers the listener turned off. Stereo songs have a choice of their own, so that they are
    /// heard after a surround song that only played from the surround speakers.
    private var mutedInSurround: Set<Speaker> { didSet { settings.mutedInSurround = mutedInSurround; applyMutes() } }
    private var mutedInStereo: Set<Speaker> { didSet { settings.mutedInStereo = mutedInStereo; applyMutes() } }
    /// The speaker that plays alone, and what was off before that.
    private var solo: (speaker: Speaker, mutedBefore: Set<Speaker>)?

    /// Extra loudness in decibels, for when only quiet speakers are on.
    static let boostRange = 0.0...24.0
    var boost: Double {
        didSet {
            settings.boost = boost
            if activity == .playing { playback?.boost(by: boostFactor) }
        }
    }
    /// Less than `boost` when that would be much louder than the song itself.
    private(set) var appliedBoost = 0.0

    var isCompact: Bool { didSet { settings.isCompact = isCompact } }
    var showsPlaylist: Bool { didSet { settings.showsPlaylist = showsPlaylist } }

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
    private var opening: Task<Void, Never>?
    /// Letting go of Music, to play files.
    private var leaving: Task<Void, Never>?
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
        playlist = Playlist(services.files, settings: settings)
        source = settings.source
        wantsRealSurround = settings.wantsRealSurround
        spreadsStereo = settings.spreadsStereo
        tracksHead = settings.tracksHead
        boost = min(max(settings.boost, Self.boostRange.lowerBound), Self.boostRange.upperBound)
        mutedInSurround = settings.mutedInSurround
        mutedInStereo = settings.mutedInStereo
        isCompact = settings.isCompact
        showsPlaylist = settings.showsPlaylist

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

    /// Called when the app opens. Does nothing until the listener chose a source.
    func start() {
        Task {
            switch source {
            case .appleMusic: await followMusicApp()
            case .files: await prepareFiles()
            case nil: break
            }
        }
    }

    /// Changes where the music comes from. The other one pauses, and keeps its place.
    func use(_ new: Source) {
        guard new != source else { return }
        let old = source, wasMusicPlaying = isMusicPlaying
        source = new
        starting?.cancel()
        opening?.cancel()
        opening = nil
        leaving?.cancel()
        problem = nil
        waitsForListener = false
        playlist.isPlaying = false
        silence()
        switch new {
        case .files:
            leaving = Task {
                // Before letting go, or Music would play out loud by itself for a moment.
                if old == .appleMusic, wasMusicPlaying { await music.send(.pause) }
                guard !Task.isCancelled else { return }
                music.stop()
                endStream()
                pausedSince = nil
                leaving = nil
            }
            Task { await prepareFiles() }
        case .appleMusic:
            forgetSound()
            Task { await followMusicApp() }
        }
    }

    /// Opens Music if needed, and follows it from now on.
    private func followMusicApp() async {
        if !services.music.isAvailable { await openMusic(inFront: false) }
        if source == .appleMusic { music.start() }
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

    /// Plays or pauses the file, or the song in the Music app, and nothing else.
    func playOrPause() {
        starting?.cancel()
        if usesFiles {
            if playlist.isPlaying { pauseFile() } else if playlist.current != nil { resumeFile() } else if let first = playlist.first { play(first, skips: true) }
            return
        }
        guard source != nil else { return }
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
        guard source == .appleMusic else { return }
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
        play(stream.buffer, maySpread: true)
        guard activity == .playing else {
            waitsForListener = true
            return endStream()
        }
        if let output = outputs.output { services.route.passOnVolume(to: output.device.id) }
    }

    private func play(_ sound: any SoundSource, maySpread: Bool) {
        var source = sound
        var spreader: SurroundSpreader?
        if maySpread, canSpread, let mode = outputs.output?.mode {
            let new = SurroundSpreader(source, hasSubwoofer: mode != .mixdown && mode.mixLayout.contains(.subwoofer), isEnabled: spreadsStereo)
            new.clearsSurrounds = areSurroundsAlone
            source = new
            spreader = new
        }
        start(source, as: .playing)
        if activity == .playing { self.spreader = spreader }
    }

    private func endStream() {
        connecting?.cancel()
        connecting = nil
        stream?.stop()
        stream = nil
        services.route.end()
        forgetSound()
    }

    private func forgetSound() {
        hearsNothing = false
        hearsMusic = false
        isRealSurround = false
        isSoundKnown = false
        updatesInStereo = 0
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

    // MARK: Files

    /// Adds these files, and the sound files in these folders, to the playlist, or makes a new one of
    /// them. Then plays the first.
    func open(_ urls: [URL], replacing: Bool = false) {
        use(.files)
        opening?.cancel()
        opening = Task {
            if !replacing { await playlist.restore() }
            let first = replacing ? await playlist.replace(with: urls) : await playlist.add(urls)
            guard !Task.isCancelled else { return }
            if let first { await openAndPlay(first, skips: true) } else {
                opening = nil
                problem = playlist.problem
            }
        }
    }

    /// Plays a song of the playlist.
    func play(_ song: URL, skips: Bool = false) {
        opening?.cancel()
        opening = Task { await openAndPlay(song, skips: skips) }
    }

    private func openAndPlay(_ song: URL, skips: Bool) async {
        await leaving?.value
        let isOpen = await playlist.open(song, skips: skips)
        guard !Task.isCancelled else { return }
        opening = nil
        if isOpen { playFile() } else { problem = playlist.problem }
    }

    private func resumeFile() {
        guard let leaving else { return playFile() }
        opening?.cancel()
        opening = Task {
            await leaving.value
            guard !Task.isCancelled else { return }
            opening = nil
            playFile()
        }
    }

    /// The playlist as it was the last time, without a sound.
    private func prepareFiles() async {
        await playlist.restore()
        showKindOfFile()
    }

    /// Before it plays, so that the right speakers are on the screen.
    private func showKindOfFile() { if activity == .stopped, let file { isSongStereo = file.sound.layout == .stereo } }

    func remove(_ song: URL) {
        if song == playlist.url { pauseFile() }
        playlist.remove(song)
    }

    func clearPlaylist() {
        opening?.cancel()
        opening = nil
        pauseFile()
        problem = nil
        playlist.clear()
    }

    private func playFile() {
        guard let sound = file?.sound else { return }
        if sound.isFinished { playlist.seek(to: 0) }
        isSoundKnown = true
        hearsMusic = true
        isRealSurround = sound.layout != .stereo
        isSongStereo = !isRealSurround
        play(sound, maySpread: isSongStereo)
        playlist.isPlaying = activity == .playing
        if playlist.isPlaying { problem = playlist.problem }
    }

    private func pauseFile() {
        playlist.isPlaying = false
        silence()
    }

    private func moveFile(by step: Int) {
        opening?.cancel()
        opening = Task {
            let isOpen = await playlist.move(by: step)
            guard !Task.isCancelled else { return }
            opening = nil
            if isOpen { playFile() } else if let problem = playlist.problem { self.problem = problem }
        }
    }

    private func updateFile(_ sound: any SeekableSound) {
        guard opening == nil else { return }
        if updates % 5 == 0 { playlist.updateProgress() }
        guard sound.isFinished else { return }
        if playlist.repeating == .one, !sound.hasFailed { return playFile() }
        if playlist.hasNext { return moveFile(by: 1) }
        pauseFile()
        playlist.seek(to: 0)
        if sound.hasFailed { problem = "The rest of this file is damaged, so it ended early." }
    }

    // MARK: What the buttons do, for a file or for Music

    var isPlaying: Bool { usesFiles ? playlist.isPlaying : isMusicPlaying }
    var progress: MusicProgress? { usesFiles ? playlist.progress : music.progress }
    var artwork: NSImage? { usesFiles ? playlist.artwork : music.artwork }
    var canGoToNext: Bool { usesFiles ? playlist.hasNext : music.isPlaying != nil }
    var canGoToPrevious: Bool { usesFiles ? file != nil : music.isPlaying != nil }
    var canPlay: Bool { !usesFiles || playlist.first != nil }

    func goToNext() {
        if usesFiles { if playlist.hasNext { moveFile(by: 1) } } else { Task { await music.send(.nextTrack) } }
    }

    /// Back to the beginning first, as in the Music app.
    func goToPrevious() {
        if !usesFiles {
            Task { await music.send(.previousTrack) }
        } else if (playlist.progress?.position ?? 0) > 3 || !playlist.hasPrevious {
            playlist.seek(to: 0)
        } else {
            moveFile(by: -1)
        }
    }

    func seek(to seconds: Double) { if usesFiles { playlist.seek(to: seconds) } else { music.seek(to: seconds) } }
    func skip(by seconds: Double) { seek(to: (progress?.position ?? 0) + seconds) }

    /// The Music app, or the file in the Finder.
    func showSource() {
        if !usesFiles { showMusicApp() } else if let url = playlist.url { showInFinder(url) }
    }

    func showInFinder(_ song: URL) { NSWorkspace.shared.activateFileViewerSelecting([song]) }

    // MARK: Surround

    /// Real surround needs the silent output, and takes over the Mac's output while it plays.
    var canGetRealSurround: Bool { outputs.hasLoopback }

    var wantsRealSurround: Bool {
        didSet {
            settings.wantsRealSurround = wantsRealSurround
            guard !usesFiles, activity == .playing || activity == .connecting else { return }
            silence()
            listen()
        }
    }

    /// Plays stereo songs from all speakers. Songs with real surround sound are left alone.
    var spreadsStereo: Bool {
        didSet {
            settings.spreadsStereo = spreadsStereo
            spreader?.isEnabled = spreadsStereo
            applyMutes()
        }
    }

    /// The output has speakers to spread to.
    var canSpread: Bool { outputs.output?.mode.mixLayout.hasSurrounds ?? false }
    /// The song is only stereo, and nothing spreads it: left and right are all there is.
    var isPlainStereo: Bool { isSongStereo && !(canSpread && spreadsStereo) }
    /// Left and right are off, and a stereo song has nothing else.
    var needsSpreading: Bool {
        activity == .playing && hearsMusic && isPlaying && canSpread && isPlainStereo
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

    /// The speakers to show: all that the output has, or only left and right for a stereo song.
    var speakers: [Speaker] {
        let all = outputs.output?.mode.mixLayout.speakers ?? []
        return isPlainStereo && activity != .testingSpeakers ? all.filter { $0 == .left || $0 == .right } : all
    }

    /// The speakers that are off now. A speaker test still plays on them.
    var mutedSpeakers: Set<Speaker> { isPlainStereo ? mutedInStereo : mutedInSurround }

    func toggle(_ speaker: Speaker) {
        if isPlainStereo { mutedInStereo.formSymmetricDifference([speaker]) } else { mutedInSurround.formSymmetricDifference([speaker]) }
    }
    func turnOnAllSpeakers() { solo = nil; mute([]) }

    /// Plays one speaker alone. The second time, everything is as it was before.
    func solo(_ speaker: Speaker) {
        if isAlone(speaker) {
            let before = solo?.speaker == speaker ? solo?.mutedBefore : nil
            solo = nil
            mute(before ?? [])
        } else {
            // From one speaker alone to the next, the way back stays the same.
            let before = solo.flatMap { isAlone($0.speaker) ? $0.mutedBefore : nil }
            solo = (speaker, before ?? mutedSpeakers)
            mute(Set(speakers).subtracting([speaker]))
        }
    }

    private func isAlone(_ speaker: Speaker) -> Bool {
        speakers.allSatisfy { mutedSpeakers.contains($0) == ($0 != speaker) }
    }

    /// Ways to listen, for those who don't want to think in speakers.
    enum Listening: String, CaseIterable {
        case all = "All", voices = "Voices", echoes = "Echoes"

        func includes(_ speaker: Speaker) -> Bool {
            switch self {
            case .all: true
            case .voices: speaker == .center
            case .echoes: [.surroundLeft, .surroundRight, .rearLeft, .rearRight].contains(speaker)
            }
        }
    }

    /// Voices and echoes have speakers of their own.
    var canChooseListening: Bool { Listening.allCases.allSatisfy { speakers.contains(where: $0.includes) } }

    /// `nil` when the listener made a choice of their own.
    var listening: Listening? {
        get { Listening.allCases.first { way in speakers.allSatisfy { way.includes($0) != mutedSpeakers.contains($0) } } }
        set { if let newValue { solo = nil; mute(Set(speakers.filter { !newValue.includes($0) })) } }
    }

    private func mute(_ speakers: Set<Speaker>) { if isPlainStereo { mutedInStereo = speakers } else { mutedInSurround = speakers } }

    private func applyMutes() {
        if activity == .playing { playback?.mute(mutedSpeakers) }
        spreader?.clearsSurrounds = areSurroundsAlone
    }

    private var areSurroundsAlone: Bool { mutedInSurround.isSuperset(of: [.left, .right, .center]) }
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
        if playlist.isPlaying { playFile() } else { followMusic() }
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
        case .playing: playAgain()
        case .testingSpeakers: stopTest()  // it was made for the old output
        }
    }

    /// The same sound, on the output as it is now.
    private func playAgain() { if usesFiles { playFile() } else { listen() } }

    private func pauseBecauseLost(_ headphones: OutputDevice) {
        guard activity == .playing || activity == .testingSpeakers else { return }
        // Keeps the stream for now: letting go would let Music play out loud by itself.
        silence()
        guard stream != nil || playlist.isPlaying else { return }
        problem = "\(headphones.name) disconnected. Press Play to continue on another output."
        if usesFiles { return playlist.isPlaying = false }
        waitsForListener = true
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
            if activity == .playing { playAgain() } else { stopTest() }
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
        if !usesFiles {
            hearsMusic = stream?.buffer.hasHeardSound ?? false
            noteKindOfSong()
        }
        let applied = (20 * log10(Double(playback.appliedBoost))).rounded()
        if applied != appliedBoost { appliedBoost = applied }
        if let sound = file?.sound {
            updateFile(sound)
        } else if !usesFiles, updates % SpeakerMeter.updatesPerSecond == 0 {
            checkStream()
        }
    }

    /// Surround counts at once. Stereo has to last a moment, or a surround song that begins with
    /// left and right would switch the speakers back and forth.
    private func noteKindOfSong() {
        guard let stream, hearsMusic else { return }
        // The spreader notices sooner that the next song is stereo.
        if stream.buffer.isSurroundHeard, spreader?.hasOwnSurround != false {
            updatesInStereo = 0
            isRealSurround = true
            isSongStereo = false
            isSoundKnown = true
        } else if isMusicPlaying {
            updatesInStereo += 1
            guard !stream.isSurround || updatesInStereo > SpeakerMeter.updatesPerSecond / 2 else { return }
            isRealSurround = false
            isSongStereo = true
            isSoundKnown = true
        }
    }
}
