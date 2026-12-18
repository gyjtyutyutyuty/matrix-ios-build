import SwiftUI

/// Inicio, rebuilt from the web panel: one stage with the bunny, the AIM pills
/// floating around it, then the HOLO card, the control card and the wardrobe
/// row. Same order, same chrome, same copy as `apple-store/index.html`.
struct HomeHeroStage: View {
    var busyPatch: String?
    var onPatch: (String) -> Void
    var onAvatar: () -> Void
    var onKey: () -> Void
    var outfitURL: URL? = nil
    var avatarURL: URL? = nil
    var outfitNickname: String? = nil
    var reduceMotion: Bool = false
    var isActive: Bool = true

    @State private var outfit: WornOutfit?
    @State private var outfitLoading = false
    @State private var outfitFailed = false
    @State private var outfitToken = UUID()
    @State private var loadedOutfitURL: URL?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height

            ZStack {
                stageBackground

                if let outfit {
                    OutfitSceneRepresentable(
                        outfit: outfit,
                        reduceMotion: reduceMotion,
                        isActive: isActive,
                        onFailure: outfitDidFail
                    )
                    .frame(height: height * 0.74)
                    .padding(.horizontal, 10)
                    .offset(y: height * 0.01)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Modelo 3D de \(outfitNickname ?? "jugador")")
                    .accessibilityHint("Desliza de lado a lado para girarlo.")
                } else {
                    Image("BunnyPoster")
                        .resizable()
                        .scaledToFit()
                        .frame(height: height * 0.66)
                        .shadow(color: .white.opacity(0.22), radius: 26)
                        .offset(y: height * 0.02)
                }

                pedestal
                    .offset(y: height * 0.30)

                readouts
                    .offset(y: height * 0.20)

                telemetry
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 64)

                topBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.horizontal, 12)
                    .padding(.top, 12)

                pill(id: "head", title: "CABEZA", symbol: "scope")
                    .position(x: width * 0.20, y: height * 0.30)
                pill(id: "drag", title: "DRAG", symbol: "arrow.up")
                    .position(x: width * 0.17, y: height * 0.50)
                pill(id: "neck", title: "CUELLO", symbol: "pin")
                    .position(x: width * 0.78, y: height * 0.38)
                pill(id: "pecho", title: "PECHO", symbol: "tshirt.fill")
                    .position(x: width * 0.80, y: height * 0.60)

                wardrobeChips
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
        }
        .frame(height: 440)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white.opacity(0.24), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.55), radius: 26, y: 14)
        .task(id: outfitURL) {
            await syncOutfit(force: false)
        }
    }

    // MARK: - Outfit

    /// Keeps Home on the same assembled GLB the player-intel screen exposes.
    /// When there is no selected player or the download fails, the bundled
    /// poster stays on stage so the hero never goes blank.
    @MainActor
    private func syncOutfit(force: Bool) async {
        guard let url = outfitURL else {
            outfitToken = UUID()
            outfit = nil
            loadedOutfitURL = nil
            outfitLoading = false
            outfitFailed = false
            return
        }
        if !force, loadedOutfitURL == url, outfit != nil {
            return
        }

        let token = UUID()
        outfitToken = token
        loadedOutfitURL = url
        outfit = nil
        outfitFailed = false
        outfitLoading = true

        do {
            let file = try await GarmentDownloader.shared.downloadOutfit(from: url)
            guard !Task.isCancelled, outfitToken == token, outfitURL == url else {
                if outfitToken == token { outfitLoading = false }
                return
            }
            outfit = WornOutfit(id: file.lastPathComponent, url: file)
            outfitLoading = false
        } catch is CancellationError {
            guard outfitToken == token else { return }
            outfitLoading = false
        } catch {
            guard outfitToken == token, outfitURL == url else { return }
            outfitLoading = false
            outfitFailed = true
        }
    }

    private func outfitDidFail() {
        if let outfitURL {
            GarmentStore.removeCachedOutfit(for: outfitURL)
        }
        outfit = nil
        loadedOutfitURL = nil
        outfitFailed = true
    }

    // MARK: - Layers

    private var stageBackground: some View {
        ZStack {
            Color(red: 0.024, green: 0.024, blue: 0.031)
            RadialGradient(
                colors: [.white.opacity(0.10), .clear],
                center: .init(x: 0.5, y: 0.34),
                startRadius: 8,
                endRadius: 210
            )
            HUDGrid(lineOpacity: 0.16)
            RadialGradient(
                colors: [.clear, .black.opacity(0.55)],
                center: .center,
                startRadius: 120,
                endRadius: 300
            )
        }
    }

    private var pedestal: some View {
        ZStack {
            Ellipse()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
                .frame(width: 268, height: 56)
            Ellipse()
                .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 0.8, dash: [2, 6]))
                .frame(width: 238, height: 46)
            Ellipse()
                .fill(.white.opacity(0.05))
                .frame(width: 200, height: 34)
                .blur(radius: 8)
        }
    }

    private var readouts: some View {
        HStack {
            Text("ALT 0.5M")
            Spacer()
            Text("HOLO · DECK 07")
            Spacer()
            Text("SCAN · 360")
        }
        .font(Theme.mono(6.5, weight: .medium))
        .tracking(1.2)
        .foregroundStyle(.white.opacity(0.42))
        .padding(.horizontal, 20)
    }

    private var telemetry: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Circle().fill(.white.opacity(0.75)).frame(width: 3, height: 3)
                Text("SCAN 360")
            }
            Rectangle().fill(.white.opacity(0.18)).frame(width: 18, height: 0.5)
            Text("POLY 6.6K")
            Text("FPS 60")
            Spacer()
        }
        .font(Theme.mono(6.5, weight: .medium))
        .tracking(1.4)
        .foregroundStyle(.white.opacity(0.5))
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(.white).frame(width: 4, height: 4)
                Text("PATCH CONTROL")
                    .font(Theme.mono(9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(glass)

            Spacer()

            Button(action: onAvatar) {
                avatarThumb
                    .frame(width: 34, height: 34)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(PressStyle())

            Button(action: onKey) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(glass)
            }
            .buttonStyle(PressStyle())
        }
    }

    private var glass: some View {
        Capsule(style: .continuous)
            .fill(.black.opacity(0.55))
            .overlay(Capsule(style: .continuous).stroke(.white.opacity(0.18), lineWidth: 0.8))
    }

    @ViewBuilder
    private var avatarThumb: some View {
        if let avatarURL {
            AsyncImage(url: avatarURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    posterThumb
                }
            }
        } else {
            posterThumb
        }
    }

    private var posterThumb: some View {
        Image("BunnyPoster")
            .resizable()
            .scaledToFill()
    }

    @ViewBuilder
    private var outfitStatus: some View {
        if outfit != nil {
            Text(outfitNickname ?? "JUGADOR")
                .font(Theme.mono(6.5, weight: .medium))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        } else if outfitLoading {
            HStack(spacing: 4) {
                ProgressView()
                    .controlSize(.mini)
                    .tint(.white)
                Text("CARGANDO OUTFIT")
                    .font(Theme.mono(6.5, weight: .medium))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.55))
            }
        } else if outfitFailed {
            Button {
                Haptics.tap()
                Task { await syncOutfit(force: true) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 7, weight: .bold))
                    Text("REINTENTAR OUTFIT")
                        .font(Theme.mono(6.5, weight: .bold))
                        .tracking(1)
                }
                .foregroundStyle(.white.opacity(0.82))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Reintentar outfit")
        } else if outfitURL != nil {
            Text(outfitNickname ?? "JUGADOR")
                .font(Theme.mono(6.5, weight: .medium))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        } else {
            Text("None")
                .font(Theme.mono(6.5, weight: .medium))
                .tracking(1)
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    private var wardrobeChips: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle().fill(.white.opacity(0.7)).frame(width: 3, height: 3)
                Text("OUTFIT")
                Text("· MATRIX").foregroundStyle(.white.opacity(0.4))
            }
            .font(Theme.mono(6.5, weight: .medium))
            .tracking(1)
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(glass)

            outfitStatus

            Spacer()

            Button(action: onAvatar) {
                HStack(spacing: 5) {
                    avatarThumb
                        .frame(width: 14, height: 14)
                        .clipShape(Circle())
                    Text("ATAJOS")
                        .font(Theme.mono(6.5, weight: .bold))
                        .tracking(1)
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(glass)
            }
            .buttonStyle(PressStyle())
        }
    }

    private func pill(id: String, title: String, symbol: String) -> some View {
        Button {
            Haptics.tap()
            onPatch(id)
        } label: {
            HStack(spacing: 6) {
                if busyPatch == id {
                    ProgressView().controlSize(.mini).tint(.white)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .semibold))
                }
                Text(title)
                    .font(Theme.mono(9, weight: .semibold))
                    .tracking(0.9)
            }
            .foregroundStyle(.white.opacity(0.86))
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(glass)
        }
        .buttonStyle(PressStyle(scale: 0.94))
    }
}

