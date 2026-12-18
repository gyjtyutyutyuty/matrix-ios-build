import SwiftUI
import UIKit

/// The selected player's equipped set as one assembled FFHub GLB.
///
/// The player-intel edge picks the compatible pieces, composes the face paint
/// and merges everything into a single mirrored character. SceneKit therefore
/// shows that export directly instead of mounting individual garments.
struct PlayerOutfitStage: View {
    let outfitURL: URL?
    let isActive: Bool
    var height: CGFloat = 360

    @EnvironmentObject private var prefs: Prefs

    @State private var outfit: WornOutfit?
    @State private var loadedURL: URL?
    @State private var isLoading = false
    @State private var failed = false
    @State private var loadToken = UUID()

    var body: some View {
        ZStack {
            backdrop
            content
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Theme.strokeStrong, lineWidth: 0.8)
        )
        .task(id: outfitURL) {
            await load(force: false)
        }
    }

    private var backdrop: some View {
        ZStack {
            Theme.baseElevated
            RadialGradient(
                colors: [.white.opacity(0.10), .clear],
                center: .init(x: 0.5, y: 0.36),
                startRadius: 4,
                endRadius: 250
            )
            HUDGrid(spacing: 20, lineOpacity: 0.08)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let outfit {
            OutfitSceneRepresentable(
                outfit: outfit,
                reduceMotion: prefs.reduceMotion,
                isActive: isActive,
                onFailure: outfitDidFail
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Modelo 3D del jugador")
            .accessibilityHint("Desliza de lado a lado para girarlo.")
        } else if isLoading {
            VStack(spacing: 10) {
                ProgressView()
                    .tint(Theme.ice)
                Text("Cargando outfit…")
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
            }
            .accessibilityElement(children: .combine)
        } else if outfitURL == nil {
            emptyState(
                symbol: "cube.transparent",
                title: "Sin outfit disponible",
                message: "Este jugador no tiene un modelo 3D disponible.",
                showsRetry: false
            )
        } else if failed {
            emptyState(
                symbol: "exclamationmark.triangle",
                title: "No se pudo cargar el outfit",
                message: "Reintenta para volver a descargar el modelo.",
                showsRetry: true
            )
        }
    }

    private func emptyState(
        symbol: String,
        title: String,
        message: String,
        showsRetry: Bool
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.textMuted)
            Text(title)
                .font(Theme.title(15))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if showsRetry {
                GhostButton(title: "Reintentar", systemImage: "arrow.clockwise") {
                    Task { await load(force: true) }
                }
                .frame(maxWidth: 220)
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 28)
        .accessibilityElement(children: .combine)
    }

    /// The cached file was readable enough to return, but SceneKit rejected
    /// its structure. Drop it so Retry fetches a fresh merge.
    private func outfitDidFail() {
        if let outfitURL {
            GarmentStore.removeCachedOutfit(for: outfitURL)
        }
        outfit = nil
        loadedURL = nil
        failed = true
    }

    @MainActor
    private func load(force: Bool) async {
        guard let outfitURL else {
            loadToken = UUID()
            outfit = nil
            loadedURL = nil
            isLoading = false
            failed = false
            return
        }

        if !force, loadedURL == outfitURL, outfit != nil {
            return
        }

        let token = UUID()
        loadToken = token
        outfit = nil
        loadedURL = nil
        failed = false
        isLoading = true

        do {
            let file = try await GarmentDownloader.shared.downloadOutfit(from: outfitURL)
            guard !Task.isCancelled, loadToken == token else {
                if loadToken == token { isLoading = false }
                return
            }
            loadedURL = outfitURL
            outfit = WornOutfit(id: file.lastPathComponent, url: file)
            isLoading = false
        } catch is CancellationError {
            guard loadToken == token else { return }
            isLoading = false
        } catch {
            guard !Task.isCancelled, loadToken == token else { return }
            isLoading = false
            failed = true
        }
    }
}
