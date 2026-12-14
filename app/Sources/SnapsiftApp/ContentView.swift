import SwiftUI
import SnapsiftPhotoKit
import Photos
import SnapsiftCore
import SnapsiftFolder
import Signet

struct ContentView: View {
    @StateObject private var model = LibraryModel()
    @ObservedObject var folderModel: FolderLibraryModel
    @State private var mode: ScanSource.Kind = .photos
    @State private var photosInitialized = false
    @State private var photosRestoring = false
    @State private var confirmFolderScan = false
    // App-owned Sparkle updater, forwarded here so it can flow through the
    // existing menuBridge/SnapsiftActions bridge below (see Commands.swift).
    // Defaults to unavailable/no-op — set for real by SnapsiftApp on macOS.
    @Environment(\.snapsiftUpdateChecker) private var updateChecker
    @State private var selection: ReviewGroup.ID?
    @State private var categorySelection: CategoryBucket.ID?
    @State private var deleting = false
    @State private var deletingCount = 0          // photos in the in-flight commit (overlay copy)
    @State private var focusedFrame: String?     // uuid of the focused grid cell
    /// Content width GroupReview measured for its justified rows, reported back
    /// so the keyboard handler can walk the SAME geometry the gallery drew
    /// (SPEC §2: ↑/↓ move by row). 0 until the first layout pass.
    @State private var galleryWidth: CGFloat = 0
    /// Measured statusBar height (W1.5) so the "?" cheat sheet can reserve
    /// exactly that much room at its bottom instead of guessing a constant —
    /// the bar's height moves with locale (ja/zh-TW wrap differently) and
    /// Dynamic Type, so a fixed number would drift back out of sync.
    @State private var statusBarHeight: CGFloat = 0
    @State private var previewID: String?        // big-preview overlay (loupe)
    @State private var loupeOpen = false          // true when loupe is showing
    @State private var protectedHintFrame: String? // frame showing "protected — ⇧X" hint
    @State private var showForceRejectAlert = false // ⇧X confirmation alert
    @State private var forceRejectTarget: (groupID: ReviewGroup.ID, frameID: String)? = nil
    @State private var showHelp = false
    @FocusState private var sidebarFocused: Bool
    @FocusState private var gridFocused: Bool
    /// The content pane is the active zone. Deliberately NOT `gridFocused`:
    /// measured 2026-09-17 with an os.Logger probe — after entering the grid by
    /// keyboard, every key press is delivered to `handleGridKey` while the
    /// `@FocusState` binding still reads false and never flips to true (it only
    /// became true on the mouse path, where our own code assigns it). The
    /// sidebar losing focus IS reported reliably, so the ring and the pane
    /// dimming key off that plus the logical `focusedFrame`.
    private var contentActive: Bool { gridFocused || (!sidebarFocused && focusedFrame != nil) }
    // System accessibility settings the pane-focus signal has to honour
    // (checks-b f): Reduce Motion ⇒ the fades are cuts; Increase Contrast ⇒
    // nothing dims at all.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var schemeContrast
    private var increaseContrast: Bool { schemeContrast == .increased }
    private var paneFade: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.15) }
    @State private var banner: String?
    // Only the most-recent banner's dismiss timer may clear it. Without this,
    // an earlier banner's 3.2s timer truncates whatever banner replaced it.
    @State private var bannerGeneration = 0
    @State private var writingAlbums = false
    @AppStorage("snapsift.language") private var langRaw = Language.detect().rawValue
    // FIX 2: persistent delete-failure alert
    @State private var deleteErrorAlert = false
    // A permission failure (access downgraded to Selected Photos) needs the
    // Settings path; any other failure (XPC/transaction) left nothing deleted and
    // Settings is the wrong remedy — the alert branches on this.
    @State private var deleteErrorIsPermission = false
    // Album-write failure: persistent alert (same stance as delete failure —
    // a mutation of the user's library must never fail as a vanishing banner).
    @State private var albumErrorMessage: String?
    // Pass 2b: save-rotation state
    @State private var saveRotationErrorAlert = false
    @State private var savingRotation = false
    // Feature 1: pre-commit review sheet
    /// The pre-commit sheet's entire payload, built atomically in runDelete().
    /// Presented via .sheet(item:) — with isPresented + separate @State the
    /// sheet closure can capture the PREVIOUS tick's (empty) data and show
    /// "delete 0 photos" over an empty list (observed live).
    struct PreCommitPayload: Identifiable {
        let id = UUID()
        let groups: [PreCommitGroup]
        let deletions: Int
        let bytes: Int
        let protectedCount: Int
        let noSurvivor: Int
        /// Groups shown but NOT committed: their keeper is gone from the library.
        let withdrawnCount: Int
    }
    @State private var preCommitPayload: PreCommitPayload?
    // Feature 4: deletion history sheet
    @State private var showHistorySheet = false
    // FIX 3 (safety hardening): stale-asset warning alert state.
    // Populated when some IDs can no longer be resolved at delete time.
    @State private var staleAlertData: (staleCount: Int, foundCount: Int)?
    // Continuation used to return the user's choice from the stale-asset alert
    // back to the async performDelete() that's waiting on it.
    @State private var staleAlertContinuation: CheckedContinuation<Bool, Never>?
    // Dead-focus rescue (see installFocusRescue): local keyDown monitor token.
    @State private var keyMonitor: Any?
    // Rescan guard: a new scan discards every pending mark, so when the user
    // has un-committed decisions the requested kind parks here while a
    // confirmation dialog asks first.
    @State private var confirmScanKind: LibraryModel.ScanKind?
    // Post-commit held-back report (protected/burst/undetermined/audit) — a
    // persistent bar, not a 3.2s toast: it explains marks that just "vanished".
    @State private var commitNotice: String?
    /// The degraded-protection bar was dismissed for this scan (the per-scan
    /// states re-raise it; the one-shot ones clear themselves).
    @State private var degradedProtectionDismissed = false

    private var language: Language { Language(rawValue: langRaw) ?? .en }
    private var t: L10n { L10n(language) }

    var body: some View {
        Group {
            if mode == .folder {
                FolderContentView(model: folderModel, t: t, requestScan: requestFolderScan)
            } else {
                switch model.auth {
                case .authorized:
                    main
                // FIX 1: .limited ("Selected Photos") is iOS-only in practice, but
                // PHAuthorizationStatus includes the case in the enum on all platforms.
                // On macOS, requestAuthorization(for: .readWrite) never returns .limited
                // today, but we guard it explicitly: snapsift's whole purpose is
                // library-wide dedup+delete, which "Selected Photos" fundamentally
                // cannot do. Route it to a clear gate instead of the review UI where
                // deletes would silently fail.
                case .limited:
                    limitedGate
                case .denied, .restricted:
                    // Deep-link straight to the Photos privacy pane — the most
                    // common bad first-run path must not dead-end on prose telling
                    // the user to navigate System Settings by hand.
                    gate(message: t.gateDeniedBody(), button: t.gateLimitedButton()) {
                        openPhotosPrivacySettings()
                    }
                default:
                    gate(message: t.privacyPitch(), button: t.gateRequestButton())
                }
            }
        }
        .desktopMinimumFrame()   // macOS-only 820×560 floor; iPhone sizes itself
        .background(ReefBackdrop())
        .preferredColorScheme(.dark)
        .tint(.reefTeal)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker(t.modeLabel(), selection: $mode) {
                    Text(t.photosMode()).tag(ScanSource.Kind.photos)
                    Text(t.folderMode()).tag(ScanSource.Kind.folder)
                }
                .pickerStyle(.segmented)
                .disabled(photosRestoring || savingRotation || model.isScanning || model.refiningFaces || model.isWritingAlbums || deleting || folderModel.isScanning || folderModel.isBusy)
            }
            if mode == .folder { ToolbarItem { languageMenu } }
        }
        .onAppear { folderModel.reconcileAtLaunch(t) }
        .safeAreaInset(edge: .top) {
            if let recovery = folderModel.recoveryMessage {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.reefAmber)
                    Text(recovery).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(t.folderHistory()) {
                        mode = .folder
                        folderModel.presentHistory(t)
                    }.disabled(folderModel.isBusy || folderModel.isScanning || photosRestoring || savingRotation || deleting || model.isScanning || model.refiningFaces || model.isWritingAlbums)
                    Button { folderModel.recoveryMessage = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).help(t.historyClose()).accessibilityLabel(t.historyClose())
                }
                .padding(CVERSpacing.md).background(Color.reefDeep)
            }
        }
        .focusedSceneValue(\.snapsiftActions, mode == .folder || model.auth == .authorized ? menuBridge : nil)
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            // App lifecycle flushes the retained Photos session even when its
            // pane is inactive. Switching modes itself never schedules a save.
            if photosInitialized { model.flushSnapshotSync() }
        }
        #endif
        .confirmationDialog(t.rescanDiscardTitle(), isPresented: $confirmFolderScan, titleVisibility: .visible) {
            Button(t.rescanDiscardConfirm(), role: .destructive) { folderModel.startScan(t) }
            Button(t.rescanDiscardCancel(), role: .cancel) { }
        } message: {
            Text(t.rescanDiscardBody(folderModel.userMarkCount))
        }
        // Pass 2b: save-rotation confirmation alert.
        // Anchored at the outermost level so it fires regardless of which sub-view
        // set `model.showSaveRotationConfirm = true` (grid button OR loupe button).
        .alert(t.saveRotationConfirmTitle(), isPresented: $model.showSaveRotationConfirm) {
            Button(t.saveRotationConfirmButton()) {
                if mode == .photos, let frameID = focusedFrame {
                    savingRotation = true
                    Task {
                        await model.saveRotationToPhotos(frameID: frameID)
                        savingRotation = false
                    }
                }
            }
            Button(t.saveRotationCancelButton(), role: .cancel) { }
        } message: {
            Text(t.saveRotationConfirmBody())
        }
        // Pass 2b: save-rotation error alert — persistent, never silent.
        .alert(t.saveRotationErrorTitle(), isPresented: $saveRotationErrorAlert) {
            Button(t.saveRotationErrorDismiss(), role: .cancel) {
                model.saveRotationError = nil
            }
        } message: {
            if let err = model.saveRotationError {
                Text(t.saveRotationErrorBody(err))
            }
        }
        // Pass 2b: observe save-rotation result published values.
        .onReceive(model.$saveRotationError) { err in
            if err != nil { saveRotationErrorAlert = true }
        }
        .onChange(of: model.saveRotationSuccess) { _, success in
            if success {
                showBanner(t.saveRotationSuccessBanner())
                model.saveRotationSuccess = false
            }
        }
    }

    // MARK: permission gate

    private func gate(message: String, button: String?) -> some View {
        // Delegates to the action variant below so the gate — wordmark included —
        // is built in exactly ONE place (SPEC §3 / designer item 12: the name
        // appeared five times in one window).
        gate(message: message, button: button) {
            Task {
                await model.requestAccess()
                model.loadAlbums()
            }
        }
    }

    // FIX 1: gate shown when the user granted "Selected Photos" (limited) access.
    // snapsift needs to read and delete across the WHOLE library; limited access
    // fundamentally cannot satisfy that — and deleteAssets silently fails under it.
    // The only correct path is to ask the user to upgrade to Full Access in System
    // Settings. NSWorkspace.shared.open is the correct macOS API (no UIKit).
    private var limitedGate: some View {
        gate(message: t.gateLimitedBody(),
             button: t.gateLimitedButton()) {
            openPhotosPrivacySettings()
        }
    }

    /// Opens System Settings ▸ Privacy & Security ▸ Photos on macOS 13+.
    /// The `x-apple.systempreferences:com.apple.preference.security?Privacy_Photos`
    /// URL scheme is the documented macOS deep-link; NSWorkspace is the correct
    /// macOS-native API (no UIKit / no iOS-only PHPhotoLibrary picker).
    private func openPhotosPrivacySettings() {
        #if os(macOS)
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") else { return }
        NSWorkspace.shared.open(url)
        #else
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #endif
    }

    /// Deep-link to the Full Disk Access pane (size/quality sidecar needs it).
    /// macOS-only concept — the sidecar itself doesn't exist on iOS.
    private func openFullDiskAccessSettings() {
        #if os(macOS)
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else { return }
        NSWorkspace.shared.open(url)
        #endif
    }

    /// gate() variant that also accepts an action closure for the button.
    private func gate(message: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(spacing: 18) {
            // The ONE wordmark in the app (designer item 12). Signet owns the
            // house style — lowercase, monospaced, bold, theme accent — so this
            // stops being a hand-rolled .largeTitle that drifted mint vs white.
            Text("snapsift").cverWordmark(size: 34)
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.reefTextDim)
                .frame(maxWidth: 460)
            if let button {
                Button(button, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(CVERSpacing.xxl)
        .liquidGlassCard(cornerRadius: CVERRadius.panel)
        .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReefBackdrop())
        .toolbar { ToolbarItem { languageMenu } }
    }

    /// Globe language switcher, shared by the gate and the main toolbar.
    private var languageMenu: some View {
        Menu {
            Picker("", selection: $langRaw) {
                ForEach(Language.allCases) { l in Text(l.endonym).tag(l.rawValue) }
            }.pickerStyle(.inline)
        } label: { Image(systemName: "globe") }
        .help(t.languageMenuLabel())
        .accessibilityLabel(t.languageMenuLabel())
    }

    // MARK: main split

    private var main: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            // Help docks as a manual trailing column rather than .inspector —
            // .inspector quietly forces the NavigationSplitView toolbar into its
            // overflow (»), collapsing the action buttons regardless of window
            // width. A plain HStack keeps the toolbar laid out normally.
            HStack(spacing: 0) {
                detail
                    // A floor for the detail pane so opening the fixed-width help
                    // column grows the window instead of crushing the GroupReview
                    // header buttons (Include protected / Delete all / …) into
                    // slivers at the 820pt window floor. macOS-only — an iPhone
                    // detail must stay free to size to a narrow screen.
                    .frame(minWidth: detailMinWidth, maxWidth: .infinity)
                    .safeAreaInset(edge: .top) { scopeBar }
                    .safeAreaInset(edge: .top) { staleRestoreBar }
                    .safeAreaInset(edge: .top) { degradedProtectionBar }
                    .safeAreaInset(edge: .top) { commitNoticeBar }
                    // W1.5: pane focus reads as dimming, not a coloured frame.
                    // Sidebar-focused ⇒ content dims slightly; toolbar (a
                    // sibling, set via .toolbar{} below) is untouched.
                    .opacity(sidebarFocused && !increaseContrast ? 0.7 : 1)
                    .animation(paneFade, value: sidebarFocused)
                if showHelp {
                    Divider()
                    helpPanel
                        .frame(width: 290)
                        // W1.5: the cheat sheet's last row was landing under the
                        // status bar. Reserve exactly the bar's measured height
                        // (`statusBarHeight`, from `StatusBarHeightKey` below) at
                        // the panel's own bottom rather than relying on safe-area
                        // propagation through the split view, which is what let
                        // the overlap happen in the first place.
                        .safeAreaInset(edge: .bottom) {
                            Color.clear.frame(height: statusBarHeight)
                        }
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .toolbar { toolbar }
        .disabled(folderModel.isBusy)
        // Menu-bar bridge: publishes the primary actions + their enablement to
        // SnapsiftMenuCommands. The ⌘-shortcuts live on the menu items only.
        .safeAreaInset(edge: .bottom) { statusBar }
        // W1.5: statusBar publishes its own height (StatusBarHeightKey); the
        // help panel's safeAreaInset above reads it back via `statusBarHeight`.
        .onPreferenceChange(StatusBarHeightKey.self) { h in
            if abs(h - statusBarHeight) > 0.5 { statusBarHeight = h }
        }
        .overlay(alignment: .top) { bannerView }
        .overlay { if previewID != nil { previewOverlay } }
        // While the delete (and its system confirmation) is in flight, the
        // window must be inert: a stray keypress reaching the grid can promote
        // or un-reject frames mid-delete (verified live — a blind Return
        // cleared the pending mark). The overlay blocks the mouse; the key
        // handlers guard on `deleting` for the keyboard.
        .overlay { if deleting { deletingLock } }
        .onAppear {
            // Mode switches retain this view's Photos model and UI state, and
            // must never re-run launch restore/reconciliation or rewrite marks.
            guard !photosInitialized else { return }
            photosInitialized = true
            photosRestoring = true
            model.loadAlbums()
            installFocusRescue()
            // Reopen onto the last working state (groups + decisions) instead
            // of an empty window that demands a multi-minute rescan. Decode +
            // asset resolution run off the main actor (see restoreSnapshot), so
            // launch never beachballs on a whole-library snapshot.
            // A commit that died between performChanges and the history write
            // left a journal behind; book what actually went missing, then say so.
            model.reconcileDeletionJournal()
            Task {
                _ = await model.restoreSnapshot(t)
                photosRestoring = false
            }
        }
        // Scan-completion feedback: every scan ends with an explicit banner
        // ("found N" / "nothing found" / "album gone") so finishing is never
        // silent and an empty result is distinguishable from not having run.
        .onChange(of: model.scanNotice) { _, notice in
            if let notice {
                showBanner(notice)
                model.scanNotice = nil
                // A fresh scan re-raises the degraded-protection bar: the states
                // it reports are per-scan, and a dismissal from the last one
                // must not hide a new one.
                degradedProtectionDismissed = false
            }
        }
        // A snapshot write failed (typically a full disk — this app's target
        // user). Review decisions live only in that file, so warn once before the
        // user quits and loses them; the model latches so it fires at most once
        // per failure streak.
        .onChange(of: model.snapshotSaveFailedNotice) { _, failed in
            if failed {
                showBanner(t.snapshotSaveFailed())
                model.snapshotSaveFailedNotice = false
            }
        }
        // The saved session existed but couldn't be read (corrupt file / old
        // schema). Without this, a lost session is indistinguishable from a
        // fresh start — hours of review decisions vanishing without a word.
        .onChange(of: model.snapshotUnreadableNotice) { _, unreadable in
            if unreadable {
                showBanner(t.snapshotUnreadable())
                model.snapshotUnreadableNotice = false
            }
        }
        // Keep the grid focus in sync when the selection changes by mouse —
        // otherwise focusedFrame keeps pointing into the previously selected
        // group and arrow keys / ⇧⌘R act on a stale frame.
        .onChange(of: selection) { _, id in
            if let g = model.groups.first(where: { $0.id == id }) {
                focusedFrame = g.keeperID
            }
        }
        // Feature 1: pre-commit review sheet
        .sheet(item: $preCommitPayload) { payload in
            // All totals are precomputed once in runDelete(): recomputing them
            // in this closure re-ran O(all groups) reductions on every parent
            // render while the modal was open.
            PreCommitReviewSheet(
                groups: payload.groups,
                totalDeletions: payload.deletions,
                reclaimableBytes: payload.bytes,
                totalProtected: payload.protectedCount,
                noSurvivorCount: payload.noSurvivor,
                withdrawnCount: payload.withdrawnCount,
                model: model,
                t: t,
                onConfirm: {
                    preCommitPayload = nil
                    Task { await performDelete() }
                },
                onCancel: {
                    preCommitPayload = nil
                }
            )
        }
        // Feature 4: history sheet
        .sheet(isPresented: $showHistorySheet) {
            DeletionHistoryView(store: model.history, t: t, onClose: { showHistorySheet = false })
        }
        // FIX 2: persistent alert when delete fails — never let a destructive
        // action fail silently. Gives the user a direct path to fix the permission.
        .alert(deleteErrorIsPermission ? t.deleteErrorTitle() : t.deleteFailedTitle(),
               isPresented: $deleteErrorAlert) {
            if deleteErrorIsPermission {
                Button(t.deleteErrorOpenSettings()) { openPhotosPrivacySettings() }
            }
            Button(t.deleteErrorDismiss(), role: .cancel) {}
        } message: {
            Text(deleteErrorIsPermission ? t.deleteErrorBody() : t.deleteFailedBody())
        }
        // Album-write failure — persistent, same trust bar as delete failure.
        .alert(t.albumsWriteFailedTitle(), isPresented: Binding(
            get: { albumErrorMessage != nil },
            set: { if !$0 { albumErrorMessage = nil } }
        )) {
            Button(t.deleteErrorDismiss(), role: .cancel) { albumErrorMessage = nil }
        } message: {
            if let msg = albumErrorMessage { Text(msg) }
        }
        // ⇧X force-reject confirmation: same dialog path as mouse "include protected".
        .alert(t.forceRejectAlertTitle(), isPresented: $showForceRejectAlert) {
            Button(t.forceRejectAlertConfirm(), role: .destructive) {
                if let target = forceRejectTarget {
                    model.forceReject(group: target.groupID, frameID: target.frameID)
                    announceSet(target.groupID) { _, del, total in t.annCrossedOut(del, of: total) }
                }
                forceRejectTarget = nil
            }
            Button(t.deleteProtectedAlertCancel(), role: .cancel) {
                forceRejectTarget = nil
            }
        } message: {
            Text(t.forceRejectAlertBody())
        }
        // FIX 3: stale-asset warning — shown when some IDs could not be found at
        // delete time (the library changed since the scan). The user can proceed
        // with the assets that WERE found or cancel entirely.
        .alert(t.staleAssetAlertTitle(), isPresented: Binding(
            get: { staleAlertData != nil },
            set: { if !$0 { staleAlertData = nil } }
        )) {
            if let data = staleAlertData {
                Button(t.staleAssetAlertProceed(data.foundCount), role: .destructive) {
                    staleAlertData = nil
                    staleAlertContinuation?.resume(returning: true)
                    staleAlertContinuation = nil
                }
            }
            Button(t.staleAssetAlertCancel(), role: .cancel) {
                staleAlertData = nil
                staleAlertContinuation?.resume(returning: false)
                staleAlertContinuation = nil
            }
        } message: {
            if let data = staleAlertData {
                Text(t.staleAssetAlertBody(stale: data.staleCount, found: data.foundCount))
            }
        }
        // Rescan confirmation: a scan wipes every pending mark and its
        // completion overwrites the single-slot snapshot — with un-committed
        // decisions on screen that is a destructive action and gets the same
        // ask-first treatment as the delete path.
        .confirmationDialog(t.rescanDiscardTitle(), isPresented: Binding(
            get: { confirmScanKind != nil },
            set: { if !$0 { confirmScanKind = nil } }
        ), titleVisibility: .visible) {
            Button(t.rescanDiscardConfirm(), role: .destructive) {
                if let kind = confirmScanKind { model.startScan(kind, t) }
                confirmScanKind = nil
            }
            Button(t.rescanDiscardCancel(), role: .cancel) { confirmScanKind = nil }
        } message: {
            Text(t.rescanDiscardBody(model.userMarkCount))
        }
    }

    /// Every scan trigger routes through here: with pending user marks the
    /// scan waits behind a confirmation, otherwise it starts immediately.
    private func requestScan(_ kind: LibraryModel.ScanKind) {
        guard mode == .photos, !folderModel.isBusy else { return }
        if model.userMarkCount > 0 {
            confirmScanKind = kind
        } else {
            model.startScan(kind, t)
        }
    }

    private func requestFolderScan() {
        guard mode == .folder, folderModel.canScan else { return }
        if folderModel.userMarkCount > 0 { confirmFolderScan = true }
        else { folderModel.startScan(t) }
    }

    @ViewBuilder private var previewOverlay: some View {
        if loupeOpen, let previewID, let g = selectedGroup {
            LoupeOverlay(
                group: g,
                currentID: previewID,
                model: model,
                t: t,
                onClose: {
                    loupeOpen = false
                    self.previewID = nil
                },
                onPrev: { moveFrame(-1, g) },
                onNext: { moveFrame(1, g) }
            )
            // Keep the focused frame in sync with the loupe's displayed frame.
            .onChange(of: focusedFrame) { _, new in
                if loupeOpen, let new { self.previewID = new }
            }
        }
    }

    /// Input lock shown while a delete is committing (see the .overlay note).
    private var deletingLock: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 12) {
                ProgressView().tint(.reefMint)
                Text(t.deletingOverlay(deletingCount))
                    .font(.callout).foregroundStyle(Color.reefText)
                    .multilineTextAlignment(.center)
            }
            .padding(CVERSpacing.xl)
            .liquidGlassCard(cornerRadius: CVERRadius.panel)
            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        }
        .contentShape(Rectangle())   // swallow all mouse input underneath
    }

    /// Floor for the detail pane so the docked help column can't squeeze the
    /// GroupReview header controls. macOS-only (see the frame comment).
    private var detailMinWidth: CGFloat {
        #if os(macOS)
        return 460
        #else
        return 0
        #endif
    }

    private func toggleHelp() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { showHelp.toggle() }
    }

    /// The menu-bar action bridge (see Commands.swift). Enablement mirrors the
    /// toolbar's disabled logic; the model guards stay the final authority.
    private var menuBridge: SnapsiftActions {
        if mode == .folder {
            return SnapsiftActions(
                canScan: folderModel.canScan, canScanLookAlikes: false, canScanSimilarSets: false,
                canRefineFaces: false, canWriteAlbums: false, canDelete: folderModel.canReviewRemoval,
                canShowHistory: !folderModel.isBusy && !folderModel.isScanning, isFolderMode: true,
                canCancelScan: folderModel.isScanning,
                scan: { kind in if kind == .burst { requestFolderScan() } },
                refineFaces: {}, writeAlbums: {}, deleteMarked: { folderModel.presentRemovalReview() },
                cancelScan: { folderModel.cancelScan() }, showHistory: { folderModel.presentHistory(t) }, toggleHelp: {},
                canCheckForUpdates: updateChecker.checkAvailable,
                checkForUpdates: { updateChecker.check() })
        }
        let busy = model.isScanning || model.refiningFaces || model.isWritingAlbums || deleting || folderModel.isBusy
        return SnapsiftActions(
            canScan: !busy,
            canScanLookAlikes: !busy,
            canScanSimilarSets: !busy,
            canRefineFaces: !busy && !model.groups.isEmpty,
            canWriteAlbums: !busy && !writingAlbums && !model.groups.isEmpty,
            canDelete: !busy && model.totalDeletions > 0,
            canShowHistory: true,
            isFolderMode: false,
            canCancelScan: model.isScanning || model.refiningFaces,
            scan: { requestScan($0) },
            refineFaces: { Task { await model.refineWithFaces(t) } },
            writeAlbums: { Task { await runWriteAlbums() } },
            deleteMarked: { Task { await runDelete() } },
            cancelScan: { model.cancelScan() },
            showHistory: { showHistorySheet = true },
            toggleHelp: { toggleHelp() },
            canCheckForUpdates: updateChecker.checkAvailable,
            checkForUpdates: { updateChecker.check() }
        )
    }

    /// The keyboard cheat sheet, docked as a non-modal column on the trailing
    /// edge. It stays put — filling the otherwise-empty right side — until "?" is
    /// pressed again or the ✕ is tapped.
    private var helpPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(t.helpTitle()).font(.title3.bold()).foregroundStyle(Color.reefMint)
                    Spacer()
                    Button { toggleHelp() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.reefTextDim)
                    .help(t.helpClose())
                    .accessibilityLabel(t.helpClose())
                }
                // id: \.offset, not \.0 — key labels repeat across zones
                // ("1–9" appears for grid AND loupe), and duplicate ForEach
                // IDs are undefined behavior that scrambles the rendered rows.
                ForEach(Array(t.helpRows().enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 12) {
                        Text(row.0).font(.system(.callout, design: .monospaced).weight(.semibold))
                            .foregroundStyle(.white).frame(width: 116, alignment: .leading)
                        Text(row.1).foregroundStyle(Color.reefText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        // Frosted teal to match the sidebar — same chrome, same recipe.
        .background(Color.reefDeep.opacity(0.55))
        .background(.ultraThinMaterial)
    }

    /// Dead-focus rescue. SwiftUI's focus can end up nowhere (first responder
    /// = the NSWindow itself) after launch-path differences, TCC dialogs, or
    /// app switching — and once it does, no `.onKeyPress` handler in the
    /// window fires again and there is no mouse path that restores it
    /// (verified live: rows select but j/k/x/? are all dead). This local
    /// monitor never swallows events; it only detects the dead state and
    /// re-arms the sidebar focus, so the very next keystroke lands normally.
    private func installFocusRescue() {
        #if os(macOS)
        guard keyMonitor == nil else { return }
        let photos = model
        let activeMode = $mode
        let focus = $sidebarFocused
        // Also watch mouse-downs so a row click re-arms focus by itself and
        // the first keystroke after it is not sacrificed to the rescue.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak photos] event in
            guard activeMode.wrappedValue == .photos, let photos else { return event }
            let fr = NSApp.keyWindow?.firstResponder
            if fr == nil || fr is NSWindow {
                if !photos.groups.isEmpty || !photos.categories.isEmpty {
                    focus.wrappedValue = true
                }
            }
            return event
        }
        #endif
        // iOS: no NSEvent, and the touch/hardware-keyboard focus model doesn't
        // exhibit the dead-window-first-responder failure this rescues.
    }

    private var sidebar: some View {
        ScrollViewReader { proxy in
            sidebarList
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                // Frosted teal sidebar: keep the reef tint, gain depth (chrome,
                // not canvas — the photo grid stays fully opaque for color truth).
                .background(Color.reefDeep.opacity(0.55))
                .background(.ultraThinMaterial)
                .frame(minWidth: 240)
                .overlay { if model.groups.isEmpty && model.categories.isEmpty { emptyState } }
                .focusable(!model.groups.isEmpty || !model.categories.isEmpty)
                // W1.5: same reasoning as the content pane below — dimming
                // carries the pane-focus signal, the system glow does not.
                .focusEffectDisabled()
                .focused($sidebarFocused)
                .onKeyPress { handleListKey($0, proxy) }
                .onChange(of: model.groups.count) { _, n in if n > 0 { sidebarFocused = true } }
                .onChange(of: model.categories.count) { _, n in if n > 0 { sidebarFocused = true } }
        }
    }

    /// Arrow-key navigation through the visible rows (groups, or categories in
    /// browse mode), scrolling the new selection into view.
    private func moveSelection(_ delta: Int, _ proxy: ScrollViewProxy) {
        if model.browseMode {
            let ids = model.filteredCategories.map(\.id)
            if let next = step(ids, current: categorySelection, delta: delta) {
                categorySelection = next
                withAnimation { proxy.scrollTo(next, anchor: .center) }
            }
        } else {
            let ids = model.confidentGroups.map(\.id) + model.pendingGroups.map(\.id)
            if let next = step(ids, current: selection, delta: delta) {
                selection = next
                withAnimation { proxy.scrollTo(next, anchor: .center) }
            }
        }
    }

    private func step<ID: Hashable>(_ ids: [ID], current: ID?, delta: Int) -> ID? {
        guard !ids.isEmpty else { return nil }
        guard let current, let i = ids.firstIndex(of: current) else { return delta > 0 ? ids.first : ids.last }
        let j = i + delta
        return (j >= 0 && j < ids.count) ? ids[j] : nil   // clamp at ends
    }

    private var selectedGroup: ReviewGroup? { model.groups.first { $0.id == selection } }

    // MARK: keyboard — list zone

    /// SPEC §2: navigation is arrow keys ONLY. Single letters (X A D R 1–9) are
    /// verbs aimed at the focused item and never move focus, so a mistyped verb
    /// can change the wrong thing OR lose your place — never both at once. The
    /// old j/k/l/h vim aliases are gone for exactly that reason.
    private func handleListKey(_ kp: KeyPress, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard !deleting else { return .handled }   // input locked mid-delete
        // ⌘ / ⌃ / ⌥ never reach a verb (Core `VerbKeyPress`). The menu
        // Commands (⌘⌫, ⌘⏎, ⌘1…, ⇧⌘R) are registered key equivalents and do
        // not come through here; but a DISABLED one is not consumed, and its
        // key press used to land on the plain verb below — ⌘⌫ with nothing
        // marked crossed out the focused photo. Shift stays (⇧X ⇧K ⇧R).
        guard kp.verbPress != nil else { return .ignored }
        if kp.characters == "?" { toggleHelp(); return .handled }
        switch kp.key {
        case .upArrow:    moveSelection(-1, proxy); return .handled
        case .downArrow:  moveSelection(1, proxy);  return .handled
        case .rightArrow, .return: enterGrid(); return .handled
        case .escape:
            // SPEC §2: Esc means "one level up, nothing changes". The sidebar IS
            // the top level, so here it means nothing happens — and swallowing it
            // is what keeps that "nothing" silent instead of a system beep.
            return .handled
        default: break
        }
        switch kp.characters {
        case "a":
            if let id = selection {
                model.keepAll(group: id)
                announceSet(id) { _, del, total in t.annSetChanged(del, of: total) }
            }
            return .handled
        case "d":
            if let id = selection {
                let withheld = model.rejectAll(group: id)
                if withheld > 0 { showBanner(t.bulkRejectWithheld(withheld)) }
                announceSet(id) { _, del, total in t.annSetChanged(del, of: total) }
            }
            return .handled
        case let c where c.count == 1 && c.first!.isNumber:
            if let n = Int(c), n >= 1 { pickNth(n - 1) }; return .handled
        default: return .ignored
        }
    }

    private func pickNth(_ i: Int) {
        guard let g = selectedGroup, i >= 0, i < g.photos.count else { return }
        model.promote(group: g.id, to: g.photos[i].uuid)
    }

    private func enterGrid() {
        guard !model.browseMode, let g = selectedGroup, !g.photos.isEmpty else { return }
        focusedFrame = g.keeperID
        gridFocused = true
        loupeOpen = false
        previewID = nil
    }

    // MARK: keyboard — grid zone

    private func handleGridKey(_ kp: KeyPress) -> KeyPress.Result {
        guard !deleting else { return .handled }   // input locked mid-delete
        // ⌘ / ⌃ / ⌥ never reach a verb (Core `VerbKeyPress`). The menu
        // Commands (⌘⌫, ⌘⏎, ⌘1…, ⇧⌘R) are registered key equivalents and do
        // not come through here; but a DISABLED one is not consumed, and its
        // key press used to land on the plain verb below — ⌘⌫ with nothing
        // marked crossed out the focused photo. Shift stays (⇧X ⇧K ⇧R).
        guard let press = kp.verbPress else { return .ignored }
        if kp.characters == "?" { toggleHelp(); return .handled }
        guard let g = selectedGroup else { return .ignored }

        // If loupe is open, route navigation + frame actions through loupe.
        if loupeOpen {
            return handleLoupeKey(kp, g)
        }

        switch kp.key {
        case .leftArrow:
            // SPEC §2: ← on the FIRST frame is the way back out to the row that
            // owns this grid — the same gesture as Esc, reached without leaving
            // the arrow keys. Anywhere else it is simply the previous frame.
            if focusedFrame == g.photos.first?.uuid { sidebarFocused = true }
            else { moveFrame(-1, g) }
            return .handled
        case .rightArrow: moveFrame(1, g); return .handled
        case .upArrow:    moveFrameByRow(-1, g); return .handled
        case .downArrow:  moveFrameByRow(1, g);  return .handled
        case .escape:
            sidebarFocused = true; return .handled
        case .return:
            // SPEC §2: Return is "go one level in" in every zone — from the list
            // into the grid, from the grid into the preview. Nominating a keeper
            // is a verb, and verbs live on 1–9 and A.
            if let f = focusedFrame { previewID = f; loupeOpen = true }
            return .handled
        case .delete:
            handleRejectKey(g, press); return .handled
        default: break
        }
        switch kp.characters {
        case " ":
            if let f = focusedFrame { previewID = f; loupeOpen = true }
            return .handled
        case "a":
            model.keepAll(group: g.id)
            announceSet(g.id) { _, del, total in t.annSetChanged(del, of: total) }
            return .handled
        case "d":
            let withheld = model.rejectAll(group: g.id)
            if withheld > 0 { showBanner(t.bulkRejectWithheld(withheld)) }
            announceSet(g.id) { _, del, total in t.annSetChanged(del, of: total) }
            return .handled
        case "k", "K":
            handleKeepKey(g, press); return .handled
        case "x", "X":
            handleRejectKey(g, press); return .handled
        // FIX 3: display-only rotate. R = clockwise, ⇧R = counter-clockwise.
        // ⇧⌘R (save the turn) is the save button's own `.keyboardShortcut`,
        // not a case here: ⌘-modified presses never reach this switch.
        case "r", "R":
            handleRotateKey(press); return .handled
        // 1–9 crown the nth frame — the same number the card badges advertise.
        case let c where c.count == 1 && c.first!.isNumber:
            if let n = Int(c), n >= 1, n <= g.photos.count {
                model.promote(group: g.id, to: g.photos[n - 1].uuid)
                focusedFrame = g.photos[n - 1].uuid
            }
            return .handled
        default: return .ignored
        }
    }

    /// Key handler while the loupe is open — same frame actions + prev/next + close.
    private func handleLoupeKey(_ kp: KeyPress, _ g: ReviewGroup) -> KeyPress.Result {
        // Reached through `handleGridKey`, which already checked — repeated so
        // this handler is safe on its own if it is ever bound directly.
        guard let press = kp.verbPress else { return .ignored }
        // Full nav parity with the grid: ↑/↓ work here too, so muscle memory
        // doesn't break the moment the loupe opens. (One photo at a time means
        // there are no ROWS to walk here — all four arrows are prev/next.)
        switch kp.key {
        case .leftArrow, .upArrow:    moveFrame(-1, g); return .handled
        case .rightArrow, .downArrow: moveFrame(1, g);  return .handled
        case .escape:
            loupeOpen = false; previewID = nil; return .handled
        case .return:
            // The preview is the innermost level: there is nothing further in,
            // so Return does nothing here. Swallowed rather than ignored so the
            // key that opened this overlay doesn't beep inside it.
            return .handled
        case .delete:
            handleRejectKey(g, press); return .handled
        default: break
        }
        switch kp.characters {
        case " ":
            loupeOpen = false; previewID = nil; return .handled
        case "k", "K":
            handleKeepKey(g, press); return .handled
        case "x", "X":
            handleRejectKey(g, press); return .handled
        // FIX 3: display-only rotate works in the loupe too (⇧⌘R: see the grid).
        case "r", "R":
            handleRotateKey(press); return .handled
        // 1–9 crown the nth frame (the loupe follows focusedFrame to it).
        case let c where c.count == 1 && c.first!.isNumber:
            if let n = Int(c), n >= 1, n <= g.photos.count {
                model.promote(group: g.id, to: g.photos[n - 1].uuid)
                focusedFrame = g.photos[n - 1].uuid
            }
            return .handled
        default: return .ignored
        }
    }

    /// FIX 3 — non-destructive display rotate of the focused frame.
    /// R = 90° clockwise, ⇧R = 90° counter-clockwise. Session-only (never written
    /// back to Photos — that is the Pass 2b hook). Works in grid and loupe; the
    /// justified layout reflows because the rotated aspect is recomputed.
    private func handleRotateKey(_ press: VerbKeyPress) {
        guard let f = focusedFrame else { return }
        model.rotate(frameID: f, clockwise: !press.shift)
    }

    /// SPEC §2 verb: K nominates the FOCUSED frame as the one this group keeps
    /// — byte for byte what pressing that frame's 1–9 number does, except it
    /// works past frame 9, where the numbers run out. Return used to carry this
    /// and now opens the preview, so without K a group of 40 look-alikes had no
    /// keyboard path to nominate its 12th frame.
    ///
    /// It is a verb, so it never moves focus (it acts ON the focused frame, so
    /// there is nothing to move to), and it moves in the safe direction:
    /// `promote` never INSERTS into `rejected` — it only removes the frame it
    /// nominates — so no keystroke here can add a deletion.
    ///
    /// It is not a full undo of a ⇧X override, though: promoting a
    /// force-rejected protected frame un-marks that frame, and `promote` also
    /// clears the group's `includeProtected` flag once no protected frame is
    /// marked any more (review P3-1) — but the flag is group-level, so a group
    /// with ANOTHER force-rejected protected frame keeps it, correctly.
    ///
    /// DELIBERATELY NOT blocked on protected / unverifiable frames, unlike X.
    /// X is blocked there because X DELETES and those frames may not be
    /// deleted; K keeps, and keeping a protected photo is the outcome
    /// protection exists to produce — `KeeperReason.favorite` is the top-
    /// priority reason precisely because the starred frame is usually the one
    /// to keep. Blocking it would put the commonest nomination out of reach of
    /// the keyboard, contradict "same effect as its 1–9 number" (which has
    /// never blocked), and show a hint that reads "⇧X to force-reject" in
    /// answer to a request to KEEP. `LibraryModel.promote` has no protection
    /// guard for the same reason.
    ///
    /// ⇧K is the stronger form of the same verb — "keep ONLY this one": nominate
    /// the focused frame AND mark every other frame in the group that may be
    /// marked (K : ⇧K :: X : ⇧X). It replaces "press X four times" in a group of
    /// five, and unlike D-then-K it never passes through a state where every
    /// frame is marked. Still marking only — the pre-commit sheet is unchanged.
    /// ⇧K AGAIN on the same frame, with nothing touched in between, puts the
    /// group back exactly as it was and says so; plain K is not an undo (it
    /// un-marks one frame) and A keeps everything. A held key does not toggle:
    /// auto-repeat of ⇧K is swallowed, so the state you end in is the state
    /// you pressed for.
    ///
    /// ⇧K does NOT need the ⇧X confirmation, because unlike ⇧X it never marks a
    /// protected or unverifiable frame: `LibraryModel.keepOnly` composes its set
    /// with Core `bulkRejectCandidates`, so there is nothing to consent to. And
    /// like plain K it is not blocked on the focused frame's own protection —
    /// keeping a favorite is the outcome protection exists to produce.
    ///
    /// `frame` is nil for a key (it acts on the focused frame) and the card's
    /// id for a pointer / VoiceOver verb — the ONLY difference between the two
    /// routes; everything below is shared.
    private func handleKeepKey(_ g: ReviewGroup, _ press: VerbKeyPress, on frame: String? = nil) {
        guard let f = frame ?? focusedFrame else { return }
        let position = (g.photos.firstIndex { $0.uuid == f } ?? 0) + 1
        // Core decides which K this is (and swallows a held ⇧K).
        switch press.keepVerb {
        case .nominate:
            model.promote(group: g.id, to: f)
            announceSet(g.id) { _, del, total in t.annKeeping(position, del, of: total) }
        case .keepOnly:
            if model.keepOnly(group: g.id, frame: f) { showBanner(t.keepOnlyUndone()) }
            else { announceSet(g.id) { _, del, total in t.annKeepOnly(position, del, of: total) } }
        case .swallow:  break
        }
    }

    /// Every card verb that does NOT come from a key — the card's buttons, its
    /// context menu, a click, a double-click, a VoiceOver action — lands here,
    /// and from here calls the SAME handlers the keys call, with the same
    /// `VerbKeyPress` a key would have produced. There is no second code path:
    /// the pointer's "cross out" is X (or ⇧X where Core `cardRejectVerb` says
    /// the frame is a known protection), its "keep" is K, "keep only" is ⇧K.
    private func performCardVerb(_ verb: CardVerb, on uuid: String, in groupID: ReviewGroup.ID) {
        guard !deleting else { return }   // input locked mid-delete, as for keys
        guard let g = model.groups.first(where: { $0.id == groupID }),
              let p = g.photos.first(where: { $0.uuid == uuid }) else { return }
        // Every verb focuses its card first: the ring shows what was acted on,
        // and the keyboard continues from there.
        focusedFrame = uuid
        gridFocused = true
        func press(shift: Bool) -> VerbKeyPress? {
            VerbKeyPress(command: false, control: false, option: false, shift: shift, isRepeat: false)
        }
        switch verb {
        case .focus:
            break   // look, change nothing (Core `cardVerbIsReadOnly`)
        case .preview:
            previewID = uuid; loupeOpen = true
        case .keep:
            if let k = press(shift: false) { handleKeepKey(g, k, on: uuid) }
        case .keepOnly:
            if let k = press(shift: true) { handleKeepKey(g, k, on: uuid) }
        case .reject:
            let which = cardRejectVerb(isMarked: g.rejected.contains(uuid),
                                       isProtected: p.isProtected,
                                       isUnverifiable: p.isUnverifiable)
            if let x = press(shift: which.usesShift) { handleRejectKey(g, x, on: uuid) }
        }
    }

    /// Shared reject-key logic for grid and loupe.
    /// Plain X/⌫: toggle reject. Protected/unverifiable → show inline hint.
    /// ⇧X: force-reject a KNOWN protection → show confirmation alert.
    /// An UNVERIFIABLE frame has no ⇧X override (there is no fact to consent
    /// to overriding — `Photo.isUnverifiable`), so ⇧X on one falls through to
    /// the same blocked-toggle branch plain X uses, and shows the same hint.
    private func handleRejectKey(_ g: ReviewGroup, _ press: VerbKeyPress, on frame: String? = nil) {
        guard let f = frame ?? focusedFrame else { return }
        guard let p = g.photos.first(where: { $0.uuid == f }) else { return }
        let isShift = press.shift
        if isShift && p.isProtected && !p.isUnverifiable {
            // ⇧X path: force-reject a protected frame. Unverifiable has no
            // override (the model refuses it), so it falls to the hint below.
            // Already force-rejected → ⇧X toggles it back out. Un-marking
            // is the safe direction, so no confirmation (the destructive
            // dialog re-confirming a mark it's about to keep was a dead end).
            if g.rejected.contains(f) {
                model.toggleReject(group: g.id, frameID: f)
                announceSet(g.id) { _, del, total in t.annCrossOutUndone(del, of: total) }
                return
            }
            forceRejectTarget = (groupID: g.id, frameID: f)
            showForceRejectAlert = true
        } else {
            // Plain X, or ⇧X on anything that isn't a KNOWN protection —
            // toggle reject, block (with hint) on protected/unverifiable.
            let wasMarked = g.rejected.contains(f)
            let toggled = model.toggleReject(group: g.id, frameID: f)
            if toggled {
                announceSet(g.id) { _, del, total in
                    wasMarked ? t.annCrossOutUndone(del, of: total) : t.annCrossedOut(del, of: total)
                }
            } else {
                // Show inline hint — and say it: the hint is 2.5 s of amber
                // text, the only explanation of why nothing happened.
                announce(p.isUnverifiable ? t.unverifiableHint() : t.protectedHint())
                protectedHintFrame = f
                Task {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    if protectedHintFrame == f { protectedHintFrame = nil }
                }
            }
        }
    }

    private func moveFrame(_ delta: Int, _ g: ReviewGroup) {
        let ids = g.photos.map(\.uuid)
        if let next = step(ids, current: focusedFrame, delta: delta) { focusedFrame = next }
    }

    /// SPEC §2: ↑/↓ move by ROW — "the photo above this one" — using the SAME
    /// justified-layout geometry the gallery draws with, not index arithmetic.
    /// In a justified gallery the frame above is only the previous frame by
    /// coincidence, and only in a one-row group.
    ///
    /// `galleryWidth` is the width GroupReview measured for its own row packing;
    /// until it reports one (first frame after a group change) there is no
    /// geometry to walk, and stepping one frame is the honest fallback rather
    /// than a guess at a layout nobody has laid out yet.
    private func moveFrameByRow(_ delta: Int, _ g: ReviewGroup) {
        guard let current = focusedFrame,
              let index = g.photos.firstIndex(where: { $0.uuid == current }),
              galleryWidth > 0 else {
            moveFrame(delta, g)
            return
        }
        let rows = JustifiedLayout.rows(
            aspectRatios: g.photos.map { model.displayAspect(for: $0) },
            containerWidth: Double(galleryWidth),
            targetHeight: JustifiedLayout.targetHeight(forWidth: Double(galleryWidth)),
            spacing: Double(GroupReview<LibraryModel>.gallerySpacing)
        )
        // nil = already on the first/last row. Staying put is the whole point:
        // the old handler slid sideways into the next row instead.
        if let next = JustifiedLayout.rowNeighbor(rows: rows, spacing: Double(GroupReview<LibraryModel>.gallerySpacing),
                                                  from: index, delta: delta) {
            focusedFrame = g.photos[next].uuid
        }
    }

    // Manual selection (no List(selection:)) so the system accent highlight never
    // flashes orange behind our teal row background.
    @ViewBuilder private var sidebarList: some View {
        if model.browseMode {
            List {
                Section(t.similarSets()) {
                    // Smart match (apfel) runs for seconds — show it's working so
                    // ↩ doesn't feel like a dead key.
                    if model.apfelSearching {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(t.smartMatching())
                                .font(.caption).foregroundStyle(Color.reefTextDim)
                        }
                    }
                    ForEach(model.filteredCategories) { categoryRow($0) }
                    // A search that filters everything out must say so, not render
                    // a blank list that reads as a broken/hung app.
                    if !model.apfelSearching && model.filteredCategories.isEmpty
                        && !model.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(t.noSearchMatches(model.searchQuery))
                            .font(.caption).foregroundStyle(Color.reefTextDim)
                    }
                }
            }
            .searchable(text: $model.searchQuery, placement: .sidebar,
                        prompt: t.searchPrompt(model.apfelAvailable))
            .onSubmit(of: .search) { Task { await model.runApfelSearch() } }
        } else {
            List {
                if !model.confidentGroups.isEmpty {
                    Section(t.sectionConfident(model.confidentGroups.count)) {
                        ForEach(model.confidentGroups) { sidebarRow($0) }
                    }
                }
                if !model.pendingGroups.isEmpty {
                    Section(t.sectionPending(model.pendingGroups.count)) {
                        ForEach(model.pendingGroups) { sidebarRow($0) }
                    }
                }
            }
        }
    }

    private func categoryRow(_ c: CategoryBucket) -> some View {
        let sel = c.id == categorySelection
        return Hovering { hovering in
            VStack(alignment: .leading, spacing: 3) {
                Text(c.display).font(.headline)
                    .foregroundStyle(rowTitleColor(sel))
                Text(t.frames(c.count)).font(.caption)
                    .foregroundStyle(rowCaptionColor(sel))
            }
            .padding(.vertical, CVERSpacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { categorySelection = c.id; sidebarFocused = true }
            // The deliberate non-List(selection:) styling loses the built-in
            // row semantics — restore them for VoiceOver: one combined,
            // activatable element that reports its selection state.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { categorySelection = c.id; sidebarFocused = true }
            .listRowBackground(rowBackground(sel: sel, hovering: hovering))
            // Pane focus: see `rowBackground` / `rowOpacity`.
            .opacity(rowOpacity(sel))
            .animation(paneFade, value: contentActive)
        }
    }

    private func sidebarRow(_ g: ReviewGroup) -> some View {
        let sel = g.id == selection
        return Hovering { hovering in
          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(t.frames(g.photos.count))
                    .font(.headline)
                    .foregroundStyle(rowTitleColor(sel))
                // FIX 6: sidebar info badges use reefMint, not amber.
                // Amber is reserved strictly for "protected — won't delete" warnings
                // (frame borders, protection badges in the grid, the "All protected"
                // label). Informational indicators must not borrow the same colour
                // or they blur the meaning of the protection signal.
                // The three glyphs carry facts, so each has words for VoiceOver
                // (the row is one combined element; "★" alone is read as a
                // symbol name, and the SF Symbols as nothing useful).
                if g.hasFavorite {
                    Text("★").foregroundStyle(Color.reefMint).accessibilityLabel(t.a11yHasFavorite())
                }
                if g.hasVideo {
                    Image(systemName: "video.fill").font(.caption2).foregroundStyle(Color.reefMint)
                        .accessibilityLabel(t.a11yHasVideo())
                }
                if g.keepAll {
                    Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(Color.reefGreen)
                        .accessibilityLabel(t.a11yNothingCrossedOut())
                }
            }
            Text(t.sidebarSubtitle(span: g.spanSec, delete: g.deletionIDs.count))
                .font(.caption)
                .foregroundStyle(rowCaptionColor(sel))
          }
          .padding(.vertical, CVERSpacing.xs)
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
          // Clicking a row must also reclaim keyboard focus: once first-responder
          // is lost (relaunch, app switching), no scan-end onChange will re-arm
          // it, and without this the whole keyboard flow silently dies.
          .onTapGesture { selection = g.id; sidebarFocused = true }
          // Same VoiceOver restoration as categoryRow: combined element,
          // button + selected traits, activatable.
          .accessibilityElement(children: .combine)
          .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
          .accessibilityAction { selection = g.id; sidebarFocused = true }
          .listRowBackground(rowBackground(sel: sel, hovering: hovering))
          .opacity(rowOpacity(sel))
          .animation(paneFade, value: contentActive)
        }
        .id(g.id)
    }

    // MARK: sidebar pane-focus signal (checks-b f)
    //
    // Which pane has the keys used to be said by dimming every unselected row
    // to 0.35 — 1.89:1 for the caption, unreadable for exactly the people who
    // most need to read it. The signal is now the SELECTED row's shape:
    //   sidebar active  ⇒ filled teal (the usual "this is where the keys go")
    //   content active  ⇒ teal OUTLINE, text back in the normal row colours
    // and unselected rows dim only to Core `PaneDim.proposal`'s opacity, which
    // keeps title and caption ≥ 4.5:1 on the sidebar colour. Increase
    // Contrast ⇒ no dimming.
    //
    // A PROPOSAL, not a ruling: the ratified spec says 0.35 and "no colour
    // line", and the outline is a colour line. The owner judges it on screen;
    // both numbers live in `PaneDim.proposal` and nowhere else.

    private func selectedRowIsFilled(_ sel: Bool) -> Bool { sel && !contentActive }
    private func rowTitleColor(_ sel: Bool) -> Color {
        selectedRowIsFilled(sel) ? .white : Color.reefMint
    }
    private func rowCaptionColor(_ sel: Bool) -> Color {
        selectedRowIsFilled(sel) ? Color.white.opacity(0.85) : Color.reefTextDim
    }
    private func rowOpacity(_ sel: Bool) -> Double {
        PaneDim.sidebarRowOpacity(contentActive: contentActive, selected: sel,
                                  increaseContrast: increaseContrast)
    }
    private func rowBackground(sel: Bool, hovering: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous)
        return ZStack {
            shape.fill(selectedRowIsFilled(sel) ? Color.reefTeal
                       : hovering ? Color.reefMint.opacity(0.08) : Color.clear)
            if sel && contentActive {
                shape.strokeBorder(Color.reefTeal, lineWidth: PaneDim.proposal.selectedRowOutlineWidth)
            }
        }
        .padding(.vertical, 1)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            if model.isScanning || model.refiningFaces {
                // Stay quiet: the detail pane's scanHero is the single source
                // of scan progress. Two simultaneous spinners read as noise.
                EmptyView()
            } else {
                Image(systemName: model.hasScanned ? "checkmark.circle" : "rectangle.stack.badge.minus")
                    .font(.system(size: 34)).foregroundStyle(Color.reefBorder)
                    .accessibilityHidden(true)
                Text(model.hasScanned ? t.scannedEmptyHint() : t.scanHint())
                    .font(.caption).foregroundStyle(Color.reefTextDim)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
    }

    @ViewBuilder private var detail: some View {
        if model.isScanning || model.refiningFaces {
            // Single authoritative progress + Cancel surface for BOTH a scan and a
            // face-refine, shown regardless of whether groups already exist. A
            // refine runs OVER a full set of groups, so without this its progress
            // and Cancel would be hidden behind GroupReview — the app would look
            // finished-but-locked with no way to stop the pass.
            scanHero
        } else if model.browseMode {
            if let id = categorySelection, let c = model.categories.first(where: { $0.id == id }) {
                CategoryBrowse(category: c, model: model, t: t)
            } else {
                placeholder("square.grid.2x2", t.selectCategory())
            }
        } else if let id = selection, let g = model.groups.first(where: { $0.id == id }) {
            GroupReview(group: g, model: model, t: t,
                        contentWidth: $galleryWidth,
                        focusedFrame: contentActive ? focusedFrame : nil,
                        isExactDupeGroup: model.exactDupeGroupIDs.contains(g.id),
                        sectionTitle: model.confidentGroups.contains(where: { $0.id == g.id }) ? t.sectionConfidentName() : t.sectionPendingName(),
                        protectedHintFrame: protectedHintFrame,
                        onCardVerb: { verb, uuid in performCardVerb(verb, on: uuid, in: g.id) })
                .focusable()
                // W1.5 (owner dogfood ruling): pane focus is shown by dimming
                // the OTHER pane, not by the system's default focus glow — that
                // glow was the "orange vertical divider" the owner saw lighting
                // up the whole content pane. `onboarding` below already
                // disables it for the same reason; this arm was the miss.
                .focusEffectDisabled()
                .focused($gridFocused)
                .onKeyPress { handleGridKey($0) }
                // Belt-and-braces Esc: macOS may deliver Esc as the cancel
                // COMMAND rather than a key press depending on input source,
                // so route the exit command explicitly alongside onKeyPress.
                // `.onExitCommand` is macOS/tvOS-only. iOS needs no twin: a
                // hardware Esc arrives as a key press (handleGridKey), and
                // touch closes the preview with its own button.
                #if os(macOS)
                .onExitCommand {
                    if loupeOpen { loupeOpen = false; previewID = nil }
                    else { sidebarFocused = true }
                }
                #endif
        } else if model.groups.isEmpty {
            // Focusable so the bare "?" cheat-sheet key works on the first-run
            // screen too (the sidebar isn't focusable until groups exist). The
            // focus ring is suppressed so the whole pane doesn't glow.
            onboarding
                .focusable()
                .focusEffectDisabled()
                .onKeyPress { kp in
                    if kp.characters == "?" { toggleHelp(); return .handled }
                    // SPEC §2: this screen is the top level — Esc has nowhere to
                    // go up to, so it does nothing, silently (not a beep).
                    if kp.key == .escape { return .handled }
                    return .ignored
                }
        } else {
            placeholder("photo.on.rectangle.angled", t.selectCluster())
        }
    }

    private func placeholder(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(Color.reefBorder)
                .accessibilityHidden(true)
            Text(text).foregroundStyle(Color.reefTextDim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // No photos on this surface — let the frosted backdrop through.
        .background(ReefBackdrop())
    }

    /// The single, authoritative scan-progress display. Lives in the detail
    /// pane; every other surface (sidebar empty state, status bar) stays quiet
    /// while scanning so the user never sees two competing spinners.
    private var scanHero: some View {
        VStack(spacing: 14) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(Color.reefMint)
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                .accessibilityHidden(true)   // decorative; the text below is the status
            if let frac = model.progressFraction {
                ProgressView(value: frac)
                    .tint(.reefMint)
                    .frame(maxWidth: 320)
                Text("\(Int((frac * 100).rounded()))%")
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.default, value: Int((frac * 100).rounded()))
            } else {
                ProgressView()
                    .tint(.reefMint)
            }
            Text(model.progress)
                .font(.callout)
                .foregroundStyle(Color.reefTextDim)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            if model.isScanning || model.refiningFaces {
                // ⌘. is registered on the MENU item (Commands.swift), not here:
                // one shortcut, one owner, and the cheat sheet can document it
                // (SPEC §2 — "任一 ⌘. 停止進行中的作業" works from any zone,
                // not only while this hero view happens to be on screen).
                Button(t.cancelScanButton()) { model.cancelScan() }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    /// First-run call to action in the big detail pane — gives a brand-new user
    /// an obvious place to start instead of hunting for a toolbar icon.
    private var onboarding: some View {
      ScrollView {
        VStack(spacing: 16) {
            if model.isScanning || model.refiningFaces {
                scanHero
            } else {
                Image(systemName: "rectangle.stack.badge.minus")
                    .font(.system(size: 52)).foregroundStyle(Color.reefMint)
                // No wordmark and no version here (designer item 12): the window
                // already carries the name, and the version belongs in About,
                // which macOS builds from Info.plist for free.
                Text(t.privacyPitch(qualityAvailable: model.qualityAvailable))
                    .font(.callout)
                    .foregroundStyle(Color.reefTextDim)
                    .multilineTextAlignment(.center).frame(maxWidth: 520)
                Text(t.scanHint())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.reefMint)
                    .padding(.top, 2)
                LazyVGrid(columns: onboardColumns, spacing: 14) {
                    onboardCard(title: t.scan(), icon: "sparkle.magnifyingglass",
                                caption: t.tipScan(), prominent: true) {
                        requestScan(.burst)
                    }
                    onboardCard(title: t.lookAlikes(), icon: "rectangle.on.rectangle",
                                caption: t.tipLookAlikes(), prominent: false) {
                        requestScan(.lookAlikes)
                    }
                    onboardCard(title: t.similarSets(), icon: "square.grid.3x3.topleft.filled",
                                caption: t.tipSimilarSets(), prominent: false) {
                        requestScan(.similarSets)
                    }
                }
                .frame(maxWidth: 720)
                .padding(.top, CVERSpacing.sm)
                .padding(.horizontal, CVERSpacing.xl)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 460)
        .padding(.vertical, CVERSpacing.xl)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      // No photos on the onboarding surface — frosted backdrop, not flat fill.
      .background(ReefBackdrop())
    }

    /// Adaptive columns so the start cards wrap (and never clip) as the window
    /// narrows: three across when there's room, down to one on a slim pane.
    private let onboardColumns = [GridItem(.adaptive(minimum: 200, maximum: 240), spacing: 14)]

    private func onboardCard(title: String, icon: String, caption: String,
                             prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 22))
                    .foregroundStyle(prominent ? Color.reefGround : Color.reefMint)
                    .frame(height: 26)
                Text(title).font(.headline)
                    .foregroundStyle(prominent ? Color.reefGround : .white)
                Text(caption).font(.caption)
                    .foregroundStyle(prominent ? Color.reefGround.opacity(0.8) : Color.reefTextDim)
                    .multilineTextAlignment(.center).lineLimit(3)
            }
            .frame(maxWidth: .infinity, minHeight: 140)
            .padding(CVERSpacing.md)
            .onboardCardSurface(prominent: prominent)
        }
        .buttonStyle(PressableCard())
    }

    // MARK: scope bar (media type + source picker)

    /// The persistent bar atop the detail pane. Two controls side by side:
    ///   • Segmented tab — Photos only vs. Photos + Videos (applies to next scan)
    ///   • Source menu — Whole Library or a specific album
    /// Both are disabled while a scan is running.
    private var scopeBar: some View {
        HStack(spacing: 10) {
            Picker("", selection: $model.includeVideo) {
                Text(t.scopePhotosOnly()).tag(false)
                Text(t.scopeWithVideo()).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel(t.scopeMediaLabel())
            .disabled(model.isScanning)
            .frame(maxWidth: 260)

            sourceMenu
        }
        .padding(.horizontal, CVERSpacing.lg).padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.reefBorder), alignment: .bottom)
    }

    /// Persistent notice that a stale-token restore cleared app-seeded suggestions.
    /// Unlike the launch banner it stays until the user rescans or dismisses it —
    /// the drop happened at the exact moment they were least likely to be watching,
    /// so a vanishing banner would leave "where did my pre-marks go?" unanswered.
    @ViewBuilder private var staleRestoreBar: some View {
        if let n = model.staleRestoreClearedCount {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.reefAmber)
                Text(t.staleRestoreBar(n))
                    .font(.callout)
                    .foregroundStyle(Color.reefText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(t.staleRestoreRescan()) { requestScan(model.lastScanKind) }
                    .buttonStyle(.borderedProminent)
                    .tint(.reefMint)
                    .controlSize(.small)
                Button { model.staleRestoreClearedCount = nil } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.reefTextDim)
                .accessibilityLabel(t.staleRestoreDismiss())
            }
            .padding(.horizontal, CVERSpacing.lg).padding(.vertical, CVERSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(Color.reefAmber.opacity(0.12))
            .background(.ultraThinMaterial)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.reefBorder), alignment: .bottom)
        }
    }

    /// Standing, dismissible bar for every DEGRADED PROTECTION state. Doctrine:
    /// a degraded state must be visible — a protection the user cannot see is
    /// indistinguishable from no protection, and this app's entire promise is
    /// "it never deletes a photo you wanted". Covers: the sidecar isn't provably
    /// the library in use; frames whose edit state couldn't be read (kept safe);
    /// exact duplicates left unmarked because the copy carries albums/a caption;
    /// marks whose photo vanished; a deletion history repaired from a journal.
    @ViewBuilder private var degradedProtectionBar: some View {
        let lines = degradedProtectionLines
        if !lines.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Color.reefAmber)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(lines, id: \.self) { line in
                        Text(line)
                            .font(.callout)
                            .foregroundStyle(Color.reefText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                Button {
                    model.journalRecoveredCount = nil
                    model.vanishedMarkCount = nil
                    model.uniqueMetadataWithheld = 0
                    degradedProtectionDismissed = true
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.reefTextDim)
                .accessibilityLabel(t.staleRestoreDismiss())
            }
            .padding(.horizontal, CVERSpacing.lg).padding(.vertical, CVERSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(Color.reefAmber.opacity(0.10))
            .background(.ultraThinMaterial)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.reefBorder), alignment: .bottom)
        }
    }

    private var degradedProtectionLines: [String] {
        var out: [String] = []
        if let n = model.journalRecoveredCount { out.append(t.journalRecovered(n)) }
        if let n = model.vanishedMarkCount { out.append(t.vanishedMarks(n)) }
        guard !degradedProtectionDismissed else { return out }
        // Only while there is a scan to be degraded ABOUT: the unverified-library
        // line before the first scan would be a warning about nothing.
        if model.hasScanned && model.qualityAvailable,
           case .unverified(let reason) = model.libraryIdentity {
            out.append(t.libraryUnverified(reason))
        }
        let undetermined = model.undeterminedEditCount
        if undetermined > 0 { out.append(t.protectionDegraded(undetermined)) }
        if model.uniqueMetadataWithheld > 0 {
            out.append(t.uniqueMetadataWithheld(model.uniqueMetadataWithheld))
        }
        // Every frame/video snapsift could not classify at all — never a
        // delete candidate; points at the one place the human can act on it.
        // `model.hasScanned` guard: same reasoning as libraryUnverified above.
        if model.hasScanned && model.unclassifiableCount > 0 {
            out.append(t.unverifiableInAlbum(model.unclassifiableCount,
                                             album: AlbumWriter.albumNeedsLook(t)))
        }
        return out
    }

    /// Persistent post-commit report of everything the delete HELD BACK — the
    /// same treatment staleRestoreBar earned, for the same reason: the news
    /// arrives at the exact moment the user is least likely to be watching.
    @ViewBuilder private var commitNoticeBar: some View {
        if let notice = commitNotice {
            HStack(spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(Color.reefMint)
                Text(notice)
                    .font(.callout)
                    .foregroundStyle(Color.reefText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button { commitNotice = nil } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.reefTextDim)
                .accessibilityLabel(t.staleRestoreDismiss())
            }
            .padding(.horizontal, CVERSpacing.lg).padding(.vertical, CVERSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(Color.reefTeal.opacity(0.12))
            .background(.ultraThinMaterial)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.reefBorder), alignment: .bottom)
        }
    }

    /// A compact menu that lets the user pick "Whole Library" or a specific album.
    /// Albums are loaded once when access is granted; the list is sorted A→Z.
    private var sourceMenu: some View {
        Menu {
            // Whole-library option at the top, always visible.
            Button {
                model.scanSource = .wholeLibrary
            } label: {
                if case .wholeLibrary = model.scanSource {
                    Label(t.sourceWholeLibrary(), systemImage: "checkmark")
                } else {
                    Text(t.sourceWholeLibrary())
                }
            }

            if !model.albums.isEmpty {
                Divider()
                ForEach(model.albums) { album in
                    Button {
                        model.scanSource = .album(album)
                    } label: {
                        if case .album(let current) = model.scanSource, current.id == album.id {
                            Label(albumMenuLabel(album), systemImage: "checkmark")
                        } else {
                            Text(albumMenuLabel(album))
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "rectangle.stack")
                    .font(.caption)
                Text(sourceMenuTitle)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(Color.reefMint)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.reefDeep.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous)
                    .strokeBorder(Color.reefBorder, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .disabled(model.isScanning)
        .help(t.sourcePickerLabel())
    }

    private var sourceMenuTitle: String {
        switch model.scanSource {
        case .wholeLibrary: return t.sourceWholeLibrary()
        case .album(let a): return a.title
        case .identifiers: return model.scanSource.displayTitle
        }
    }

    private func albumMenuLabel(_ album: AlbumItem) -> String {
        if album.estimatedCount >= 0 {
            return "\(album.title)  (\(album.estimatedCount))"
        }
        // No cached count yet — show the documented placeholder rather than an
        // unqualified title that reads as "0" or "unknown".
        return "\(album.title)  (\(t.albumCountUnknown()))"
    }

    // MARK: status bar (reclaim summary)

    private var statusBar: some View {
        HStack(spacing: 10) {
            if model.totalDeletions > 0 {
                Image(systemName: "internaldrive").foregroundStyle(Color.reefMint)
                Text(t.reclaimSummary(count: model.totalDeletions, bytes: model.reclaimableBytes))
                    .foregroundStyle(Color.reefText)
            }
            Spacer()
            // W1.5: this used to also show `t.appleRanked()` here whenever
            // `model.qualityAvailable` — the exact same line GroupReview's own
            // header already shows (`qualityAvailable` gate, `body` above).
            // Owner's dogfood screenshot caught the duplicate; the group
            // header is the one source, per spec §3 item 4.
            if !model.qualityAvailable && model.hasScanned {
                // The missing "X MB freed" estimate must be explained, not
                // silently absent: without Full Disk Access the sidecar (quality
                // scores + real file sizes) can't be read.
                Button { openFullDiskAccessSettings() } label: {
                    Label(t.fdaHint(), systemImage: "internaldrive.badge.questionmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.reefTextDim)
                .help(t.fdaHintHelp())
            }
            // FIX 3: always-visible commit button in the status bar.
            // The toolbar Delete button is the last of ~6 primaryAction items and
            // collapses into the » overflow on narrow windows, making it
            // unreachable. This button is ALWAYS visible and calls the same
            // runDelete() so the user can always commit their marked deletions.
            if model.totalDeletions > 0 {
                Button(role: .destructive) {
                    Task { await runDelete() }
                } label: {
                    Label(t.statusBarDeleteN(model.totalDeletions), systemImage: "trash.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.reefRed)
                // A commit must never race a pipeline that is rebuilding
                // `groups` — same gate as every other toolbar action, INCLUDING
                // the album write. This button is the always-visible one, so it
                // was the only way to reach the pre-commit sheet during a
                // "Sort into Albums" run: the sheet appeared, the user confirmed,
                // `deleteReviewed` refused, and nothing said so.
                .disabled(deleting || model.isScanning || model.refiningFaces
                          || model.isWritingAlbums)
            }
        }
        .font(.caption)
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(.ultraThinMaterial)
        .overlay(Rectangle().frame(height: 1).foregroundStyle(Color.reefBorder), alignment: .top)
        // W1.5: measure this bar's real height so the help panel (below) can
        // reserve exactly that much room instead of guessing — see
        // `StatusBarHeightKey`.
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: StatusBarHeightKey.self, value: geo.size.height)
            }
        )
    }

    @ViewBuilder private var bannerView: some View {
        if let banner {
            Text(banner)
                .font(.callout).foregroundStyle(.white)
                .padding(.horizontal, CVERSpacing.lg).padding(.vertical, 10)
                // Glass capsule: teal identity over frosted material with a
                // hairline — depth instead of a flat colored blob.
                .background(Color.reefTeal.opacity(0.85), in: Capsule())
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // MARK: toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        #if os(iOS)
        // iPhone nav bars fit ~3 items — the six desktop actions collapse into
        // one menu. Every action stays reachable; hardware keyboards still get
        // the ⌘-shortcuts via the shared handlers.
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { requestScan(.burst) } label: {
                    Label(t.scan(), systemImage: "sparkle.magnifyingglass")
                }.disabled(model.isScanning || model.refiningFaces)
                Button { requestScan(.lookAlikes) } label: {
                    Label(t.lookAlikes(), systemImage: "rectangle.on.rectangle")
                }.disabled(model.isScanning || model.refiningFaces)
                Button { requestScan(.similarSets) } label: {
                    Label(t.similarSets(), systemImage: "square.grid.3x3.topleft.filled")
                }.disabled(model.isScanning || model.refiningFaces)
                Divider()
                Button { Task { await model.refineWithFaces(t) } } label: {
                    Label(t.faces(model.facesApplied), systemImage: "face.smiling")
                }.disabled(model.groups.isEmpty || model.refiningFaces || model.isScanning)
                Button { Task { await runWriteAlbums() } } label: {
                    Label(t.sortIntoAlbums(), systemImage: "rectangle.stack.badge.plus")
                }.disabled(model.groups.isEmpty || model.isWritingAlbums || writingAlbums || model.isScanning)
                Divider()
                Button { showHistorySheet = true } label: {
                    Label(t.historyTitle(), systemImage: "clock.arrow.circlepath")
                }
            } label: {
                Image(systemName: "sparkle.magnifyingglass")
            }
            .accessibilityLabel(t.actionsMenuLabel())
        }
        ToolbarItem { languageMenu }
        #else
        ToolbarItem(placement: .primaryAction) {
            Button { requestScan(.burst) } label: {
                Label(t.scan(), systemImage: "sparkle.magnifyingglass")
            }
            .help(t.tipScan())
            // deleting/isWritingAlbums: a scan started while either commit is
            // in flight races it over `groups` — mirror the model guards here
            // (and in menuBridge.canScan, which owns the ⌘-shortcuts now) so
            // the action can't even present the rescan dialog.
            .disabled(model.isScanning || model.refiningFaces || model.isWritingAlbums || deleting)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { requestScan(.lookAlikes) } label: {
                Label(t.lookAlikes(), systemImage: "rectangle.on.rectangle")
            }
            .help(t.tipLookAlikes())
            .disabled(model.isScanning || model.refiningFaces || model.isWritingAlbums || deleting)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { requestScan(.similarSets) } label: {
                Label(t.similarSets(), systemImage: "square.grid.3x3.topleft.filled")
            }
            .help(t.tipSimilarSets())
            .disabled(model.isScanning || model.refiningFaces || model.isWritingAlbums || deleting)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { Task { await model.refineWithFaces(t) } } label: {
                Label(t.faces(model.facesApplied), systemImage: "face.smiling")
            }
            .help(t.tipFaces())
            .disabled(model.groups.isEmpty || model.refiningFaces || model.isScanning || model.isWritingAlbums || deleting)
        }
        ToolbarItem(placement: .primaryAction) {
            Button { Task { await runWriteAlbums() } } label: {
                Label(t.sortIntoAlbums(), systemImage: "rectangle.stack.badge.plus")
            }
            .help(t.tipSortIntoAlbums())
            .disabled(model.groups.isEmpty || model.isWritingAlbums || writingAlbums || model.isScanning || deleting)
        }
        // FIX 3: The toolbar Delete button stays for discoverability, but the
        // keyboard shortcut moves to the always-visible status-bar button so it
        // never disappears in » overflow. The toolbar button is a secondary path.
        ToolbarItem(placement: .primaryAction) {
            Button(role: .destructive) { Task { await runDelete() } } label: {
                Label(t.deleteN(model.totalDeletions), systemImage: "trash")
            }
            .tint(.reefRed)
            .disabled(model.totalDeletions == 0 || deleting || model.isScanning || model.refiningFaces || model.isWritingAlbums)
        }
        // Feature 4: history toolbar button
        ToolbarItem {
            Button { showHistorySheet = true } label: {
                Label(t.historyTitle(), systemImage: "clock.arrow.circlepath")
            }
            .help(t.historyTitle())
        }
        ToolbarItem {
            Button { toggleHelp() } label: {
                Image(systemName: "questionmark.circle")
            }
            .help(t.helpTitle())
            .accessibilityLabel(t.helpTitle())   // icon-only: VoiceOver needs a name
        }
        ToolbarItem { languageMenu }
        #endif
    }

    private func runWriteAlbums() async {
        guard mode == .photos else { return }
        writingAlbums = true
        defer { writingAlbums = false }
        do {
            let msg = try await model.writeAlbums(t)
            showBanner(msg)
        } catch {
            albumErrorMessage = error.localizedDescription
        }
    }

    /// Step 1: build the pre-commit data and show the review sheet.
    /// The actual PHPhotoLibrary delete only happens after the user confirms.
    private func runDelete() async {
        guard mode == .photos, !folderModel.isBusy else { return }
        // The .disabled gates above cover the buttons; this covers the ⌘⌫
        // shortcut and any future caller. isWritingAlbums included: confirming a
        // delete during an album write used to produce a sheet whose Confirm did
        // nothing at all.
        guard model.totalDeletions > 0, !deleting,
              !model.isScanning, !model.refiningFaces, !model.isWritingAlbums else { return }
        // LIVE survival check before the sheet is drawn. The sheet's "KEEP
        // IMG_1234" is the promise the whole surface rests on; between the scan
        // and this moment (hours, on a big library) that photo can have been
        // deleted from an iPhone — and it is the likeliest one to be, since the
        // natural human action is "two identical shots, bin one". The check
        // covers EVERY frame a group would leave behind, not just the nominated
        // keeper (red-team r2 P1-2). Such a group is shown as WITHDRAWN and
        // contributes nothing to the totals; the commit re-checks independently
        // right before performChanges, because the sheet can sit open for a long
        // time too.
        let withdrawn = await model.withdrawnGroupIDs()
        let pendingGroups = model.groups.compactMap { g -> PreCommitGroup? in
            let toRemove = g.photos.filter { g.isDelete($0) }
            guard !toRemove.isEmpty else { return nil }
            // keeper == nil is the genuine no-survivor case (user force-rejected
            // every frame). Such groups MUST still appear in the sheet — dropping
            // them here would delete photos the confirmation never displayed.
            // `isKeeper` is Core `namedSurvivor`, so this row, the no-survivor
            // checkbox and the commit all read one answer.
            let keeper = g.photos.first(where: { g.isKeeper($0) })
            let why = keeperReason(photos: g.photos, keeperID: keeper?.uuid ?? g.keeperID)
            return PreCommitGroup(
                id: g.id,
                keeper: keeper,
                keeperReason: why,
                toRemove: toRemove,
                includeProtected: g.includeProtected,
                withdrawal: withdrawn[g.id],
                uniqueMetadataIDs: model.uniqueMetadataIDs.intersection(toRemove.map(\.uuid))
            )
        }
        let withheld = pendingGroups.filter(\.keeperMissing)
        let withdrawnDeletions = withheld.reduce(0) { $0 + $1.toRemove.count }
        let withdrawnBytes = withheld.reduce(0) { $0 + $1.toRemove.reduce(0) { $0 + $1.size } }
        preCommitPayload = PreCommitPayload(
            groups: pendingGroups,
            // Withdrawn groups are displayed but not committed, so they must not
            // be counted in "Move N photos" or in the space estimate either.
            deletions: model.totalDeletions - withdrawnDeletions,
            bytes: model.reclaimableBytes - withdrawnBytes,
            protectedCount: pendingGroups.filter { !$0.keeperMissing }
                .reduce(0) { $0 + $1.toRemove.filter(\.isProtected).count },
            noSurvivor: noSurvivorCountForCurrentGroups(),
            withdrawnCount: withheld.count
        )
        // A set withdrawn from this commit (its keeper is gone from the
        // library) is an amber row in the sheet — say it as the sheet opens.
        if !withheld.isEmpty { announce(t.preCommitWithdrawnWarning(withheld.count)) }
    }

    /// Step 2: the actual delete — called only after the user confirmed the sheet.
    private func performDelete() async {
        guard mode == .photos, !folderModel.isBusy else { return }
        // Re-entry guard: the sheet's ⌘⏎ can be delivered twice before its
        // teardown lands, and a doubled commit would book every deletion twice
        // in the audit log. Main-actor tasks run FIFO, so the first task's
        // `deleting = true` always precedes the second task's check.
        guard !deleting else { return }
        // Capture the marked count for the lock overlay BEFORE deleteReviewed
        // mutates groups — a big commit can hold the window for minutes, so the
        // copy names the number ("Deleting N photos…") instead of a bare spinner.
        deletingCount = model.totalDeletions
        deleting = true
        defer { deleting = false }
        do {
            var protectedDropped = 0
            var burstSkipped = 0
            var undeterminedSkipped = 0
            var keeperMissing = 0
            var noSurvivorLeft = 0
            let n = try await model.deleteReviewed(
                staleWarning: { [self] staleCount, foundCount in
                    // FIX 3: stale-asset warning — suspend until the user responds.
                    // We surface an alert, then resume via CheckedContinuation.
                    return await withCheckedContinuation { cont in
                        staleAlertData = (staleCount: staleCount, foundCount: foundCount)
                        staleAlertContinuation = cont
                    }
                },
                onProtectedDropped: { protectedDropped = $0 },
                onBurstSkipped: { burstSkipped = $0 },
                onUndeterminedSkipped: { undeterminedSkipped = $0 },
                onKeeperMissing: { keeperMissing = $0 },
                onNoSurvivorLeft: { noSurvivorLeft = $0 }
            )
            if !model.groups.contains(where: { $0.id == selection }) { selection = nil }
            // FIX 5: success banner explicitly states the 30-day recovery window
            // (mirrors the pre-commit sheet language — same promise, same place).
            // The pure success message is a transient toast; anything the commit
            // HELD BACK (frames protected since the scan, burst representatives
            // skipped, edit-state-undetermined frames, a missing audit record)
            // is trust-relevant and lands at the exact moment the user looks
            // away — it gets the persistent bar, dismissed only by hand.
            if n > 0 { showBanner(t.deletedBanner(n)) }
            var held: [String] = []
            if protectedDropped > 0 { held.append(t.commitProtectedKept(protectedDropped)) }
            if burstSkipped > 0 { held.append(t.commitBurstSkipped(burstSkipped)) }
            if undeterminedSkipped > 0 { held.append(t.commitUndeterminedSkipped(undeterminedSkipped)) }
            if keeperMissing > 0 { held.append(t.commitKeeperMissing(keeperMissing)) }
            if noSurvivorLeft > 0 { held.append(t.commitNoSurvivorLeft(noSurvivorLeft)) }
            if model.lastDeleteAuditFailed { held.append(t.commitAuditFailed()) }
            if !held.isEmpty { commitNotice = held.joined(separator: "  ·  ") }
        } catch {
            // Cancelling macOS's own delete-confirmation sheet is a normal user
            // decision, not a failure — it must never trigger the scary
            // "delete failed, open Settings" alert.
            if let ph = error as? PHPhotosError, ph.code == .userCancelled { return }
            // Blocked by another library write: the user confirmed a destructive
            // action and nothing happened. That is news, not an error — say it
            // plainly instead of the "delete failed, open Settings" alert.
            if case CommitError.busy = error {
                commitNotice = t.commitBusy()
                return
            }
            // FIX 2: failed delete must be LOUD and actionable, not a silent 3s banner.
            // A destructive action that fails invisibly breaks trust completely.
            // Only a permission problem (access downgraded to Selected Photos)
            // warrants the Settings path; any other failure left nothing deleted,
            // so the alert says so plainly and offers retry instead of Settings.
            deleteErrorIsPermission = PHPhotoLibrary.authorizationStatus(for: .readWrite) != .authorized
            deleteErrorAlert = true
        }
    }

    /// Compute no-survivor group count for the current model state.
    private func noSurvivorCountForCurrentGroups() -> Int {
        let inputs = model.groups.map { g in
            (photos: g.photos, rejected: g.rejected, includeProtected: g.includeProtected)
        }
        return noSurvivorGroupCount(inputs)
    }

    private func showBanner(_ text: String) {
        bannerGeneration += 1
        let gen = bannerGeneration
        withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) { banner = text }
        // The banner is a 3.2 s visual; say it too (scan finished, sorted into
        // albums, deleted N, withheld N — everything that reports here).
        announce(text)
        Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            // A generation counter (not a text compare) also handles the same
            // message shown twice in quick succession without early dismissal.
            if bannerGeneration == gen { withAnimation(reduceMotion ? nil : .easeOut) { banner = nil } }
        }
    }

    /// Speak a state change to assistive technology. Nothing in this app
    /// changed audibly before checks-b: a mark, an un-mark, a new keeper, a
    /// finished scan were all colour and position only.
    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    /// Announce what a verb just did to a set, with the counts AFTER it — read
    /// from the model, not from the (pre-verb) group value the caller holds.
    private func announceSet(_ id: ReviewGroup.ID, _ line: (ReviewGroup, Int, Int) -> String) {
        guard let g = model.groups.first(where: { $0.id == id }) else { return }
        announce(line(g, g.deletionIDs.count, g.photos.count))
    }
}

/// The side-by-side review grid for one cluster.
struct GroupReview<Model: GroupReviewModel>: View {
    let group: ReviewGroup
    @ObservedObject var model: Model
    let t: L10n
    // Pass 2a (FIX 2): measured content width for the justified-rows layout.
    // Owned by ContentView (see `galleryWidth`) so the ↑/↓ row-walk and the
    // gallery pack the SAME rows — a second copy of this number is a layout the
    // keyboard would walk while the user looks at another.
    @Binding var contentWidth: CGFloat
    var focusedFrame: String? = nil
    /// True when the parent confirmed this group as an exact-duplicate cluster.
    var isExactDupeGroup: Bool = false
    /// Window title = the section this group lives in (the frame count is on the
    /// sidebar row; it is not repeated here).
    var sectionTitle: String = ""
    /// Frame currently showing the "protected — ⇧X to force" hint (from keyboard handler).
    var protectedHintFrame: String? = nil
    /// Every pointer / touch / VoiceOver verb on a card goes out through this
    /// one closure (ContentView `performCardVerb`), which calls the handlers
    /// the keys call. The card itself never touches the model: a click used to
    /// `promote` right here, which made "just looking" a mutation and left the
    /// mouse with no way to cross one photo out, undo that, or open the preview.
    var onCardVerb: ((CardVerb, String) -> Void)? = nil
    /// Folder Mode has no large preview (no loupe), so its cards offer no
    /// "Open preview" and a double-click there only focuses.
    private var offersPreview: Bool { !model.isFolderReview }

    // FIX C: confirmation alert state for including protected frames in deletion.
    @State private var showDeleteProtectedAlert = false

    /// The focused card whose control buttons have been on screen for longer
    /// than a double-click takes. Until then they are drawn but inert (Core
    /// `cardControlsHittable`): the click that focused the card is what made
    /// them appear, and the second click of a double-click must reach the
    /// card (preview), not a "cross out" button that slid in under it.
    @State private var armedFrame: String?
    /// The card under the pointer, and the one whose hover-shown controls have
    /// been on screen for a double-click interval (same rule as `armedFrame`).
    @State private var hoveredFrame: String?
    @State private var hoverArmedFrame: String?
    private static var doubleClickInterval: TimeInterval {
        #if os(macOS)
        return NSEvent.doubleClickInterval
        #else
        return 0.35   // UIKit's double-tap window; there is no public constant
        #endif
    }

    /// Horizontal gap between frames in a row (and vertical gap between rows).
    /// Static: the keyboard handler needs the identical spacing to re-pack rows.
    static var gallerySpacing: CGFloat { 8 }
    private var gallerySpacing: CGFloat { Self.gallerySpacing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(model.isFolderReview
                         ? t.folderReviewCounts(count: group.photos.count, marked: group.deletionIDs.count)
                         : t.clusterHeader(count: group.photos.count, span: group.spanSec, delete: group.deletionIDs.count))
                        .font(.callout).foregroundStyle(Color.reefTextDim)
                    if model.qualityAvailable {
                        Label(t.appleRanked(), systemImage: "wand.and.stars")
                            .font(.caption2).foregroundStyle(Color.reefMint)
                            .help(t.tipAppleRanked())
                    }
                    Spacer()
                    // FIX C: "Include protected" toggle — shown when the group has
                    // protected frames AND is armed (deleteAll), and ALWAYS while
                    // the override is actually in effect: un-rejecting one ordinary
                    // frame drops deleteAll, and the escape hatch must not vanish
                    // while protected frames are still marked for deletion.
                    if (group.deleteAll && group.protectedCount > 0)
                        || (group.includeProtected && group.protectedDeletionCount > 0) {
                        if group.includeProtected {
                            // Toggling OFF clears the override immediately — no confirm needed.
                            Button {
                                model.setIncludeProtected(group: group.id, value: false)
                            } label: {
                                Label(model.isFolderReview ? t.folderIncludingProtected(group.protectedCount) : t.includingProtected(group.protectedCount),
                                      systemImage: "lock.open.fill")
                            }
                            .buttonStyle(.bordered)
                            .tint(.reefAmber)
                            .help(model.isFolderReview ? t.folderTipIncludeProtected() : t.tipIncludeProtected())
                        } else {
                            // Toggling ON shows a confirmation alert before taking effect.
                            Button {
                                showDeleteProtectedAlert = true
                            } label: {
                                Label(model.isFolderReview ? t.folderIncludeProtected(group.protectedCount) : t.includeProtected(group.protectedCount),
                                      systemImage: "lock.open")
                            }
                            .buttonStyle(.bordered)
                            .tint(Color.reefTextDim)
                            .help(model.isFolderReview ? t.folderTipIncludeProtected() : t.tipIncludeProtected())
                        }
                    }
                    // FIX 4: distinguish "armed with actual deletions" from
                    // "armed but all frames are protected → nothing will be deleted".
                    // The all-protected case must NOT show a solid-red "Deleting all"
                    // label — that implies a delete will happen, which it won't.
                    // Use amber + a distinct "All protected" label instead so the
                    // visual state truthfully reflects what will happen.
                    if group.deleteAll && group.deletionIDs.isEmpty {
                        // Armed but all-protected: a non-red "all protected" pill
                        // that also DISARMS on tap. It's a real Button (not a
                        // gesture-on-Label) so it gets keyboard focus, VoiceOver
                        // button semantics, and pressed feedback — it changes an
                        // arming state, so it must not read as a static badge.
                        Button { model.toggleDeleteAll(group: group.id) } label: {
                            Label(t.deleteAllProtected(), systemImage: "lock.fill")
                                .font(.callout)
                                .foregroundStyle(Color.reefAmber)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color.reefAmber.opacity(0.15),
                                            in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous)
                                        .strokeBorder(Color.reefAmber.opacity(0.4), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(t.tipDeleteAllProtected())
                    } else {
                        Button { model.toggleDeleteAll(group: group.id) } label: {
                            Label(model.isFolderReview ? t.folderMarkOthers(group.deleteAll)
                                  : (group.deleteAll ? t.deletingAll() : t.deleteAll()),
                                  systemImage: group.deleteAll ? "trash.fill" : "trash")
                        }
                        .buttonStyle(.bordered)
                        .tint(group.deleteAll ? .reefRed : .reefTeal)
                        .help(model.isFolderReview ? t.folderMarkOthersTip(group.deleteAll) : (group.deleteAll && group.includeProtected
                              ? t.tipDeleteAllIncludingProtected()
                              : t.tipDeleteAll()))
                    }
                    Button { model.keepAll(group: group.id) } label: {
                        Label(group.keepAll ? t.keepingAll() : t.keepAll(),
                              systemImage: group.keepAll ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .buttonStyle(.bordered)
                    .tint(group.keepAll ? .reefGreen : .reefTeal)
                    .help(t.tipKeepAll())
                    // Pass 2b: Save Rotation — visible only when the focused frame
                    // has a pending display rotation. Tapping arms the confirmation
                    // alert; ⇧⌘R is the keyboard path (the button's own shortcut).
                    saveRotationButton
                }
                // Pass 2a (FIX 2): aspect-true JUSTIFIED-ROWS gallery (Photos.app /
                // Lightroom pattern) replaces the square-crop LazyVGrid. Frames keep
                // their real shape; the pure JustifiedLayout helper packs them into
                // rows that fill the width. Width is captured via a background reader
                // so the row math reflows on window resize.
                if model.isFolderReview,
                   folderGroupHasMixedFormats(group.photos.compactMap { model.reviewFormat(for: $0.uuid) }) {
                    Label(t.folderMixedFormats(), systemImage: "info.circle")
                        .font(.callout).foregroundStyle(Color.reefAmber)
                        .fixedSize(horizontal: false, vertical: true)
                }
                justifiedGallery
            }
            .padding(CVERSpacing.lg)
        }
        .background(Color.reefGround)
        .navigationTitle(sectionTitle)
        .task(id: group.id) {
            await model.loadReviewDetails(for: group.photos.map(\.uuid))
        }
        // Arm the focused card's controls one double-click interval after the
        // focus landed there; any focus change restarts the wait.
        .task(id: focusedFrame) {
            armedFrame = nil
            guard let f = focusedFrame else { return }
            try? await Task.sleep(nanoseconds: UInt64(Self.doubleClickInterval * 1_000_000_000))
            if !Task.isCancelled { armedFrame = f }
        }
        .task(id: hoveredFrame) {
            hoverArmedFrame = nil
            guard let h = hoveredFrame else { return }
            try? await Task.sleep(nanoseconds: UInt64(Self.doubleClickInterval * 1_000_000_000))
            if !Task.isCancelled { hoverArmedFrame = h }
        }
        // FIX C: confirmation alert before protected frames enter the deletion set.
        // The model is only updated when the user explicitly confirms — Cancel is a
        // full no-op so accidentally tapping "Include protected" is reversible.
        .alert(model.isFolderReview ? t.folderProtectedTitle() : t.deleteProtectedAlertTitle(), isPresented: $showDeleteProtectedAlert) {
            Button(model.isFolderReview ? t.folderMarkAnyway() : t.deleteProtectedAlertConfirm(), role: .destructive) {
                model.setIncludeProtected(group: group.id, value: true)
            }
            Button(t.deleteProtectedAlertCancel(), role: .cancel) { }
        } message: {
            Text(model.isFolderReview ? t.folderProtectedBody(group.protectedCount) : t.deleteProtectedAlertBody(group.protectedCount))
        }
    }

    // MARK: - Pass 2b — Save Rotation button

    /// "Save Rotation" affordance: visible only when the focused frame has a
    /// pending display rotation. Tapping sets model.showSaveRotationConfirm = true;
    /// the actual confirmation alert is anchored at the top-level ContentView.
    @ViewBuilder private var saveRotationButton: some View {
        if !model.isFolderReview, let focused = focusedFrame, model.rotation(for: focused) % 4 != 0 {
            // Never offered for a frame that already carries the user's own
            // edits: saving would flatten them (PhotoKit hands back the RENDERED
            // version of an adjusted asset) and "Revert to Original" would then
            // also lose their crop. Nor for a frame whose edit state could not
            // be READ — `edited == false` is a placeholder there, not a finding,
            // and this is the one path in the app that rewrites a photo.
            // Disabled rather than hidden, with the reason in the tooltip — an
            // affordance that silently disappears reads as a bug — and the model
            // refuses both cases too, re-reading the flag live before it writes.
            let blocked = group.photos.first {
                $0.uuid == focused && ($0.edited || $0.editedUndetermined)
            }
            let blockedReason: RotationSaveError? = blocked.map {
                $0.edited ? .frameAlreadyEdited : .frameEditStateUnknown
            }
            Button { model.showSaveRotationConfirm = true } label: {
                Label(t.saveRotationButton(), systemImage: "arrow.clockwise.circle.fill")
            }
            .buttonStyle(.bordered)
            .tint(.reefMint)
            .help(blockedReason.map { t.saveRotationErrorBody($0) } ?? t.tipSaveRotation())
            .disabled(blockedReason != nil)
            .keyboardShortcut("r", modifiers: [.shift, .command])
        }
    }

    // MARK: - Pass 2a — justified-rows gallery (FIX 2)

    /// Nominal row height, responsive to window width: a bit shorter on a slim
    /// pane, taller on a wide one, clamped to a sensible band. The formula lives
    /// in Core (`JustifiedLayout.targetHeight`) because the ↑/↓ row-walk has to
    /// reproduce this exact layout — see `moveFrameByRow`.
    private var targetRowHeight: CGFloat {
        CGFloat(JustifiedLayout.targetHeight(forWidth: Double(contentWidth)))
    }

    /// The aspect-true gallery: pure JustifiedLayout math packs frames (using
    /// each frame's orientation- + rotation-corrected aspect) into rows that fill
    /// the measured content width; the trailing row keeps the target height. The
    /// focus highlight, keeper/reject/protected borders, reason badges, keyboard
    /// focus model and click-to-focus are all preserved per card.
    private var justifiedGallery: some View {
        let aspects = group.photos.map { model.displayAspect(for: $0) }
        let rows = JustifiedLayout.rows(
            aspectRatios: aspects,
            containerWidth: Double(contentWidth),
            targetHeight: Double(targetRowHeight),
            spacing: Double(gallerySpacing)
        )
        // LazyVStack, not VStack: a look-alike group can chain into hundreds of
        // frames; an eager stack instantiates every card and fires every
        // network-allowed 2× thumbnail request at selection time. Laziness keeps
        // offscreen rows' .task from firing. Row heights are precomputed by
        // JustifiedLayout so laziness costs no layout accuracy.
        return LazyVStack(alignment: .leading, spacing: gallerySpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: gallerySpacing) {
                    ForEach(row.items, id: \.index) { item in
                        let p = group.photos[item.index]
                        card(for: p, index: item.index,
                             imageSize: CGSize(width: item.width, height: row.height))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Measure the available content width (already inside the .padding(CVERSpacing.lg)).
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: GalleryWidthKey.self, value: geo.size.width)
            }
        )
        .onPreferenceChange(GalleryWidthKey.self) { w in
            if abs(w - contentWidth) > 0.5 { contentWidth = w }
        }
    }

    private func card(for p: Photo, index: Int, imageSize: CGSize) -> some View {
        let keep = group.isKeeper(p)
        let del = group.isDelete(p)
        let focused = p.uuid == focusedFrame
        // An exact-dup non-keeper earns the teal "safe to remove" badge ONLY when
        // the group passed the strict predicate (dHash 0 + feature ≈0 + same size).
        // Protected frames stay amber regardless — they are never auto-deletable.
        // FIX D: exact-dup suggestions now use TEAL (reefTeal) not amber, to avoid
        // the color collision where "protected" and "interchangeable safe copy" both
        // showed amber despite having opposite meanings.
        let isExactSuggested = isExactDupeGroup && !keep && !p.isProtected
            && (!model.isFolderReview || group.autoSeeded.contains(p.uuid))
        // Protected frames (favorite / edited / document) are never auto-deletable
        // — show them amber + lock/reason badges, never red.
        let border: Color = keep ? .reefGreen
            : (p.isProtected ? .reefAmber
            : (isExactSuggested ? Color.reefTeal   // FIX D: teal = "safe to remove", not amber
            : (del ? .reefRed : .clear)))
        // Exact-dup non-keepers dim just like regular delete candidates.
        let dimmed = del || isExactSuggested
        let rejectVerb = cardRejectVerb(isMarked: group.rejected.contains(p.uuid),
                                        isProtected: p.isProtected,
                                        isUnverifiable: p.isUnverifiable)
        let send: (CardVerb) -> Void = { verb in onCardVerb?(verb, p.uuid) }
        return Hovering { hovering in
          ZStack(alignment: .topLeading) {
            // True-aspect, orientation-upright, display-rotatable image (FIX 1 + 3).
            // The thumbnail self-sizes to `box` and applies rotation correctly
            // (it swaps the pre-rotation layout box internally, so an odd turn is
            // never fill-cropped against the wrong shape).
            model.reviewThumbnail(for: p, box: imageSize)
                .opacity(dimmed ? 0.34 : 1)
            badge(p: p, keep: keep, del: del, exactSuggested: isExactSuggested)
            // W1.5 (owner dogfood ruling): moved from bottom-leading — it was
            // covered by the filename caption there. Top-trailing keeps the
            // same size and never collides with the KEEP/DELETE badge, which
            // stays top-leading (`badge(p:...)` above).
            if index < 9 {
                Text("\(index + 1)")
                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                    .frame(width: 18, height: 18)
                    .background(Color.reefGround.opacity(0.75), in: Circle())
                    .foregroundStyle(Color.reefMint)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            // Filename caption overlaid on a gradient strip so the card height
            // stays equal to the row height (justified rows need uniform height).
            VStack(alignment: .leading, spacing: 2) {
                if model.isFolderReview, let format = model.reviewFormat(for: p.uuid) {
                    FolderFormatBadge(format: format, t: t)
                }
                Text(p.filename.isEmpty ? String(p.uuid.prefix(8)) : p.filename)
                if let details = model.reviewDetails(for: p.uuid, t: t) { Text(details) }
            }
                .font(.caption2).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(Color.reefText)
                .padding(.horizontal, 6).padding(.vertical, CVERSpacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [.clear, Color.reefGround.opacity(0.85)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: imageSize.width, height: imageSize.height)
        .background(Color.reefDeep)
        .clipShape(RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous).strokeBorder(border, lineWidth: 2))
        // W1.5: focus ring drawn OUTSIDE the KEEP/amber/teal border so both
        // read at once — see `CVERFocusRing` in Chrome.swift.
        .cverFocusRing(focused)
        .contentShape(Rectangle())
        .cardHover()
        .onHover { inside in
            if inside { hoveredFrame = p.uuid } else if hoveredFrame == p.uuid { hoveredFrame = nil }
        }
        // Click / tap = FOCUS this card. Nothing changes; the ring shows where
        // you are and the controls below appear. Double-click = preview (the
        // Photos / Finder convention). The double-tap is `simultaneous` so the
        // single tap is not held back waiting for it — harmless, because the
        // single tap is read-only (Core `cardVerbIsReadOnly`).
        .onTapGesture {
            #if os(iOS)
            // iOS keeps main's touch behaviour: a tap focuses and opens the
            // preview (there is no hover and no double-click convention).
            send(.focus)
            if offersPreview { send(.preview) }
            #else
            send(.focus)
            #endif
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { send(.preview) },
                             including: offersPreview ? .all : .none)
        // The controls are attached AFTER the gestures, so they are not inside
        // them: clicking a button is that button's verb and nothing else.
        // Shown on the FOCUSED card — a state the app owns, reachable by click,
        // tap or arrow keys — and additionally on hover. Hover is never the
        // only way in (there is none on iOS).
        .overlay(alignment: .bottomTrailing) {
            if focused || hovering {
                let live = cardControlsHittable(
                    isFocused: focused,
                    focusAge: armedFrame == p.uuid ? Self.doubleClickInterval : 0,
                    hoverAge: hoverArmedFrame == p.uuid ? Self.doubleClickInterval : 0,
                    doubleClickInterval: Self.doubleClickInterval)
                cardControls(showKeep: !keep, rejectVerb: rejectVerb, send: send)
                    // Inert ⇒ the click passes through to the card beneath.
                    .allowsHitTesting(live)
                    .opacity(live ? 1 : 0.55)
            }
        }
        .overlay(alignment: .bottom) {
            if protectedHintFrame == p.uuid {
                // Unverifiable has no ⇧X override — a distinct hint that
                // doesn't advertise one, and points at the Needs-a-look album.
                Text(p.isUnverifiable ? t.unverifiableHint() : t.protectedHint())
                    .font(.subheadline.weight(.semibold))
                    // Was white on amber: 2.49:1, on the one line that explains
                    // why nothing happened. The chips' dark ink is 8.64:1.
                    .foregroundStyle(Color(hex: 0x1a1203))
                    .padding(.horizontal, CVERSpacing.sm).padding(.vertical, 5)
                    .background(Color.reefAmber.opacity(0.92), in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .allowsHitTesting(false)
            }
        }
        // Right-click / long-press: the same verbs, plus the two that have no
        // room on the card. Same closure, same handlers.
        .contextMenu {
            if !keep { Button(t.cardKeepThis()) { send(.keep) } }
            Button(rejectLabel(rejectVerb)) { send(.reject) }
            Button(t.cardKeepOnly()) { send(.keepOnly) }
            if offersPreview {
                Divider()
                Button(t.cardOpenPreview()) { send(.preview) }
            }
        }
        // The last arm used to be a bare `t.tipDelete()`: any card that was not
        // kept, not protected and not an exact dup got "this one gets deleted"
        // — including cards nobody has marked at all, in the very groups whose
        // whole point is that snapsift did NOT decide. It now branches on the
        // same `del` the border and the badge use, and a marked card carries
        // the same reason its chip and its VoiceOver label do.
        //
        // ORDER MATTERS (review P2-2). The two protected arms used to sit above
        // `del` and swallow it, so a favorite the user had force-rejected with
        // ⇧X — and confirmed — still read "won't be deleted unless you force
        // it". She had just forced it. `del` is now tested before them, so the
        // arm that fires is the one describing what will actually happen, and
        // the chip, this tooltip and the VoiceOver label agree in that state
        // too. `isExactSuggested` stays on top of `del` deliberately: those
        // frames ARE marked, and `tipExactDupe` is the only place that names
        // what the exact-duplicate comparison does and does not cover.
        .help(
            isExactSuggested ? (model.isFolderReview ? t.folderExactTip() : t.tipExactDupe())
            : del ? "\(model.isFolderReview ? t.folderMarkedTip() : t.tipDelete()) · \(t.deleteWhy(deleteWhyReason(for: p)))"
            : p.isProtected && isExactDupeGroup ? t.tipExactDupeProtected()
            : p.isProtected ? t.tipProtectedFrame()
            : keep ? keeperWhyTooltip(for: p, group: group, t: t)
            : t.tipUndecided()
        )
        // The card is a ZStack, not a Button — expose it to VoiceOver as one
        // labelled, actionable element carrying the frame's filename + decision
        // state + protection reasons (the amber chips inside are decorative and
        // ignored, their meaning is folded into this label).
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(focused ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(cardAccessibilityLabel(for: p, index: index, keep: keep, del: del,
                                                    exactSuggested: isExactSuggested))
        // VoiceOver's own cursor is not `focusedFrame`; each action names its
        // card explicitly, so "cross out" lands on the card being read — it
        // used to be reachable only through X, which acted on a DIFFERENT card.
        .accessibilityAction { send(.focus) }
        .accessibilityAction(named: Text(t.cardKeepThis())) { send(.keep) }
        .accessibilityAction(named: Text(rejectLabel(rejectVerb))) { send(.reject) }
        .accessibilityAction(named: Text(t.cardKeepOnly())) { send(.keepOnly) }
        .accessibilityActions {
            if offersPreview { Button(t.cardOpenPreview()) { send(.preview) } }
        }
        }
    }

    /// The name of the cross-out verb this card offers right now — one string
    /// for the button's tooltip, the context-menu item and the VoiceOver action.
    private func rejectLabel(_ verb: CardRejectVerb) -> String {
        switch verb {
        case .crossOut:            return t.cardCrossOut()
        case .undoCrossOut:        return t.cardUndoCrossOut()
        case .crossOutProtected:   return t.cardCrossOutProtected()
        case .explainUnverifiable: return t.cardWhyNotCrossOut()   // refuses, and says why
        }
    }

    /// The two always-reachable card controls. Icon-only on purpose: the card's
    /// chip already states the decision in words once, and a second copy of it
    /// here would be the same fact twice on one card. 28 pt targets (≥ 24).
    private func cardControls(showKeep: Bool, rejectVerb: CardRejectVerb,
                              send: @escaping (CardVerb) -> Void) -> some View {
        let rejectSymbol: String
        let rejectTint: Color
        switch rejectVerb {
        case .crossOut:            rejectSymbol = "xmark";                rejectTint = .reefRed
        case .undoCrossOut:        rejectSymbol = "arrow.uturn.backward"; rejectTint = .reefMint
        case .crossOutProtected:   rejectSymbol = "xmark";                rejectTint = .reefAmber
        case .explainUnverifiable: rejectSymbol = "xmark";                rejectTint = .reefAmber
        }
        return HStack(spacing: 6) {
            if showKeep {
                cardControl("checkmark", t.cardKeepThis(), .reefGreen) { send(.keep) }
            }
            cardControl(rejectSymbol, rejectLabel(rejectVerb), rejectTint) { send(.reject) }
        }
        .padding(.trailing, 6)
        .padding(.bottom, 26)   // clears the filename strip
    }

    private func cardControl(_ symbol: String, _ label: String, _ tint: Color,
                             _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.reefGround.opacity(0.9), in: Circle())
                .overlay(Circle().strokeBorder(tint, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    /// Why THIS card is marked for removal. A label over state that already
    /// exists (`autoSeeded` = the exact-duplicate pass seeded it, `deleteAll` =
    /// a whole-group action swept it); the chip, the tooltip and the VoiceOver
    /// label all read it here so the three can never disagree again.
    private func deleteWhyReason(for p: Photo) -> DeleteMarkReason {
        deleteMarkReason(frameID: p.uuid,
                         autoSeeded: group.autoSeeded,
                         wholeGroupMarked: group.deleteAll)
    }

    /// One spoken line for a frame card: where it is in the set, when it was
    /// taken, what will happen to it and why.
    ///
    /// Not the filename first: a burst is `IMG_4821`…`IMG_4829`, which sounds
    /// like nine copies of one word. Position and capture time tell them apart.
    /// The decision is Core `cardSpokenState`, in whole words — the old label
    /// reused the HUD's "★ keeping" tokens (read as "black star"), and gave an
    /// unclassifiable frame "no decision", which is the opposite of the truth:
    /// the app decided it may NOT be deleted.
    private func cardAccessibilityLabel(for p: Photo, index: Int, keep: Bool, del: Bool,
                                        exactSuggested: Bool) -> String {
        var parts = [t.a11yPosition(index + 1, of: group.photos.count)]
        // Folder Mode reviews FILES: the name is what she sees on the card and
        // what Finder will show in the Trash, so it is said there as well.
        if model.isFolderReview, !p.filename.isEmpty { parts.append(p.filename) }
        if p.takenAt > 0 {
            parts.append(Date(timeIntervalSince1970: p.takenAt)
                .formatted(Date.FormatStyle(date: .abbreviated, time: .standard)
                    .locale(t.language.locale)))
        } else if !model.isFolderReview, !p.filename.isEmpty {
            parts.append(p.filename)
        }
        var known: [String] = []
        if p.favorite   { known.append(t.a11yFavorite()) }
        if p.edited     { known.append(t.a11yEdited()) }
        if p.isDocument { known.append(t.a11yDocument()) }
        var unknown: [String] = []
        if p.editedUndetermined   { unknown.append(t.a11yEditUnknown()) }
        if p.documentEvalDegraded { unknown.append(t.a11yDocumentUnknown()) }
        let sep = t.a11ySeparator()
        let state = cardSpokenState(isKeeper: keep, isDelete: del,
                                    isProtected: p.isProtected, isUnverifiable: p.isUnverifiable)
        switch state {
        case .willKeep:
            parts.append(t.a11yWillKeep(keeperWhyLabel(for: p, group: group, t: t)))
            parts.append(contentsOf: known + unknown)
        case .willDelete:
            // A Folder Mode mark moves nothing by itself: it puts the file on
            // the Trash review, which is a separate confirmation.
            let why = t.deleteWhy(deleteWhyReason(for: p))
            parts.append(model.isFolderReview ? t.a11yFolderMarked(why) : t.a11yWillDelete(why))
            parts.append(contentsOf: known)
        case .pleaseConfirm:
            parts.append(t.a11yPleaseConfirm((unknown + known).joined(separator: sep)))
        case .protected:
            parts.append(t.a11yProtected(known.joined(separator: sep)))
        case .undecided:
            parts.append(exactSuggested ? t.a11yIdenticalNotCrossedOut() : t.a11yUndecided())
        }
        if model.isFolderReview {
            if let format = model.reviewFormat(for: p.uuid) {
                parts.append(t.folderFormatAccessibility(t.folderFormatLabel(format)))
                if format.includesRAW && format.includesProcessed { parts.append(t.folderRAWIncluded()) }
            }
            if let details = model.reviewDetails(for: p.uuid, t: t) { parts.append(details) }
            if model.uniqueMetadataIDs.contains(p.uuid) { parts.append(t.folderUniqueMetadata()) }
            // `.pleaseConfirm` already says it could not be classified.
            if p.isUnverifiable && state != .pleaseConfirm { parts.append(t.folderUnverifiable()) }
        } else if let details = model.reviewDetails(for: p.uuid, t: t) {
            parts.append(details)
        }
        return parts.joined(separator: sep)
    }

    /// Badge row for a single frame card.
    ///
    /// FIX A: protected frames show individual reason badges so the user always
    ///        knows exactly WHY a frame won't be deleted:
    ///          ★   = favorite
    ///          ✎   = edited (user applied adjustments)
    ///          doc = document / scan / receipt / ID
    ///        A frame can have multiple reasons (e.g. a favorited edited photo
    ///        shows both ★ and ✎). The shared amber badge color + tooltip
    ///        makes it clear these are all "protected" states.
    ///
    /// FIX D: exact-dup "safe to remove" badge moves from amber to TEAL so it is
    ///        never confused with the amber protection badges.
    ///
    /// Pass 2a (FIX 4): the per-frame reason badges were too small to read at tile
    /// size on the real app. They are now legible icon CHIPS — a proper SF Symbol
    /// glyph + larger type, solid high-contrast fill, a subtle shadow so they read
    /// over any photo, corner-anchored top-leading. Keeper ★ and reject ✕ get the
    /// same chip treatment so the WHY of every state is always obvious.
    private func badge(p: Photo, keep: Bool, del: Bool, exactSuggested: Bool) -> some View {
        HStack(spacing: 5) {
            if keep { chip(symbol: "checkmark", text: t.keep(), .reefGreen, Color(hex: 0x04110a)) }
            // FIX D: exact-dup badge is teal, not amber — "safe to remove" ≠ "protected".
            if exactSuggested { chip(symbol: "doc.on.doc", text: t.exactDupeBadge(), .reefTeal, Color(hex: 0x04181a)) }
            // KEEP had seven reasons on offer and DELETE had none — the badge
            // just said "DELETE". It now says WHY, derived from state that
            // already existed (Core `deleteMarkReason`); nothing about which
            // photos are deleted changed.
            else if del { chip(symbol: "xmark", text: t.deleteWhy(deleteWhyReason(for: p)), .reefRed, .white) }
            // FIX A + FIX 4: per-reason protection chips (amber) — each applicable
            // reason shown independently with an icon so it's never guessed.
            if p.favorite   { chip(symbol: "star.fill",        text: nil, .reefAmber, Color(hex: 0x1a1203)) }
            if p.edited     { chip(symbol: "slider.horizontal.3", text: nil, .reefAmber, Color(hex: 0x1a1203)) }
            if p.isDocument { chip(symbol: "doc.text.fill",    text: nil, .reefAmber, Color(hex: 0x1a1203)) }
            // FIX #4 (slice 1): iCloud-eviction indicator — document classification
            // was skipped (original not on-device); the frame is left un-marked.
            if p.documentEvalDegraded {
                chip(symbol: model.isFolderReview ? "questionmark.circle" : "icloud.slash", text: nil,
                     Color.reefTextDim.opacity(0.9), Color.reefGround)
                    .help(model.isFolderReview ? t.folderUnverifiable() : t.tipDocumentEvalDegraded())
            }
            // Edit state UNREADABLE (no Full Disk Access with the sync-lane
            // breaker tripped, or a Photos library we could not confirm). The
            // frame is protected, and that has to be VISIBLE: a protection the
            // user can't see reads exactly like the app deciding on its own.
            if p.editedUndetermined {
                chip(symbol: "questionmark.circle", text: nil,
                     Color.reefAmber.opacity(0.9), Color(hex: 0x1a1203))
                    .help(t.tipEditedUndetermined())
            }
            if model.isFolderReview && model.uniqueMetadataIDs.contains(p.uuid) {
                chip(symbol: "tag.fill", text: nil, .reefAmber, Color(hex: 0x1a1203))
                    .help(t.folderUniqueMetadata())
            }
        }
        .padding(7)
    }

    /// A legible badge chip: SF Symbol glyph + optional label, solid fill, shadow.
    /// Sized so it stays readable even on a small justified tile.
    @ViewBuilder
    private func chip(symbol: String, text: String?, _ bg: Color, _ fg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.subheadline.weight(.heavy))
            if let text {
                Text(text).font(.subheadline.weight(.bold))
            }
        }
        .foregroundStyle(fg)
        .padding(.horizontal, text == nil ? 5 : 7)
        .padding(.vertical, CVERSpacing.xs)
        .background(bg, in: RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
    }
}

/// Pass 2a (FIX 2): preference key that carries the measured content width up to
/// the gallery so the justified row-packing math can reflow on window resize.
private struct GalleryWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    // Last-writer wins: there is a single background reader, and a narrowing
    // window must be able to REDUCE the width (a `max` reducer would latch to the
    // widest value ever seen and overflow the rows).
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

/// W1.5: carries the rendered statusBar height up so the help panel can
/// reserve exactly that much bottom room — same last-writer-wins shape as
/// `GalleryWidthKey`, for the same reason (a single reader, height can shrink
/// as well as grow across locales/Dynamic Type).
private struct StatusBarHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

/// Browse one semantic category from the "Similar sets" pass — a plain grid of
/// the photos Vision tagged with that label. No keeper/delete; this is curation.
struct CategoryBrowse: View {
    let category: CategoryBucket
    @ObservedObject var model: LibraryModel
    let t: L10n

    private static let cap = 400
    private let columns = [GridItem(.adaptive(minimum: 130), spacing: 10)]

    var body: some View {
        let shown = Array(category.photos.prefix(Self.cap))
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(category.display).font(.title3.bold()).foregroundStyle(Color.reefMint)
                    Text(t.categoryHeader(count: category.count, shown: shown.count))
                        .font(.callout).foregroundStyle(Color.reefTextDim)
                }
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(shown) { p in
                        // Curation grid stays square-cropped (fill) — this is a
                        // contact-sheet, not the aspect-true review gallery.
                        AssetThumbnail(asset: model.asset(for: p.uuid),
                                       manager: model.imageManager,
                                       box: CGSize(width: 130, height: 130), fill: true)
                            .clipShape(RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                if p.favorite {
                                    Text("★").font(.footnote.weight(.bold))
                                        .padding(3).background(Color.reefAmber)
                                        .foregroundStyle(Color(hex: 0x1a1203))
                                        .clipShape(RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous)).padding(CVERSpacing.xs)
                                }
                            }
                            // One spoken element per tile, not an unlabeled image.
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(p.filename.isEmpty ? String(p.uuid.prefix(8)) : p.filename)
                    }
                }
            }
            .padding(CVERSpacing.lg)
        }
        .background(Color.reefGround)
        .navigationTitle(category.display)
    }
}

