import AppKit

@main struct ModelTests {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Accounts.mixia")
        // Created by 1.1.1 with fictional data, before model fields existed.
        let encoded = try Data(contentsOf: URL(fileURLWithPath: "Tests/Fixtures/v111-mixed.b64"))
        let bytes = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters)!
        try bytes.write(to: file)
        let master = "fixture-mixed-1.1.1"
        let session = Session(file: file, board: board)
        await session.unlock(master: master, confirm: "")
        let initial = session.items
        precondition(initial.count == 3 && initial.allSatisfy { $0.model == nil })
        precondition(initial[0].secret == "fictional password " && initial[0].favorite)
        precondition(initial[1].isKey && initial[1].identifier == "旧项目 · 开发" && initial[1].secret == " fake legacy key ")
        precondition(initial[2].isKey && initial[2].name == "非模型服务" && initial[2].website.isEmpty)
        session.filter = .apiKeys
        precondition(session.visibleItems.count == 2)
        let afterOpen = try Data(contentsOf: file)
        precondition(afterOpen == bytes)
        var item = initial[1]
        let alternative = item.selectRoute(provider: "DeepSeek", format: Provider.API.messages.rawValue)
        precondition(alternative == "https://api.deepseek.com/anthropic" && item.website == initial[1].website)
        item.settings.add("demo-turbo, demo-light-1， demo-turbo  a/b\n")
        item.settings.prefer("demo-light-1")
        precondition(item.settings.models == ["demo-light-1", "demo-turbo", "a/b"])
        item.settings.environment = "验收"
        item.settings.project = "笔记助手"
        try session.save(item)
        session.query = "deepseek 旧项目 /custom demo-turBO 笔记 验收 messages"
        precondition(session.visibleItems.map(\.id) == [item.id])
        for privateText in ["legacy key", "旧备注"] {
            session.query = privateText
            precondition(session.visibleItems.isEmpty)
        }
        session.query = ""
        session.copy(item, .model("a/b"))
        precondition(board.string(forType: .string) == "a/b")
        session.copy(item, .model("missing"))
        precondition(board.string(forType: .string) == "a/b")
        session.copy(item, .endpoint)
        precondition(board.string(forType: .string) == initial[1].website)
        session.copy(item, .secret)
        precondition(board.string(forType: .string) == initial[1].secret && session.revealed == nil)
        var draft = item
        draft.secret = "different draft"
        session.editor = .account(item, new: false)
        session.copyDraft(draft, .secret)
        precondition(board.string(forType: .string) == draft.secret)
        session.lock()
        session.copyDraft(draft, .secret)
        precondition(board.string(forType: .string) == nil && session.copied == nil)
        await session.unlock(master: master, confirm: "")
        var expected = initial
        item.modified = session.items[1].modified
        expected[1] = item
        precondition(session.items == expected)
        session.favorite(initial[2])
        precondition(session.items[1] == item && session.items[0] == initial[0])
        precondition(session.items[2].favorite && session.items[2].secret == initial[2].secret)
        let backup = try session.vault!.backup(in: folder)
        let restored = try Vault.restore(from: backup, to: folder.appendingPathComponent("copy.mixia"), master: master)
        precondition(restored.items == session.items)
        let saved = try Data(contentsOf: file)
        for word in ["demo-light-1", "验收", "笔记助手", "Anthropic Messages", item.secret] {
            precondition(saved.range(of: Data(word.utf8)) == nil)
        }
        var fresh = Account(kind: .apiKey)
        let suggestion = fresh.selectRoute(provider: "DeepSeek", format: Provider.API.chat.rawValue)
        precondition(suggestion == nil && fresh.website == "https://api.deepseek.com")
        _ = fresh.selectRoute(provider: "DeepSeek", format: Provider.API.messages.rawValue)
        precondition(fresh.website == "https://api.deepseek.com/anthropic")
        _ = fresh.selectRoute(provider: "Azure OpenAI", format: Provider.API.responses.rawValue)
        precondition(fresh.modelLabel == "部署名称" && fresh.website.isEmpty)
        print("PASS: 1.1.1 mixed vault, read-only open, model metadata round trip, preserved legacy data, presets, multi-model search, draft and row copy, backup and restore")
    }
}
