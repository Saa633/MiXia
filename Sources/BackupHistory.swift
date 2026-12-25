import SwiftUI
import AppKit

struct BackupHistory: View {
    @ObservedObject var session: Session
    @State private var index: BackupShelf.Index?
    @State private var expanded: Data?
    @State private var status: String?
    @State private var confirm = false
    @State private var busy = false

    init(session: Session, initial: BackupShelf.Index? = nil) {
        self.session = session
        self._index = State(initialValue: initial)
    }

    private var shelf: BackupShelf { BackupShelf(file: session.file) }
    private var extras: Int { index?.extras.count ?? 0 }
    private var needsApproval: Bool { index?.extras.contains(where: \.archived) == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            SettingsHeader(title: "本机备份", hint: "仅显示密匣管理的加密文件") { session.editor = nil }
            HStack(spacing: 10) {
                Image(systemName:"externaldrive.badge.checkmark")
                    .font(.system(size: 20)).foregroundStyle(session.skin.deep)
                VStack(alignment:.leading, spacing: 4) {
                    Text(index.map { "\($0.count) 份备份 · \($0.groups.count) 个版本" } ?? "正在核对备份…")
                        .font(.system(size: 14, weight: .semibold))
                    Text(extras > 0 ? "\(extras) 份重复副本可整理，每个版本至少保留一份。" : "相同内容自动归组，正式库不参与整理。")
                        .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
                }
                Spacer()
                Button("备份当前版本", action: save)
                    .buttonStyle(ActionStyle(height: 34)).fixedSize()
            }.padding(14).background(session.skin.start.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            if let index, !index.groups.isEmpty {
                ScrollView {
                    LazyVStack(alignment:.leading, spacing: 4) {
                        ForEach(index.groups) { group in
                            version(group)
                            Divider()
                        }
                    }
                }
            } else {
                Spacer()
                if busy { ProgressView().frame(maxWidth:.infinity) }
                else { Text("暂无可显示的备份").foregroundStyle(Color.muted).frame(maxWidth:.infinity) }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 4) {
                if let status { Text(status).foregroundStyle(session.skin.deep) }
                if let skipped = index?.skipped, skipped > 0 {
                    Text("跳过了 \(skipped) 个无法安全读取的文件或目录。").foregroundStyle(Color.orange)
                }
                Text("旧备份需用当时的主密码。建议另存一份到离线硬盘。")
                    .foregroundStyle(Color.muted)
            }.font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Button("返回") { session.editor = .backups }
                Button("重新检查") { refresh() }
                Spacer()
                Button("整理重复项…") { confirm = true }
                    .buttonStyle(ActionStyle(height: 34, quiet: true)).disabled(extras == 0)
            }.buttonStyle(.plain).foregroundStyle(session.skin.deep)
        }.padding(22).frame(width: 558, height: 518).foregroundStyle(Color.ink)
            .disabled(busy)
            .onAppear { if index == nil { refresh() } }
            .alert("将 \(extras) 份重复备份移到废纸篓？", isPresented: $confirm) {
                Button("取消", role: .cancel) {}
                Button(needsApproval ? "选择备份目录并整理…" : "移到废纸篓", role: .destructive) {
                    if let index { authorizeAndTidy(index) }
                }
            } message: {
                Text("仅处理展开列表中标为「重复」的文件。正式库、试用库和每个版本的保留副本都不会移动。"
                    + (needsApproval ? "请在系统窗口中确认 MiXia-Backups 文件夹。" : ""))
            }
    }

    private func version(_ group: BackupShelf.Group) -> some View {
        let item = group.keeper
        let open = expanded == group.id
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                expanded = open ? nil : group.id
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: open ? "chevron.down" : "chevron.right").frame(width: 12)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.muted)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.date.formatted(.dateTime.year().month(.twoDigits).day().hour().minute().second()))
                            .font(.system(size:13,weight:.semibold).monospacedDigit())
                        Text(item.source + " · " + ByteCountFormatter.string(fromByteCount:Int64(item.size), countStyle:.file))
                            .font(.system(size:11.5)).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    if group.matchesLive {
                        Text("与当前一致").foregroundStyle(session.skin.deep)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(session.skin.start.opacity(0.12), in: Capsule())
                    }
                    Text("\(group.copies.count) 份").foregroundStyle(Color.secondaryInk).monospacedDigit()
                }.font(.system(size:12, weight:.medium)).padding(.vertical, 6)
                    .frame(maxWidth:.infinity).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                ForEach(group.copies) { copy in
                    let duplicate = copy.removable && copy.id != group.keeper.id
                    HStack(spacing: 9) {
                        Text(duplicate ? "重复" : "保留").foregroundStyle(duplicate ? Color.muted : session.skin.deep)
                        let root = copy.archived ? shelf.archives : shelf.base
                        Text(verbatim: String(copy.url.path.dropFirst(root.path.count+1)))
                            .lineLimit(1).truncationMode(.middle).help(copy.url.path)
                        Spacer(minLength:0)
                        IconControl("folder", "在访达中显示", size: 13) {
                            NSWorkspace.shared.activateFileViewerSelecting([copy.url])
                        }
                    }.font(.system(size:12)).padding(.leading, 20)
                }
            }
        }
    }

    private func refresh(_ note: String? = nil) {
        let source = shelf
        status = note
        busy = true
        expanded = nil
        Task {
            do { index = try await Task.detached(priority: .userInitiated) { try source.scan() }.value }
            catch { index = nil; status = "未能完整读取备份，请检查文件权限。" }
            busy = false
        }
    }

    private func save() {
        guard let vault = session.vault, session.editor?.id == "history" else { return }
        do {
            let created = try shelf.save(vault)
            refresh(created ? "已保存并核对本机加密备份。" : "已有相同的本机备份，无需重复保存。")
        } catch { status = "未能确认备份。请检查磁盘空间，重新解锁后再试。" }
    }

    private func authorizeAndTidy(_ plan: BackupShelf.Index) {
        let request = session.lockID
        guard session.vault != nil, session.editor?.id == "history" else { return }
        if !needsApproval { tidy(plan, request: request); return }
        guard let window = NSApp.mainWindow else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = shelf.archives
        panel.message = "仅选择 MiXia-Backups，授权将已确认的重复副本移到废纸篓。"
        panel.prompt = "授权并整理"
        panel.beginSheetModal(for: window) { result in
            guard result == .OK, let folder = panel.url else { return }
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            guard folder.standardizedFileURL.path == shelf.archives.standardizedFileURL.path else {
                status = "所选目录不匹配，未整理任何文件。"
                return
            }
            tidy(plan, request: request)
        }
    }

    private func tidy(_ plan: BackupShelf.Index, request: UUID) {
        guard session.lockID == request, session.editor?.id == "history", session.vault?.isCurrent == true else { return }
        var moved = 0
        do {
            try shelf.tidy(plan) { url in
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                moved += 1
            }
            refresh("已将 \(moved) 份重复副本移到废纸篓。")
        } catch {
            refresh("文件或权限有变化，已停止整理。已移到废纸篓 \(moved) 份。")
        }
    }
}
