import Foundation

func fails(_ test: () throws -> Void) {
    do { try test(); fatalError("Unexpected success") } catch {}
}

@main struct Tests {
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test.mixia")
        let master = "dummy-only-PaSSphrase-é-1234"
        fails { _ = try Vault.create(at: file, master: "short") }
        var vault = try Vault.create(at: file, master: master)
        fails { _ = try Vault.create(at: file, master: master) }
        fails { try vault.upsert(Account()) }
        let account = Account(name: "开发服务", identifier: "test@example.com", secret: "  密 码💎!\u{0}Z ", website: "https://example.com", category: "常用", note: "机密备注")
        try vault.upsert(account)
        let bytes = try Data(contentsOf: file)
        for value in [master, account.name, account.identifier, account.secret, account.website, account.category, account.note] {
            precondition(bytes.range(of: Data(value.utf8)) == nil)
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        precondition(attributes[.posixPermissions] as? Int == 0o600)
        var other = try Vault.open(at: file, master: master.decomposedStringWithCanonicalMapping)
        precondition(other.items == vault.items && other.items.first?.secret == account.secret)
        let backup = try vault.backup(in: dir.appendingPathComponent("backup"))
        let restored = dir.appendingPathComponent("restored.mixia")
        fails { _ = try Vault.restore(from: backup, to: restored, master: "incorrect") }
        precondition(!FileManager.default.fileExists(atPath: restored.path))
        let copy = try Vault.restore(from: backup, to: restored, master: master)
        precondition(copy.items == other.items)
        fails { _ = try Vault.restore(from: backup, to: file, master: master) }
        precondition(account.matches(["开发", "EXAMPLE", "常用"]))
        precondition(!account.matches(["💎"]) && !account.matches(["机密"]))
        var changed = account
        changed.secret = Account.randomPassword()
        changed.favorite = true
        try vault.upsert(changed)
        fails { try other.delete(account.id) }
        precondition(other.items.count == 1 && vault.items.count == 1)
        fails { _ = try Vault.open(at: file, master: "incorrect") }
        let next = try vault.changingMaster(from: master, to: master + "new")
        fails { _ = try Vault.open(at: file, master: master) }
        other = try Vault.open(at: file, master: master + "new")
        precondition(other.items == next.items && other.items[0].favorite && other.items[0].secret == changed.secret)
        try other.delete(changed.id)
        let check = try Vault.open(at: file, master: master + "new")
        precondition(check.items.isEmpty)
        var corrupt = bytes
        corrupt[corrupt.count - 1] ^= 1
        try corrupt.write(to: file)
        fails { _ = try Vault.open(at: file, master: master) }
        print("PASS: create, permissions, encryption, backup, restore, search, edit, restart, conflict, change master, delete, corruption")
    }
}
