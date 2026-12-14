import Foundation
import Photos
import SnapsiftCore

/// Presentation-only membership lookup. nil means the lane could not read it;
/// an empty array means there are no named user albums to display.
public func photoKitUserAlbumNames(for asset: PHAsset,
                                  snapsiftTitles: Set<String>) async -> [String]? {
    guard !Task.isCancelled else { return nil }
    return await PhotoKitSyncLane.call {
        let collections = PHAssetCollection.fetchAssetCollectionsContaining(
            asset, with: .album, options: nil)
        var titles: [String] = []
        collections.enumerateObjects { collection, _, _ in
            if let title = collection.localizedTitle, !title.isEmpty { titles.append(title) }
        }
        return userAlbumNames(titles: titles, snapsiftTitles: snapsiftTitles)
    }
}

/// Public PhotoKit user-album membership plus the app's verified description
/// query. The macOS sidecar stays app-side; unreadable facts remain nil.
public struct PhotoKitMetadataProbe: UniqueMetadataProbe {
    private let asset: (String) -> PHAsset?
    private let snapsiftTitles: Set<String>
    private let descriptions: ([String]) async -> [String: Bool]?

    public init(asset: @escaping (String) -> PHAsset?, snapsiftTitles: Set<String>,
                descriptions: @escaping ([String]) async -> [String: Bool]?) {
        self.asset = asset
        self.snapsiftTitles = snapsiftTitles
        self.descriptions = descriptions
    }

    public func metadata(for uuids: [String]) async -> [String: LibraryMetadata] {
        guard !uuids.isEmpty else { return [:] }
        var albums: [String: Int] = [:]
        for id in uuids {
            guard let asset = asset(id) else { continue }
            // Through the lane: this is a synchronous PhotoKit call and a wedged
            // photolibraryd must strand one sacrificial thread, never the pool.
            // nil (timeout / breaker) stays nil — undetermined, not zero.
            if let n: Int = await PhotoKitSyncLane.call({
                let cols = PHAssetCollection.fetchAssetCollectionsContaining(
                    asset, with: .album, options: nil)
                var titles: [String] = []
                titles.reserveCapacity(cols.count)
                cols.enumerateObjects { col, _, _ in
                    titles.append(col.localizedTitle ?? "")
                }
                return userAlbumCount(titles: titles, snapsiftTitles: snapsiftTitles)
            }) {
                albums[id] = n
            }
        }
        let described = await descriptions(uuids)
        let keywords = await photoKitKeywords(for: uuids)
        var out: [String: LibraryMetadata] = [:]
        for id in uuids {
            let kw = keywords?[id]
            out[id] = LibraryMetadata(albumCount: albums[id], hasDescription: described?[id],
                                      keywords: kw, keywordsUnreadable: kw == nil)
        }
        return out
    }
}

/// Each id's Photos keywords (`extendedMetadata.keywords`, macOS 27). An id
/// missing from the result, or a nil result (lane timeout / breaker), means
/// the keywords could not be read — the caller treats that as unknown.
public func photoKitKeywords(for ids: [String]) async -> [String: Set<String>]? {
    guard !ids.isEmpty else { return [:] }
    return await PhotoKitSyncLane.call {
        let options = PHFetchOptions()
        options.prefetchAssetExtendedMetadata = true
        options.includeAllBurstAssets = true
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: options)
        var out: [String: Set<String>] = [:]
        fetched.enumerateObjects { asset, _, _ in
            out[asset.localIdentifier] = Set(asset.extendedMetadata.keywords)
        }
        return out
    }
}
