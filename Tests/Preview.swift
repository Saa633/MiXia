import CryptoKit
import AppKit
import SwiftUI

@main struct Preview {
    @MainActor static func snapshot<V: View>(_ root: V, _ label: String, dark: Bool = false, width: CGFloat = 1184, height: CGFloat = 760) throws {
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let view = NSHostingView(rootView: root.frame(width: width, height: height).environment(\.colorScheme, dark ? .dark : .light))
        window.contentView = view
        window.setContentSize(frame.size)
        view.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let bmp = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bmp)
        let data = bmp.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: "build/\(label).png"))
    }

    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = Session(file: folder.appendingPathComponent("demo.mixia"), board: board)
        try snapshot(Welcome(session: model), "setup")
        #if FULL
        try await allScreens(model)
        #endif
    }
}

#if FULL
extension Preview {
    @MainActor static func allScreens(_ session: Session) async throws {
        let demo = "illustrative-only"
        await session.unlock(master: demo, confirm: demo)
        let other = Session(file: session.file.deletingLastPathComponent().appendingPathComponent("second.mixia"))
        try FileManager.default.copyItem(at: session.file, to: Trial(folder: session.file.deletingLastPathComponent()).backup)
        try snapshot(Welcome(session: other), "trial")
        session.trial.markReviewed(try session.vault!.reviewTrial(at:session.trial.backup))
        try snapshot(Welcome(session: session), "unlock")
        for skin in Skin.allCases where skin != .mist {
            session.skin = skin
            try snapshot(Welcome(session: session), "lock-" + skin.rawValue)
        }
        session.skin = .mist
        try snapshot(Welcome(session: session), "lock-dark", dark: true, width: 920, height: 570)
        try snapshot(AccountList(session: session), "empty")
        let first = Account(name: "示例服务", identifier: "test@example.invalid", secret: "demo-only", category: "工作")
        session.filter = .category("工作")
        try session.save(first)
        precondition(session.categoryCounts["工作"] == 1 && session.categoryCounts["个人"] == nil)
        try snapshot(AccountList(session: session), "first-in-category")
        session.delete(first.id)
        precondition(session.categoryCounts["工作"] == nil && session.categories.contains("工作"))
        session.message = nil
        try snapshot(AccountList(session: session), "empty-category")
        session.filter = .all
        for (i, row) in [
            ("GitHub", "dev@example.com", "github.com", "开发"),
            ("设计工作室", "design@example.com", "studio.example.com", "工作"),
            ("Notion", "work@demo.test", "notion.so", "工作"),
            ("个人邮箱", "me@example.com", "mail.example.com", "个人"),
            ("Figma", "ui@demo.test", "figma.com", "工作"),
            ("旅行社区", "旅人_07", "go.example.com", "社交"),
            ("宽带管理", "Home_5G", "", "其他"),
            ("日常记账", "demo@demo.test", "money.example.com", "财务"),
            ("个人博客", "demo", "blog.example.com", "个人")
        ].reversed().enumerated() {
            try session.save(Account(name: row.0, identifier: row.1, secret: "Demo-only-not-a-real-login-123456789", website: row.2, category: row.3, favorite: [8,5].contains(i)))
        }
        session.toggleReveal(session.items.last!.id)
        try snapshot(AccountList(session: session), "small-dark", dark: true, width: 920, height: 570)
        session.filter = .apiKeys
        try snapshot(AccountList(session: session), "no-keys")
        let key = Account(kind: .apiKey, name: "OpenAI", identifier: "文档助手 · 生产",
                          secret: String(repeating: "fake-demo-only_0123", count: 9), website: "https://api.openai.com/v1",
                          category: "开发", favorite: true, model: ModelSettings(format: "OpenAI Responses", models: ["gpt-5.4-mini", "gpt-5.4"]))
        try session.save(Account(kind: .apiKey, name: "地图服务", identifier: "旧项目", secret: "example-only", category: "开发"))
        for (name, label, model, api) in [
            ("DeepSeek", "编程助手 · 开发", "deepseek-flash", Provider.API.messages),
            ("OpenRouter", "多模型评测 · 开发", "openai/gpt-5.4-mini", .chat),
            ("Google Gemini", "知识库 · 测试", "gemini-embedding-2", .chat),
            ("Anthropic", "代码审查 · 工作", "claude-opus-5-6", .messages),
            ("DeepSeek", "日常对话 · 个人", "deepseek-flash", .chat)
        ] {
            var item = Account(kind: .apiKey, secret: "fictional-token", category: "开发")
            _ = item.selectRoute(provider: name, format: api.rawValue)
            item.identifier = label
            item.favorite = label.hasPrefix("日常")
            item.settings.add(model)
            try session.save(item)
        }
        try session.save(key)
        try snapshot(VaultWindow(session:session), "keys")
        session.menuOpen = true
        try snapshot(VaultWindow(session:session), "gear")
        session.editor = .skins
        try snapshot(VaultWindow(session:session), "skins")
        session.editor = .security
        try snapshot(VaultWindow(session:session), "security")
        session.editor = .backups
        try snapshot(VaultWindow(session:session), "backup-settings", width:920, height:570)
        let shelf = BackupShelf(file:session.file)
        _ = try shelf.save(session.vault!)
        _ = try session.vault!.backup(in: shelf.local)
        try snapshot(BackupHistory(session:session, initial:try shelf.scan()), "backup-history", width:558, height:518)
        session.editor = .security
        // Render the opt-in state against only this temporary vault. No system UI.
        let previewStore = TouchIDStore(file: session.file)
        let fake = DeviceAccess(handle: DeviceHandle(enclave: Data([1]), peer: Data(repeating: 2, count: 65)),
                                wrappingKey: SymmetricKey(size: .bits256))
        try previewStore.enable(for:session.vault!,with:fake)
        session.refreshTouchID()
        try snapshot(VaultWindow(session:session), "touch-settings", width: 920, height: 570)
        try snapshot(Welcome(session:session), "touch-unlock")
        try snapshot(Welcome(session:session), "touch-dark",dark:true,width: 920, height: 570)
        try previewStore.disable()
        session.refreshTouchID()
        session.editor = .account(key, new:false)
        try snapshot(VaultWindow(session:session), "edit-glass")
        session.skin = .violet
        try snapshot(VaultWindow(session:session), "edit-small", width:920, height:570)
        session.editor = nil
        try snapshot(VaultWindow(session:session), "violet-keys", width:1060, height:680)
        session.skin = .mist
        session.toggleReveal(key.id)
        try snapshot(AccountList(session: session), "key-reveal", dark: true, width: 920, height: 570)
        session.filter = .all
        try snapshot(AccountList(session: session), "accounts")
        session.filter = .category("开发")
        session.query = "DeepSeek"
        try snapshot(AccountList(session: session), "category-search")
        session.query = ""
        session.filter = .all
        #if FORMS
        try snapshot(AccountEditor(session: session, item: Account(), new: true), "form", width: 500, height: 554)
        try snapshot(AccountEditor(session: session, item: Account(kind: .apiKey, category: "开发"), new: true), "key-form", width: 564, height: 534)
        try snapshot(AccountEditor(session: session, item: key, new: false), "key-edit", width: 564, height: 534)
        try snapshot(AccountEditor(session: session, item: key, new: false), "key-edit-dark", dark: true, width: 564, height: 534)
        var demoTrial = try Vault.open(at: session.trial.backup, master: demo)
        for row in session.items.prefix(3) { try demoTrial.upsert(row) }
        var changed = key
        changed.secret = "prior-fictional-value"
        try demoTrial.upsert(changed)
        for index in 1...7 {
            try demoTrial.upsert(Account(name: "示例服务 \(index)", identifier: "demo\(index)@example.invalid", secret: "fake-value"))
        }
        let review = try session.vault!.reviewTrial(at: session.trial.backup)
        try snapshot(TrialReviewView(session: session, review: review), "review", width: 530, height: 511)
        #endif
    }
}
#endif
