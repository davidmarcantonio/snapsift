import Foundation
import SnapsiftCore

private func rp(_ pk: Int, _ takenAt: Double, quality: Double = 0, fav: Bool = false,
                rating: Int = 0) -> Photo {
    Photo(uuid: "U\(pk)", filename: "IMG_\(pk).heic", takenAt: takenAt,
          width: 4032, height: 3024, size: 2_000_000, uti: "public.heic",
          favorite: fav, quality: quality, rating: rating)
}

func checkRatingsAndKeywords() {
    print("Photos star ratings (macOS 27)")

    // Protection: any rating is a curation act.
    check(rp(1, 0, rating: 1).isProtected && !rp(1, 0).isProtected,
          "rating: any star protects, unrated does not")
    check(!rp(1, 0, rating: 3).isDeletable, "rating: a rated frame is never deletable")
    // The favorite is the keeper, so the rated frame is a non-keeper here.
    let group = [rp(1, 0, fav: true), rp(2, 1, rating: 2), rp(3, 2)]
    check(Set(deletions(group).map(\.uuid)) == ["U3"],
          "rating: deletions skip a rated non-keeper")

    // Ranking: favorite > rating > quality.
    let rated = rp(1, 0, quality: 0.1, rating: 4)
    let better = rp(2, 1, quality: 0.95)
    check(keeper([better, rated]).uuid == "U1", "rating: a rated frame beats higher Apple quality")
    check(keeperReason(photos: [better, rated], keeperID: "U1") == .rating,
          "rating: keeper reason names the rating")
    check(keeper([rp(1, 0, rating: 5), rp(2, 1, fav: true)]).uuid == "U2",
          "rating: the favorite star still outranks five stars")
    check(keeper([rp(1, 0, rating: 2), rp(2, 1, rating: 5)]).uuid == "U2",
          "rating: more stars win")
    check(keeperReason(photos: [rp(1, 0, quality: 0.9, rating: 3), rp(2, 1, rating: 3)],
                       keeperID: "U1") == .quality,
          "rating: equal ratings decide nothing, the next signal is named")

    // Clamping and backward-compatible decoding.
    check(rp(1, 0, rating: 9).rating == 5 && rp(1, 0, rating: -2).rating == 0,
          "rating: out-of-range values clamp to 0…5")
    do {
        let old = #"{"uuid":"U1","filename":"a","takenAt":0,"width":1,"height":1,"size":1,"uti":"public.heic"}"#
        let p = try JSONDecoder().decode(Photo.self, from: Data(old.utf8))
        let roundTrip = try JSONDecoder().decode(Photo.self,
                                                 from: try JSONEncoder().encode(rp(1, 0, rating: 3)))
        check(p.rating == 0 && roundTrip.rating == 3,
              "rating: old snapshots decode as unrated; new ones round-trip")
    } catch {
        check(false, "rating: snapshot decoding (\(error))")
    }
    check(rp(1, 0).with(rating: 2).rating == 2 && rp(1, 0, rating: 2).with(favorite: true).rating == 2,
          "rating: with() sets and preserves the rating")

    // Commit-time live re-check: rated since the scan ⇒ newly protected.
    do {
        let keep = rp(1, 0, quality: 0.9), dupe = rp(2, 1)
        let state = CommitGroupState(index: 0, photos: [keep, dupe], keeperID: "U1",
                                     rejected: ["U2"], includeProtected: false)
        let d = commitSweepDecision(groups: [state],
                                    live: LiveCommitFacts(resolved: ["U1", "U2"],
                                                          favoriteNow: ["U2": false],
                                                          editedNow: ["U2": false],
                                                          ratingNow: ["U2": 3]))
        check(d.deleteIDs.isEmpty, "rating: a frame rated after the scan is not deleted")
        check(d.swept.count == 1 && d.swept[0].reason == .newlyProtected && d.swept[0].liveRating == 3,
              "rating: it is reported as newly protected with its live rating")
        let unknownEdit = commitSweepDecision(groups: [state],
                                              live: LiveCommitFacts(resolved: ["U1", "U2"],
                                                                    favoriteNow: ["U2": false],
                                                                    ratingNow: ["U2": 1]))
        check(unknownEdit.deleteIDs.isEmpty && unknownEdit.swept.first?.reason == .newlyProtected,
              "rating: a live rating protects even when the edit state is unknown")
        let unrated = commitSweepDecision(groups: [state],
                                          live: LiveCommitFacts(resolved: ["U1", "U2"],
                                                                favoriteNow: ["U2": false],
                                                                editedNow: ["U2": false],
                                                                ratingNow: ["U2": 0]))
        check(unrated.deleteIDs == ["U2"], "rating: still unrated at commit → the mark commits")
    }

    print("Photos keywords on exact copies (macOS 27)")
    let keeperMeta = LibraryMetadata(albumCount: 1, hasDescription: false, keywords: ["trip"])
    func meta(_ kw: Set<String>?, unreadable: Bool = false) -> LibraryMetadata {
        LibraryMetadata(albumCount: 1, hasDescription: false, keywords: kw, keywordsUnreadable: unreadable)
    }
    check(!carriesUniqueMetadata(candidate: meta(["trip"]), keeper: keeperMeta),
          "keywords: same keywords carry nothing extra")
    check(!carriesUniqueMetadata(candidate: meta([]), keeper: keeperMeta),
          "keywords: fewer keywords carry nothing extra")
    check(carriesUniqueMetadata(candidate: meta(["trip", "mom"]), keeper: keeperMeta)
          && knownToCarryUniqueMetadata(candidate: meta(["trip", "mom"]), keeper: keeperMeta),
          "keywords: a keyword the keeper lacks is known unique metadata")
    check(carriesUniqueMetadata(candidate: meta(nil, unreadable: true), keeper: keeperMeta)
          && !meta(nil, unreadable: true).isFullyDetermined,
          "keywords: unreadable keywords ⇒ withheld and undetermined")
    check(!carriesUniqueMetadata(candidate: LibraryMetadata(albumCount: 1, hasDescription: false),
                                 keeper: LibraryMetadata(albumCount: 1, hasDescription: false)),
          "keywords: sources without keywords behave exactly as before")

    print("RAW+JPEG originals (macOS 27 originalResourceChoice)")
    let jpeg = String(repeating: "a", count: 64), raw = String(repeating: "b", count: 64)
    let d0 = compositeOriginalDigest(primary: jpeg, alternate: raw, originalChoice: 0)
    check(d0 == compositeOriginalDigest(primary: jpeg, alternate: raw, originalChoice: 0),
          "raw+jpeg: same files and same original choice ⇒ same digest")
    check(d0 != compositeOriginalDigest(primary: jpeg, alternate: raw, originalChoice: 1),
          "raw+jpeg: a different original choice ⇒ not identical")
    check(d0 != compositeOriginalDigest(primary: raw, alternate: jpeg, originalChoice: 0),
          "raw+jpeg: swapped files ⇒ not identical")
    check(d0 != jpeg && d0 != raw,
          "raw+jpeg: never equal to a single-file digest (no RAW lost to a JPEG-only copy)")
}