/// Full-screen loupe overlay with position HUD, nav, and frame-action keys.
/// Space / Esc close it; ←→ / h l navigate; X/⌫/⏎/⇧X judge from here.
struct LoupeOverlay: View {
    let group: ReviewGroup
    let currentID: String
    @ObservedObject var model: LibraryModel
    let t: L10n
    let onClose: () -> Void
    let onPrev: () -> Void
    let onNext: () -> Void

    #if os(iOS)
    // Transient "protected — won't be deleted" hint after a blocked swipe-up.
    // On touch there's no ⇧X, so a silent no-op would read as a broken gesture.
    @State private var protectedHintVisible = false
    #endif

    private var currentIndex: Int {
        group.photos.firstIndex { $0.uuid == currentID } ?? 0
    }
    private var currentPhoto: Photo? {
        group.photos.first { $0.uuid == currentID }
    }

    var body: some View {
        ZStack {
            // Dim background.
            Color.black.opacity(0.88)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            // Photo.
            if let asset = model.asset(for: currentID) {
                BigPreview(asset: asset, manager: model.imageManager, t: t,
                           quarterTurns: model.rotation(for: currentID),
                           onClose: onClose)
            } else {
                ProgressView().tint(.white)
            }

            // Top-left HUD: "<i> / <n> · <filename> · <status>"
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(hudText)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, CVERSpacing.md).padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
                        .padding(.top, 14).padding(.leading, 14)
                    Spacer()
                    // Pass 2b: Save Rotation button in loupe HUD — visible only when
                    // the current frame has a pending display rotation.
                    if model.rotation(for: currentID) % 4 != 0 {
                        Button {
                            model.showSaveRotationConfirm = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.clockwise.circle.fill")
                                    .font(.callout)
                                Text(t.saveRotationButton())
                                    .font(.callout.weight(.semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, CVERSpacing.md).padding(.vertical, 7)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 14)
                        .help(t.tipSaveRotation())
                    }
                    // Close button.
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help(t.loupeCloseLabel())
                    .accessibilityLabel(t.loupeCloseLabel())
                    .padding(.top, 14).padding(.trailing, 14)
                }
                Spacer()
            }
        }
        #if os(iOS)
        // Touch gestures mirror the keyboard verbs: swipe left/right = ←/→
        // (prev/next), swipe up = X (toggle reject), swipe down = ⏎ (keep +
        // set keeper). A swipe-up on a protected frame is blocked just like plain
        // X — and, like plain X, it surfaces a hint so the gesture never fails
        // silently.
        .overlay(alignment: .bottom) {
            if protectedHintVisible {
                Text((currentPhoto?.isUnverifiable ?? false)
                     ? t.unverifiableHintTouch() : t.protectedHintTouch())
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, CVERSpacing.sm)
                    .background(Color.reefAmber.opacity(0.92), in: Capsule())
                    .padding(.bottom, 40)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 40).onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                if abs(dx) > abs(dy) {
                    dx > 0 ? onPrev() : onNext()
                } else if dy < 0 {
                    if !model.toggleReject(group: group.id, frameID: currentID) {
                        withAnimation { protectedHintVisible = true }
                        Task {
                            try? await Task.sleep(nanoseconds: 2_500_000_000)
                            withAnimation { protectedHintVisible = false }
                        }
                    }
                } else {
                    model.promote(group: group.id, to: currentID)
                }
            }
        )
        #endif
    }

    /// "<i> / <n> · <filename> · <status>" — always legible.
    private var hudText: String {
        let i = currentIndex + 1
        let n = group.photos.count
        let fname = currentPhoto.map { p in
            p.filename.isEmpty ? String(p.uuid.prefix(8)) : p.filename
        } ?? "?"
        var parts: [String] = []
        if let p = currentPhoto {
            if p.uuid == group.keeperID && !group.rejected.contains(p.uuid) { parts.append(t.loupeKeeper()) }
            else if group.isDelete(p) { parts.append(t.loupeReject()) }
            if p.favorite   { parts.append(t.loupeFav()) }
            if p.edited     { parts.append(t.loupeEdited()) }
            if p.isDocument { parts.append(t.loupeDoc()) }
        }
        let status = parts.isEmpty ? t.loupeNoDecision() : parts.joined(separator: " · ")
        return "\(i) / \(n)  ·  \(fname)  ·  \(status)"
    }
}

