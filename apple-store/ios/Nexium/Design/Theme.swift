import SwiftUI

/// NEXIUM design tokens. Near-black base, chrome monochrome accent lifted from
/// the app mark: white, silver, graphite. Everything else is spacing and blur.
enum Theme {
    // MARK: - Color

    static let base = Color(hex: 0x060607)
    static let baseElevated = Color(hex: 0x0E0F12)
    static let surface = Color.white.opacity(0.045)
    static let surfaceStrong = Color.white.opacity(0.075)
    static let stroke = Color.white.opacity(0.085)
    static let strokeStrong = Color.white.opacity(0.16)

    static let blue = Color(hex: 0xE8ECF1)
    static let blueDeep = Color(hex: 0x8D95A0)
    static let ice = Color(hex: 0xFFFFFF)
    static let danger = Color(hex: 0xD9DEE5)
    static let success = Color(hex: 0xE8ECF1)

    /// Dark ink used on top of chrome fills.
    static let onChrome = Color(hex: 0x0A0B0D)

    static let text = Color.white.opacity(0.94)
    static let textMuted = Color.white.opacity(0.66)
    static let textFaint = Color.white.opacity(0.46)

    // MARK: - Metrics

    static let gutter: CGFloat = 20
    static let cardRadius: CGFloat = 26
    static let tileRadius: CGFloat = 20
    static let pillRadius: CGFloat = 999

    // MARK: - Gradients

    static var blueGradient: LinearGradient {
        LinearGradient(colors: [blue, blueDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var iceGradient: LinearGradient {
        LinearGradient(colors: [ice, blue], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var cardGradient: LinearGradient {
        LinearGradient(
            colors: [Color.white.opacity(0.07), Color.white.opacity(0.025)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var chromeGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white, location: 0.0),
                .init(color: Color(hex: 0xF4F6F9), location: 0.24),
                .init(color: Color(hex: 0xCCD2DA), location: 0.48),
                .init(color: Color(hex: 0x97A0AA), location: 0.66),
                .init(color: Color(hex: 0xEEF1F5), location: 0.88),
                .init(color: .white, location: 1.0),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Type

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

extension View {
    func nxCard(padding: CGFloat = 18, radius: CGFloat = Theme.cardRadius) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.cardGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
    }

    func nxGlow(_ color: Color = Theme.blue, radius: CGFloat = 22, opacity: Double = 0.45) -> some View {
        shadow(color: color.opacity(opacity), radius: radius, x: 0, y: 8)
    }

    func nxSquircle(_ radius: CGFloat = 22) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Shared press treatment: slight scale, no bounce, no sound.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: configuration.isPressed)
    }
}
