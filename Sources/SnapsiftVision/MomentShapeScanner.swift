import Foundation
import CoreGraphics
import SnapsiftCore

/// Turns an image into a semantic embedding (CLIP-style). The macOS 27 app
/// supplies one backed by Core AI when a model is installed; without one the
/// same-moment pass simply does not run.
public protocol ImageEmbedder: Sendable {
    func embed(_ image: CGImage) async -> [Float]?
}

/// Confirms `momentShapeCandidates` with semantic embeddings: a 4:3 and a 16:9
/// save of one moment look alike to a CLIP-style model even though their
/// pixels never line up for dHash or a feature print.
///
/// Review-only by construction. The frames differ in size, so
/// `exactGroupPrecheck` rejects them and nothing found here is ever
/// pre-marked; the user decides.
public enum MomentShapeScanner {
    /// Cosine similarity at or above which two captures of one moment count as
    /// the same picture. High on purpose: missing a pair costs nothing, a wrong
    /// pair costs the user's attention.
    public static let defaultMinCosine: Float = 0.93

    public static func confirm(_ candidates: [[String]],
                               provider: any ImageProvider,
                               embedder: any ImageEmbedder,
                               minCosine: Float = defaultMinCosine) async -> [[String]] {
        var confirmed: [[String]] = []
        for group in candidates {
            if Task.isCancelled { break }
            var vectors: [(String, [Float])] = []
            for id in group where provider.itemIdentifiers.contains(id) {
                guard let image = await provider.image(for: id, profile: .categoryLabels),
                      let v = await embedder.embed(image) else { continue }
                vectors.append((id, v))
            }
            confirmed.append(contentsOf: linkBySimilarity(vectors, minCosine: minCosine))
        }
        return confirmed
    }

    /// Connected components of "cosine ≥ minCosine", members in input order,
    /// singletons dropped.
    static func linkBySimilarity(_ vectors: [(String, [Float])], minCosine: Float) -> [[String]] {
        var parent = Array(vectors.indices)
        func find(_ i: Int) -> Int {
            var i = i
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        for i in vectors.indices {
            for j in vectors.indices where j > i {
                if let c = cosineSimilarity(vectors[i].1, vectors[j].1), c >= minCosine {
                    parent[find(j)] = find(i)
                }
            }
        }
        var byRoot: [Int: [String]] = [:]
        var order: [Int] = []
        for i in vectors.indices {
            let r = find(i)
            if byRoot[r] == nil { order.append(r) }
            byRoot[r, default: []].append(vectors[i].0)
        }
        return order.compactMap { byRoot[$0] }.filter { $0.count >= 2 }
    }
}
