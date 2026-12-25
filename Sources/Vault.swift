import Foundation
import CommonCrypto
import CryptoKit
import Security
import Darwin

enum RecordKind: String, Codable, Sendable {
    case login, apiKey
}

// The first ID is the preferred one. Other IDs keep their relative order.
struct ModelSettings: Codable, Equatable, Sendable {
    var format = ""
    var models: [String] = []
    var project = ""
    var environment = ""

    mutating func add(_ input: String) {
        for word in input.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == "，" }) {
            let id = String(word)
            if !models.contains(id) { models.append(id) }
        }
    }

    mutating func prefer(_ id: String) {
        guard let index = models.firstIndex(of: id), index != 0 else { return }
        models.insert(models.remove(at: index), at: 0)
    }
}

struct Account: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var kind: RecordKind = .login
    var name = ""
    var identifier = ""
    var secret = ""
    var website = ""
    var category = "其他"
    var note = ""
    var favorite = false
    var modified = Date()
    var model: ModelSettings?

    // Older and generic API keys do not require model configuration. Opening
    // an existing item never fills in a vendor, route or model on its behalf.
    var settings: ModelSettings {
        get { model ?? ModelSettings() }
        set { model = newValue == ModelSettings() ? nil : newValue }
    }

    var isKey: Bool { kind == .apiKey }
    var recordLabel: String { isKey ? "API 密钥" : "账号" }
    var secretLabel: String { isKey ? "API 密钥" : "密码" }
    var identifierLabel: String { isKey ? "密钥名称" : "账号" }
    var modelLabel: String { name.lowercased() == "azure openai" ? "部署名称" : "模型 ID" }
    var keySubtitle: String {
        if !identifier.isEmpty { return identifier }
        return [settings.project, settings.environment].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // Keep the encrypted field names used by 1.0. Keys share the same protected
    // slot as passwords, and their optional project label takes the login slot.
    enum CodingKeys: String, CodingKey {
        case id, kind, name, website, category, note, favorite, modified, model
        case identifier = "username"
        case secret = "password"
    }

    static let categories = ["个人", "工作", "开发", "社交", "财务", "其他"]

    func matches(_ words: [String]) -> Bool {
        // Never include secrets or private notes in search.
        var fields = [name, identifier, website, category]
        if isKey, let model {
            fields += [model.project, model.environment, model.format] + model.models
        }
        return words.allSatisfy { word in
            fields.contains { $0.localizedStandardContains(word) }
        }
    }

    static func randomPassword() -> String {
        let groups = ["abcdefghijkmnopqrstuvwxyz", "ABCDEFGHJKLMNPQRSTUVWXYZ", "23456789", "!@#$%&*-_+"]
        let all = Array(groups.joined())
        var result = groups.map { $0.randomElement()! }
        while result.count < 20 { result.append(all.randomElement()!) }
        return String(result.shuffled())
    }
}

extension Account {
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(UUID.self, forKey: .id)
        kind = try fields.decodeIfPresent(RecordKind.self, forKey: .kind) ?? .login
        name = try fields.decode(String.self, forKey: .name)
        identifier = try fields.decode(String.self, forKey: .identifier)
        secret = try fields.decode(String.self, forKey: .secret)
        website = try fields.decode(String.self, forKey: .website)
        category = try fields.decode(String.self, forKey: .category)
        note = try fields.decode(String.self, forKey: .note)
        favorite = try fields.decode(Bool.self, forKey: .favorite)
        modified = try fields.decode(Date.self, forKey: .modified)
        model = try fields.decodeIfPresent(ModelSettings.self, forKey: .model)
    }
}

enum VaultError: LocalizedError {
    case shortMaster, inaccessible, damaged, wrongPassword, changed, encryption, invalidAccount
    case invalidKey, unsafeEndpoint
    case unrelatedTrial, trialChanged
    var errorDescription: String? {
        switch self {
        case .shortMaster: return "主密码至少需要 12 个字符，请使用独立的长密码。"
        case .inaccessible: return "无法读写本地密码库，请检查文件权限和磁盘空间。"
        case .damaged: return "密码库格式异常，原文件已保留。请检查备份。"
        case .wrongPassword: return "主密码不正确，或密码库文件已损坏。"
        case .changed: return "磁盘上的密码库已变动。为避免覆盖，请锁定后重新打开。"
        case .encryption: return "无法完成加密，未保存更改。"
        case .invalidAccount: return "请填写服务名称、账号和密码。"
        case .invalidKey: return "请填写服务商和 API Key。"
        case .unsafeEndpoint: return "接口地址会在列表中显示。请去掉登录信息、参数和片段。"
        case .unrelatedTrial: return "试用库与当前库使用不同的加密设置，无法直接合并。两个原文件均已保留。"
        case .trialChanged: return "核对后密码库有变动，请重新解锁再核对。"
        }
    }
}

