import SwiftUI
import UIKit

enum AppTheme {
    static let accent = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1.00, green: 0.65, blue: 0.28, alpha: 1.00)
                : UIColor(red: 0.92, green: 0.47, blue: 0.16, alpha: 1.00)
        }
    )
    static let glow = Color(red: 1.00, green: 0.47, blue: 0.13)
    static let orangeDark = Color(red: 0.16, green: 0.09, blue: 0.06)
    static let pageBackground = Color.black.opacity(0.94)
    static let consoleBackground = Color.black.opacity(0.42)
    static let pageInset: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 28
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 32
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
}

struct BlazedInterfaceBackground: View {
    @State private var particleDrift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(0.9).ignoresSafeArea()

            RadialGradient(
                colors: [AppTheme.accent.opacity(0.34), AppTheme.orangeDark.opacity(0.82), Color.black],
                center: .center,
                startRadius: 40,
                endRadius: 500
            )
            .ignoresSafeArea()

            ForEach(0..<24) { index in
                let x = CGFloat((index * 31) % 100) / 100.0
                let y = CGFloat((index * 17) % 100) / 100.0
                let diameter = CGFloat(2 + (index % 4))
                Circle()
                    .fill(AppTheme.glow.opacity(index.isMultiple(of: 3) ? 0.62 : 0.34))
                    .frame(width: diameter, height: diameter)
                    .position(x: UIScreen.main.bounds.width * x, y: UIScreen.main.bounds.height * y)
                    .offset(
                        x: particleDrift ? CGFloat((index % 5) - 2) * 5 : 0,
                        y: particleDrift ? CGFloat((index % 7) - 3) * 7 : 0
                    )
                    .opacity(particleDrift ? 0.68 : 0.3)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 3.0 + Double(index % 4))
                            .repeatForever(autoreverses: true)
                            .delay(Double(index % 8) * 0.1),
                        value: particleDrift
                    )
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            particleDrift = true
        }
    }
}

struct BlazeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.48 : 0.34))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppTheme.glow.opacity(configuration.isPressed ? 0.95 : 0.65), lineWidth: 1.2)
            )
            .modifier(BlazePulseGlow())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeInOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct BlazePulseButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .modifier(BlazePulseGlow())
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct BlazePulseGlow: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .shadow(color: AppTheme.glow.opacity(pulse ? 0.42 : 0.16), radius: pulse ? 13 : 5)
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.15).repeatForever(autoreverses: true), value: pulse)
            .onAppear {
                guard !reduceMotion else { return }
                pulse = true
            }
    }
}

struct AnimatedBrandTitle: View {
    var title = "BLAZED X"
    var subtitle: String? = nil
    var alignment: HorizontalAlignment = .leading
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var illuminated = false

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(title)
                .font(.system(size: subtitle == nil ? 16 : 23, weight: .black, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(1.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .foregroundStyle(
            LinearGradient(
                colors: illuminated
                    ? [.white, AppTheme.glow, .white]
                    : [AppTheme.glow, .white],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .shadow(color: AppTheme.glow.opacity(illuminated ? 0.85 : 0.3),
                radius: illuminated ? 13 : 4)
        .onAppear {
            guard !reduceMotion else { illuminated = true; return }
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: true)) {
                illuminated = true
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BlazedBrandArtwork: View {
    var size: CGFloat = 68

    var body: some View {
        Image("BlazedXLogo")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                    .stroke(AppTheme.glow.opacity(0.72), lineWidth: 1)
            )
            .shadow(color: AppTheme.glow.opacity(0.35), radius: 10)
            .accessibilityLabel("BLAZED X")
    }
}

struct AppRowIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent
    var symbolSize: CGFloat = AppTheme.rowIconSize
    var frameSize: CGFloat = AppTheme.rowIconFrame

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: frameSize, height: frameSize)
        .accessibilityHidden(true)
    }
}

struct AppSearchField: View {
    @Binding var text: String
    let prompt: String
    let clearLabel: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 36)
        .background(
            Color(uiColor: .secondarySystemFill),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .padding(.horizontal, AppTheme.pageInset)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AppLogo: View {
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let icon = UIImage(named: "AppIcon60x60")
                ?? Bundle.main.path(forResource: "AppIcon60x60@2x", ofType: "png").flatMap(UIImage.init(contentsOfFile:))
                ?? UIImage(named: "AppIcon") {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "slider.horizontal.3")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}
