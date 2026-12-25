import AppKit
import CryptoKit
import LocalAuthentication

// This fake device is linked only in the test binary, never in the app.
struct TestDevice: TouchIDProvider {
    let key: SymmetricKey
    var failure: TouchIDError?
    var delay = false
    func availability() -> TouchIDError? { nil }
    @MainActor func authorize(handle: DeviceHandle?, binding: Data, context: LAContext) async throws -> DeviceAccess {
        if delay { try await Task.sleep(for: .milliseconds(200)) }
        if let failure { throw failure }
        let testHandle = DeviceHandle(enclave: Data("fictional-handle".utf8), peer: Data(repeating: 7, count: 65))
        return DeviceAccess(handle: testHandle, wrappingKey: key)
    }
}

@main enum TouchIDTests {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = dir.appendingPathComponent("Accounts.mixia")
        let fixture = try Data(contentsOf: URL(fileURLWithPath:"Tests/Fixtures/v111-mixed.b64"))
        let original = Data(base64Encoded: fixture, options:.ignoreUnknownCharacters)!
        try original.write(to: file)
        let master = "fixture-mixed-1.1.1"
        let store = TouchIDStore(file: file)
        let device = TestDevice(key: SymmetricKey(size:.bits256))
        let session = Session(file:file, board:board, device:device)
        await session.unlockWithTouchID()
        precondition(session.vault == nil && !store.configured)
        await session.enableTouchID()
        precondition(!store.configured)
        await session.unlock(master:master,confirm:"")
        let records = session.items
        precondition(records.count == 3 && records.filter(\.isKey).count == 2)
        session.editor = .security
        await session.enableTouchID()
        precondition(session.touchIDConfigured && !session.touchIDBusy)
        let before = try Data(contentsOf:file)
        precondition(before == original)
        let attrs = try FileManager.default.attributesOfItem(atPath:store.location.path)
        precondition(attrs[.posixPermissions] as? Int == 0o600)
        let credential = try Data(contentsOf:store.location)
        for field in [master] + records.flatMap({ [$0.name,$0.identifier,$0.secret,$0.note] }) where !field.isEmpty {
            precondition(credential.range(of: Data(field.utf8)) == nil)
        }
        let backup = try session.vault!.backup(in:dir)
        let copy = try Data(contentsOf:backup)
        precondition(copy == original && !TouchIDStore(file:backup).configured)
        session.lock()
        let fresh = Session(file:file, board:board, device:device)
        await fresh.unlockWithTouchID()
        precondition(fresh.items == records && !fresh.touchIDBusy)
        var key = records[1]
        key.settings.add("demo-model")
        try fresh.save(key)
        let expected = fresh.items
        fresh.lock()
        await fresh.unlock(master:master,confirm:"")
        precondition(fresh.items == expected)
        fresh.lock()
        await fresh.unlockWithTouchID()
        precondition(fresh.items == expected)
        fresh.lock()
        let current = try Data(contentsOf: file)
        print("PASS: legacy mixed vault, device enrollment, unchanged encrypted bytes, backup isolation, full read after edits with either method")

        let cancelled = Session(file:file, board:board, device:TestDevice(key:device.key,failure:.cancelled))
        await cancelled.unlockWithTouchID()
        precondition(cancelled.vault == nil && cancelled.loginError == nil && !cancelled.touchIDBusy)
        let unavailable = Session(file:file, board:board, device:TestDevice(key:device.key,failure:.locked))
        await unavailable.unlockWithTouchID()
        precondition(unavailable.vault == nil && unavailable.loginError != nil)
        let other = Session(file:file, board:board, device:TestDevice(key: SymmetricKey(size:.bits256)))
        await other.unlockWithTouchID()
        precondition(other.vault == nil)
        let delayed = Session(file:file, board:board, device:TestDevice(key:device.key,delay:true))
        let late = Task { await delayed.unlockWithTouchID() }
        try await Task.sleep(for:.milliseconds(30))
        precondition(delayed.touchIDBusy)
        delayed.lock()
        await late.value
        precondition(!delayed.touchIDBusy && delayed.vault == nil)
        try Data([0,1,2]).write(to:store.location)
        await session.unlockWithTouchID()
        precondition(session.vault == nil && session.loginError != nil && session.waitSeconds == 0)
        await session.unlock(master:master,confirm:"")
        precondition(session.items == expected)
        session.editor = .security
        session.disableTouchID()
        precondition(!store.configured && !session.touchIDConfigured)
        let afterFailures = try Data(contentsOf:file)
        precondition(afterFailures == current)
        session.lock()
        print("PASS: cancellation, lockout, wrong device, late results after lock, damaged device credential, password fallback, disable")
        await delayed.unlock(master:master,confirm:"")
        delayed.editor = .security
        let pending = Task { await delayed.enableTouchID() }
        try await Task.sleep(for:.milliseconds(30))
        delayed.lock()
        await pending.value
        precondition(!store.configured)
        await session.unlock(master:master,confirm:"")
        session.editor = .security
        await session.enableTouchID()
        precondition(store.configured)
        session.editor = .master
        do {
            try await session.changeMaster("wrong-master",new:master + "-changed")
            fatalError("Accepted wrong master")
        } catch VaultError.wrongPassword {}
        precondition(store.configured)
        try await session.changeMaster(master,new:master + "-changed")
        precondition(!store.configured && !session.touchIDConfigured && session.items == expected)
        session.lock()
        try credential.write(to:store.location)
        await session.unlockWithTouchID()
        precondition(session.vault == nil)
        await session.unlock(master:master + "-changed", confirm:"")
        precondition(session.items == expected)
        session.editor = .security
        session.disableTouchID()
        await session.enableTouchID()
        session.lock()
        await session.unlockWithTouchID()
        precondition(session.items == expected)
        print("PASS: interrupted enrollment, password change invalidation, re-enrollment, all account and API key fields preserved")

        // Only a fresh, nonpersistent test handle. Never ask the user to touch
        // the sensor or access the live vault in this automated test.
        if MacTouchID().availability() == nil {
            let create = LAContext()
            create.interactionNotAllowed = true
            let handle = try MacTouchID.makeHandle(context:create)
            let read = LAContext()
            read.interactionNotAllowed = true
            do {
                _ = try MacTouchID.access(handle,binding:Data(repeating: 0, count:32),context:read)
                fatalError("Hardware allowed an unauthenticated operation")
            } catch {
                let error = error as NSError
                precondition((error.domain == LAError.errorDomain && error.code == LAError.notInteractive.rawValue) ||
                    (error.domain == NSOSStatusErrorDomain && error.code == Int(errSecInteractionNotAllowed)))
            }
            print("PASS: real Secure Enclave declined an unauthenticated operation on a throwaway key")
        }
    }
}
