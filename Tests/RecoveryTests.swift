import AppKit

@main struct RecoveryTests {
    @MainActor static func main() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: folder) }
        _ = NSApplication.shared
        let trial = Trial(folder: folder)
        let file = folder.appendingPathComponent("Accounts.mixia")
        let master = "fictional-test-vault"
        var earlier = try Vault.create(at: trial.backup, master: master)
        for n in 1...3 {
            try earlier.upsert(Account(name: "服务 \(n)", identifier: "demo-\(n)", secret: "fake-\(n)"))
        }
        var current = try Vault.restore(from: trial.backup, to: file, master: master)
        let initial = try current.reviewTrial(at: trial.backup)
        precondition(initial.rows.isEmpty)
        trial.markReviewed(initial)
        precondition(!trial.needsReview)
        for n in 4...12 {
            try earlier.upsert(Account(name: "服务 \(n)", identifier: "demo-\(n)", secret: "fake-\(n)", note: "备注", favorite: n % 2 == 0))
        }
        precondition(trial.needsReview)
        let before = try Data(contentsOf: file)
        let expected = earlier.items
        let session = Session(file: file, board: board)
        await session.unlock(master: "invalid", confirm: "")
        precondition(session.editor == nil && session.vault == nil)
        await session.unlock(master: master, confirm: "")
        guard case .recovery(let automatic) = session.editor else { fatalError("No automatic review") }
        precondition(automatic.existing == 3 && automatic.sourceCount == 12 && automatic.missing.count == 9)
        session.lock()
        precondition(session.vault == nil && session.editor == nil)
        await session.unlock(master: master, confirm: "")
        guard case .recovery(let review) = session.editor else { fatalError("No second review") }
        let previewOnly = try Data(contentsOf: file)
        precondition(before == previewOnly && trial.needsReview)
        try session.recoverTrial(review, selected: review.missing)
        precondition(session.items == expected && session.editor == nil && !trial.needsReview)
        let saved = try Vault.open(at: file, master: master)
        precondition(saved.items == expected)
        let original = try Vault.open(at: trial.backup, master: master)
        precondition(original.items == expected)
        let snapshots = try FileManager.default.contentsOfDirectory(at: folder.appendingPathComponent("合并前备份"), includingPropertiesForKeys: nil)
        let rollback = try Data(contentsOf: snapshots[0])
        precondition(rollback == before)
        session.lock()
        await session.unlock(master: master, confirm: "")
        precondition(session.editor == nil && session.items.count == 12)
        session.reviewTrial()
        precondition(session.editor == nil && session.items.count == 12)
        print("PASS: 3 official + 9 later trial entries, preview-only, lock, backup, merge, reopen, no duplicates")
        let other = folder.appendingPathComponent("other.mixia")
        current = try Vault.restore(from: snapshots[0], to: other, master: master)
        var edited = current.items[1]
        edited.secret = "changed-in-official"
        try current.upsert(edited)
        let key = Account(kind: .apiKey, name: "API", secret: "fictional-only")
        try current.upsert(key)
        let changes = try current.reviewTrial(at: trial.backup)
        precondition(changes.rows.count == 10 && changes.missing.count == 9)
        let partial: Set<UUID> = [edited.id, expected[5].id]
        try current.recoverTrial(at: trial.backup, review: changes, selected: partial)
        precondition(current.items.count == 6 && current.items[1].secret == edited.secret && current.items[3].secret == key.secret)
        let next = try current.reviewTrial(at: trial.backup)
        precondition(next.rows.count == 8 && next.missing.count == 8)
        let stale = try Vault.open(at: other, master: master)
        try current.upsert(Account(name: "新记录", identifier: "new", secret: "demo"))
        var old = stale
        do { try old.recoverTrial(at: trial.backup, review: next, selected: next.missing); fatalError() }
        catch VaultError.trialChanged {}
        let last = try current.reviewTrial(at: trial.backup)
        try earlier.upsert(Account(name: "试用记录", identifier: "new", secret: "demo"))
        do { try current.recoverTrial(at: trial.backup, review: last, selected: last.missing); fatalError() }
        catch VaultError.trialChanged {}
        let unrelated = folder.appendingPathComponent("unrelated.mixia")
        _ = try Vault.create(at: unrelated, master: master)
        do { _ = try current.reviewTrial(at: unrelated); fatalError() }
        catch VaultError.unrelatedTrial {}
        var broken = try Data(contentsOf: trial.backup)
        broken[broken.count - 1] ^= 1
        try broken.write(to: trial.backup)
        do { _ = try current.reviewTrial(at: trial.backup); fatalError() }
        catch VaultError.wrongPassword {}
        let untouched = try Vault.open(at: other, master: master)
        precondition(untouched.items == current.items && untouched.items.count == 7)
        print("PASS: conflicting edits, partial restore, existing API keys, concurrent writes, mismatched or damaged source")
    }
}
