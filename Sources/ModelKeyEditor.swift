import SwiftUI

struct ModelKeyEditor: View {
    @ObservedObject var session: Session
    @State private var item: Account
    let new: Bool
    @State private var more = false
    @State private var enterProvider = false
    @State private var input = ""
    @State private var error: String?
    @State private var suggested: String?
    @FocusState private var focus: Field?
    private enum Field { case provider, alias, key, address, model, project, environment, category, note }

    init(session: Session, item: Account, new: Bool) {
        self.session = session
        _item = State(initialValue: item)
        _input = State(initialValue: session.draftInput(for: item))
        self.new = new
        _enterProvider = State(initialValue: !item.name.isEmpty && Provider.named(item.name) == nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 12) {
                            providerPicker.frame(width: 251)
                            FieldBox(label: "密钥名称", active: focus == .alias) {
                                TextField("例如，文档助手 · 生产", text: $item.identifier)
                                    .accessibilityLabel("密钥名称").focused($focus, equals: .alias)
                            }
                        }.id("first")
                        keyField
                        routeFields
                        models
                        moreOptions
                    }.padding(.horizontal, 24).padding(.vertical, 9)
                }.onChange(of: more) {
                    if more { proxy.scrollTo("last", anchor: .bottom) }
                }.onChange(of: focus) {
                    if focus == .provider || focus == .alias { proxy.scrollTo("first", anchor: .top) }
                }
            }
            if let error {
                InlineError(value: error).padding(.horizontal, 26).padding(.bottom, 8)
            }
            Divider().padding(.horizontal, 24)
            footer
        }
        .frame(width: 564, height: 534).background(Color.panel).foregroundStyle(Color.ink)
        .autocorrectionDisabled().interactiveDismissDisabled()
        .onChange(of: item) { session.trackDraft(item, modelInput: input) }
        .onChange(of: input) { session.trackDraft(item, modelInput: input) }
        .onDisappear { session.revealed = nil }
        .alert("替换当前 Base URL？", isPresented: Binding(get: { suggested != nil },
            set: { if !$0 { suggested = nil } }), presenting: suggested) { address in
            Button("保留当前地址", role: .cancel) {}
            Button("使用默认地址") { item.website = address }
        } message: { address in
            Text("当前地址已自定义。此接口的默认地址为 \(address)")
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(systemName: "key").font(.system(size: 18, weight: .semibold))
                .foregroundStyle(session.skin.deep).frame(width: 36, height: 36)
                .background(session.skin.start.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            Text(new ? "新建模型密钥" : "编辑模型密钥").font(.system(size: 18, weight: .bold))
            Spacer()
            IconControl(item.favorite ? "star.fill" : "star", item.favorite ? "取消收藏" : "加入收藏",
                        tint: item.favorite ? .orange : .muted, size: 17) { item.favorite.toggle() }
            IconControl("xmark", "关闭", size: 14) { close() }.background(Color.muted.opacity(0.10),in: Circle())
        }.padding(.horizontal, 24).frame(height: 67)
    }

    private var footer: some View {
        HStack(spacing: 11) {
            Image(systemName: "checkmark.shield").foregroundStyle(session.skin.deep)
            Text("仅保存在本机").font(.system(size: 12.5)).foregroundStyle(Color.muted)
            Spacer()
            Button("取消") { close() }.buttonStyle(ActionStyle(quiet: true)).keyboardShortcut(.cancelAction)
            Button(new ? "保存密钥" : "保存更改", action: save)
                .buttonStyle(ActionStyle()).keyboardShortcut("s", modifiers: .command)
        }.padding(.horizontal, 24).frame(height: 70)
    }

    @ViewBuilder private var arrow: some View {
        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.muted).frame(width: 16)
    }

    private var providerPicker: some View {
        FieldBox(label: "服务商", active: focus == .provider) {
            if enterProvider {
                TextField("输入服务商名称", text: $item.name)
                    .accessibilityLabel("自定义服务商").focused($focus, equals: .provider)
            }
            Menu {
                ForEach(Provider.allCases, id: \.self) { provider in
                    Button(provider.rawValue) {
                        enterProvider = false
                        suggested = item.selectRoute(provider: provider.rawValue, format: provider.preferred.rawValue)
                    }
                }
                Divider()
                Button("自定义服务商…") {
                    if !enterProvider {
                        suggested = item.selectRoute(provider: "", format: "")
                        enterProvider = true
                    }
                    focus = .provider
                }
            } label: {
                HStack(spacing: 9) {
                    if !enterProvider {
                        if let provider = Provider.named(item.name) { ServiceTile(name: provider.rawValue, size: 26) }
                        Text(item.name.isEmpty ? "选择服务商" : item.name)
                            .foregroundStyle(item.name.isEmpty ? Color.muted : .ink).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    arrow
                }.frame(height: 36).contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .frame(width: enterProvider ? 20 : nil).accessibilityLabel("选择服务商")
        }
    }

    private var keyField: some View {
        FieldBox(label: "API Key", active: focus == .key) {
            SecureField("粘贴服务商提供的 API Key", text: $item.secret)
                .focused($focus, equals: .key).privacySensitive().accessibilityLabel("API Key")
                .overlay(alignment: .leading) {
                    if !item.secret.isEmpty && focus != .key {
                        Text("••••••••••••••••").kerning(1.35)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .background(Color.panel.overlay(Color.pane.opacity(0.72)).padding(.horizontal, -3)).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            RevealControl(session: session, item: item).disabled(item.secret.isEmpty)
            CopyButton(session: session, item: item, field: .secret, draft: true).disabled(item.secret.isEmpty)
        }
    }

    private var routeFields: some View {
        VStack(spacing: 12) {
            if session.revealed == item.id {
                Text(verbatim: item.secret).privacySensitive().font(.system(size: 13, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10).background(Color.surface, in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(alignment: .top, spacing: 12) {
                FieldBox(label: "接口格式") {
                    Menu {
                        ForEach(Provider.API.allCases, id: \.self) { api in
                            Button(api.rawValue) {
                                suggested = item.selectRoute(provider: item.name, format: api.rawValue)
                            }
                        }
                        Divider()
                        Button("未指定") { suggested = item.selectRoute(provider: item.name, format: "") }
                    } label: {
                        HStack {
                            Text(item.settings.format.isEmpty ? "未指定" : item.settings.format)
                                .lineLimit(1).foregroundStyle(Color.ink)
                            Spacer(minLength: 0)
                            arrow
                        }.frame(height: 36).contentShape(Rectangle())
                    }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("接口格式")
                }.frame(width: 251)
                FieldBox(label: "Base URL", active: focus == .address) {
                    TextField("https://api.example.com/v1", text: $item.website)
                        .focused($focus, equals: .address).accessibilityLabel("Base URL")
                    CopyButton(session: session, item: item, field: .endpoint, draft: true).disabled(item.website.isEmpty)
                }.overlay(alignment: .topTrailing) {
                    if let address = item.suggestedURL {
                        Button("恢复默认") {
                            if item.website.isEmpty { item.website = address }
                            else if item.website != address { suggested = address }
                        }.buttonStyle(.plain).font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(session.skin.deep).help(address)
                    }
                }
            }
        }
    }

    private var models: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text("常用" + item.modelLabel).font(.system(size: 13, weight: .medium))
                Text("选填，可添加多个").foregroundStyle(Color.muted)
            }
            ModelFlow {
                ForEach(item.settings.models, id: \.self) { id in
                    chip(id)
                }
                HStack(spacing: 4) {
                    Button {
                        appendInput()
                        focus = .model
                    } label: {
                        Image(systemName: "plus").frame(width: 20, height: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(session.skin.deep).help("添加" + item.modelLabel)
                        .accessibilityLabel("添加" + item.modelLabel)
                    TextField("", text: $input,
                              prompt: Text(item.modelLabel == "部署名称" ? "添加部署" : "添加模型").foregroundColor(session.skin.deep))
                        .textFieldStyle(.plain).focused($focus, equals: .model)
                        .accessibilityLabel(item.modelLabel).onSubmit { appendInput(); focus = .model }
                        .frame(width: input.isEmpty ? 90 : 215)
                }.frame(height: 30)
            }
            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .glassField(active: focus == .model, tint: session.skin.start)
            Text(item.settings.models.isEmpty ? "输入\(item.modelLabel)后按回车，可用逗号分隔多个。" : "点选一个标签作为默认项，方便在列表中直接复制。")
                .foregroundStyle(Color.muted)
        }.font(.system(size: 12.8))
    }

    private func chip(_ id: String) -> some View {
        let primary = id == item.settings.models.first
        return HStack(spacing: 0) {
            Button {
                item.settings.prefer(id)
            } label: {
                HStack(spacing: 5) {
                    if primary { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                    Text(verbatim: id).lineLimit(1).truncationMode(.middle).font(.system(size: 12.5, design: .monospaced))
                }.padding(.leading, 10).padding(.trailing, 3).frame(height: 30).contentShape(Rectangle())
            }.buttonStyle(.plain).help("设为默认 · " + id)
                .accessibilityLabel((primary ? "默认" : "设为默认") + item.modelLabel + " " + id)
            Button { item.settings.models.removeAll { $0 == id } } label: {
                Image(systemName: "xmark").font(.system(size: 10)).frame(width: 25, height: 30).contentShape(Rectangle())
            }.buttonStyle(.plain).help("移除 " + id).accessibilityLabel("移除 " + id)
        }.foregroundStyle(primary ? session.skin.deep : Color.ink)
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(primary ? session.skin.start.opacity(0.4) : .clear).allowsHitTesting(false))
            .background(primary ? session.skin.start.opacity(0.16) : Color.muted.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
    }

    private var moreOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                more.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: more ? "chevron.down" : "chevron.right").frame(width: 12)
                    Text("更多选项").fontWeight(.medium)
                    Text("项目、环境、分类和备注").foregroundStyle(Color.muted)
                    Spacer()
                }.font(.system(size: 13)).frame(height: 25).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if more {
                HStack(spacing: 12) {
                    FieldBox(label: "项目", active: focus == .project) {
                        TextField("项目名称或 ID", text: $item.settings.project)
                            .focused($focus, equals: .project).accessibilityLabel("项目")
                    }
                    FieldBox(label: "环境", active: focus == .environment) {
                        TextField("例如，测试", text: $item.settings.environment)
                            .focused($focus, equals: .environment).accessibilityLabel("环境")
                    }
                    FieldBox(label: "分类", active: focus == .category) {
                        TextField("自定义分类", text: $item.category)
                            .focused($focus, equals: .category).accessibilityLabel("分类")
                        Menu {
                            ForEach(session.categories, id: \.self) { category in
                                Button(category) { item.category = category }
                            }
                        } label: { arrow }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                            .fixedSize().accessibilityLabel("选择分类")
                    }
                }
                FieldBox(label: "备注", active: focus == .note) {
                    TextField("用途、权限范围或到期日期", text: $item.note, axis: .vertical)
                        .lineLimit(1...2).focused($focus, equals: .note).accessibilityLabel("备注")
                }
            }
        }.id("last")
    }

    private func appendInput() {
        item.settings.add(input)
        input = ""
    }

    private func close() {
        session.revealed = nil
        session.editor = nil
    }

    private func save() {
        appendInput()
        do {
            try session.save(item)
            if new || !session.visibleItems.contains(where: { $0.id == item.id }) {
                session.query = ""
                if !session.filter.includes(item) { session.filter = .apiKeys }
            }
            close()
            session.notify(new ? "已添加 API 密钥" : "更改已保存")
        } catch {
            self.error = Session.describe(error)
            if item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                focus = .provider
            } else if case VaultError.unsafeEndpoint = error { focus = .address }
            else { focus = .key }
        }
    }
}

// Keep long IDs accessible in a single sheet and let the tags wrap naturally.
private struct ModelFlow: Layout {
    private func layout(_ width: CGFloat, _ views: Subviews, in bounds: CGRect? = nil) -> CGSize {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            let w = min(size.width, width)
            if x > 0 && x + w > width { y += row + 7; row = 0; x = 0 }
            if let bounds {
                view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                           anchor: .topLeading, proposal: ProposedViewSize(width: w, height: size.height))
            }
            row = max(row, size.height)
            x += w + 7
        }
        return CGSize(width: width, height: y + row)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(min(proposal.width ?? 510, 510), subviews)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(bounds.width, subviews, in: bounds)
    }
}
