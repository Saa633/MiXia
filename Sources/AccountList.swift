import SwiftUI

struct AccountList: View {
    @ObservedObject var session: Session
    @FocusState private var searching: Bool
    var body: some View {
        let visible = session.visibleItems
        HStack(spacing: 0) {
            Sidebar(session: session)
            VStack(spacing: 0) {
                toolbar(count: visible.count).padding(.top, 26).padding(.bottom, 16).padding(.horizontal, 28)
                GeometryReader { geo in
                    let sizes = Columns(width: geo.size.width, keys: session.filter == .apiKeys)
                    VStack(spacing: 0) {
                        TableHeading(sizes: sizes, filter: session.filter).padding(.bottom, 4)
                        if visible.isEmpty {
                            empty.frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 0) {
                                    ForEach(visible) { item in
                                        AccountRow(session: session, item: item, sizes: sizes)
                                    }
                                }
                            }.scrollIndicators(.hidden).scrollClipDisabled()
                                .padding(.horizontal, 12).padding(.vertical, 5).clipped()
                                .padding(.horizontal, -12).padding(.vertical, -5)
                        }
                    }
                }.padding(.horizontal, 28)
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.shield").foregroundStyle(session.skin.deep)
                    Text("仅保存在本机").foregroundStyle(Color.muted)
                    Spacer()
                    Label(session.autoLockHint, systemImage: "clock").foregroundStyle(Color.muted)
                }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 28).frame(height: 52)
                    .overlay(alignment: .top) { Rectangle().fill(Color.muted.opacity(0.14)).frame(height: 1) }
            }
        }
        .disabled(session.menuOpen).accessibilityHidden(session.menuOpen)
        .background { Aurora() }
        .overlay(alignment: .bottomLeading) {
            if session.menuOpen {
                ZStack(alignment: .bottomLeading) {
                    Color(rgb:0x083430).opacity(0.065).onTapGesture { session.menuOpen = false }
                    GearMenu(session: session).padding(.leading, 16).padding(.bottom, 62)
                }
            }
        }
        .environment(\.glassSkin, session.skin)
        .overlay(alignment: .bottom) {
            if let message = session.message, session.copied == nil {
                Label(message, systemImage: "checkmark.circle.fill").font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .foregroundStyle(Color.white).background(Color(rgb: 0x163f42), in: Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4).padding(.bottom, 40)
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: session.find) { searching = true }
        .onChange(of: session.editor?.id) { if session.editor != nil { searching = false } }
        .onChange(of: session.categories) {
            if case .category(let value) = session.filter, !session.categories.contains(value) { session.filter = .all }
        }
        .alert(session.deletion?.isKey == true ? "删除这条 API 密钥？" : "删除这个账号？", isPresented: Binding(get: { session.deletion != nil }, set: { if !$0 { session.deletion = nil } }), presenting: session.deletion) { item in
            Button("删除", role: .destructive) { session.delete(item.id) }
            Button("取消", role: .cancel) {}
        } message: { item in
            if item.isKey {
                let label = [item.name, item.keySubtitle, item.settings.models.first ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                Text("将永久删除本地保存的「\(label)」。此操作不会在服务商处撤销密钥。")
            } else {
                Text("将从本地密码库中删除「\(item.name)」的账号 \(item.identifier)。此操作无法撤销。")
            }
        }
        .alert("操作失败", isPresented: Binding(get: { session.failure != nil }, set: { if !$0 { session.failure = nil } })) {
            Button("好") {}
        } message: { Text(session.failure ?? "") }
    }

    func toolbar(count: Int) -> some View {
        let keys = session.filter == .apiKeys
        return HStack(spacing: 8) {
            Text(session.filter.name).font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle).frame(maxWidth: 200, alignment: .leading).fixedSize()
            Text(String(count)).font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.muted).padding(.horizontal, 9).padding(.vertical, 4)
                .glassPill(radius: 14).fixedSize()
            Spacer(minLength: 0)
            searchBox.frame(minWidth: 172, maxWidth: 296)
            Menu {
                Picker("排序方式", selection: $session.order) {
                    ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.muted).frame(width: 36, height: 36).contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .glassPill()
                .accessibilityLabel("排序方式").help("排序方式 · " + session.order.rawValue)
            HStack(spacing: 0) {
                Button { session.add(keys ? .apiKey : .login) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus")
                        Text(keys ? "新建密钥" : (session.filter == .logins ? "新建账号" : "新建"))
                    }.font(.system(size: 13.5, weight: .semibold)).padding(.leading, 12).padding(.trailing, 2)
                        .frame(height: 36).contentShape(Rectangle())
                }.buttonStyle(.plain).help(keys ? "新建密钥（⇧⌘N）" : "新建账号（⌘N）")
                Menu {
                    Button("新建账号") { session.add() }
                    Button("新建 API 密钥") { session.add(.apiKey) }
                } label: {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(session.skin.foreground).frame(width: 29, height: 36).contentShape(Rectangle())
                }.menuIndicator(.hidden).menuStyle(.button).buttonStyle(.plain)
                    .accessibilityLabel("选择记录类型").help("选择记录类型")
            }.primarySurface(session.skin).fixedSize()
        }
    }

    var searchBox: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                .foregroundStyle(searching ? session.skin.deep : Color.muted)
            TextField(session.filter == .apiKeys ? "搜索服务商、名称或模型 ID" : "搜索服务、账号或模型 ID", text: $session.query)
                .textFieldStyle(.plain).font(.system(size: 12.5)).focused($searching)
                .accessibilityLabel("搜索记录")
                .onExitCommand { session.query = ""; searching = false }
            if session.query.isEmpty {
                Text("⌘ F").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.muted)
                    .padding(.horizontal, 5).padding(.vertical, 3)
                    .glassPill(radius: 5)
            } else {
                IconControl("xmark.circle.fill", "清空搜索") { session.query = ""; searching = true }
            }
        }
        .padding(.horizontal, 10).frame(height: 36)
        .glassPill().overlay(RoundedRectangle(cornerRadius:12).strokeBorder(searching ? session.skin.start : .clear, lineWidth:1.4).allowsHitTesting(false))
    }

    var empty: some View {
        let content: (icon: String, title: String, hint: String, action: String, run: () -> Void)
        if !session.query.isEmpty {
            content = ("magnifyingglass", "没有找到匹配的记录", "试试其他关键词，或清除搜索条件。", "清除搜索", { session.query = "" })
        } else if session.filter == .favorites {
            content = ("star", "还没有收藏", "点击记录左侧的星标，就能在这里快速找到它。", "查看全部记录", { session.filter = .all })
        } else if session.filter == .apiKeys {
            content = ("key.horizontal", "还没有 API 密钥", "保存服务商提供的密钥，之后即可一键复制。", "添加 API 密钥", { session.add(.apiKey) })
        } else {
            content = ("person.crop.rectangle.stack", "还没有记录", "添加记录后，就能在表格里查看和复制。", "添加账号", { session.add() })
        }
        return VStack(spacing: 12) {
            Image(systemName: content.icon)
                .font(.system(size: 30, weight: .medium)).foregroundStyle(session.skin.deep)
                .frame(width: 66, height: 66).background(session.skin.start.opacity(0.14), in: RoundedRectangle(cornerRadius: 19))
                .padding(.bottom, 4)
            Text(content.title).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ink)
            Text(content.hint).font(.system(size: 14)).foregroundStyle(Color.muted)
            Button(content.action, action: content.run)
                .buttonStyle(ActionStyle(height: 34, quiet: true)).padding(.top, 6)
        }
    }
}
