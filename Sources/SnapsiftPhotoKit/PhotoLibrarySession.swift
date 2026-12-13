import Foundation
import Photos
import SnapsiftCore
import SnapsiftVision

/// A semantic bucket from the "Similar sets" pass: all photos Vision tagged with
/// the same content label, across the whole library and across time.
public struct CategoryBucket: Identifiable {
    public let id: UUID
    public let label: String      // already a display-ready name (on-device model or top Vision tag)
    public let photos: [Photo]
    /// `id` is kept when a removal shrinks the set, so a shell's selection survives.
    init(id: UUID = UUID(), label: String, photos: [Photo]) {
        self.id = id; self.label = label; self.photos = photos
    }
    public var count: Int { photos.count }
    public var display: String { label }
}

/// Outcome of `PhotoLibrarySession.deleteReviewed(in:)`.
public struct ReviewGroupCommitResult {
    /// The given groups after the commit: ids and order kept, commit-time
    /// protection applied, removed photos and their marks dropped; a group left
    /// with fewer than two photos is omitted.
    public let groups: [ReviewGroup]
    /// Photos actually removed, in commit order.
    public let deletedIDs: [String]
}

/// Shared Photos enumeration, scan/review persistence and guarded recoverable deletion.
/// The app shell owns authorization, observation and localization.
@MainActor
public final class PhotoLibrarySession {
    /// Called before observable session state changes; the shell supplies observation.
    public var onChange: (() -> Void)?
    public let storage: PhotoLibraryStorage
    public let history: PhotoLibraryHistoryStore
    private let snapshotStore: ScanSnapshotStore
    private let enrichmentPort: (any PhotoLibraryEnrichmentPort)?
    let descriptionSource: (@Sendable ([String]) async -> [String: Bool]?)?
    /// Semantic image embedder for the same-moment, different-shape pass
    /// (macOS 27, Core AI). nil skips that pass; the look-alike scan is
    /// otherwise unchanged.
    public var momentEmbedder: (any ImageEmbedder)?
    private var albumTitles: PhotoLibraryAlbumTitles
    private var namingLanguage = "en-US"
    private var fallbackSetName = "Similar set"
    /// Policy for subsequent operations, including restored review sets.
    /// Requests already captured by an in-flight pass retain their policy.
    public var iCloudDownloadPolicy: ICloudDownloadPolicy = .allowed {
        willSet { onChange?() }
        didSet { photoKitImages = makeImageProvider(assetsByID: photoKitImages.assetsByID) }
    }
    public private(set) var downloadingAssetCount = 0 { willSet { onChange?() } }
    /// Completed image downloads in the latest scan or faces pass, not originals
    /// or a byte/space estimate. Reset at the start of either operation.
    public private(set) var downloadedAssetIDs: Set<String> = [] { willSet { onChange?() } }
    private var downloadRevision: UInt64 = 0
    private lazy var downloadAccounting = PhotoKitDownloadAccounting { [weak self] snapshot in
        Task { @MainActor [weak self] in
            guard let self, snapshot.revision > self.downloadRevision else { return }
            self.downloadRevision = snapshot.revision
            self.downloadingAssetCount = snapshot.downloadingAssetCount
            self.downloadedAssetIDs = snapshot.downloadedAssetIDs
        }
    }

    private func resetDownloadAccounting() {
        downloadAccounting.reset()
        let snapshot = downloadAccounting.snapshot
        downloadRevision = snapshot.revision
        downloadingAssetCount = 0
        downloadedAssetIDs = []
    }

    /// Storage is required so separate apps never share snapshots or deletion records.
    public init(storage: PhotoLibraryStorage, albumTitles: PhotoLibraryAlbumTitles,
                enrichment: (any PhotoLibraryEnrichmentPort)? = nil,
                descriptionSource: (@Sendable ([String]) async -> [String: Bool]?)? = nil,
                imageManager: PHCachingImageManager = PHCachingImageManager()) {
        self.storage = storage
        self.history = PhotoLibraryHistoryStore(storage: storage)
        self.snapshotStore = ScanSnapshotStore(url: storage.snapshotURL)
        self.albumTitles = albumTitles
        self.enrichmentPort = enrichment
        self.descriptionSource = descriptionSource
        self.imageManager = imageManager
    }

    /// Update localized output before a scan or album write; algorithms use no UI strings.
    public func configure(albumTitles: PhotoLibraryAlbumTitles, namingLanguage: String,
                          fallbackSetName: String) {
        self.albumTitles = albumTitles
        self.namingLanguage = namingLanguage
        self.fallbackSetName = fallbackSetName
    }

    public internal(set) var groups: [ReviewGroup] = [] { willSet { onChange?() } }
    public private(set) var isScanning = false { willSet { onChange?() } }
    /// True while `deleteReviewed` runs. Scans, face refines, album writes and
    /// snapshot flushes all gate on it: they mutate `groups` (or persist them),
    /// and racing a delete's post-await state rewrite corrupts both sides.
    public private(set) var isDeleting = false { willSet { onChange?() } }
    private let commitOrchestrator = CommitOrchestrator()
    /// Library-facing effects of scans' edited fallback, commits and withdrawal
    /// checks. PhotoKit by default; the framework-free tests substitute them.
    /// Busy gating, journal, audit, History and the edited re-check order stay
    /// the session's own.
    var effects = LibraryEffects.photoKit
    public private(set) var progress: PhotoLibraryProgress = .idle { willSet { onChange?() } }
    public var includeVideo = false { willSet { onChange?() } }
    /// True once Apple's quality scores have been read from the library sidecar.
    public private(set) var qualityAvailable = false { willSet { onChange?() } }
    /// Whether the sidecar we read is provably the library PhotoKit serves.
    /// Anything but `.verified` means `edited` from that file is NOT trusted:
    /// cluster members fall back to the per-asset PhotoKit lookup, and whatever
    /// that cannot answer becomes `editedUndetermined` (⇒ protected) with a
    /// banner. Never silent — a degraded protection state the user can't see is
    /// indistinguishable from no protection at all.
    public private(set) var libraryIdentity: LibraryIdentity = .unverified(.pathUnknown) { willSet { onChange?() } }
    /// The sidecar may be trusted for PROTECTION facts, not merely for ranking.
    public var sidecarTrusted: Bool { qualityAvailable && libraryIdentity.isVerified }
    /// Frames in the current review set whose edit state could not be read.
    /// Drives the degraded-protection banner.
    public var undeterminedEditCount: Int {
        groups.reduce(0) { $0 + $1.photos.filter(\.editedUndetermined).count }
    }
    /// Frames in the current review set whose protection could not be
    /// determined AT ALL (Core `Photo.isUnverifiable`: `documentEvalDegraded`
    /// OR `editedUndetermined`). Never a delete candidate under any
    /// circumstance, including the per-group `includeProtected` override —
    /// see `DeleteDecision.isEffectiveDeletion`. Drives the standing
    /// "collected into the Needs-a-look album" notice.
    public var unverifiableCount: Int {
        groups.reduce(0) { $0 + $1.photos.filter(\.isUnverifiable).count }
    }
    /// Videos excluded from the scan entirely because we could not confirm
    /// whether they are a Live Photo's paired `.mov` companion (see
    /// `excludeLivePhotoPairedVideos`). They never become a `Photo` and so
    /// never enter `groups`/`unverifiableCount` — but they are exactly the
    /// ruling's "couldn't classify" case, so they are tracked here and fed
    /// into the SAME "Needs a look" album by `writeAlbums`.
    ///
    /// SESSION-ONLY, unlike `groups`: not part of `ScanSnapshot`, so a relaunch
    /// between "scan" and "Sort into Albums" loses this particular set — the
    /// same lifecycle the Photos provider already has for excluded assets. A rescan
    /// regenerates it.
    private var pairedVideoUndeterminedAssets: [PHAsset] = []
    /// `unverifiableCount` plus the paired-video-undetermined videos above —
    /// the total the "Needs a look" album collects on the next album write.
    public var unclassifiableCount: Int { unverifiableCount + pairedVideoUndeterminedAssets.count }
    /// Exact-duplicate frames withheld from pre-marking because they carry (or
    /// might carry) album membership / a caption the keeper lacks.
    public var uniqueMetadataWithheld = 0 { willSet { onChange?() } }
    /// The subset of `uniqueMetadataWithheld` not known to carry anything the
    /// keeper lacks: their signals could not be read. Session-only.
    public var uniqueMetadataUndetermined = 0 { willSet { onChange?() } }
    /// Frames known to carry album membership / a caption the keeper lacks, so
    /// the pre-commit sheet can badge them even when the USER marked them by
    /// hand after the auto-seed declined to.
    public private(set) var uniqueMetadataIDs: Set<String> = [] { willSet { onChange?() } }
    /// The withheld frames known to carry something the keeper lacks. Session-only.
    public private(set) var knownCarryingIDs: Set<String> = [] { willSet { onChange?() } }
    /// The withheld frames not known to carry anything (signals unreadable). Session-only.
    public private(set) var undeterminedIDs: Set<String> = [] { willSet { onChange?() } }
    /// Deletions recovered from an interrupted commit's journal at launch.
    public var journalRecoveredCount: Int? { willSet { onChange?() } }
    /// Marks lost on restore because the photo itself is gone from the library.
    public var vanishedMarkCount: Int? { willSet { onChange?() } }
    /// Where the next scan reads its working set from. Default = whole library.
    public var scanSource: ScanSource = .wholeLibrary { willSet { onChange?() } }
    /// Half-open capture-date bound for the next scan. Nil means no date limit.
    public var scanCaptureDates: DateInterval? = nil { willSet { onChange?() } }
    /// Source of the current review state, independent of the next-scan picker.
    public private(set) var reviewSource: ScanSource? { willSet { onChange?() } }
    /// Frozen capture-date bound of the current review state, independent of
    /// the next-scan selection. Nil means no date limit (or no review state).
    public private(set) var reviewCaptureDates: DateInterval? { willSet { onChange?() } }
    private var snapshotSource: ScanSnapshot.Source = .wholeLibrary
    /// User albums fetched once after authorization (title + estimated count).
    /// Empty until `loadAlbums()` is called.
    public private(set) var albums: [AlbumItem] = [] { willSet { onChange?() } }

    private enum ReviewAlbums {
        case read([String])
        case unavailable
    }
    private var reviewAlbums: [String: ReviewAlbums] = [:] { willSet { onChange?() } }
    private var reviewAlbumsGeneration = 0

    /// Called only by an opened gallery group or the Photos pre-commit sheet.
    /// The view owns cancellation; an in-flight lane call may finish after it
    /// leaves, but cannot publish into a cancelled review or a new scan.
    public func loadReviewDetails(for ids: [String]) async {
        guard !isScanning, !Task.isCancelled else { return }
        let generation = reviewAlbumsGeneration
        let snapsiftTitles = albumTitles.allTitles
        for id in ids {
            guard !Task.isCancelled, !isScanning,
                  generation == reviewAlbumsGeneration else { return }
            guard reviewAlbums[id] == nil else { continue }
            guard let asset = asset(for: id) else {
                reviewAlbums[id] = .unavailable
                continue
            }
            let names = await photoKitUserAlbumNames(for: asset, snapsiftTitles: snapsiftTitles)
            guard !Task.isCancelled, !isScanning,
                  generation == reviewAlbumsGeneration else { return }
            reviewAlbums[id] = names.map { .read($0) } ?? .unavailable
        }
    }

    public func reviewAlbumNames(for id: String) -> [String]? {
        guard case .read(let names)? = reviewAlbums[id] else { return nil }
        return names
    }

    private func invalidateReviewAlbums() {
        reviewAlbumsGeneration += 1
        reviewAlbums = [:]
    }

    public private(set) var refiningFaces = false { willSet { onChange?() } }
    /// True once a face-refinement pass has re-picked keepers.
    public private(set) var facesApplied = false { willSet { onChange?() } }
    /// What the last ⇧K did to each group, so ⇧K again can put it back exactly
    /// (Core `keepOnlyUndoTarget`). In memory only — never in the snapshot: an
    /// undo across a relaunch would restore marks nobody remembers making.
    private var keepOnlyUndo: [ReviewGroup.ID: KeepOnlyUndo] = [:]
    /// Semantic category buckets from the "Similar sets" pass. When non-empty the
    /// UI is in browse mode (categories), not cluster-review mode.
    public internal(set) var categories: [CategoryBucket] = [] { willSet { onChange?() } }
    public var browseMode: Bool { !categories.isEmpty }
    /// ReviewGroup IDs that passed the exact-duplicate predicate (dHash distance 0
    /// + feature-print ≈0 + same dimensions). Populated by `detectExactDuplicates`
    /// after a look-alike scan. Empty until that pass runs.
    public private(set) var exactDupeGroupIDs: Set<ReviewGroup.ID> = [] { willSet { onChange?() } }
    /// True while album-write is in progress.
    public private(set) var isWritingAlbums = false { willSet { onChange?() } }
    /// True once any scan has completed (even with zero results) — lets the UI
    /// distinguish "haven't scanned yet" from "scanned, nothing found".
    public private(set) var hasScanned = false { willSet { onChange?() } }
    /// One-shot completion notice for the UI banner ("found N sets" / "nothing
    /// found" / "album gone"). The view shows it and sets it back to nil.
    public var scanNotice: PhotoLibraryNotice? { willSet { onChange?() } }
    /// Set when a stale-token restore dropped app-seeded suggestions (see
    /// `restoreSnapshot`). Drives a PERSISTENT inline bar — this outlives the 3.2 s
    /// launch banner because the user is least likely to be watching at launch and
    /// the consequence (their pre-marks are gone) needs a standing pointer to rescan.
    /// Nil = no standing notice; cleared on rescan or dismissal.
    public var staleRestoreClearedCount: Int? { willSet { onChange?() } }
    /// True when the most recent commit deleted photos but its audit line couldn't
    /// be written (e.g. full disk) — the delete still stands, but the accountability
    /// record is missing and the completion banner must say so.
    public private(set) var lastDeleteAuditFailed = false { willSet { onChange?() } }
    /// One-shot: a snapshot write failed (e.g. full disk) and the user hasn't been
    /// told this session. The view observes it, banners a disk-full warning, and
    /// resets it. The private `snapshotWriteFailedNotified` latch guards re-raising.
    public var snapshotSaveFailedNotice = false { willSet { onChange?() } }
    /// A snapshot file existed but couldn't be decoded (corrupt / stale schema).
    /// One-shot: the view banners it and resets. The unreadable bytes are kept
    /// aside as last-scan.unreadable.json by snapshotStore.
    public var snapshotUnreadableNotice = false { willSet { onChange?() } }
    /// Overall scan completion 0…1 for the determinate progress bar; nil while
    /// in a phase whose length is unknown (fetch, quality sidecar).
    public private(set) var progressFraction: Double? { willSet { onChange?() } }

