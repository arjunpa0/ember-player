import SurroundCore

/// What the window says about the sound. It is always honest: stereo that is spread over more
/// speakers is called simulated, never surround.
extension Player {
    enum SoundKind: Hashable {
        case realSurround, simulatedSurround, stereo
        /// A file with sound of its own for more than left and right, such as "5.1" or "7.1".
        case surroundFile(String)

        var label: String {
            switch self {
            case .realSurround: "5.1 Atmos"
            case .surroundFile(let channels): channels
            case .simulatedSurround: "Simulated"
            case .stereo: "Stereo"
            }
        }

        /// For the menu bar, where there is little room.
        var shortLabel: String { self == .realSurround ? "5.1" : label }

        /// Every speaker has sound that was made for it.
        var isReal: Bool {
            switch self {
            case .realSurround, .surroundFile: true
            case .simulatedSurround, .stereo: false
            }
        }
    }

    /// A message that asks for the listener's attention.
    struct Notice: Equatable {
        let text: String
        var isWarning = true
        var remedy: Remedy?

        enum Remedy: String {
            case openMusic = "Open Music"
            case spreadStereo = "Spread Stereo"
        }
    }

    /// `nil` until music is heard, and it is certain what it is.
    var soundKind: SoundKind? {
        guard activity == .playing, hearsMusic, isSoundKnown else { return nil }
        if isRealSurround, let file { return .surroundFile(file.channels) }
        return isRealSurround ? .realSurround : isSpreading ? .simulatedSurround : .stereo
    }

    /// The whole story behind `soundKind`.
    var soundExplanation: String {
        guard let kind = soundKind, let output = outputs.output else { return "" }
        if let file { return explanation(of: file, as: kind, on: output) }
        switch kind {
        case .surroundFile: return ""
        case .realSurround:
            return output.explanation(for: .surround51, called: "The song's real Dolby Atmos mix from Apple Music, in 5.1")
                + ". When another app plays, the song changes to stereo, so that you hear both."
        case .simulatedSurround:
            return "Simulated surround from a stereo song\(output.manner). Dolby Atmos songs keep their real mix."
        case .stereo:
            let needs = wantsRealSurround && canGetRealSurround ? " Real surround needs a Dolby Atmos song." : ""
            return output.explanation(for: .stereo, called: "Stereo") + "." + needs
        }
    }

    private func explanation(of file: SoundFile, as kind: SoundKind, on output: ResolvedOutput) -> String {
        switch kind {
        case .realSurround, .surroundFile:
            output.explanation(for: file.sound.layout, called: "The file's own \(file.channels) sound (\(file.format))") + "."
        case .simulatedSurround: "Simulated surround from a \(file.channels.lowercased()) file\(output.manner)."
        case .stereo: output.explanation(for: .stereo, called: "\(file.channels) (\(file.format))") + "."
        }
    }

    /// Why only left and right are there, on an output that could play more.
    var stereoReason: String? {
        guard isPlainStereo, canSpread else { return nil }
        if let file { return "This file is only \(file.channels.lowercased())" }
        if makesWay { return "In stereo while another app plays" }
        if !canGetRealSurround { return "5.1 needs the surround output from Ember's installer" }
        if !wantsRealSurround { return "Real surround is off in the output settings" }
        return "Music sends this song without Dolby Atmos"
    }

    var title: String { usesFiles ? file?.title ?? "My Files" : music.track?.title ?? "Apple Music" }

    var subtitle: String {
        if let file { return file.artist ?? "\(file.format), \(file.channels)" }
        if usesFiles { return playlist.songs.isEmpty ? "Choose a folder with your songs" : "Choose a song in the playlist" }
        if isOpeningMusic { return "Opening Music…" }
        if activity == .connecting { return "Connecting to Music…" }
        if let artist = music.track?.artist { return artist }
        if music.track != nil { return "" }
        return "Choose a song in the Music app"
    }

    var notice: Notice? {
        if let problem { return Notice(text: problem) }
        if usesFiles { return needsSpreading ? stereoNotice : nil }
        if !services.music.isAvailable, music.isPlaying == nil, !music.isDenied, !isOpeningMusic {
            return Notice(text: "Music isn't open. Songs you play there are heard here.", isWarning: false, remedy: .openMusic)
        }
        if hearsNothing {
            return Notice(text: "Nothing is arriving from Music. If a song is playing, allow Ember in System Settings › Privacy & Security › Screen & System Audio Recording.")
        }
        if music.isDenied {
            return Notice(text: "To show and control the song here, allow Ember to control Music in System Settings › Privacy & Security › Automation.")
        }
        if makesWay, activity == .playing {
            return Notice(text: "Another app is playing, so this song is in stereo for now. Surround returns when the other app stops.", isWarning: false)
        }
        if needsSpreading { return stereoNotice }
        if hearsMusic, isSoundKnown, !isRealSurround, wantsRealSurround, canGetRealSurround, services.music.forcesHeadphoneMix {
            return Notice(text: "Music is sending a headphone mix. Set Music › Settings › Playback › Dolby Atmos to Automatic.")
        }
        return nil
    }

    private var stereoNotice: Notice {
        Notice(text: "This song is only stereo, and Left and Right are off. Turn them on, or spread the song over all speakers.",
               remedy: .spreadStereo)
    }

    func apply(_ remedy: Notice.Remedy) {
        switch remedy {
        case .openMusic: showMusicApp()
        case .spreadStereo: spreadsStereo = true
        }
    }
}

private extension ResolvedOutput {
    /// How this output plays all speakers of the room.
    var manner: String {
        switch mode {
        case .spatial: ", placed around you in 3D"
        case .mixdown: ", mixed for two speakers"
        case .speakers(let layout): ", on your \(layout.name) speakers"
        }
    }

    func explanation(for song: SpeakerLayout, called name: String) -> String {
        if song.hasSurrounds {
            if case .speakers(let layout) = mode, layout.channelCount < song.channelCount { return "\(name), mixed down to \(layout.name.lowercased())" }
            return name + manner
        }
        return switch mode {
        case .spatial: "\(name), played from the front in 3D"
        case .speakers(let layout) where layout.channelCount > song.channelCount: "\(name), played from the front speakers"
        case .mixdown, .speakers: "\(name), played as it is"
        }
    }
}
