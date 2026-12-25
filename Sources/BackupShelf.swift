import Foundation
import CryptoKit
import Darwin

// A read-only index of the app's known backup locations. The active vault and
// current trial snapshot never become candidates, even if their bytes match.
struct BackupShelf: Sendable {
    struct Entry: Identifiable, Hashable, Sendable {
        let url: URL
        let digest: Data
        let date: Date
        let size: Int
        let archived: Bool
        let removable: Bool
        let source: String
        var id: URL { url }
    }
    struct Group: Identifiable, Equatable, Sendable {
        let keeper: Entry
        let others: [Entry]
        let matchesLive: Bool
        var id: Data { keeper.digest }
        var extras: [Entry] { others.filter(\.removable) }
        var copies: [Entry] { [keeper] + others }
    }
    struct Index: Equatable, Sendable {
        let groups: [Group]
        let skipped: Int
        var count: Int { groups.reduce(0) { $0 + 1 + $1.others.count } }
        var extras: [Entry] { groups.flatMap(\.extras) }
    }

    let file: URL
    var base: URL { file.deletingLastPathComponent() }
    var local: URL { base.appendingPathComponent("本机备份", isDirectory: true) }
    var archives: URL {
        base.deletingLastPathComponent().appendingPathComponent("MiXia-Backups", isDirectory: true)
    }

    private func safeFolder(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR && st.st_uid == geteuid()
    }

    private func read(_ url: URL) throws -> Data {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { throw VaultError.inaccessible }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? h.close() }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_uid == geteuid(),
              st.st_nlink == 1, st.st_size >= 66, st.st_size <= 64 * 1024 * 1024,
              let bytes = try h.read(upToCount: Int(st.st_size) + 1), bytes.count == st.st_size,
              bytes.starts(with: Data("MIXIA\u{01}".utf8)) else { throw VaultError.damaged }
        return bytes
    }

    func scan() throws -> Index {
        guard safeFolder(base) else { throw VaultError.inaccessible }
        let live = Data(SHA256.hash(data: try read(file)))
        var entries: [Entry] = []
        var skipped = 0
        let fm = FileManager.default

        func list(_ dir: URL) -> [URL] {
            guard safeFolder(dir) else {
                if !Vault.missing(dir) { skipped += 1 }
                return []
            }
            do { return try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) }
            catch { skipped += 1; return [] }
        }
        func collect(_ urls: [URL], archived: Bool, removable: Bool, source: String) {
            for url in urls where url.pathExtension == "mixia" {
                if url.standardizedFileURL == file.standardizedFileURL ||
                    url.standardizedFileURL == Trial(folder: base).backup.standardizedFileURL { continue }
                do {
                    let bytes = try read(url)
                    let date = try url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
                    entries.append(Entry(url:url, digest: Data(SHA256.hash(data: bytes)), date:date ?? .distantPast,
                        size: bytes.count, archived:archived, removable:removable, source:source))
                } catch { skipped += 1 }
            }
        }
        func snapshot(_ dir: URL, archived: Bool) {
            let files = list(dir)
            collect(files, archived: archived, removable: archived, source: archived ? "升级备份" : "早期备份")
            for child in files {
                let name = child.lastPathComponent
                if name == "合并前备份" || name.hasPrefix("恢复前备份-") || name == "本机备份" {
                    collect(list(child), archived: archived, removable: archived || name == "本机备份",
                            source: archived ? "升级备份" : name == "本机备份" ? name : "恢复前备份")
                }
            }
        }
        snapshot(base, archived: false)
        for upgrade in list(archives) where safeFolder(upgrade) {
            for part in list(upgrade) {
                if part.lastPathComponent == "MiXia" {
                    snapshot(part, archived: true)
                } else if part.lastPathComponent.hasPrefix("安装前-"), safeFolder(part) {
                    snapshot(part.appendingPathComponent("MiXia", isDirectory:true), archived:true)
                }
            }
        }
        // Always keep at least one separate backup, even for the current version.
        let groups = Dictionary(grouping: entries, by: \.digest).map { hash, copies in
            let sorted = copies.sorted { a,b in
                if a.removable != b.removable { return !a.removable }
                if a.archived != b.archived { return !a.archived }
                if a.date != b.date { return a.date > b.date }
                return a.url.path > b.url.path
            }
            return Group(keeper: sorted[0], others: Array(sorted.dropFirst()), matchesLive: hash == live)
        }.sorted { a,b in
            if a.matchesLive != b.matchesLive { return a.matchesLive }
            if a.keeper.date != b.keeper.date { return a.keeper.date > b.keeper.date }
            return a.keeper.url.path < b.keeper.url.path
        }
        return Index(groups: groups, skipped: skipped)
    }

    // Returns false when an identical local snapshot already exists.
    func save(_ vault: Vault) throws -> Bool {
        guard vault.file == file, vault.isCurrent else { throw VaultError.changed }
        if try scan().groups.contains(where: { $0.matchesLive && $0.copies.contains { !$0.archived && $0.removable } }) {
            return false
        }
        if !Vault.missing(local) && !safeFolder(local) { throw VaultError.inaccessible }
        let saved = try vault.backup(in: local)
        guard try read(saved) == read(file) else { throw VaultError.changed }
        return true
    }

    // Only execute an explicitly reviewed, unchanged plan. Each comparison is
    // repeated with the actual bytes before sending a duplicate to the Trash.
    func tidy(_ reviewed: Index, move: (URL) throws -> Void) throws {
        guard !reviewed.extras.isEmpty, try scan() == reviewed else { throw VaultError.changed }
        for group in reviewed.groups {
            for extra in group.extras {
                guard extra.url != group.keeper.url, extra.url != file,
                      extra.url != Trial(folder:base).backup else { throw VaultError.changed }
                let kept = try read(group.keeper.url)
                guard Data(SHA256.hash(data: kept)) == group.id, try read(extra.url) == kept
                else { throw VaultError.changed }
                try move(extra.url)
            }
        }
    }
}
