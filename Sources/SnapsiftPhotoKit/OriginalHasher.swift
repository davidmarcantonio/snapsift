import Foundation
import Photos
import CryptoKit
import SnapsiftCore

/// SHA-256 over an asset's original file, streamed via PHAssetResourceManager.
/// Used as the final, non-perceptual gate of the exact-duplicate pass: a
/// "suggest delete" verdict is only issued when originals are byte-identical.
///
/// Never touches the network (`isNetworkAccessAllowed = false`): an
/// iCloud-evicted original returns nil, and nil means "cannot verify" — the
/// caller must treat that as NOT exact, never download gigabytes to find out.
public struct OriginalHasher: OriginalBytesHasher {
    private let asset: (String) -> PHAsset?

    public init(asset: @escaping (String) -> PHAsset?) { self.asset = asset }

    public func sha256(itemIdentifier: String) async -> String? {
        guard let asset = asset(itemIdentifier) else { return nil }
        return await Self.sha256(asset: asset)
    }

    /// Streaming hash box so the escaping data handler can accumulate chunks.
    private final class HashBox: @unchecked Sendable {
        private var hasher = SHA256()
        private let lock = NSLock()
        func update(_ data: Data) {
            lock.lock(); defer { lock.unlock() }
            hasher.update(data: data)
        }
        func finalizeHex() -> String {
            lock.lock(); defer { lock.unlock() }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }
    }

    /// `PHAssetResource.assetResources(for:)` returned through the sync lane —
    /// the array itself is immutable after creation and only read once back on
    /// the caller's side.
    private struct ResourceBox: @unchecked Sendable {
        let resources: [PHAssetResource]
    }

    /// Hex SHA-256 of the asset's primary original resource, or nil when the
    /// original is unavailable locally, the read fails, OR the asset carries
    /// more than its primary still — in which case hashing that one resource
    /// would falsely certify interchangeability the byte gate never proved.
    public static func sha256(asset: PHAsset) async -> String? {
        // A multi-resource asset is NEVER interchangeable with a single-resource
        // still even when the primary photo bytes match — the very rationale
        // `exactGroupPrecheck` states for RAW+JPEG. We hash only the primary
        // resource, so a Live Photo (paired video) or any other companion-
        // carrying asset would digest EQUAL to a motion-stripped copy and be
        // pre-marked exact, silently discarding the extra half on delete.
        // RAW+JPEG is the one pair hashed whole (both files + the original
        // choice), below. Return nil ("cannot verify" → NOT exact) so such assets
        // still appear in ordinary review buckets but are never auto-seeded.
        // (`mediaSubtypes` is in-memory fetch metadata — checked first, no XPC.)
        if asset.mediaSubtypes.contains(.photoLive) { return nil }
        // `assetResources(for:)` is a synchronous XPC round-trip into
        // photolibraryd — the exact wedge class PhotoKitSyncLane exists for.
        // Run it through the lane so a daemon restart mid-exact-pass strands
        // the one sacrificial thread, not a cooperative-pool thread. nil
        // (timed out / breaker tripped) = cannot verify → NOT exact.
        guard let resources = (await PhotoKitSyncLane.call {
            ResourceBox(resources: PHAssetResource.assetResources(for: asset))
        })?.resources else { return nil }
        let originals = resources.filter { $0.type != .adjustmentData }
        if originals.count == 2,
           let primary = originals.first(where: { $0.type == .photo }),
           let alternate = originals.first(where: { $0.type == .alternatePhoto }) {
            // RAW+JPEG (macOS 27). Two such assets are interchangeable only when
            // BOTH files match AND Photos treats the same one as the original
            // (`originalResourceChoice` decides what edits and thumbnails render
            // from). Hash both and bind the choice into the digest; a mismatch
            // anywhere ⇒ different digests ⇒ not exact.
            guard let p = await hashResource(primary),
                  let a = await hashResource(alternate) else { return nil }
            return compositeOriginalDigest(primary: p, alternate: a,
                                           originalChoice: asset.originalResourceChoice.rawValue)
        }
        guard originals.count <= 1 else { return nil }
        // Prefer the true original still; fall back to the first resource so
        // re-imports whose only resource is e.g. .fullSizePhoto still hash.
        guard let res = resources.first(where: { $0.type == .photo })
                ?? resources.first else { return nil }
        return await hashResource(res)
    }

    /// Hex SHA-256 of one resource's bytes, local only; nil when unavailable.
    private static func hashResource(_ res: PHAssetResource) async -> String? {
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = false
        let box = HashBox()
        return await withCheckedContinuation { cont in
            PHAssetResourceManager.default().requestData(
                for: res, options: opts,
                dataReceivedHandler: { box.update($0) },
                completionHandler: { error in
                    cont.resume(returning: error == nil ? box.finalizeHex() : nil)
                }
            )
        }
    }
}
