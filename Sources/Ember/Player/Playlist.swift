import AppKit
import Observation
import SurroundCore

/// The listener's own sound files: a list to choose from, and the one that is open.
///
/// It remembers the folder and the last song, and reads the folder again the next time.
@Observable
final class Playlist {
    struct Song: Identifiable, Equatable {
        let url: URL
        var title: String
        var artist: String?
        /// The speakers it was made for, such as "5.1". Known once the file was looked at.
        var channels: String?
        var duration: Double?
        /// Why it can't be played.
        var problem: String?

        var id: URL { url }

        init(_ url: URL) {
            self.url = url
            title = url.deletingPathExtension().lastPathComponent
        }
    }

    enum Repeating: String, CaseIterable { case off, all, one }

    private(set) var songs: [Song] = [] { didSet { if songs.map(\.id) != oldValue.map(\.id) { arrange() } } }
    /// The name of the folder, if it is just one.
    private(set) var name = ""
    private(set) var isReading = false

    /// The song that is open, playing or not.
    private(set) var current: SoundFile?
    private(set) var url: URL?
    private(set) var artwork: NSImage?
    private(set) var progress: MusicProgress?
    /// Whether the listener wants to hear it. A speaker test may be heard instead for a moment.
    var isPlaying = false
    /// What went wrong last, in words for the listener.
    private(set) var problem: String?

    var shuffles: Bool { didSet { settings.shuffles = shuffles; arrange() } }
    var repeating: Repeating { didSet { settings.repeating = repeating } }

    /// The songs in the order they play.
    private var order: [URL] = []
    /// The folders and files that the listener chose.
    private var sources: [URL] = []
    @ObservationIgnored private var restoring: Task<Void, Never>?
    /// Songs on the screen that weren't looked at yet.
    @ObservationIgnored private var unknown: [URL] = []
    @ObservationIgnored private var looking: Task<Void, Never>?
    private let files: any SoundFiles
    private let settings: Settings

    init(_ files: any SoundFiles, settings: Settings) {
        self.files = files
        self.settings = settings
        shuffles = settings.shuffles
        repeating = settings.repeating
    }

    // MARK: The list

    /// Brings back the list of the last time. The last song is open again, but doesn't play.
    func restore() async {
        let task = restoring ?? Task { await readSaved() }
        restoring = task
        await task.value
    }

    private func readSaved() async {
        guard let saved = settings.playlist else { return }
        let found = await read(saved.sources)
        songs = found.map(Song.init)
        sources = saved.sources
        name = saved.name
        if let song = saved.song, found.contains(song) { _ = await open(song) }
        problem = nil
    }

    /// Makes a new list of these files, and the sound files in these folders. If there are none,
    /// everything stays as it was. Returns the first song.
    func replace(with chosen: [URL]) async -> URL? {
        // Or the old list would come back over the new one.
        await restoring?.value
        problem = nil
        let found = await read(chosen)
        guard !Task.isCancelled else { return nil }
        guard let first = found.first else {
            problem = "There are no sound files to play here."
            return nil
        }
        closeSong()
        songs = found.map(Song.init)
        sources = chosen
        name = chosen.count == 1 && found != chosen ? chosen[0].lastPathComponent : ""
        save()
        return order.first ?? first
    }

    /// Adds to the end of the list. Returns the first of the songs, even if it was there before.
    func add(_ chosen: [URL]) async -> URL? {
        if songs.isEmpty { return await replace(with: chosen) }
        problem = nil
        let found = await read(chosen)
        guard !Task.isCancelled else { return nil }
        if found.isEmpty { problem = "There are no sound files to play here." }
        let known = Set(songs.map(\.id)), new = found.filter { !known.contains($0) }
        if !new.isEmpty {
            songs += new.map(Song.init)
            sources += chosen
            save()
        }
        return found.first
    }

    func remove(_ song: URL) {
        if song == url { closeSong() }
        songs.removeAll { $0.id == song }
        // From now on the list is its own, not what is in the folder.
        sources = songs.map(\.id)
        save()
    }

