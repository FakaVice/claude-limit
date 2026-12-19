// Identidad visual: paleta Claude, mascota y anillo de progreso.

import SwiftUI

extension Color {
    static let claude = Color(red: 0.851, green: 0.467, blue: 0.341)          // terracota
    static let claudeAmber = Color(red: 0.93, green: 0.68, blue: 0.25)
    static let claudeRed = Color(red: 0.86, green: 0.30, blue: 0.27)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static let paper = dynamic(light: 0xFAF9F5, dark: 0x262624)   // fondo marfil / carbón
    static let card = dynamic(light: 0xFFFFFF, dark: 0x30302E)
    static let ink = dynamic(light: 0x141413, dark: 0xFAF9F5)
    static let inkSoft = dynamic(light: 0x73726C, dark: 0xA6A59F)
    static let hairline = dynamic(light: 0xE8E6DC, dark: 0x41413E)

    static func usage(_ percent: Double) -> Color {
        percent >= 90 ? .claudeRed : percent >= 70 ? .claudeAmber : .claude
    }
}

enum Mascot {
    // X = cuerpo, . = transparente (ojos y fondo)
    static let grid: [String] = [
        "..XXXXXXXXXXXX..",
        "..XXXXXXXXXXXX..",
        "..XX.XXXXXX.XX..",
        "XXXX.XXXXXX.XXXX",
        "XXXXXXXXXXXXXXXX",
        "..XXXXXXXXXXXX..",
        "..XXXXXXXXXXXX..",
        "...X.X....X.X...",
        "...X.X....X.X...",
    ]

    static func size(pixel: CGFloat) -> CGSize {
        CGSize(width: CGFloat(grid[0].count) * pixel, height: CGFloat(grid.count) * pixel)
    }

    static func path(pixel: CGFloat) -> Path {
        var p = Path()
        for (r, row) in grid.enumerated() {
            for (c, ch) in row.enumerated() where ch == "X" {
                p.addRect(CGRect(x: CGFloat(c) * pixel, y: CGFloat(r) * pixel, width: pixel, height: pixel))
            }
        }
        return p
    }

    /// Imagen para la barra de menús.
    static func image(pixel: CGFloat = 1.5) -> NSImage {
        let size = size(pixel: pixel)
        let img = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(path(pixel: pixel).cgPath)
            ctx.setFillColor(CGColor(srgbRed: 0.851, green: 0.467, blue: 0.341, alpha: 1))
            ctx.fillPath()
            return true
        }
        img.isTemplate = false
        return img
    }
}

struct MascotView: View {
    var pixel: CGFloat = 1.5
    var body: some View {
        Mascot.path(pixel: pixel)
            .fill(Color.claude)
            .frame(width: Mascot.size(pixel: pixel).width, height: Mascot.size(pixel: pixel).height)
    }
}

struct Ring: View {
    var percent: Double?
    var width: CGFloat
    var track: Color = .hairline

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: width)
            if let p = percent, p > 0 {
                Circle()
                    .trim(from: 0, to: min(p / 100, 1))
                    .stroke(Color.usage(p), style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(width / 2)
    }
}
