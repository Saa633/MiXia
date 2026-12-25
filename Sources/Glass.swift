import SwiftUI

private struct SkinKey: EnvironmentKey { static let defaultValue = Skin.mist }
extension EnvironmentValues {
    var glassSkin: Skin {
        get { self[SkinKey.self] }
        set { self[SkinKey.self] = newValue }
    }
}

extension Skin {
    private func palette(_ mist: UInt32, _ ocean: UInt32, _ graphite: UInt32, _ violet: UInt32) -> Color {
        switch self {
        case .mist: Color(rgb: mist)
        case .ocean: Color(rgb: ocean)
        case .graphite: Color(rgb: graphite)
        case .violet: Color(rgb: violet)
        }
    }
    var start: Color { palette(0x1bc8a0,0x3fa9f5,0xe0a967,0x8c6cf2) }
    var end: Color { palette(0x2f92e8,0x1d63c2,0xb8772f,0xd06fd8) }
    var deep: Color {
        switch self {
        case .mist: .themed(0x00775f,0x65ecd1)
        case .ocean: .themed(0x145b9a,0x8ecbff)
        case .graphite: .themed(0x744810,0xffd896)
        case .violet: .themed(0x603db8,0xd4b6ff)
        }
    }
    var foreground: Color { self == .graphite ? Color(rgb: 0x241405) : .white }
    var gradient: LinearGradient {
        LinearGradient(colors: [start,end], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var logo: LinearGradient {
        LinearGradient(colors: [palette(0x2fd9b0,0x45b0f7,0xe0b074,0x9b7cff),
                                palette(0x2f92e8,0x1c63c4,0x8e6b4f,0xd96fd3)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var dots: Color { palette(0x2f92e8,0x7cd4ff,0xffe2be,0xffd3b8) }
    var panel: [Color] {
        [palette(0xfff6ef,0x124874,0x40444a,0x4e3a80),palette(0xf6f1ff,0x0c3056,0x272b30,0x322660),
         palette(0xeaf2fb,0x071c36,0x16191d,0x1a163a)]
    }
    var bloom: [Color] {
        [palette(0xffd6ba,0x46b4ff,0xffffff,0xffa480).opacity(self == .mist ? 0.62 : (self == .graphite ? 0.16 : 0.36)),
         palette(0xbcb6ff,0x607aff,0xffc48c,0x6096ff).opacity(self == .mist ? 0.55 : (self == .graphite ? 0.14 : 0.30))]
    }
    var haze: [Color] {
        [palette(0xb4f2e1,0xbfe3ff,0xe6e1da,0xe1d0ff),palette(0xfbe0ce,0xffe9d2,0xf8ede0,0xffd9e4),
         palette(0xd3deff,0xc9d5ff,0xd9dee8,0xcfd8ff)]
    }
    var base: [Color] {
        [palette(0xe2f5ee,0xe3f1fc,0xf2f1ef,0xf2e9fc),palette(0xe8eef8,0xe7ecfa,0xededf0,0xeee6f8),
         palette(0xf8ebe4,0xf4eef7,0xf7f0e8,0xfbeaf0)]
    }
}

struct Aurora: View {
    @Environment(\.glassSkin) var skin
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                LinearGradient(colors: skin.base, startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [skin.haze[2],.clear], center: .init(x:0.8,y:0.98), startRadius: 0, endRadius: w * 0.435)
                RadialGradient(colors: [skin.haze[1],.clear], center: .init(x:0.94,y:0.06), startRadius: 0, endRadius: w * 0.355)
                RadialGradient(colors: [skin.haze[0],.clear], center: .init(x:0.06,y:0.1), startRadius: 0, endRadius: w * 0.40)
                if scheme == .dark {
                    Color(rgb:0x071620).opacity(0.90)
                    RadialGradient(colors: [skin.start.opacity(0.16),.clear], center: .topLeading, startRadius: 0, endRadius: w*0.65)
                    RadialGradient(colors: [skin.end.opacity(0.12),.clear], center: .bottomTrailing, startRadius: 0, endRadius: w*0.58)
                } else { Color.white.opacity(0.51) }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension Color {
    static let pane = themed(0xffffff,0x39444e)
    static let rim = themed(0xffffff,0x536571)
    static let panel = themed(0xf3f7f7,0x1b2831)
    static let secondaryInk = themed(0x44615a,0xb9c9d1)
}

extension View {
    func glassField(radius: CGFloat = 12, active: Bool = false, error: Bool = false, tint: Color) -> some View {
        let edge = error ? Color.warning : tint
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.background(Color.pane.opacity(0.72), in: shape)
            .overlay(shape.strokeBorder(active || error ? edge.opacity(0.92) : Color.fieldEdge,
                                        lineWidth: active || error ? 1.4 : 1).allowsHitTesting(false))
            .background(shape.stroke(edge.opacity(active || error ? 0.15 : 0), lineWidth: 7))
    }

    func glassPill(radius: CGFloat = 12) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.background(Color.pane.opacity(0.56), in: shape)
            .overlay(shape.strokeBorder(Color.rim.opacity(0.85)).allowsHitTesting(false))
    }

    func primarySurface(_ skin: Skin, radius: CGFloat = 12) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.foregroundStyle(skin.foreground)
            .background(shape.fill(skin.gradient).shadow(color: skin.end.opacity(0.24), radius: 9, y: 6))
            .overlay(shape.strokeBorder(.white.opacity(0.25)).allowsHitTesting(false))
    }
}

struct LockPanel: View {
    let skin: Skin
    var mini = false
    private static let images: [Skin: NSImage] = {
        #if FULL
        let directory: URL? = URL(fileURLWithPath: "Resources/Dials", isDirectory: true)
        #else
        let directory = Bundle.main.resourceURL?.appendingPathComponent("Dials")
        #endif
        var images: [Skin: NSImage] = [:]
        for skin in Skin.allCases {
            if let url = directory?.appendingPathComponent(skin.rawValue + ".png") {
                images[skin] = NSImage(contentsOf: url)
            }
        }
        return images
    }()
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let scale = mini ? min(w/108,h/96)*0.18 : min(w/470,h/760,1.25)
            let center = CGPoint(x:w/2, y:h * (mini ? 0.5 : 0.477))
            let base = skin == .mist ? Color(rgb:0x0f2a3c) : Color.white
            ZStack {
                LinearGradient(colors: skin.panel, startPoint: .init(x:0.18,y:0),endPoint:.init(x:0.82,y:1))
                RadialGradient(colors: [skin.bloom[0],.clear], center: .init(x:0.14,y:0.04),startRadius:0,endRadius:w*0.6)
                RadialGradient(colors: [skin.bloom[1],.clear], center: .init(x:0.92,y:0.98),startRadius:0,endRadius:w*0.58)
                if !mini {
                    ForEach([344,460,580,696],id:\.self) { d in
                        Circle().strokeBorder(base.opacity(d == 580 ? 0.15 : 0.10))
                            .frame(width:CGFloat(d)*scale,height:CGFloat(d)*scale).position(center)
                    }
                    dot(6).position(x:center.x+72*scale,y:center.y-340*scale)
                    dot(5).position(x:center.x+210*scale,y:center.y-94*scale)
                    dot(5).position(x:center.x-200*scale,y:center.y+116*scale)
                } else {
                    dot(6).position(x:w-11,y:11)
                }
                if let image = Self.images[skin] {
                    Circle().fill(skin == .mist ? .white : Color(rgb:0x10202a))
                        .frame(width:318*scale,height:318*scale)
                        .shadow(color:skin.dots.opacity(skin == .mist ? 0.21 : 0.14), radius:33*scale)
                        .shadow(color:skin == .mist ? Color(rgb:0x1a3e56).opacity(0.23) : .black.opacity(0.43), radius:24*scale,y:20*scale)
                        .position(center)
                    Image(nsImage:image).resizable().interpolation(.high)
                        .frame(width:520*scale,height:520*scale).position(center)
                }
            }.frame(width:w,height:h).clipped()
        }.accessibilityHidden(true)
    }
    private func dot(_ size: CGFloat) -> some View {
        Circle().fill(skin.dots).frame(width:size,height:size)
            .background(Circle().stroke(skin.dots.opacity(0.15),lineWidth:6))
            .shadow(color:skin.dots,radius:5).shadow(color:skin.dots.opacity(0.7),radius:8)
    }
}
