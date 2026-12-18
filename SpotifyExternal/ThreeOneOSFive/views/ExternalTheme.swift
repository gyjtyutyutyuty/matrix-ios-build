import SwiftUI
import UIKit

// MARK: - Project identity

/// The product surface. Bundle identity, App Group and the keychain service
/// all carry the GREGG HACK namespace; the patch container format and the feed
/// host keep their historical names so existing packages still decode.
enum ExternalConfig {
    /// Local build: bundled patches open without a licence round-trip. The
    /// licence machinery is still compiled and still gates remote packages.
    static let localMode = true

    static let brandName = "Spotify External"
    static let brandTagline = "Free Fire TH patch deck"
    static let developerName = "DXNIEL7"
    static let developerInitials = "D7"
    static let targetName = "Free Fire TH"
    static let targetBundleID = "com.dts.freefireth"
    static let targetScheme = "freefireth"
    static let launchVideoName = "externalios"
    static let appGroup = "group.com.gregghack.externalios"
    /// Public player-intel worker used by the outfit lookup.
    static let playerIntelEndpoint = URL(
        string: "https://trystore-player-intel.burgoajustin.workers.dev/api/player-intel/profile"
    )!
}

// MARK: - App mark

/// The app mark: the DXNIEL7 monogram on the green plate, kept as a vector so
/// it stays sharp from the tab bar to the 1024 icon without an asset entry.
struct ExternalMark: View {
    var size: CGFloat = 44
    var plate: Bool = true

    var body: some View {
        ZStack {
            if plate {
                RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.24, green: 0.90, blue: 0.44),
                                Color(red: 0.05, green: 0.60, blue: 0.28)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                    }
            }

            Text(ExternalConfig.developerInitials)
                .font(.system(size: size * 0.40, weight: .black))
                .tracking(-0.6)
                .foregroundStyle(Color(red: 0.012, green: 0.133, blue: 0.055))
                .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Outline-only variant for inline labels and the launch screen.
struct ExternalGlyph: View {
    var size: CGFloat = 24
    var tint: Color = AppPalette.brand

    var body: some View {
        Image(systemName: "arrow.up.right.square")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Buttons

/// Apple's filled capsule: one accent, white type, no gradient, no gloss. The
/// press state dims instead of bouncing.
struct PatchActionButtonStyle: ButtonStyle {
    var filled: Bool = true
    var compact: Bool = false
    var tint: Color = AppPalette.brand

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(
                size: compact ? 13 : 16,
                weight: .semibold
            ))
            .foregroundStyle(filled ? Color.black : AppPalette.textSecondary)
            .padding(.horizontal, compact ? 13 : 20)
            .frame(minHeight: compact ? 30 : 50)
            .background {
                if filled {
                    Capsule().fill(tint)
                } else {
                    Capsule().fill(AppPalette.raised)
                }
            }
            .opacity(configuration.isPressed ? 0.62 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The apply affordance used on every patch row and on the home stage. Off is
/// a filled blue capsule; applied is a neutral capsule so the active state does
/// not compete with the action.
struct PatchApplyButton: View {
    let isOn: Bool
    var isBusy: Bool = false
    /// Rows use the compact capsule; the action panel uses the 50-point control.
    var compact: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.black)
                }
                Text(isOn ? "Applied" : "Apply")
            }
        }
        .buttonStyle(PatchActionButtonStyle(filled: !isOn, compact: compact))
        .disabled(isBusy)
        .accessibilityLabel(isOn ? "Applied" : "Apply patch")
    }
}

// MARK: - Surfaces

/// Inset-grouped card: a raised fill on the black page, hairline border, no
/// decorative glow. `selected` swaps the border for the accent.
struct ExternalCardModifier: ViewModifier {
    var radius: CGFloat = 18
    var selected: Bool = false

    func body(content: Content) -> some View {
        content
            .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        selected ? AppPalette.brand.opacity(0.90) : AppPalette.hairline.opacity(0.70),
                        lineWidth: selected ? 1.5 : 0.5
                    )
            }
    }
}

extension View {
    func externalCard(radius: CGFloat = 18, selected: Bool = false) -> some View {
        modifier(ExternalCardModifier(radius: radius, selected: selected))
    }
}

/// Grouped-list section header, sentence case, secondary colour.
struct ExternalSectionLabel: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppPalette.textPrimary)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(AppPalette.textTertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
