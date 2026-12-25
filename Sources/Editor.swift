import SwiftUI

struct AccountEditor: View {
    @ObservedObject var session: Session
    let item: Account
    let new: Bool
    var body: some View {
        if item.isKey { ModelKeyEditor(session: session, item: item, new: new) }
        else { LoginEditor(session: session, item: item, new: new) }
    }
}

private struct LoginEditor: View {
    @ObservedObject var session: Session
    @State private var item: Account
    let new: Bool
    @FocusState private var focus: Int?
    @State private var error: String?
    @State private var replace = false
    @State private var custom = false

    init(session: Session, item: Account, new: Bool) {
        self.session = session
        self._item = State(initialValue: item)
        self._custom = State(initialValue: item.category.isEmpty || !session.categories.contains(item.category))
        self.new = new
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text((new ? "新建" : "编辑") + "账号")
                    .font(.system(size: 21, weight: .bold))
                Spacer()
                IconControl(item.favorite ? "star.fill" : "star", item.favorite ? "取消收藏" : "加入收藏",
                            tint: item.favorite ? .orange : .muted, size: 17) { item.favorite.toggle() }
            }.padding(.bottom, 2)
            HStack(alignment: .top, spacing: 14) {
                FieldBox(label: "服务名称", active: focus == 1) {
                    TextField("例如，工作邮箱", text: $item.name).focused($focus, equals: 1)
                        .accessibilityLabel("服务名称")
                }
                FieldBox(label: "分类", active: focus == 2) {
                    if custom {
                        TextField("新分类名", text: $item.category).focused($focus, equals: 2)
                            .accessibilityLabel("新分类名")
                    }
                    Menu {
                        ForEach(session.categories, id: \.self) { name in
                            Button(name) { item.category = name; custom = false }
                        }
                        Divider()
                        Button("自定义分类…") {
                            custom = true
                            item.category = ""
                            focus = 2
                        }
                    } label: {
                        HStack {
                            if !custom {
                                Text(item.category).lineLimit(1)
                                Spacer()
                            }
                            Image(systemName: "chevron.down").font(.system(size: 11))
                        }.frame(height: 32).contentShape(Rectangle())
                    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("分类")
                }.frame(width: 148)
            }
            FieldBox(label: "账号", active: focus == 3) {
                TextField("用户名、邮箱或手机号", text: $item.identifier)
                    .focused($focus, equals: 3).accessibilityLabel(item.identifierLabel)
            }
            secretField
            FieldBox(label: "登录网址（选填）", active: focus == 5) {
                TextField("example.com", text: $item.website)
                    .focused($focus, equals: 5).accessibilityLabel("登录网址")
            }
            FieldBox(label: "备注（选填）", active: focus == 6) {
                TextField("登录方式、用途等", text: $item.note, axis: .vertical)
                    .lineLimit(1...2).focused($focus, equals: 6).accessibilityLabel("备注")
            }
            InlineError(value: error)
            HStack(spacing: 10) {
                Spacer()
                Button("取消") { session.editor = nil }
                    .buttonStyle(ActionStyle(quiet: true)).keyboardShortcut(.cancelAction)
                Button("保存", action: save).buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
            }.padding(.top, 3)
        }
        .padding(26).frame(width: 500).background(Color.panel).foregroundStyle(Color.ink)
        .onAppear { focus = 1 }
        .onChange(of: item) { session.trackDraft(item) }
        .onDisappear { session.revealed = nil }
        .autocorrectionDisabled().interactiveDismissDisabled()
        .alert("替换当前输入的密码？", isPresented: $replace) {
            Button("取消", role: .cancel) {}
            Button("生成新密码") { generate() }
        } message: { Text("生成的密码只会保存到密匣。网站上的密码需要你自行修改。") }
    }

    private var secretField: some View {
        VStack(alignment: .leading, spacing: 7) {
            FieldBox(label: item.secretLabel, active: focus == 4) {
                SecureField("输入密码", text: $item.secret)
                    .focused($focus, equals: 4).accessibilityLabel(item.secretLabel).privacySensitive()
                IconControl(session.revealed == item.id ? "eye.slash" : "eye", "显示或隐藏" + item.secretLabel) {
                    session.toggleReveal(item.id)
                }.disabled(item.secret.isEmpty)
                Group {
                    Rectangle().fill(Color.hairline).frame(width: 1, height: 16)
                    Button {
                        if !item.secret.isEmpty { replace = true } else { generate() }
                    } label: {
                        Label("生成", systemImage: "wand.and.stars")
                            .foregroundStyle(session.skin.deep).font(.system(size: 13, weight: .medium))
                            .frame(height: 32).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("生成 20 位随机密码")
                }
            }
            if session.revealed == item.id {
                ScrollView(.horizontal) {
                    Text(verbatim: item.secret).font(.system(size: 14, design: .monospaced))
                        .privacySensitive().padding(5)
                }.frame(height: 32).background(Color.surface, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func generate() {
        item.secret = Account.randomPassword()
        session.revealed = nil
        session.toggleReveal(item.id)
    }

    private func save() {
        guard !custom || !item.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = "请填写分类名或选择已有分类。"
            focus = 2
            return
        }
        do {
            try session.save(item)
            if new || !session.visibleItems.contains(where: { $0.id == item.id }) {
                session.query = ""
                if !session.filter.includes(item) { session.filter = .logins }
            }
            session.editor = nil
            session.notify(new ? "已添加" + item.recordLabel : "更改已保存")
        } catch {
            self.error = Session.describe(error)
            if item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { focus = 1 }
            else if item.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { focus = 3 }
            else { focus = 4 }
        }
    }
}

struct MasterEditor: View {
    @ObservedObject var session: Session
    @State private var current = ""
    @State private var next = ""
    @State private var confirmation = ""
    @State private var error: String?
    @State private var busy = false
    @FocusState private var focus: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text("修改主密码").font(.system(size: 21, weight: .bold))
            FieldBox(label: "当前主密码", active: focus == 1) {
                SecureField("输入主密码", text: $current).focused($focus, equals: 1).accessibilityLabel("当前主密码")
            }
            FieldBox(label: "新主密码", active: focus == 2) {
                SecureField("至少 12 个字符", text: $next).focused($focus, equals: 2).accessibilityLabel("新主密码")
            }
            FieldBox(label: "确认新主密码", active: focus == 3) {
                SecureField("再次输入新主密码", text: $confirmation).focused($focus, equals: 3).accessibilityLabel("确认新主密码")
            }
            Text("请妥善保管新主密码。此前备份的文件仍需用原主密码解锁。" + (session.touchIDConfigured ? "更新后需要重新启用 Touch ID。" : ""))
                .font(.system(size: 13)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            InlineError(value: error)
            HStack(spacing: 10) {
                Spacer()
                Button("取消") { session.editor = nil }
                    .buttonStyle(ActionStyle(quiet: true)).keyboardShortcut(.cancelAction)
                Button("确认修改") { change() }
                    .buttonStyle(ActionStyle()).keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 418).background(Color.panel).foregroundStyle(Color.ink)
            .disabled(busy).interactiveDismissDisabled()
            .onAppear { focus = 1 }
    }

    func change() {
        guard !busy else { return }
        guard next == confirmation else { error = "两次输入的新主密码不一致。"; return }
        guard !current.isEmpty else { error = "请输入当前主密码。"; return }
        guard current != next else { error = "新主密码与当前主密码相同。"; return }
        busy = true
        Task {
            defer { busy = false }
            do { try await session.changeMaster(current, new: next) }
            catch { self.error = Session.describe(error) }
        }
    }
}
