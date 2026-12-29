import Foundation

/// The packets of a DTS recording, and where each is in its file. A packet is a frame of ordinary DTS,
/// with the DTS-HD extension behind it if there is one.
///
/// DTS files have no table of contents, so this goes through the whole file once.
struct DTSPackets {
    let data: Data
    let places: [Range<Int>]

    /// How the same bits are written: 16 or 14 of them in every two bytes, either byte first.
    enum Packing: CaseIterable {
        case big16, little16, big14, little14

        var mark: [UInt8] {
            switch self {
            case .big16: [0x7F, 0xFE, 0x80, 0x01]
            case .little16: [0xFE, 0x7F, 0x01, 0x80]
            case .big14: [0x1F, 0xFF, 0xE8, 0x00]
            case .little14: [0xFF, 0x1F, 0x00, 0xE8]
            }
        }
        var is14: Bool { self == .big14 || self == .little14 }
        var isLittle: Bool { self == .little16 || self == .little14 }
    }

    private static let extensionMark: [UInt8] = [0x64, 0x58, 0x20, 0x25]

    /// `nil` if this isn't DTS.
    init?(_ url: URL) throws {
        try self.init(Data(contentsOf: url, options: .mappedIfSafe))
    }

    init?(_ data: Data) {
        self.data = data
        let found: [Range<Int>] = data.withUnsafeBytes { bytes in
            // The first packet is near the beginning, and another follows where it ends. A chance find isn't enough.
            let beginning = min(bytes.count, 1 << 16)
            var firsts = Packing.allCases.compactMap { packing in
                Self.first(packing.mark, in: bytes, 0..<beginning).map { (place: $0, packing: Packing?.some(packing)) }
            }
            // DTS Express has no ordinary DTS in it, only the extension.
            if let place = Self.first(Self.extensionMark, in: bytes, 0..<beginning) { firsts.append((place, nil)) }
            for first in firsts.sorted(by: { $0.place < $1.place }) {
                let places = Self.places(first.packing, in: bytes, from: first.place)
                if places.count >= 2 { return places }
            }
            return []
        }
        guard !found.isEmpty else { return nil }
        places = found
    }

    private static func places(_ packing: Packing?, in bytes: UnsafeRawBufferPointer, from start: Int) -> [Range<Int>] {
        let mark = packing?.mark ?? extensionMark
        var places: [Range<Int>] = [], place = start
        while place + 16 <= bytes.count {
            guard isMark(mark, at: place, in: bytes), let size = size(packing, at: place, in: bytes) else {
                // WAV files have empty space between packets, and damaged files something else.
                guard let next = first(mark, in: bytes, place + 1..<bytes.count) else { break }
                // Nothing for a long time at the very beginning means that the first find was chance.
                if places.count < 2, next - place > 1 << 16 { break }
                place = next
                continue
            }
            guard place + size <= bytes.count else { break }
            places.append(place..<place + size)
            place += size
        }
        return places
    }

    private static func size(_ packing: Packing?, at place: Int, in bytes: UnsafeRawBufferPointer) -> Int? {
        guard let packing else { return extensionSize(at: place, in: bytes) }
        // Bits 46 to 59 of the header are the size of the frame.
        let blocks = bits(39, 7, packing, at: place, in: bytes) + 1, core = bits(46, 14, packing, at: place, in: bytes) + 1
        guard blocks >= 6, core >= 96 else { return nil }
        if packing.is14 { return (core * 8 + 13) / 14 * 2 }
        let end = (core + 3) / 4 * 4
        if packing == .big16, let more = extensionSize(at: place + end, in: bytes) { return end + more }
        return core
    }

    private static func extensionSize(at place: Int, in bytes: UnsafeRawBufferPointer) -> Int? {
        guard place + 16 <= bytes.count, isMark(extensionMark, at: place, in: bytes) else { return nil }
        let isLong = bits(42, 1, .big16, at: place, in: bytes) == 1
        return bits(isLong ? 55 : 51, isLong ? 20 : 16, .big16, at: place, in: bytes) + 1
    }

    private static func bits(_ start: Int, _ count: Int, _ packing: Packing, at place: Int, in bytes: UnsafeRawBufferPointer) -> Int {
        let width = packing.is14 ? 14 : 16
        var value = 0
        for bit in start..<start + count {
            let word = place + bit / width * 2
            let high = Int(bytes[word + (packing.isLittle ? 1 : 0)]), low = Int(bytes[word + (packing.isLittle ? 0 : 1)])
            value = value << 1 | (high << 8 | low) >> (width - 1 - bit % width) & 1
        }
        return value
    }

    private static func isMark(_ mark: [UInt8], at place: Int, in bytes: UnsafeRawBufferPointer) -> Bool {
        place + 4 <= bytes.count && bytes[place] == mark[0] && bytes[place + 1] == mark[1] && bytes[place + 2] == mark[2] && bytes[place + 3] == mark[3]
    }

    private static func first(_ mark: [UInt8], in bytes: UnsafeRawBufferPointer, _ range: Range<Int>) -> Int? {
        range.first { isMark(mark, at: $0, in: bytes) }
    }
}
