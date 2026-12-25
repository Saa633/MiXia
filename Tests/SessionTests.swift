import AppKit

@main struct SessionTests {
    @MainActor static func main() async throws {
        let board = NSPasteboard.withUniqueName()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: folder) }
        _ = NSApplication.shared
        let session = Session(file: folder.appendingPathComponent("test.mixia"), board: board)
        let master = "demo-only-long-master"
        await session.unlock(master: master, confirm: "mismatch")
        precondition(session.vault == nil && session.needsSetup)
        await session.unlock(master: master, confirm: master)
        precondition(session.categoryCounts.isEmpty && session.categories == Account.categories)
        let account = Account(name: "中文", identifier: "hello", secret: "demo pass ", category: "自定义")
        try session.save(account)
        session.filter = .category("自定义")
        session.query = "中文 HELLO"
        precondition(session.visibleItems.count == 1)
        session.toggleReveal(account.id)
        precondition(session.revealed == account.id)
        session.expire(now: Date().addingTimeInterval(16))
        precondition(session.revealed == nil)
        session.copy(account, .identifier)
        precondition(board.string(forType: .string) == account.identifier)
        session.copy(account, .secret)
        precondition(board.string(forType: .string) == account.secret)
        precondition(board.types?.contains(.init("org.nspasteboard.ConcealedType")) == true)
        board.clearContents()
        board.setString("other text", forType: .string)
        session.clipboard.clear()
        precondition(board.string(forType: .string) == "other text")
        precondition(session.clipboard.put("example", seconds: 0.05))
        try await Task.sleep(for: .milliseconds(250))
        precondition(board.string(forType: .string) == nil)
        session.add()
        session.copy(account, .secret)
        session.expire(now: Date().addingTimeInterval(301))
        precondition(session.vault == nil && session.editor == nil && session.query.isEmpty)
        precondition(board.string(forType: .string) == nil)
        await session.unlock(master: master, confirm: "")
        precondition(session.items.first?.secret == account.secret)
        session.filter = .apiKeys
        session.add(.apiKey)
        guard case .account(var key, true) = session.editor else { fatalError("API key editor not opened") }
        precondition(key.isKey && key.category == "开发" && key.identifier.isEmpty)
        key.name = "示例平台"
        key.identifier = "后台测试"
        key.website = "https://api.example.invalid/v1"
        key.secret = String(repeating: "dummy-only+_/-=", count: 40)
        try session.save(key)
        session.editor = nil
        session.query = "后台 EXAMPLE"
        precondition(session.visibleItems.map(\.id) == [key.id])
        session.query = "dummy-only"
        precondition(session.visibleItems.isEmpty)
        precondition(session.categoryCounts == ["开发": 1, "自定义": 1])
        precondition(session.categoryCounts["工作", default: 0] == 0)
        session.query = ""
        session.copy(key, .secret)
        precondition(session.revealed == nil && board.string(forType: .string) == key.secret)
        precondition(session.message?.contains("API 密钥") == true)
        session.copy(key, .endpoint)
        precondition(board.string(forType: .string) == key.website)
        session.toggleReveal(key.id)
        session.expire(now: Date().addingTimeInterval(16))
        precondition(session.revealed == nil)
        session.favorite(key)
        session.filter = .favorites
        precondition(session.visibleItems.first?.isKey == true)
        precondition(session.categoryCounts == ["开发": 1, "自定义": 1])
        session.filter = .logins
        precondition(session.visibleItems.map(\.id) == [account.id])
        session.filter = .all
        precondition(session.visibleItems.count == 2)
        var moved = session.items.first(where: { $0.id == key.id })!
        moved.category = account.category
        try session.save(moved)
        precondition(session.categoryCounts == ["自定义": 2])
        precondition(session.categoryCounts["开发", default: 0] == 0)
        session.delete(key.id)
        precondition(session.categoryCounts == ["自定义": 1])
        print("PASS: category totals for empty, mixed and custom categories, search, favorites, reassignment and deletion")
        session.copy(key, .secret)
        precondition(board.string(forType: .string) == nil)
        print("PASS: API key creation, search scope, clipboard, reveal timeout, favorites and deletion")
        let beforePreferences = try Data(contentsOf: session.file)
        session.skin = .violet
        session.lockMinutes = 1
        session.revealSeconds = 5
        session.toggleReveal(account.id)
        session.expire(now: Date().addingTimeInterval(2.1))
        precondition(session.secondsLeft == 3 && session.revealed == account.id)
        session.expire(now: Date().addingTimeInterval(5.1))
        precondition(session.revealed == nil)
        session.editor = .security
        session.expire(now: Date().addingTimeInterval(61))
        precondition(session.vault == nil && session.editor == nil)
        let afterPreferences = try Data(contentsOf: session.file)
        precondition(beforePreferences == afterPreferences)
        for _ in 1...5 { await session.unlock(master: "bad", confirm: "") }
        precondition(session.vault == nil && session.waitSeconds == 5)
        await session.unlock(master: master, confirm: "")
        precondition(session.vault == nil)
        session.expire(now: Date().addingTimeInterval(6))
        await session.unlock(master: master, confirm: "")
        precondition(session.waitSeconds == 0 && session.vault != nil)
        session.lockMinutes = 0
        session.expire(now: Date().addingTimeInterval(999))
        precondition(session.vault != nil)
        session.copy(account, .secret)
        precondition(session.copied?.field == .secret)
        try await Task.sleep(for:.milliseconds(1400))
        precondition(session.copied == nil && board.string(forType:.string) == account.secret)
        print("PASS: skin and settings leave vault untouched, 5-second reveal, idle lock, retry delay, 1.2-second copy feedback")
        session.delete(account.id)
        precondition(session.items.isEmpty)
        precondition(session.categoryCounts.isEmpty && !session.categories.contains("自定义"))
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let demo = scratch.appendingPathComponent("Demo.mixia")
        var example = try Vault.create(at: demo, master: master)
        let target = folder.appendingPathComponent("real.mixia")
        let trial = Trial(folder: folder)
        try scratch.lastPathComponent.write(to: folder.appendingPathComponent(".trial-id"), atomically: true, encoding: .utf8)
        try trial.snapshot()
        try example.upsert(account)
        let imported = Session(file: target, board: board)
        await imported.unlock(master: master, confirm: "", restoring: trial.backup)
        precondition(imported.items == example.items)
        print("PASS: latest saved trial data is used on import")
        print("PASS: private pasteboard, timer, later copy preserved, reveal, search, auto-lock, reopen")
    }
}