struct EditingDraft: Codable, Sendable {
    var item: Account
    var new: Bool
    var modelInput: String
}

struct Vault: Sendable {
    // Keep the original, single vault. Sandbox access is limited to the two
    // explicit directories in MiXia.entitlements. Never fall back to another
    // (potentially empty) vault in the container.
    static let localFile: URL = {
        guard let home = getpwuid(getuid())?.pointee.pw_dir, String(cString: home).hasPrefix("/") else {
            return URL(fileURLWithPath: "/dev/null/MiXia/Accounts.mixia")
        }
        return URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appendingPathComponent("Library/Application Support/MiXia/Accounts.mixia")
    }()

    static func missing(_ file: URL) -> Bool {
        var info = stat()
        return lstat(file.path, &info) != 0 && errno == ENOENT
    }

    // Version 1: fixed header | 32 random salt bytes | CryptoKit combined GCM box.
    private static let header = Data("MIXIA\u{01}".utf8)
    private static let saltSize = 32
    private let salt: Data
    private let key: SymmetricKey
    let file: URL
    private var revision: Data?
    private(set) var items: [Account]
    var isCurrent: Bool {
        guard let revision else { return false }
        return (try? Data(contentsOf: file)) == revision
    }

    // Encrypted RAM only. A draft may resume only against the exact vault
    // snapshot it came from, never over a later edit or a restored vault.
    private func draftKey() throws -> SymmetricKey {
        guard let revision else { throw VaultError.changed }
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: key, salt: Data(SHA256.hash(data: revision)),
            info: Data("local.mixia.passwords/volatile-draft/v1".utf8), outputByteCount: 32)
    }

    func protectDraft(_ draft: EditingDraft) throws -> Data {
        var bytes = try JSONEncoder().encode(draft)
        defer { bytes.resetBytes(in: bytes.startIndex..<bytes.endIndex) }
        guard let sealed = try AES.GCM.seal(bytes, using: draftKey()).combined else { throw VaultError.encryption }
        return sealed
    }

    func resumeDraft(_ sealed: Data) throws -> EditingDraft {
        var bytes = try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: draftKey())
        defer { bytes.resetBytes(in: bytes.startIndex..<bytes.endIndex) }
        return try JSONDecoder().decode(EditingDraft.self, from: bytes)
    }

    static func validate(_ master: String) throws {
        guard master.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12
            else { throw VaultError.shortMaster }
    }

    private static func derive(_ master: String, salt: Data) throws -> SymmetricKey {
        var bytes = [UInt8](repeating: 0, count: 32)
        defer { bytes.withUnsafeMutableBytes { _ = memset_s($0.baseAddress, $0.count, 0, $0.count) } }
        let password = master.precomposedStringWithCanonicalMapping
        let status = password.withCString { ptr in
            salt.withUnsafeBytes { buffer in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), ptr, password.utf8.count,
                    buffer.bindMemory(to: UInt8.self).baseAddress, buffer.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &bytes, 32)
            }
        }
        guard status == kCCSuccess else { throw VaultError.encryption }
        return SymmetricKey(data: bytes)
    }

    private static func newSalt() throws -> Data {
        var salt = Data(count: saltSize)
        let result = salt.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!)
        }
        guard result == errSecSuccess else { throw VaultError.encryption }
        return salt
    }

    static func create(at file: URL, master: String) throws -> Vault {
        try validate(master)
        let salt = try newSalt()
        var vault = Vault(salt: salt, key: try derive(master, salt: salt), file: file, items: [])
        try vault.commit([])
        return vault
    }

    static func open(at file: URL, master: String) throws -> Vault {
        try open(at: file) { salt in try derive(master, salt: salt) }
    }

    // This stable identifier changes with the random salt on a master password
    // change. Touch ID never needs the master password or a separate vault.
    var deviceBinding: Data { Self.binding(salt) }

    private static func binding(_ salt: Data) -> Data {
        Data(SHA256.hash(data: header + salt))
    }

    func wrapForDevice(using wrappingKey: SymmetricKey) throws -> Data {
        guard isCurrent else { throw VaultError.changed }
        return try AES.KeyWrap.wrap(key, using: wrappingKey)
    }

    static func open(at file: URL, binding: Data, wrappedKey: Data, using wrappingKey: SymmetricKey) throws -> Vault {
        try open(at: file) { salt in
            guard Self.binding(salt) == binding else { throw VaultError.changed }
            return try AES.KeyWrap.unwrap(wrappedKey, using: wrappingKey)
        }
    }

    // Both unlock paths must authenticate and decode exactly the same bytes.
    private static func open(at file: URL, obtainKey: (Data) throws -> SymmetricKey) throws -> Vault {
        guard let bytes = try? Data(contentsOf: file) else { throw VaultError.inaccessible }
        let start = header.count + saltSize
        guard bytes.starts(with: header), bytes.count >= start + 28 else { throw VaultError.damaged }
        let salt = bytes.subdata(in: header.count..<start)
        let key = try obtainKey(salt)
        let items = try decode(bytes, salt: salt, key: key)
        return Vault(salt: salt, key: key, file: file, revision: bytes, items: items)
    }

    private static func decode(_ bytes: Data, salt: Data, key: SymmetricKey) throws -> [Account] {
        let start = header.count + saltSize
        guard bytes.count >= start + 28 else { throw VaultError.damaged }
        let box = try AES.GCM.SealedBox(combined: bytes.dropFirst(start))
        guard var data = try? AES.GCM.open(box, using: key, authenticating: header + salt)
            else { throw VaultError.wrongPassword }
        defer { data.resetBytes(in: data.startIndex..<data.endIndex) }
        guard let items = try? JSONDecoder().decode([Account].self, from: data),
              Set(items.map(\.id)).count == items.count else { throw VaultError.damaged }
        return items
    }

    static func restore(from backup: URL, to file: URL, master: String) throws -> Vault {
        let checked = try open(at: backup, master: master)
        var fresh = Vault(salt: checked.salt, key: checked.key, file: file, items: [])
        try fresh.commit(checked.items)
        return fresh
    }

    func backup(in folder: URL) throws -> URL {
        guard let revision else { throw VaultError.inaccessible }
        guard isCurrent else { throw VaultError.changed }
        let date = Date.now.formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
        var location = folder.appendingPathComponent("密匣备份-\(date).mixia")
        if FileManager.default.fileExists(atPath: location.path) {
            location = folder.appendingPathComponent("密匣备份-\(date)-\(UUID().uuidString.prefix(8)).mixia")
        }
        let copy = Vault(salt: salt, key: key, file: location, items: [])
        try copy.write(revision)
        return location
    }

    mutating func upsert(_ input: Account) throws {
        var item = input
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.website = item.website.trimmingCharacters(in: .whitespacesAndNewlines)
        item.category = item.category.trimmingCharacters(in: .whitespacesAndNewlines)
        if item.category.isEmpty { item.category = "其他" }
        if item.isKey {
            item.identifier = item.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.name.isEmpty, !item.secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { throw VaultError.invalidKey }
            guard !item.website.contains(where: { "?#@".contains($0) }) else { throw VaultError.unsafeEndpoint }
        } else {
            guard !item.name.isEmpty, !item.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !item.secret.isEmpty else { throw VaultError.invalidAccount }
        }
        item.modified = Date()
        var next = items
        if let index = next.firstIndex(where: { $0.id == item.id }) { next[index] = item }
        else { next.append(item) }
        try commit(next)
    }

    mutating func delete(_ id: UUID) throws {
        try commit(items.filter { $0.id != id })
    }

    func changingMaster(from current: String, to new: String) throws -> Vault {
        try Self.validate(new)
        let checked = try Self.open(at: file, master: current)
        guard checked.revision == revision else { throw VaultError.changed }
        let salt = try Self.newSalt()
        var next = Vault(salt: salt, key: try Self.derive(new, salt: salt),
                         file: file, revision: revision, items: items)
        try next.commit(items)
        return next
    }

    private mutating func commit(_ next: [Account]) throws {
        var data = try JSONEncoder().encode(next)
        defer { data.resetBytes(in: data.startIndex..<data.endIndex) }
        let prefix = Self.header + salt
        guard let box = try AES.GCM.seal(data, using: key, authenticating: prefix).combined
            else { throw VaultError.encryption }
        let bytes = prefix + box
        try write(bytes)
        revision = bytes
        items = next
    }

    // Serialize writers and reject stale sessions. Only sealed bytes ever reach disk.
    private func write(_ bytes: Data) throws {
        let folder = file.deletingLastPathComponent()
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        var lock: Int32 = -1
        defer { if lock >= 0 { close(lock) } }
        if let revision {
            lock = Darwin.open(folder.appendingPathComponent(".write-lock").path,
                               O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard lock >= 0 else { throw VaultError.inaccessible }
            guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw VaultError.changed }
            guard (try? Data(contentsOf: file)) == revision else { throw VaultError.changed }
        } else if manager.fileExists(atPath: file.path) {
            throw VaultError.changed
        }
        let staging = folder.appendingPathComponent(".\(UUID().uuidString).tmp")
        let descriptor = Darwin.open(staging.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw VaultError.inaccessible }
        defer { unlink(staging.path) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: bytes)
        try handle.synchronize()
        try handle.close()
        let status = renamex_np(staging.path, file.path, revision == nil ? UInt32(RENAME_EXCL) : 0)
        guard status == 0 else { throw VaultError.inaccessible }
    }
}

