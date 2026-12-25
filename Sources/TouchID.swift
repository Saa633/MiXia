import CryptoKit
import Darwin
import Foundation
import LocalAuthentication
import Security

enum TouchIDError: LocalizedError, Equatable {
    case unavailable, notEnrolled, locked, cancelled, failed, expired, storage

    var errorDescription: String? {
        switch self {
        case .unavailable: "Touch ID 暂不可用。请使用主密码解锁。"
        case .notEnrolled: "请先在系统设置的「触控 ID 与密码」中添加指纹。"
        case .locked: "Touch ID 已暂时锁定。请使用主密码解锁。"
        case .cancelled: "已取消 Touch ID 验证。"
        case .failed: "指纹验证未通过。请重试或使用主密码。"
        case .expired: "本机凭据已失效。请用主密码解锁，在安全设置中关闭并重新启用 Touch ID。"
        case .storage: "无法更新本机 Touch ID 凭据。请检查文件权限与磁盘空间。"
        }
    }

    static func from(_ error: Error) -> Self {
        if let failure = error as? Self { return failure }
        if let failure = error as? LAError {
            switch failure.code {
            case .biometryLockout: return .locked
            case .biometryNotEnrolled: return .notEnrolled
            case .biometryNotAvailable, .notInteractive: return .unavailable
            case .userCancel, .systemCancel, .appCancel, .userFallback, .invalidContext: return .cancelled
            default: return .failed
            }
        }
        return .failed
    }
}

// Both pieces are public or opaque. Neither is the vault key or a password.
struct DeviceHandle: Codable, Equatable, Sendable {
    let enclave: Data
    let peer: Data
}

struct DeviceAccess: Sendable {
    let handle: DeviceHandle
    let wrappingKey: SymmetricKey
}

protocol TouchIDProvider: Sendable {
    func availability() -> TouchIDError?
    @MainActor func authorize(handle: DeviceHandle?, binding: Data, context: LAContext) async throws -> DeviceAccess
}

struct MacTouchID: TouchIDProvider {
    private func check(_ context: LAContext) -> TouchIDError? {
        guard SecureEnclave.isAvailable else { return .unavailable }
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return error.map { TouchIDError.from($0) } ?? .unavailable
        }
        return context.biometryType == .touchID ? nil : .unavailable
    }

    func availability() -> TouchIDError? { check(LAContext()) }

    @MainActor func authorize(handle: DeviceHandle?, binding: Data, context: LAContext) async throws -> DeviceAccess {
        if let problem = check(context) { throw problem }
        let reason = handle == nil ? "为本机密码库启用 Touch ID" : "解锁本机密码库"
        context.localizedFallbackTitle = ""
        context.localizedCancelTitle = "取消"
        context.localizedReason = reason
        context.touchIDAuthenticationAllowableReuseDuration = 0
        guard try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        else { throw TouchIDError.failed }
        try Task.checkCancellation()
        // Use the same fresh context for the hardware-enforced private operation.
        // A successful UI prompt alone cannot release the vault key.
        do {
            let stored = try handle ?? Self.makeHandle(context: context)
            return try Self.access(stored, binding: binding, context: context)
        } catch {
            if error is LAError { throw TouchIDError.from(error) }
            throw handle == nil ? TouchIDError.unavailable : TouchIDError.expired
        }
    }

    static func makeHandle(context: LAContext) throws -> DeviceHandle {
        guard let control = SecAccessControlCreateWithFlags(nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], nil)
        else { throw TouchIDError.unavailable }
        let device = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: control,
                                                               authenticationContext: context)
        // Only the peer's public key survives. Subsequent agreements require the
        // non-exportable, biometric-bound Secure Enclave private key.
        let peer = P256.KeyAgreement.PrivateKey().publicKey
        return DeviceHandle(enclave: device.dataRepresentation, peer: peer.x963Representation)
    }

    static func access(_ handle: DeviceHandle, binding: Data, context: LAContext) throws -> DeviceAccess {
        let device = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: handle.enclave,
                                                                    authenticationContext: context)
        let peer = try P256.KeyAgreement.PublicKey(x963Representation: handle.peer)
        let secret = try device.sharedSecretFromKeyAgreement(with: peer)
        let wrappingKey = secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: binding,
            sharedInfo: Data("local.mixia.passwords/touch-id/wrap/v1".utf8), outputByteCount: 32)
        return DeviceAccess(handle: handle, wrappingKey: wrappingKey)
    }
}

// Separate, device-specific metadata. Never included in a .mixia backup.
struct TouchIDStore: Sendable {
    struct Credential: Codable, Equatable, Sendable {
        let version: Int
        let binding: Data
        let handle: DeviceHandle
        let wrappedKey: Data
    }

    let file: URL
    var location: URL {
        file.deletingLastPathComponent().appendingPathComponent("." + file.lastPathComponent + ".touchid")
    }
    var configured: Bool { FileManager.default.fileExists(atPath: location.path) }

    func read() throws -> Credential {
        let fd = Darwin.open(location.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw TouchIDError.expired }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == geteuid(),
              info.st_size > 0, info.st_size <= 16384,
              let bytes = try? handle.read(upToCount: 16385), bytes.count == info.st_size,
              let item = try? JSONDecoder().decode(Credential.self, from: bytes), item.version == 1,
              item.binding.count == 32, item.handle.peer.count == 65, !item.handle.enclave.isEmpty,
              item.wrappedKey.count == 40 else { throw TouchIDError.expired }
        return item
    }

    func enable(for vault: Vault, with access: DeviceAccess) throws {
        guard file == vault.file else { throw TouchIDError.storage }
        let credential = Credential(version: 1, binding: vault.deviceBinding, handle: access.handle,
                                    wrappedKey: try vault.wrapForDevice(using: access.wrappingKey))
        // Check the complete round trip before publishing any credential.
        let verified = try Vault.open(at: file, binding: credential.binding,
                                      wrappedKey: credential.wrappedKey, using: access.wrappingKey)
        guard verified.items == vault.items else { throw VaultError.changed }
        let data = try JSONEncoder().encode(credential)
        var temp = file.deletingLastPathComponent().appendingPathComponent(".touchid-" + UUID().uuidString)
        let fd = Darwin.open(temp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw TouchIDError.storage }
        defer { unlink(temp.path) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try temp.setResourceValues(attributes)
            guard try Data(contentsOf: temp) == data,
                  renamex_np(temp.path, location.path, UInt32(RENAME_EXCL)) == 0
            else { throw TouchIDError.storage }
        } catch { throw TouchIDError.storage }
    }

    func open(_ credential: Credential, with access: DeviceAccess) throws -> Vault {
        guard access.handle == credential.handle, try read() == credential else { throw TouchIDError.expired }
        do {
            return try Vault.open(at: file, binding: credential.binding, wrappedKey: credential.wrappedKey,
                                  using: access.wrappingKey)
        } catch { throw TouchIDError.expired }
    }

    func disable() throws {
        guard unlink(location.path) == 0 || errno == ENOENT else { throw TouchIDError.storage }
    }
}
