import Foundation
import CoreGraphics
@preconcurrency import Vision
import SnapsiftCore
@testable import SnapsiftVision

/// A provider whose items carry a content version the test can change.
private final class VersionedFake: VersionedImageProvider, @unchecked Sendable {
    let itemIdentifiers: Set<String>
    private let images: [String: CGImage]
    private let lock = NSLock()
    private var _versions: [String: String]
    private var _requests: [String: Int] = [:]
    init(_ images: [String: CGImage], versions: [String: String], unreadable: Set<String> = []) {
        self.images = images
        _versions = versions
        itemIdentifiers = Set(images.keys).union(unreadable)
    }
    func setVersion(_ v: String?, for id: String) { lock.lock(); _versions[id] = v; lock.unlock() }
    var requests: [String: Int] { lock.lock(); defer { lock.unlock() }; return _requests }
    func contentVersion(for itemIdentifier: String) -> String? {
        lock.lock(); defer { lock.unlock() }; return _versions[itemIdentifier]
    }
    func image(for itemIdentifier: String, profile: ImageRequestProfile) async -> CGImage? {
        lock.lock(); _requests[itemIdentifier, default: 0] += 1; lock.unlock()
        return images[itemIdentifier]
    }
}

private final class PlainFake: ImageProvider, @unchecked Sendable {
    let itemIdentifiers: Set<String>
    private let images: [String: CGImage]
    private let lock = NSLock()
    private var _requests: [String: Int] = [:]
    init(_ images: [String: CGImage]) { self.images = images; itemIdentifiers = Set(images.keys) }
    var requests: [String: Int] { lock.lock(); defer { lock.unlock() }; return _requests }
    func image(for itemIdentifier: String, profile: ImageRequestProfile) async -> CGImage? {
        lock.lock(); _requests[itemIdentifier, default: 0] += 1; lock.unlock()
        return images[itemIdentifier]
    }
}

private func gradient(_ seed: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: 90, height: 80, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for y in 0..<8 {
        for x in 0..<9 {
            let g = CGFloat((x * 31 + y * 17 + seed * 53) % 255) / 255
            ctx.setFillColor(CGColor(red: g, green: g, blue: g, alpha: 1))
            ctx.fill(CGRect(x: x * 10, y: y * 10, width: 10, height: 10))
        }
    }
    return ctx.makeImage()!
}

func checkScanResultStore() async {
    print("Persistent scan cache")

    // --- ScanResultStore on its own ---
    do {
        let s = ScanResultStore(url: nil, schema: "A")
        await s.setHash(7, id: "x", version: "v1")
        let hit = await s.hash("x", version: "v1")
        let miss = await s.hash("x", version: "v2")
        check(hit == 7 && miss == nil, "store: served only for the stored version")
        await s.setPrint(Data([1, 2]), id: "x", version: "v2")
        let stale = await s.hash("x", version: "v2")
        let fresh = await s.print("x", version: "v2")
        check(stale == nil && fresh == Data([1, 2]),
              "store: a new version replaces the entry, never mixing old hash with new print")
    }
    do {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapsift-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("scan-cache.plist")
        let a = ScanResultStore(url: url, schema: "S1")
        await a.setHash(42, id: "p", version: "v")
        await a.setPrint(Data([9]), id: "p", version: "v")
        await a.save()
        let b = ScanResultStore(url: url, schema: "S1")
        let h = await b.hash("p", version: "v")
        let p = await b.print("p", version: "v")
        check(h == 42 && p == Data([9]), "store: round-trips through disk")
        let c = ScanResultStore(url: url, schema: "S2")
        let n = await c.count
        check(n == 0, "store: a different schema discards the file's entries")
        await b.reset()
        check(!FileManager.default.fileExists(atPath: url.path), "store: reset removes the file")
    }
    do {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("snapsift-trim-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let s = ScanResultStore(url: url, schema: "T", maxPrints: 2)
        for i in 0..<4 {
            await s.setHash(UInt64(i), id: "p\(i)", version: "v")
            await s.setPrint(Data([UInt8(i)]), id: "p\(i)", version: "v")
        }
        await s.save()
        let prints = await s.printCount
        let hashes = await s.count
        check(prints == 2 && hashes == 4, "store: prints over the cap are trimmed on save, hashes kept")
    }

    // --- Wired into the scanner ---
    let store = ScanResultStore(url: nil, schema: "test")
    await LookAlikeScanner.usePersistentStore(store)

    let a = gradient(1), b = gradient(2)
    let versioned = VersionedFake(["a": a, "b": b], versions: ["a": "1", "b": "1"],
                                  unreadable: ["gone"])
    await LookAlikeScanner.clearCache()
    let first = await LookAlikeScanner.dHashesPublic(["a", "b", "gone"], provider: versioned)
    await LookAlikeScanner.clearCache()   // a new scan: in-session cache emptied
    let second = await LookAlikeScanner.dHashesPublic(["a", "b", "gone"], provider: versioned)
    let reqs = versioned.requests
    check(first == second && first.count == 2, "scanner: a rescan returns the same hashes")
    check(reqs["a"] == 1 && reqs["b"] == 1, "scanner: unchanged items are not re-read on the next scan")
    check(reqs["gone"] == 2, "scanner: failures are not persisted, so the next scan retries them")

    versioned.setVersion("2", for: "a")   // the item was edited
    await LookAlikeScanner.clearCache()
    _ = await LookAlikeScanner.dHashesPublic(["a", "b"], provider: versioned)
    let afterEdit = versioned.requests
    check(afterEdit["a"] == 2 && afterEdit["b"] == 1, "scanner: a changed version forces a re-read")

    versioned.setVersion(nil, for: "b")   // version unknown → never cached
    await LookAlikeScanner.clearCache()
    _ = await LookAlikeScanner.dHashesPublic(["b"], provider: versioned)
    await LookAlikeScanner.clearCache()
    _ = await LookAlikeScanner.dHashesPublic(["b"], provider: versioned)
    let unknown = versioned.requests
    check(unknown["b"] == 3, "scanner: items without a version always read pixels")

    let plain = PlainFake(["a": a])
    await LookAlikeScanner.clearCache()
    _ = await LookAlikeScanner.dHashesPublic(["a"], provider: plain)
    await LookAlikeScanner.clearCache()
    _ = await LookAlikeScanner.dHashesPublic(["a"], provider: plain)
    let plainReqs = plain.requests
    check(plainReqs["a"] == 2, "scanner: unversioned providers never use the store")

    // Feature prints survive the archive round trip with an identical distance.
    if visionInferenceAvailable {
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: a, options: [:]).perform([request])
        if let fp = request.results?.first as? VNFeaturePrintObservation,
           let data = LookAlikeScanner.encodePrint(fp),
           let back = LookAlikeScanner.decodePrint(data) {
            var d: Float = -1
            try? fp.computeDistance(&d, to: back)
            check(d == 0, "scanner: archived feature print compares at distance 0 to the original")
        } else {
            check(false, "scanner: feature print archives and unarchives")
        }
    } else {
        checkNeedsVision(true, "scanner: archived feature print compares at distance 0 to the original")
    }
    await LookAlikeScanner.usePersistentStore(nil)
}
