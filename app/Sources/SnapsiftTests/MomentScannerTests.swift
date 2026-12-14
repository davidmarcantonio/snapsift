import Foundation
import CoreGraphics
import SnapsiftCore
import SnapsiftVision

/// Embeds an image by its width only, so the test controls similarity.
private struct WidthEmbedder: ImageEmbedder {
    let vectors: [Int: [Float]]
    func embed(_ image: CGImage) async -> [Float]? { vectors[image.width] }
}

private final class SizedImages: ImageProvider, @unchecked Sendable {
    let itemIdentifiers: Set<String>
    private let widths: [String: Int]
    init(_ widths: [String: Int]) { self.widths = widths; itemIdentifiers = Set(widths.keys) }
    func image(for itemIdentifier: String, profile: ImageRequestProfile) async -> CGImage? {
        guard let w = widths[itemIdentifier] else { return nil }
        return CGContext(data: nil, width: w, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
                         space: CGColorSpaceCreateDeviceGray(),
                         bitmapInfo: CGImageAlphaInfo.none.rawValue)?.makeImage()
    }
}

func checkMomentScanner() async {
    print("Same moment, different shape: embedding confirmation")
    let provider = SizedImages(["a": 10, "b": 11, "c": 12, "gone": 13])
    let embedder = WidthEmbedder(vectors: [10: [1, 0, 0], 11: [0.99, 0.05, 0], 12: [0, 1, 0]])
    let groups = await MomentShapeScanner.confirm([["a", "b", "c"]], provider: provider, embedder: embedder)
    check(groups == [["a", "b"]], "moment scan: near-identical embeddings group, a different scene stays out")
    let none = await MomentShapeScanner.confirm([["a", "gone"]], provider: provider, embedder: embedder)
    check(none.isEmpty, "moment scan: a member that can't be embedded never forms a group alone")
    let strict = await MomentShapeScanner.confirm([["a", "b"]], provider: provider, embedder: embedder,
                                                  minCosine: 0.9999)
    check(strict.isEmpty, "moment scan: the threshold is honoured")
}
