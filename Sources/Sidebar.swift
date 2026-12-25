import SwiftUI

struct GroupStyle {
    let symbol: String
    let tint: Color
    init(_ name: String) {
        switch name {
        case "个人": (symbol, tint) = ("person", .themed(0x2470d4,0x8fbaff))
        case "工作": (symbol, tint) = ("briefcase", .tealInk)
        case "开发": (symbol, tint) = ("chevron.left.forwardslash.chevron.right", .themed(0x7354b6, 0xc0a7fa))
        case "社交": (symbol, tint) = ("bubble.left.and.bubble.right", .themed(0xb34a72, 0xff96bb))
        case "财务": (symbol, tint) = ("creditcard", .themed(0x9c621b, 0xf7bf73))
        case "其他": (symbol, tint) = ("square.grid.2x2", .muted)
        default: (symbol, tint) = ("folder", .tealInk)
        }
    }
}

struct SidebarEntry: View {
    @Environment(\.glassSkin) private var skin
    let icon: String
    let title: String
    let count: Int?
    let selected: Bool
    let tint: Color
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 14, weight: .medium))
                    .frame(width: 17).foregroundStyle(selected ? skin.deep : tint)
                Text(title).font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                if let count {
                    Text(String(count)).font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(selected ? skin.deep : Color.muted)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .foregroundStyle(selected ? skin.deep : Color.secondaryInk)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.pane.opacity(selected ? 0.88 : over ? 0.52 : 0))
                    .shadow(color: selected ? .black.opacity(0.09) : .clear, radius: 5, y: 2)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { over = $0 }
            .accessibilityLabel(count.map { "\(title)，\($0) 条记录" } ?? title)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct Sidebar: View {
    @ObservedObject var session: Session
    func entry(_ group: SectionFilter, _ icon: String, _ count: Int?, tint: Color = .secondaryInk) -> some View {
        SidebarEntry(icon: icon, title: group.name, count: count, selected: session.filter == group, tint: tint) {
            session.filter = group
            session.query = ""
        }
    }
    var body: some View {
        let keys = session.items.filter(\.isKey).count
        let categoryCounts = session.categoryCounts
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Mark(size: 34).shadow(color: session.skin.end.opacity(0.22), radius: 6, y: 5)
                Text("密匣").font(.system(size: 19, weight: .bold)).tracking(0.65).foregroundStyle(Color.ink)
            }.padding(.top, 47).padding(.leading, 5).padding(.bottom, 22)
            VStack(spacing: 2) {
                entry(.all, "square.grid.2x2", session.items.count)
                entry(.logins, "at", session.items.count - keys)
                entry(.apiKeys, "key", keys)
                entry(.favorites, "star", session.items.filter(\.favorite).count)
            }
            Rectangle().fill(Color.muted.opacity(0.15)).frame(height: 1).padding(.horizontal, 6).padding(.vertical, 16)
            Text("分类").font(.system(size: 11.8, weight: .semibold)).foregroundStyle(Color.muted)
                .padding(.leading, 10).padding(.bottom, 14)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(session.categories, id: \.self) { name in
                        let style = GroupStyle(name)
                        entry(.category(name), style.symbol, categoryCounts[name], tint: style.tint)
                    }
                }.padding(.vertical, 5)
            }.scrollIndicators(.hidden)
            HStack {
                Button { session.lock() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lock")
                        Text("锁定")
                        Text("⌘ L").font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 5).padding(.vertical, 3).glassPill(radius: 5)
                    }.font(.system(size: 13, weight: .medium)).foregroundStyle(Color.secondaryInk)
                        .frame(height: 32).contentShape(Rectangle())
                }.buttonStyle(.plain).help("锁定密码库（⌘L）")
                Spacer()
                IconControl("gearshape", "密码库设置", tint: session.menuOpen ? session.skin.deep : .secondaryInk, size: 15) {
                    session.revealed = nil
                    session.menuOpen.toggle()
                }.background(Color.pane.opacity(session.menuOpen ? 0.95 : 0), in: RoundedRectangle(cornerRadius: 10))
            }.padding(.leading, 10).padding(.top, 4).padding(.bottom, 19)
        }
        .padding(.horizontal, 15).frame(width: 236)
        .background(Color.pane.opacity(0.31))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.muted.opacity(0.13)).frame(width: 1) }
    }
}
