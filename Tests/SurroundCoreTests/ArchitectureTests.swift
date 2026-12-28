import Foundation
import Testing

/// The core holds rules, not devices or screens: it may import Foundation and nothing else.
@Test func `SurroundCore imports only Foundation`() throws {
    let core = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/SurroundCore").standardizedFileURL
    let files = try FileManager.default.contentsOfDirectory(at: core, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "swift" }
    try #require(!files.isEmpty)
    for file in files {
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") where line.contains(/^\s*(\w+\s+|@\w+\s+)*import\s/) {
            #expect(line == "import Foundation", "\(file.lastPathComponent)")
        }
    }
}
