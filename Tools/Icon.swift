import SwiftUI
import AppKit

@main struct IconGenerator {
    @MainActor static func main() throws {
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let size = CGFloat(base * scale)
                let art = Mark(size: size * 0.82)
                    .shadow(color: .black.opacity(0.24), radius: size * 0.022, y: size * 0.018)
                    .frame(width: size, height: size)
                let renderer = ImageRenderer(content: art)
                renderer.scale = 1
                guard let cg = renderer.cgImage else { fatalError("Unable to render") }
                let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
                let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
                try data.write(to: URL(fileURLWithPath: "build/MiXia.iconset/\(name)"))
            }
        }
    }
}
