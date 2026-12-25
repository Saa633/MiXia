import SwiftUI

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }

    static func themed(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let n = isDark ? dark : light
            return NSColor(srgbRed: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
                           blue: CGFloat(n & 255) / 255, alpha: 1)
        })
    }
    static let canvas = themed(0xffffff, 0x191e24)
    static let sidebar = themed(0xf4f7f8, 0x12171c)
    static let surface = themed(0xf5f7f9, 0x232b33)
    static let ink = themed(0x0f221d, 0xf1f6fa)
    static let muted = themed(0x607b73, 0xacbbc6)
    static let hairline = themed(0xdee9e6, 0x343f48)
    static let fieldEdge = themed(0xd0dfda, 0x4b5863)
    static let tealInk = themed(0x007967, 0x61dfcd)
    static let aqua = Color(rgb: 0x68edd4)
    static let action = themed(0x007967, 0x08796f)
    static let selected = themed(0xd2efe8, 0x153e3a)
    static let warning = themed(0xb63230, 0xff9086)
}

struct Keyhole: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 0.74, rect.height)
        let x = rect.midX, y = rect.midY - s / 2
        var p = Path()
        p.addArc(center: CGPoint(x: x, y: y + 0.34*s), radius: 0.34*s, startAngle: .degrees(110),
                 endAngle: .degrees(430), clockwise: false)
        p.addLine(to: CGPoint(x: x + s*0.17, y: y + s*0.94))
        p.addQuadCurve(to: CGPoint(x: x + s*0.12, y: y+s), control: CGPoint(x: x + s*0.18, y: y+s))
        p.addLine(to: CGPoint(x: x - s*0.12, y: y+s))
        p.addQuadCurve(to: CGPoint(x: x - s*0.17, y: y + s*0.94), control: CGPoint(x: x - s*0.18, y: y+s))
        p.closeSubpath()
        return p
    }
}

struct Mark: View {
    @Environment(\.glassSkin) private var skin
    var size: CGFloat = 36
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
        ZStack {
            shape.fill(skin.logo)
            shape.strokeBorder(.white.opacity(0.42), lineWidth: size * 0.02)
            Keyhole().fill(.white).frame(width: size * 0.33, height: size * 0.42)
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct ActionStyle: ButtonStyle {
    @Environment(\.glassSkin) private var skin
    var height: CGFloat = 38
    var quiet = false
    @Environment(\.isEnabled) var enabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .foregroundStyle(quiet ? Color.secondaryInk : skin.foreground)
            .padding(.horizontal, 15).frame(height: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: height >= 46 ? 14 : 11)
                if quiet { shape.fill(Color.muted.opacity(0.1)) }
                else { shape.fill(skin.gradient).shadow(color: skin.end.opacity(0.27), radius: height >= 46 ? 13 : 7, y: 6) }
            }
            .brightness(configuration.isPressed ? -0.08 : hovered ? 0.04 : 0)
            .opacity(enabled ? 1 : 0.55)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

struct IconControl: View {
    @Environment(\.glassSkin) private var skin
    let symbol: String
    let label: String
    var tint: Color = .muted
    var size: CGFloat = 14
    var action: () -> Void
    @State private var over = false
    init(_ symbol: String, _ label: String, tint: Color = .muted, size: CGFloat = 14,
         action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.tint = tint
        self.size = size
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .medium))
                .foregroundStyle(over ? skin.deep : tint)
                .frame(width: 30, height: 30)
                .background(over ? skin.start.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label).onHover { over = $0 }
    }
}

struct FieldBox<Content: View>: View {
    @Environment(\.glassSkin) private var skin
    let label: String
    var active = false
    var error = false
    var height: CGFloat = 43
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12.7, weight: .semibold)).foregroundStyle(Color.ink)
            HStack(spacing: 4) { content() }
                .textFieldStyle(.plain).font(.system(size: 14)).foregroundStyle(Color.ink)
                .padding(.horizontal, 12).frame(height: height)
                .glassField(radius: height >= 48 ? 14 : 12, active: active, error: error, tint: skin.start)
        }
    }
}

struct InlineError: View {
    let value: String?
    var body: some View {
        if let value {
            Label(value, systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(Color.warning).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
