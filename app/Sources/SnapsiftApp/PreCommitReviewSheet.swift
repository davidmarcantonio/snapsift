import SwiftUI
import Photos
import SnapsiftCore
import Signet

// MARK: - Pre-commit data

/// Snapshot of one group's pending deletion, computed before the sheet is shown.
struct PreCommitGroup: Identifiable {
    let id: ReviewGroup.ID
    /// nil = NO SURVIVOR: every frame of this group is being removed. The
    /// sheet must render these groups too — a commit may never delete photos
    /// the confirmation surface didn't show.
    let keeper: Photo?
    let keeperReason: KeeperReason
    let toRemove: [Photo]
    let includeProtected: Bool
    /// Why this group is being withheld from the commit, or nil if it commits.
    /// `.keeperMissing` — the photo the sheet promised to KEEP no longer
    /// exists; `.noSurvivorLeft` — every frame this group would have left
    /// behind is gone. Either way nothing here is committed: deleting the rest
    /// would leave zero copies of an image the sheet claims to keep. Shown,
    /// dimmed, with the reason that actually applies.
    let withdrawal: GroupWithdrawal?
    var keeperMissing: Bool { withdrawal != nil }
    /// Frames being removed that carry album membership or a caption the keeper
    /// does not — byte-identical as pixels, not as library entries.
    let uniqueMetadataIDs: Set<String>

    init(id: ReviewGroup.ID, keeper: Photo?, keeperReason: KeeperReason,
         toRemove: [Photo], includeProtected: Bool,
         withdrawal: GroupWithdrawal? = nil, uniqueMetadataIDs: Set<String> = []) {
        self.id = id
        self.keeper = keeper
        self.keeperReason = keeperReason
        self.toRemove = toRemove
        self.includeProtected = includeProtected
        self.withdrawal = withdrawal
        self.uniqueMetadataIDs = uniqueMetadataIDs
    }
}

// MARK: - Pre-commit review sheet

/// Feature 1: the "are you sure?" sheet that shows EXACTLY what will happen
/// before `deleteReviewed()` calls PHPhotoLibrary delete.
///
/// Header: "Move N photos to Recently Deleted? · ≈X MB freed · recoverable for 30 days."
/// Body:   scrollable list per group — surviving keeper + why + dimmed frames being removed.
/// Footer: Confirm → real delete. Cancel → abort.
///
/// Integrates the existing protected-include confirmation: if any protected
/// frames are force-included, a red warning row replaces the separate dialog.
/// The user only sees ONE prompt, not two stacked dialogs.
struct PreCommitReviewSheet: View {
    let groups: [PreCommitGroup]
    let totalDeletions: Int
    let reclaimableBytes: Int
    let totalProtected: Int   // total protected frames across all groups being deleted
    let noSurvivorCount: Int  // groups where every frame goes to Recently Deleted
    let withdrawnCount: Int   // groups withheld: nothing they keep still exists
    @ObservedObject var model: LibraryModel
    let t: L10n
    let onConfirm: () -> Void
    let onCancel: () -> Void

    @State private var noSurvivorAcknowledged = false

    private var confirmEnabled: Bool {
        noSurvivorCount == 0 || noSurvivorAcknowledged
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Header
            VStack(spacing: 4) {
                Text(t.preCommitTitle(totalDeletions))
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(t.preCommitSubtitle(bytes: reclaimableBytes))
                    .font(.callout)
                    .foregroundStyle(Color.reefTextDim)
            }
            .padding(.horizontal, CVERSpacing.xl)
            .padding(.vertical, 18)

            Divider().background(Color.reefBorder)

            // MARK: Protected warning (integrates existing confirm dialog)
            if totalProtected > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.lock.fill")
                        .foregroundStyle(Color.reefRed)
                    Text(t.preCommitProtectedWarning(totalProtected))
                        .font(.callout.bold())
                        .foregroundStyle(Color.reefRed)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.reefRed.opacity(0.08))