    func clear() {
        closeSong()
        songs = []
        sources = []
        name = ""
        problem = nil
        save()
    }

    private func read(_ chosen: [URL]) async -> [URL] {
        isReading = true
        defer { isReading = false }
        var seen = Set<URL>()
        return await files.soundFiles(in: chosen).filter { seen.insert($0).inserted }
    }

    private func arrange() {
        order = songs.map(\.id)
        guard shuffles else { return }
        order.shuffle()
        if let url, let place = order.firstIndex(of: url) { order.swapAt(0, place) }
    }

    private func save() {
        settings.playlist = songs.isEmpty ? nil : SavedPlaylist(name: name, sources: sources, song: url)
    }

    /// Looks up what a song is called, how long it is and how many channels it has. Called for the songs
    /// on the screen, so that a folder with thousands of them opens at once.
    func lookUp(_ song: Song) {
        guard song.duration == nil, song.problem == nil, !unknown.contains(song.id) else { return }
        unknown.append(song.id)
        guard looking == nil else { return }
        looking = Task {
            while !unknown.isEmpty {
                let url = unknown.removeFirst()
                do {
                    let details = try await files.details(of: url)
                    change(url) {
                        $0.title = details.title
                        $0.artist = details.artist
                        $0.channels = details.channels
                        $0.duration = details.duration
                    }
                } catch { change(url) { $0.problem = error.localizedDescription } }
            }
            looking = nil
        }
    }

    private func change(_ url: URL, _ edit: (inout Song) -> Void) {
        if let place = songs.firstIndex(where: { $0.id == url }) { edit(&songs[place]) }
    }

    // MARK: The song

    var hasNext: Bool { neighbor(of: url, by: 1) != nil }
    var hasPrevious: Bool { neighbor(of: url, by: -1) != nil }
    var first: URL? { order.first }

    private func neighbor(of song: URL?, by step: Int) -> URL? {
        guard let song, let place = order.firstIndex(of: song) else { return nil }
        if order.indices.contains(place + step) { return order[place + step] }
        return repeating == .all ? (step > 0 ? order.first : order.last) : nil
    }

    /// Opens a song. If it can't be played, tries those after it if `skips`, and otherwise leaves
    /// everything as it was. Returns whether one is open now.
    func open(_ song: URL, skips: Bool = false) async -> Bool {
        problem = nil
        return await open(song, step: skips ? 1 : nil)
    }

    /// Goes to the next or previous song, past those that can't be played.
    func move(by step: Int) async -> Bool {
        problem = nil
        guard let next = neighbor(of: url, by: step) else { return false }
        return await open(next, step: step)
    }

    private func open(_ song: URL, step: Int?) async -> Bool {
        var next: URL? = song, tries = 0
        while let song = next, tries < songs.count {
            tries += 1
            do {
                let file = try await files.open(song)
                guard !Task.isCancelled else { return false }
                url = song
                current = file
                artwork = file.artwork.flatMap(NSImage.init(data:))
                updateProgress()
                save()
                return true
            } catch {
                guard !Task.isCancelled else { return false }
                change(song) { $0.problem = error.localizedDescription }
                // The first one says most: it is what the listener asked for.
                problem = problem ?? error.localizedDescription
                next = step.flatMap { neighbor(of: song, by: $0) }
            }
        }
        return false
    }

    private func closeSong() {
        current = nil
        url = nil
        artwork = nil
        progress = nil
        isPlaying = false
    }

    func seek(to seconds: Double) {
        guard let current else { return }
        current.sound.seek(to: Int(max(0, seconds) * current.sound.sampleRate))
        updateProgress()
    }

    func updateProgress() {
        guard let sound = current?.sound else { return progress = nil }
        let new = MusicProgress(position: Double(sound.position) / sound.sampleRate, duration: Double(sound.frameCount) / sound.sampleRate)
        if new != progress { progress = new }
    }
}

/// What to remember of a playlist.
struct SavedPlaylist: Codable, Equatable {
    var name: String
    var sources: [URL]
    var song: URL?
}
