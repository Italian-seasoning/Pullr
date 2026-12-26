import SwiftUI

struct PullrMark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width / 32
            for (index, y) in [3.0, 14.0].enumerated() {
                var path = Path()
                path.move(to: CGPoint(x: w * 3, y: w * y))
                path.addLine(to: CGPoint(x: w * 16, y: w * (y + 9)))
                path.addLine(to: CGPoint(x: w * 29, y: w * y))
                context.stroke(path, with: .color(AppTheme.subtleAccent.opacity(index == 0 ? 0.55 : 1)),
                               style: StrokeStyle(lineWidth: w * 6, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// Stable artwork for missing thumbnails. No requests to third-party image services.
struct LandscapeCover: View {
    let seed: String

    var body: some View {
        Canvas { context, size in
            let hash = seed.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
            let variant = Int(hash % 5)
            let hues = [0.49, 0.60, 0.73, 0.025, 0.55]
            let hue = hues[variant]
            let w = size.width, h = size.height
            func color(_ shift: Double, _ saturation: Double, _ value: Double) -> Color {
                Color(hue: (hue + shift + 1).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: value)
            }
            let sky = Gradient(colors: [color(0.07, 0.7, 0.46), color(0, 0.48, 0.96), color(-0.08, 0.27, 1)])
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.85)))
            let sunX = w * (0.2 + CGFloat((hash >> 6) % 60) / 100)
            let radius = h * (variant == 1 ? 0.22 : 0.15)
            let disc = CGRect(x: sunX - radius, y: h * 0.4 - radius, width: 2 * radius, height: 2 * radius)
            context.fill(Path(ellipseIn: disc), with: .color(Color(red: 1, green: 0.93, blue: 0.75)))
            for layer in 0..<4 {
                let level = h * (0.49 + CGFloat(layer) * 0.126)
                let phase = Double((hash >> 9) % 60) * 0.1 + Double(layer) * 1.8
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                for i in 0...64 {
                    let t = Double(i) / 64
                    let wave = sin(t * 5 + phase) * 0.11 + sin(t * 13 - phase) * 0.042
                    let height = level + h * (wave + cos(t * 24 + phase) * 0.012)
                    ridge.addLine(to: CGPoint(x: w * t, y: height))
                }
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                let ink = color(0.028 * Double(layer), 0.49 + Double(layer) * 0.07, 0.66 - Double(layer) * 0.16)
                context.fill(ridge, with: .color(ink))
            }
        }
        .accessibilityHidden(true)
    }
}

struct LibraryAction: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(primary ? AppTheme.ink : AppTheme.primaryText)
            .padding(.horizontal, 13)
            .frame(height: 34)
            .background(primary ? AppTheme.subtleAccent : AppTheme.controlFill,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(!isEnabled ? 0.48 : (configuration.isPressed ? 0.68 : 1))
            .contentShape(Rectangle())
    }
}
