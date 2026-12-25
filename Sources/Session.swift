import AppKit
import SwiftUI
import LocalAuthentication

@MainActor
final class LocalClipboard {
    private let board: NSPasteboard
    private var ticket: Int?
    private var timer: Timer?

    init(board: NSPasteboard = .general) { self.board = board }

    func put(_ value: String, seconds: TimeInterval = 10) -> Bool {
        clear()
        let item = NSPasteboardItem()
        item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
        guard item.setString(value, forType: .string) else { return false }
        board.prepareForNewContents(with: [.currentHostOnly])
        guard board.writeObjects([item]) else { return false }
        ticket = board.changeCount
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.clear() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        return true
    }

    func clear() {
        timer?.invalidate()
        timer = nil
        if let ticket, board.changeCount == ticket { board.clearContents() }
        ticket = nil
    }
}

enum SectionFilter: Equatable {
    case all, logins, apiKeys, favorites, category(String)

    var name: String {
        switch self {
        case .all: return "全部记录"
        case .logins: return "账号密码"
        case .apiKeys: return "模型 API 密钥"
        case .favorites: return "我的收藏"
        case .category(let value): return value
        }
    }

    func includes(_ item: Account) -> Bool {
        switch self {
        case .all: return true
        case .logins: return !item.isKey
        case .apiKeys: return item.isKey
        case .favorites: return item.favorite
        case .category(let name): return item.category == name
        }
    }

    var secondaryTitle: String {
        switch self {
        case .logins: return "账号"
        case .apiKeys: return "密钥名称"
        default: return "账号 / 接口地址"
        }
    }

    var secretTitle: String {
        switch self {
        case .logins: return "密码"
        case .apiKeys: return "API Key"
        default: return "密码 / API 密钥"
        }
    }
}

enum CopyField: Equatable { case identifier, secret, endpoint, model(String) }

struct CopyMark: Equatable {
    let id: UUID
    let field: CopyField
}

enum Editor: Identifiable {
    case account(Account, new: Bool)
    case master, security, skins, backups, history
    case recovery(TrialReview)
    var id: String {
        switch self {
        case .account(let item, _): item.id.uuidString
        case .master: "master"
        case .security: "security"
        case .skins: "skins"
        case .backups: "backups"
        case .history: "history"
        case .recovery: "recovery"
        }
    }
}

enum Order: String, CaseIterable {
    case newest = "最近修改"
    case name = "服务名称"
    case identifier = "账号 / 密钥名称"
    case category = "分类"
    func precedes(_ a: Account, _ b: Account) -> Bool {
        let x: String, y: String
        switch self {
        case .newest: return a.modified > b.modified
        case .name: x = a.name; y = b.name
        case .identifier: x = a.identifier; y = b.identifier
        case .category: x = a.category; y = b.category
        }
        return x.localizedStandardCompare(y) == .orderedAscending
    }
}