private extension View {
    /// Start-card surface: the prominent card is a solid mint CTA; the rest are
    /// Signet frosted-glass cards. Both share the design-system card radius.
    @ViewBuilder func onboardCardSurface(prominent: Bool) -> some View {
        if prominent {
            background(Color.reefMint,
                       in: RoundedRectangle(cornerRadius: CVERRadius.card, style: .continuous))
        } else {
            liquidGlassCard(cornerRadius: CVERRadius.card)
        }
    }
}

// MARK: - Feature 2: keeper-why tooltip helper

/// Build a tooltip for the keeper card that explains WHY this frame was chosen.
/// Calls SnapsiftCore's keeperReason() and maps to a localized label.
private func keeperWhyTooltip(for photo: Photo, group: ReviewGroup, t: L10n) -> String {
    "\(t.tipKeeper()) · \(keeperWhyLabel(for: photo, group: group, t: t))"
}

/// The keeper reason alone — shared by the tooltip and the VoiceOver label, so
/// the reason is no longer something only a hovering mouse can learn.
private func keeperWhyLabel(for photo: Photo, group: ReviewGroup, t: L10n) -> String {
    switch keeperReason(photos: group.photos, keeperID: photo.uuid) {
    case .favorite:       return t.keeperWhyFavorite()
    case .rating:         return t.keeperWhyRating()
    case .quality:        return t.keeperWhyQuality()
    case .originalCamera: return t.keeperWhyOriginalCamera()
    case .sharpness:      return t.keeperWhySharpness()
    case .format:         return t.keeperWhyFormat()
    case .size:           return t.keeperWhySize()
    case .earliest:       return t.keeperWhyEarliest()
    }
}

extension KeyPress {
    /// The ONLY way a key press becomes a verb, in Apple Photos Mode and in
    /// Folder Mode alike: nil when it carries ⌘ ⌃ or ⌥ (Core `VerbKeyPress`).
    /// The verb helpers take the value this returns, not raw modifiers, so
    /// they cannot be reached around it.
    var verbPress: VerbKeyPress? {
        VerbKeyPress(command: modifiers.contains(.command),
                     control: modifiers.contains(.control),
                     option: modifiers.contains(.option),
                     shift: modifiers.contains(.shift),
                     isRepeat: phase == .repeat)
    }
}
