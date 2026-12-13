import SnapsiftPhotoKit
import Foundation
import SnapsiftCore
import SnapsiftFolder

/// All user-facing strings, resolved for one ``Language``. Every message is an
/// exhaustive `switch`, so the compiler refuses to build until a newly added
/// language is fully translated.
struct L10n: Sendable {
    let language: Language
    init(_ language: Language) { self.language = language }

    // MARK: Photos review

    func reviewAlbums(_ names: [String]) -> String? {
        guard let summary = reviewAlbumNamesSummary(names) else { return nil }
        switch language {
        case .en: return "In albums: \(summary)"
        case .ja: return "アルバム: \(summary)"
        case .zhTW: return "所在相簿：\(summary)"
        }
    }

    // MARK: Folder Mode

    func modeLabel() -> String {
        switch language {
        case .en: return "Mode"
        case .ja: return "モード"
        case .zhTW: return "模式"
        }
    }
    func photosMode() -> String {
        switch language {
        case .en: return "Photos"
        case .ja: return "写真"
        case .zhTW: return "照片圖庫"
        }
    }
    func folderMode() -> String {
        switch language {
        case .en: return "Folders"
        case .ja: return "フォルダ"
        case .zhTW: return "資料夾"
        }
    }
    func folderChoose() -> String {
        switch language {
        case .en: return "Choose folders…"
        case .ja: return "フォルダを選択…"
        case .zhTW: return "選擇資料夾⋯"
        }
    }
    func folderChosen() -> String {
        switch language {
        case .en: return "Chosen folders"
        case .ja: return "選択したフォルダ"
        case .zhTW: return "已選資料夾"
        }
    }
    func folderRemove() -> String {
        switch language {
        case .en: return "Remove folder from selection"
        case .ja: return "選択からフォルダを外す"
        case .zhTW: return "從選取清單移除資料夾"
        }
    }
    func folderBookmarkStale() -> String {
        switch language {
        case .en: return "Saved folder access was stale and has been refreshed."
        case .ja: return "保存したフォルダアクセスが古くなっていたため更新しました。"
        case .zhTW: return "已儲存的資料夾存取書籤已過期，已重新整理。"
        }
    }
    func folderUnavailable() -> String {
        switch language {
        case .en: return "Folder unavailable — reconnect its drive or choose it again."
        case .ja: return "フォルダにアクセスできません。ドライブを接続するか、選び直してください。"
        case .zhTW: return "資料夾操作，請重新連接磁碟或再次選取。"
        }
    }
    func folderBookmarkError(_ detail: String) -> String {
        switch language {
        case .en: return "Could not save or read the chosen folders: \(detail)"
        case .ja: return "選択したフォルダを保存または読み込みできませんでした：\(detail)"
        case .zhTW: return "無法儲存或讀取已選資料夾：\(detail)"
        }
    }
    func folderReviewTitle() -> String {
        switch language {
        case .en: return "Folder review"
        case .ja: return "フォルダの確認"
        case .zhTW: return "檢視資料夾照片"
        }
    }
    func folderStart() -> String {
        switch language {
        case .en: return "Choose folders, then scan for duplicate and similar photos. Live Photo, RAW and sidecar members stay together."
        case .ja: return "フォルダを選択し、重複・類似写真をスキャンしてください。Live Photo、RAW、サイドカーはまとめて扱います。"
        case .zhTW: return "選擇資料夾後，掃描重複與相似照片。原況照片、RAW 與附屬檔案會以同一個項目處理。"
        }
    }
    func folderNoGroups() -> String {
        switch language {
        case .en: return "No duplicate or similar groups found."
        case .ja: return "重複・類似グループは見つかりませんでした。"
        case .zhTW: return "未找到重複或相似的照片群組。"
        }
    }
    func folderScanning() -> String {
        switch language {
        case .en: return "Scanning folders — comparing images and original bytes…"
        case .ja: return "フォルダをスキャン中 — 画像と元ファイルを比較しています…"
        case .zhTW: return "正在掃描資料夾，比對影像與原始檔案內容⋯"
        }
    }
    func folderScanFinished(items: Int, groups: Int) -> String {
        switch language {
        case .en: return "Scanned \(items) items · \(groups) groups to review"
        case .ja: return "\(items)項目をスキャン · 確認するグループは\(groups)件"
        case .zhTW: return "已掃描 \(items) 個項目，有 \(groups) 組可供檢視"
        }
    }
    func folderScanCancelled() -> String {
        switch language {
        case .en: return "Folder scan stopped."
        case .ja: return "フォルダのスキャンを停止しました。"
        case .zhTW: return "已停止資料夾掃描。"
        }
    }
    func folderScanError(_ detail: String) -> String {
        switch language {
        case .en: return "Could not scan the chosen folders: \(detail)"
        case .ja: return "選択したフォルダをスキャンできませんでした：\(detail)"
        case .zhTW: return "無法掃描已選資料夾：\(detail)"
        }
    }
    func folderErrorTitle() -> String {
        switch language {
        case .en: return "Folder operation"
        case .ja: return "フォルダアクセスに失敗"
        case .zhTW: return "資料夾存取失敗"
        }
    }
    func folderMembers(_ count: Int, kinds: String) -> String {
        switch language {
        case .en: return "\(count) member files · \(kinds)"
        case .ja: return "\(count)個の構成ファイル · \(kinds)"
        case .zhTW: return "\(count) 個成員檔案 · \(kinds)"
        }
    }
    func folderUniqueMetadata() -> String {
        switch language {
        case .en: return "Finder tags or comment — never pre-marked"
        case .ja: return "Finderタグまたはコメントあり — 自動マークしません"
        case .zhTW: return "帶有 Finder 標籤或註解，不會預先標記"
        }
    }
    func folderFormatLabel(_ format: FolderReviewFormat) -> String {
        if let label = format.label { return label }
        switch language {
        case .en: return "Image"
        case .ja: return "画像"
        case .zhTW: return "影像"
        }
    }
    func folderFormatAccessibility(_ label: String) -> String {
        switch language {
        case .en: return "File format: \(label)"
        case .ja: return "ファイル形式：\(label)"
        case .zhTW: return "檔案格式：\(label)"
        }
    }
    func folderRAWIncluded() -> String {
        switch language {
        case .en: return "Includes RAW — all member files move to the Trash and Put Back together."
        case .ja: return "RAWを含みます。構成ファイルはまとめてゴミ箱へ移動し、元に戻します。"
        case .zhTW: return "包含 RAW，所有成員檔案會一起移至垃圾桶，並一起放回原處。"
        }
    }
    func folderMixedFormats() -> String {
        switch language {
        case .en: return "This group contains separate RAW and processed items. One may be an export you want to keep."
        case .ja: return "このグループには別々のRAWと現像済み画像の項目があります。残しておきたい書き出し画像が含まれている可能性があります。"
        case .zhTW: return "此群組包含分開的 RAW 與已處理影像項目，其中一個可能是您想保留的匯出版本。"
        }
    }
    func folderProtectedTitle() -> String {
        switch language {
        case .en: return "Mark protected items?"
        case .ja: return "保護対象をマークしますか？"
        case .zhTW: return "要標記受保護的項目嗎？"
        }
    }
    func folderProtectedBody(_ count: Int) -> String {
        switch language {
        case .en: return "This overrides protection for \(count) edited photos or documents, including all member files and sidecars. Marking moves nothing. Removal requires a separate Trash review."
        case .ja: return "編集済み写真・書類\(count)項目の保護を解除します。構成ファイルとサイドカーもすべて含まれます。マークだけでは移動しません。ゴミ箱への移動には別の確認が必要です。"
        case .zhTW: return "這會覆寫 \(count) 個已編輯照片或文件的保護，包含所有成員檔案與附屬檔案。標記不會移動任何檔案，移至垃圾桶前仍需另行確認。"
        }
    }
    func folderMarkAnyway() -> String {
        switch language {
        case .en: return "Mark Anyway"
        case .ja: return "それでもマーク"
        case .zhTW: return "仍然標記"
        }
    }
    func folderExactTip() -> String {
        switch language {
        case .en: return "Byte-identical single files in the same folder — suggested for Trash review. Finder tags/comments and protection are checked before suggesting a mark."
        case .ja: return "同じフォルダ内のバイト一致した単独ファイルです。ゴミ箱への移動候補として提案しています。マークを提案する前にFinderタグ・コメントと保護状態を確認します。"
        case .zhTW: return "同一資料夾內逐位元組相同的單一檔案，建議列入垃圾桶移除前的檢視。預先標記前會檢查 Finder 標籤、註解與保護狀態。"
        }
    }
    func folderMarkedTip() -> String {
        switch language {
        // A click only focuses the card now (checks-b), so "click to keep
        // instead" would be false here too.
        case .en: return "Marked for Trash review"
        case .ja: return "ゴミ箱への移動候補"
        case .zhTW: return "已標記供移至垃圾桶前檢視"
        }
    }
    func folderMarkOthers(_ marked: Bool) -> String {
        switch language {
        case .en: return marked ? "Others marked" : "Mark others"
        case .ja: return marked ? "他の写真をマーク済み" : "他の写真をマーク"
        case .zhTW: return marked ? "其餘已標記" : "標記其餘照片"
        }
    }
    func folderMarkOthersTip(_ marked: Bool) -> String {
        switch language {
        case .en: return marked ? "Clear this group's marks" : "Mark eligible photos except the keeper. Protected and unclassifiable items stay unmarked; no files move."
        case .ja: return marked ? "このグループのマークを解除" : "残す写真以外の対象をマークします。保護対象・分類不能な項目はマークせず、ファイルも移動しません。"
        case .zhTW: return marked ? "清除此群組的標記" : "標記保留照片以外的可移除項目。受保護或無法判定的項目不會標記，也不會移動任何檔案。"
        }
    }
    func folderReviewCounts(count: Int, marked: Int) -> String {
        switch language {
        case .en: return "Keep \(max(count - marked, 0)) · marked \(marked)"
        case .ja: return "残す \(max(count - marked, 0)) · マーク \(marked)"
        case .zhTW: return "保留 \(max(count - marked, 0)) · 標記 \(marked)"
        }
    }
    func folderUnverifiable() -> String {
        switch language {
        case .en: return "Could not classify this image — protected and cannot be marked."
        case .ja: return "この画像を分類できませんでした。保護され、マークできません。"
        case .zhTW: return "無法判定此影像，已保護且無法標記。"
        }
    }
    func folderCrossDuplicates() -> String {
        switch language {
        case .en: return "Cross-folder duplicates"
        case .ja: return "別フォルダの重複"
        case .zhTW: return "跨資料夾重複項目"
        }
    }
    func folderCrossExplanation() -> String {
        switch language {
        case .en: return "Identical primary files in different folders. Never pre-marked; companion files are not byte-verified. Select a path to review."
        case .ja: return "別フォルダに同一の主ファイルがあります。自動マークはしません。付随ファイルはバイト一致を確認していません。パスを選んで確認してください。"
        case .zhTW: return "不同資料夾中有內容相同的主要檔案，不會預先標記；附屬檔案尚未逐位元組驗證。選取路徑即可檢視。"
        }
    }
    func folderVolumeUnknown() -> String {
        switch language {
        case .en: return "Unknown volume"
        case .ja: return "不明なボリューム"
        case .zhTW: return "未知磁碟區"
        }
    }
    func folderVolumeSupported() -> String {
        switch language {
        case .en: return "Moving to Trash is supported"
        case .ja: return "ゴミ箱への移動に対応しています"
        case .zhTW: return "支援移至垃圾桶"
        }
    }
    func folderScanOnly(_ reason: VolumeCapabilityReason) -> String {
        switch reason {
        case .locationGrantNeeded:
            return folderLocationGrantNeeded
        case .networkVolume:
            switch language {
            case .en: return "Scan only — network volumes do not have confirmed Trash support. Removal disabled."
            case .ja: return "スキャンのみ — ネットワークボリュームのゴミ箱対応は未確認です。削除は無効です。"
            case .zhTW: return "僅供掃描，網路磁碟區未確認支援垃圾桶，已停用移除功能。"
            }
        case .readOnly:
            switch language {
            case .en: return "Scan only — this volume is read-only. Removal disabled."
            case .ja: return "スキャンのみ — このボリュームは読み取り専用です。削除は無効です。"
            case .zhTW: return "僅供掃描，此磁碟區為唯讀，已停用移除功能。"
            }
        case .systemTrashUnconfirmed:
            switch language {
            case .en: return "Scan only — system Trash support is unconfirmed for this location. Removal disabled."
            case .ja: return "スキャンのみ — この場所のシステムのゴミ箱対応は未確認です。削除は無効です。"
            case .zhTW: return "僅供掃描，此位置未確認支援系統垃圾桶，已停用移除功能。"
            }
        case .unsupportedFilesystemType:
            switch language {
            case .en: return "Scan only — Trash support is unconfirmed for this filesystem. Removal disabled."
            case .ja: return "スキャンのみ — このファイルシステムのゴミ箱対応は未確認です。削除は無効です。"
            case .zhTW: return "僅供掃描，此檔案系統未確認支援垃圾桶，已停用移除功能。"
            }
        case .signalsUnavailable:
            switch language {
            case .en: return "Scan only — volume capabilities could not be confirmed. Removal disabled."
            case .ja: return "スキャンのみ — ボリュームの機能を確認できませんでした。削除は無効です。"
            case .zhTW: return "僅供掃描，無法確認此磁碟區的功能，已停用移除功能。"
            }
        }
    }
    func folderMoveToTrash() -> String {
        switch language {
        case .en: return "Move to Trash"
        case .ja: return "ゴミ箱に移動"
        case .zhTW: return "移至垃圾桶"
        }
    }
    func folderHistory() -> String {
        switch language {
        case .en: return "Folder history"
        case .ja: return "フォルダの履歴"
        case .zhTW: return "資料夾歷史紀錄"
        }
    }
    func folderDiscard() -> String {
        switch language {
        case .en: return "Discard folder review"
        case .ja: return "フォルダの確認結果を破棄"
        case .zhTW: return "捨棄資料夾檢視結果"
        }
    }
    func folderDiscardBody(_ count: Int) -> String {
        switch language {
        case .en: return "This discards the current folder review and \(count) pending marks. Scan again to rebuild the review."
        case .ja: return "現在のフォルダ確認結果と未確定のマーク\(count)件を破棄します。再スキャンすると確認結果を作り直せます。"
        case .zhTW: return "這會捨棄目前的資料夾檢視結果與 \(count) 個尚未執行的標記。重新掃描即可再次檢視。"
        }
    }
    func folderSkipped(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) files or entries could not be scanned:"
        case .ja: return "\(count)件のファイル・項目をスキャンできませんでした："
        case .zhTW: return "有 \(count) 個檔案或項目無法掃描："
        }
    }
    func folderIssue(_ reason: FolderEnumerationIssue.Reason) -> String {
        switch reason {
        case .unreadable, .notOnDevice:
            switch language {
            case .en: return "Unreadable"
            case .ja: return "読み込み不可"
            case .zhTW: return "無法讀取"
            }
        case .invalidImage:
            switch language {
            case .en: return "Invalid image"
            case .ja: return "無効な画像"
            case .zhTW: return "無效的影像檔案"
            }
        case .ambiguousMembers:
            switch language {
            case .en: return "Ambiguous companion files"
            case .ja: return "付随ファイルを特定できません"
            case .zhTW: return "無法確認附屬檔案的配對關係"
            }
        }
    }

    // MARK: Folder removal and restore

    func folderReviewRemovalTitle(_ count: Int) -> String {
        switch language {
        case .en: return "Review \(count) marked items for Trash"
        case .ja: return "ゴミ箱に移動するマーク済み\(count)件を確認"
        case .zhTW: return "檢視 \(count) 個待移至垃圾桶的標記項目"
        }
    }
    func folderReviewEligible(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items can be moved. Files will be checked again before moving."
        case .ja: return "\(count)件を移動できます。移動前にファイルをもう一度確認します。"
        case .zhTW: return "有 \(count) 個項目可移動，移動前會再次檢查檔案。"
        }
    }
    func folderReviewRemovalSubtitle(_ bytes: Int) -> String {
        switch language {
        case .en: return "\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) in marked items. Put Back is available until the Trash is emptied."
        case .ja: return "マークした項目は\(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))です。ゴミ箱を空にするまで元に戻せます。"
        case .zhTW: return "已標記項目共 \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))。清空垃圾桶前可放回原處。"
        }
    }
    func folderVolumeTotal(_ count: Int, bytes: Int) -> String {
        switch language {
        case .en: return "\(count) items · \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))"
        case .ja: return "\(count)件 · \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))"
        case .zhTW: return "\(count) 個項目 · \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))"
        }
    }
    func folderExternalTrashSpace() -> String {
        switch language {
        case .en: return "Space on this volume is freed only after its Trash is emptied."
        case .ja: return "このボリュームの空き容量が増えるのは、ゴミ箱を空にした後です。"
        case .zhTW: return "此磁碟區的空間只有在清空垃圾桶後才會釋出。"
        }
    }
    func folderNoSurvivorWarning(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) groups will have no item left. All their files will move to Trash."
        case .ja: return "\(count)グループは項目が残りません。すべてのファイルをゴミ箱に移動します。"
        case .zhTW: return "有 \(count) 個群組將不保留任何項目，所有檔案都會移至垃圾桶。"
        }
    }
    func folderNoSurvivorAcknowledge() -> String {
        switch language {
        case .en: return "I understand that these groups will have no item left."
        case .ja: return "これらのグループには項目が残らないことを理解しました。"
        case .zhTW: return "我了解這些群組將不保留任何項目。"
        }
    }
    func folderNoSurvivorRow() -> String {
        switch language {
        case .en: return "No item will be kept in this group."
        case .ja: return "このグループには項目が残りません。"
        case .zhTW: return "此群組將不保留任何項目。"
        }
    }
    func folderProtectedWarning(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) protected items are force-included. Their companion files and editing sidecars move with them."
        case .ja: return "保護された\(count)件を強制的に含めています。付随ファイルと編集用サイドカーも一緒に移動します。"
        case .zhTW: return "已強制納入 \(count) 個受保護項目，附屬檔案與編輯側錄檔會一起移動。"
        }
    }
    func folderReviewWithdrawals() -> String {
        switch language {
        case .en: return "These groups are withheld from removal:"
        case .ja: return "次のグループは移動しません："
        case .zhTW: return "以下群組暫不移除："
        }
    }
    func folderWithdrawalReport(_ count: Int, reason: FolderWithdrawalReason) -> String {
        switch language {
        case .en: return "\(count) marked items kept: \(folderWithdrawal(reason))"
        case .ja: return "マークした\(count)件はそのままです：\(folderWithdrawal(reason))"
        case .zhTW: return "已保留 \(count) 個標記項目：\(folderWithdrawal(reason))"
        }
    }
    func folderCommitting() -> String {
        switch language {
        case .en: return "Moving marked items to Trash…"
        case .ja: return "マークした項目をゴミ箱に移動中…"
        case .zhTW: return "正在將標記項目移至垃圾桶⋯"
        }
    }
    func folderPuttingBack() -> String {
        switch language {
        case .en: return "Putting files back…"
        case .ja: return "ファイルを元に戻しています…"
        case .zhTW: return "正在放回檔案⋯"
        }
    }
    func folderReconciling() -> String {
        switch language {
        case .en: return "Checking folder history…"
        case .ja: return "フォルダの履歴を確認中…"
        case .zhTW: return "正在檢查資料夾歷史紀錄⋯"
        }
    }
    func folderReviewing() -> String {
        switch language {
        case .en: return "Review the marked items before moving them."
        case .ja: return "移動する前にマークした項目を確認してください。"
        case .zhTW: return "移動前請先檢視標記項目。"
        }
    }
    func folderMarkedCount(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items marked for Trash review"
        case .ja: return "\(count)件をゴミ箱への移動確認にマーク"
        case .zhTW: return "已標記 \(count) 個項目，待檢視後移至垃圾桶"
        }
    }
    func folderRemoved(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items moved to Trash. Open Folder history to Put Back."
        case .ja: return "\(count)件をゴミ箱に移動しました。フォルダの履歴から元に戻せます。"
        case .zhTW: return "已將 \(count) 個項目移至垃圾桶，可從資料夾歷史紀錄放回原處。"
        }
    }
    func folderNothingRemoved() -> String {
        switch language {
        case .en: return "No items were moved to Trash."
        case .ja: return "ゴミ箱に移動した項目はありません。"
        case .zhTW: return "沒有項目移至垃圾桶。"
        }
    }
    func folderRemovalIncomplete(_ count: Int) -> String {
        switch language {
        case .en: return "Move to Trash did not finish cleanly. \(count) complete items were confirmed moved. Review the details below."
        case .ja: return "ゴミ箱への移動は正常に完了しませんでした。\(count)件の全ファイルの移動を確認しました。詳細を確認してください。"
        case .zhTW: return "移至垃圾桶未完整完成，已確認 \(count) 個完整項目移動完成。請查看下方詳細說明。"
        }
    }
    func folderOperationReportTitle() -> String {
        switch language {
        case .en: return "Folder operation needs attention"
        case .ja: return "フォルダの操作を確認してください"
        case .zhTW: return "請確認資料夾操作結果"
        }
    }
    func folderNewlyProtected(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items kept because editing sidecars appeared or could not be checked. Their marks were cleared."
        case .ja: return "編集用サイドカーが現れたか確認できなかったため、\(count)件を保護しました。マークを解除しました。"
        case .zhTW: return "有 \(count) 個項目出現編輯側錄檔或無法確認側錄檔，已保留並取消標記。"
        }
    }
    func folderUnverifiedKept(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items could not be verified and were kept."
        case .ja: return "\(count)件を確認できなかったため、そのまま残しました。"
        case .zhTW: return "無法確認 \(count) 個項目的狀態，已保留。"
        }
    }
    func folderKeeperMissing(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) groups kept because their chosen keeper is no longer available. Scan again."
        case .ja: return "選択した残す項目が見つからないため、\(count)グループを移動しませんでした。再スキャンしてください。"
        case .zhTW: return "有 \(count) 個群組的保留項目已無法存取，整組保留，請重新掃描。"
        }
    }
    func folderSurvivorsMissing(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) groups kept because none of the intended survivors are available. Scan again."
        case .ja: return "残す予定の項目がすべて見つからないため、\(count)グループを移動しませんでした。再スキャンしてください。"
        case .zhTW: return "有 \(count) 個群組原本要保留的項目皆無法存取，整組保留，請重新掃描。"
        }
    }
    func folderStale(_ count: Int) -> String {
        switch language {
        case .en: return "\(count) items became unavailable during the live check. This move was cancelled; scan again."
        case .ja: return "直前の確認中に\(count)件が利用できなくなりました。移動を中止しました。再スキャンしてください。"
        case .zhTW: return "即時檢查時有 \(count) 個項目無法存取，已取消本次移動，請重新掃描。"
        }
    }
    func folderAuditFailed() -> String {
        switch language {
        case .en: return "Files moved, but their folder history could not be saved. The pending record was retained for recovery; Put Back may be unavailable until history is recovered."
        case .ja: return "ファイルは移動しましたが、フォルダの履歴を保存できませんでした。復旧用の保留記録を保持しています。履歴が復旧するまで元に戻せない場合があります。"
        case .zhTW: return "檔案已移動，但無法儲存資料夾歷史紀錄。待處理記錄已保留供復原，歷史紀錄復原前可能無法放回原處。"
        }
    }
    func folderJournalFailed() -> String {
        switch language {
        case .en: return "The pending removal record could not be saved. No new removal was started."
        case .ja: return "移動前の記録を保存できませんでした。新たな移動は開始していません。"
        case .zhTW: return "無法儲存待移除記錄，未開始新的移除操作。"
        }
    }
    func folderPendingIntent() -> String {
        switch language {
        case .en: return "A pending folder removal record remains. Open Folder history to retry recovery; reconnect any missing volumes before another move."
        case .ja: return "フォルダの移動記録が保留中です。フォルダの履歴を開いて復旧を再試行し、未接続のボリュームを接続してから次の移動を行ってください。"
        case .zhTW: return "仍有待處理的資料夾移除記錄。請開啟資料夾歷史紀錄重試復原，並接回未連接的磁碟區，再執行下一次移動。"
        }
    }
    func folderCommitBusy() -> String {
        switch language {
        case .en: return "Another folder operation is running. Wait for it to finish before moving files."
        case .ja: return "別のフォルダ操作を実行中です。完了してから移動してください。"
        case .zhTW: return "其他資料夾操作正在執行，請等候完成後再移動檔案。"
        }
    }
    func folderCommitFailed(_ detail: String) -> String {
        switch language {
        case .en: return "Move to Trash could not finish: \(detail)"
        case .ja: return "ゴミ箱への移動を完了できませんでした：\(detail)"
        case .zhTW: return "無法完成移至垃圾桶：\(detail)"
        }
    }
    func folderRecovered(_ count: Int, unavailable: Int) -> String {
        switch language {
        case .en: return "Recovered \(count) removals into Folder history after an interrupted operation. \(unavailable) currently have no Put Back."
        case .ja: return "中断された操作から\(count)件の移動をフォルダの履歴に復旧しました。現在\(unavailable)件は元に戻せません。"
        case .zhTW: return "已將中斷操作中的 \(count) 筆移除補登至資料夾歷史紀錄，目前有 \(unavailable) 筆無法放回原處。"
        }
    }
    func folderReconcileFailed(_ detail: String) -> String {
        switch language {
        case .en: return "Folder history recovery could not finish. Pending records are retained: \(detail)"
        case .ja: return "フォルダの履歴の復旧を完了できませんでした。保留記録は保持しています：\(detail)"
        case .zhTW: return "無法完成資料夾歷史紀錄復原，待處理記錄已保留：\(detail)"
        }
    }
    func folderHistoryEmpty() -> String {
        switch language {
        case .en: return "No folder removals yet."
        case .ja: return "フォルダの移動履歴はまだありません。"
        case .zhTW: return "尚無資料夾移除記錄。"
        }
    }
    func folderHistoryFailed(_ detail: String) -> String {
        switch language {
        case .en: return "Could not read Folder history: \(detail)"
        case .ja: return "フォルダの履歴を読み込めませんでした：\(detail)"
        case .zhTW: return "無法讀取資料夾歷史紀錄：\(detail)"
        }
    }
    func folderHistoryRefresh() -> String {
        switch language {
        case .en: return "Refresh"
        case .ja: return "更新"
        case .zhTW: return "重新整理"
        }
    }
    func folderOriginalPath() -> String {
        switch language {
        case .en: return "Original path"
        case .ja: return "元の場所"
        case .zhTW: return "原始路徑"
        }
    }
    func folderTrashLocation() -> String {
        switch language {
        case .en: return "Trash location"
        case .ja: return "ゴミ箱内の場所"
        case .zhTW: return "垃圾桶位置"
        }
    }
    func folderPutBack() -> String {
        switch language {
        case .en: return "Put Back"
        case .ja: return "元に戻す"
        case .zhTW: return "放回原處"
        }
    }
    func folderPutBackDone() -> String {
        switch language {
        case .en: return "Files put back at their original paths. Scan again to compare them."
        case .ja: return "元の場所にファイルを戻しました。再スキャンして比較できます。"
        case .zhTW: return "檔案已放回原始路徑，請重新掃描以再次比對。"
        }
    }
    func folderPutBackConflict(_ urls: [URL]) -> String {
        switch language {
        case .en: return "Put Back stopped because files already exist at the original paths. Nothing was overwritten:\n\(urls.map(\.path).joined(separator: "\n"))"
        case .ja: return "元の場所にファイルが存在するため、元に戻せません。上書きはしていません：\n\(urls.map(\.path).joined(separator: "\n"))"
        case .zhTW: return "原始路徑已有檔案，已停止放回，未覆寫任何檔案：\n\(urls.map(\.path).joined(separator: "\n"))"
        }
    }
    func folderPutBackParentMissing(_ urls: [URL]) -> String {
        switch language {
        case .en: return "The original folders are missing or on a different volume. Put Back did not start:\n\(urls.map(\.path).joined(separator: "\n"))"
        case .ja: return "元のフォルダが存在しないか別のボリュームにあります。元に戻す操作は開始していません：\n\(urls.map(\.path).joined(separator: "\n"))"
        case .zhTW: return "原始資料夾不存在或位於不同磁碟區，未開始放回：\n\(urls.map(\.path).joined(separator: "\n"))"
        }
    }
    func folderPutBackFailed(_ detail: String) -> String {
        switch language {
        case .en: return "Put Back failed. Files already moved were returned to their Trash locations: \(detail)"
        case .ja: return "元に戻せませんでした。移動済みのファイルはゴミ箱内の場所に戻しました：\(detail)"
        case .zhTW: return "放回失敗，已將移動過的檔案退回原本的垃圾桶位置：\(detail)"
        }
    }
    func folderPutBackPartial(_ urls: [URL], detail: String) -> String {
        switch language {
        case .en: return "Put Back only partly completed and could not be rolled back. These files remain at their original paths; check the other members in history:\n\(urls.map(\.path).joined(separator: "\n"))\n\(detail)"
        case .ja: return "元に戻す操作が一部だけ完了し、取り消せませんでした。次のファイルは元の場所に残っています。他のファイルは履歴で確認してください：\n\(urls.map(\.path).joined(separator: "\n"))\n\(detail)"
        case .zhTW: return "放回僅部分完成，且無法復原操作。以下檔案留在原始路徑，請從歷史紀錄確認其他附屬檔案：\n\(urls.map(\.path).joined(separator: "\n"))\n\(detail)"
        }
    }
    func folderPutBackPersistenceFailed(_ detail: String) -> String {
        switch language {
        case .en: return "Put Back could not finish or save its result. Some files may have moved. Refresh history to check every location before retrying: \(detail)"
        case .ja: return "元に戻す操作または結果の保存を完了できませんでした。一部のファイルが移動した可能性があります。再試行前に履歴を更新して各場所を確認してください：\(detail)"
        case .zhTW: return "無法完成放回或儲存結果，部分檔案可能已移動。請先重新整理歷史紀錄，確認各檔案位置後再重試：\(detail)"
        }
    }
    func folderMemberRestored() -> String {
        switch language {
        case .en: return "At the original path"
        case .ja: return "元の場所にあります"
        case .zhTW: return "已在原始路徑"
        }
    }
    func folderCommitError(_ error: Error) -> String {
        if let error = error as? CommitError {
            switch error {
            case .busy: return folderCommitBusy()
            case .journalWriteFailed: return folderJournalFailed()
            }
        }
        if let error = error as? FolderHistoryError {
            switch error {
            case .pendingIntent: return folderPendingIntent()
            case .trashUnavailable: return folderRemovalFailure(.trash(""))
            case .invalidPath, .entryNotFound: return folderCommitFailed(error.localizedDescription)
            }
        }
        return folderCommitFailed(error.localizedDescription)
    }
    func folderWithdrawal(_ reason: FolderWithdrawalReason) -> String {
        switch reason {
        case .scanOnly(_, let capability): return folderScanOnly(capability)
        case .itemUnavailable(_):
            switch language {
            case .en: return "A scan item is unavailable. Scan again."
            case .ja: return "スキャンした項目を利用できません。再スキャンしてください。"
            case .zhTW: return "無法存取掃描項目，請重新掃描。"
            }
        case .memberMissing(let url):
            switch language {
            case .en: return "A member file is missing: \(url.path)"
            case .ja: return "構成ファイルが見つかりません：\(url.path)"
            case .zhTW: return "找不到附屬檔案：\(url.path)"
            }
        case .identityChanged(let url):
            switch language {
            case .en: return "The file was replaced since the scan: \(url.path)"
            case .ja: return "スキャン後にファイルが置き換わりました：\(url.path)"
            case .zhTW: return "掃描後檔案已被替換：\(url.path)"
            }
        case .sizeChanged(let url):
            switch language {
            case .en: return "The file size changed since the scan: \(url.path)"
            case .ja: return "スキャン後にファイルサイズが変わりました：\(url.path)"
            case .zhTW: return "掃描後檔案大小已變更：\(url.path)"
            }
        case .modificationDateChanged(let url):
            switch language {
            case .en: return "The file was modified since the scan: \(url.path)"
            case .ja: return "スキャン後にファイルが変更されました：\(url.path)"
            case .zhTW: return "掃描後檔案已修改：\(url.path)"
            }
        case .volumeUnavailable(_):
            switch language {
            case .en: return "The volume is unavailable or its identity changed. Reconnect it and scan again."
            case .ja: return "ボリュームを利用できないか識別情報が変わりました。接続して再スキャンしてください。"
            case .zhTW: return "磁碟區無法存取或識別資訊已變更，請接回後重新掃描。"
            }
        case .hashUnavailable(_):
            switch language {
            case .en: return "The original bytes could not be read for verification. Scan again."
            case .ja: return "検証用に元ファイルを読み込めませんでした。再スキャンしてください。"
            case .zhTW: return "無法讀取原始檔案內容以驗證，請重新掃描。"
            }
        case .hashMismatch(_):
            switch language {
            case .en: return "The original bytes no longer match the exact-duplicate scan. Scan again."
            case .ja: return "元ファイルの内容が完全重複のスキャン結果と一致しません。再スキャンしてください。"
            case .zhTW: return "原始檔案內容已與完全重複的掃描結果不符，請重新掃描。"
            }
        case .membersChanged(_):
            switch language {
            case .en: return "Companion files changed or could not be checked. Scan again before moving this group."
            case .ja: return "付随ファイルが変わったか確認できません。グループを移動する前に再スキャンしてください。"
            case .zhTW: return "附屬檔案已變更或無法確認，請重新掃描後再移動此群組。"
            }
        }
    }
    func folderRemovalFailure(_ reason: FolderRemovalFailureReason) -> String {
        switch reason {
        case .locationGrantMissing:
            return folderLocationGrantNeeded
        case .liveCheck(let withdrawal): return folderWithdrawal(withdrawal)
        case .trash(let detail):
            switch language {
            case .en: return "Could not move this item to Trash. Completed member moves were rolled back. \(detail)"
            case .ja: return "この項目をゴミ箱に移動できませんでした。移動済みの構成ファイルは元に戻しました。\(detail)"
            case .zhTW: return "無法將此項目移至垃圾桶，已將移動過的附屬檔案放回。\(detail)"
            }
        case .invalidTrashResult(_):
            switch language {
            case .en: return "The Trash location could not be verified. This item was not confirmed removed. Check its original path and the Trash before retrying."
            case .ja: return "ゴミ箱内の場所を確認できませんでした。この項目の移動は確認できていません。再試行前に元の場所とゴミ箱を確認してください。"
            case .zhTW: return "無法驗證垃圾桶位置，未確認此項目移除完成。請先查看原始路徑與垃圾桶，再重試。"
            }
        case .journalWrite(let detail):
            switch language {
            case .en: return "The pending removal record could not be updated. Further moves stopped and completed member moves were rolled back. \(detail)"
            case .ja: return "移動記録を更新できませんでした。以降の移動を中止し、移動済みの構成ファイルは元に戻しました。\(detail)"
            case .zhTW: return "無法更新待移除記錄，已停止後續移動，並將移動過的附屬檔案放回。\(detail)"
            }
        case .rollbackFailed(let urls, _):
            switch language {
            case .en: return "This item only partly moved, and some files could not be put back. Check the recorded locations before retrying; automatic Put Back may be unavailable.\n\(urls.map(\.path).joined(separator: "\n"))"
            case .ja: return "この項目は一部だけ移動し、戻せないファイルがあります。再試行前に記録された場所を確認してください。自動で元に戻せない場合があります。\n\(urls.map(\.path).joined(separator: "\n"))"
            case .zhTW: return "此項目僅部分移動，且部分檔案無法放回。請先確認記錄中的位置再重試，可能無法自動放回原處。\n\(urls.map(\.path).joined(separator: "\n"))"
            }
        }
    }

    var folderLocationGrantNeeded: String {
        switch language {
        case .en: return "Allow access to this location's top level to move items to Trash or put them back."
        case .ja: return "ゴミ箱への移動や復元には、この場所の最上位へのアクセスを許可してください。"
        case .zhTW: return "需要允許存取此位置的最上層，才能移至垃圾桶或放回。"
        }
    }
    func folderHistoryUnavailable(_ reason: FolderHistoryUnavailableReason) -> String {
        switch reason {
        case .volumeNotMounted:
            switch language {
            case .en: return "Put Back unavailable — the volume is not mounted. Reconnect it and refresh."
            case .ja: return "元に戻せません — ボリュームが未接続です。接続して更新してください。"
            case .zhTW: return "無法放回原處，磁碟區尚未掛載。請接回後重新整理。"
            }
        case .trashMissing:
            switch language {
            case .en: return "Put Back unavailable — a recorded Trash item is gone or the Trash was emptied."
            case .ja: return "元に戻せません — 記録されたファイルがゴミ箱にないか、ゴミ箱が空になっています。"
            case .zhTW: return "無法放回原處，記錄中的垃圾桶項目已不存在，或垃圾桶已清空。"
            }
        case .locationUnknown:
            switch language {
            case .en: return "Put Back unavailable — a Trash location was not recorded. Check the Trash manually."
            case .ja: return "元に戻せません — ゴミ箱内の場所が記録されていません。ゴミ箱を手動で確認してください。"
            case .zhTW: return "無法放回原處，未記錄垃圾桶位置。請手動查看垃圾桶。"
            }
        case .itemChanged:
            switch language {
            case .en: return "Put Back unavailable — a recorded Trash file changed or was replaced."
            case .ja: return "元に戻せません — 記録されたゴミ箱内のファイルが変更または置き換えられました。"
            case .zhTW: return "無法放回原處，記錄中的垃圾桶檔案已變更或被替換。"
            }
        case .cannotVerify:
            switch language {
            case .en: return "Put Back unavailable — the recorded files could not be verified. Check access and refresh."
            case .ja: return "元に戻せません — 記録されたファイルを確認できません。アクセス権を確認して更新してください。"
            case .zhTW: return "無法放回原處，無法驗證記錄中的檔案。請確認存取權限後重新整理。"
            }
        case .incompleteRemoval:
            switch language {
            case .en: return "Automatic Put Back unavailable — this operation only partly completed. Check each original and Trash path below."
            case .ja: return "自動で元に戻せません — 操作が一部だけ完了しています。以下の元の場所とゴミ箱内の場所を確認してください。"
            case .zhTW: return "無法自動放回原處，此操作僅部分完成。請確認下方各原始路徑與垃圾桶位置。"
            }
        case .restoring:
            switch language {
            case .en: return "Put Back was interrupted. Refresh history to check the file locations."
            case .ja: return "元に戻す操作が中断されました。履歴を更新してファイルの場所を確認してください。"
            case .zhTW: return "放回操作曾中斷，請重新整理歷史紀錄以確認檔案位置。"
            }
        case .restored:
            switch language {
            case .en: return "Already put back."
            case .ja: return "元に戻しました。"
            case .zhTW: return "已放回原處。"
            }
        }
    }

    // MARK: source picker

    /// Menu label for the whole-library option.
    func sourceWholeLibrary() -> String {
        switch language {
        case .en: return "Whole Library"
        case .ja: return "ライブラリ全体"
        case .zhTW: return "整個圖庫"
        }
    }
    /// Picker header — appears as a section title above the album list.
    func sourcePickerLabel() -> String {
        switch language {
        case .en: return "Source"
        case .ja: return "ソース"
        case .zhTW: return "來源"
        }
    }
    /// Shown when the album has no cached count yet.
    func albumCountUnknown() -> String {
        switch language {
        case .en: return "—"
        case .ja: return "—"
        case .zhTW: return "—"
        }
    }

    // MARK: chrome

    /// Scope tab: which media the scans operate on. "篩" echoes the app's name.
    func scopePhotosOnly() -> String {
        switch language {
        case .en: return "Photos only"
        case .ja: return "写真のみ"
        case .zhTW: return "只篩照片"
        }
    }
    func scopeWithVideo() -> String {
        switch language {
        case .en: return "Include videos"
        case .ja: return "ビデオも含める"
        case .zhTW: return "包含影片"
        }
    }
    func scan() -> String {
        switch language {
        case .en: return "Scan"
        case .ja: return "スキャン"
        case .zhTW: return "掃描"
        }
    }
    func lookAlikes() -> String {
        switch language {
        case .en: return "Look-alikes"
        case .ja: return "そっくり写真"
        case .zhTW: return "找相似"
        }
    }
    func faces(_ done: Bool) -> String {
        switch language {
        case .en: return done ? "Faces ✓" : "Faces"
        case .ja: return done ? "顔 ✓" : "顔"
        case .zhTW: return done ? "人臉 ✓" : "人臉"
        }
    }
    func deleteN(_ n: Int) -> String {
        switch language {
        case .en: return "Delete \(n)"
        case .ja: return "\(n)枚を削除"
        case .zhTW: return "刪除 \(n) 張"
        }
    }
    func similarSets() -> String {
        switch language {
        case .en: return "Similar sets"
        case .ja: return "テーマ別"
        case .zhTW: return "同主題"
        }
    }
    func tipSimilarSets() -> String {
        switch language {
        case .en: return "Gathers the sets where you took several shots of the same thing into named albums — nothing deleted"
        case .ja: return "同じ被写体を何枚も撮ったセットを、名前付きアルバムにまとめます（何も削除しません）"
        case .zhTW: return "把你對同一個東西拍了好幾張的成組，整理成有名字的相簿（不刪任何東西）"
        }
    }
    func progNaming(_ i: Int, _ total: Int) -> String {
        switch language {
        case .en: return "Naming sets \(i)/\(total)…"
        case .ja: return "セットに名前を付け中 \(i)/\(total)…"
        case .zhTW: return "為各組命名 \(i)/\(total)…"
        }
    }
    func categoryHeader(count: Int, shown: Int) -> String {
        switch language {
        case .en: return shown < count ? "\(count) photos · showing first \(shown)" : "\(count) photos"
        case .ja: return shown < count ? "\(count)枚 · 先頭\(shown)枚を表示" : "\(count)枚"
        case .zhTW: return shown < count ? "\(count) 張 · 顯示前 \(shown) 張" : "\(count) 張"
        }
    }
    func selectCategory() -> String {
        switch language {
        case .en: return "Select a category"
        case .ja: return "カテゴリを選択"
        case .zhTW: return "選一個類別"
        }
    }
    func helpTitle() -> String {
        switch language {
        case .en: return "Keyboard"
        case .ja: return "キーボード"
        case .zhTW: return "鍵盤快速鍵"
        }
    }
    func helpClose() -> String {
        switch language {
        case .en: return "Close"
        case .ja: return "閉じる"
        case .zhTW: return "關閉"
        }
    }
    /// VoiceOver label / tooltip for the globe language switcher (icon-only).
    /// Accessibility label for the scope bar's media-type segmented picker.
    func scopeMediaLabel() -> String {
        switch language {
        case .en: return "Media types to scan"
        case .ja: return "スキャン対象のメディア"
        case .zhTW: return "掃描的媒體類型"
        }
    }
    /// Menu-bar menu title holding every primary action.
    func menuActions() -> String {
        switch language {
        case .en: return "Actions"
        case .ja: return "操作"
        case .zhTW: return "動作"
        }
    }
    /// Menu item: commit the marked deletions (count-less, unlike the toolbar).
    /// Menu-item wording for ⌘. — the hero screen's button can say just
    /// "Cancel" because it sits under the thing it cancels; a menu item cannot.
    func menuStopScan() -> String {
        switch language {
        case .en: return "Stop Scanning"
        case .ja: return "スキャンを停止"
        case .zhTW: return "停止掃描"
        }
    }
    func menuDeleteMarked() -> String {
        switch language {
        case .en: return "Delete Marked Photos…"
        case .ja: return "マークした写真を削除…"
        case .zhTW: return "刪除已標記的照片…"
        }
    }
    /// App-menu item (Sparkle-driven, macOS only): explicit user-triggered
    /// update check.
    func checkForUpdates() -> String {
        switch language {
        case .en: return "Check for Updates…"
        case .ja: return "アップデートを確認…"
        case .zhTW: return "檢查更新…"
        }
    }
    /// Settings (⌘,) language picker label.
    func settingsLanguage() -> String {
        switch language {
        case .en: return "Language"
        case .ja: return "言語"
        case .zhTW: return "語言"
        }
    }
    func languageMenuLabel() -> String {
        switch language {
        case .en: return "Language"
        case .ja: return "言語"
        case .zhTW: return "語言"
        }
    }
    /// VoiceOver label for the iOS toolbar actions menu (icon-only).
    func actionsMenuLabel() -> String {
        switch language {
        case .en: return "Actions"
        case .ja: return "操作"
        case .zhTW: return "動作"
        }
    }
    /// VoiceOver label for the full-screen loupe close button (icon-only).
    func loupeCloseLabel() -> String {
        switch language {
        case .en: return "Close preview"
        case .ja: return "プレビューを閉じる"
        case .zhTW: return "關閉預覽"
        }
    }
    /// THE keyboard map — one table, not two.
    ///
    /// The cheat sheet and the handlers used to be two hand-written lists, and
    /// they had already drifted apart: ⌘. and ⌘Y were implemented and appeared
    /// in no documentation at all, while j/k/l/h were documented right up to
    /// the day they were removed. The KEYS are written once, here, next to the
    /// case that the handler switches on; only the description is per-language.
    ///
    /// (The full single-source version — the same table registering the menu
    /// items AND the handlers — is `CVERKeyMap` in signet, W3.)
    enum KeyMapRow: CaseIterable {
        // List zone
        case listMove, listEnter, listKeepAll, listRejectAll
        // Grid zone
        case gridMove, gridRowMove, gridBackOut, gridCrown, gridKeep, gridKeepOnly, gridPreview
        case gridReject, gridForceReject, gridRotate, gridSaveRotation
        // Preview (loupe)
        case loupeMove, loupeCrown, loupeKeep, loupeKeepOnly, loupeReject, loupeForceReject
        case loupeRotate, loupeClose
        // Anywhere
        case escape, commit, sheetConfirm, scans, stop, history, help

        /// Exactly what the handlers bind — see `handleListKey`,
        /// `handleGridKey`, `handleLoupeKey` and `SnapsiftMenuCommands`.
        var keys: String {
            switch self {
            case .listMove:         return "↑ ↓"
            case .listEnter:        return "→ / ⏎"
            case .listKeepAll:      return "A"
            case .listRejectAll:    return "D"
            case .gridMove:         return "← →"
            case .gridRowMove:      return "↑ ↓"
            case .gridBackOut:      return "←"
            case .gridCrown:        return "1–9"
            case .gridKeep:         return "K"
            case .gridKeepOnly:     return "⇧K"
            case .gridPreview:      return "Space / ⏎"
            case .gridReject:       return "X / ⌫"
            case .gridForceReject:  return "⇧X"
            case .gridRotate:       return "R / ⇧R"
            case .gridSaveRotation: return "⇧⌘R"
            case .loupeMove:        return "← → ↑ ↓"
            case .loupeCrown:       return "1–9"
            case .loupeKeep:        return "K"
            case .loupeKeepOnly:    return "⇧K"
            case .loupeReject:      return "X / ⌫"
            case .loupeForceReject: return "⇧X"
            case .loupeRotate:      return "R / ⇧R"
            case .loupeClose:       return "Space / Esc"
            case .escape:           return "Esc"
            case .commit:           return "⌘⌫"
            case .sheetConfirm:     return "⌘⏎"
            case .scans:            return "⌘1–⌘5"
            case .stop:             return "⌘."
            case .history:          return "⌘Y"
            case .help:             return "? / ⌘?"
            }
        }
    }

    /// (keys, what it does) rows for the keyboard cheat sheet.
    func helpRows() -> [(String, String)] {
        KeyMapRow.allCases.map { ($0.keys, helpRowText($0)) }
    }

    private func helpRowText(_ row: KeyMapRow) -> String {
        switch language {
        case .en:
            switch row {
            case .listMove:         return "Move between groups"
            case .listEnter:        return "Go into the photos"
            case .listKeepAll:      return "Keep the whole group"
            case .listRejectAll:    return "Cross out the whole group"
            case .gridMove:         return "Previous / next photo"
            case .gridRowMove:      return "One row up / down"
            case .gridBackOut:      return "On the first photo: back to the list"
            case .gridCrown:        return "Keep the nth photo"
            case .gridKeep:         return "Keep THIS one — the way to reach photo 10 and beyond"
            case .gridKeepOnly:     return "Keep ONLY this one — crosses out the rest of the group (nothing is deleted yet) · press again to undo"
            case .gridPreview:      return "Open the preview"
            case .gridReject:       return "Cross this one out · press again to undo"
            case .gridForceReject:  return "Cross out a protected photo (asks first)"
            case .gridRotate:       return "Turn it — on screen only"
            case .gridSaveRotation: return "Save the turn to Photos (grid or preview)"
            case .loupeMove:        return "Preview: previous / next photo"
            case .loupeCrown:       return "Preview: keep the nth photo"
            case .loupeKeep:        return "Preview: keep THIS one"
            case .loupeKeepOnly:    return "Preview: keep ONLY this one — crosses out the rest · press again to undo"
            case .loupeReject:      return "Preview: cross out · press again to undo"
            case .loupeForceReject: return "Preview: cross out a protected photo (asks first)"
            case .loupeRotate:      return "Preview: turn it — on screen only"
            case .loupeClose:       return "Close the preview"
            case .escape:           return "One level up — nothing changes"
            case .commit:           return "Review what would be deleted — it goes to Recently Deleted, recoverable for 30 days"
            case .sheetConfirm:     return "On that screen: move them to Recently Deleted, recoverable for 30 days"
            case .scans:            return "Scans · Faces · Sort into albums"
            case .stop:             return "Stop whatever is running"
            case .history:          return "What was removed, and how long you can still get it back"
            case .help:             return "This list"
            }
        case .ja:
            switch row {
            case .listMove:         return "グループを移動"
            case .listEnter:        return "写真へ入る"
            case .listKeepAll:      return "グループ全部を残す"
            case .listRejectAll:    return "グループ全部を外す"
            case .gridMove:         return "前の写真／次の写真"
            case .gridRowMove:      return "1行上／1行下"
            case .gridBackOut:      return "先頭の写真で押すとリストへ戻る"
            case .gridCrown:        return "n 番目を残す"
            case .gridKeep:         return "この1枚を残す — 10枚目以降はこれで"
            case .gridKeepOnly:     return "この1枚だけを残す — 同じグループの残りを外す（まだ削除はされません）・もう一度で取り消し"
            case .gridPreview:      return "プレビューを開く"
            case .gridReject:       return "この1枚を外す・もう一度で取り消し"
            case .gridForceReject:  return "保護された写真も外す（確認あり）"
            case .gridRotate:       return "回す — 画面の中だけ"
            case .gridSaveRotation: return "回転を「写真」に保存（グリッド／プレビュー）"
            case .loupeMove:        return "プレビュー：前／次"
            case .loupeCrown:       return "プレビュー：n 番目を残す"
            case .loupeKeep:        return "プレビュー：この1枚を残す"
            case .loupeKeepOnly:    return "プレビュー：この1枚だけを残す — 残りを外す・もう一度で取り消し"
            case .loupeReject:      return "プレビュー：外す・もう一度で取り消し"
            case .loupeForceReject: return "プレビュー：保護された写真も外す（確認あり）"
            case .loupeRotate:      return "プレビュー：回す — 画面の中だけ"
            case .loupeClose:       return "プレビューを閉じる"
            case .escape:           return "1つ上へ — 何も変わりません"
            case .commit:           return "削除されるものを確認する（「最近削除した項目」に移動し、30日間は復元できます）"
            case .sheetConfirm:     return "その画面で：「最近削除した項目」に移動し、30日間は復元できます"
            case .scans:            return "スキャン・顔・アルバムに仕分け"
            case .stop:             return "実行中の処理を止める"
            case .history:          return "削除済みの写真と、復元できる残り日数"
            case .help:             return "このキー一覧"
            }
        case .zhTW:
            switch row {
            case .listMove:         return "上一組／下一組"
            case .listEnter:        return "進入照片"
            case .listKeepAll:      return "整組保留"
            case .listRejectAll:    return "整組劃掉"
            case .gridMove:         return "上一張／下一張"
            case .gridRowMove:      return "上一列／下一列"
            case .gridBackOut:      return "在第一張上按，回到清單"
            case .gridCrown:        return "把第 n 張留下"
            case .gridKeep:         return "留下這一張 —— 第 10 張以後就靠它"
            case .gridKeepOnly:     return "只留這張 —— 同一組其餘的都劃掉（還不會刪除） · 再按一次取消"
            case .gridPreview:      return "開啟預覽"
            case .gridReject:       return "劃掉這張 · 再按一次取消"
            case .gridForceReject:  return "連受保護的也劃掉（會先問你）"
            case .gridRotate:       return "轉一下 —— 只有畫面上"
            case .gridSaveRotation: return "把轉向存回「照片」（格線與預覽都可以）"
            case .loupeMove:        return "預覽：上一張／下一張"
            case .loupeCrown:       return "預覽：把第 n 張留下"
            case .loupeKeep:        return "預覽：留下這一張"
            case .loupeKeepOnly:    return "預覽：只留這張 —— 其餘都劃掉 · 再按一次取消"
            case .loupeReject:      return "預覽：劃掉這張 · 再按一次取消"
            case .loupeForceReject: return "預覽：連受保護的也劃掉（會先問你）"
            case .loupeRotate:      return "預覽：轉一下 —— 只有畫面上"
            case .loupeClose:       return "關閉預覽"
            case .escape:           return "回上一層 —— 什麼都不會變"
            case .commit:           return "看看有哪些會被刪除（會移到「最近刪除」，30 天內可復原）"
            case .sheetConfirm:     return "在那個畫面：移到「最近刪除」，30 天內可復原"
            case .scans:            return "掃描 · 人臉 · 整理進相簿"
            case .stop:             return "停下正在進行的事"
            case .history:          return "移除過什麼，還能復原多久"
            case .help:             return "這張小抄"
            }
        }
    }
    func searchPrompt(_ smart: Bool) -> String {
        switch language {
        case .en: return smart ? "Search · ↩ for smart match" : "Filter categories"
        case .ja: return smart ? "検索 · ↩ でスマート検索" : "カテゴリを絞り込む"
        case .zhTW: return smart ? "搜尋 · ↩ 智慧比對" : "篩選類別"
        }
    }
    /// In-flight label while an on-device (Apple Intelligence) smart match runs.
    func smartMatching() -> String {
        switch language {
        case .en: return "Smart matching…"
        case .ja: return "スマート検索中…"
        case .zhTW: return "智慧比對中…"
        }
    }
    /// Shown in the sidebar when a search filters every set out.
    func noSearchMatches(_ query: String) -> String {
        switch language {
        case .en: return "No matches for “\(query)” — clear the search to see all sets"
        case .ja: return "「\(query)」に一致なし — 検索を消すとすべて表示"
        case .zhTW: return "沒有符合「\(query)」的結果 —— 清除搜尋即可看全部"
        }
    }

    // MARK: permission gate
    //
    // The request screen reuses privacyPitch() for its body — it's the same
    // promise as the first-run onboarding, so there's only one set of strings to
    // keep honest. The "Grant access" button supplies the call to action.

    func gateRequestButton() -> String {
        switch language {
        case .en: return "Allow access to Photos"
        case .ja: return "写真へのアクセスを許可"
        case .zhTW: return "允許存取照片"
        }
    }
    func gateDeniedBody() -> String {
        switch language {
        case .en: return "snapsift needs access to your Photos library. Enable it in System Settings ▸ Privacy & Security ▸ Photos."
        case .ja: return "snapsift には写真ライブラリへのアクセスが必要です。システム設定 ▸ プライバシーとセキュリティ ▸ 写真 で許可してください。"
        case .zhTW: return "snapsift 需要存取你的照片圖庫。請到 系統設定 ▸ 隱私權與安全性 ▸ 照片 開啟。"
        }
    }

    // FIX 1: Limited ("Selected Photos") access gate strings.
    // snapsift needs Full Photos access to find and delete duplicates across
    // the whole library; "Selected Photos" fundamentally cannot satisfy that.

    /// Body text shown when the user granted "Selected Photos" (limited) access.
    func gateLimitedBody() -> String {
        switch language {
        case .en: return "Right now snapsift can only see the photos you picked, so it can't find — or delete — anything outside that selection.\n\nOpen System Settings ▸ Privacy & Security ▸ Photos and set snapsift to Full Access."
        case .ja: return "いま snapsift に見えているのは、あなたが選んだ写真だけです。その外にある重複写真は、見つけることも削除することもできません。\n\nシステム設定 ▸ プライバシーとセキュリティ ▸ 写真 で、snapsift を「フルアクセス」にしてください。"
        case .zhTW: return "你目前只讓 snapsift 看到你選取的那些照片，所以選取範圍以外的重複照片，它找不到也刪不掉。\n\n請到「系統設定」▸「隱私權與安全性」▸「照片」，把 snapsift 改成「完整取用權限」。"
        }
    }

    /// Button label on the limited-access gate — opens System Settings Photos pane.
    func gateLimitedButton() -> String {
        switch language {
        case .en: return "Open System Settings ▸ Photos"
        case .ja: return "システム設定 ▸ 写真 を開く"
        case .zhTW: return "開啟系統設定 ▸ 照片"
        }
    }

    // FIX 2: delete-failure alert strings.

    /// Alert title when deleteAssets fails.
    func deleteErrorTitle() -> String {
        switch language {
        case .en: return "Couldn't delete the photos"
        case .ja: return "写真を削除できませんでした"
        case .zhTW: return "無法刪除照片"
        }
    }

    /// Alert body — plain-language explanation with a fix path.
    func deleteErrorBody() -> String {
        switch language {
        case .en: return "snapsift couldn't delete the photos. This usually means Photos access is set to Limited Access rather than Full Access.\n\nOpen System Settings ▸ Privacy & Security ▸ Photos and set snapsift to Full Access, then try again."
        case .ja: return "写真を削除できませんでした。多くの場合、写真のアクセスが「フルアクセス」ではなく「制限付きアクセス」に設定されているのが原因です。\n\nシステム設定 ▸ プライバシーとセキュリティ ▸ 写真 で snapsift を「フルアクセス」に変更してから再試行してください。"
        case .zhTW: return "snapsift 無法刪除照片。通常是因為照片存取權限設為「受限制的取用權限」而非「完整取用權限」。\n\n請到 系統設定 ▸ 隱私權與安全性 ▸ 照片，把 snapsift 改成「完整取用權限」，再試一次。"
        }
    }

    /// Alert button that opens System Settings Photos pane.
    func deleteErrorOpenSettings() -> String {
        switch language {
        case .en: return "Open System Settings"
        case .ja: return "システム設定を開く"
        case .zhTW: return "開啟系統設定"
        }
    }

    /// Alert dismiss button.
    func deleteErrorDismiss() -> String {
        switch language {
        case .en: return "Dismiss"
        case .ja: return "閉じる"
        case .zhTW: return "關閉"
        }
    }

    /// Title for a non-permission delete failure (nothing was deleted).
    func deleteFailedTitle() -> String {
        switch language {
        case .en: return "Delete didn't complete"
        case .ja: return "削除が完了しませんでした"
        case .zhTW: return "刪除未完成"
        }
    }

    /// Body for a non-permission delete failure — nothing changed, retry (and for
    /// very large selections, in smaller batches). Settings is NOT the remedy here.
    func deleteFailedBody() -> String {
        switch language {
        case .en: return "Something went wrong and no photos were deleted — nothing was changed. You can try again; for a very large selection, try deleting in smaller batches."
        case .ja: return "問題が発生し、写真は削除されませんでした（変更はありません）。もう一度お試しください。選択枚数が非常に多い場合は、少しずつ削除してみてください。"
        case .zhTW: return "發生問題，沒有刪除任何照片，狀態也沒有改變。你可以再試一次；如果一次選取的數量很多，可以分批刪除。"
        }
    }

    // FIX 3: status-bar commit button label.

    /// Always-visible commit button in the status bar: "Delete N · ⌘⌫"
    func statusBarDeleteN(_ n: Int) -> String {
        switch language {
        case .en: return "Delete \(n) · ⌘⌫"
        case .ja: return "\(n)枚を削除 · ⌘⌫"
        case .zhTW: return "刪除 \(n) 張 · ⌘⌫"
        }
    }

    // FIX 4: all-protected group label.

    /// Label shown instead of "Deleting all" when the group is armed (deleteAll)
    /// but every frame is protected — nothing can actually be deleted.
    func deleteAllProtected() -> String {
        switch language {
        case .en: return "All protected"
        case .ja: return "すべて保護済み"
        case .zhTW: return "全部受保護"
        }
    }

    /// Tooltip for the "All protected" label on an all-protected armed group.
    func tipDeleteAllProtected() -> String {
        switch language {
        case .en: return "Every photo in this group is a favorite, edited, or a document — nothing will be deleted. Click to undo."
        case .ja: return "このグループの写真はすべて、お気に入り・編集済み・書類のいずれかです。何も削除されません。クリックで解除します。"
        case .zhTW: return "這組的每張都是最愛、已編輯或文件 —— 不會刪任何東西。按一下可解除。"
        }
    }

    // FIX A: per-frame protection reason badge tooltip.

    /// Tooltip shown on a protected frame's reason badge(s) — explains why it
    /// won't be deleted and what the badges mean. Shown as a single help string
    /// since macOS only surfaces one tooltip per view.
    func tipProtectedFrame() -> String {
        switch language {
        case .en: return "Protected — snapsift won't delete favorites (★), rated photos, edited photos (✎), or documents (doc) unless you choose to."
        case .ja: return "保護対象 — お気に入り（★）・評価付き・編集済み（✎）・書類（doc）はあなたが選ばない限り削除しません。"
        case .zhTW: return "受保護 —— snapsift 不會刪最愛（★）、已評分、已編輯（✎）或文件（doc）照片，除非你主動選擇。"
        }
    }

    // FIX #4: iCloud-eviction degraded eval indicator tooltip.

    /// Tooltip for the `icloud.slash` badge shown on cards whose document
    /// classification was skipped because the original image wasn't on-device
    /// (iCloud-evicted or timed out). The frame is left un-marked (not
    /// auto-seeded for deletion) because we couldn't confirm it is not a document.
    func tipDocumentEvalDegraded() -> String {
        switch language {
        case .en:   return "Couldn't fully check this photo — its original isn't on this Mac. Left un-marked to be safe."
        case .ja:   return "この写真を完全に確認できませんでした — オリジナルがこの Mac にありません。安全のためマークなしのままにしています。"
        case .zhTW: return "無法完整檢查這張照片 —— 原圖不在這台 Mac 上。為了安全起見，保持未標記狀態。"
        }
    }

    /// Tooltip for the per-frame "edit state unknown" chip.
    func tipEditedUndetermined() -> String {
        switch language {
        case .en:   return "Couldn't read whether this photo has been edited, so it's protected — snapsift never assumes \"not edited\". Grant Full Disk Access, or rescan, to check it."
        case .ja:   return "この写真が編集済みかどうかを読み取れなかったため、保護しています — snapsift は「未編集」と決めつけません。フルディスクアクセスを許可するか、再スキャンしてください。"
        case .zhTW: return "讀不到這張照片是否被編輯過，因此予以保護 —— snapsift 不會逕自假設「沒編輯」。請給予「完全取用磁碟」或重新掃描以確認。"
        }
    }

    // FIX C: include-protected override strings.

    /// Button label for the per-group "include protected" toggle (N = protected frame count).
    /// Folder Mode labels for the include-protected toggle: the action marks,
    /// it does not delete.
    func folderIncludeProtected(_ n: Int) -> String {
        switch language {
        case .en: return "Also mark protected (\(n))"
        case .ja: return "保護対象もマーク（\(n)）"
        case .zhTW: return "也標記受保護的（\(n)）"
        }
    }

    func folderIncludingProtected(_ n: Int) -> String {
        switch language {
        case .en: return "Marking protected too (\(n))"
        case .ja: return "保護対象もマークします（\(n)）"
        case .zhTW: return "受保護的也會標記（\(n)）"
        }
    }

    func includeProtected(_ n: Int) -> String {
        switch language {
        case .en: return "Also delete protected (\(n))"
        case .ja: return "保護対象も削除（\(n)）"
        case .zhTW: return "也刪受保護的（\(n)）"
        }
    }

    /// Button label when include-protected is already ON for this group.
    func includingProtected(_ n: Int) -> String {
        switch language {
        case .en: return "Deleting protected too (\(n))"
        case .ja: return "保護対象も削除します（\(n)）"
        case .zhTW: return "受保護的也會刪（\(n)）"
        }
    }

    /// Tooltip for the include-protected toggle button.
    /// Folder Mode counterpart: marking moves nothing, and removal goes to the
    /// Trash after its own review — never "Recently Deleted".
    func folderTipIncludeProtected() -> String {
        switch language {
        case .en: return "Also marks this group's edited photos and documents. This turns off snapsift's protection for them — use with care. Marking moves nothing; moving to the Trash needs a separate review."
        case .ja: return "このグループの編集済み写真・書類にもマークを付けます。snapsift の保護を解除する操作です。慎重に使ってください。マークだけでは移動しません。ゴミ箱への移動には別の確認が必要です。"
        case .zhTW: return "把這組的已編輯照片與文件也標記起來。這會解除 snapsift 對它們的保護，請謹慎使用。標記不會移動任何檔案，移至垃圾桶前仍需另行確認。"
        }
    }

    func tipIncludeProtected() -> String {
        switch language {
        case .en: return "Also deletes this group's favorites, edited photos and documents. This turns off snapsift's protection for them — use with care. They go to Recently Deleted, recoverable for 30 days."
        case .ja: return "このグループのお気に入り・編集済み・書類も削除対象に含めます。snapsift の保護を解除する操作です。慎重に使ってください。「最近削除した項目」に移動し、30日間は復元できます。"
        case .zhTW: return "把這組的最愛、已編輯、文件也列入刪除。這會解除 snapsift 對它們的保護，請謹慎使用。它們會移到「最近刪除」，30 天內可復原。"
        }
    }

    /// Alert title shown before deleting protected frames (after user toggled include-protected).
    func deleteProtectedAlertTitle() -> String {
        switch language {
        case .en: return "Delete these? They're favorites, edited photos, or documents"
        case .ja: return "削除しますか？ これらはお気に入り・編集済み・書類です"
        case .zhTW: return "確定要刪除嗎？這幾張是你的最愛、有編輯過，或是文件"
        }
    }

    /// Alert body — N = count of protected frames about to be deleted.
    func deleteProtectedAlertBody(_ n: Int) -> String {
        switch language {
        case .en: return "This will delete \(n) protected photo\(n == 1 ? "" : "s") — favorites, edited photos, or documents you'd normally keep. They'll go to Recently Deleted and can be recovered within 30 days."
        case .ja: return "保護された写真 \(n)枚（お気に入り・編集済み・書類）を削除します。通常は残しておくものです。「最近削除した項目」に移動され、30日以内は復元できます。"
        case .zhTW: return "即將刪除 \(n) 張受保護的照片（最愛、已編輯或文件），這些通常是你會保留的。它們會移到「最近刪除」，30 天內可以復原。"
        }
    }

    /// Confirmation button for the delete-protected alert.
    func deleteProtectedAlertConfirm() -> String {
        switch language {
        case .en: return "Delete Anyway"
        case .ja: return "それでも削除"
        case .zhTW: return "仍然刪除"
        }
    }

    /// Cancel button for the delete-protected alert.
    func deleteProtectedAlertCancel() -> String {
        switch language {
        case .en: return "Cancel"
        case .ja: return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    // MARK: per-frame keyboard actions

    /// Inline hint shown when the user presses X on a protected frame.
    func protectedHint() -> String {
        switch language {
        case .en: return "Protected — ⇧X to cross it out anyway"
        case .ja: return "保護対象 — ⇧X で外せます"
        case .zhTW: return "受保護 —— 按 ⇧X 仍可劃掉"
        }
    }

    /// Touch (iOS) variant of the protected block: swipe-up can't reject a
    /// protected frame, and there is no keyboard ⇧X to mention on touch.
    func protectedHintTouch() -> String {
        switch language {
        case .en: return "Protected — won't be deleted"
        case .ja: return "保護対象 — 削除されません"
        case .zhTW: return "受保護 —— 不會刪除"
        }
    }

    /// Inline hint shown when the user presses X (or ⇧X) on an UNVERIFIABLE
    /// frame — distinct from `protectedHint()`: there is no ⇧X override here,
    /// because there is no fact to consent to overriding (`Photo
    /// .isUnverifiable`). Points at the one place the human CAN act on it.
    func unverifiableHint() -> String {
        switch language {
        case .en: return "We can't tell about this one — sort into albums and it waits for you in “Please confirm”"
        case .ja: return "これは判断できません — 「アルバムに仕分け」すると「要確認」で確認できます"
        case .zhTW: return "這張我們判斷不了 —— 用「整理進相簿」收進「請你確認」再決定"
        }
    }

    /// Touch (iOS) variant of the unverifiable block.
    func unverifiableHintTouch() -> String {
        switch language {
        case .en: return "We can't tell about this one — see it in “Please confirm”"
        case .ja: return "これは判断できません — 「要確認」で確認してください"
        case .zhTW: return "這張我們判斷不了 —— 到「請你確認」相簿看看"
        }
    }

    /// Alert title for the ⇧X confirmation (single photo) — the plural
    /// `deleteProtectedAlertTitle` belongs to the include-protected alert.
    /// The ⇧X confirmation only crosses the photo out; nothing is deleted until
    /// the pre-commit sheet. Its button must not say "Delete".
    func forceRejectAlertConfirm() -> String {
        switch language {
        case .en: return "Cross Out"
        case .ja: return "外す"
        case .zhTW: return "劃掉"
        }
    }
    func forceRejectAlertTitle() -> String {
        switch language {
        case .en: return "Cross out this photo anyway?"
        case .ja: return "この写真も外しますか？"
        case .zhTW: return "還是要劃掉這張嗎？"
        }
    }

    /// Alert body for the ⇧X force-reject confirmation (single frame).
    func forceRejectAlertBody() -> String {
        switch language {
        case .en: return "This photo is a favorite, edited, or a document. Crossing it out adds it to the photos to delete. When you delete, it goes to Recently Deleted and stays recoverable for 30 days."
        case .ja: return "この写真はお気に入り・編集済み・書類のいずれかです。外すと削除対象に加わります。削除すると「最近削除した項目」に移動し、30日間は復元できます。"
        case .zhTW: return "這張照片是最愛、已編輯或文件。劃掉後它會加入要刪除的照片；刪除時會移到「最近刪除」，30 天內可復原。"
        }
    }

    // MARK: sidebar / detail

    func frames(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) photo\(n == 1 ? "" : "s")"
        case .ja: return "\(n)枚"
        case .zhTW: return "\(n) 張"
        }
    }
    func sidebarSubtitle(span: Double, delete: Int) -> String {
        let s = String(format: "%.1f", span)
        switch language {
        case .en: return "spans \(s)s · delete \(delete)"
        case .ja: return "約\(s)秒 · 削除\(delete)枚"
        case .zhTW: return "跨距 \(s) 秒 · 刪除 \(delete)"
        }
    }
    /// Group header. The sidebar row already says how many frames and the time
    /// span, and the window title names the section — so this line carries only
    /// what nothing else on screen says: how many stay and how many go (owner
    /// ruling 2026-09-17: a fact shown once per screen). `keep` is computed, not
    /// the literal "1" it used to be — a keep-all group keeps them all.
    func clusterHeader(count: Int, span: Double, delete: Int) -> String {
        let keep = max(count - delete, 0)
        switch language {
        case .en: return "Keep \(keep) · delete \(delete)"
        case .ja: return "残す \(keep) · 削除 \(delete)"
        case .zhTW: return "留 \(keep) · 刪 \(delete)"
        }
    }
    func sectionConfidentName() -> String {
        switch language { case .en: return "Near-identical"; case .ja: return "ほぼ同じ"; case .zhTW: return "幾乎一樣" }
    }
    func sectionPendingName() -> String {
        switch language { case .en: return "A bit alike — you choose"; case .ja: return "少し似ている — 自分で選ぶ"; case .zhTW: return "有點像 · 你決定" }
    }
    func appleRanked() -> String {
        switch language {
        case .en: return "Picked by Apple's quality scores"
        case .ja: return "Apple 品質スコアで選択"
        case .zhTW: return "Apple 品質分數挑選"
        }
    }
    func selectCluster() -> String {
        switch language {
        case .en: return "Select a group"
        case .ja: return "グループを選択"
        case .zhTW: return "選一組"
        }
    }
    func scanHint() -> String {
        switch language {
        case .en: return "Pick what to look for"
        case .ja: return "何を探すか選んでください"
        case .zhTW: return "選一個你想找的"
        }
    }
    /// The privacy line, reduced to what the app can actually keep.
    ///
    /// It used to promise "nothing ever sent", which the updater's own
    /// "Check for Updates…" breaks the moment anyone uses it. What is true, and
    /// is the only thing she is asking about, is that her PHOTOS stay here.
    ///
    /// The second half is conditional for the same reason: the quality scores
    /// are only there when the library's own scores are readable, and the gate
    /// says this sentence before anything at all is known — so it promised a
    /// feature that may not exist on her Mac.
    func privacyPitch(qualityAvailable: Bool = false) -> String {
        switch language {
        case .en:
            let base = "Your photos never leave this Mac."
            return qualityAvailable
                ? base + " Picking uses the quality scores your photo library already keeps; naming and search use Apple Intelligence — all of it here."
                : base + " Naming and search use Apple Intelligence, here on your Mac."
        case .ja:
            let base = "あなたの写真がこの Mac から出ることはありません。"
            return qualityAvailable
                ? base + "1枚選ぶときは写真ライブラリ自身の品質スコアを、名前づけと検索は Apple Intelligence を使います。すべてこの Mac の中で。"
                : base + "名前づけと検索は Apple Intelligence を使います。すべてこの Mac の中で。"
        case .zhTW:
            let base = "你的照片不會離開這台 Mac。"
            return qualityAvailable
                ? base + "挑哪一張時會用圖庫自己的品質分數，命名與搜尋用 Apple 智慧，全部都在這台 Mac 上。"
                : base + "命名與搜尋用 Apple 智慧，就在這台 Mac 上。"
        }
    }

    // MARK: badges + tooltips

    func keep() -> String {
        switch language {
        case .en: return "KEEP"
        case .ja: return "残す"
        case .zhTW: return "保留"
        }
    }
    func tipKeeper() -> String {
        switch language {
        case .en: return "The one we'll keep"
        case .ja: return "残すのはこの1枚"
        case .zhTW: return "會留下的就這張"
        }
    }
    func tipDelete() -> String {
        switch language {
        // A click no longer changes anything (checks-b): it only focuses the
        // card, so the old "click it to keep it instead" would now be false.
        case .en: return "This one gets deleted — it goes to Recently Deleted, recoverable for 30 days"
        case .ja: return "これは削除されます（「最近削除した項目」に移動し、30日間は復元できます）"
        case .zhTW: return "這張會被刪（移到「最近刪除」，30 天內可復原）"
        }
    }
    /// For a card NOBODY has decided about. The tooltip used to hand these the
    /// delete copy, which told a woman her untouched photo was going to be
    /// deleted — in the very groups snapsift deliberately did not mark.
    ///
    /// It names the two verbs that change something — X and its mirror K — and
    /// neither is a navigation key (SPEC §2: Return opens the preview now, it
    /// does not keep; K is the verb that took over that job).
    func tipUndecided() -> String {
        switch language {
        case .en: return "Not decided yet — cross it out or keep it (X / K)"
        case .ja: return "まだ決まっていません — 外すか、残すか（X / K）"
        case .zhTW: return "還沒決定 —— 劃掉它或留下它（X／K）"
        }
    }

    /// WHY a photo is marked for removal. Keeping had seven answers available
    /// and removing had none.
    ///
    /// `.userRejected` deliberately does NOT say which key she used: X on one
    /// frame and D on the group are both "she marked it", and W1 has no
    /// recorded state that tells them apart (review P2-1 — `deleteMarkReason`
    /// has the detail). `.notPicked` is written and translated, and is
    /// unreachable until W2 records the fact it claims.
    ///
    /// These are also the words the history panel speaks: `historyReasonName`
    /// forwards to this function, so the chip, the tooltip, the VoiceOver label
    /// and the log cannot describe one deletion four ways.
    func deleteWhy(_ reason: DeleteMarkReason) -> String {
        switch language {
        case .en:
            switch reason {
            case .exactDuplicate: return "Same photo · extra copy"
            case .notPicked:      return "Not the one picked"
            case .userRejected:   return "You crossed it out"
            }
        case .ja:
            switch reason {
            case .exactDuplicate: return "同じ写真 · 余分な1枚"
            case .notPicked:      return "選ばれなかった"
            case .userRejected:   return "自分で外した"
            }
        case .zhTW:
            switch reason {
            case .exactDuplicate: return "同一張 · 多出的一份"
            case .notPicked:      return "沒被選中"
            case .userRejected:   return "你劃掉的"
            }
        }
    }

    func tipScan() -> String {
        switch language {
        case .en: return "Finds the near-identical shots you get from holding the shutter, and suggests which one to keep"
        case .ja: return "シャッターを押し続けて撮れたそっくりな写真を見つけ、残す1枚を提案します"
        case .zhTW: return "找出你按住快門拍出的那些幾乎一樣的照片，並建議留下哪一張"
        }
    }
    func tipLookAlikes() -> String {
        switch language {
        case .en: return "Finds the same photo saved more than once — re-downloaded, screenshotted, AirDropped back — even days apart"
        case .ja: return "同じ写真を何度も保存したもの（再ダウンロード・スクリーンショット・AirDrop）を、別の日のものでも見つけます"
        case .zhTW: return "找出同一張被存了好幾份的（重新下載、截圖、AirDrop 回來），就算隔了好幾天"
        }
    }
    func tipFaces() -> String {
        switch language {
        case .en: return "Re-picks which photo to keep — the one where faces look best, eyes open. Only re-orders; never changes what can be deleted."
        case .ja: return "顔がいちばん良く写った1枚（目が開いている）を残すよう選び直します。並べ替えるだけで、削除できる写真の範囲は変わりません。"
        case .zhTW: return "改挑大家臉拍得最好、眼睛有張開的那張當保留。只重新排序，永遠不會改變哪些照片可被刪。"
        }
    }
    func tipAppleRanked() -> String {
        switch language {
        case .en: return "Picks the best photo using Apple's on-device photo quality scores (sharpness, framing…)"
        case .ja: return "Apple が端末で算出した写真品質スコア（鮮明さ・構図…）でベストの1枚を選びます"
        case .zhTW: return "用 Apple 裝置端算好的照片品質分數（銳利度、構圖…）挑最好的一張"
        }
    }

    // MARK: progress

    func progFetching() -> String {
        switch language {
        case .en: return "Fetching library…"
        case .ja: return "ライブラリを読み込み中…"
        case .zhTW: return "讀取圖庫中…"
        }
    }
    func progReadingQuality() -> String {
        switch language {
        case .en: return "Reading Apple quality scores…"
        case .ja: return "Apple 品質スコアを読み込み中…"
        case .zhTW: return "讀取 Apple 品質分數中…"
        }
    }
    func progClustering(_ n: Int) -> String {
        switch language {
        case .en: return "Grouping \(n) photos…"
        case .ja: return "\(n)枚をグループ化中…"
        case .zhTW: return "分組 \(n) 張中…"
        }
    }
    func progHashing(_ i: Int, _ total: Int) -> String {
        switch language {
        case .en: return "Comparing \(i)/\(total)…"
        case .ja: return "比較中 \(i)/\(total)…"
        case .zhTW: return "比對中 \(i)/\(total)…"
        }
    }
    func progConfirming(_ i: Int, _ total: Int) -> String {
        switch language {
        case .en: return "Confirming \(i)/\(total) candidate groups…"
        case .ja: return "候補グループを確認中 \(i)/\(total)…"
        case .zhTW: return "確認候選組 \(i)/\(total)…"
        }
    }
    /// Variant that also reports how many thumbnails were actually readable —
    /// distinguishes "slow but working" from "can't read the library".
    func progConfirming(_ i: Int, _ total: Int, loaded: Int) -> String {
        switch language {
        case .en: return "Confirming \(i)/\(total) · read \(loaded)…"
        case .ja: return "確認中 \(i)/\(total) · 読込 \(loaded)…"
        case .zhTW: return "確認 \(i)/\(total) · 讀到 \(loaded)…"
        }
    }
    /// Shown when oversized dHash-collision clusters were skipped (noise guard).
    func progSkippedClusters(_ n: Int) -> String {
        switch language {
        case .en: return "Skipped \(n) oversized group\(n == 1 ? "" : "s")"
        case .ja: return "大きすぎるグループ \(n) 件をスキップ"
        case .zhTW: return "略過 \(n) 個過大的組"
        }
    }
    func progFaces(_ i: Int, _ total: Int) -> String {
        switch language {
        case .en: return "Analyzing faces \(i)/\(total)…"
        case .ja: return "顔を解析中 \(i)/\(total)…"
        case .zhTW: return "分析人臉 \(i)/\(total)…"
        }
    }
    func progVerifying(_ i: Int, _ total: Int) -> String {
        switch language {
        case .en: return "Checking groups \(i)/\(total)…"
        case .ja: return "グループを確認中 \(i)/\(total)…"
        case .zhTW: return "驗證各組 \(i)/\(total)…"
        }
    }
    /// Shown when the chosen album can no longer be resolved (deleted between
    /// showing the picker and starting the scan).
    func progAlbumGone() -> String {
        switch language {
        case .en: return "Album not found — it may have been deleted. Choose a source and try again."
        case .ja: return "アルバムが見つかりません（削除された可能性があります）。ソースを選び直して再試行してください。"
        case .zhTW: return "找不到相簿（可能已被刪除）。請重新選擇來源後再試。"
        }
    }
    func sectionConfident(_ n: Int) -> String {
        switch language {
        case .en: return "Near-identical · \(n)"
        case .ja: return "ほぼ同じ · \(n)"
        case .zhTW: return "幾乎一樣 · \(n)"
        }
    }
    func sectionPending(_ n: Int) -> String {
        switch language {
        case .en: return "A bit alike — you choose · \(n)"
        case .ja: return "少し似ている — 自分で選ぶ · \(n)"
        case .zhTW: return "有點像 · 你決定 · \(n)"
        }
    }
    func keepAll() -> String {
        switch language {
        case .en: return "Keep all"
        case .ja: return "すべて残す"
        case .zhTW: return "整組保留"
        }
    }
    func keepingAll() -> String {
        switch language {
        case .en: return "Keeping all"
        case .ja: return "すべて残します"
        case .zhTW: return "整組保留中"
        }
    }
    func tipKeepAll() -> String {
        switch language {
        case .en: return "Keep every photo in this group — delete nothing"
        case .ja: return "このグループの写真をすべて残します（何も削除しません）"
        case .zhTW: return "這組全部保留 —— 不刪任何一張"
        }
    }
    /// Big-preview loader caption — shows the iCloud download % while fetching
    /// the full-resolution original.
    func previewLoading(_ pct: Double) -> String {
        let p = Int(pct * 100)
        switch language {
        case .en: return (pct > 0 && pct < 1) ? "Fetching original from iCloud… \(p)%" : "Loading…"
        case .ja: return (pct > 0 && pct < 1) ? "iCloud からオリジナルを取得中… \(p)%" : "読み込み中…"
        case .zhTW: return (pct > 0 && pct < 1) ? "從 iCloud 取回原圖… \(p)%" : "載入中…"
        }
    }
    /// Big-preview terminal failure — the original couldn't be fetched (offline,
    /// iCloud error, damaged asset). Never leave the inspection step of a
    /// deletion tool on a forever-spinner.
    func previewFailed() -> String {
        switch language {
        case .en: return "Couldn't fetch the original from iCloud"
        case .ja: return "iCloud からオリジナルを取得できませんでした"
        case .zhTW: return "無法從 iCloud 取回原圖"
        }
    }
    /// Retry button for the big-preview failure state.
    func previewRetry() -> String {
        switch language {
        case .en: return "Try again"
        case .ja: return "再試行"
        case .zhTW: return "再試一次"
        }
    }
    func deleteAll() -> String {
        switch language {
        case .en: return "Delete all"
        case .ja: return "すべて削除"
        case .zhTW: return "整組刪除"
        }
    }
    func deletingAll() -> String {
        switch language {
        case .en: return "Deleting all"
        case .ja: return "すべて削除します"
        case .zhTW: return "整組刪除中"
        }
    }
    func tipDeleteAll() -> String {
        switch language {
        case .en: return "Delete every photo in this group (protected photos stay safe). They go to Recently Deleted, recoverable for 30 days."
        case .ja: return "このグループの写真をすべて削除します（保護対象は残ります）。「最近削除した項目」に移動し、30日間は復元できます。"
        case .zhTW: return "這組全部刪除（受保護的照片不會被刪）。會移到「最近刪除」，30 天內可復原。"
        }
    }
    /// Tooltip variant for an armed delete-all group whose include-protected
    /// override is ON — protection no longer spares anything, so say so plainly.
    func tipDeleteAllIncludingProtected() -> String {
        switch language {
        case .en: return "Delete every photo in this group — including protected photos (protection is off for this group). They go to Recently Deleted, recoverable for 30 days."
        case .ja: return "このグループの写真をすべて削除します — 保護対象も含みます（このグループは保護を解除しています）。「最近削除した項目」に移動し、30日間は復元できます。"
        case .zhTW: return "這組全部刪除 —— 受保護的照片也會被刪（這組已解除保護）。會移到「最近刪除」，30 天內可復原。"
        }
    }

    // MARK: reclaim summary + post-delete banner

    func reclaimSummary(count: Int, bytes: Int) -> String {
        guard count > 0 else { return "" }
        let size = bytes > 0
            ? ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) + " · "
            : ""
        switch language {
        case .en: return "\(size)\(count) photo\(count == 1 ? "" : "s") to delete"
        case .ja: return "\(size)削除予定 \(count)枚"
        case .zhTW: return "\(size)要刪除 \(count) 張"
        }
    }
    func deletedBanner(_ n: Int) -> String {
        // The recovery window is a reassurance, never a deadline: say what the
        // user CAN do for 30 days, in the same words as the pre-commit sheet.
        switch language {
        case .en: return "Moved \(n) to Recently Deleted — recoverable for 30 days"
        case .ja: return "\(n)枚を「最近削除した項目」に移動しました — 30日間は復元できます"
        case .zhTW: return "已將 \(n) 張移到「最近刪除」—— 30 天內可復原"
        }
    }
    /// Shown after a commit when frames became protected (favorited/edited in
    /// Photos) since the scan and were kept back out of the deletion.
    func commitProtectedKept(_ n: Int) -> String {
        switch language {
        case .en: return "kept \(n) favorited or edited since the scan"
        case .ja: return "スキャン後にお気に入り／編集された\(n)枚は残しました"
        case .zhTW: return "掃描後被加入最愛或編輯的 \(n) 張已保留"
        }
    }
    /// Shown after a commit when frames were dropped because their edited state
    /// could not be read (sidecar unreadable / unverified library / sync-lane
    /// breaker). They are UN-MARKED and now carry the "edit state unknown" chip,
    /// so the message must not promise a mark that is no longer there.
    func commitUndeterminedSkipped(_ n: Int) -> String {
        switch language {
        case .en: return "kept \(n) — couldn't read whether they were edited, so they're protected and unmarked; rescan to check"
        case .ja: return "\(n)枚は編集されたかどうかを読み取れなかったため保護し、マークを解除しました — 再スキャンで確認できます"
        case .zhTW: return "有 \(n) 張因為讀不到是否被編輯過而受保護，標記已取消 —— 重新掃描即可確認"
        }
    }
    /// Shown after a commit when burst representatives were skipped to avoid
    /// taking unreviewed stack siblings — the user should handle them in Photos.
    func commitBurstSkipped(_ n: Int) -> String {
        switch language {
        case .en: return "skipped \(n) Burst\(n == 1 ? "" : "s") — delete those in Photos"
        case .ja: return "バースト\(n)件はスキップ — 写真アプリで削除してください"
        case .zhTW: return "略過 \(n) 個連拍 —— 請在「照片」中刪除"
        }
    }

    // MARK: FIX 3 — stale-asset warning alert

    /// Alert title when some IDs can't be resolved at delete time.
    func staleAssetAlertTitle() -> String {
        switch language {
        case .en:   return "Some photos can't be found"
        case .ja:   return "一部の写真が見つかりません"
        case .zhTW: return "部分照片找不到"
        }
    }

    /// Alert body explaining the stale-asset situation.
    func staleAssetAlertBody(stale: Int, found: Int) -> String {
        switch language {
        case .en:
            return "\(stale) photo\(stale == 1 ? "" : "s") couldn't be found — they may have been moved or deleted by another app. Move the \(found) that were found to Recently Deleted? They stay recoverable for 30 days."
        case .ja:
            return "\(stale)枚の写真が見つかりませんでした（別のアプリで移動または削除された可能性があります）。見つかった\(found)枚を「最近削除した項目」に移動しますか？ 30日間は復元できます。"
        case .zhTW:
            return "\(stale) 張照片找不到 —— 可能已被其他 App 移動或刪除。要把找得到的 \(found) 張移到「最近刪除」嗎？30 天內可復原。"
        }
    }

    /// Proceed button label — delete the N photos that were found.
    func staleAssetAlertProceed(_ found: Int) -> String {
        switch language {
        case .en:   return "Delete \(found) Found"
        case .ja:   return "見つかった\(found)枚を削除"
        case .zhTW: return "刪除找到的 \(found) 張"
        }
    }

    /// Cancel button label for the stale-asset alert.
    func staleAssetAlertCancel() -> String {
        switch language {
        case .en:   return "Cancel"
        case .ja:   return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    // MARK: album-write (Part A / Part B)

    // ── Album names ─────────────────────────────────────────────────────────
    // Prefixed with "Snapsift · " by AlbumWriter.prefix. The suffix is
    // localized here; the prefix stays ASCII so the round-trip through the
    // source picker is unambiguous regardless of OS locale.

    /// Near-duplicate / burst candidates — for human review, NOT a delete bucket.
    func albumNameBursts() -> String {
        switch language {
        case .en:   return "Burst Candidates"
        case .ja:   return "バースト候補"
        case .zhTW: return "近重複照片"
        }
    }

    /// Frames that appear blurry relative to the best frame in their cluster.
    func albumNameBlurry() -> String {
        switch language {
        case .en:   return "Blurry"
        case .ja:   return "ブレ写真"
        case .zhTW: return "模糊照片"
        }
    }

    /// Documents, IDs, receipts, scans — organizational, never a delete bucket.
    func albumNameDocs() -> String {
        switch language {
        case .en:   return "Documents & IDs"
        case .ja:   return "書類・証明書"
        case .zhTW: return "文件與證件"
        }
    }

    /// Exact duplicates (dHash distance 0 + feature ≈0 + same size). The ONLY
    /// bucket where the UI may show a delete suggestion badge.
    func albumNameExact() -> String {
        switch language {
        case .en:   return "Exact Duplicates"
        case .ja:   return "完全に同じ写真"
        case .zhTW: return "完全相同"
        }
    }

    /// Frames snapsift could NOT classify at all — edit state unreadable,
    /// document eval ran blind, or (for a video) Live Photo pairing
    /// undetermined. NEVER a delete bucket and never even a review-for-
    /// deletion bucket: these frames are collected here strictly so a human
    /// can decide in Photos.app (ruling, chodaict, 2026-09-16).
    func albumNameNeedsLook() -> String {
        switch language {
        case .en:   return "Please confirm"
        case .ja:   return "要確認"
        case .zhTW: return "請你確認"
        }
    }

    // ── Toolbar button + progress ────────────────────────────────────────────

    func sortIntoAlbums() -> String {
        switch language {
        case .en:   return "Sort into Albums"
        case .ja:   return "アルバムに仕分け"
        case .zhTW: return "整理進相簿"
        }
    }
    func tipSortIntoAlbums() -> String {
        switch language {
        case .en:   return "Sort candidates into named Snapsift albums — your photos stay where they are; nothing is deleted"
        case .ja:   return "候補を名前付き Snapsift アルバムに仕分けます（写真はそのまま・何も削除しません）"
        case .zhTW: return "把候選照片整理進具名的 Snapsift 相簿 —— 照片都留在原處，不刪任何東西"
        }
    }
    func progWritingAlbums() -> String {
        switch language {
        case .en:   return "Writing albums…"
        case .ja:   return "アルバムに書き込み中…"
        case .zhTW: return "寫入相簿中…"
        }
    }
    func albumsWritten(bursts: Int, blurry: Int, docs: Int, exact: Int, needsLook: Int,
                       moved: Int = 0) -> String {
        // Compact summary: "Sorted into albums · 12 bursts, 3 blurry, 1 exact dup"
        var parts: [String] = []
        if bursts > 0 { parts.append(albumsWrittenBursts(bursts)) }
        if blurry > 0 { parts.append(albumsWrittenBlurry(blurry)) }
        if docs   > 0 { parts.append(albumsWrittenDocs(docs)) }
        if exact  > 0 { parts.append(albumsWrittenExact(exact)) }
        if needsLook > 0 { parts.append(albumsWrittenNeedsLook(needsLook)) }
        if moved > 0 { parts.append(albumsMovedBetweenBuckets(moved)) }
        // English joins with a comma; CJK uses the ideographic comma 「、」.
        let sep: String
        switch language {
        case .en:         sep = ", "
        case .ja, .zhTW:  sep = "、"
        }
        let summary = parts.isEmpty ? albumsNothingNew() : parts.joined(separator: sep)
        switch language {
        case .en:   return "Sorted into albums · \(summary)"
        case .ja:   return "アルバムに仕分け完了 · \(summary)"
        case .zhTW: return "整理進相簿完成 · \(summary)"
        }
    }
    /// Memberships taken OUT of snapsift's own albums because this sort no
    /// longer puts the frame there. Said out loud rather than done quietly: the
    /// user is looking at these albums in Photos.app, and a photo that silently
    /// leaves "Exact Duplicates" is a change to what they were about to act on.
    ///
    /// The wording says "taken out", not "moved": since the albums became
    /// authoritative per sort, most of these frames go to no other album at all
    /// (the old keeper simply stops being a candidate), and the count is per
    /// album left. It also says the photos are still there, because "taken
    /// out" next to a number is exactly the phrase that makes a user of this
    /// app stop breathing.
    private func albumsMovedBetweenBuckets(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) taken out of a Snapsift album \(n == 1 ? "it no longer fits" : "they no longer fit") (the photo\(n == 1 ? " stays" : "s stay") in your library)"
        case .ja:   return "\(n)枚を今の分類に合わなくなった Snapsift アルバムから外しました（写真はライブラリに残ります）"
        case .zhTW: return "有 \(n) 張從不再符合的 Snapsift 相簿移出（照片仍在圖庫裡）"
        }
    }
    private func albumsWrittenBursts(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) burst\(n == 1 ? "" : "s")"
        case .ja:   return "バースト \(n)枚"
        case .zhTW: return "近重複 \(n) 張"
        }
    }
    private func albumsWrittenBlurry(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) blurry"
        case .ja:   return "ブレ \(n)枚"
        case .zhTW: return "模糊 \(n) 張"
        }
    }
    private func albumsWrittenDocs(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) doc\(n == 1 ? "" : "s")"
        case .ja:   return "書類 \(n)枚"
        case .zhTW: return "文件 \(n) 張"
        }
    }
    private func albumsWrittenNeedsLook(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) to confirm"
        case .ja:   return "要確認 \(n)枚"
        case .zhTW: return "請你確認 \(n) 張"
        }
    }
    private func albumsWrittenExact(_ n: Int) -> String {
        switch language {
        case .en:   return "\(n) identical"
        case .ja:   return "完全に同じ \(n)枚"
        case .zhTW: return "完全相同 \(n) 張"
        }
    }
    func albumsNothingNew() -> String {
        switch language {
        case .en:   return "nothing new to add"
        case .ja:   return "新しく追加するものなし"
        case .zhTW: return "沒有新增項目"
        }
    }

    // ── Exact-duplicate badge (Part B) ───────────────────────────────────────

    /// Badge shown on the non-keeper in a confirmed exact-duplicate group.
    /// Distinct from the generic DELETE badge: this one carries an explicit
    /// "safe to remove" message, since these frames are genuinely interchangeable.
    func exactDupeBadge() -> String {
        switch language {
        case .en:   return "Identical"
        case .ja:   return "完全に同じ"
        case .zhTW: return "完全相同"
        }
    }
    /// Tooltip for the exact-dup badge.
    ///
    /// Names the LIMIT of "safe to remove" in the same breath as the claim.
    /// The two frames are byte-identical as pixels; what can still differ is
    /// what the LIBRARY knows about each copy, and snapsift compares only part
    /// of that — albums and captions, because those it can read and prove.
    /// Keywords, people and places are not compared (no public API, and a
    /// guard written from an unverified database schema would fail by making
    /// every exact-dup suggestion quietly vanish). Saying so here is the
    /// difference between a limit and a surprise.
    func tipExactDupe() -> String {
        switch language {
        case .en:   return "Identical — the same image saved twice. Deleting it moves it to Recently Deleted, recoverable for 30 days. Albums and captions are compared; keywords, people and places are not."
        case .ja:   return "完全に同じ — 同じ画像が2回保存されています。削除すると「最近削除した項目」に移動し、30日間は復元できます。比較するのはアルバムとキャプションだけで、キーワード・ピープル・撮影地は比較しません。"
        case .zhTW: return "完全相同 —— 同一張圖存了兩份。刪除後會移到「最近刪除」，30 天內可復原。比對的是相簿與說明；關鍵字、人物、地點不會比對。"
        }
    }
    /// Tooltip for a protected frame that is in an exact-dup group — even here,
    /// protection wins.
    func tipExactDupeProtected() -> String {
        switch language {
        case .en:   return "Identical, but protected (favorite / edited / document) — not deleted unless you cross it out anyway (⇧X)"
        case .ja:   return "完全に同じですが保護対象（お気に入り・編集済み・書類）— ⇧X で外さない限り削除しません"
        case .zhTW: return "完全相同，但受保護（最愛／已編輯／文件）—— 不會被刪，除非你用 ⇧X 劃掉"
        }
    }

    // MARK: - Pre-commit review sheet (Feature 1)

    /// Sheet title — "Move N photos to Recently Deleted?"
    func preCommitTitle(_ n: Int) -> String {
        switch language {
        case .en:   return "Move \(n) photo\(n == 1 ? "" : "s") to Recently Deleted?"
        case .ja:   return "\(n)枚を「最近削除した項目」へ移動しますか？"
        case .zhTW: return "將 \(n) 張照片移到「最近刪除」？"
        }
    }

    /// Sheet subtitle — "≈X MB freed · recoverable for 30 days"
    func preCommitSubtitle(bytes: Int) -> String {
        // The "freed" wording must be per-language — "213 KB freed · 30 天內可復原"
        // is exactly the mixed-language seam this exhaustive switch exists to prevent.
        let size = bytes > 0
            ? ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            : ""
        switch language {
        case .en:   return size.isEmpty ? "recoverable for 30 days" : "\(size) freed · recoverable for 30 days"
        case .ja:   return size.isEmpty ? "30日間は復元可能" : "\(size) 解放 · 30日間は復元可能"
        case .zhTW: return size.isEmpty ? "30 天內可復原" : "可釋放 \(size) · 30 天內可復原"
        }
    }

    /// Label for the keeper section inside each group row.
    func preCommitKept() -> String {
        switch language {
        case .en:   return "Kept"
        case .ja:   return "残す"
        case .zhTW: return "保留"
        }
    }

    /// Label for the removing section inside each group row.
    func preCommitRemoving() -> String {
        switch language {
        case .en:   return "Deleting"
        case .ja:   return "削除"
        case .zhTW: return "刪除"
        }
    }

    /// Confirm button label.
    func preCommitConfirm() -> String {
        switch language {
        case .en:   return "Move to Recently Deleted"
        case .ja:   return "「最近削除した項目」へ移動"
        case .zhTW: return "移到「最近刪除」"
        }
    }

    /// Cancel button label.
    func preCommitCancel() -> String {
        switch language {
        case .en:   return "Cancel"
        case .ja:   return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    /// Protected-frames warning shown in the review sheet in red.
    func preCommitProtectedWarning(_ m: Int) -> String {
        switch language {
        case .en:   return "Includes \(m) protected photo\(m == 1 ? "" : "s") — favorites / edited / documents"
        case .ja:   return "保護対象 \(m)枚を含む — お気に入り・編集済み・書類"
        case .zhTW: return "包含 \(m) 張受保護照片 —— 最愛／已編輯／文件"
        }
    }

    // MARK: - Keeper "why" labels (Feature 2)

    func keeperWhyFavorite() -> String {
        switch language {
        case .en:   return "Kept: favorite ★"
        case .ja:   return "残す：お気に入り ★"
        case .zhTW: return "保留：最愛 ★"
        }
    }
    func keeperWhyRating() -> String {
        switch language {
        case .en:   return "Kept: highest star rating"
        case .ja:   return "残す：評価が最も高い"
        case .zhTW: return "保留：評分最高"
        }
    }
    func keeperWhyQuality() -> String {
        switch language {
        case .en:   return "Kept: best quality"
        case .ja:   return "残す：品質最高"
        case .zhTW: return "保留：品質最佳"
        }
    }
    func keeperWhyOriginalCamera() -> String {
        switch language {
        case .en:   return "Kept: original capture"
        case .ja:   return "残す：元のカメラ撮影"
        case .zhTW: return "保留：原始拍攝"
        }
    }
    func keeperWhySharpness() -> String {
        switch language {
        case .en:   return "Kept: sharpest"
        case .ja:   return "残す：最もシャープ"
        case .zhTW: return "保留：最清晰"
        }
    }
    func keeperWhyFormat() -> String {
        switch language {
        case .en:   return "Kept: best format"
        case .ja:   return "残す：フォーマット優先"
        case .zhTW: return "保留：格式最佳"
        }
    }
    func keeperWhySize() -> String {
        switch language {
        case .en:   return "Kept: largest file"
        case .ja:   return "残す：ファイル最大"
        case .zhTW: return "保留：檔案最大"
        }
    }
    func keeperWhyEarliest() -> String {
        switch language {
        case .en:   return "Kept: earliest"
        case .ja:   return "残す：最も古い"
        case .zhTW: return "保留：最早拍攝"
        }
    }

    // MARK: - No-survivor guard (Feature 3)

    /// Warning shown in the pre-commit sheet when N groups will have no photo left.
    func preCommitNoSurvivorWarning(_ n: Int) -> String {
        switch language {
        case .en:   return "⚠️ \(n) group\(n == 1 ? "" : "s") will have no photo left — the whole group goes to Recently Deleted"
        case .ja:   return "⚠️ \(n)つのグループに写真が残りません — グループ全体が「最近削除した項目」へ"
        case .zhTW: return "⚠️ \(n) 組將不留任何照片 —— 整組都會移到「最近刪除」"
        }
    }

    /// Checkbox label the user must tick before the confirm button enables.
    func preCommitNoSurvivorAcknowledge() -> String {
        switch language {
        case .en:   return "I understand every photo in these groups goes to Recently Deleted (recoverable for 30 days)"
        case .ja:   return "これらのグループの写真がすべて「最近削除した項目」に移動することを理解しました（30日間は復元できます）"
        case .zhTW: return "我了解這幾組的每一張都會移到「最近刪除」（30 天內可復原）"
        }
    }

    // MARK: - History view (Feature 4)

    func historyTitle() -> String {
        switch language {
        case .en:   return "Removed"
        case .ja:   return "削除済み"
        case .zhTW: return "已移除"
        }
    }
    func historyEmpty() -> String {
        switch language {
        case .en:   return "Nothing deleted yet.\nWhat you delete is listed here, with how many days you can still get it back."
        case .ja:   return "まだ何も削除していません。\n削除した写真と、復元できる残り日数がここに表示されます。"
        case .zhTW: return "還沒有刪除過照片。\n刪除之後，這裡會列出還能復原幾天。"
        }
    }
    func historySessionHeader(date: String, count: Int) -> String {
        switch language {
        case .en:   return "\(date) · \(count) photo\(count == 1 ? "" : "s") removed"
        case .ja:   return "\(date) · \(count)枚を削除"
        case .zhTW: return "\(date) · 移除 \(count) 張"
        }
    }
    func historyRecoverable(until: String) -> String {
        switch language {
        case .en:   return "In Recently Deleted — recoverable until \(until)"
        case .ja:   return "「最近削除した項目」に保存中 — \(until) まで復元可能"
        case .zhTW: return "在「最近刪除」中 —— 可在 \(until) 前復原"
        }
    }
    /// The panel's version of the recovery window: how many days are LEFT.
    ///
    /// "recoverable until 16 Oct 2026" makes her do the subtraction, and the
    /// answer to the only question she has ("can I still get them back?") is
    /// the number of days, not a date (ruling: the history panel is demoted to
    /// when / how many / how long left).
    func historyDaysLeft(_ days: Int) -> String {
        switch language {
        case .en:   return days == 1
            ? "Still in Recently Deleted — today is the last day to get them back"
            : "Still in Recently Deleted — \(days) days left to get them back"
        case .ja:   return days == 1
            ? "「最近削除した項目」にあります — 戻せるのは今日までです"
            : "「最近削除した項目」にあります — あと \(days) 日戻せます"
        case .zhTW: return days == 1
            ? "還在「最近刪除」裡 —— 今天是最後一天可以復原"
            : "還在「最近刪除」裡 —— 還有 \(days) 天可以復原"
        }
    }

    /// Label of the history panel's secondary menu (the ⋯ button).
    func historyMoreMenu() -> String {
        switch language {
        case .en:   return "More"
        case .ja:   return "その他"
        case .zhTW: return "更多"
        }
    }

    /// Menu item that reveals the per-photo reasons — off by default, because
    /// the panel's job is "when, how many, how long left", not an audit trail.
    func historyShowReasons() -> String {
        switch language {
        case .en:   return "Show why each one went"
        case .ja:   return "1枚ごとの理由を表示"
        case .zhTW: return "顯示每一張的原因"
        }
    }

    func historyExpired() -> String {
        switch language {
        case .en:   return "Recovery window expired"
        case .ja:   return "復元期限切れ"
        case .zhTW: return "復原期限已過"
        }
    }
    func historyExportLog() -> String {
        switch language {
        case .en:   return "Export Log…"
        case .ja:   return "ログをエクスポート…"
        case .zhTW: return "匯出記錄…"
        }
    }
    func historyExportFilename() -> String {
        switch language {
        case .en:   return "snapsift-deletion-history"
        case .ja:   return "snapsift-削除履歴"
        case .zhTW: return "snapsift-刪除記錄"
        }
    }
    /// Alert title when writing the exported audit log fails (full disk, denied volume).
    func historyExportFailedTitle() -> String {
        switch language {
        case .en:   return "Couldn't save the log"
        case .ja:   return "ログを保存できませんでした"
        case .zhTW: return "無法儲存記錄"
        }
    }
    /// Confirmation shown next to the Export button after a successful write.
    func historyExportSaved() -> String {
        switch language {
        case .en:   return "Log saved"
        case .ja:   return "ログを保存しました"
        case .zhTW: return "記錄已儲存"
        }
    }
    /// Button that opens the Photos app so the user can reach Recently Deleted.
    func historyOpenPhotos() -> String {
        switch language {
        case .en:   return "Open Photos"
        case .ja:   return "写真を開く"
        case .zhTW: return "開啟「照片」"
        }
    }
    func historyClose() -> String {
        switch language {
        case .en:   return "Close"
        case .ja:   return "閉じる"
        case .zhTW: return "關閉"
        }
    }
    func historyKeeperLabel() -> String {
        switch language {
        case .en:   return "Kept:"
        case .ja:   return "残した："
        case .zhTW: return "保留："
        }
    }
    func historyReasonLabel() -> String {
        switch language {
        case .en:   return "reason:"
        case .ja:   return "理由："
        case .zhTW: return "原因："
        }
    }
    /// Human-readable, localized reason a photo was in a deletion batch. This is
    /// the surface where the app's honest attribution shows — app-seeded exact
    /// marks must read differently from the user's own force-removals.
    /// The log's own wording for a deletion. The three reasons the review
    /// surfaces also use FORWARD to `deleteWhy` rather than keeping a second
    /// copy: the history panel is the fourth surface describing one deletion,
    /// and it used to phrase all three differently.
    /// (`.burstNonKeeper` is decode-compat only — never written; see
    /// `DeletionAuditLog.DeletionReason`.)
    func historyReasonName(_ reason: DeletionReason) -> String {
        switch language {
        case .en:
            switch reason {
            case .exactDuplicate:                 return deleteWhy(.exactDuplicate)
            case .userRejected:                   return deleteWhy(.userRejected)
            case .forceIncludedProtectedFavorite: return "you crossed it out anyway (favorite)"
            case .forceIncludedProtectedEdited:   return "you crossed it out anyway (edited)"
            case .forceIncludedProtectedDocument: return "you crossed it out anyway (document)"
            case .forceIncludedProtectedMultiple: return "you crossed it out anyway (protected)"
            case .burstNonKeeper:                 return deleteWhy(.notPicked)
            case .blurry:                         return "blurry"
            }
        case .ja:
            switch reason {
            case .exactDuplicate:                 return deleteWhy(.exactDuplicate)
            case .userRejected:                   return deleteWhy(.userRejected)
            case .forceIncludedProtectedFavorite: return "自分で外した（お気に入り）"
            case .forceIncludedProtectedEdited:   return "自分で外した（編集済み）"
            case .forceIncludedProtectedDocument: return "自分で外した（書類）"
            case .forceIncludedProtectedMultiple: return "自分で外した（保護対象）"
            case .burstNonKeeper:                 return deleteWhy(.notPicked)
            case .blurry:                         return "ブレ"
            }
        case .zhTW:
            switch reason {
            case .exactDuplicate:                 return deleteWhy(.exactDuplicate)
            case .userRejected:                   return deleteWhy(.userRejected)
            case .forceIncludedProtectedFavorite: return "你劃掉的（最愛）"
            case .forceIncludedProtectedEdited:   return "你劃掉的（已編輯）"
            case .forceIncludedProtectedDocument: return "你劃掉的（文件）"
            case .forceIncludedProtectedMultiple: return "你劃掉的（受保護）"
            case .burstNonKeeper:                 return deleteWhy(.notPicked)
            case .blurry:                         return "模糊"
            }
        }
    }
    /// Title line of the exported plain-text deletion log.
    func historyExportTitle() -> String {
        switch language {
        case .en:   return "snapsift Deletion History"
        case .ja:   return "snapsift 削除履歴"
        case .zhTW: return "snapsift 刪除記錄"
        }
    }
    /// Body of the export when there is no history.
    func historyExportEmpty() -> String {
        switch language {
        case .en:   return "No deletion history."
        case .ja:   return "削除履歴はありません。"
        case .zhTW: return "沒有刪除記錄。"
        }
    }
    /// Placeholder for an unresolvable recovery deadline in the export.
    func historyUnknown() -> String {
        switch language {
        case .en:   return "unknown"
        case .ja:   return "不明"
        case .zhTW: return "未知"
        }
    }
    /// Keeper value for a no-survivor group — every frame (keeper included) was
    /// force-rejected, so there is honestly no survivor to name.
    func historyNoSurvivor() -> String {
        switch language {
        case .en:   return "(no survivor)"
        case .ja:   return "（残りなし）"
        case .zhTW: return "（無保留）"
        }
    }

    // MARK: - Pass 2b — save rotation to Photos

    /// Button label for the "Save Rotation" affordance (grid + loupe).
    func saveRotationButton() -> String {
        switch language {
        case .en:   return "Save Rotation"
        case .ja:   return "回転を保存"
        case .zhTW: return "儲存旋轉"
        }
    }

    /// Alert title for the save-rotation confirmation.
    func saveRotationConfirmTitle() -> String {
        switch language {
        case .en:   return "Save Rotation to Photos?"
        case .ja:   return "写真に回転を保存しますか？"
        case .zhTW: return "將旋轉儲存至「照片」？"
        }
    }

    /// Alert body for the save-rotation confirmation — explains reversibility
    /// and warns that saving marks the photo as edited (= becomes protected).
    func saveRotationConfirmBody() -> String {
        switch language {
        case .en:
            return "Saves the rotated view permanently to your Photos library. The original is preserved — you can Revert to Original in Photos anytime.\n\nNote: saving marks this photo as edited, so snapsift will treat it as a protected photo."
        case .ja:
            return "回転した表示を写真ライブラリに永久に保存します。オリジナルは保持されます — 写真アプリでいつでも「オリジナルに戻す」ことができます。\n\n注意：保存するとこの写真は「編集済み」扱いになり、snapsift は保護対象の写真として扱います。"
        case .zhTW:
            return "將旋轉後的樣子永久儲存到你的「照片」圖庫。原圖會保留 —— 你隨時可以在「照片」中選擇「回復原狀」。\n\n注意：儲存後這張照片會被標記為已編輯，snapsift 將把它視為受保護的照片。"
        }
    }

    /// Confirm button label in the save-rotation alert.
    func saveRotationConfirmButton() -> String {
        switch language {
        case .en:   return "Save"
        case .ja:   return "保存"
        case .zhTW: return "儲存"
        }
    }

    /// Cancel button label in the save-rotation alert (reuses global cancel).
    func saveRotationCancelButton() -> String {
        switch language {
        case .en:   return "Cancel"
        case .ja:   return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    /// Success banner shown after a rotation is saved to Photos.
    func saveRotationSuccessBanner() -> String {
        switch language {
        case .en:   return "Rotation saved to Photos · revert anytime in Photos"
        case .ja:   return "写真に回転を保存しました · いつでも元に戻せます"
        case .zhTW: return "旋轉已儲存至「照片」· 可隨時在「照片」中還原"
        }
    }

    /// Alert title when save-rotation fails.
    func saveRotationErrorTitle() -> String {
        switch language {
        case .en:   return "Couldn't save rotation"
        case .ja:   return "回転を保存できませんでした"
        case .zhTW: return "無法儲存旋轉"
        }
    }

    /// Localized body for the save-rotation error alert. Keeps the mixed-language
    /// seam closed: RotationSaveError's own errorDescription is English-only, so
    /// map the case here instead of surfacing err.localizedDescription raw.
    func saveRotationErrorBody(_ error: Error) -> String {
        // guard-let, not `switch optional`: a plain enum switch is exhaustive on
        // every toolchain (the `true`/`false`/`nil` form over an Optional is not,
        // and cost the CI build a compile error), and the compiler still forces a
        // translation for any case added later — the point of this file.
        guard let rotationError = error as? RotationSaveError else {
            return error.localizedDescription
        }
        switch rotationError {
        case .noEditingInput:
            switch language {
            case .en:   return "Couldn't get editing access to this photo. Try again, or check that snapsift has Full Photos access."
            case .ja:   return "この写真の編集アクセスを取得できませんでした。もう一度試すか、snapsift に「フルアクセス」があるか確認してください。"
            case .zhTW: return "無法取得這張照片的編輯權限。請再試一次，或確認 snapsift 已取得「完整取用權限」。"
            }
        case .noSourceImage:
            switch language {
            case .en:   return "Couldn't load the full-size original. The photo may still be downloading from iCloud."
            case .ja:   return "フルサイズのオリジナルを読み込めませんでした。iCloud からまだダウンロード中の可能性があります。"
            case .zhTW: return "無法載入完整原圖，這張照片可能還在從 iCloud 下載。"
            }
        case .renderFailed:
            switch language {
            case .en:   return "Couldn't render the rotated image."
            case .ja:   return "回転した画像を生成できませんでした。"
            case .zhTW: return "無法產生旋轉後的影像。"
            }
        case .photoKitWriteFailed(let underlying):
            switch language {
            case .en:   return "Photos couldn't save the rotation: \(underlying.localizedDescription)"
            case .ja:   return "写真が回転を保存できませんでした：\(underlying.localizedDescription)"
            case .zhTW: return "「照片」無法儲存旋轉：\(underlying.localizedDescription)"
            }
        case .frameAlreadyEdited:
            switch language {
            case .en:   return "This photo already has your own edits. Saving a rotation would flatten them into a new version and \"Revert to Original\" would lose your crop, so snapsift won't do it. Rotate it in Photos instead — the display rotation here stays."
            case .ja:   return "この写真にはすでにご自身の編集があります。回転を保存すると編集が統合され、「オリジナルに戻す」でトリミングまで失われるため、snapsift は保存しません。写真アプリで回転してください — ここでの表示回転はそのまま残ります。"
            case .zhTW: return "這張照片已經有你自己的編輯。儲存旋轉會把那些編輯壓平成新版本，「回復原狀」連裁切也會一起失去，所以 snapsift 不會這麼做。請改在「照片」裡旋轉 —— 這裡的顯示旋轉會保留。"
            }
        case .frameEditStateUnknown:
            // Says what is actually true — "we could not read it" — rather than
            // asserting the photo IS edited. This is the only path in the app
            // that rewrites a photo, so an honest refusal beats a confident one.
            switch language {
            case .en:   return "snapsift can't read whether this photo has your own edits right now (no Full Disk Access, or the Photos library in use couldn't be confirmed). Saving a rotation would flatten any edits it does have, so snapsift won't do it while it can't check. Rotate it in Photos instead — the display rotation here stays."
            case .ja:   return "この写真にご自身の編集があるかどうか、いま snapsift には読み取れません（フルディスクアクセスがない、または使用中の写真ライブラリを確認できませんでした）。編集があった場合は回転の保存で統合されてしまうため、確認できないあいだは保存しません。写真アプリで回転してください — ここでの表示回転はそのまま残ります。"
            case .zhTW: return "snapsift 現在讀不到這張照片有沒有你自己的編輯（沒有「完全取用磁碟」，或無法確認正在使用哪一座「照片」圖庫）。萬一有編輯，儲存旋轉會把它壓平，所以在確認得了之前不會儲存。請改在「照片」裡旋轉 —— 這裡的顯示旋轉會保留。"
            }
        }
    }
    /// Dismiss button for the save-rotation error alert.
    func saveRotationErrorDismiss() -> String {
        switch language {
        case .en:   return "Dismiss"
        case .ja:   return "閉じる"
        case .zhTW: return "關閉"
        }
    }

    /// Tooltip for the Save Rotation button.
    func tipSaveRotation() -> String {
        switch language {
        case .en:   return "Save this display rotation permanently to Photos (⇧⌘R) · reversible via Revert to Original"
        case .ja:   return "この表示回転を写真に永久保存（⇧⌘R）· オリジナルに戻すことで取り消せます"
        case .zhTW: return "將此顯示旋轉永久儲存至「照片」（⇧⌘R）· 可透過「回復原狀」復原"
        }
    }

    // MARK: scan-completion feedback

    /// Banner after a scan that found something. `n` = review sets found.
    func scanDoneBanner(_ n: Int) -> String {
        switch language {
        case .en: return "Scan complete — \(n) group\(n == 1 ? "" : "s") to review"
        case .ja: return "スキャン完了 — 確認するグループは \(n) 件"
        case .zhTW: return "掃描完成：找到 \(n) 組可檢視"
        }
    }
    /// Suffix appended to the scan-complete banner when some videos could not
    /// be verified as Live Photo paired videos (photolibraryd unresponsive)
    /// and were excluded to be safe — the scan must say so rather than
    /// silently narrow its scope.
    func scanPairedVideosSkipped(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) video\(n == 1 ? "" : "s") couldn't be checked for Live Photo pairing, so \(n == 1 ? "it was" : "they were") left out to be safe."
        case .ja: return "Live Photos とペアのビデオかどうか確認できなかった \(n) 本のビデオは、安全のため対象から外しました。"
        case .zhTW: return "有 \(n) 部影片無法確認是否為原況照片的配對影片，為了安全先排除。"
        }
    }
    /// Banner after a scan that found nothing.
    func scanDoneNothing() -> String {
        switch language {
        case .en: return "Scan complete — nothing found. Your library looks clean."
        case .ja: return "スキャン完了 — 見つかりませんでした。ライブラリはきれいです。"
        case .zhTW: return "掃描完成：沒有找到，你的圖庫很乾淨。"
        }
    }
    /// Empty-state hint AFTER a scan ran and found nothing (distinct from the
    /// pre-scan "pick what to look for" hint — the user must be able to tell
    /// "haven't scanned" from "scanned, nothing found").
    func scannedEmptyHint() -> String {
        switch language {
        case .en: return "The last scan found nothing here.\nTry another scan type or source."
        case .ja: return "直前のスキャンでは何も見つかりませんでした。\n別のスキャン種類やソースを試してください。"
        case .zhTW: return "上次掃描沒有找到任何結果。\n可以換一種掃描或換個來源試試。"
        }
    }

    /// Banner after the user cancels an in-flight scan.
    func scanCancelled() -> String {
        switch language {
        case .en: return "Scan cancelled"
        case .ja: return "スキャンをキャンセルしました"
        case .zhTW: return "已取消掃描"
        }
    }
    /// The cancel button shown while a scan is running.
    func cancelScanButton() -> String {
        switch language {
        case .en: return "Cancel"
        case .ja: return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    /// Title of the confirmation shown when a scan would discard pending marks.
    func rescanDiscardTitle() -> String {
        switch language {
        case .en: return "Discard pending marks?"
        case .ja: return "未確定のマークを破棄しますか？"
        case .zhTW: return "要捨棄還沒執行的標記嗎？"
        }
    }
    /// Body — n = user-made marks (app-seeded suggestions are re-derived by the rescan).
    func rescanDiscardBody(_ n: Int) -> String {
        switch language {
        case .en: return "A new scan clears the \(n) mark\(n == 1 ? "" : "s") you haven't acted on yet. Your photos aren't touched, but the marks can't be brought back."
        case .ja: return "新しいスキャンを始めると、まだ実行していない \(n) 件のマークが消えます。写真には影響しませんが、マークは元に戻せません。"
        case .zhTW: return "重新掃描會清掉你還沒執行的 \(n) 個標記。照片本身不受影響，但標記找不回來。"
        }
    }
    /// Destructive confirm button of the rescan dialog.
    func rescanDiscardConfirm() -> String {
        switch language {
        case .en: return "Discard and Scan"
        case .ja: return "破棄してスキャン"
        case .zhTW: return "捨棄並掃描"
        }
    }
    /// Cancel button of the rescan dialog.
    func rescanDiscardCancel() -> String {
        switch language {
        case .en: return "Cancel"
        case .ja: return "キャンセル"
        case .zhTW: return "取消"
        }
    }

    // MARK: snapshot restore

    /// Banner when the last scan was restored from disk on launch.
    func snapshotRestored(_ n: Int) -> String {
        switch language {
        case .en: return "Restored your last scan — \(n) group\(n == 1 ? "" : "s"), decisions included"
        case .ja: return "前回のスキャンを復元しました — \(n) グループ（判定も含む）"
        case .zhTW: return "已還原上次掃描：\(n) 組（含你的標記）"
        }
    }
    /// Same, but the library changed since the snapshot was taken — the app's own
    /// suggestions were cleared, so say so rather than a vague "consider rescanning".
    func snapshotRestoredStale() -> String {
        switch language {
        case .en: return "Restored your last scan — the library changed since, so app suggestions were cleared. Rescan to re-verify."
        case .ja: return "前回のスキャンを復元しました — その後ライブラリが変わったため、アプリの提案は解除しました。再スキャンで確認し直せます。"
        case .zhTW: return "已還原上次掃描：圖庫在那之後有變動，因此已清除 App 的建議。重新掃描即可重新驗證。"
        }
    }

    /// Persistent inline bar shown when a stale-token restore dropped N app-seeded
    /// suggestions — a launch banner fades before the user (who may have relaunched
    /// in the background) looks, so this stands until they rescan or dismiss it.
    func staleRestoreBar(_ n: Int) -> String {
        switch language {
        case .en: return "Library changed since your last scan — \(n) duplicate suggestions cleared. Rescan to re-verify."
        case .ja: return "前回のスキャン後にライブラリが変わりました — 重複の提案 \(n) 件を解除しました。再スキャンで確認し直せます。"
        case .zhTW: return "上次掃描後圖庫有變動：已清除 \(n) 項重複建議。重新掃描即可重新驗證。"
        }
    }
    /// Rescan button in the stale-restore bar.
    func staleRestoreRescan() -> String {
        switch language {
        case .en: return "Rescan"
        case .ja: return "再スキャン"
        case .zhTW: return "重新掃描"
        }
    }
    /// Accessibility label for the stale-restore bar's dismiss (×) button.
    func staleRestoreDismiss() -> String {
        switch language {
        case .en: return "Dismiss"
        case .ja: return "閉じる"
        case .zhTW: return "關閉"
        }
    }

    /// Banner when a snapshot write failed (disk full is the target user's normal
    /// state) — review decisions live only in that file, so warn before they quit.
    func snapshotSaveFailed() -> String {
        switch language {
        case .en: return "Couldn't save your review progress (disk full?) — free up space before quitting or your decisions won't survive relaunch."
        case .ja: return "レビューの進行状況を保存できませんでした（ディスクの空き容量不足？）— 終了する前に空き容量を確保しないと、判定が次回起動時に失われます。"
        case .zhTW: return "無法儲存你的檢視進度（磁碟空間不足？）—— 結束前請先釋放空間，否則你的判斷不會保留到下次開啟。"
        }
    }
    /// Banner when a saved session file existed but couldn't be read (corrupt
    /// file or an old schema) — must never pass silently as a fresh start.
    func snapshotUnreadable() -> String {
        switch language {
        case .en: return "Couldn't read your last scan's saved file — starting fresh. The unreadable file was kept next to it as last-scan.unreadable.json."
        case .ja: return "前回のスキャンの保存ファイルを読み込めなかったため、新規に開始します。読み込めなかったファイルは last-scan.unreadable.json として同じ場所に残してあります。"
        case .zhTW: return "無法讀取你上次掃描的儲存檔，已重新開始。無法讀取的檔案保留在原位，名為 last-scan.unreadable.json。"
        }
    }
    /// Appended to the delete-completion banner when the audit line couldn't be
    /// written — the delete stands but its accountability record is missing.
    func commitAuditFailed() -> String {
        switch language {
        case .en: return "couldn't add this to your history (disk full?)"
        case .ja: return "履歴に記録できませんでした（ディスクの空き容量不足？）"
        case .zhTW: return "但沒能寫進刪除記錄（磁碟空間不足？）"
        }
    }

    // MARK: album-write failure (persistent, like delete failure)

    func albumsWriteFailedTitle() -> String {
        switch language {
        case .en: return "Couldn't sort into albums"
        case .ja: return "アルバムへの整理に失敗しました"
        case .zhTW: return "無法整理進相簿"
        }
    }

    // MARK: Full Disk Access visibility

    /// Shown in the status bar when the quality/size sidecar wasn't readable, so
    /// the missing "X MB freed" estimate is explained instead of silently absent.
    func fdaHint() -> String {
        switch language {
        case .en: return "Want to know how much space this frees? Turn on Full Disk Access"
        case .ja: return "どれだけ空くか知りたいときは「フルディスクアクセス」を許可"
        case .zhTW: return "想知道能省下多少空間？可以開啟「完全取用磁碟」"
        }
    }
    func fdaHintHelp() -> String {
        switch language {
        case .en: return "Turn it on and snapsift can tell you how much space you would free, and use your photo library's own quality scores to pick the best shot. It reads two things only — how big each photo file is, and those scores — and touches no other file. Scans work without it; only the space figure is missing. Click to open System Settings."
        case .ja: return "許可すると、どれだけ空くかを表示でき、写真ライブラリ自身の品質スコアでベストの1枚を選べます。読み取るのは写真ファイルのサイズとそのスコアだけで、ほかのファイルには触れません。許可しなくてもスキャンはできます。表示されないのは空き容量だけです。クリックでシステム設定を開きます。"
        case .zhTW: return "開啟之後，snapsift 才能告訴你能省下多少空間，也才能用圖庫自己的品質分數挑出最好的一張。它只讀兩樣東西：每張照片檔案多大，以及那些分數，不會碰其他檔案。沒開也能掃描，少的只是那個空間數字。按一下開啟「系統設定」。"
        }
    }

    // MARK: loupe HUD status words

    func loupeKeeper() -> String {
        switch language {
        case .en: return "★ keeping"
        case .ja: return "★ 残す"
        case .zhTW: return "★ 保留"
        }
    }
    func loupeReject() -> String {
        switch language {
        case .en: return "✕ crossed out"
        case .ja: return "✕ 外す"
        case .zhTW: return "✕ 劃掉"
        }
    }
    func loupeFav() -> String {
        switch language {
        case .en: return "★ fav"
        case .ja: return "★ お気に入り"
        case .zhTW: return "★ 最愛"
        }
    }
    func loupeEdited() -> String {
        switch language {
        case .en: return "✎ edited"
        case .ja: return "✎ 編集済み"
        case .zhTW: return "✎ 已編輯"
        }
    }
    func loupeDoc() -> String {
        switch language {
        case .en: return "doc"
        case .ja: return "書類"
        case .zhTW: return "文件"
        }
    }
    func loupeNoDecision() -> String {
        switch language {
        case .en: return "no decision"
        case .ja: return "未判定"
        case .zhTW: return "尚未決定"
        }
    }

    // MARK: history sheet

    /// "… and N more" truncation line in the deletion-history sheet.
    func historyMore(_ n: Int) -> String {
        switch language {
        case .en: return "… and \(n) more (export to see all)"
        case .ja: return "… ほか \(n) 件（すべて見るには書き出し）"
        case .zhTW: return "…還有 \(n) 筆（匯出可看全部）"
        }
    }

    // MARK: deleting lock

    /// Full-window overlay while the PhotoKit delete (and its system
    /// confirmation) is in flight — input is locked so a stray keypress can't
    /// mutate the review state mid-delete.
    func deletingOverlay() -> String {
        switch language {
        case .en: return "Moving your photos to Recently Deleted — you can get them back for 30 days. If Photos asks you to confirm, allow it and this carries on."
        case .ja: return "写真を「最近削除した項目」に移動しています。30日以内なら元に戻せます。「写真」の確認画面が出たら、許可すると続きます。"
        case .zhTW: return "正在把照片移到「最近刪除」，30 天內都可以復原。如果「照片」跳出確認框，按一下允許就會繼續。"
        }
    }

    /// Count-aware variant: a large commit can hold the window for minutes, so the
    /// overlay names how many photos and sets the expectation up front.
    func deletingOverlay(_ count: Int) -> String {
        switch language {
        case .en: return "Moving \(count) photo\(count == 1 ? "" : "s") to Recently Deleted — you can get them back for 30 days. With this many it takes a moment. If Photos asks you to confirm, allow it and this carries on."
        case .ja: return "\(count) 枚を「最近削除した項目」に移動しています。30日以内なら元に戻せます。枚数が多いので少し時間がかかります。「写真」の確認画面が出たら、許可すると続きます。"
        case .zhTW: return "正在把 \(count) 張照片移到「最近刪除」，30 天內都可以復原。張數多時會需要一點時間。如果「照片」跳出確認框，按一下允許就會繼續。"
        }
    }

    /// Per-group row header in the pre-commit sheet when the whole group is
    /// being removed and no keeper survives.
    func preCommitNoSurvivorRow() -> String {
        switch language {
        case .en: return "Whole group goes to Recently Deleted — no photo kept"
        case .ja: return "グループ全体を「最近削除した項目」へ — 残る写真はありません"
        case .zhTW: return "整組都會移到「最近刪除」：沒有任何一張會留下"
        }
    }

    // MARK: - Protection-degradation surfaces (never silent)

    /// Persistent bar after a commit withdrew whole groups because the photo
    /// they promised to keep no longer exists.
    func commitKeeperMissing(_ n: Int) -> String {
        switch language {
        case .en: return "held \(n) group\(n == 1 ? "" : "s") — the photo they would keep is gone from your library; scan again to choose another one to keep"
        case .ja: return "\(n)グループを保留 — 残すはずの写真がライブラリにありません。もう一度スキャンすると、残す1枚を選び直します"
        case .zhTW: return "有 \(n) 組暫緩 —— 原本要留下的那張已不在圖庫中，請重新掃描以重選要保留的照片"
        }
    }

    /// Groups withheld because EVERY frame they would have left behind is gone
    /// from the library — committing would have left zero copies of the image.
    func commitNoSurvivorLeft(_ n: Int) -> String {
        switch language {
        case .en: return "held \(n) group\(n == 1 ? "" : "s") — the photo\(n == 1 ? "" : "s") they would have left behind\(n == 1 ? " is" : " are") gone from your library, so deleting the rest would have left no copy at all"
        case .ja: return "\(n)グループを保留 — 残るはずだった写真がライブラリにないため、他を削除すると1枚も残らなくなります"
        case .zhTW: return "有 \(n) 組暫緩 —— 原本會留下的那張已不在圖庫中，再刪其餘的就一張都不剩了"
        }
    }

    /// The commit was blocked by another library write in flight.
    func commitBusy() -> String {
        switch language {
        case .en: return "Nothing was deleted — another change to your library is still being saved. Wait for it to finish and try again."
        case .ja: return "削除は行われていません — ライブラリへの別の変更がまだ保存中です。完了してからもう一度お試しください。"
        case .zhTW: return "沒有刪除任何東西 —— 圖庫的另一項變更還在儲存。請等它結束後再試一次。"
        }
    }

    /// Standing notice: some frames' edit state could not be read, so they are
    /// protected rather than assumed unedited.
    func protectionDegraded(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) photo\(n == 1 ? "'s" : "s'") edit state couldn't be read — protected until it can be verified"
        case .ja: return "\(n)枚の編集状態を読み取れませんでした — 確認できるまで保護されます"
        case .zhTW: return "有 \(n) 張的編輯狀態讀不到 —— 在能確認之前一律受保護"
        }
    }

    /// Standing notice: the sidecar we can read is not provably the library
    /// Photos is serving, so edit protection falls back / degrades.
    /// Why the library the sidecar reads could not be confirmed. Four different
    /// findings, four different sentences: "we could not check" and "the file we
    /// read is frozen" are not the same news, and a banner that states the
    /// second when only the first is true invents a fact about someone's
    /// library. All four end the same way, because the consequence is the same.
    func libraryUnverified(_ reason: UnverifiedReason) -> String {
        let tail: String
        switch language {
        case .en: tail = " snapsift protects anything it can't check and won't pre-mark."
        case .ja: tail = " snapsift は確認できないものをすべて保護し、事前マークも行いません。"
        case .zhTW: tail = " snapsift 會保護所有無法檢查的照片，也不會預先標記。"
        }
        switch reason {
        case .pathUnknown:
            switch language {
            case .en: return "Can't confirm which Photos library this Mac is using, so edits can't be verified from it —" + tail
            case .ja: return "この Mac が使用している写真ライブラリを特定できないため、編集状態をそこから確認できません —" + tail
            case .zhTW: return "無法確認這台 Mac 正在使用哪一座「照片」圖庫，因此無法從中確認編輯狀態 ——" + tail
            }
        case .pathMismatch:
            switch language {
            case .en: return "The Photos library in use isn't available right now (an external disk, or it moved), so snapsift is reading an older copy for ranking only — edits can't be verified from it." + tail
            case .ja: return "使用中の写真ライブラリに今アクセスできないため（外部ディスク、または移動された可能性）、snapsift は並べ替え用に古いコピーだけを読んでいます — 編集状態はそこからは確認できません。" + tail
            case .zhTW: return "現在讀不到正在使用的那座「照片」圖庫（可能在外接磁碟，或已被移動），snapsift 只拿一份較舊的副本來排序 —— 編輯狀態無法從中確認。" + tail
            }
        case .staleContents:
            switch language {
            case .en: return "The Photos library file snapsift can read is missing photos Photos itself can see, so it's an old copy, not the live library — edits can't be verified from it." + tail
            case .ja: return "snapsift が読める写真ライブラリのファイルには、写真アプリ側にある写真が入っていません。つまり古いコピーであり、現在のライブラリではありません — 編集状態はそこからは確認できません。" + tail
            case .zhTW: return "snapsift 讀得到的那個「照片」圖庫檔案裡，少了「照片」App 看得到的照片，所以那是一份舊副本、不是正在用的圖庫 —— 編輯狀態無法從中確認。" + tail
            }
        case .probeUnavailable:
            switch language {
            case .en: return "Can't check the Photos library right now (it's busy, or unreadable), so snapsift can't confirm the edit states it reads are current." + tail
            case .ja: return "いま写真ライブラリを確認できません（使用中か、読み取れません）。読み取った編集状態が最新かどうか確認できません。" + tail
            case .zhTW: return "現在無法檢查「照片」圖庫（正在忙，或讀不到），因此無法確認讀到的編輯狀態是不是最新的。" + tail
            }
        }
    }

    /// Exact duplicates NOT pre-marked because the copy carries album
    /// membership / a caption the keeper doesn't (or that couldn't be read).
    func uniqueMetadataWithheld(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) identical copy\(n == 1 ? "" : "s") left unmarked — that copy is in an album, or carries a caption, that the one we'd keep doesn't"
        case .ja: return "\(n)枚の完全に同じ写真はマークしていません — そのコピーは、残す1枚にはないアルバムやキャプションを持っています"
        case .zhTW: return "有 \(n) 張完全相同沒有預先標記 —— 那一份帶有保留照片所沒有的相簿或說明"
        }
    }

    /// Standing notice: N frames/videos this review set could not classify at
    /// all (edit state unreadable, document eval ran blind, or a video's Live
    /// Photo pairing undetermined). Never delete candidates. Takes the ACTUAL
    /// localized album title as a parameter so the notice can never drift out
    /// of sync with `AlbumWriter`'s naming.
    func unverifiableInAlbum(_ n: Int, album: String) -> String {
        switch language {
        case .en: return "\(n) photo\(n == 1 ? "" : "s") couldn't be classified. Sort into albums to collect \(n == 1 ? "it" : "them") in “\(album)” — you decide there."
        case .ja: return "\(n)枚を分類できませんでした。「アルバムに仕分け」で「\(album)」に集めます — そこで判断してください。"
        case .zhTW: return "有 \(n) 張無法判定。用「整理進相簿」收進「\(album)」，交給你決定。"
        }
    }

    /// Per-frame badge in the pre-commit sheet.
    func preCommitUniqueMetadata() -> String {
        switch language {
        case .en: return "carries albums or a caption the kept photo doesn't"
        case .ja: return "残す写真にないアルバム／キャプションを持っています"
        case .zhTW: return "帶有保留照片所沒有的相簿或說明"
        }
    }

    /// Deletion history repaired from an interrupted commit's journal.
    func journalRecovered(_ n: Int) -> String {
        switch language {
        case .en: return "Added \(n) deletion\(n == 1 ? "" : "s") from an interrupted session to your history — they are in Recently Deleted."
        case .ja: return "中断されたセッションの削除\(n)件を履歴に追加しました — 「最近削除した項目」にあります。"
        case .zhTW: return "已把上次中斷的工作階段中的 \(n) 筆刪除補進刪除記錄 —— 它們在「最近刪除」裡。"
        }
    }

    /// Marks lost on restore because the photo no longer exists.
    func vanishedMarks(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) marked photo\(n == 1 ? "" : "s") no longer exist\(n == 1 ? "s" : "") — deleted outside snapsift since the scan"
        case .ja: return "マークしていた\(n)枚がもう存在しません — スキャン後に snapsift 以外で削除されています"
        case .zhTW: return "有 \(n) 張標記過的照片已不存在 —— 掃描後被 snapsift 以外的方式刪掉了"
        }
    }

    /// ⇧K pressed a second time on the frame it just kept: the group is back
    /// exactly as it was before the first press.
    func keepOnlyUndone() -> String {
        switch language {
        // No key name: the same banner answers the context-menu "Keep only
        // this one" chosen with a mouse.
        case .en:   return "Put back as it was"
        case .ja:   return "元の状態に戻しました"
        case .zhTW: return "已還原成原本的樣子"
        }
    }

    /// A bulk "delete every frame" left some frames out because they could not
    /// be classified — the button promised protected photos stay safe.
    func bulkRejectWithheld(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) photo\(n == 1 ? "" : "s") couldn't be classified and stayed unmarked"
        case .ja: return "\(n)枚は分類できなかったため、マークしていません"
        case .zhTW: return "有 \(n) 張無法判定，沒有列入標記"
        }
    }

    /// Header warning in the pre-commit sheet: N groups are shown but withheld.
    func preCommitWithdrawnWarning(_ n: Int) -> String {
        switch language {
        case .en: return "\(n) group\(n == 1 ? " is" : "s are") not being deleted: the photo\(n == 1 ? "" : "s") they would leave behind no longer exist\(n == 1 ? "s" : "") in your library."
        case .ja: return "\(n)グループは削除しません：残すはずの写真がライブラリにもう存在しません。"
        case .zhTW: return "有 \(n) 組不會刪除：原本會留下的那張照片已不在你的圖庫中。"
        }
    }

    /// Per-row label for a withdrawn group. The two reasons are different news:
    /// "the one we named is gone" vs "nothing at all would be left".
    func preCommitWithdrawnRow(_ reason: GroupWithdrawal) -> String {
        switch reason {
        case .keeperMissing:
            switch language {
            case .en: return "Skipped — the one to keep isn't there any more, so nothing here is deleted"
            case .ja: return "スキップ — 残すはずの1枚がもうありません。このグループは削除しません"
            case .zhTW: return "略過 —— 要留下的那張已經不在了，這組不會刪"
            }
        case .noSurvivorLeft:
            switch language {
            case .en: return "Skipped — this group would have nothing left at all"
            case .ja: return "スキップ — このグループに1枚も残らなくなります"
            case .zhTW: return "略過 —— 這組會一張都不剩"
            }
        }
    }

    // MARK: similar-set naming

    /// Fallback name when no Vision tag resolves for a similar-set bucket.
    func setFallbackName() -> String {
        switch language {
        case .en: return "Set"
        case .ja: return "セット"
        case .zhTW: return "組合"
        }
    }
}