                Divider().background(Color.reefBorder)
            }

            // MARK: Withdrawn groups (keeper gone since the scan)
            if withdrawnCount > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "minus.circle")
                        .foregroundStyle(Color.reefTextDim)
                    Text(t.preCommitWithdrawnWarning(withdrawnCount))
                        .font(.callout)
                        .foregroundStyle(Color.reefTextDim)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider().background(Color.reefBorder)
            }

            // MARK: No-survivor warning + checkbox
            if noSurvivorCount > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Text(t.preCommitNoSurvivorWarning(noSurvivorCount))
                        .font(.callout.bold())
                        .foregroundStyle(Color.reefAmber)
                        .multilineTextAlignment(.leading)
                    Toggle(isOn: $noSurvivorAcknowledged) {
                        Text(t.preCommitNoSurvivorAcknowledge())
                            .font(.callout)
                            .foregroundStyle(Color.reefText)
                    }
                    // `.checkbox` is macOS-only; iOS keeps the default switch.
                    #if os(macOS)
                    .toggleStyle(.checkbox)
                    #endif
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.reefAmber.opacity(0.08))

                Divider().background(Color.reefBorder)
            }

            // MARK: Scrollable group list
            // LazyVStack, deliberately: at dogfood scale (thousands of marked
            // groups) an eager VStack builds every row and fires every
            // thumbnail request before the sheet can even appear.
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(groups) { g in
                        GroupPreCommitRow(group: g, model: model, t: t)
                    }
                }
                .padding(CVERSpacing.lg)
            }
            // Let the list flex: on iOS it fills the full-screen sheet (no more
            // 420pt letterbox with dead space under the footer); on macOS it gets
            // a floor and grows with the enlarged sheet frame below, so far more
            // than ~3 groups are visible on the irreversible-commit surface.
            .desktopSheetFrame(minHeight: 300, maxHeight: .infinity)

            Divider().background(Color.reefBorder)

            // MARK: Footer buttons
            HStack(spacing: 12) {
                Button(t.preCommitCancel()) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.bordered)

                Spacer()

                // ⌘⏎, not .defaultAction: a destructive button must not sit on
                // bare Return (HIG), and .defaultAction silently stops firing
                // when the sheet's List holds focus — the "keyboard flow dies
                // at the red button" bug. ⌘⏎ is the deliberate commit idiom
                // and fires regardless of focus; the label advertises it.
                Button(role: .destructive) { onConfirm() }
                    label: { Text("\(t.preCommitConfirm()) · ⌘⏎") }
                    .buttonStyle(.borderedProminent)
                    .tint(.reefRed)
                    .disabled(!confirmEnabled)
                    .keyboardShortcut(.return, modifiers: .command)
                    // Spoken without the "⌘⏎" glyphs, and WITH the count and the
                    // destination: a VoiceOver user who jumps straight to this
                    // button must hear how many photos and where they go.
                    .accessibilityLabel(t.preCommitConfirmSpoken(totalDeletions))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .desktopSheetFrame(minWidth: 560, minHeight: 520, maxWidth: 700, maxHeight: 860)
        .background(Color.reefGround)
        .preferredColorScheme(.dark)
        .task {
            let ids = groups.flatMap { group in
                [group.keeper?.uuid].compactMap { $0 } + group.toRemove.map(\.uuid)
            }
            await model.loadReviewDetails(for: ids)
        }
    }
}

// MARK: - Per-group row in the sheet

