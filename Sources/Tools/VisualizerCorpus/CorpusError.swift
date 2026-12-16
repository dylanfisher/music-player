import Analysis
import Foundation

/// Why a corpus run stopped. Each one fails the run: nothing is skipped with a note.
enum CorpusError: Error, CustomStringConvertible, Equatable {
    /// A manifest's track isn't in the corpus folder.
    case missingTrack(id: String, path: String)
    /// The corpus folder is inside a folder it must stay out of.
    case folderInside(folder: String, of: String, role: String)
    case unreadable(String)
    case badManifest(String)
    case badConfig(String)
    case badCache(String)
    case unknownTrack(String)
    case badImage(String)
    case badRender(String)
    case badSnapshot(String)
    case badSoundAnalysis(String)
    case badMusicUnderstanding(String)

    var description: String {
        switch self {
        case .missingTrack(let id, let path):
            "corpus track \(id) is missing: no file at \(path); run ./scripts/visualizer-corpus copy"
        case .folderInside(let folder, let of, let role):
            "the corpus folder \(folder) is inside the \(role) \(of)"
        case .unreadable(let path): "can't read \(path)"
        case .badManifest(let why): "the corpus manifest: \(why)"
        case .badConfig(let why): "the app's config: \(why)"
        case .badCache(let why): "a feature cache: \(why)"
        case .unknownTrack(let id): "no corpus track \(id) in the manifest"
        case .badImage(let what): "an image: \(what)"
        case .badRender(let why): "a render: \(why)"
        case .badSnapshot(let why): "a snapshot: \(why)"
        case .badSoundAnalysis(let why): SoundReadingError.soundAnalysis(why).description
        case .badMusicUnderstanding(let why): SoundReadingError.musicUnderstanding(why).description
        }
    }
}
