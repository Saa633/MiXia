import AppKit
import LocalAuthentication
import CryptoKit

struct ReturningDevice: TouchIDProvider {
    let key = SymmetricKey(size: .bits256)
    func availability() -> TouchIDError? { nil }
    @MainActor func authorize(handle:DeviceHandle?,binding:Data,context:LAContext) async throws -> DeviceAccess {
        try await Task.sleep(for:.milliseconds(80))
        return DeviceAccess(handle:handle ?? DeviceHandle(enclave:Data([1]),peer:Data(repeating: 2, count:65)), wrappingKey:key)
    }
}

@main struct HardeningTests {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let board = NSPasteboard.withUniqueName()
        let fm = FileManager.default
        defer { board.releaseGlobally(); try? fm.removeItem(at:root) }
        let file = root.appendingPathComponent("MiXia/Accounts.mixia")
        let s = Session(file:file, board:board, device:ReturningDevice())
        let pass = UUID().uuidString
        precondition(s.needsSetup && s.clipboardSeconds == 10 && s.lockOnSwitch)
        await s.unlock(master:pass, confirm:pass)
        let login = Account(name:"Sample",identifier:"one",secret:UUID().uuidString)
        let key = Account(kind:.apiKey,name:"Sample key",secret:UUID().uuidString)
        try s.save(login)
        try s.save(key)
        s.editor = .security
        await s.enableTouchID()
        precondition(s.touchIDConfigured)
        let deviceFile = TouchIDStore(file:file).location
        let deviceBefore = try Data(contentsOf:deviceFile)
        let before = try Data(contentsOf:file)
        s.editor = .account(key, new:false)
        var changed = key
        changed.note = "unsaved note"
        changed.secret = UUID().uuidString
        s.trackDraft(changed, modelInput:"new-model")
        s.toggleReveal(key.id)
        s.copy(key,.secret)
        s.resignedActive()
        precondition(s.vault == nil && s.revealed == nil && s.editor == nil)
        precondition(board.string(forType:.string) == key.secret)
        s.becameActive()
        let pending = Task { await s.unlockWithTouchID() }
        try await Task.sleep(for:.milliseconds(20))
        s.resignedActive()
        precondition(s.privacyCover)
        s.becameActive()
        await pending.value
        guard case .account(let resumed, false) = s.editor else { fatalError("Draft missing") }
        precondition(resumed == changed && s.draftInput(for:resumed) == "new-model")
        precondition(s.items.contains { $0.id == key.id && $0.secret == key.secret })
        try await Task.sleep(for:.milliseconds(10400))
        precondition(board.string(forType:.string) == nil)
        s.editor = nil
        s.add()
        guard case .account(var draft, true) = s.editor else { fatalError() }
        draft.name = "unsaved"
        s.trackDraft(draft)
        s.resignedActive()
        s.becameActive()
        await s.unlock(master:pass, confirm:"")
        guard case .account(let restored, true) = s.editor else { fatalError() }
        precondition(restored == draft)
        s.editor = nil
        s.lockOnSwitch = false
        s.toggleReveal(login.id)
        s.resignedActive()
        precondition(s.revealed == nil && s.vault != nil)
        s.becameActive()
        s.lockOnSwitch = true
        s.clipboardSeconds = 5
        s.copy(login,.secret)
        precondition(s.message?.contains("5 秒") == true)
        s.lock()
        precondition(board.string(forType:.string) == nil)
        await s.unlock(master:pass, confirm:"")
        let unmodified = try Data(contentsOf:file) == before && Data(contentsOf:deviceFile) == deviceBefore
        precondition(unmodified)
        print("PASS: switch lock and opt-out, 10 s clipboard timer, immediate lock clearing, encrypted login and key drafts, Touch ID prompt transition and password unlock")

        let shelf = BackupShelf(file:file)
        let vault = s.vault!
        let created = try shelf.save(vault)
        let repeatSave = try shelf.save(vault)
        precondition(created && !repeatSave)
        try fm.copyItem(at:file,to:s.trial.backup)
        for i in 1...3 {
            let dest = shelf.archives.appendingPathComponent("upgrade-\(i)/MiXia")
            try fm.createDirectory(at:dest,withIntermediateDirectories:true)
            try fm.copyItem(at:file,to:dest.appendingPathComponent("Accounts.mixia"))
        }
        let old = try Vault.create(at:shelf.archives.appendingPathComponent("older/MiXia/Accounts.mixia"),master:pass)
        let bogus = shelf.local.appendingPathComponent("link.mixia")
        try fm.createSymbolicLink(at:bogus,withDestinationURL:file)
        let inventory = try shelf.scan()
        precondition(inventory.groups.count == 2 && inventory.count == 5 && inventory.skipped == 1)
        precondition(inventory.extras.count == 3 && inventory.extras.allSatisfy(\.archived))
        let changedCopy = inventory.extras[0].url
        try Data(contentsOf:old.file).write(to:changedCopy)
        do {
            try shelf.tidy(inventory) { _ in fatalError("Stale plan moved a file") }
            fatalError("Stale plan accepted")
        } catch VaultError.changed {}
        let current = try shelf.scan()
        let bin = root.appendingPathComponent("fake-trash")
        try fm.createDirectory(at:bin,withIntermediateDirectories:true)
        try shelf.tidy(current) { url in
            precondition(url != file && url != s.trial.backup && url != deviceFile)
            try fm.moveItem(at:url,to:bin.appendingPathComponent(UUID().uuidString))
        }
        let after = try shelf.scan()
        precondition(after.groups.count == 2 && after.extras.isEmpty && Set(current.groups.map(\.id)) == Set(after.groups.map(\.id)))
        let intact = try Data(contentsOf:file) == before && Data(contentsOf:s.trial.backup) == before && Data(contentsOf:deviceFile) == deviceBefore
        precondition(intact)
        print("PASS: verified snapshots, no duplicate saves, symlink exclusion, stale cleanup stopped, retained every version and untouched live, trial and biometric files")
        s.editor = .account(key,new:false)
        s.trackDraft(changed)
        s.resignedActive()
        var external = try Vault.open(at:file,master:pass)
        try external.upsert(Account(name:"Other",identifier:"2",secret:"dummy"))
        s.becameActive()
        await s.unlockWithTouchID()
        precondition(s.vault != nil && s.items.count == 3 && s.editor == nil && s.failure != nil)
        s.lock()
        let late = Task { await s.unlockWithTouchID() }
        try await Task.sleep(for:.milliseconds(20))
        s.resignedActive()
        await late.value
        try await Task.sleep(for:.milliseconds(450))
        precondition(s.vault == nil && !s.privacyCover)
        print("PASS: revised vault rejects stale drafts, inactive biometric result re-locks")
    }
}