    // MARK: - Scan lifecycle (cancel + restore)

    public typealias ScanKind = ScanMode

    /// The driving task of the in-flight scan; cancelling it threads
    /// Task.isCancelled through every structured loop in the pipeline.
    private var scanTask: Task<Void, Never>?
    /// Detached work (the quality-sidecar read) does not inherit the scan
    /// task's cancellation — it polls this flag instead.
    private final class AbortFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
        func set() { lock.lock(); value = true; lock.unlock() }
    }
    private var abortFlag = AbortFlag()
    private var faceScores: [String: Double] = [:]
    public private(set) var lastScanKind: ScanKind = .burst
    private var snapshotSaveTask: Task<Void, Never>?
    /// Enqueue time of the last full snapshot save — drives the max-deferral cap in
    /// `scheduleSnapshotSave` so a keystroke cadence faster than the debounce window
    /// can't re-arm the timer forever and leave a whole session unpersisted.
    private var lastSnapshotWrite = Date.distantPast
    /// Latched so repeated debounced write failures (e.g. a full disk) surface once
    /// per session, not per keystroke; reset on the next successful write so a later
    /// relapse re-notifies.
    private var snapshotWriteFailedNotified = false

    /// Launch a scan as a cancellable task. UI entry point for all three kinds.
    /// A running face-refine mutates keepers concurrently, so the two pipelines
    /// are mutually exclusive here (and again in `refineWithFaces`).
    public func startScan(_ kind: ScanKind) {
        guard beginScan(kind) else { return }
        let source = scanSource
        let captureDates = scanCaptureDates
        scanTask = Task { [weak self] in
            guard let self else { return }
            switch kind {
            case .burst:       await self.scan(source: source, captureDates: captureDates)
            case .lookAlikes:  await self.scanLookAlikes(source: source, captureDates: captureDates)
            case .similarSets: await self.scanSimilarSets(source: source, captureDates: captureDates)
            }
        }
    }

    /// Synchronous operation boundary, also exercisable without a real library.
    @discardableResult
    func beginScan(_ kind: ScanKind) -> Bool {
        // isWritingAlbums: writeAlbums suspends across performChanges and then
        // saves a snapshot — a scan started in that window would wipe `groups`
        // out from under it (the save itself is also guarded, belt-and-braces).
        guard !isScanning, !refiningFaces, !isDeleting, !isWritingAlbums else { return false }
        resetDownloadAccounting()
        // Set synchronously — the scan method body runs in a separately-enqueued
        // task, and a guard that only trips once the body executes lets a second
        // startScan in the same runloop turn clobber scanTask/abortFlag (Cancel
        // would then cancel the wrong task).
        isScanning = true
        // A debounced decision-save must never fire after the scan wipes
        // `groups` — it would atomically replace the snapshot (thousands of
        // review decisions) with an empty one.
        snapshotSaveTask?.cancel()
        // A fresh scan re-proves everything, so the standing stale-restore notice
        // no longer applies.
        staleRestoreClearedCount = nil
        lastScanKind = kind
        abortFlag = AbortFlag()
        return true
    }

    /// Cancel the in-flight scan OR face-refine. The pipeline drains
    /// cooperatively; a scan notices the cancellation and calls
    /// `finishCancelledScan`, a refine bails and keeps its partial face scores.
    public func cancelScan() {
        guard isScanning || refiningFaces else { return }
        abortFlag.set()
        scanTask?.cancel()
    }

    /// Discard the half-built state of a cancelled scan and quietly restore the
    /// previous snapshot (if any) so cancelling never destroys prior work.
    private func finishCancelledScan() async {
        groups = []
        categories = []
        hasScanned = false
        reviewSource = nil
        reviewCaptureDates = nil
        snapshotSource = .wholeLibrary
        exactDupeGroupIDs = []
        progressFraction = nil
        // Keep scans blocked until cleanup finishes; restore re-fetches its own
        // group/category assets after the cancelled scan's working set is gone.
        await releaseScanCaches()
        isScanning = false
        // An aborted sidecar read returns an EMPTY map — caching that would
        // permanently disable quality ranking for the session. Forget it so
        // the next scan reads it properly.
        enrichmentPort?.discardCancelledLoad()
        // The quiet restore now decodes + re-fetches off the main actor (see
        // restoreSnapshot) so pressing Cancel never trades one stall for another;
        // surface the cancelled notice immediately and let the restore land after.
        scanNotice = .cancelled
        Task { [weak self] in await self?.restoreSnapshot(quiet: true) }
    }

    /// True (and cleans up) when the scan task was cancelled mid-pipeline.
    /// Internal so tests can exercise cancellation without enumerating Photos.
    func bailIfCancelled() async -> Bool {
        guard Task.isCancelled || abortFlag.isSet else { return false }
        await finishCancelledScan()
        return true
    }

    public let imageManager: PHCachingImageManager
    lazy var photoKitImages = makeImageProvider(assetsByID: [:])
    private var imageProvider: any ImageProvider { photoKitImages }

    func makeImageProvider(assetsByID: [String: PHAsset]) -> PhotoKitImageProvider {
        PhotoKitImageProvider(assetsByID: assetsByID, manager: imageManager,
                             iCloudDownloadPolicy: iCloudDownloadPolicy,
                             downloadAccounting: downloadAccounting)
    }

    /// The library-state change token as of when the current review verdicts were
    /// last known valid (scan end, or restore). `makeSnapshot` persists THIS verbatim
    /// rather than re-reading "now" on every keystroke — re-stamping per decision
    /// would silently re-bless scan-time exact verdicts against a library an external
    /// edit may have changed, so `restoreSnapshot`'s stale demotion (the sole cross-
    /// launch staleness guard) would never fire. Advanced only after snapsift's OWN
    /// library writes, and only when it was still current going in — see
    /// `restampTokenAfterOwnWrite`.
    private var scanChangeToken: Data?

    // MARK: - Pass 2a — non-destructive display rotation
    //
    // Session-only clockwise quarter-turns (0…3) per asset uuid, applied to the
    // RENDERED thumbnail + loupe and to the aspect ratio fed into the justified
    // gallery (so a rotated portrait reflows as a landscape). This is purely a
    // display transform — NOTHING is ever written back to Photos in this pass.
    // The map is cleared on every rescan (rotations don't survive a fresh scan).
    public private(set) var displayRotation: [String: Int] = [:] { willSet { onChange?() } }

    // MARK: - Pass 2b — save rotation to Photos (reversible)
    //
    // User-initiated, deliberate, confirmed write of a display rotation back to
    // Photos via PHContentEditingOutput + PHAdjustmentData. The original is
    // preserved by Photos; the user can "Revert to Original" at any time.
    //
    // Saving marks the photo as edited (PHAdjustmentData present, and the
    // library's ZADJUSTMENTSSTATE flips with it), so the sidecar-backed
    // `edited` flag reads true and snapsift will then treat the frame as a
    // protected frame. This is expected and is disclosed in the confirmation
    // dialog.

    /// Current display quarter-turns for a frame (0 when unrotated).
    public func rotation(for id: String) -> Int { displayRotation[id] ?? 0 }

    /// Rotate a frame 90° for display only. `clockwise` false = counter-clockwise
    /// (⇧R). Normalised into 0…3. Session-only; never written to Photos.
    public func rotate(frameID: String, clockwise: Bool) {
        let cur = displayRotation[frameID] ?? 0
        let next = (((cur + (clockwise ? 1 : -1)) % 4) + 4) % 4
        if next == 0 { displayRotation.removeValue(forKey: frameID) }
        else { displayRotation[frameID] = next }
    }

    /// Aspect ratio (width / height) for layout, orientation-corrected by the
    /// asset's natural dimensions (PHAsset.pixelWidth/Height are already EXIF-
    /// upright) AND by the current display rotation: an odd quarter-turn swaps
    /// width and height so a rotated portrait reflows as a landscape.
    public func displayAspect(for p: Photo) -> Double {
        let w = Double(max(p.width, 1)), h = Double(max(p.height, 1))
        let base = w / h
        let q = rotation(for: p.uuid)
        return (q == 1 || q == 3) ? (1.0 / base) : base
    }

    // MARK: - Pass 2b — save rotation to Photos

    /// Save the focused frame's pending display rotation permanently to the
    /// user's Photos library. Reversible: Photos retains the original and
    /// surfaces "Revert to Original" because we write PHAdjustmentData.
    ///
    /// Must only be called after user confirmation (the UI shows an alert first).
    /// On success, removes the frame from `displayRotation` (the rotation is now
    /// baked into the asset; PhotoKit will return the photo upright on next fetch).
    /// Throws on failure so the app shell can present its localized error.
    @MainActor
    public func saveRotationToPhotos(frameID: String) async throws {
        let quarterTurns = rotation(for: frameID)
        let net = ((quarterTurns % 4) + 4) % 4
        guard net != 0 else { return }
        guard let asset = photoKitImages.asset(for: frameID) else {
            throw RotationSaveError.noEditingInput
        }
        // REFUSED on an already-edited frame. PhotoKit hands us the RENDERED
        // version of an adjusted asset (we don't set canHandleAdjustmentData),
        // so saving would bake the user's existing crop/filter into a fresh JPEG
        // and replace their adjustment chain with ours — "Revert to Original"
        // would then throw away that crop too. The confirmation text promises
        // the opposite ("the original is preserved — you can Revert at any
        // time"), and this doctrine's own words are that edited frames are
        // sacred. This is the app's only path that REWRITES a photo, so it is
        // the one place that rule has to be enforced rather than described.
        if groups.contains(where: { g in g.photos.contains { $0.uuid == frameID && $0.edited } }) {
            throw RotationSaveError.frameAlreadyEdited
        }
        // REFUSED when the edit state was never DETERMINED. `edited == false` on
        // an `editedUndetermined` frame is a placeholder, not a finding: no Full
        // Disk Access, or a sidecar we could not prove belongs to the library
        // PhotoKit serves. Every other guard in this app already treats that as
        // protected; this one was reading the placeholder as permission to
        // rewrite someone's crop. Unknown ⇒ protected, here most of all.
        if groups.contains(where: { g in
            g.photos.contains { $0.uuid == frameID && $0.editedUndetermined }
        }) {
            throw RotationSaveError.frameEditStateUnknown
        }
        // And re-read it LIVE, in the same lane the commit sweep uses. The scan
        // can be hours old, and "I cropped it in Photos just now, then came back
        // here and pressed ⇧⌘R" is an ordinary sequence. `currentEditedFlags`
        // returns only what it could determine, so a missing answer is an
        // answer: we do not know, so we do not write.
        let liveEdited = await currentEditedFlags(for: [(uuid: frameID, asset: asset)])
        guard let editedNow = liveEdited[frameID] else {
            throw RotationSaveError.frameEditStateUnknown
        }
        if editedNow {
            // New, durable knowledge — record it the way the commit sweep does,
            // so every later guard (and the disabled button) agrees.
            for i in groups.indices {
                guard let j = groups[i].photos.firstIndex(where: { $0.uuid == frameID })
                else { continue }
                groups[i].photos[j] = groups[i].photos[j].with(edited: true)
                groups[i].rejected.remove(frameID)
                groups[i].autoSeeded.remove(frameID)
            }
            saveSnapshotNow()
            throw RotationSaveError.frameAlreadyEdited
        }
        let wasCurrent = PhotoLibraryChangeToken.isCurrent(scanChangeToken)
        do {
            try await saveRotation(asset: asset, quarterTurns: net)
            // The saved rotation writes PHAdjustmentData → the asset is now
            // EDITED, i.e. protected. Reflect that in-model immediately so every
            // guard (reject-all, isDelete, audit reason) treats the frame as
            // protected THIS session — not only after a rescan, as the pass-2b
            // comment promised — and pull it out of any delete bucket it sat in.
            for i in groups.indices {
                guard let j = groups[i].photos.firstIndex(where: { $0.uuid == frameID }) else { continue }
                groups[i].photos[j] = groups[i].photos[j].with(edited: true)
                groups[i].rejected.remove(frameID)
                groups[i].autoSeeded.remove(frameID)
            }
            // Success: clear the display rotation — the asset is now baked.
            displayRotation.removeValue(forKey: frameID)
            // Our own write advanced the library token; move the reference so a
            // relaunch doesn't discard every exact pre-mark over our rotation,
            // and persist the corrected `edited` flag with the new token.
            restampTokenAfterOwnWrite(wasCurrent: wasCurrent, ourIDs: [frameID])
            saveSnapshotNow()
        } catch {
            throw error
        }
    }

    public var totalDeletions: Int { groups.reduce(0) { $0 + $1.deletionIDs.count } }

    /// Marks the USER made (rejections minus app-seeded ones). A rescan
    /// re-derives auto-seeds but can never reconstruct these — so this is the
    /// count the rescan confirmation warns about.
    public var userMarkCount: Int {
        groups.reduce(0) { $0 + $1.rejected.subtracting($1.autoSeeded).count }
    }

    /// Confident, near-identical bursts (pre-marked) vs groups whose frames vary
    /// enough that the user should decide (nothing pre-marked).
    public var confidentGroups: [ReviewGroup] { groups.filter(\.confidentDupe) }
    public var pendingGroups: [ReviewGroup] { groups.filter { !$0.confidentDupe } }

    /// Total bytes that would be freed by deleting every marked frame (0 if the
    /// quality sidecar — which carries real file sizes — wasn't readable).
    public var reclaimableBytes: Int {
        groups.reduce(0) { acc, g in
            acc + g.deletionIDs.compactMap { id in g.photos.first { $0.uuid == id } }
                .reduce(0) { $0 + $1.size }
        }
    }

    public func asset(for id: String) -> PHAsset? { photoKitImages.asset(for: id) }

    /// Populate `albums` from the Photos library (title + estimated count only —
    /// no pixels, no network). Call once after the user grants access.
    public func loadAlbums() {
        albums = fetchUserAlbums()
    }

    /// Count with precisely the fetch options used by the requested scan kind.
    /// This is a fetch count; later analysis may exclude unclassifiable videos.
    /// Returns nil for an unresolvable album or an empty identifier array.
    public func count(for source: ScanSource, captureDates: DateInterval? = nil, kind: ScanKind = .burst) -> Int? {
        countAssets(source: source, captureDates: captureDates,
                    options: Self.scanFetchOptions(for: kind, includeVideo: includeVideo))
    }

    static func scanFetchOptions(for kind: ScanKind, includeVideo: Bool) -> PHFetchOptions {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: kind != .similarSets)]
        opts.includeAllBurstAssets = kind == .burst
        if !includeVideo {
            opts.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        }
        return opts
    }

    private func scan(source: ScanSource, captureDates: DateInterval?) async {
        progress = .fetching
        defer { isScanning = false; progress = .idle; progressFraction = nil }

        let opts = Self.scanFetchOptions(for: .burst, includeVideo: includeVideo)
        // An unavailable scope must bail before wiping the prior review state.
        guard let result = fetchAssets(source: source, captureDates: captureDates, options: opts) else {
            // The existing unavailable-source notice also covers empty identifier sets.
            scanNotice = .albumGone
            return
        }
        snapshotSource = ScanSnapshot.Source(source)
        reviewSource = source
        reviewCaptureDates = captureDates

        invalidateReviewAlbums()
        await LookAlikeScanner.clearCache()   // pixels may have changed since last scan
        groups = []
        categories = []
        photoKitImages = makeImageProvider(assetsByID: [:])
        facesApplied = false
        displayRotation = [:]   // Pass 2a: rotations don't survive a rescan
        exactDupeGroupIDs = []  // stale exact verdicts never outlive a rescan
        uniqueMetadataWithheld = 0
        uniqueMetadataUndetermined = 0
        uniqueMetadataIDs = []
        knownCarryingIDs = []
        undeterminedIDs = []
        pairedVideoUndeterminedAssets = []

        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in assets.append(asset) }
        // FIX 1 — Live Photo paired-video guard (off the main actor; see
        // excludeLivePhotoPairedVideos). Only relevant when videos are included.
        var pairedVideoUndetermined: [PHAsset] = []
        if includeVideo {
            (assets, pairedVideoUndetermined) = await excludeLivePhotoPairedVideos(assets)
        }
        pairedVideoUndeterminedAssets = pairedVideoUndetermined
        var map: [String: PHAsset] = [:]
        map.reserveCapacity(assets.count)
        for a in assets { map[a.localIdentifier] = a }
        photoKitImages = makeImageProvider(assetsByID: map)

        // Enrich with Apple's quality scores + real file size from the library's
        // Photos.sqlite (read-only). A SUCCESSFUL load is cached for the session;
        // an empty one (no Full Disk Access / non-standard path / aborted) is
        // re-probed on every scan — otherwise granting FDA mid-session would
        // change nothing until relaunch, with no hint why quality is still off.
        // The re-probe costs one failed sqlite open per scan for a no-FDA user.
        await loadEnrichmentIfNeeded(assets: assets)
        if await bailIfCancelled() { return }
        // Chunked with yields: a 120K-asset map monopolises the main actor for
        // long enough that even the Cancel click can't be processed.
        var enriched: [Photo] = []
        enriched.reserveCapacity(assets.count)
        for chunk in stride(from: 0, to: assets.count, by: 2000) {
            if await bailIfCancelled() { return }
            for a in assets[chunk..<min(chunk + 2000, assets.count)] {
                enriched.append(makePhoto(from: a))
            }
            await Task.yield()
        }

        progress = .clustering(enriched.count)
        progressFraction = 0.15
        let clustered = ScanMode.Burst.candidates(enriched)

        // Always content-verify (no opt-out): a time-burst is only real if the
        // frames actually look alike, so two different shots taken seconds apart
        // can never be grouped on timing alone. We tier by how much the frames
        // differ — near-identical → confident (pre-marked), more variation →
        // "you decide" (nothing pre-marked). Reliability over speed, always.
        progress = .verifying(0, clustered.count)
        let provider = imageProvider
        let verified = await ScanMode.Burst.verifyContent(
            clustered, provider: provider
        ) { [weak self] msg, frac in
            Task { @MainActor in
                self?.progress = PhotoLibraryProgress(msg)
                if let frac { self?.progressFraction = 0.15 + 0.45 * frac }
            }
        }
        if await bailIfCancelled() { return }
        let neuralConfident = await ScanMode.Burst.confidentIndices(
            verified, provider: provider
        ) { [weak self] msg, _ in
            Task { @MainActor in
                self?.progress = PhotoLibraryProgress(msg)
                if case .confirming(let done, let total, _) = msg, total > 0 {
                    self?.progressFraction = 0.6 + 0.2 * Double(done) / Double(total)
                }
            }
        }
        if await bailIfCancelled() { return }
        // Fill pixel-based flags (document protection + sharpness ranking) over
        // just the verified cluster members, then build each group from the
        // enriched photos so the keeper respects sharpness and documents are
        // protected. Index-aligned with `verified` so the confident flags line up.
        let resourcePhotos = await prepareAssetMetadata(verified.map(\.photos))
        if await bailIfCancelled() { return }
        let flagged = await enrichFlags(resourcePhotos) { done, total in
            self.progress = .verifying(done, total)
            if total > 0 { self.progressFraction = 0.8 + 0.1 * Double(done) / Double(total) }
        }
        if await bailIfCancelled() { return }
        var built = PhotoLibraryScanRules.reviewGroups(flagged, confident: neuralConfident)

        // Exact-duplicate pass: the ONLY source of pre-marked deletions. Runs
        // on the local array — `groups` is published exactly once, fully
        // seeded, so the review UI can never interleave with the seeder (a
        // mid-seed user decision being overridden, or a mid-seed delete
        // shifting indices under the loop).
        let exact = await detectExactDuplicates(in: built, fracBase: 0.9, fracSpan: 0.06)
        built = await seedExactRejections(in: built, exact: exact, fracBase: 0.96, fracSpan: 0.04)
        if await bailIfCancelled() { return }
        groups = built
        exactDupeGroupIDs = exact

        progressFraction = 1.0
        hasScanned = true
        // Verdicts were just proven against the CURRENT library — anchor the
        // staleness reference here (see `scanChangeToken`).
        scanChangeToken = PhotoLibraryChangeToken.currentData()
        scanNotice = .scanFinished(count: groups.count, pairedVideosSkipped: pairedVideoUndetermined.count)
        await releaseScanCaches()
        // Unguarded variant: this pipeline's own defer hasn't cleared
        // `isScanning` yet, and `groups` is complete here by construction.
        saveSnapshotIgnoringScanState()
    }

    /// Release scan-only working memory once verdicts are materialized into
    /// `groups`/`categories`: the per-scan hash/feature-print cache exists only to
    /// dedupe work WITHIN a scan (a rescan rebuilds it) and the full-library
    /// Photos provider retains a PHAsset per library asset even though every
    /// post-scan consumer (thumbnails, face refine, album write, delete) only ever
    /// looks up group/category members. Called at the very end of each scan so the
    /// exact-duplicate pass (which deliberately reuses the cache) still gets its
    /// hits, then hundreds of MB aren't held while the user merely browses results.
    private func releaseScanCaches() async {
        await LookAlikeScanner.clearCache()
        let memberIDs = Set(groups.flatMap { $0.photos.map(\.uuid) }
            + categories.flatMap { $0.photos.map(\.uuid) })
        photoKitImages = photoKitImages.retaining(memberIDs)
    }

    /// Drop Live Photo paired videos — the independent `.mov` companion that
    /// appears as its own PHAsset only when videos are included. Deleting one
    /// orphans the still (motion is permanently lost and the pair is NOT
    /// recoverable together from Recently Deleted), so it must never enter a
    /// deletable set. The still side is left in — deleting a Live Photo still
    /// removes both halves atomically and recoverably; only the lone video is
    /// dangerous.
    ///
    /// `PHAssetResource.assetResources(for:)` is a synchronous per-asset XPC
    /// round-trip; running it inside the main-actor enumeration froze the UI for
    /// minutes on a video-heavy library (the same stall makePhoto documents for
    /// `edited`). Every lookup therefore goes through `PhotoKitSyncLane` —
    /// off the cooperative pool, timeout-guarded — and the abort flag is
    /// honoured between items so Cancel stays responsive.
    ///
    /// SAFETY DIRECTION on a lane timeout (photolibraryd unresponsive): a
    /// video whose pairing we could not determine is treated as paired and
    /// EXCLUDED from the scan. Under-scanning only hides suggestions; guessing
    /// "not paired" could put a Live Photo's motion half into a deletable set,
    /// where deleting it destroys the pair unrecoverably. `undetermined`
    /// returns those excluded assets (not just a count) so the caller can
    /// both report how many (scan-complete banner) AND fold them into the
    /// "Needs a look" album — they never become a `Photo`, so that is the
    /// only place they can be surfaced for a human to decide.
    private func excludeLivePhotoPairedVideos(_ assets: [PHAsset]) async
        -> (kept: [PHAsset], undetermined: [PHAsset]) {
        await PhotoLibraryScanRules.excludePairedVideos(
            assets, identifier: { $0.localIdentifier }, isVideo: { $0.mediaType == .video },
            isCancelled: { self.abortFlag.isSet }, pairing: { video in
                await PhotoKitSyncLane.call {
                    PHAssetResource.assetResources(for: video).contains {
                        $0.type == .pairedVideo || $0.type == .fullSizePairedVideo
                    }
                }
            })
    }

    private func loadEnrichmentIfNeeded(assets: [PHAsset]) async {
        guard let enrichmentPort else { return }
        progress = .readingQuality
        progressFraction = nil
        let flag = abortFlag
        await enrichmentPort.loadEnrichment(assets: assets, shouldAbort: { flag.isSet })
        qualityAvailable = enrichmentPort.qualityAvailable
        libraryIdentity = enrichmentPort.libraryIdentity
    }

    private func verifyLibraryIdentity(sample: [PHAsset]) async {
        await enrichmentPort?.verifyLibraryIdentity(sample: sample)
        libraryIdentity = enrichmentPort?.libraryIdentity ?? .unverified(.pathUnknown)
    }

    private func prepareAssetMetadata(_ clusters: [[Photo]]) async -> [[Photo]] {
        // macOS already read these fields through its existing enrichment port.
        guard enrichmentPort == nil else { return clusters }
        return await PhotoLibraryScanRules.prepareAssetMetadata(
            clusters, isCancelled: { self.abortFlag.isSet }, read: { id in
                guard let asset = self.asset(for: id) else { return nil }
                return await PhotoKitSyncLane.call {
                    let resources = PHAssetResource.assetResources(for: asset)
                    let primary = resources.first { $0.type == .photo || $0.type == .video }
                    return PhotoLibraryAssetMetadata(filename: primary?.filename ?? "",
                                                     uti: primary?.uniformTypeIdentifier ?? "")
                }
            }, progress: { done, total in self.progress = .verifying(done, total) })
    }

    private func makePhoto(from asset: PHAsset) -> Photo {
        let id = asset.localIdentifier
        let e = enrichmentPort?.enrichment(for: id)
        let metadata = enrichmentPort?.assetMetadata(for: asset)
        let uti = metadata?.uti ?? ""
        let name = metadata?.filename ?? ""
        return Photo(uuid: id, filename: name,
                     takenAt: asset.creationDate?.timeIntervalSince1970 ?? 0,
                     width: asset.pixelWidth, height: asset.pixelHeight,
                     size: e?.size ?? 0, uti: uti,
                     kind: asset.mediaType == .video ? 1 : 0,
                     favorite: asset.isFavorite, quality: e?.quality ?? 0,
                     // `edited` is only a FACT when the sidecar is provably the
                     // live library; otherwise it starts UNDETERMINED (⇒
                     // protected) and enrichFlags upgrades cluster members via
                     // the wedge-proof per-asset PhotoKit fallback.
                     edited: sidecarTrusted ? (e?.edited ?? false) : false,
                     originalCamera: PhotoKitFlags.originalCamera(asset),
                     editedUndetermined: !sidecarTrusted,
                     rating: asset.rating.rawValue)
    }

    /// Fill the per-frame flags that are too expensive for the whole library —
    /// `isDocument`/`sharpness` (Vision/pixels) — over cluster members only.
    /// Returns the clusters with those photos rebuilt; quality/size/edited
    /// (from `makePhoto`) are preserved.
    /// Bounded concurrency with a per-image timeout, like the scanners, so a stuck
    /// thumbnail can't stall it.
    ///
    /// `edited` normally arrives from the sidecar at Photo-build time (zero
    /// XPC). Only when the sidecar is unreadable (no Full Disk Access) is it
    /// upgraded here per cluster member — and then ONLY via
    /// `PhotoKitFlags.editedFallback`: the raw PhotoKit lookup is a synchronous
    /// XPC round-trip that wedged a scan for >24 h when photolibraryd
    /// restarted mid-call, all 8 workers convoyed behind one dead queue with
    /// no way to observe cancellation. The fallback confines that risk to a
    /// single sacrificial thread with a timeout + breaker.
    ///
    /// FIX #4: uses `PhotoFlags.isDocumentResult` (returns `(isDocument, degraded)`)
    /// instead of the plain bool variant so we can record whether the Vision pass
    /// was actually able to see the image. A `degraded = true` result means the
    /// original was iCloud-evicted or timed out — `isDocument` is unreliable in
    /// that case and the Photo is marked `documentEvalDegraded = true` so the caller
    /// can withhold auto-seeding.
    private func enrichFlags(_ clusters: [[Photo]],
                             progress: (Int, Int) -> Void) async -> [[Photo]] {
        let uuids = Array(Set(clusters.flatMap { $0.map(\.uuid) }))
        var docs: [String: Bool] = [:]
        var docsDegraded: [String: Bool] = [:]
        var sharps: [String: Double] = [:]
        var edits: [String: Bool] = [:]
        var done = 0
        let photos = photoKitImages
        let provider = imageProvider
        // Fall back to the per-asset PhotoKit lookup whenever the sidecar can't
        // be trusted for protection — no Full Disk Access, OR a database we
        // could not prove is the library PhotoKit serves.
        let needEditedFallback = !sidecarTrusted
        let editedFallback = effects.editedFallback
        await withTaskGroup(of: (String, Bool, Bool, Double, Bool?).self) { group in
            var next = 0
            let limit = 8
            func add() {
                while !Task.isCancelled, next < uuids.count {   // cooperative cancel
                    let id = uuids[next]; next += 1
                    guard provider.itemIdentifiers.contains(id) else { continue }
                    group.addTask {
                        // One thumbnail fetch, fed to BOTH the document check and
                        // the sharpness estimate — they previously fetched the same
                        // 512px thumbnail independently (double I/O per member).
                        let localCG = await PhotoFlags.localThumb(id, provider: provider)
                        async let docResult = PhotoFlags.isDocumentResult(id, provider: provider, localCG: localCG)
                        let edited: Bool?
                        if needEditedFallback, let asset = photos.asset(for: id) {
                            edited = await editedFallback(asset)
                        } else { edited = nil }
                        let shp = localCG.map(PhotoFlags.sharpness(from:)) ?? 0
                        let (isDoc, degraded) = await docResult
                        return (id, isDoc, degraded, shp, edited)
                    }
                    return
                }
            }
            for _ in 0..<limit { add() }
            for await (id, doc, degraded, shp, edited) in group {
                docs[id] = doc
                docsDegraded[id] = degraded
                sharps[id] = shp
                if let edited { edits[id] = edited }
                done += 1
                if done % 25 == 0 { progress(done, uuids.count) }
                add()
            }
        }
        return clusters.map { cluster in
            cluster.map { p in
                Photo(uuid: p.uuid, filename: p.filename, takenAt: p.takenAt,
                      width: p.width, height: p.height, size: p.size, uti: p.uti,
                      kind: p.kind, favorite: p.favorite, quality: p.quality,
                      edited: edits[p.uuid] ?? p.edited,
                      isDocument: docs[p.uuid] ?? p.isDocument,
                      sharpness: sharps[p.uuid] ?? p.sharpness,
                      originalCamera: p.originalCamera,
                      documentEvalDegraded: docsDegraded[p.uuid] ?? p.documentEvalDegraded,
                      // The fallback only reports what it could DETERMINE, so a
                      // missing entry is not "not edited" — it is "we don't
                      // know", which is a protection, not a permission.
                      editedUndetermined: needEditedFallback ? (edits[p.uuid] == nil) : false,
                      rating: p.rating)
            }
        }
    }

    /// L3 cross-time pass: dHash-candidate + neural feature-print confirmation
    /// over the chosen source. Heavier than the burst scan — shows progress.
    private func scanLookAlikes(source: ScanSource, captureDates: DateInterval?) async {
        progress = .fetching
        defer { isScanning = false; progress = .idle; progressFraction = nil }

        let opts = Self.scanFetchOptions(for: .lookAlikes, includeVideo: includeVideo)
        // Bail BEFORE the state wipe (see scan()) — a scan that never ran must
        // leave the previous session's review state untouched.
        guard let result = fetchAssets(source: source, captureDates: captureDates, options: opts) else {
            // The defer wipes `progress` on return, so the album-gone message must
            // travel via the one-shot notice or the user never sees why nothing ran.
            scanNotice = .albumGone
            return
        }
        snapshotSource = ScanSnapshot.Source(source)
        reviewSource = source
        reviewCaptureDates = captureDates

        invalidateReviewAlbums()
        await LookAlikeScanner.clearCache()   // pixels may have changed since last scan
        groups = []
        categories = []
        facesApplied = false
        displayRotation = [:]   // Pass 2a: rotations don't survive a rescan
        exactDupeGroupIDs = []  // stale exact verdicts never outlive a rescan
        uniqueMetadataWithheld = 0
        uniqueMetadataUndetermined = 0
        uniqueMetadataIDs = []
        knownCarryingIDs = []
        undeterminedIDs = []
        pairedVideoUndeterminedAssets = []

        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { a, _, _ in assets.append(a) }
        // FIX 1 — Live Photo paired-video guard (off the main actor; see scan()).
        var pairedVideoUndetermined: [PHAsset] = []
        if includeVideo {
            (assets, pairedVideoUndetermined) = await excludeLivePhotoPairedVideos(assets)
        }
        pairedVideoUndeterminedAssets = pairedVideoUndetermined
        var map: [String: PHAsset] = [:]
        map.reserveCapacity(assets.count)
        for a in assets { map[a.localIdentifier] = a }
        photoKitImages = makeImageProvider(assetsByID: map)

        await loadEnrichmentIfNeeded(assets: assets)
        if await bailIfCancelled() { return }

        var idGroups = await ScanMode.lookAlikes.scan(itemIdentifiers: assets.map(\.localIdentifier), provider: imageProvider) { [weak self] msg, frac in
            Task { @MainActor in
                self?.progress = PhotoLibraryProgress(msg)
                if let frac { self?.progressFraction = 0.05 + 0.65 * frac }
            }
        }
        if await bailIfCancelled() { return }

        // Same moment, different shape (4:3 + 16:9 saves, dated crops): only
        // with an embedder. Review-only — differing sizes never pass the exact
        // precheck, so nothing here is pre-marked.
        if let embedder = momentEmbedder {
            let grouped = Set(idGroups.flatMap { $0 })
            // Undated assets are skipped: they would all share time zero.
            let items = assets.compactMap { a -> MomentItem? in
                guard a.mediaType == .image, !grouped.contains(a.localIdentifier),
                      let taken = a.creationDate else { return nil }
                return MomentItem(id: a.localIdentifier, takenAt: taken.timeIntervalSince1970,
                                  width: a.pixelWidth, height: a.pixelHeight)
            }
            let candidates = momentShapeCandidates(items)
            if !candidates.isEmpty {
                idGroups += await MomentShapeScanner.confirm(candidates, provider: imageProvider,
                                                             embedder: embedder)
                if await bailIfCancelled() { return }
            }
        }

        let raw = idGroups.compactMap { ids -> [Photo]? in
            let photos = ids.compactMap { map[$0] }.map { makePhoto(from: $0) }
                .sorted { $0.takenAt < $1.takenAt }
            return photos.count >= 2 ? photos : nil
        }
        // Document protection + sharpness ranking over the cluster members only.
        let resourcePhotos = await prepareAssetMetadata(raw)
        if await bailIfCancelled() { return }
        let enriched = await enrichFlags(resourcePhotos) { done, total in
            self.progress = .verifying(done, total)
            if total > 0 { self.progressFraction = 0.7 + 0.15 * Double(done) / Double(total) }
        }
        if await bailIfCancelled() { return }
        var built = PhotoLibraryScanRules.reviewGroups(enriched)

        // Exact-duplicate pass: the ONLY source of pre-marked deletions.
        // Local array, single publish — same reasoning as scan().
        let exact = await detectExactDuplicates(in: built, fracBase: 0.85, fracSpan: 0.1)
        built = await seedExactRejections(in: built, exact: exact, fracBase: 0.95, fracSpan: 0.05)
        if await bailIfCancelled() { return }
        groups = built
        exactDupeGroupIDs = exact

        progressFraction = 1.0
        hasScanned = true
        scanChangeToken = PhotoLibraryChangeToken.currentData()
        scanNotice = .scanFinished(count: groups.count, pairedVideosSkipped: pairedVideoUndetermined.count)
        await releaseScanCaches()
        // Unguarded variant: this pipeline's own defer hasn't cleared
        // `isScanning` yet, and `groups` is complete here by construction.
        saveSnapshotIgnoringScanState()
    }

    /// "Similar sets": find sets of photos you took of the same thing — several
    /// near-same shots (like three poses of the same cat) — by clustering the
    /// chosen source on visual similarity (looser than Look-alikes), then naming
    /// each set from its Vision content tags (named by the on-device model if available).
    /// The macOS app browses sets; a session without an enrichment port flags
    /// their members so a shell can review them (`deleteReviewed(in:)`).
    private func scanSimilarSets(source: ScanSource, captureDates: DateInterval?) async {
        progress = .fetching
        defer { isScanning = false; progress = .idle; progressFraction = nil }

        let opts = Self.scanFetchOptions(for: .similarSets, includeVideo: includeVideo)
        // Bail BEFORE the state wipe (see scan()) — a scan that never ran must
        // leave the previous session's review state untouched.
        guard let result = fetchAssets(source: source, captureDates: captureDates, options: opts) else {
            // The defer wipes `progress` on return, so the album-gone message must
            // travel via the one-shot notice or the user never sees why nothing ran.
            scanNotice = .albumGone
            return
        }
        snapshotSource = ScanSnapshot.Source(source)
        reviewSource = source
        reviewCaptureDates = captureDates

        invalidateReviewAlbums()
        await LookAlikeScanner.clearCache()   // pixels may have changed since last scan
        groups = []
        categories = []
        photoKitImages = makeImageProvider(assetsByID: [:])
        facesApplied = false
        displayRotation = [:]   // Pass 2a: rotations don't survive a rescan
        exactDupeGroupIDs = []  // stale exact verdicts never outlive a rescan
        uniqueMetadataWithheld = 0
        uniqueMetadataUndetermined = 0
        uniqueMetadataIDs = []
        knownCarryingIDs = []
        undeterminedIDs = []
        pairedVideoUndeterminedAssets = []

        var assets: [PHAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { a, _, _ in assets.append(a) }
        // FIX 1 — Live Photo paired-video guard (off the main actor; see scan()).
        var pairedVideoUndetermined: [PHAsset] = []
        if includeVideo {
            (assets, pairedVideoUndetermined) = await excludeLivePhotoPairedVideos(assets)
        }
        pairedVideoUndeterminedAssets = pairedVideoUndetermined
        var map: [String: PHAsset] = [:]
        map.reserveCapacity(assets.count)
        for a in assets { map[a.localIdentifier] = a }
        photoKitImages = makeImageProvider(assetsByID: map)

        await loadEnrichmentIfNeeded(assets: assets)
        if await bailIfCancelled() { return }

        // Cluster the library at the "same scene, different moment" band — looser
        // than Look-alikes (which is now ≈identical only), so pose/angle changes
        // still group (cats ≈0.3 feature distance land here, not in Look-alikes).
        let idGroups = await ScanMode.similarSets.scan(
            itemIdentifiers: assets.map(\.localIdentifier), provider: imageProvider
        ) { [weak self] msg, frac in
            Task { @MainActor in
                self?.progress = PhotoLibraryProgress(msg)
                if let frac { self?.progressFraction = 0.05 + 0.6 * frac }
            }
        }
        if await bailIfCancelled() { return }

        // Build the qualifying buckets first (cheap, main-actor), THEN name them
        // with bounded concurrency. Each name awaits a Vision classify plus an
        // on-device language-model call (Foundation Models), so a serial loop over
        // hundreds of buckets is a long dead tail after all pixel work is done.
        // Calls overlap fine — run ~4 in flight while preserving display order.
        struct PendingSet { let photos: [Photo]; let rep: String? }
        var pending: [PendingSet] = []
        for ids in idGroups {
            if await bailIfCancelled() { return }
            let photos = ids.compactMap { map[$0] }.map { makePhoto(from: $0) }
                .sorted { $0.takenAt < $1.takenAt }
            guard photos.count >= 2 else { continue }
            pending.append(PendingSet(photos: photos, rep: photos.first.map(\.uuid)))
        }
        if enrichmentPort == nil {
            let resourcePhotos = await prepareAssetMetadata(pending.map(\.photos))
            if await bailIfCancelled() { return }
            let flagged = await flagSetMembers(resourcePhotos)
            if await bailIfCancelled() { return }
            pending = flagged.map { PendingSet(photos: $0, rep: $0.first.map(\.uuid)) }
        }
        // Naming follows the member flag pass when one ran.
        let namingBase = enrichmentPort == nil ? 0.75 : 0.65
        var names = [String?](repeating: nil, count: pending.count)
        let total = pending.count
        let provider = imageProvider
        let enrichmentPort = self.enrichmentPort
        let namingLanguage = self.namingLanguage
        let fallbackSetName = self.fallbackSetName
        var done = 0
        await withTaskGroup(of: (Int, String).self) { group in
            var next = 0
            let limit = 4
            let flag = abortFlag
            func add() {
                while !flag.isSet, !Task.isCancelled, next < pending.count {
                    let idx = next; let rep = pending[next].rep; next += 1
                    group.addTask { (idx, await PhotoLibrarySession.setName(itemIdentifier: rep, provider: provider, enrichmentPort: enrichmentPort, namingLanguage: namingLanguage, fallbackSetName: fallbackSetName)) }
                    return
                }
            }
            for _ in 0..<limit { add() }
            for await (idx, name) in group {
                names[idx] = name
                done += 1
                if done % 5 == 0 {
                    progress = .naming(done, total)
                    progressFraction = namingBase + (1 - namingBase) * Double(done) / Double(max(total, 1))
                }
                add()
            }
        }
        if await bailIfCancelled() { return }
        categories = zip(pending, names)
            .map { CategoryBucket(label: $0.1 ?? fallbackSetName, photos: $0.0.photos) }
            .sorted { $0.count > $1.count }

        progressFraction = 1.0
        hasScanned = true
        scanChangeToken = PhotoLibraryChangeToken.currentData()
        scanNotice = .scanFinished(count: categories.count, pairedVideosSkipped: pairedVideoUndetermined.count)
        await releaseScanCaches()
        // Unguarded variant: this pipeline's own defer hasn't cleared
        // `isScanning` yet, and `groups` is complete here by construction.
        saveSnapshotIgnoringScanState()
    }

    /// Set members get the same per-member flag pass as group members (edited
    /// fallback when the sidecar is untrusted, document check with degraded
    /// marking, sharpness), so a set photo's protection is determined like any
    /// group photo's instead of staying unverifiable.
    ///
    /// Only for a session without an enrichment port: that configuration (the
    /// iOS app) reviews and removes from sets, and it is the same predicate that
    /// already reads set members' resource metadata above. The macOS app always
    /// supplies its port, browses sets without removing from them, and keeps its
    /// set scan's cost and results unchanged.
    func flagSetMembers(_ sets: [[Photo]]) async -> [[Photo]] {
        guard enrichmentPort == nil else { return sets }
        return await enrichFlags(sets) { done, total in
            self.progress = .verifying(done, total)
            if total > 0 { self.progressFraction = 0.65 + 0.1 * Double(done) / Double(total) }
        }
    }

    /// Name a set from the Vision tags of its representative frame, prettified by
    /// the on-device model when available; otherwise the top tag (or a localized fallback).
    /// Nonisolated so the naming pass can run these concurrently off the main
    /// actor — the representative asset is resolved by the caller.
    private nonisolated static func setName(itemIdentifier: String?,
                                            provider: any ImageProvider, enrichmentPort: (any PhotoLibraryEnrichmentPort)?,
                                            namingLanguage: String, fallbackSetName: String) async -> String {
        guard let itemIdentifier else { return fallbackSetName }
        let tags = await CategoryScanner.labels(for: itemIdentifier, provider: provider)
        guard let top = tags.first else { return fallbackSetName }
        if let pretty = await enrichmentPort?.setName(tags: tags, language: namingLanguage) { return pretty }
        return CategoryScanner.displayName(top)
    }

    /// Promote a frame to keeper: clear its rejection AND set it as keeper ★.
    /// ⏎ action in grid and loupe.
    public func promote(group groupID: ReviewGroup.ID, to photoID: String) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        // Core `nominateAction` is the whole verb: nil when the frame is not
        // one of this group's (a stale focus used to write a foreign uuid into
        // `keeperID`), otherwise keeper := frame, that frame un-marked and
        // nothing else, its provenance dropped, and the ⇧X override dropped
        // once no protected frame is marked any more. Never widens a deletion.
        guard let next = nominateAction(photos: groups[i].photos,
                                        current: markSnapshot(i), to: photoID) else { return }
        applyMarks(next, to: i)
        scheduleSnapshotSave()
    }

    private func markSnapshot(_ i: Int) -> GroupMarkSnapshot {
        GroupMarkSnapshot(keeperID: groups[i].keeperID, rejected: groups[i].rejected,
                          autoSeeded: groups[i].autoSeeded,
                          includeProtected: groups[i].includeProtected)
    }

    private func applyMarks(_ m: GroupMarkSnapshot, to i: Int) {
        groups[i].keeperID = m.keeperID
        groups[i].rejected = m.rejected
        groups[i].autoSeeded = m.autoSeeded
        groups[i].includeProtected = m.includeProtected
    }

    /// "Keep only this one" — ⇧K in grid and loupe.
    ///
    /// One keystroke for the thing the owner was doing with four: in a group of
    /// five, nominate the focused frame AND mark the rest. K : ⇧K :: X : ⇧X.
    /// It never passes through D's "everything is marked" state, because the
    /// keeper is nominated and excluded in the SAME transition.
    ///
    /// MARKING ONLY. Nothing is deleted here; the pre-commit sheet is still the
    /// only door to `performChanges`.
    ///
    /// UNDO: ⇧K again on the same frame, with nothing else touched in between,
    /// puts the group back EXACTLY as it was — keeper, marks, provenance and
    /// override (Core `keepOnlyUndoTarget`; returns true when that happened).
    /// The earlier wording here said "K or A undo it the ordinary way", which
    /// was not true: K un-marks one frame and leaves the others marked, and A
    /// clears everything including ⇧X marks ⇧K had deliberately kept. A is
    /// still the "keep them all" exit; it is not a way back.
    ///
    /// The marked set comes from Core `keepOnlyState` → `bulkRejectCandidates`,
    /// the same composition rule `d` and the exact-duplicate auto-seed use, so
    /// this verb never ADDS a mark to a PROTECTED or UNVERIFIABLE frame — and
    /// (ruling 2026-09-18) never REMOVES a protected mark the owner made himself
    /// with ⇧X either: `keepOnlyState` carries those over. Only the frame being
    /// nominated is un-marked, by `promote`'s ordinary rule.
    ///
    /// `includeProtected` therefore keeps following its ONE existing rule — the
    /// override must not outlive its last protected rejection — applied below.
    /// It can only turn the override OFF, and a group that still has a
    /// force-marked protected frame (including one ⇧K just carried over) keeps
    /// it, correctly: that frame still needs the confirmation it was given.
    ///
    /// PROVENANCE: a mark the exact-duplicate pass seeded and ⇧K left standing
    /// stays `autoSeeded` — it is still a byte-verified copy, and the history
    /// should keep saying so ("Same photo") rather than flatten it to "You
    /// marked it". Marks ⇧K ADDS are the user's (`.userRejected`). `promote`
    /// keeps provenance the same way. It only ever shrinks `autoSeeded`.
    @discardableResult
    public func keepOnly(group groupID: ReviewGroup.ID, frame frameID: String) -> Bool {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return false }
        // Core `keepOnlyAction` is the whole verb (membership guard, undo or
        // apply, provenance, override rule, and whether there is anything to
        // remember).
        guard let outcome = keepOnlyAction(photos: groups[i].photos, current: markSnapshot(i),
                                           undo: keepOnlyUndo[groupID], frameID: frameID) else {
            return false
        }
        // Records for groups that no longer exist (committed away, rescanned)
        // can never match again — drop them here rather than let them pile up.
        let live = Set(groups.map(\.id))
        keepOnlyUndo = keepOnlyUndo.filter { live.contains($0.key) }
        defer { scheduleSnapshotSave() }
        switch outcome {
        case .undone(let back):
            applyMarks(back, to: i)
            keepOnlyUndo[groupID] = nil
            return true
        case .applied(let after, let remember):
            applyMarks(after, to: i)
            keepOnlyUndo[groupID] = remember
            return false
        }
    }

    /// Keep the entire group — clear all rejections. `a` key.
    public func keepAll(group groupID: ReviewGroup.ID) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[i].rejected = []
        groups[i].autoSeeded = []   // user overrode — rejections are theirs now
        groups[i].includeProtected = false
        scheduleSnapshotSave()
    }

    /// Toggle keep-all: if there are rejections, clear them; if already clear, re-seed.
    public func toggleKeepAll(group groupID: ReviewGroup.ID) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        if groups[i].rejected.isEmpty {
            // Already keeping all — re-seed. Core `bulkRejectCandidates` is the
            // one composition rule: keeper out, protected out, UNVERIFIABLE out.
            let photos = groups[i].photos
            let keep = photos.first { $0.uuid == groups[i].keeperID } ?? photos[0]
            groups[i].rejected = bulkRejectCandidates(photos: photos, keeperID: keep.uuid)
        } else {
            groups[i].rejected = []
            groups[i].includeProtected = false
        }
        groups[i].autoSeeded = []   // either way this was a user decision
        scheduleSnapshotSave()
    }

    /// Reject whole group: seed rejected = every frame the bulk rule allows.
    /// `d` key. Returns the number of frames it had to LEAVE OUT because they
    /// are unverifiable, so the caller can say so instead of quietly marking
    /// fewer photos than the button promised.
    ///
    /// The button's own words are "Delete every frame in this group (protected
    /// photos stay safe)". Before this, `d` filtered on `!isProtected` only — so
    /// on an Optimize-Mac-Storage library the frames whose originals aren't
    /// local (document eval never ran, `documentEvalDegraded`) went straight
    /// into the delete bucket, unclassified, with the label promising the
    /// opposite. Core `bulkRejectCandidates` is now the single rule.
    @discardableResult
    public func rejectAll(group groupID: ReviewGroup.ID) -> Int {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return 0 }
        // Core `rejectAllAction` is the whole verb: the marks, the cleared
        // provenance, the override that must not outlive its last protected
        // mark (`d` rewrites `rejected` with no protected frame in it), and
        // the count it had to leave out.
        guard let action = rejectAllAction(photos: groups[i].photos,
                                           current: markSnapshot(i)) else { return 0 }
        applyMarks(action.state, to: i)
        scheduleSnapshotSave()
        return action.withheld
    }

    /// Toggle reject-all: if not all non-protected are rejected, reject them;
    /// if already fully rejected, clear all rejections (bulk toggle). `d` key via UI.
    public func toggleDeleteAll(group groupID: ReviewGroup.ID) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        if groups[i].deleteAll {
            // Was fully rejected — clear all.
            groups[i].rejected = []
            groups[i].includeProtected = false
        } else {
            rejectAll(group: groupID)
        }
        scheduleSnapshotSave()
    }

    /// Toggle reject on a single frame. `X` / `⌫` key.
    /// Protected frames: MARKING is a NO-OP (returns false, caller shows hint) —
    /// only the ⇧X/`forceReject` informed-consent path may mark them.
    /// UNVERIFIABLE frames: MARKING is a NO-OP too, but there is no override —
    /// `isEffectiveDeletion` would refuse them even if `rejected` held their
    /// uuid, so letting the insert silently succeed here would arm a mark that
    /// can never fire and no surface explains. UN-marking is the safe
    /// direction and is always allowed regardless of why a frame is blocked; a
    /// force-included frame must never be trapped in the delete bucket.
    /// Returns true if the toggle happened, false if blocked (protected or
    /// unverifiable frame).
    @discardableResult
    public func toggleReject(group groupID: ReviewGroup.ID, frameID: String) -> Bool {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return false }
        guard let p = groups[i].photos.first(where: { $0.uuid == frameID }) else { return false }
        if groups[i].rejected.contains(frameID) {
            groups[i].rejected.remove(frameID)
            groups[i].autoSeeded.remove(frameID)   // a later re-reject is the user's call
            // The group-level override must not outlive its last protected
            // rejection — a lingering flag would silently re-arm the next ⇧X.
            if p.isProtected && groups[i].protectedDeletionCount == 0 {
                groups[i].includeProtected = false
            }
            // Re-nominate when the standing keeper is itself marked. Marking the
            // keeper with nothing left to promote to (the `else` branch below
            // finds no `next`) leaves it nominated AND marked; un-marking some
            // OTHER frame then made that frame the real survivor while the
            // nomination stayed on a photo being deleted. The commit-time gate
            // refuses such a group either way, but leaving the nomination wrong
            // means the gallery badge, the sheet's keeper row and the
            // no-survivor checkbox each describe a different group. Promote the
            // best-ranked unmarked frame — the same rule the marking branch uses.
            if groups[i].rejected.contains(groups[i].keeperID) {
                let remaining = groups[i].photos.filter { !groups[i].rejected.contains($0.uuid) }
                if let next = remaining.max(by: { rankKey($0) < rankKey($1) }) {
                    groups[i].keeperID = next.uuid
                }
            }
        } else {
            if p.isProtected || p.isUnverifiable { return false }   // blocked — caller shows hint
            groups[i].rejected.insert(frameID)
            // If rejecting the current keeper, promote to next best.
            if frameID == groups[i].keeperID {
                let remaining = groups[i].photos.filter { !groups[i].rejected.contains($0.uuid) }
                if let next = remaining.max(by: { rankKey($0) < rankKey($1) }) {
                    groups[i].keeperID = next.uuid
                }
            }
        }
        scheduleSnapshotSave()
        return true
    }

    /// Force-reject a protected frame — the ⇧X informed-consent path.
    /// Caller MUST show confirmation dialog before calling this.
    /// Sets includeProtected=true for this group (flags the group needs confirm on commit).
    ///
    /// Defense in depth, matching `AlbumWriter`'s own "belt AND suspenders"
    /// stance: the caller (`ContentView.handleRejectKey`) never routes an
    /// unverifiable frame here (there is no fact to consent to overriding —
    /// see `Photo.isUnverifiable`), and `isEffectiveDeletion` would refuse it
    /// even if it arrived. This guard means a future caller cannot bypass
    /// either check by calling `forceReject` directly.
    public func forceReject(group groupID: ReviewGroup.ID, frameID: String) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        guard let p = groups[i].photos.first(where: { $0.uuid == frameID }) else { return }
        guard !p.isUnverifiable else { return }
        groups[i].rejected.insert(frameID)
        groups[i].includeProtected = true   // flag: this group now has protected rejections
        // If rejecting the keeper, re-derive keeper from remaining non-rejected frames.
        if frameID == groups[i].keeperID {
            let remaining = groups[i].photos.filter { !groups[i].rejected.contains($0.uuid) }
            if let next = remaining.max(by: { rankKey($0) < rankKey($1) }) {
                groups[i].keeperID = next.uuid
            }
        }
        scheduleSnapshotSave()
    }

    /// Explicit opt-in to include protected frames in the deletion set for this group.
    /// NEVER called by the scanner; UI-only action that requires prior confirmation.
    public func setIncludeProtected(group groupID: ReviewGroup.ID, value: Bool) {
        guard let i = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[i].includeProtected = value
        let protectedIDs = Set(groups[i].photos.filter { $0.isProtected && !$0.isUnverifiable }.map(\.uuid))
        if value {
            // The opt-in must actually mark the frames: rejectAll/toggle paths
            // always exclude protected frames, so without this insertion the
            // amber "Including protected (N)" state was a lie — deletionIDs
            // stayed unchanged and the N frames were silently kept.
            // KNOWN protections only. An unverifiable frame has no fact to
            // consent to overriding, so the informed-consent path cannot reach
            // it (Core `isEffectiveDeletion` would refuse it anyway — this keeps
            // the marks honest instead of showing marks that never commit).
            groups[i].rejected.formUnion(protectedIDs.subtracting([groups[i].keeperID]))
        } else {
            // Removing override: un-reject all protected frames.
            groups[i].rejected.subtract(protectedIDs)
        }
        groups[i].autoSeeded.subtract(protectedIDs)   // these are user decisions
        scheduleSnapshotSave()
    }

    /// On-device Vision pass: score the faces in every cluster member, then
    /// re-pick each keeper to favour the frame where people look their best.
    /// Bounded to cluster members; favorites stay protected.
    public func refineWithFaces() async {
        // Mutually exclusive with scans AND deletes: a refine that completes over
        // a newer scan's groups would re-pick keepers from stale face scores and
        // stomp the scan's progress text; one racing a delete re-crowns keepers
        // in groups the delete is about to rewrite.
        guard !refiningFaces, !isScanning, !isDeleting else { return }
        resetDownloadAccounting()
        refiningFaces = true
        // Fresh abort flag so a prior cancelled scan/refine can't abort this one;
        // cancelScan() sets it and the loop below drains cooperatively.
        abortFlag = AbortFlag()
        defer { refiningFaces = false }

        let members = Array(Set(groups.flatMap { $0.photos.map(\.uuid) })
            .subtracting(faceScores.keys))
        let total = members.count
        progress = .faces(0, total)
        progressFraction = total > 0 ? 0 : nil
        let provider = imageProvider
        var done = 0
        // Bounded concurrency, matching enrichFlags: FaceScorer.score is a
        // network-allowed per-asset fetch, so a serial loop over thousands of
        // iCloud-evicted cluster members ran for hours. 6-wide overlaps the
        // download/decode latency; a stuck asset can't stall the batch (timeout
        // in the provider's faceScoring profile).
        var scores: [String: Double] = [:]
        await withTaskGroup(of: (String, Double).self) { group in
            var next = 0
            let limit = 6
            let flag = abortFlag
            func add() {
                while !flag.isSet, !Task.isCancelled, next < members.count {
                    let id = members[next]; next += 1
                    guard provider.itemIdentifiers.contains(id) else { continue }
                    group.addTask { (id, await FaceScorer.score(itemIdentifier: id, provider: provider)) }
                    return
                }
            }
            for _ in 0..<limit { add() }
            for await (id, score) in group {
                scores[id] = score
                done += 1
                if done % 25 == 0 {
                    progress = .faces(done, total)
                    if total > 0 { progressFraction = Double(done) / Double(total) }
                }
                add()
            }
        }
        // Cache what we computed even on cancel — a re-run resumes on the
        // remaining members (already-scored keys are subtracted at entry).
        for (id, s) in scores { faceScores[id] = s }
        if abortFlag.isSet || Task.isCancelled {
            // Don't re-pick keepers from a partial pass — that would crown frames
            // by incomplete face data. Leave the current keepers untouched.
            progress = .idle
            progressFraction = nil
            return
        }
        groups = PhotoLibraryScanRules.refineWithFaces(groups, scores: faceScores)
        facesApplied = true
        progress = .idle
        progressFraction = nil
        scheduleSnapshotSave()
    }

    // MARK: - Exact-duplicate detection (Part B)

    /// Run the exact-duplicate predicate over the just-built groups to identify
    /// which ones are genuine identical copies (not just bursts). Runs
    /// automatically at the end of `scan()` and `scanLookAlikes()`, on the
    /// local pipeline array — before anything is published to the UI.
    ///
    /// A group qualifies as exact-duplicate when:
    ///   - No member is a video (a single poster frame is not an identity test), AND
    ///   - All members share the same UTI (a RAW+JPEG / original+re-export pair is
    ///     never interchangeable, even when it looks identical), AND
    ///   - All members share the same pixel dimensions, AND
    ///   - The max pairwise dHash Hamming distance == 0, AND
    ///   - The max pairwise feature-print distance ≤ ExactDuplicatePredicate.featureThreshold, AND
    ///   - The SHA-256 of every member's original file is IDENTICAL. This is the
    ///     final, non-perceptual gate: two flat images (white scans, night shots,
    ///     screenshots) can fool BOTH perceptual gates at once, so a "suggest
    ///     delete" verdict is only ever issued on byte-proven copies. Originals
    ///     that aren't local (iCloud-evicted) are never downloaded for this —
    ///     unverifiable means NOT exact.
    ///
    /// The caller stores the result in `exactDupeGroupIDs` for the UI and
    /// AlbumWriter (a cancelled pass returns the partial set; the caller bails
    /// without publishing).
    private func detectExactDuplicates(in snapshot: [ReviewGroup],
                               fracBase: Double = 0.9, fracSpan: Double = 0.1) async -> Set<ReviewGroup.ID> {
        let provider = imageProvider
        let photos = photoKitImages
        let exact = await ExactDuplicatePass.detectExactDuplicates(
            in: snapshot, hasher: OriginalHasher(asset: photos.asset(for:)),
            dHashes: { await LookAlikeScanner.dHashesPublic($0, provider: provider) },
            featureSpread: { ids in
                let spreads = await LookAlikeScanner.featureSpreads([ids], provider: provider) { _, _, _ in }
                return spreads.first ?? nil
            },
            isCancelled: { self.abortFlag.isSet },
            progress: { done, total in
                self.progress = .verifying(done, total)
                if done > 0 { self.progressFraction = fracBase + fracSpan * Double(done) / Double(total) }
            },
            onFinished: { self.progress = .idle })
        return exact
    }

    /// Seed deletion suggestions from the exact-duplicate verdicts — the ONLY
    /// place the app ever pre-marks a frame. For each verified group: reject all
    /// non-keeper, non-protected, non-degraded frames and remember them in
    /// `autoSeeded` so the audit log can attribute them as `.exactDuplicate`.
    /// SLICE-1 INVARIANT: protected frames are NEVER auto-seeded. FIX #4:
    /// degraded-eval frames (iCloud-evicted / timeout) are NEVER auto-seeded.
    ///
    /// LAST GATE: before a candidate is seeded it gets a high-quality document
    /// re-check (`PhotoFlags.isDocumentHiQ`). The browse-time badge runs on
    /// cheap local thumbnails and provably misses documents whose only local
    /// representation is a ~48px micro-thumb — the suggestion path must judge
    /// on real pixels. A confirmed document flips the frame to protected; an
    /// unverifiable one (nil) is simply not seeded. Exact groups are rare, so
    /// the extra fetches cost nothing overall.
    /// Seeds into the LOCAL pipeline array, never the published `groups`: the
    /// hi-q document re-checks suspend for up to 30 s each, and a seeder that
    /// wrote through published state across those awaits could override user
    /// decisions made in the meantime (or trap on indices a mid-scan delete
    /// shifted). The caller publishes the returned array exactly once.
    private func seedExactRejections(in built: [ReviewGroup],
                                     exact: Set<ReviewGroup.ID>,
                                     fracBase: Double, fracSpan: Double) async -> [ReviewGroup] {
        let provider = imageProvider
        let photos = photoKitImages
        let metadata = PhotoKitMetadataProbe(
            asset: photos.asset(for:), snapsiftTitles: albumTitles.allTitles,
            descriptions: { await self.libraryDescriptions(for: $0) })
        let result = await ExactDuplicatePass.seedExactRejections(
            in: built, exact: exact, metadataProbe: metadata,
            documentCheck: { id in
                // Preserve the old absent-asset branch. The preceding byte pass
                // cannot certify a missing asset, so it never seeds this case.
                guard provider.itemIdentifiers.contains(id) else { return false }
                return await PhotoFlags.isDocumentHiQ(id, provider: provider)
            },
            isCancelled: { self.abortFlag.isSet },
            progress: { done, total in
                self.progress = .verifying(done, total)
                self.progressFraction = fracBase + fracSpan * Double(done) / Double(total)
            },
            onMetadataWithheld: { id, fullyDetermined in
                self.uniqueMetadataWithheld += 1
                if fullyDetermined { self.uniqueMetadataIDs.insert(id) }
            },
            onMetadataUndetermined: { id in
                self.uniqueMetadataUndetermined += 1
                self.undeterminedIDs.insert(id)
            },
            onKnownCarrying: { id in
                self.knownCarryingIDs.insert(id)
            })
        return result.groups
    }

    /// The enrichment port answers when present; otherwise `descriptionSource`
    /// (iOS captions); otherwise nil — undetermined, which withholds the seed.
    func libraryDescriptions(for uuids: [String]) async -> [String: Bool]? {
        if let enrichmentPort { return await enrichmentPort.descriptions(for: uuids) }
        return await descriptionSource?(uuids)
    }

    /// Groups whose surviving keeper no longer resolves in the LIVE library.
    /// Used by the pre-commit sheet so the confirmation surface can say why a
    /// group is being skipped, before the user commits — `commitSweepDecision`
    /// enforces the same rule again at the last moment, because the sheet can
    /// sit open for a long time.
    public func withdrawnGroupIDs() async -> [ReviewGroup.ID: GroupWithdrawal] {
        await withdrawnGroupIDs { self.groups }
    }

    /// The same check over review groups the shell holds itself (for example
    /// similar sets reviewed as groups), for `deleteReviewed(in:)`.
    public func withdrawnGroupIDs(for reviewGroups: [ReviewGroup]) async -> [ReviewGroup.ID: GroupWithdrawal] {
        await withdrawnGroupIDs { reviewGroups }
    }

    /// `current` is read before and after the live fetch, as the session's
    /// own groups may change while it runs.
    private func withdrawnGroupIDs(
        _ current: () -> [ReviewGroup]
    ) async -> [ReviewGroup.ID: GroupWithdrawal] {
        // EVERY survivor, not just the nominated keeper: the gate asks whether
        // ANYTHING this group promises to leave behind still exists, and an id
        // that was never fetched is indistinguishable from one that is gone.
        var survivorsByGroup: [ReviewGroup.ID: [Photo]] = [:]
        for g in current() where !g.deletionIDs.isEmpty {
            survivorsByGroup[g.id] = survivors(photos: g.photos, rejected: g.rejected,
                                               includeProtected: g.includeProtected)
        }
        let ids = Array(Set(survivorsByGroup.values.flatMap { $0.map(\.uuid) }))
        guard !ids.isEmpty else { return [:] }
        let found = await effects.liveIDs(ids)
        var out: [ReviewGroup.ID: GroupWithdrawal] = [:]
        for g in current() where survivorsByGroup[g.id] != nil {
            if let reason = groupWithdrawalReason(photos: g.photos, keeperID: g.keeperID,
                                                  rejected: g.rejected,
                                                  includeProtected: g.includeProtected,
                                                  resolved: found) {
                out[g.id] = reason
            }
        }
        return out
    }

    // MARK: - Deletion-intent journal

    /// Reconcile a journal left behind by an interrupted commit. Call once at
    /// launch. Anything it books is verified against the live library first: a
    /// journalled asset that still EXISTS was never deleted (the system
    /// confirmation was cancelled, or the process died before performChanges),
    /// and inventing history is worse than missing it. Publishes a count so the
    /// view can say so — a history that silently repaired itself is still a
    /// history the user had no reason to trust.
    ///
    /// "Cannot see" is not "gone": without full read-write Photos access the
    /// journal is left in place and nothing is fetched (Core
    /// `journalReconcile`). Shells call this again whenever authorization
    /// changes, so a journal deferred at launch does not wait for a relaunch.
    /// Never while a commit is in flight: its own intent is in the journal and
    /// its photos are still there — reconciling then would book nothing and
    /// clear it.
    public func reconcileDeletionJournal() {
        guard !isDeleting else { return }
        let access = DeletionAuditLog.PhotoAccess(
            photoKitRawValue: PHPhotoLibrary.authorizationStatus(for: .readWrite).rawValue)
        let recovered = history.reconcile(access: access) { ids in
            var existing: Set<String> = []
            let opts = PHFetchOptions()
            opts.includeAllBurstAssets = true
            PHAsset.fetchAssets(withLocalIdentifiers: ids, options: opts)
                .enumerateObjects { a, _, _ in existing.insert(a.localIdentifier) }
            return existing
        }
        if let recovered, recovered > 0 { journalRecoveredCount = recovered }
    }

    // MARK: - Scan snapshot (cross-launch persistence)

    private func makeSnapshot() -> ScanSnapshot {
        ScanSnapshot(
            schema: ScanSnapshot.currentSchema,
            kind: lastScanKind.rawValue,
            sourceID: snapshotSource.albumID,
            source: snapshotSource,
            captureDates: reviewCaptureDates,
            timestamp: Date(),
            // Persist the SCAN's reference token verbatim, never a fresh "now"
            // read — see `scanChangeToken`. A debounced decision-save must not
            // re-bless verdicts against a library that changed since the scan.
            changeToken: scanChangeToken,
            groups: groups.map { g in
                ScanSnapshot.Group(photos: g.photos,
                                   keeperID: g.keeperID,
                                   rejected: Array(g.rejected),
                                   autoSeeded: Array(g.autoSeeded),
                                   confidentDupe: g.confidentDupe,
                                   exact: exactDupeGroupIDs.contains(g.id))
            },
            categories: categories.map { ScanSnapshot.Category(label: $0.label, photos: $0.photos) }
        )
    }

    /// Advance the staleness reference token AFTER one of snapsift's own library
    /// mutations (album membership write, rotation save, delete). If the snapshot
    /// was current going into the write, the ONLY change in the library is ours
    /// and the verdicts remain valid, so we move the reference to the post-write
    /// state — otherwise a relaunch would treat our own write as a verdict-
    /// invalidating external mutation and needlessly drop every exact pre-mark.
    /// If it was already stale, we leave it stale (an external edit still stands).
    private func restampTokenAfterOwnWrite(wasCurrent: Bool, ourIDs: Set<String>) {
        guard wasCurrent, let before = scanChangeToken else { return }
        // ONLY when our write was the only thing that happened. An album write
        // over 121K assets runs for tens of seconds; an edit syncing in from an
        // iPhone during that window used to be stamped over as "ours", and the
        // next launch then skipped the very re-check that exists to catch it.
        guard !externalChangesHappened(since: before, ourIDs: ourIDs) else { return }
        scanChangeToken = PhotoLibraryChangeToken.currentData()
    }

    /// Did anything OTHER than our own write touch the library since `token`?
    /// Any doubt answers YES: a token we can't decode, an API that refuses the
    /// query, a too-old token — all mean "don't move the staleness anchor",
    /// which costs a rescan prompt and never costs a missed protection.
    private func externalChangesHappened(since tokenData: Data, ourIDs: Set<String>) -> Bool {
        guard let token = try? NSKeyedUnarchiver.unarchivedObject(
                ofClass: PHPersistentChangeToken.self, from: tokenData) else { return true }
        var inserted: Set<String> = [], updated: Set<String> = [], deleted: Set<String> = []
        do {
            let changes = try PHPhotoLibrary.shared().fetchPersistentChanges(since: token)
            for change in changes {
                guard let details = try? change.changeDetails(for: .asset) else { continue }
                inserted.formUnion(details.insertedLocalIdentifiers)
                updated.formUnion(details.updatedLocalIdentifiers)
                deleted.formUnion(details.deletedLocalIdentifiers)
            }
        } catch {
            return true
        }
        return !ownWriteOnly(inserted: inserted, updated: updated,
                             deleted: deleted, ourIDs: ourIDs)
    }

    /// Persist the current review state immediately (after deletes, album
    /// writes, rotation saves). Writes are serialized through ScanSnapshotStore
    /// (see saveAsync) so a newer snapshot can never be overwritten by an older
    /// one still in flight.
    ///
    /// Refuses to write while a scan is rebuilding `groups`: an async caller
    /// resuming mid-scan (writeAlbums holds an await across performChanges for
    /// tens of seconds; rotation save likewise) would otherwise serialize the
    /// WIPED state over last-scan.json — the sole store of the user's review
    /// decisions — and a subsequent cancel/crash would restore nothing. The
    /// scan pipelines persist their own completed state via the unguarded
    /// variant below (their `defer` hasn't cleared `isScanning` yet at that
    /// point). Skipping is safe for every guarded caller: the scan that
    /// preempted them ends with its own fresh save.
    public func saveSnapshotNow() {
        guard !isScanning else { return }
        saveSnapshotIgnoringScanState()
    }

    /// Unguarded write for the scan pipelines' natural end, where `groups` is
    /// fully rebuilt but `isScanning` is still true. Everyone else goes through
    /// `saveSnapshotNow()`.
    private func saveSnapshotIgnoringScanState() {
        guard hasScanned else { return }
        snapshotSaveTask?.cancel()
        lastSnapshotWrite = Date()
        let snap = makeSnapshot()
        // The inner Task must close over an immutable LOCAL, not over the outer
        // closure's captured `self`: referencing the capture directly from the
        // concurrently-executing Task is "reference to captured var 'self' in
        // concurrently-executing code" under Swift 5.10 (the CI toolchain), and
        // moving `[weak self]` onto the Task instead just trades that for an
        // implicit strong capture in the outer closure. One `let` settles both.
        snapshotStore.saveAsync(snap) { [weak self] ok in
            let model = self
            Task { @MainActor in model?.noteSnapshotWrite(succeeded: ok) }
        }
    }

    /// Synchronous flush for app termination: the debounced/async save can't be
    /// relied on to finish as the process exits, so ⌘Q inside the debounce window
    /// would otherwise drop the tail of the session. Writes on the calling actor so
    /// it completes before the app dies.
    public func flushSnapshotSync() {
        // Not during a delete either: `groups` still shows the pre-delete marks
        // while performChanges runs, so a ⌘Q flush would persist a snapshot
        // claiming photos exist (and are marked) that Photos just removed.
        // `deleteReviewed` writes its own fresh snapshot when it finishes.
        guard hasScanned, !isScanning, !isDeleting else { return }
        snapshotSaveTask?.cancel()
        snapshotStore.saveSync(makeSnapshot())
    }

    /// Record a save outcome. On failure, raise a one-shot disk-full notice (the
    /// view localizes and banners it) so the user can free space before quitting;
    /// on success, clear the latch so a later relapse re-notifies.
    private func noteSnapshotWrite(succeeded: Bool) {
        if succeeded {
            snapshotWriteFailedNotified = false
        } else if !snapshotWriteFailedNotified {
            snapshotWriteFailedNotified = true
            snapshotSaveFailedNotice = true
        }
    }

    /// Persist after a decision change, debounced so a burst of keystrokes
    /// (x x x j x…) writes once, not per key.
    public func scheduleSnapshotSave() {
        guard hasScanned, !isScanning else { return }
        // Max-deferral cap: a keystroke cadence faster than the debounce interval
        // re-arms the timer on every key and would defer persistence indefinitely.
        // Once enough time has passed since the last save, force one now regardless
        // of the ongoing burst so a long uninterrupted run can't go unpersisted.
        if Date().timeIntervalSince(lastSnapshotWrite) > 15 {
            saveSnapshotNow()
            return
        }
        snapshotSaveTask?.cancel()
        snapshotSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            // Re-check at fire time: if a scan started inside the debounce
            // window, `groups` is already wiped — persisting now would destroy
            // the previous snapshot. Same for a delete: mid-performChanges the
            // groups still show pre-delete marks for photos Photos is removing;
            // deleteReviewed writes its own fresh snapshot when it finishes.
            guard self?.isScanning == false, self?.isDeleting == false else { return }
            self?.saveSnapshotNow()
        }
    }

    /// Missing live answers remain undetermined; commit guards never infer pristine.
    private func currentEditedFlags(for targets: [(uuid: String, asset: PHAsset)]) async -> [String: Bool] {
        guard !targets.isEmpty else { return [:] }
        if let flags = await enrichmentPort?.editedFlags(for: targets) { return flags }
        var out: [String: Bool] = [:]
        for target in targets {
            if let flag = await effects.editedFallback(target.asset) { out[target.uuid] = flag }
        }
        return out
    }

    /// Restore decisions, demoting stale app verdicts and reapplying live protection.
    @discardableResult
    public func restoreSnapshot(quiet: Bool = false) async -> Bool {
        guard !isScanning, groups.isEmpty, categories.isEmpty else { return false }

        // Load + JSON-decode the snapshot and resolve every asset OFF the main
        // actor: a whole-library snapshot is multi-MB JSON and
        // fetchAssets(withLocalIdentifiers:) over tens of thousands of IDs blocks
        // for seconds — on .onAppear that beachballed every launch.
        enum RestoreLoad { case none, unreadable, ok(ScanSnapshot, [String: PHAsset]) }
        let snapshotStore = self.snapshotStore
        let fetchSnapshotAssets = effects.fetchSnapshotAssets
        let loaded: RestoreLoad = await Task.detached(priority: .userInitiated) {
            switch snapshotStore.loadOutcome() {
            case .none: return .none
            case .unreadable: return .unreadable
            case .ok(let snap):
                let allIDs = Set(snap.groups.flatMap { $0.photos.map(\.uuid) }
                    + snap.categories.flatMap { $0.photos.map(\.uuid) })
                guard !allIDs.isEmpty else { return .none }
                let map = fetchSnapshotAssets(Array(allIDs))
                return .ok(snap, map)
            }
        }.value
        // A corrupt session file must never masquerade as "nothing to restore"
        // (that reads as silent loss of every review decision — because it is);
        // the store moved the bytes aside for post-mortem, the banner says so.
        if case .unreadable = loaded {
            snapshotUnreadableNotice = true
            return false
        }
        guard case .ok(let snap, let map) = loaded else { return false }
        // RE-CHECK the entry guards after the await gap: a scan (or another
        // restore) started meanwhile must win over this now-stale snapshot rather
        // than be clobbered by it.
        guard !isScanning, groups.isEmpty, categories.isEmpty else { return false }

        // A stale change token means the library was mutated after the scan —
        // scan-time verdicts (byte-verified exact, protection flags) can no
        // longer be trusted for DELETION. The user's own marks are theirs to
        // keep, but every APP-seeded suggestion is dropped and the exact
        // badges are cleared; a rescan re-proves them. Doctrine: pre-marks may
        // only exist while their byte-verified verdict is known-current.
        let tokenCurrent = PhotoLibraryChangeToken.isCurrent(snap.changeToken)

        // Refresh the cheap live flags from the re-fetched assets: a photo
        // favorited OR edited since the scan must be protected NOW, not as of
        // the snapshot (isFavorite is a prefetched property; `edited` is one
        // batched sidecar query — see currentEditedFlags) — only isDocument
        // (Vision, pixels) still needs a rescan. When the token is stale we
        // re-check `edited` for the frames the user REJECTED, so a frame
        // edited after being rejected re-protects itself instead of surviving
        // inside the delete bucket.
        // ESTABLISH LIBRARY IDENTITY, exactly as a fresh scan does. Without
        // this the restore path left `libraryIdentity` at its initial
        // `.unverified(.pathUnknown)`: every launch that rehydrated a snapshot
        // showed "can't confirm which Photos library this Mac is using" forever
        // (a warning about nothing, which teaches people to dismiss the degraded
        // bar), and `currentEditedFlags` below — plus the one at commit time —
        // skipped the batched sidecar query for a sequential per-asset XPC round
        // trip. On a 121K library, restore-without-rescan is the NORMAL launch.
        //
        // Runs before the first `currentEditedFlags` call so that call already
        // benefits, and before the guard re-check so an interleaved scan still
        // wins. `map` holds the live assets; the probe uses the newest few.
        await verifyLibraryIdentity(sample: Array(map.values))
        guard !isScanning, groups.isEmpty, categories.isEmpty else { return false }

        var editedNowByID: [String: Bool] = [:]
        if !tokenCurrent {
            let recheckTargets: [(uuid: String, asset: PHAsset)] = snap.groups.flatMap { gs in
                let rejectedSet = Set(gs.rejected)
                return gs.photos.compactMap { p -> (uuid: String, asset: PHAsset)? in
                    guard rejectedSet.contains(p.uuid), !p.edited,
                          let asset = map[p.uuid] else { return nil }
                    return (p.uuid, asset)
                }
            }
            editedNowByID = await currentEditedFlags(for: recheckTargets)
            // Same rule as after the snapshot load: a scan that started during
            // the await gap wins over this now-stale restore.
            guard !isScanning, groups.isEmpty, categories.isEmpty else { return false }
        }

        let restored = snap.restored(liveFavorites: map.mapValues(\.isFavorite),
                                     editedNow: editedNowByID, tokenCurrent: tokenCurrent,
                                     liveRatings: map.mapValues { $0.rating.rawValue })
        guard applyRestoredSnapshot(snap, restored: restored, assetsByID: map,
                                    albums: albums, tokenCurrent: tokenCurrent) else { return false }
        if !quiet {
            scanNotice = PhotoLibraryChangeToken.isCurrent(snap.changeToken)
                ? .restored(groups.isEmpty ? categories.count : groups.count)
                : .restoredStale
        }
        return true
    }

    /// Publish an already-resolved snapshot without fetching from Photos.
    @discardableResult
    func applyRestoredSnapshot(_ snap: ScanSnapshot, restored: RestoredScanSnapshot,
                               assetsByID: [String: PHAsset], albums: [AlbumItem],
                               tokenCurrent: Bool) -> Bool {
        let restoredGroups = restored.groups
        let exactIDs = restored.exactIDs
        let restoredCats = restored.categories
        let staleClearedSeeds = restored.staleClearedSeeds
        let vanishedMarks = restored.vanishedMarks
        guard !restoredGroups.isEmpty || !restoredCats.isEmpty else { return false }

        photoKitImages = makeImageProvider(assetsByID: assetsByID)
        groups = restoredGroups
        exactDupeGroupIDs = exactIDs
        categories = restoredCats
        hasScanned = true
        // Rehydrate the scan kind so a later makeSnapshot round-trips it and the
        // stale-restore bar's Rescan re-runs the same kind of scan.
        if let kind = ScanKind(rawValue: snap.kind) { lastScanKind = kind }
        // Standing notice: a stale token silently stripped every app-seeded
        // suggestion above — surface how many so the user isn't left wondering
        // where yesterday's pre-marks went (nil = nothing dropped).
        staleRestoreClearedCount = (!tokenCurrent && staleClearedSeeds > 0) ? staleClearedSeeds : nil
        vanishedMarkCount = vanishedMarks > 0 ? vanishedMarks : nil
        // Carry the ORIGINAL reference token forward so post-restore decision
        // saves preserve the scan's staleness anchor (not "now").
        scanChangeToken = snap.changeToken
        // The snapshot's photos carry the sidecar enrichment from scan time, so
        // quality-based ranking (and the size estimate) is genuinely available —
        // don't show the Full Disk Access hint for a restored session.
        qualityAvailable = restoredGroups.contains { g in
            g.photos.contains { $0.quality > 0 || $0.size > 0 }
        }
        // Keep the saved scope even if the next-scan selection later changes.
        // Restore both next-scan choices to the frozen scope when its source
        // resolves. Missing albums leave both choices unchanged, as with schema 1.
        snapshotSource = snap.savedSource
        reviewSource = snap.restoredReviewSource(albums: albums)
        reviewCaptureDates = snap.restoredCaptureDates
        if let source = snap.restoredSource(albums: albums) {
            scanSource = source
            scanCaptureDates = snap.restoredCaptureDates
        }
        return true
    }

    // MARK: - Album write (Part A + Part B)

    /// Sort the scan result into Photos albums — strictly non-destructive
    /// (membership tags only; originals stay in place).
    ///
    /// Part A: bursts, blurry, and documents albums are always review-only.
    ///         Protected frames never appear in any delete-oriented bucket.
    /// Part B: the exact-duplicates album is the ONLY one where non-keeper,
    ///         deletable frames earn a "suggest delete" badge in the UI.
    /// Part C: the Needs-a-look album collects every unverifiable frame AND
    ///         every paired-video-undetermined asset — never a delete
    ///         suggestion, purely "a human should look at this in Photos.app"
    ///         (ruling, chodaict, 2026-09-16).
    ///
    /// Returns membership counts for the app shell to present.
    @discardableResult
    public func writeAlbums() async throws -> AlbumWriteResult {
        // Return a fully formed banner ("Sorted into albums · nothing new to add")
        // rather than the bare fragment, which reads as an uncapitalized floater.
        // `groups` can be empty while paired-video-undetermined assets are NOT
        // (a scan that found nothing else still owes those videos a home).
        guard !isWritingAlbums, !isDeleting,
              !groups.isEmpty || !pairedVideoUndeterminedAssets.isEmpty else {
            return AlbumWriteResult()
        }
        isWritingAlbums = true
        progress = .writingAlbums
        defer { isWritingAlbums = false; progress = .idle }

        let wasCurrent = PhotoLibraryChangeToken.isCurrent(scanChangeToken)
        let result = try await AlbumWriter.write(
            groups: groups,
            exactGroups: exactDupeGroupIDs,
            assetsByID: photoKitImages.assetsByID,
            extraNeedsLookAssets: pairedVideoUndeterminedAssets,
            // Decides which albums this sort may take members OUT of: only
            // the kinds that reached a verdict on them (Core `scanKindFeeds`
            // — a similar-sets scan writes no album and removes nothing).
            scanKind: AlbumScanKind(rawValue: lastScanKind.rawValue),
            titles: albumTitles
        )
        // A membership-only album write mutates no verdict-relevant state, but it
        // DOES advance the library change token. Move the reference forward (and
        // persist) so this recommended review step doesn't silently strand every
        // byte-verified exact pre-mark behind a "library changed" stale restore.
        // Includes the paired-video-undetermined ids: those got an album write
        // too, so they must count as OUR write for the same reason.
        let ourIDs = Set(groups.flatMap { $0.photos.map(\.uuid) })
            .union(pairedVideoUndeterminedAssets.map(\.localIdentifier))
        restampTokenAfterOwnWrite(wasCurrent: wasCurrent, ourIDs: ourIDs)
        saveSnapshotNow()
        return result
    }

    /// Sort the scan result into Photos albums and report each album outcome.
    /// Retrying reruns the whole pass; membership additions are idempotent, so
    /// albums that already succeeded will report `nothingToAdd` on that retry.
    public func writeAlbumsReport() async -> AlbumWriteReport {
        guard !isWritingAlbums, !isDeleting else { return AlbumWriteReport() }
        guard !groups.isEmpty || !pairedVideoUndeterminedAssets.isEmpty else {
            return .nothingToAdd
        }
        isWritingAlbums = true
        progress = .writingAlbums
        defer { isWritingAlbums = false; progress = .idle }

        let wasCurrent = PhotoLibraryChangeToken.isCurrent(scanChangeToken)
        let report = await AlbumWriter.writeReport(
            groups: groups,
            exactGroups: exactDupeGroupIDs,
            assetsByID: photoKitImages.assetsByID,
            extraNeedsLookAssets: pairedVideoUndeterminedAssets,
            // Decides which albums this sort may take members OUT of: only
            // the kinds that reached a verdict on them (Core `scanKindFeeds`
            // — a similar-sets scan writes no album and removes nothing).
            scanKind: AlbumScanKind(rawValue: lastScanKind.rawValue),
            titles: albumTitles
        )
        // A partial pass may still have changed Photos. Apply the same
        // own-write token and snapshot handling as a successful legacy pass.
        let ourIDs = Set(groups.flatMap { $0.photos.map(\.uuid) })
            .union(pairedVideoUndeterminedAssets.map(\.localIdentifier))
        restampTokenAfterOwnWrite(wasCurrent: wasCurrent, ourIDs: ourIDs)
        saveSnapshotNow()
        return report
    }

    /// Delete every reviewed non-keeper, non-favorite frame via PhotoKit. macOS
    /// shows its own confirmation; items land in Recently Deleted (30 days).
    /// Returns the number actually removed.
    ///
    /// FIX 3 — stale-asset guard: if the library changed since the last scan,
    /// some asset IDs may no longer resolve. Rather than silently dropping them
    /// (which would undercount "Deleted N" and clear groups as if they were gone),
    /// we surface a clear warning and let the caller decide whether to proceed.
    ///
    /// `staleWarning`: non-nil when some IDs could not be resolved. The closure
    /// receives (staleCount, foundCount) and must return `true` to proceed with
    /// the assets that WERE found, or `false` to abort entirely.
    @discardableResult
    public func deleteReviewed(
        staleWarning: ((Int, Int) async -> Bool)? = nil,
        onProtectedDropped: ((Int) -> Void)? = nil,
        onBurstSkipped: ((Int) -> Void)? = nil,
        onUndeterminedSkipped: ((Int) -> Void)? = nil,
        onKeeperMissing: ((Int) -> Void)? = nil,
        onNoSurvivorLeft: ((Int) -> Void)? = nil
    ) async throws -> Int {
        try await commitThroughSession(groups, callbacks: CommitCallbacks(
            staleWarning: staleWarning,
            onProtectedDropped: onProtectedDropped,
            onBurstSkipped: onBurstSkipped,
            onUndeterminedSkipped: onUndeterminedSkipped,
            onKeeperMissing: onKeeperMissing,
            onNoSurvivorLeft: onNoSurvivorLeft,
            onGroupsChanged: { self.groups = $0 }))
    }

    /// Remove the photos marked in review groups the shell holds itself — for
    /// example similar sets reviewed as groups, where every photo starts kept
    /// and `keeperID` only nominates a survivor — through the same commit path
    /// as `deleteReviewed`: busy gating, live re-checks (including this
    /// session's edited re-check), journal, audit, History, the same outcome
    /// callbacks, change-token handling and snapshot save.
    ///
    /// `onGroupsChanged` receives the given groups when the commit-time sweep
    /// unmarks newly protected or undetermined photos, before the outcome
    /// callbacks, even if removal then fails. The session also records those
    /// flags on its similar sets. After a removal, removed photos leave the
    /// session's groups and similar sets (a set left with fewer than two photos
    /// leaves), and the snapshot is saved, so a restore never brings them back.
    @discardableResult
    public func deleteReviewed(
        in reviewGroups: [ReviewGroup],
        staleWarning: ((Int, Int) async -> Bool)? = nil,
        onProtectedDropped: ((Int) -> Void)? = nil,
        onBurstSkipped: ((Int) -> Void)? = nil,
        onUndeterminedSkipped: ((Int) -> Void)? = nil,
        onKeeperMissing: ((Int) -> Void)? = nil,
        onNoSurvivorLeft: ((Int) -> Void)? = nil,
        onGroupsChanged: (([ReviewGroup]) -> Void)? = nil
    ) async throws -> ReviewGroupCommitResult {
        var latest = reviewGroups
        var deletedIDs: [String] = []
        _ = try await commitThroughSession(reviewGroups, callbacks: CommitCallbacks(
            staleWarning: staleWarning,
            onProtectedDropped: onProtectedDropped,
            onBurstSkipped: onBurstSkipped,
            onUndeterminedSkipped: onUndeterminedSkipped,
            onKeeperMissing: onKeeperMissing,
            onNoSurvivorLeft: onNoSurvivorLeft,
            onGroupsChanged: { swept in
                latest = swept
                self.recordSweptFlagsInCategories(swept)
                onGroupsChanged?(swept)
            }), onDeleted: { deletedIDs = $0 })
        let removed = Set(deletedIDs)
        let groups = removed.isEmpty ? latest
            : latest.compactMap { Self.carriedForward($0, removed: removed) }
        return ReviewGroupCommitResult(groups: groups, deletedIDs: deletedIDs)
    }

    /// The one commit path behind both entries. `callbacks` carries the
    /// caller's outcome handlers and its `onGroupsChanged`; the session owns
    /// the rest.
    private func commitThroughSession(
        _ reviewGroups: [ReviewGroup], callbacks: CommitCallbacks,
        onDeleted: (([String]) -> Void)? = nil
    ) async throws -> Int {
        var tokenWasCurrent = false
        let ports = effects.commitPorts(storage, { targets in
            // Optional platform facts, followed by the shared wedge-proof fallback.
            await self.currentEditedFlags(for: targets.map { (uuid: $0.uuid, asset: $0.item) })
        })
        var callbacks = callbacks
        callbacks.onCommittingChanged = { self.isDeleting = $0 }
        callbacks.saveSnapshot = { self.saveSnapshotNow() }
        callbacks.beforeDelete = {
            tokenWasCurrent = PhotoLibraryChangeToken.isCurrent(self.scanChangeToken)
        }
        callbacks.onCommitted = { result in
            self.lastDeleteAuditFailed = result.auditFailed
            onDeleted?(result.deletedIDs)
            self.finishDeletion(removed: Set(result.deletedIDs), tokenWasCurrent: tokenWasCurrent)
        }
        return try await commitOrchestrator.commit(
            groups: reviewGroups,
            isBusy: isScanning || refiningFaces || isDeleting || isWritingAlbums,
            ports: ports,
            callbacks: callbacks)
    }

    /// A shell-held group after a removal: same id, removed photos and their
    /// marks dropped, keeper re-picked if it was removed, protected consent
    /// reset as in `finishDeletion`; nil when fewer than two photos remain.
    private static func carriedForward(_ g: ReviewGroup, removed: Set<String>) -> ReviewGroup? {
        guard let r = regroupAfterDeletion(photos: g.photos, keeperID: g.keeperID,
                                           removed: removed) else { return nil }
        var ng = g
        ng.photos = r.photos
        ng.keeperID = r.keeperID
        ng.rejected = g.rejected.filter { id in r.photos.contains { $0.uuid == id } }
        ng.autoSeeded = g.autoSeeded.intersection(ng.rejected)
        ng.includeProtected = false
        return ng
    }

    /// Protection learned by a commit sweep over shell-held groups also holds
    /// for the same photos in the session's similar sets (and their snapshot).
    /// Flags are only ever added here, never cleared.
    private func recordSweptFlagsInCategories(_ swept: [ReviewGroup]) {
        guard !categories.isEmpty else { return }
        var byID: [String: Photo] = [:]
        for g in swept { for p in g.photos { byID[p.uuid] = p } }
        func merged(_ p: Photo) -> Photo {
            guard let s = byID[p.uuid] else { return p }
            return p.with(favorite: p.favorite || s.favorite, edited: p.edited || s.edited,
                          editedUndetermined: p.editedUndetermined || s.editedUndetermined,
                          rating: max(p.rating, s.rating))
        }
        let updated = categories.map { c -> CategoryBucket in
            let photos = c.photos.map(merged)
            return photos == c.photos ? c : CategoryBucket(id: c.id, label: c.label, photos: photos)
        }
        if updated.map(\.photos) != categories.map(\.photos) { categories = updated }
    }

    private func finishDeletion(removed: Set<String>, tokenWasCurrent: Bool) {
        // Drop deleted frames; a group that loses all but its keeper is resolved.
        // Crucially, carry the user's review decisions forward: a "keep all" or
        // "delete all" group, or a group the scan flagged as not-confident, must
        // keep that state. Rebuilding with defaults silently re-marks protected
        // photos for deletion on the next pass — an accuracy/trust red line.
        // Burst-skipped representatives were NOT deleted, so they must stay in
        // their groups (still marked, so the user is reminded to handle them).
        var survivingExactIDs: Set<ReviewGroup.ID> = []
        groups = groups.compactMap { g -> ReviewGroup? in
            guard let r = regroupAfterDeletion(photos: g.photos,
                                               keeperID: g.keeperID,
                                               removed: removed) else { return nil }
            var ng = ReviewGroup(photos: r.photos, keeperID: r.keeperID)
            ng.confidentDupe = g.confidentDupe
            // Carry forward only the rejections that still exist in the remaining photos.
            ng.rejected = g.rejected.filter { id in r.photos.contains { $0.uuid == id } }
            ng.autoSeeded = g.autoSeeded.intersection(ng.rejected)
            // includeProtected is intentionally NOT carried forward: after a delete
            // pass the protected frames that were opted-in are already gone, and the
            // remaining group should start fresh (default = protected, as always).
            ng.includeProtected = false
            // Rebuilt groups mint fresh UUIDs — remap the exact-duplicate
            // verdicts or every surviving byte-verified group silently loses
            // its badge, album routing, and persisted exact flag.
            if exactDupeGroupIDs.contains(g.id) { survivingExactIDs.insert(ng.id) }
            return ng
        }
        exactDupeGroupIDs = survivingExactIDs
        // Similar sets follow the library too: removed photos leave, and a set
        // left with fewer than two photos leaves the list (ids are kept).
        if !categories.isEmpty {
            categories = categories.compactMap { c -> CategoryBucket? in
                let remaining = c.photos.filter { !removed.contains($0.uuid) }
                guard remaining.count >= 2 else { return nil }
                return remaining.count == c.photos.count ? c
                    : CategoryBucket(id: c.id, label: c.label, photos: remaining)
            }
        }

        // FIX #5 — refresh the Photos snapshot after a successful delete.
        //
        // After the delete pass the Photos snapshot still holds the pre-delete
        // snapshot: any asset that was removed is still in the map (stale), and if
        // the library was mutated by another process between the scan and now there
        // may be IDs in the map that no longer exist. We do a cheap metadata-only
        // re-fetch of all IDs that SURVIVED into the remaining groups and rebuild
        // the map from what actually exists. No pixel/image request; no network.
        //
        // Defensive: any surviving group member whose asset no longer resolves is
        // dropped from the group (the group may then resolve to <2 frames and be
        // removed on the next user-facing rescan — we don't compact further here
        // to avoid introducing a second silent mutation).
        let survivingIDs = Set(groups.flatMap { $0.photos.map(\.uuid) }
            + categories.flatMap { $0.photos.map(\.uuid) })
        if !survivingIDs.isEmpty {
            photoKitImages = makeImageProvider(assetsByID: effects.fetchAssets(Array(survivingIDs)))
        } else {
            photoKitImages = makeImageProvider(assetsByID: [:])
        }

        // Our own delete advanced the library token; move the staleness anchor
        // forward (only when it was current going in) so a relaunch doesn't treat
        // this commit as an external mutation and discard surviving exact marks.
        restampTokenAfterOwnWrite(wasCurrent: tokenWasCurrent, ourIDs: Set(removed))

        // Keep the cross-launch snapshot in lockstep — a relaunch must never
        // resurrect frames that were just deleted.
        saveSnapshotNow()
    }
}