func checkMomentShapes() {
    print("Same moment, different shape (Core AI pass)")
    func m(_ id: String, _ t: Double, _ w: Int, _ h: Int) -> MomentItem {
        MomentItem(id: id, takenAt: t, width: w, height: h)
    }
    // 4:3 and 16:9 saves of one shot, half a second apart.
    let pair = momentShapeCandidates([m("a", 10, 4032, 3024), m("b", 10.4, 3840, 2160)])
    check(pair == [["a", "b"]], "moment: a 4:3 and a 16:9 capture of one moment are a candidate")
    // Same shape is the burst/dHash pass's job, not this one.
    check(momentShapeCandidates([m("a", 10, 4032, 3024), m("b", 10.4, 4032, 3024)]).isEmpty,
          "moment: same-shape frames are left to the burst pass")
    // A rotated copy is the same shape.
    check(momentShapeCandidates([m("a", 10, 4032, 3024), m("b", 10.2, 3024, 4032)]).isEmpty,
          "moment: rotation does not count as a different shape")
    // Too far apart.
    check(momentShapeCandidates([m("a", 10, 4032, 3024), m("b", 12.5, 3840, 2160)]).isEmpty,
          "moment: captures seconds apart are not one moment")
    // A long run is a burst, not a pair.
    let burst = (0..<8).map { m("f\($0)", 10 + Double($0) * 0.2, $0 == 3 ? 3840 : 4032, $0 == 3 ? 2160 : 3024) }
    check(momentShapeCandidates(burst).isEmpty, "moment: runs longer than six are skipped")
    // Zero-sized assets are ignored.
    check(momentShapeCandidates([m("a", 10, 0, 0), m("b", 10.1, 3840, 2160)]).isEmpty,
          "moment: assets without pixel sizes are ignored")

    check(cosineSimilarity([1, 0], [1, 0]) == 1 && cosineSimilarity([1, 0], [0, 1]) == 0
          && cosineSimilarity([1], [1, 0]) == nil && cosineSimilarity([0, 0], [1, 0]) == nil,
          "moment: cosine similarity basics")
}