@MainActor
final class Session: ObservableObject {
    @Published private(set) var vault: Vault?
    @Published var needsSetup: Bool
    @Published var unlocking = false
    @Published var loginError: String?
    @Published private(set) var touchIDConfigured: Bool
    @Published private(set) var touchIDAvailability: TouchIDError?
    @Published private(set) var touchIDBusy = false
    @Published private(set) var touchIDNotice: String?
    private let device: any TouchIDProvider
    private let touchStore: TouchIDStore
    private var touchContext: LAContext?
    private var changingPassword = false
    private var draft: EditingDraft?
    private var protectedDraft: Data?
    private var interruptedDraft = false
    @Published private(set) var privacyCover = false
    @Published var query = "" { didSet { revealed = nil } }
    @Published var filter = SectionFilter.all { didSet { revealed = nil } }
    @Published var order = Order.newest
    @Published var revealed: UUID?
    @Published var editor: Editor? {
        didSet {
            if oldValue?.id != editor?.id {
                if oldValue?.id == "security" { cancelTouchID() }
                draft = nil
                revealed = nil; menuOpen = false; copied = nil; message = nil; touchIDNotice = nil
            }
        }
    }
    @Published var menuOpen = false
    @Published var skin = Skin.mist {
        didSet { preferences?.set(skin.rawValue, forKey: "appearance.skin") }
    }
    @Published var lockMinutes = 5 {
        didSet { preferences?.set(lockMinutes, forKey: "idle.minutes") }
    }
    @Published var lockOnSwitch = true {
        didSet { preferences?.set(lockOnSwitch, forKey: "lock.onSwitch") }
    }
    @Published var clipboardSeconds = 10 {
        didSet {
            if clipboardSeconds < oldValue { clipboard.clear() }
            preferences?.set(clipboardSeconds, forKey: "clipboard.seconds")
        }
    }
    @Published var revealSeconds = 15 {
        didSet {
            revealed = nil
            preferences?.set(revealSeconds, forKey: "reveal.seconds")
        }
    }
    @Published private(set) var secondsLeft = 0
    @Published private(set) var waitSeconds = 0
    private var wrongAttempts = 0
    private var waitUntil = Date.distantPast
    private let preferences: UserDefaults?
    var autoLockHint: String {
        lockMinutes == 0 ? "已关闭闲置自动锁定" : "闲置 \(lockMinutes) 分钟后自动锁定"
    }
    @Published var deletion: Account?
    @Published var failure: String?
    @Published var message: String?
    @Published private(set) var copied: CopyMark?
    @Published var find = UUID()
    @Published var lockID = UUID()
    let clipboard: LocalClipboard
    let file: URL
    private var lastEvent = Date()
    private var revealDeadline = Date.distantPast
    private var toast: Task<Void, Never>?
    private var observer: Any?
    private var timer: Timer?

    init(file: URL = Vault.localFile, board: NSPasteboard = .general,
         device: any TouchIDProvider = MacTouchID()) {
        self.device = device
        touchStore = TouchIDStore(file: file)
        touchIDConfigured = touchStore.configured
        touchIDAvailability = device.availability()
        self.file = file
        preferences = file == Vault.localFile ? .standard : nil
        if let stored = preferences?.string(forKey: "appearance.skin"), let value = Skin(rawValue: stored) {
            skin = value
        }
        if let value = preferences?.object(forKey: "idle.minutes") as? Int, [0,1,5,15].contains(value) {
            lockMinutes = value
        }
        if let value = preferences?.object(forKey: "reveal.seconds") as? Int, [5,15,30].contains(value) {
            revealSeconds = value
        }
        if let value = preferences?.object(forKey: "lock.onSwitch") as? Bool { lockOnSwitch = value }
        if let value = preferences?.object(forKey: "clipboard.seconds") as? Int, [5,10,30].contains(value) {
            clipboardSeconds = value
        }
        self.needsSetup = Vault.missing(file) && !touchStore.configured
        self.clipboard = LocalClipboard(board: board)
    }

    var items: [Account] { vault?.items ?? [] }
    var trial: Trial { Trial(folder: file.deletingLastPathComponent()) }
    var categories: [String] {
        Account.categories + Set(items.map(\.category)).subtracting(Account.categories).sorted()
    }
    var categoryCounts: [String: Int] {
        items.reduce(into: [:]) { counts, item in
            counts[item.category, default: 0] += 1
        }
    }
    var visibleItems: [Account] {
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return items.filter { filter.includes($0) && $0.matches(words) }.sorted(by: order.precedes)
    }

