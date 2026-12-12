import SwiftUI

// MARK: - Brand

struct EntryEmblem: View {
    @State private var pulse = false

    var body: some View {
        Image("NexiumIcon")
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Theme.ice.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Theme.ice.opacity(pulse ? 0.34 : 0.16), radius: pulse ? 32 : 16)
            .shadow(color: Theme.blue.opacity(pulse ? 0.42 : 0.22), radius: pulse ? 20 : 10)
            .scaleEffect(pulse ? 1.012 : 0.988)
            .animation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true), value: pulse)
            .onAppear { pulse = true }
    }
}

struct NexiumMark: View {
    var size: CGFloat = 28

    var body: some View {
        Image("NexiumMark")
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(Theme.ice)
            .nxGlow(Theme.blue, radius: 10, opacity: 0.5)
    }
}

struct Wordmark: View {
    var compact = false

    var body: some View {
        HStack(spacing: 10) {
            NexiumMark(size: compact ? 22 : 28)
            VStack(alignment: .leading, spacing: -2) {
                Text("NEXIUM")
                    .font(Theme.display(compact ? 17 : 21))
                    .tracking(1.6)
                    .foregroundStyle(Theme.text)
                Text("EXTERNAL")
                    .font(Theme.body(compact ? 8 : 9, weight: .semibold))
                    .tracking(3)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nexium External")
    }
}

// MARK: - Chrome

struct Pill: View {
    let text: String
    var tint: Color = Theme.blue
    var filled = false

    var body: some View {
        Text(text.uppercased())
            .font(Theme.body(10, weight: .heavy))
            .tracking(1.2)
            .foregroundStyle(filled ? Color.black : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(filled ? tint : tint.opacity(0.14))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(tint.opacity(filled ? 0 : 0.4), lineWidth: 1)
                    )
            )
    }
}

struct ScreenHeader: View {
    let eyebrow: String
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased())
                .font(Theme.body(10, weight: .bold))
                .tracking(2.4)
                .foregroundStyle(Theme.blue)
            Text(title)
                .font(Theme.display(30))
                .foregroundStyle(Theme.text)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionHeader: View {
    let title: String
    var action: String?
    var onAction: (() -> Void)?

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(Theme.body(11, weight: .heavy))
                .tracking(1.8)
                .foregroundStyle(Theme.textMuted)
            Spacer()
            if let action {
                Button(action: { onAction?(); Haptics.tap() }) {
                    Text(action)
                        .font(Theme.body(11, weight: .semibold))
                        .foregroundStyle(Theme.blue)
                }
                .buttonStyle(PressStyle())
            }
        }
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    let title: String
    var systemImage: String?
    var busy = false
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button {
            guard enabled, !busy else { return }
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView()
                        .tint(.black)
                        .scaleEffect(0.8)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .bold))
                }
                Text(title)
                    .font(Theme.body(15, weight: .heavy))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .foregroundStyle(Color.black)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.iceGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.white.opacity(0.35), lineWidth: 0.8)
                    )
            )
            .opacity(enabled ? 1 : 0.45)
            .nxGlow(Theme.blue, radius: 18, opacity: enabled ? 0.5 : 0)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled || busy)
    }
}

struct GhostButton: View {
    let title: String
    var systemImage: String?
    var tint: Color = Theme.text

    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(title)
                    .font(Theme.body(13, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .foregroundStyle(tint)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Data display

struct StatTile: View {
    let label: String
    let value: String
    var detail: String?
    var accent: Color = Theme.blue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased())
                .font(Theme.body(9, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(Theme.textMuted)
            Text(value)
                .font(Theme.display(24))
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(Theme.body(10))
                    .foregroundStyle(accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }
}

struct MeterBar: View {
    let fraction: Double
    var tint: Color = Theme.blue

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [tint, Theme.ice], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, geometry.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 6)
    }
}

struct RankBadge: View {
    let tier: RankTier
    var size: CGFloat = 84

    var body: some View {
        Image(tier.asset)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(Theme.blue.opacity(0.16))
                    .blur(radius: 18)
                    .opacity(0.9)
            )
            .accessibilityLabel("Rango \(tier.name)")
    }
}

struct DividerLine: View {
    var body: some View {
        Rectangle()
            .fill(Theme.stroke)
            .frame(height: 1)
    }
}

struct KeyRow: View {
    let label: String
    let value: String
    var mono = false
    var valueColor: Color = Theme.text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(Theme.body(12))
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? Theme.mono(12) : Theme.body(12, weight: .semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

// MARK: - Toast

struct Toast: Identifiable, Equatable {
    enum Kind {
        case info, success, error
    }

    let id = UUID()
    let text: String
    let kind: Kind

    var tint: Color {
        switch kind {
        case .info: return Theme.blue
        case .success: return Theme.success
        case .error: return Theme.danger
        }
    }

    var symbol: String {
        switch kind {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }
}

struct ToastOverlay: View {
    let toast: Toast?

    var body: some View {
        VStack {
            Spacer()
            if let toast {
                HStack(spacing: 10) {
                    Image(systemName: toast.symbol)
                        .foregroundStyle(toast.tint)
                    Text(toast.text)
                        .font(Theme.body(13, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    Capsule(style: .continuous)
                        .fill(Theme.baseElevated.opacity(0.96))
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(toast.tint.opacity(0.45), lineWidth: 1)
                        )
                )
                .padding(.bottom, 108)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: toast)
        .allowsHitTesting(false)
    }
}

// MARK: - Layout

struct ScreenScroll<Content: View>: View {
    var topPadding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, topPadding)
            .padding(.bottom, 128)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