// Only display metadata in the recovery sheet. Re-authenticate the snapshot and
// verify both revisions when the user chooses records to add.
struct TrialReview {
    struct Row: Identifiable {
        let id: UUID
        let name: String
        let identifier: String
        let conflict: Bool
    }
    let existing: Int
    let sourceCount: Int
    let rows: [Row]
    var missing: Set<UUID> { Set(rows.filter { !$0.conflict }.map(\.id)) }
    fileprivate let sourceBytes: Data
    fileprivate let currentBytes: Data
    var fingerprint: Data { Data(SHA256.hash(data: sourceBytes)) }
}

extension Vault {
    private func trialItems(_ bytes: Data) throws -> [Account] {
        // Initial trial import retained the original salt and key. Use only the
        // already unlocked session and verify the backup's GCM tag as usual.
        guard bytes.starts(with: Self.header + salt) else { throw VaultError.unrelatedTrial }
        return try Self.decode(bytes, salt: salt, key: key)
    }

    func reviewTrial(at source: URL) throws -> TrialReview {
        guard let revision, let bytes = try? Data(contentsOf: source) else { throw VaultError.inaccessible }
        let trial = try trialItems(bytes)
        let saved = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var rows: [TrialReview.Row] = []
        for entry in trial {
            let existing = saved[entry.id]
            if let existing, existing.sameContents(as: entry) { continue }
            let conflict = existing != nil || items.contains {
                $0.kind == entry.kind && $0.name == entry.name && $0.identifier == entry.identifier
            }
            if conflict && items.contains(where: {
                $0.sameContents(as: entry) || $0.sameContents(as: entry, recoveredCopy: true)
            }) { continue }
            rows.append(.init(id: entry.id, name: entry.name, identifier: entry.identifier, conflict: conflict))
        }
        return TrialReview(existing: items.count, sourceCount: trial.count, rows: rows,
                           sourceBytes: bytes, currentBytes: revision)
    }

