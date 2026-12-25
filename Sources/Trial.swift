import Foundation
import CryptoKit

// Only used for the one local trial. Normal installations have no trial marker.
// The marker contains a UUID, never a user-supplied path or a credential.
struct Trial {
    let folder: URL
    var backup: URL { folder.appendingPathComponent("试用密码库.mixia") }
    var hasBackup: Bool { FileManager.default.fileExists(atPath: backup.path) }
    private var checked: URL { folder.appendingPathComponent(".trial-reviewed") }

    var needsReview: Bool {
        guard hasBackup else { return false }
        guard let last = try? Data(contentsOf: checked),
              let bytes = try? Data(contentsOf: backup) else { return true }
        return last != Data(SHA256.hash(data: bytes))
    }

    func markReviewed(_ review: TrialReview) {
        // The receipt is scoped to this exact encrypted snapshot, not its contents.
        try? review.fingerprint.write(to: checked, options: .atomic)
    }

    private var source: URL? {
        let marker = folder.appendingPathComponent(".trial-id")
        guard let name = try? String(contentsOf: marker, encoding: .utf8),
              let id = UUID(uuidString: name.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString)
            .appendingPathComponent("Demo.mixia")
    }

    // Snapshot sealed bytes only. The source can still be updated by the trial process.
    func snapshot() throws {
        let manager = FileManager.default
        guard let source, manager.fileExists(atPath: source.path) else { return }
        let attributes = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard attributes.isRegularFile == true && attributes.isSymbolicLink == false else { throw VaultError.inaccessible }
        if manager.contentsEqual(atPath: source.path, andPath: backup.path) { return }
        let staging = folder.appendingPathComponent(".\(UUID().uuidString).trial")
        try manager.copyItem(at: source, to: staging)
        defer { try? manager.removeItem(at: staging) }
        guard rename(staging.path, backup.path) == 0 else { throw VaultError.inaccessible }
    }
}
