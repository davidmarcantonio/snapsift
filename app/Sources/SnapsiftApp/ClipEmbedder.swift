import Foundation
import CoreGraphics
import CoreAIEmbeddings
import SnapsiftVision

/// CLIP image embeddings through Apple's Core AI runtime (macOS 27), for the
/// same-moment, different-shape pass. Optional: it loads only when a model
/// bundle exported with Apple's recipe is installed at `modelDirectory`:
///
///     git clone https://github.com/apple/coreai-models && cd coreai-models
///     uv run coreai.embedding.export clip-vit-b32 --compute-precision float16 \
///         --output-dir ~/Library/Application\ Support/snapsift/models
///
/// Nothing is downloaded by the app, and nothing leaves the Mac.
/// SNAPSIFT_NO_CLIP=1 turns it off even when installed.
final class ClipEmbedder: ImageEmbedder {
    private let model: QueuedEmbeddingModel

    private init(model: QueuedEmbeddingModel) { self.model = model }

    static var modelDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("snapsift/models/clip-vit-b32", isDirectory: true)
    }

    /// The installed embedder, or nil when no model is installed, it is turned
    /// off, or it fails to load (the pass is then skipped).
    static func loadIfInstalled() async -> ClipEmbedder? {
        guard ProcessInfo.processInfo.environment["SNAPSIFT_NO_CLIP"] == nil,
              let dir = modelDirectory,
              FileManager.default.fileExists(atPath: dir.appendingPathComponent("metadata.json").path)
        else { return nil }
        do {
            // Hand the non-copyable model straight to the queue. Destroying a
            // CoreAIEmbeddingModel in this module (e.g. after a failed check)
            // makes release builds reference CoreAIEmbeddings' internal
            // ProgramCache metadata, which it does not export: link error.
            let queued = QueuedEmbeddingModel(try await CoreAIEmbeddingModel(resourcesAt: dir))
            guard queued.modalities.contains(.image) else { return nil }
            return ClipEmbedder(model: queued)
        } catch {
            return nil
        }
    }

    func embed(_ image: CGImage) async -> [Float]? {
        guard let e = try? await model.embed(images: [image]).first else { return nil }
        return e.vector
    }
}
