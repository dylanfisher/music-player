// swift-tools-version: 6.2

import PackageDescription

// Every target lives at Sources/<Tier>/<Name>; scripts/arch.swift reads the tier from that path
// and enforces the dependency direction in docs/map.md.
let strictSwift: [SwiftSetting] = [.treatAllWarnings(as: .error)]
let strictC: [CSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "MusicPlayer",
    // The 2015 MacBook Pro tops out at macOS 12.
    platforms: [.macOS(.v12)],
    targets: [
        .target(
            name: "RingBuffer",
            path: "Sources/Primitives/RingBuffer",
            cSettings: strictC
        ),
        .target(
            name: "CacheFolder",
            path: "Sources/Primitives/CacheFolder",
            swiftSettings: strictSwift
        ),
        .target(
            name: "DisplayText",
            path: "Sources/Primitives/DisplayText",
            swiftSettings: strictSwift
        ),
        .target(
            name: "FuzzyMatch",
            path: "Sources/Primitives/FuzzyMatch",
            swiftSettings: strictSwift
        ),
        .target(
            name: "KeyChord",
            path: "Sources/Primitives/KeyChord",
            swiftSettings: strictSwift
        ),
        .target(
            name: "LocalSocket",
            path: "Sources/Primitives/LocalSocket",
            swiftSettings: strictSwift
        ),
        .target(
            name: "LocalNetwork",
            path: "Sources/Primitives/LocalNetwork",
            swiftSettings: strictSwift
        ),
        .target(
            name: "HTTPSClient",
            path: "Sources/Primitives/HTTPSClient",
            swiftSettings: strictSwift
        ),
        .target(
            name: "WindowPlacement",
            path: "Sources/Primitives/WindowPlacement",
            swiftSettings: strictSwift
        ),
        .target(
            name: "CommandLineErrors",
            path: "Sources/Primitives/CommandLineErrors",
            swiftSettings: strictSwift
        ),
        .target(
            name: "StrictKeys",
            path: "Sources/Primitives/StrictKeys",
            swiftSettings: strictSwift
        ),
        .target(
            name: "SQLite",
            path: "Sources/Primitives/SQLite",
            swiftSettings: strictSwift,
            // The system library, through the SDK's SQLite3 module.
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .target(
            name: "HALRender",
            dependencies: ["RingBuffer"],
            path: "Sources/Core/HALRender",
            cSettings: strictC
        ),
        .target(
            name: "Log",
            path: "Sources/Core/Log",
            swiftSettings: strictSwift
        ),
        .target(
            name: "HALOutput",
            dependencies: [
                "DisplayText", "HALRender", "Log", "Metadata", "Playback", "RingBuffer",
                "StrictKeys",
            ],
            path: "Sources/Core/HALOutput",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Playback",
            dependencies: ["DisplayText", "Log", "Metadata"],
            path: "Sources/Core/Playback",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Metadata",
            dependencies: ["DisplayText"],
            path: "Sources/Core/Metadata",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Library",
            dependencies: [
                "DisplayText", "Log", "Metadata", "Recommender", "Settings", "SQLite", "StrictKeys",
            ],
            path: "Sources/Core/Library",
            swiftSettings: strictSwift
        ),
        .target(
            name: "TagWriter",
            dependencies: ["Log", "Metadata"],
            path: "Sources/Core/TagWriter",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Artwork",
            dependencies: ["CacheFolder", "Log", "Metadata"],
            path: "Sources/Core/Artwork",
            swiftSettings: strictSwift
        ),
        .target(
            name: "UPnP",
            dependencies: ["DisplayText", "LocalNetwork"],
            path: "Sources/Core/UPnP",
            swiftSettings: strictSwift
        ),
        .target(
            name: "SleepAssertion",
            dependencies: ["Log"],
            path: "Sources/Core/SleepAssertion",
            swiftSettings: strictSwift
        ),
        .target(
            name: "UPnPOutput",
            dependencies: [
                "LocalNetwork", "Log", "Metadata", "Playback", "SleepAssertion", "UPnP",
            ],
            path: "Sources/Core/UPnPOutput",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Receiver",
            dependencies: ["LocalNetwork", "Log", "UPnP"],
            path: "Sources/Core/Receiver",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Remote",
            dependencies: [
                "Artwork", "CacheFolder", "Commands", "DisplayText", "Library", "LocalNetwork",
                "Metadata", "Playback", "Receiver", "Scripting", "Settings", "StrictKeys",
            ],
            path: "Sources/Core/Remote",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Recommender",
            dependencies: ["DisplayText", "LocalNetwork", "Settings", "StrictKeys"],
            path: "Sources/Core/Recommender",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Settings",
            dependencies: [
                "KeyChord", "LocalNetwork", "Log", "Metadata", "Playback", "StrictKeys",
                "TagWriter",
            ],
            path: "Sources/Core/Settings",
            swiftSettings: strictSwift
        ),
        .target(
            name: "BarView",
            dependencies: ["DisplayText", "Library", "Settings"],
            path: "Sources/Core/BarView",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Analysis",
            dependencies: [
                "CacheFolder", "DisplayText", "HALOutput", "Library", "Log", "Metadata", "Playback",
                "Settings", "StrictKeys",
            ],
            path: "Sources/Core/Analysis",
            swiftSettings: strictSwift
        ),
        // The visualizer's director and everything it decides, with no Metal and no AppKit, so
        // its tests take no GPU lock (ADR 0272).
        .target(
            name: "Choreography",
            dependencies: ["Analysis", "Log", "Playback"],
            path: "Sources/Core/Choreography",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Discogs",
            dependencies: [
                "Artwork", "CacheFolder", "DisplayText", "HTTPSClient", "Library", "Log",
                "Metadata",
                "Recommender", "SQLite", "Settings", "TagWriter",
            ],
            path: "Sources/Core/Discogs",
            swiftSettings: strictSwift,
            // The system library, which the SDK's zlib module declares.
            linkerSettings: [.linkedLibrary("z")]
        ),
        .target(
            name: "Snapshot",
            dependencies: ["Library", "Log", "Settings", "SQLite"],
            path: "Sources/Core/Snapshot",
            swiftSettings: strictSwift,
            // The system library, which the SDK's zlib module declares.
            linkerSettings: [.linkedLibrary("z")]
        ),
        .target(
            name: "Commands",
            dependencies: ["DisplayText", "KeyChord", "Log", "Receiver", "Settings"],
            path: "Sources/Core/Commands",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Scripting",
            dependencies: [
                "CommandLineErrors", "Commands", "DisplayText", "LocalSocket", "Playback",
                "Settings",
                "StrictKeys",
            ],
            path: "Sources/Core/Scripting",
            swiftSettings: strictSwift
        ),
        .target(
            name: "LibraryBrowser",
            dependencies: [
                "Analysis", "Artwork", "BarView", "Commands", "DisplayText", "KeyChord", "Library",
                "Log", "Metadata", "Playback", "Recommender", "Settings", "StrictKeys",
                "WindowPlacement",
            ],
            path: "Sources/Features/LibraryBrowser",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Palette",
            dependencies: ["DisplayText", "FuzzyMatch", "KeyChord", "Log", "Settings"],
            path: "Sources/Features/Palette",
            swiftSettings: strictSwift
        ),
        .target(
            name: "PlaylistEditor",
            dependencies: ["DisplayText", "Library"],
            path: "Sources/Features/PlaylistEditor",
            swiftSettings: strictSwift
        ),
        .target(
            name: "TagEditor",
            dependencies: [
                "Artwork", "BarView", "Commands", "Discogs", "DisplayText", "Library", "Log",
                "Metadata", "Settings", "TagWriter", "WindowPlacement",
            ],
            path: "Sources/Features/TagEditor",
            swiftSettings: strictSwift
        ),
        .target(
            name: "DiscogsTagger",
            dependencies: [
                "Discogs", "DisplayText", "Library", "Log", "Metadata", "Recommender", "Settings",
                "TagWriter", "WindowPlacement",
            ],
            path: "Sources/Features/DiscogsTagger",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Recommendations",
            dependencies: [
                "Commands", "Discogs", "DisplayText", "Library", "Recommender", "Settings",
                "WindowPlacement",
            ],
            path: "Sources/Features/Recommendations",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Downloads",
            dependencies: [
                "Analysis", "Commands", "Discogs", "DisplayText", "Library", "Log", "Metadata",
                "Recommender", "Settings", "TagWriter", "WindowPlacement",
            ],
            path: "Sources/Features/Downloads",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Spectrum",
            dependencies: ["Analysis", "DisplayText", "Library", "WindowPlacement"],
            path: "Sources/Features/Spectrum",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Visualizer",
            dependencies: [
                "Analysis", "Choreography", "Log", "Playback", "Settings", "SleepAssertion",
                "WindowPlacement",
            ],
            path: "Sources/Features/Visualizer",
            swiftSettings: strictSwift
        ),
        .target(
            name: "SettingsWindow",
            dependencies: [
                "Commands", "Discogs", "DisplayText", "KeyChord", "Log", "Metadata", "Remote",
                "Settings", "WindowPlacement",
            ],
            path: "Sources/Features/SettingsWindow",
            swiftSettings: strictSwift
        ),
        .target(
            name: "NowPlaying",
            dependencies: [
                "Artwork", "BarView", "Commands", "DisplayText", "Library", "Log", "Metadata",
                "Playback", "Settings", "WindowPlacement",
            ],
            path: "Sources/Features/NowPlaying",
            swiftSettings: strictSwift
        ),
        .target(
            name: "QueueView",
            dependencies: ["Commands", "DisplayText", "KeyChord", "Library", "Log", "Playback"],
            path: "Sources/Features/QueueView",
            swiftSettings: strictSwift
        ),
        .executableTarget(
            name: "MusicPlayer",
            dependencies: [
                "Analysis", "Artwork", "Choreography", "CommandLineErrors", "Commands", "Discogs",
                "DiscogsTagger", "DisplayText",
                "Downloads", "HALOutput", "KeyChord", "Library",
                "LibraryBrowser", "LocalNetwork", "LocalSocket", "Log", "Metadata", "NowPlaying",
                "Playback", "PlaylistEditor", "QueueView", "Palette", "Receiver", "Recommendations",
                "Recommender", "Remote",
                "Scripting", "SQLite", "Settings", "SettingsWindow", "Snapshot", "Spectrum",
                "TagEditor", "TagWriter", "UPnP", "UPnPOutput", "Visualizer", "WindowPlacement",
            ],
            path: "Sources/App/MusicPlayer",
            swiftSettings: strictSwift
        ),
        // The `music-player` command line, which scripts/bundle puts beside the app.
        .executableTarget(
            name: "ScriptTool",
            dependencies: ["Commands", "DisplayText", "LocalSocket", "Scripting", "Settings"],
            path: "Sources/App/ScriptTool",
            swiftSettings: strictSwift
        ),
        // `Testing` isn't in a built app or a tool: only test targets depend on this.
        .target(
            name: "TestSupport",
            path: "Sources/Tools/TestSupport",
            swiftSettings: strictSwift
        ),
        .target(
            name: "Fixtures",
            dependencies: [
                "HALOutput", "HALRender", "Library", "LocalNetwork", "Log", "Metadata",
                "SleepAssertion",
            ],
            path: "Sources/Tools/Fixtures",
            swiftSettings: strictSwift,
            // Gzip for the Discogs dump fixtures.
            linkerSettings: [.linkedLibrary("z")]
        ),
        .executableTarget(
            name: "GenerateFixtures",
            dependencies: ["CommandLineErrors", "Fixtures"],
            path: "Sources/Tools/GenerateFixtures",
            swiftSettings: strictSwift
        ),
        .executableTarget(
            name: "TagCorpus",
            dependencies: [
                "CommandLineErrors", "Discogs", "Fixtures", "Library", "Metadata", "Settings",
                "TagWriter",
            ],
            path: "Sources/Tools/TagCorpus",
            swiftSettings: strictSwift
        ),
        .executableTarget(
            name: "DiscogsImport",
            dependencies: ["CommandLineErrors", "Discogs", "Library", "Settings"],
            path: "Sources/Tools/DiscogsImport",
            swiftSettings: strictSwift
        ),
        .executableTarget(
            name: "FailureDrill",
            dependencies: [
                "CommandLineErrors", "Fixtures", "Library", "Log", "SQLite", "Settings",
                "TagWriter",
            ],
            path: "Sources/Tools/FailureDrill",
            swiftSettings: strictSwift
        ),
        // Seeds the visualizer's keeps from the owner's liked snapshots (ADR 0447).
        .executableTarget(
            name: "VisualizerKeeps",
            dependencies: ["Choreography", "CommandLineErrors"],
            path: "Sources/Tools/VisualizerKeeps",
            swiftSettings: strictSwift
        ),
        // The visualizer's corpus: its copies, cached features, timeline runs and scorecard,
        // which the corpus tests and the real-track runs share (ADR 0273).
        .target(
            name: "VisualizerCorpus",
            dependencies: ["Analysis", "Choreography", "HALOutput", "Metadata", "Settings"],
            path: "Sources/Tools/VisualizerCorpus",
            swiftSettings: strictSwift
        ),
        .target(
            name: "FuzzCoverage",
            path: "Sources/Tools/FuzzCoverage",
            cSettings: strictC
        ),
        .executableTarget(
            name: "Fuzz",
            dependencies: [
                "CommandLineErrors", "Discogs", "Fixtures", "FuzzCoverage", "HALOutput", "Library",
                "LocalNetwork",
                "Log", "Metadata", "Receiver", "Recommender", "SQLite", "Settings", "TagWriter",
                "UPnP",
            ],
            path: "Sources/Tools/Fuzz",
            swiftSettings: strictSwift
        ),
        .executableTarget(
            name: "Bench",
            dependencies: [
                "Analysis", "Artwork", "Commands", "Discogs", "DiscogsTagger", "DisplayText",
                "Fixtures", "HALOutput", "HTTPSClient",
                "Library",
                "LibraryBrowser",
                "LocalNetwork", "Metadata", "Palette", "Playback", "QueueView", "Recommender",
                "Remote", "SQLite", "Settings",
                "TagEditor",
                "TagWriter",
            ],
            path: "Sources/Tools/Bench",
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "AnalysisTests",
            dependencies: [
                "Analysis", "Fixtures", "HALOutput", "Library", "Metadata", "Playback", "Settings",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "AnalysisTimingTests",
            dependencies: ["Analysis", "Fixtures", "Library", "Metadata", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "AnalysisTrackerTests",
            dependencies: ["Analysis", "Fixtures"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "ArtworkTests",
            dependencies: ["Artwork", "Metadata"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "BenchTests",
            dependencies: ["Bench"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "ChoreographyTests",
            dependencies: ["Analysis", "Choreography", "Playback", "TestSupport"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "CommandsTests",
            dependencies: ["Commands", "KeyChord", "Receiver", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "DiscogsTests",
            dependencies: [
                // DiscogsImport, built for the tests that kill it partway through an import.
                "Discogs", "DiscogsImport", "Fixtures", "HTTPSClient", "Library", "Metadata",
                "Recommender",
                "SQLite", "Settings", "TagWriter",
            ],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "DiscogsTaggerTests",
            dependencies: [
                "Discogs", "DiscogsTagger", "Fixtures", "Library", "Metadata", "Recommender",
                "Settings", "TagWriter",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "DownloadsTests",
            dependencies: [
                "Analysis", "Discogs", "Downloads", "Fixtures", "Library", "LocalNetwork",
                "Recommender",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "RecommendationsTests",
            dependencies: ["Fixtures", "Recommendations", "Recommender", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "DisplayTextTests",
            dependencies: ["DisplayText"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "FailureDrillTests",
            dependencies: ["FailureDrill"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "FixturesTests",
            dependencies: ["Fixtures"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "FuzzTests",
            dependencies: ["Fixtures", "Fuzz", "FuzzCoverage"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "HALOutputTests",
            dependencies: ["Fixtures", "HALOutput", "HALRender", "Log", "Playback"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "HALRenderTests",
            dependencies: ["HALRender", "RingBuffer"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "FuzzyMatchTests",
            dependencies: ["FuzzyMatch"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "WindowPlacementTests",
            dependencies: ["WindowPlacement"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "KeyChordTests",
            dependencies: ["KeyChord"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "LibraryTests",
            dependencies: [
                "Fixtures", "Library", "Metadata", "Recommender", "Settings", "SQLite", "TagWriter",
            ],
            exclude: ["Crashes"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "LibraryBrowserTests",
            dependencies: [
                "Analysis", "Artwork", "Commands", "DisplayText", "Fixtures", "KeyChord", "Library",
                "LibraryBrowser",
                "Metadata", "Playback", "Recommender", "SQLite", "Settings",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "CacheFolderTests",
            dependencies: ["CacheFolder"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "HTTPSClientTests",
            dependencies: ["HTTPSClient"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "LocalSocketTests",
            dependencies: ["LocalSocket"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "LocalNetworkTests",
            dependencies: ["Fixtures", "LocalNetwork"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "LogTests",
            dependencies: ["Log"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "MetadataTests",
            dependencies: ["Fixtures", "Metadata"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "MusicPlayerTests",
            dependencies: [
                "Artwork", "Choreography", "Commands", "Fixtures", "Library", "LibraryBrowser",
                "LocalNetwork", "Metadata", "MusicPlayer", "NowPlaying", "Playback", "QueueView",
                "Settings", "SettingsWindow",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "NowPlayingTests",
            dependencies: [
                "Artwork", "BarView", "Commands", "Fixtures", "HALOutput", "Library", "Metadata",
                "NowPlaying", "Playback", "Settings",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "PaletteTests",
            dependencies: ["Fixtures", "FuzzyMatch", "KeyChord", "Palette", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "PlaylistEditorTests",
            dependencies: ["Library", "PlaylistEditor", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "PlaybackTests",
            dependencies: ["Fixtures", "Playback"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "QueueViewTests",
            dependencies: ["Commands", "DisplayText", "Library", "Playback", "QueueView"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "ScriptingTests",
            dependencies: ["Commands", "LocalSocket", "Playback", "Scripting", "Settings"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SpectrumTests",
            dependencies: ["Analysis", "Library", "Spectrum"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "VisualizerTests",
            dependencies: [
                "Analysis", "Choreography", "Fixtures", "HALOutput", "Metadata", "Playback",
                "Settings", "SleepAssertion", "TestSupport", "Visualizer", "VisualizerCorpus",
            ],
            // The performance lane's baseline, read and written by its path, not bundled.
            exclude: ["Fixtures"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "VisualizerCorpusTests",
            dependencies: [
                "Analysis", "Choreography", "Fixtures", "TestSupport", "VisualizerCorpus",
            ],
            // The manifest and the baseline, read and written by their paths, not bundled.
            exclude: ["Fixtures"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "TestSupportTests",
            dependencies: ["TestSupport"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SleepAssertionTests",
            dependencies: ["Fixtures", "SleepAssertion"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "UPnPTests",
            dependencies: ["Fixtures", "LocalNetwork", "UPnP"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "UPnPOutputTests",
            dependencies: [
                "Fixtures", "LocalNetwork", "Playback", "SleepAssertion", "UPnP", "UPnPOutput",
            ],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SettingsTests",
            dependencies: ["LocalNetwork", "Metadata", "Settings", "TagWriter"],
            exclude: ["Crashes"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SettingsWindowTests",
            dependencies: [
                "Commands", "Discogs", "Fixtures", "KeyChord", "Remote", "Settings",
                "SettingsWindow", "WindowPlacement",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "TagCorpusTests",
            dependencies: ["TagCorpus"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "TagEditorTests",
            dependencies: [
                "BarView", "Commands", "Discogs", "DisplayText", "Fixtures", "Metadata",
                "TagEditor", "TagWriter", "WindowPlacement",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "TagWriterTests",
            dependencies: ["Fixtures", "Metadata", "TagWriter"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SnapshotTests",
            dependencies: ["Fixtures", "Library", "Settings", "Snapshot", "SQLite"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "StrictKeysTests",
            dependencies: ["StrictKeys"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "SQLiteTests",
            dependencies: ["SQLite"],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "RemoteTests",
            dependencies: [
                "Artwork", "Commands", "Fixtures", "Library", "LocalNetwork", "Metadata",
                "Playback", "Receiver", "Remote", "Scripting", "Settings",
            ],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "ReceiverTests",
            dependencies: ["Fixtures", "LocalNetwork", "Receiver", "UPnP"],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "RecommenderTests",
            dependencies: ["Fixtures", "LocalNetwork", "Recommender", "Settings"],
            resources: [.copy("Fixtures")],
            swiftSettings: strictSwift
        ),
        .testTarget(
            name: "RingBufferTests",
            dependencies: ["RingBuffer"],
            swiftSettings: strictSwift
        ),
    ],
    swiftLanguageModes: [.v6]
)

// Optimized in a debug build too, which is what the owner watches (`scripts/dev`): a song's map
// took a minute, a frame's encoding about 0.7 ms more, and taking a map held a frame 30 ms (plan
// entries 4s and 22). The hashes that tests pin the director's values to are of the optimized code.
for target in package.targets
where ["Analysis", "Choreography", "Visualizer"].contains(target.name) {
    target.swiftSettings! += [.unsafeFlags(["-O"], .when(configuration: .debug))]
}

// Cross-module optimization of the Core and Primitives modules in release builds, so code in
// other modules can inline and specialize their functions (ADR 0236).
for target in package.targets where target.swiftSettings != nil {
    guard let path = target.path,
        path.hasPrefix("Sources/Core/") || path.hasPrefix("Sources/Primitives/")
    else { continue }
    target.swiftSettings! += [
        .unsafeFlags(["-cross-module-optimization"], .when(configuration: .release))
    ]
}
