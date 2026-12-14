import Foundation

/// On-disk cache of per-item scan results (dHash, encoded feature print), so a
/// rescan only reads pixels for items that are new or changed since last time.
///
/// Correctness rules:
/// - An entry is served only when the caller's content version for the item
///   equals the version it was stored under. Any other version is a miss, and
///   the next store under the new version replaces the whole entry, so a hash
///   and a print from different versions never sit side by side.
/// - The whole file is discarded when its `schema` differs from the running
///   one (hash algorithm, image size, feature-print model, OS build), because
///   results from different extractors are not comparable.
/// - Failures are never stored: a thumbnail iCloud could not deliver today may
///   arrive tomorrow, so "unreadable" stays a per-scan fact.
/// - The cache only speeds up recall. It never decides a deletion: exact
///   duplicates are still byte-verified, and protection is re-checked live.
public actor ScanResultStore {
    public struct Entry: Codable, Equatable, Sendable {
        public var version: String
        public var hash: UInt64?
        public var print: Data?
    }

    private struct File: Codable {
        var schema: String
        var entries: [String: Entry]
    }

    public nonisolated let url: URL?
    public nonisolated let schema: String
    /// Feature prints are a few KB each; past this many, prints not used in
    /// this session are dropped first when saving. Hashes are always kept.
    public nonisolated let maxPrints: Int

    private var entries: [String: Entry]
    private var touched: Set<String> = []
    private var dirty = false

    /// `url == nil` keeps the store in memory only (tests).
    public init(url: URL?, schema: String, maxPrints: Int = 20_000) {
        self.url = url
        self.schema = schema
        self.maxPrints = maxPrints
        var loaded: [String: Entry] = [:]
        if let url, let data = try? Data(contentsOf: url),
           let file = try? PropertyListDecoder().decode(File.self, from: data),
           file.schema == schema {
            loaded = file.entries
        }
        self.entries = loaded
    }

    public var count: Int { entries.count }
    public var printCount: Int { entries.values.filter { $0.print != nil }.count }

    public func hash(_ id: String, version: String) -> UInt64? {
        guard let e = entries[id], e.version == version, let h = e.hash else { return nil }
        touched.insert(id)
        return h
    }

    public func print(_ id: String, version: String) -> Data? {
        guard let e = entries[id], e.version == version, let p = e.print else { return nil }
        touched.insert(id)
        return p
    }

    public func setHash(_ hash: UInt64, id: String, version: String) {
        var e = entry(id, version)
        e.hash = hash
        entries[id] = e
        touched.insert(id)
        dirty = true
    }

    public func setPrint(_ data: Data, id: String, version: String) {
        var e = entry(id, version)
        e.print = data
        entries[id] = e
        touched.insert(id)
        dirty = true
    }

    /// Writes atomically when anything changed. Best effort: a failed save only
    /// costs speed on the next scan.
    public func save() {
        guard dirty, let url else { return }
        trimPrints()
        let file = File(schema: schema, entries: entries)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(file) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if (try? data.write(to: url, options: .atomic)) != nil {
            dirty = false
        }
    }

    /// Forget everything, on disk too.
    public func reset() {
        entries = [:]
        touched = []
        dirty = false
        if let url { try? FileManager.default.removeItem(at: url) }
    }

    private func entry(_ id: String, _ version: String) -> Entry {
        if let e = entries[id], e.version == version { return e }
        return Entry(version: version, hash: nil, print: nil)
    }

    private func trimPrints() {
        let withPrints = entries.filter { $0.value.print != nil }.map(\.key)
        var excess = withPrints.count - maxPrints
        guard excess > 0 else { return }
        // Untouched first, then the rest in a stable order.
        let ordered = withPrints.sorted {
            let a = touched.contains($0), b = touched.contains($1)
            return a == b ? $0 < $1 : !a
        }
        for id in ordered where excess > 0 {
            entries[id]?.print = nil
            excess -= 1
        }
    }
}