/// PhotoKit-backed effects a `PhotoLibrarySession` delegates to. Internal so the
/// tests can drive the session's commit and flag paths without a Photos library.
@MainActor
struct LibraryEffects {
    typealias EditedNow = @MainActor ([(uuid: String, item: PHAsset)]) async -> [String: Bool]
    /// Commit ports over the session's storage and edited re-check.
    var commitPorts: @MainActor (PhotoLibraryStorage, @escaping EditedNow)
        -> CommitPorts<PHAsset, DeletionSession>
    /// Identifiers that still resolve in the live library (withdrawal check).
    var liveIDs: @Sendable ([String]) async -> Set<String>
    /// Assets for the provider refresh after a commit.
    var fetchAssets: @MainActor ([String]) -> [String: PHAsset]
    /// Snapshot fetch runs off the main actor. Match the scan fetch: without
    /// includeAllBurstAssets, burst sub-frames vanish and restored groups dissolve.
    var fetchSnapshotAssets: @Sendable ([String]) -> [String: PHAsset] = { ids in
        let opts = PHFetchOptions()
        opts.includeAllBurstAssets = true
        let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: opts)
        var map: [String: PHAsset] = [:]
        map.reserveCapacity(fetched.count)
        fetched.enumerateObjects { asset, _, _ in map[asset.localIdentifier] = asset }
        return map
    }
    /// Wedge-proof per-asset edited lookup; nil = could not determine.
    var editedFallback: @Sendable (PHAsset) async -> Bool?

    static var photoKit: LibraryEffects {
        LibraryEffects(
            commitPorts: { storage, editedNow in
                PhotoKitCommitPorts.make(storage: storage, editedNow: editedNow)
            },
            liveIDs: { ids in
                await Task.detached(priority: .userInitiated) {
                    let opts = PHFetchOptions()
                    opts.includeAllBurstAssets = true
                    var live: Set<String> = []
                    PHAsset.fetchAssets(withLocalIdentifiers: ids, options: opts)
                        .enumerateObjects { a, _, _ in live.insert(a.localIdentifier) }
                    return live
                }.value
            },
            fetchAssets: { ids in
                let fetched = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
                var map: [String: PHAsset] = [:]
                map.reserveCapacity(fetched.count)
                fetched.enumerateObjects { asset, _, _ in map[asset.localIdentifier] = asset }
                return map
            },
            editedFallback: { await PhotoKitFlags.editedFallback($0) })
    }
}
