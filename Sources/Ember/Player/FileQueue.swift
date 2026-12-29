import AppKit
import Observation
import SurroundCore

/// The listener's own sound files: the one that plays, and those before and after it.
@Observable
final class FileQueue {
    /// `nil` while the player follows the Music app.
    private(set) var current: SoundFile?
    private(set) var url: URL?
    private(set) var artwork: NSImage?
    private(set) var progress: MusicProgress?
    /// Whether the listener wants to hear it. A speaker test may be heard instead for a moment.
    var isPlaying = false
    /// What went wrong with the last files, in words for the listener.
    private(set) var problem: String?

    private var urls: [URL] = []
    private var place = 0
    private let files: any SoundFiles

    init(_ files: any SoundFiles) { self.files = files }

    var hasNext: Bool { place + 1 < urls.count }
    var hasPrevious: Bool { place > 0 }

    /// Opens the first of these files that can be played. Folders stand for the sound files in them.
    /// If there is none, everything stays as it was. Returns whether it worked.
    func open(_ chosen: [URL]) async -> Bool {
        problem = nil
        let found = await files.soundFiles(in: chosen)
        if found.isEmpty { problem = "There are no sound files to play here." }
        return await open(found, from: 0, step: 1)
    }

    /// Goes to the next or previous file, past those that can't be played.
    func move(by step: Int) async -> Bool {
        problem = nil
        return await open(urls, from: place + step, step: step)
    }

    private func open(_ list: [URL], from start: Int, step: Int) async -> Bool {
        var next = start
        while list.indices.contains(next) {
            do {
                let file = try await files.open(list[next])
                guard !Task.isCancelled else { return false }
                urls = list
                place = next
                url = list[next]
                current = file
                artwork = file.artwork.flatMap(NSImage.init(data:))
                updateProgress()
                return true
            } catch {
                guard !Task.isCancelled else { return false }
                // The first one says most: it is what the listener asked for.
                problem = problem ?? error.localizedDescription
                next += step
            }
        }
        return false
    }

    func close() {
        current = nil
        url = nil
        artwork = nil
        progress = nil
        problem = nil
        isPlaying = false
        urls = []
        place = 0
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