private struct GroupPreCommitRow: View {
    let group: PreCommitGroup
    @ObservedObject var model: LibraryModel
    let t: L10n

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Keeper row — or the loud no-survivor banner when there is none.
            if let withdrawal = group.withdrawal {
                HStack(spacing: 6) {
                    // Calm on purpose: this group is being SKIPPED. Amber here
                    // read as "something went wrong with your photos" on the one
                    // screen where being frightened is most expensive — while
                    // what actually happened is that snapsift declined to act.
                    Image(systemName: "minus.circle")
                        .foregroundStyle(Color.reefTextDim)
                    Text(t.preCommitWithdrawnRow(withdrawal))
                        .font(.caption)
                        .foregroundStyle(Color.reefTextDim)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            } else if let keeper = group.keeper {
                HStack(spacing: 10) {
                    // Keeper thumbnail (not dimmed)
                    AssetThumbnail(asset: model.asset(for: keeper.uuid),
                                   manager: model.imageManager,
                                   box: CGSize(width: 64, height: 64),
                                   quarterTurns: model.rotation(for: keeper.uuid),
                                   fill: true)
                        .clipShape(RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous)
                                .strokeBorder(Color.reefGreen, lineWidth: 2)
                        )
                        // Decorative: the KEEP text + filename beside it carry
                        // the meaning — don't read an unlabeled image first.
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(t.preCommitKept())
                                .font(.caption.bold())
                                .foregroundStyle(Color.reefGreen)
                            Text(keeper.filename.isEmpty
                                 ? String(keeper.uuid.prefix(8))
                                 : keeper.filename)
                                .font(.caption)
                                .foregroundStyle(Color.reefText)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Text(keeperWhyLabel(group.keeperReason))
                            .font(.caption2)
                            .foregroundStyle(Color.reefTextDim)
                        if let details = model.reviewDetails(for: keeper.uuid, t: t) {
                            Text(details)
                                .font(.caption2)
                                .foregroundStyle(Color.reefTextDim)
                        }
                    }

                    Spacer()
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.reefAmber)
                    Text(t.preCommitNoSurvivorRow())
                        .font(.caption.bold())
                        .foregroundStyle(Color.reefAmber)
                    Spacer()
                }
            }

            // Removing thumbnails (dimmed)
            if !group.toRemove.isEmpty {
                HStack(spacing: 6) {
                    Text(t.preCommitRemoving())
                        .font(.caption.bold())
                        .foregroundStyle(Color.reefTextDim)
                        .frame(width: 62, alignment: .leading)

                    ScrollView(.horizontal, showsIndicators: false) {
                        // LazyHStack, not HStack: a "delete all" on a large cluster
                        // otherwise instantiates every 52pt thumbnail and fires all
                        // their network-allowed image requests the moment this row
                        // scrolls in — the same eager-burst the vertical LazyVStack
                        // above already guards against, one axis down. All frames
                        // stay scroll-reachable (the sheet's contract), just lazy.
                        LazyHStack(spacing: 6) {
                            ForEach(group.toRemove) { p in
                                let details = model.reviewDetails(for: p.uuid, t: t)
                                VStack(alignment: .leading, spacing: 2) {
                                    removalThumbnail(p)
                                    if let details {
                                        Text(details)
                                            .font(.caption2)
                                            .foregroundStyle(Color.reefTextDim)
                                            .lineLimit(3)
                                    }
                                }
                                .frame(width: details == nil ? 52 : 160, alignment: .leading)
                                // These tiles are the removal list itself — a
                                // VoiceOver user must hear WHICH photo and its albums.
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(removalAccessibilityLabel(p, details: details))
                            }
                        }
                    }
                }
            }
        }
        .opacity(group.keeperMissing ? 0.55 : 1)
        .padding(10)
        .background(Color.reefDeep, in: RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CVERRadius.control, style: .continuous)
                .strokeBorder(Color.reefBorder, lineWidth: 1)
        )
    }

    // Built as statements, not one `+` chain inside `body`: the three-term
    // concatenation with a ternary and an optional map made Swift 5.10 give up
    // type-checking the whole body ("unable to type-check in reasonable time").
    private func removalAccessibilityLabel(_ p: Photo, details: String?) -> String {
        var label: String = p.filename.isEmpty ? String(p.uuid.prefix(8)) : p.filename
        if group.uniqueMetadataIDs.contains(p.uuid) {
            label += " — " + t.preCommitUniqueMetadata()
        }
        if let details {
            label += " — " + details
        }
        return label
    }

    private func removalThumbnail(_ p: Photo) -> some View {
        ZStack {
            AssetThumbnail(asset: model.asset(for: p.uuid),
                           manager: model.imageManager,
                           box: CGSize(width: 52, height: 52),
                           quarterTurns: model.rotation(for: p.uuid),
                           fill: true)
                .opacity(0.34)
                .clipShape(RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CVERRadius.chip, style: .continuous)
                        .strokeBorder(
                            p.isProtected ? Color.reefAmber : Color.reefRed,
                            lineWidth: 1.5
                        )
                )
            if p.isProtected {
                Image(systemName: "lock.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.reefAmber)
            } else if group.uniqueMetadataIDs.contains(p.uuid) {
                // Same pixels, different library entry:
                // this copy carries albums or a caption
                // the keeper doesn't. The two thumbnails
                // are identical, so the badge is the
                // only way the user can tell.
                Image(systemName: "tag.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.reefAmber)
            }
        }
        .frame(width: 52, height: 52)
    }

    private func keeperWhyLabel(_ reason: KeeperReason) -> String {
        switch reason {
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
}
