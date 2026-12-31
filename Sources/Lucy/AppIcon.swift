import SwiftUI

/// A record sliding out of its sleeve, drawn on Apple's 1024-point icon grid.
struct AppIcon: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 186, style: .continuous)
        ZStack {
            LinearGradient(colors: [Color(red: 1, green: 0.47, blue: 0.42), Color(red: 0.86, green: 0.16, blue: 0.36)],
                           startPoint: .top, endPoint: .bottom)
            ZStack {
                Circle().fill(Color(white: 0.10))
                ForEach(0..<4) { ring in Circle().stroke(.white.opacity(0.13), lineWidth: 5).padding(CGFloat(34 + ring * 34)) }
                Circle().fill(Color(red: 1, green: 0.80, blue: 0.45)).frame(width: 150)
                Circle().fill(Color(white: 0.10)).frame(width: 30)
            }
            .frame(width: 450).offset(x: 125)
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(white: 0.90)], startPoint: .top, endPoint: .bottom))
                .frame(width: 470, height: 470)
                .overlay(Image(systemName: "music.note").font(.system(size: 250, weight: .semibold))
                    .foregroundStyle(Color(red: 0.90, green: 0.22, blue: 0.38)))
                .shadow(color: .black.opacity(0.35), radius: 24, x: 10, y: 8)
                .offset(x: -90)
        }
        .frame(width: 824, height: 824)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .clear, .black.opacity(0.12)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 5))
        .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
        .frame(width: 1024, height: 1024)
        .environment(\.colorScheme, .light)
    }

    /// Writes every size that `iconutil` needs.
    @MainActor static func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: AppIcon())
                renderer.scale = CGFloat(points * scale) / 1024
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: folder.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
            }
        }
    }
}
