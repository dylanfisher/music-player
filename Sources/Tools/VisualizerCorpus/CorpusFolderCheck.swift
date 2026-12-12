import Foundation
import Settings

/// Proves the corpus folder is outside every folder it must stay out of (ADR 0273): each
/// watched folder and the sync folder, read from the app's config, Caches and the repository.
/// It takes only those two keys from the config, which also holds the two secrets, and keeps
/// nothing else of it; a share's folder is on a mounted volume, so it covers all of
/// `/Volumes`.
enum CorpusFolderCheck {
    static let mountedVolumes = "/Volumes"

    /// A folder the corpus must stay out of, and what it is.
    struct Fence: Equatable {
        var path: String
        var role: String
    }

    /// What a check says when the app has never run on this Mac.
    static let neverRan = "no app config on this Mac: no watched or sync folder to check"

    /// The fences from the app's config and data folder where the app keeps them, printing
    /// `neverRan` when the app has never run here.
    static func appFences() throws -> [Fence] {
        let paths = try AppPaths.standard()
        let (fences, note) = try fences(config: paths.configFile, data: paths.dataDirectory)
        if let note { print("visualizer corpus: \(note)") }
        return fences
    }

    /// The fences from the config file at `config`, Caches and the repository. With neither
    /// the config nor the app's `data` folder there, the app has never run on this Mac, so it
    /// watches no folder and has no sync folder: only Caches and the repository, and
    /// `neverRan` as the note. A config missing beside the app's data, or one that can't be
    /// looked at, fails: the app may watch folders this check can't see.
    static func fences(config: URL, data: URL) throws -> (fences: [Fence], note: String?) {
        guard try exists(config) else {
            guard try !exists(data) else {
                throw CorpusError.badConfig(
                    "none at \(config.path), but the app's data is at \(data.path)")
            }
            return (
                try [cachesFence(), Fence(path: CorpusPaths.repository.path, role: "repository")],
                neverRan
            )
        }
        return (try fences(config: config), nil)
    }

    /// Whether anything, a dangling link included, is at `url`; a failure other than "no such
    /// file" throws.
    private static func exists(_ url: URL) throws -> Bool {
        var info = stat()
        guard lstat(url.path, &info) != 0 else { return true }
        guard errno == ENOENT else { throw CorpusError.unreadable(url.path) }
        return false
    }

    /// The fences from the config file at `config`, Caches and the repository.
    static func fences(config: URL) throws -> [Fence] {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(
                with: Data(contentsOf: config), options: [.json5Allowed])
        } catch {
            // The error could quote the file, which holds the secrets.
            throw CorpusError.unreadable(config.path)
        }
        guard let root = object as? [String: Any] else { throw CorpusError.unreadable(config.path) }
        let settings = AppSettings()
        let watched = try decoded([WatchedFolder].self, settings.watchedFolders.key, in: root) ?? []
        var fences = watched.map { fence(path: $0.path, share: $0.share, role: "watched folder") }
        if let sync = try decoded(SyncFolder.self, settings.syncFolder.key, in: root) {
            fences.append(fence(path: sync.path, share: sync.share, role: "sync folder"))
        }
        fences.append(try cachesFence())
        fences.append(Fence(path: CorpusPaths.repository.path, role: "repository"))
        return fences
    }

    private static func cachesFence() throws -> Fence {
        let caches = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        return Fence(path: caches.path, role: "Caches folder")
    }

    /// Throws `folderInside` for the first fence `folder` is inside, and returns the fences.
    @discardableResult
    static func prove(_ folder: URL, outside fences: [Fence]) throws -> [Fence] {
        let inner = resolved(folder.path)
        for fence in fences {
            let outer = resolved(fence.path)
            if inner == outer || inner.hasPrefix(outer.hasSuffix("/") ? outer : outer + "/") {
                throw CorpusError.folderInside(
                    folder: folder.path, of: fence.path, role: fence.role)
            }
            // A share can be mounted outside /Volumes too, so the folder must be on a local
            // volume as well.
            if fence.path == mountedVolumes, try !isLocal(folder) {
                throw CorpusError.folderInside(
                    folder: folder.path, of: "a network volume", role: fence.role)
            }
        }
        return fences
    }

    /// Whether the nearest folder of `folder`'s path that exists is on a local volume.
    private static func isLocal(_ folder: URL) throws -> Bool {
        var existing = folder
        while !FileManager.default.fileExists(atPath: existing.path) {
            existing = existing.deletingLastPathComponent()
        }
        let values = try existing.resourceValues(forKeys: [.volumeIsLocalKey])
        guard let local = values.volumeIsLocal else { throw CorpusError.unreadable(existing.path) }
        return local
    }

    /// The value of the setting `key`, stored flat or nested, as Settings decodes it; nil
    /// when the config doesn't set it.
    private static func decoded<Value: Decodable>(
        _ type: Value.Type, _ key: String, in root: [String: Any]
    ) throws -> Value? {
        var node: Any? = root[key]
        if node == nil {
            node = root
            for part in key.split(separator: ".") {
                node = (node as? [String: Any])?[String(part)]
            }
        }
        guard let node, !(node is NSNull) else { return nil }
        do {
            let data = try JSONSerialization.data(
                withJSONObject: node, options: [.fragmentsAllowed])
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw CorpusError.badConfig("its \(key) doesn't read as Settings reads it")
        }
    }

    private static func fence(path: String, share: String?, role: String) -> Fence {
        share == nil
            ? Fence(path: path, role: role)
            : Fence(path: mountedVolumes, role: role + " on a share")
    }

    /// The path with symbolic links resolved, as far as it exists.
    private static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath().standardized.path
    }
}
