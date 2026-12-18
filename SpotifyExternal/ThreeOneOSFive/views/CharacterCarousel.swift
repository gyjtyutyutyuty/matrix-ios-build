import SceneKit
import SwiftUI
import UIKit

/// A dedicated 3D bay: the same SceneKit meshes the hero uses, but framed as a
/// character select so both models can be inspected without leaving Home.
struct CharacterCarousel: View {
    @Binding var selection: HeroCharacterModel

    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 12) {
            ExternalSectionLabel(text: "3D characters", trailing: "\(HeroCharacterModel.allCases.count) models")

            ZStack(alignment: .bottom) {
                RadialGradient(
                    colors: [Color.white.opacity(0.07), .clear],
                    center: .center,
                    startRadius: 8,
                    endRadius: 190
                )
                .allowsHitTesting(false)

                CharacterStageView(
                    model: selection,
                    reduceMotion: reduceMotion,
                    isActive: scenePhase == .active && appeared,
                    turntable: false
                )
                .frame(height: 268)
                .accessibilityLabel("\(selection.displayName) 3D model")

                LinearGradient(
                    colors: [.clear, AppPalette.surface.opacity(0.95)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .frame(height: 88)
                .allowsHitTesting(false)

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selection.displayName)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(AppPalette.textPrimary)
                        Text("Drag to rotate")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Text("3D")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppPalette.textSecondary)
                        .padding(.horizontal, 9)
                        .frame(minHeight: 22)
                        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                }
                .padding(14)
            }
            .frame(height: 286)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.panel, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.panel, style: .continuous)
                    .strokeBorder(AppPalette.hairline.opacity(0.70), lineWidth: 0.5)
            }

            HStack(spacing: 8) {
                ForEach(HeroCharacterModel.allCases) { model in
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
                            selection = model
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: selection == model ? "cube.fill" : "cube")
                            Text(model.shortName)
                        }
                    }
                    .buttonStyle(PatchActionButtonStyle(
                        filled: selection == model,
                        compact: true
                    ))
                    .accessibilityLabel("Show \(model.displayName)")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .externalCard(radius: AppRadius.panel)
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
    }
}
