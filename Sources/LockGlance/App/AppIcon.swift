import SwiftUI
import AppKit

/// The app icon, drawn in code: a dusk-gradient squircle with a few glass widget tiles and a lock.
/// Used for the Dock at runtime, and by build-app.sh (`LockGlance --icon <dir>.iconset`) for Finder.
@MainActor
enum AppIcon {
    struct Art: View {
        var body: some View {
            GeometryReader { geo in
                let s = geo.size.width
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.14, blue: 0.36), Color(red: 0.42, green: 0.26, blue: 0.55),
                                                      Color(red: 0.95, green: 0.55, blue: 0.40)],
                                             startPoint: .top, endPoint: .bottom))
                    VStack(spacing: s * 0.05) {
                        HStack(spacing: s * 0.05) {
                            tile(s, w: 0.3, h: 0.3)
                            tile(s, w: 0.3, h: 0.3)
                        }
                        tile(s, w: 0.65, h: 0.12)
                        Image(systemName: "lock.fill")
                            .font(.system(size: s * 0.15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                            .padding(.top, s * 0.02)
                    }
                }
                .frame(width: s, height: s)
            }
            .aspectRatio(1, contentMode: .fit)
        }

        private func tile(_ s: CGFloat, w: CGFloat, h: CGFloat) -> some View {
            RoundedRectangle(cornerRadius: s * min(w, h) * 0.3, style: .continuous)
                .fill(Color.white.opacity(0.24))
                .overlay(RoundedRectangle(cornerRadius: s * min(w, h) * 0.3, style: .continuous).stroke(Color.white.opacity(0.45), lineWidth: max(1, s * 0.006)))
                .frame(width: s * w, height: s * h)
        }
    }

    /// Apple's icon grid: the shape takes about 80 % of the canvas.
    static func image(size: CGFloat) -> NSImage? {
        let view = Art().frame(width: size * 0.8, height: size * 0.8).frame(width: size, height: size)
        let r = ImageRenderer(content: view)
        r.scale = 1
        return r.nsImage
    }

    static func writeIconset(to dir: String) {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = CGFloat(base * scale)
                guard let img = image(size: px), let tiff = img.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { continue }
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try? png.write(to: url.appendingPathComponent(name))
            }
        }
    }
}
