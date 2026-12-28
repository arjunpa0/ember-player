// swift-tools-version:6.2
import PackageDescription

// Dependencies only point down this list. docs/ARCHITECTURE.md explains each part.
//
//   Ember             the app: the window, and the player that connects everything
//   AppleMusic        talks to the Music app
//   MacAudio          talks to the Mac's sound devices
//   SurroundEngine    works on the sound itself
//   SurroundCore      the rules: speakers, devices, what goes where
let package = Package(
    name: "Ember",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SurroundCore"),
        .target(name: "SurroundEngine", dependencies: ["SurroundCore"]),
        .target(name: "MacAudio", dependencies: ["SurroundEngine"]),
        .target(name: "AppleMusic", dependencies: ["SurroundCore"]),
        .executableTarget(
            name: "Ember", dependencies: ["AppleMusic", "MacAudio"],
            resources: [.copy("Design/Icons")],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "SurroundCoreTests", dependencies: ["SurroundCore"]),
        .testTarget(name: "SurroundEngineTests", dependencies: ["SurroundEngine"]),
        .testTarget(name: "MacAudioTests", dependencies: ["MacAudio"]),
        .testTarget(name: "AppleMusicTests", dependencies: ["AppleMusic"]),
        .testTarget(name: "EmberTests", dependencies: ["Ember"],
                    swiftSettings: [.defaultIsolation(MainActor.self)]),
    ],
    swiftLanguageModes: [.v6]
)
