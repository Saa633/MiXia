import SwiftUI

struct ServiceTile: View {
    let name: String
    var size: CGFloat = 30
    private var badge: (String, UInt32) {
        switch Provider.named(name) {
        case .openAI: return ("O",0x09a384)
        case .deepSeek: return ("D",0x4e68ff)
        case .anthropic: return ("A",0xdf7854)
        case .gemini: return ("G",0x4082fa)
        case .openRouter: return ("O",0x252832)
        case .azure: return ("A",0x0078d4)
        case nil:
            if name.localizedCaseInsensitiveContains("kimi") || name.contains("月之暗面") { return ("K",0x111318) }
            if name.localizedCaseInsensitiveContains("qwen") || name.contains("百炼") { return ("Q",0xf27700) }
            let colors: [UInt32] = [0x138d7e,0x4272cb,0x7452b3,0x287b92,0xb57920,0xb34c68]
            return (String(name.prefix(1)).uppercased(),colors[name.utf8.reduce(0) { ($0 * 31 + Int($1)) % colors.count }])
        }
    }
    var body: some View {
        let tile = badge
        let shape = RoundedRectangle(cornerRadius: size * 0.32)
        Text(verbatim: tile.0).font(.system(size: size*0.44, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.54).frame(width:size,height:size)
            .foregroundStyle(.white).background(Color(rgb: tile.1), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.35),lineWidth:0.6))
            .shadow(color:.black.opacity(0.10), radius:2, y:2).accessibilityHidden(true)
    }
}

struct CopyButton: View {
    @ObservedObject var session: Session
    let item: Account
    let field: CopyField
    var draft = false
    @State private var over = false
    private var label: String {
        switch field {
        case .endpoint: return "复制 Base URL" + (draft ? "" : "\n" + item.website)
        case .secret: return "复制" + item.secretLabel
        case .identifier: return "复制" + item.identifierLabel
        case .model: return "复制" + item.modelLabel
        }
    }

    var body: some View {
        let done = session.copied == CopyMark(id: item.id, field: field)
        let skin = session.skin
        Button {
            if draft { session.copyDraft(item, field) }
            else { session.copy(item, field) }
        } label: {
            Image(systemName: done ? "checkmark" : (field == .endpoint && !draft ? "link" : "doc.on.doc"))
                .font(.system(size: done ? 13 : 12.5, weight: done ? .bold : .medium))
                .foregroundStyle(done ? skin.foreground : over ? skin.deep : Color.muted)
                .frame(width: 27, height: 27)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 8)
                    if done { shape.fill(skin.gradient).shadow(color:skin.end.opacity(0.3),radius:5,y:3) }
                    else if over { shape.fill(skin.start.opacity(0.16)) }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
            .help(done ? "已复制" : label).accessibilityLabel(done ? "已复制" : label)
    }
}

struct RevealControl: View {
    @ObservedObject var session: Session
    let item: Account
    var highlighted = false
    var body: some View {
        let visible = session.revealed == item.id
        HStack(spacing: 4) {
            if visible {
                Text("\(session.secondsLeft)s").monospacedDigit().font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(session.skin.deep).padding(.horizontal, 6).padding(.vertical, 3)
                    .background(session.skin.start.opacity(0.16), in: Capsule())
            }
            IconControl(visible ? "eye.slash" : "eye", (visible ? "隐藏" : "查看") + item.secretLabel,
                        tint: visible || highlighted ? session.skin.deep : .muted, size: 13) {
                session.toggleReveal(item.id)
            }.background(session.skin.start.opacity(visible || highlighted ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