    @discardableResult
    mutating func recoverTrial(at source: URL, review: TrialReview, selected: Set<UUID>) throws -> Int {
        guard !selected.isEmpty else { return 0 }
        guard revision == review.currentBytes, (try? Data(contentsOf: file)) == review.currentBytes,
              (try? Data(contentsOf: source)) == review.sourceBytes else { throw VaultError.trialChanged }
        let candidates = Dictionary(uniqueKeysWithValues: review.rows.map { ($0.id, $0) })
        guard selected.isSubset(of: Set(candidates.keys)) else { throw VaultError.trialChanged }
        let trial = try trialItems(review.sourceBytes)
        var next = items
        for var entry in trial where selected.contains(entry.id) {
            if candidates[entry.id]?.conflict == true {
                entry.id = UUID()
                entry.name += Account.trialSuffix
            }
            next.append(entry)
        }
        guard next.count == items.count + selected.count, Set(next.map(\.id)).count == next.count
            else { throw VaultError.trialChanged }
        let folder = file.deletingLastPathComponent().appendingPathComponent("合并前备份", isDirectory: true)
        let backupURL = try backup(in: folder)
        guard (try? Data(contentsOf: backupURL)) == revision else { throw VaultError.inaccessible }
        try commit(next)
        return selected.count
    }
}

private extension Account {
    static let trialSuffix = "（试用版副本）"
    func sameContents(as other: Account, recoveredCopy: Bool = false) -> Bool {
        kind == other.kind && name == other.name + (recoveredCopy ? Self.trialSuffix : "")
            && identifier == other.identifier && secret.utf8.elementsEqual(other.secret.utf8)
            && category == other.category && website == other.website && note == other.note
            && favorite == other.favorite && model == other.model
    }
}