    func startMonitoring() {
        guard timer == nil else { return }
        observer = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.expire()
                self?.lastEvent = Date()
            }
            return event
        }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.expire() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func expire(now: Date = Date()) {
        if revealed != nil {
            let remaining = max(0, Int(ceil(revealDeadline.timeIntervalSince(now))))
            if remaining != secondsLeft { secondsLeft = remaining }
            if remaining == 0 { revealed = nil }
        }
        if waitSeconds > 0 {
            let remaining = max(0, Int(ceil(waitUntil.timeIntervalSince(now))))
            if remaining != waitSeconds { waitSeconds = remaining }
            if remaining == 0 { loginError = nil }
        }
        if lockMinutes > 0 && now.timeIntervalSince(lastEvent) >= TimeInterval(lockMinutes * 60) && vault != nil { lock() }
    }

    func toggleReveal(_ id: UUID) {
        secondsLeft = revealSeconds
        revealDeadline = Date().addingTimeInterval(TimeInterval(revealSeconds))
        revealed = revealed == id ? nil : id
    }

    func unlock(master: String, confirm: String, restoring: URL? = nil) async {
        guard !unlocking, !touchIDBusy, vault == nil, waitSeconds == 0 else { return }
        loginError = nil
        let setup = needsSetup
        let request = lockID
        do {
            if setup && restoring == nil {
                try Vault.validate(master)
                guard master == confirm else { loginError = "两次输入的主密码不一致。"; return }
            }
            unlocking = true
            defer {
                unlocking = false
                needsSetup = Vault.missing(file) && !touchStore.configured
            }
            let result = try await Task.detached(priority: .userInitiated) { [file] in
                if setup, let restoring {
                    let trial = Trial(folder: file.deletingLastPathComponent())
                    if restoring == trial.backup { try trial.snapshot() }
                    return try Vault.restore(from: restoring, to: file, master: master)
                }
                return try setup ? Vault.create(at: file, master: master) : Vault.open(at: file, master: master)
            }.value
            guard request == lockID else { return }
            if setup { resetTouchID() }
            didUnlock(result, review: !setup)
        } catch {
            guard request == lockID else { return }
            if !setup, case VaultError.wrongPassword = error {
                wrongAttempts += 1
                if wrongAttempts >= 5 {
                    waitSeconds = min(60, 5 << min(4, wrongAttempts - 5))
                    waitUntil = Date().addingTimeInterval(TimeInterval(waitSeconds))
                    loginError = "解锁失败，请稍后重试。"
                } else {
                    loginError = "解锁失败，还可重试 \(5 - wrongAttempts) 次，之后需稍候。"
                }
            } else { loginError = Self.describe(error) }
        }
    }

    private func didUnlock(_ opened: Vault, review: Bool) {
        lastEvent = Date()
        wrongAttempts = 0
        waitUntil = .distantPast
        waitSeconds = 0
        loginError = nil
        vault = opened
        if let sealed = protectedDraft {
            protectedDraft = nil
            if let saved = try? opened.resumeDraft(sealed) {
                editor = .account(saved.item, new: saved.new)
                draft = saved
            } else { interruptedDraft = true }
        }
        if interruptedDraft {
            interruptedDraft = false
            failure = "未能恢复临时草稿。已保存的记录未被覆盖。"
        } else if review && editor == nil && trial.needsReview { reviewTrial(automatic: true) }
    }

    func refreshTouchID() {
        guard !touchIDBusy else { return }
        touchIDAvailability = device.availability()
        touchIDConfigured = touchStore.configured
    }

    private func beginTouchID() -> LAContext {
        let context = LAContext()
        touchContext = context
        touchIDBusy = true
        revealed = nil
        touchIDNotice = nil
        return context
    }

    private func cancelTouchID() {
        guard let context = touchContext else { return }
        touchContext = nil
        context.invalidate()
        touchIDBusy = false
        if privacyCover {
            // macOS can briefly deactivate the window for its own Touch ID panel.
            let request = lockID
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard let self, self.lockID == request, self.privacyCover, !self.touchIDBusy else { return }
                self.lock()
            }
        }
    }

    func unlockWithTouchID() async {
        guard !needsSetup, !unlocking, !touchIDBusy, !changingPassword, vault == nil else { return }
        let request = lockID
        let context = beginTouchID()
        loginError = nil
        defer { if touchContext === context { cancelTouchID() } }
        do {
            let credential = try touchStore.read()
            let access = try await device.authorize(handle: credential.handle, binding: credential.binding, context: context)
            guard request == lockID, touchContext === context, vault == nil, !Task.isCancelled else { return }
            let opened = try touchStore.open(credential, with: access)
            didUnlock(opened, review: true)
        } catch {
            guard request == lockID, touchContext === context else { return }
            let problem = TouchIDError.from(error)
            loginError = problem == .cancelled ? nil : problem.localizedDescription
            touchIDConfigured = touchStore.configured
        }
    }

    func enableTouchID() async {
        guard !touchIDBusy, !unlocking, !changingPassword, editor?.id == "security",
              !touchStore.configured, let binding = vault?.deviceBinding else { return }
        let request = lockID
        let context = beginTouchID()
        defer { if touchContext === context { cancelTouchID() } }
        do {
            let access = try await device.authorize(handle: nil, binding: binding, context: context)
            guard request == lockID, touchContext === context, editor?.id == "security",
                  let current = vault, current.deviceBinding == binding, !Task.isCancelled else { return }
            try touchStore.enable(for: current, with: access)
            touchIDConfigured = true
            touchIDAvailability = nil
        } catch {
            guard request == lockID, touchContext === context else { return }
            touchIDConfigured = touchStore.configured
            touchIDNotice = TouchIDError.from(error).localizedDescription
        }
    }

    func disableTouchID() {
        guard vault != nil, editor?.id == "security", !touchIDBusy else { return }
        touchIDNotice = nil
        do {
            try touchStore.disable()
            refreshTouchID()
        } catch { touchIDNotice = TouchIDError.storage.localizedDescription }
    }

    private func resetTouchID() {
        do { try touchStore.disable() }
        catch { failure = "旧的 Touch ID 凭据未能移除。请在安全设置中关闭并重新启用。" }
        touchIDConfigured = touchStore.configured
    }

    func reviewTrial(automatic: Bool = false) {
        guard let vault, editor == nil else { return }
        revealed = nil
        do {
            let review = try vault.reviewTrial(at: trial.backup)
            if review.rows.isEmpty {
                trial.markReviewed(review)
                if !automatic { notify("试用库中的记录已全部保留") }
            } else {
                editor = .recovery(review)
            }
        } catch {
            if !automatic { failure = Self.describe(error) }
        }
    }

    func recoverTrial(_ review: TrialReview, selected: Set<UUID>) throws {
        guard var updated = vault, !selected.isEmpty else { return }
        let count = try updated.recoverTrial(at: trial.backup, review: review, selected: selected)
        vault = updated
        trial.markReviewed(review)
        query = ""
        filter = .all
        editor = nil
        notify("已补回 \(count) 条，现有 \(updated.items.count) 条记录")
    }

    func trackDraft(_ item: Account, modelInput: String = "") {
        guard vault != nil, case .account(let initial, let new) = editor, initial.id == item.id else { return }
        draft = EditingDraft(item: item, new: new, modelInput: modelInput)
    }

    func draftInput(for item: Account) -> String {
        draft?.item.id == item.id ? draft?.modelInput ?? "" : ""
    }

    func becameActive() {
        privacyCover = false
        refreshTouchID()
    }

    func resignedActive() {
        revealed = nil
        menuOpen = false
        guard lockOnSwitch else { return }
        if touchIDBusy {
            privacyCover = true
            return
        }
        guard vault != nil || unlocking else { return }
        if let vault, let draft {
            protectedDraft = try? vault.protectDraft(draft)
            interruptedDraft = protectedDraft == nil
        }
        clearSession(keepTimedCopy: true)
    }

    func lock() {
        clearSession(keepTimedCopy: false)
    }

    private func clearSession(keepTimedCopy: Bool) {
        lockID = UUID()
        privacyCover = false
        cancelTouchID()
        touchIDNotice = nil
        menuOpen = false
        revealed = nil
        editor = nil
        deletion = nil
        toast?.cancel()
        message = nil
        copied = nil
        loginError = nil
        failure = nil
        if !keepTimedCopy { clipboard.clear() }
        query = ""
        filter = .all
        vault = nil
        for window in NSApp.windows {
            window.undoManager?.removeAllActions()
        }
    }

    func backup() {
        revealed = nil
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        picker.message = "选择本机文件夹或离线硬盘。请避开云同步目录。"
        picker.prompt = "保存加密备份"
        guard let window = NSApp.mainWindow else { return }
        picker.beginSheetModal(for: window) { [weak self] result in
            guard result == .OK, let self, let folder = picker.url, let vault = self.vault else { return }
            do {
                _ = try vault.backup(in: folder)
                self.notify("加密备份已保存")
            } catch { self.failure = Self.describe(error) }
        }
    }

    func add(_ kind: RecordKind = .login) {
        guard vault != nil, editor == nil else { return }
        var item = Account(kind: kind, category: kind == .apiKey ? "开发" : "其他")
        if case .category(let name) = filter { item.category = name }
        item.favorite = filter == .favorites
        revealed = nil
        editor = .account(item, new: true)
    }

    func save(_ item: Account) throws {
        guard var updated = vault else { throw VaultError.inaccessible }
        try updated.upsert(item)
        vault = updated
    }

    func favorite(_ item: Account) {
        var next = item
        next.favorite.toggle()
        do { try save(next) } catch { failure = Self.describe(error) }
    }

    func delete(_ id: UUID) {
        guard var updated = vault, let item = items.first(where: { $0.id == id }) else { return }
        do {
            try updated.delete(id)
            vault = updated
            revealed = nil
            clipboard.clear()
            notify("已删除" + item.recordLabel)
        } catch { failure = Self.describe(error) }
    }

    func copy(_ row: Account, _ field: CopyField) {
        guard let item = items.first(where: { $0.id == row.id }) else { return }
        copyValue(item, field)
    }

    func copyDraft(_ row: Account, _ field: CopyField) {
        guard vault != nil, case .account(let draft, _) = editor, draft.id == row.id else { return }
        copyValue(row, field)
    }

    private func copyValue(_ item: Account, _ field: CopyField) {
        let value: String, label: String
        switch field {
        case .identifier: (value, label) = (item.identifier, item.identifierLabel)
        case .secret: (value, label) = (item.secret, item.secretLabel)
        case .endpoint: (value, label) = (item.website, "Base URL")
        case .model(let id):
            guard item.isKey && item.settings.models.contains(id) else { return }
            (value, label) = (id, item.modelLabel)
        }
        guard !value.isEmpty else { return }
        if clipboard.put(value, seconds: TimeInterval(clipboardSeconds)) {
            notify(label + "已复制，\(clipboardSeconds) 秒后清除", duration: .milliseconds(1200))
            copied = CopyMark(id: item.id, field: field)
        } else { failure = "复制失败，请重试。" }
    }

    func changeMaster(_ current: String, new: String) async throws {
        guard !touchIDBusy, !changingPassword, let original = vault else { throw VaultError.inaccessible }
        changingPassword = true
        defer { changingPassword = false }
        let request = lockID
        let updated = try await Task.detached(priority: .userInitiated) {
            try original.changingMaster(from: current, to: new)
        }.value
        let hadTouchID = touchStore.configured
        resetTouchID()
        guard request == lockID else { return }
        vault = updated
        editor = nil
        notify(hadTouchID ? "已更新主密码，请重新启用 Touch ID" : "已更新主密码")
    }

    func notify(_ text: String, duration: Duration = .seconds(2)) {
        toast?.cancel()
        copied = nil
        message = text
        toast = Task { [weak self] in
            try? await Task.sleep(for: duration)
            if !Task.isCancelled { self?.message = nil; self?.copied = nil }
        }
    }

    static func describe(_ error: Error) -> String {
        (error as? VaultError)?.localizedDescription ?? VaultError.inaccessible.localizedDescription
    }
}
