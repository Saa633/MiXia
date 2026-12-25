import SwiftUI

struct Columns {
    let width: CGFloat
    var keys = false
    var compact: Bool { width < 765 }
    var favorite: CGFloat { compact ? 39 : 54 }
    var options: CGFloat { compact ? 37 : 54 }
    var group: CGFloat { keys ? 0 : (compact ? 65 : 76) }
    var flexible: CGFloat { width - favorite - group - options }
    var service: CGFloat { floor(flexible * (keys ? 0.292 : 0.335)) }
    var user: CGFloat { floor(flexible * (keys ? 0.331 : 0.355)) }
    var secret: CGFloat { flexible - service - user }
}

struct TableHeading: View {
    let sizes: Columns
    let filter: SectionFilter
    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: sizes.favorite)
            Text(sizes.keys ? "服务商" : "服务名称").frame(width: sizes.service, alignment: .leading)
            Text(filter.secondaryTitle).frame(width: sizes.user, alignment: .leading)
            Text(filter.secretTitle).frame(width: sizes.secret, alignment: .leading)
            if !sizes.keys { Text("分类").padding(.leading, 8).frame(width: sizes.group, alignment: .leading) }
            Color.clear.frame(width: sizes.options)
        }.font(.system(size: 12.2, weight: .medium)).foregroundStyle(Color.muted)
            .frame(height: 38).background(Color.pane.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct AccountRow: View {
    @ObservedObject var session: Session
    let item: Account
    let sizes: Columns
    @State private var hovered = false
    var shown: Bool { session.editor == nil && session.revealed == item.id }
    @ViewBuilder var actions: some View {
        Button("编辑" + item.recordLabel + "…") { edit() }
        Button(item.favorite ? "取消收藏" : "加入收藏") { session.favorite(item) }
        Divider()
        if item.isKey && !item.settings.models.isEmpty {
            Menu("复制" + item.modelLabel) { modelActions }
        }
        if !secondaryText.isEmpty {
            Button(secondaryAction) { session.copy(item, item.isKey ? .endpoint : .identifier) }
        }
        Button("复制" + item.secretLabel) { session.copy(item, .secret) }
        Divider()
        Button("删除" + item.recordLabel + "…", role: .destructive) {
            session.revealed = nil
            session.deletion = item
        }
    }

    func edit() {
        session.revealed = nil
        session.editor = .account(item, new: false)
    }

    var subtitle: String {
        if sizes.keys { return item.settings.format.isEmpty ? "API 密钥" : item.settings.format }
        return item.isKey ? item.keySubtitle : item.website
    }
    var secondaryText: String { item.isKey ? item.website : item.identifier }
    var secondaryAction: String { item.isKey ? "复制 Base URL" : "复制账号" }

    var service: some View {
        HStack(spacing: 2) {
            Button(action: edit) {
                HStack(spacing: sizes.compact ? 7 : 10) {
                    ServiceTile(name: item.name, size: sizes.compact ? 27 : 30)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(verbatim: item.name).font(.system(size: 13.6, weight: .semibold)).foregroundStyle(Color.ink)
                            if item.isKey && !sizes.keys {
                                Text("API").font(.system(size: 10, weight: .bold)).foregroundStyle(session.skin.deep)
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .background(session.skin.start.opacity(0.15), in: RoundedRectangle(cornerRadius: 5)).fixedSize()
                            }
                        }
                        if !subtitle.isEmpty {
                            Text(verbatim: subtitle).font(.system(size: 11.8)).foregroundStyle(Color.muted)
                        }
                    }.lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }.frame(height: 42).contentShape(Rectangle())
            }.buttonStyle(.plain).help("编辑" + item.recordLabel + " · " + item.name + " " + subtitle)
            if sizes.keys && !item.website.isEmpty {
                CopyButton(session: session, item: item, field: .endpoint)
                    .help("复制 Base URL\n" + item.website)
            }
        }.padding(.trailing, sizes.compact ? 7 : 21).frame(width: sizes.service, alignment: .leading)
    }

    @ViewBuilder var modelActions: some View {
        ForEach(item.settings.models, id: \.self) { id in
            Button { session.copy(item, .model(id)) } label: {
                if id == item.settings.models.first { Label(id, systemImage: "checkmark") }
                else { Text(verbatim: id) }
            }
        }
    }

    var nameCell: some View {
        let ids = item.settings.models
        return HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 2) {
                Button(action: edit) {
                    Text(verbatim: item.keySubtitle.isEmpty ? "未命名密钥" : item.keySubtitle)
                        .font(.system(size: 13.6, weight: .semibold)).foregroundStyle(Color.ink)
                        .lineLimit(1).truncationMode(.middle)
                }.buttonStyle(.plain).help(item.keySubtitle.isEmpty ? "编辑密钥" : item.keySubtitle)
                if let primary = ids.first {
                    Button { session.copy(item, .model(primary)) } label: {
                        Text(verbatim: primary).font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(hovered ? session.skin.deep : .muted)
                            .lineLimit(1).truncationMode(.middle).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("复制" + item.modelLabel + " · " + primary)
                } else {
                    Text("—").font(.system(size: 12)).foregroundStyle(Color.muted)
                }
            }
            if ids.count > 1 {
                Menu { modelActions } label: {
                    Text("+\(ids.count - 1)").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(session.skin.deep).padding(.horizontal, 5).padding(.vertical, 3)
                        .background(session.skin.start.opacity(0.13), in: RoundedRectangle(cornerRadius: 6))
                        .frame(minHeight: 28).contentShape(Rectangle())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("选择并复制" + item.modelLabel).help("选择并复制" + item.modelLabel)
            }
            Spacer(minLength: 0)
            if let primary = ids.first {
                CopyButton(session: session, item: item, field: .model(primary))
            }
        }.padding(.trailing, sizes.compact ? 8 : 21).frame(width: sizes.user)
    }

    var secondary: some View {
        HStack(spacing: 2) {
            Text(verbatim: secondaryText.isEmpty ? "—" : secondaryText)
                .lineLimit(1).truncationMode(.middle).font(.system(size: 13.4, weight: .medium))
                .foregroundStyle(secondaryText.isEmpty ? Color.muted : .ink)
                .frame(maxWidth: .infinity, alignment: .leading).help(secondaryText)
            if !secondaryText.isEmpty {
                CopyButton(session: session, item: item, field: item.isKey ? .endpoint : .identifier)
            }
        }.padding(.trailing, sizes.compact ? 8 : 19).frame(width: sizes.user)
    }

    var secret: some View {
        HStack(spacing: 1) {
            if shown {
                Text(verbatim: item.secret).font(.system(size: 12.4, weight: .medium, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(Color.ink).privacySensitive()
                    .padding(.horizontal, 7).padding(.vertical, 5)
                    .background(session.skin.start.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    .padding(.trailing, 4)
            } else {
                Text("••••••••").kerning(sizes.compact ? 1 : 2.3)
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.secondaryInk)
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.trailing, sizes.compact ? 5 : 15)
                    .accessibilityLabel(item.secretLabel + "已隐藏")
            }
            RevealControl(session: session, item: item, highlighted: hovered).fixedSize()
            CopyButton(session: session, item: item, field: .secret)
            Spacer(minLength: 0)
        }.frame(width: sizes.secret)
    }

    var cells: some View {
        let tint = GroupStyle(item.category).tint
        return HStack(spacing: 0) {
            IconControl(item.favorite ? "star.fill" : "star", item.favorite ? "取消收藏" : "加入收藏",
                        tint: item.favorite ? Color(rgb: 0xf2a93b) : Color.muted, size: 13) {
                session.favorite(item)
            }.frame(width: sizes.favorite)
            service
            if sizes.keys { nameCell } else { secondary }
            secret
            if !sizes.keys {
                Text(verbatim: item.category).font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(tint).lineLimit(1).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(tint.opacity(0.12), in: Capsule())
                    .frame(width: sizes.group, alignment: .leading).help(item.category)
            }
            Menu { actions } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.muted).frame(width: 30, height: 30).contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .fixedSize().frame(width: sizes.options).accessibilityLabel("更多操作").help("更多操作")
        }.frame(minHeight: 62)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cells
            if shown && (CGFloat(item.secret.utf8.count) * 8 > sizes.secret - 122 || item.secret.contains("\n")) {
                Text(verbatim: item.secret).font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Color.ink).privacySensitive().fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12).background(session.skin.start.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                    .padding(.leading, sizes.favorite).padding(.trailing, 16).padding(.bottom, 13)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 14).fill(Color.pane.opacity(hovered ? 0.71 : 0))
                .shadow(color:Color.black.opacity(hovered ? 0.085 : 0),radius:8,y:3)
        }
        .contentShape(Rectangle()).contextMenu { actions }.onHover { hovered = $0 }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.muted.opacity(hovered ? 0 : 0.14)).frame(height: 1) }
    }
}
