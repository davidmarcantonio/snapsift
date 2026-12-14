import Foundation
import FoundationModels

/// Optional natural-language layer over the Similar-sets categories, on the
/// system's on-device model (Foundation Models, macOS 27). It maps a free-text
/// query ("kittens", "receipts", "whiteboards") to the Vision category labels
/// that match, and names a set from its content tags. Replaces the earlier
/// `apfel` subprocess: no external binary, no PATH lookup, nothing leaves the
/// Mac. If Apple Intelligence is off or the model is unavailable, every caller
/// falls back to substring matching or the top tag; nothing breaks.
enum OnDeviceModel {
    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    @Generable
    struct LabelMatch {
        @Guide(description: "Labels from the given list whose meaning matches the query. Empty if none match.")
        var labels: [String]
    }

    @Generable
    struct AlbumName {
        @Guide(description: "A natural 2–4 word album name, Title Case, no quotes or punctuation.")
        var name: String
    }

    /// Labels (a subset of `labels`) whose meaning matches `query`, or nil when
    /// the model can't answer (caller falls back to substring matching).
    static func match(query: String, labels: [String]) async -> [String]? {
        guard isAvailable, !labels.isEmpty else { return nil }
        let session = LanguageModelSession(instructions: """
            You map a photo-search query to category labels. You are given a QUERY \
            and a list of LABELS (lowercase taxonomy ids). Return only labels from \
            the list whose meaning matches the query's intent.
            """)
        do {
            let response = try await session.respond(
                to: "QUERY: \(query)\nLABELS: \(labels.joined(separator: ", "))",
                generating: LabelMatch.self,
                options: GenerationOptions(temperature: 0))
            let valid = Set(labels)
            let matched = response.content.labels.filter { valid.contains($0) }
            return matched.isEmpty ? nil : matched
        } catch {
            return nil
        }
    }

    /// A short album name for a set described by Vision tags (e.g.
    /// ["cat","basket","indoor"] → "Cat in a Basket"), or nil when the model
    /// can't answer (caller falls back to the top tag).
    static func albumName(tags: [String], language: Language) async -> String? {
        guard isAvailable, !tags.isEmpty else { return nil }
        let instructions: String
        switch language {
        case .en:
            instructions = "You name a photo album in 2–4 words from content tags. Be natural, not a tag list."
        case .ja:
            instructions = "内容タグから写真アルバムの名前を日本語で付けます。自然に（2〜6語程度）。タグの羅列にしないこと。"
        case .zhTW:
            instructions = "根據內容標籤為相簿取一個簡短名稱，用繁體中文，自然一點，別像在列標籤。"
        }
        let session = LanguageModelSession(instructions: instructions)
        do {
            let response = try await session.respond(
                to: "TAGS: \(tags.joined(separator: ", "))",
                generating: AlbumName.self,
                options: GenerationOptions(temperature: 0.3))
            let name = response.content.name
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\"", with: "")
            return name.isEmpty || name.count > 40 ? nil : name
        } catch {
            return nil
        }
    }
}