/// The DESACTIVADO card under the stage: chosen AIM, chosen HOLO, actions and
/// the four-step progress, straight from the panel's control card.
struct HomeControlCard: View {
    var active: Bool
    var selectedAIM: String = "DRAG"
    var listening: Bool = false
    var status: String = "Sin cambios registrados"
    var readyCount: Int = 0
    var onLog: () -> Void
    var onAim: () -> Void
    var onDeactivate: () -> Void
    var onVoice: () -> Void
    var onHolo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(active ? .white : .white.opacity(0.35))
                        .frame(width: 5, height: 5)
                    Text(active ? "ACTIVO" : "DESACTIVADO")
                        .font(Theme.mono(8, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(active ? .white : .white.opacity(0.55))
                }
                Spacer()
                Button(action: onLog) {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.system(size: 9, weight: .semibold))
                        Text("REGISTRO")
                            .font(Theme.mono(8, weight: .bold))
                            .tracking(1)
                    }
                    .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(PressStyle())
            }

            Text("Juego original. HOLO se elige y se activa desde su tarjeta; AIM se aplica aparte.")
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                tile(title: "AIM", value: selectedAIM, symbol: "scope", action: onAim)
                tile(title: "HOLO", value: "HOLO BLUE · NORMAL", symbol: "sparkles", action: onHolo)
            }

            HStack(spacing: 8) {
                Button(action: onAim) {
                    HStack(spacing: 6) {
                        Circle().fill(.black.opacity(0.65)).frame(width: 8, height: 8)
                        Text("AIM · \(selectedAIM)")
                            .font(Theme.mono(9, weight: .bold))
                            .tracking(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.white.opacity(0.92)))
                }
                .buttonStyle(PressStyle())

                Button(action: onDeactivate) {
                    Text("DESACTIVAR")
                        .font(Theme.mono(8, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(active ? Color.white.opacity(0.85) : Color.white.opacity(0.3))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Capsule().stroke(active ? Color.white.opacity(0.28) : Color.white.opacity(0.10), lineWidth: 0.8))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Desactivar el parche seleccionado")

                Button(action: onVoice) {
                    Image(systemName: listening ? "waveform" : "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(listening ? .black : .white.opacity(0.55))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(listening ? Color.white : Theme.surface))
                        .overlay(
                            Circle()
                                .stroke(.white.opacity(listening ? 0.5 : 0), lineWidth: 1)
                                .scaleEffect(listening ? 1.35 : 1)
                                .opacity(listening ? 0.8 : 0)
                        )
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(listening ? "Escuchando «activar»" : "Activar por voz")
            }

            if listening {
                Text("DI «ACTIVAR» O «ACTIVATE» · \(selectedAIM)")
                    .font(Theme.mono(7.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(.white.opacity(0.65))
            }

            HStack(spacing: 5) {
                Image(systemName: "info.circle")
                    .font(.system(size: 9))
                Text("ÚLTIMA ACCIÓN ·")
                Text(status).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                Spacer(minLength: 4)
                Text(readyCount == 0 ? "0 PARCHE(S)" : "\(readyCount) ACTIVO(S)")
                    .foregroundStyle(.white.opacity(0.35))
            }
            .font(Theme.mono(7.5, weight: .medium))
            .tracking(0.6)
            .foregroundStyle(.white.opacity(0.4))

            HStack(spacing: 0) {
                step("Elegir", state: 1)
                step("Preparar", state: selectedAIM.isEmpty ? 0 : 2)
                step("Activar", state: active ? 1 : 0)
                step("Desactivar", state: 0)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.055), Color(white: 0.02)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(.white.opacity(0.08), lineWidth: 0.8)
                )
        )
    }

    private func tile(title: String, value: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
                    Text(title).font(Theme.mono(7.5, weight: .bold)).tracking(1)
                    Spacer(minLength: 0)
                    Text("ELEGIDO")
                        .font(Theme.mono(6, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.black.opacity(0.75))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.6)))
                }
                .foregroundStyle(.white.opacity(0.55))
                Text(value)
                    .font(Theme.mono(9, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.045))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.07), lineWidth: 0.8))
            )
        }
        .buttonStyle(PressStyle())
    }

    private func step(_ title: String, state: Int) -> some View {
        VStack(spacing: 5) {
            Circle()
                .fill(state == 1 ? .white : .white.opacity(state == 2 ? 0.4 : 0.12))
                .frame(width: 5, height: 5)
            Text(title)
                .font(Theme.mono(6.5, weight: .medium))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(state == 0 ? 0.28 : 0.6))
        }
        .frame(maxWidth: .infinity)
    }
}
