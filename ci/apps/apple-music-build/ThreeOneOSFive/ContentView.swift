import SwiftUI
import UIKit
import AVFoundation
import Combine

struct ContentView: View {
    private enum LibraryTab: String, CaseIterable {
        case patches = "Patches"
        case visuals = "Riesgo"
        case antenna = "Antena"

        var icon: String {
            switch self {
            case .patches: return "slider.horizontal.3"
            case .visuals: return "sparkles"
            case .antenna: return "antenna.radiowaves.left.and.right"
            }
        }
        var subtitle: String {
            switch self {
            case .patches: return "Gameplay controls"
            case .visuals: return "Cosmetic display"
            case .antenna: return "Remote patch set"
            }
        }
    }

    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var licenseManager: LicenseManager
    @StateObject private var patchStore = PatchProjectStore()
    @State private var selectedTab: LibraryTab = .patches
    @State private var glassScreen: GlassScreen = .home
    @State private var patchOperationBusy = false
    @State private var patchMessage = "READY — SELECT A PATCH"
    @State private var aimDragEnabled = false
    @State private var piruNeckEnabled = false
    @State private var aimbotPechoEnabled = false
    @State private var hologramaExclusivoEnabled = false
    @State private var hologramaArmasEnabled = false
    @State private var hologramaPersonajeEnabled = false
    @State private var espFFMEnabled = false
    @State private var balasMagicasEnabled = false
    @State private var dragConCuelloEnabled = false
    @State private var pecho3105Enabled = false
    @State private var cuello3105Enabled = false
    @State private var antennaFeedStatus = "LOCKED — ACTIVE LICENSE REQUIRED"
    @State private var antennaFeedSyncing = false
    @State private var expiryRestoreCompleted = false
    @State private var licenseKeyInput = ""
    @AppStorage("trystore.hapticsEnabled") private var hapticsEnabled = true

    private let licenseGateEnabled = true
    private let patchPackages = [
        "HSPESSCOSO.APPLE", "HS SLA PECHO.APPLE", "PIRUNECKFFMAX.APPLE",
        "PIRU_XITHOLOGRAMAARMAZ.APPLE", "PERSONAJE-.APPLE",
        "BALAS MAGICAS.APPLE", "DRAG CON CUELLO.APPLE", "PECHO3105.APPLE", "CUELLO3105.APPLE"
    ]
    /// The glass shell exposes four modules; Antena-only packages stay in
    /// patchPackages so the expiry restore still reaches them.
    private var activePatchCount: Int {
        [aimDragEnabled, aimbotPechoEnabled, piruNeckEnabled, hologramaExclusivoEnabled]
            .filter { $0 }.count
    }
    private var accessReady: Bool { licenseManager.isActive && appState.canUseProtectedFeatures }

    private var glassPatches: [GlassPatch] {
        [
            GlassPatch(id: "drag", title: "DRAG", subtitle: "Aim drag", icon: "arrow.up.left.and.arrow.down.right", tint: .orange, kind: .gameplay, isOn: aimDragEnabled),
            GlassPatch(id: "chest", title: "CHEST", subtitle: "Chest link", icon: "scope", tint: .pink, kind: .gameplay, isOn: aimbotPechoEnabled),
            GlassPatch(id: "neck", title: "NECK", subtitle: "Neck link", icon: "scope", tint: .cyan, kind: .gameplay, isOn: piruNeckEnabled),
            GlassPatch(id: "holo", title: "HOLOGRAMA", subtitle: "Shader display", icon: "sparkles", tint: .purple, kind: .visual, isOn: hologramaExclusivoEnabled)
        ]
    }

    private func toggleGlassPatch(_ id: String) {
        switch id {
        case "drag":
            togglePatch(packageFilename: "HSPESSCOSO.APPLE", state: $aimDragEnabled)
        case "chest":
            togglePatch(packageFilename: "HS SLA PECHO.APPLE", state: $aimbotPechoEnabled)
        case "neck":
            togglePatch(packageFilename: "PIRUNECKFFMAX.APPLE", state: $piruNeckEnabled)
        case "holo":
            togglePatch(packageFilename: holoPackageFilename, state: $hologramaExclusivoEnabled)
        default:
            break
        }
    }

    private func glassPatchIsOn(_ id: String) -> Bool {
        switch id {
        case "drag": return aimDragEnabled
        case "chest": return aimbotPechoEnabled
        case "neck": return piruNeckEnabled
        case "holo": return hologramaExclusivoEnabled
        default: return false
        }
    }

    /// The holograma package is bundled as an encrypted asset (APPLE_PATCH_D)
    /// and also served by the feed as HOLOGRAMAEXCLUSIVO. Prefer the feed copy
    /// when it is installed, otherwise use the bundled one so the tile never
    /// depends on a network sync.
    private var holoPackageFilename: String {
        let feedName = "HOLOGRAMAEXCLUSIVO.APPLE"
        let bundledName = "PIRU_XITHOLOGRAMAARMAZ.APPLE"
        // Restore the package that actually has a receipt, so turning the
        // switch off cannot look for the wrong alias.
        if isPatchActive(feedName) { return feedName }
        if isPatchActive(bundledName) { return bundledName }
        if patchStore.items.contains(where: {
            matchesPackageFilename($0.packageURL.lastPathComponent, requested: feedName)
        }) {
            return feedName
        }
        return bundledName
    }

    private func applyGlassPreset(_ target: Set<String>) {
        let order = ["drag", "chest", "neck", "holo"]

        func step(_ index: Int, _ waits: Int) {
            guard index < order.count else {
                patchMessage = "READY — \(activePatchCount) MODULE\(activePatchCount == 1 ? "" : "S") ACTIVE"
                return
            }
            guard !patchOperationBusy else {
                guard waits < 200 else {
                    patchMessage = "BUSY — TRY THE PRESET AGAIN"
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    step(index, waits + 1)
                }
                return
            }
            let id = order[index]
            if glassPatchIsOn(id) != target.contains(id) {
                toggleGlassPatch(id)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                step(index + 1, 0)
            }
        }

        step(0, 0)
    }

    private var protectedFeatureBlockMessage: String {
        if !appState.isSupported {
            return "BLOCKED — UNSUPPORTED \(appState.unsupportedMessage ?? "iOS BUILD")"
        }
        return "BLOCKED — DEVICE INTEGRITY: \(appState.integrityDetail.uppercased())"
    }

    var body: some View {
        AppleMusicGlassRoot(
            screen: $glassScreen,
            license: licenseManager,
            licenseKeyInput: $licenseKeyInput,
            accessReady: accessReady,
            deviceReady: appState.isSupported,
            busy: patchOperationBusy,
            message: patchMessage,
            patches: glassPatches,
            activeCount: activePatchCount,
            onToggle: { toggleGlassPatch($0) },
            onApplyPreset: { applyGlassPreset($0) },
            onLaunch: { openGame(scheme: "freefiremax") },
            onActivate: { licenseManager.activate(key: licenseKeyInput) },
            onClear: {
                licenseManager.clear()
                licenseKeyInput = ""
            }
        )
        .preferredColorScheme(.dark)
        .onAppear {
            syncPatchStates()
            retireLegacyVisualPatches()
            installBundledResources()
            enforceLicenseExpiry()
            restoreRememberedLicenseKey()
            synchronizeAntennaFeed()
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            syncPatchStates(); enforceLicenseExpiry()
            if licenseManager.isActive {
                patchMessage = "READY — SELECT A PATCH"
                synchronizeAntennaFeed()
            }
        }
        .onChange(of: licenseManager.isActive) { active in
            if active {
                expiryRestoreCompleted = false
                installBundledResources()
                synchronizeAntennaFeed()
            } else { enforceLicenseExpiry() }
        }
        .onChange(of: licenseManager.patchBundleKey) { key in
            if let key {
                patchStore.installBundledResources(bundleKey: key)
                patchStore.installRemoteResources(credentials: licenseManager.patchFeedCredentials())
                syncPatchStates()
                synchronizeAntennaFeed()
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            guard scenePhase == .active else { return }
            licenseManager.expireIfNeeded(); enforceLicenseExpiry()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LinearGradient(colors: [Color(red: 0.98, green: 0.18, blue: 0.36), Color(red: 0.72, green: 0.03, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "music.note").font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
            }.frame(width: 48, height: 48).shadow(color: .pink.opacity(0.24), radius: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text("APPLE MUSIC").font(.system(size: 22, weight: .bold, design: .rounded)).tracking(0.5)
                Text("PATCH LIBRARY").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Circle().fill(appState.canUseProtectedFeatures ? .green : .orange).frame(width: 8, height: 8)
                Text(appState.canUseProtectedFeatures ? "READY" : "REVIEW").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(appState.canUseProtectedFeatures ? .green : .orange)
            }
        }.foregroundStyle(.white)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Listen now").font(.system(size: 26, weight: .bold, design: .rounded))
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [.pink, Color(red: 0.45, green: 0.06, blue: 0.26)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: selectedTab == .visuals ? "sparkles" : "slider.horizontal.3").font(.system(size: 32, weight: .medium)).foregroundStyle(.white)
                }.frame(width: 88, height: 88)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your Patch Library").font(.system(size: 19, weight: .bold, design: .rounded))
                    Text(activePatchCount == 0 ? "Four modules ready to review" : "\(activePatchCount) of 4 modules active").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                    Text(licenseManager.isActive ? "ACCESS ACTIVE" : "ACCESS REQUIRED").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(licenseManager.isActive ? .green : .orange)
                }
                Spacer()
            }
        }.foregroundStyle(.white).padding(18).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) { Text(selectedTab == .visuals ? "Visual patches" : "Patches").font(.system(size: 22, weight: .bold, design: .rounded)); Text(selectedTab.subtitle).font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.secondary) }
                Spacer(); Text("\(activePatchCount)/4 ACTIVE").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.pink)
            }
            HStack(spacing: 8) {
                ForEach(LibraryTab.allCases, id: \.self) { tab in
                    Button { withAnimation(.easeOut(duration: 0.18)) { selectedTab = tab } } label: {
                        Label(tab.rawValue, systemImage: tab.icon).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(selectedTab == tab ? .white : .secondary).frame(maxWidth: .infinity).padding(.vertical, 11).background(selectedTab == tab ? Color.pink.opacity(0.85) : Color.white.opacity(0.06), in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
            if selectedTab == .antenna {
                HStack(spacing: 8) {
                    Text(antennaFeedStatus)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button { synchronizeAntennaFeed() } label: {
                        Image(systemName: antennaFeedSyncing ? "hourglass" : "arrow.clockwise")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.pink)
                            .padding(8)
                            .background(Color.pink.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh Antena patches")
                    .disabled(antennaFeedSyncing || patchOperationBusy || !licenseManager.isActive || licenseManager.patchBundleKey == nil)
                }
                .padding(.vertical, 4)
                patchRow(title: "BALAS MAGICAS", subtitle: "Antena • Balas", icon: "antenna.radiowaves.left.and.right", color: .orange, package: "BALAS MAGICAS.APPLE", state: $balasMagicasEnabled)
                patchRow(title: "DRAG CON CUELLO", subtitle: "Antena • Drag", icon: "scope", color: .cyan, package: "DRAG CON CUELLO.APPLE", state: $dragConCuelloEnabled)
                patchRow(title: "PECHO3105", subtitle: "Antena • Pecho", icon: "scope", color: .pink, package: "PECHO3105.APPLE", state: $pecho3105Enabled)
                patchRow(title: "CUELLO3105", subtitle: "Antena • Cuello", icon: "scope", color: .purple, package: "CUELLO3105.APPLE", state: $cuello3105Enabled)
            } else if selectedTab == .patches {
                patchRow(title: "DRAG", subtitle: "Aim drag", icon: "arrow.up.right.and.arrow.down.left", color: .orange, package: "HSPESSCOSO.APPLE", state: $aimDragEnabled)
                patchRow(title: "CHEST", subtitle: "Chest link", icon: "scope", color: .pink, package: "HS SLA PECHO.APPLE", state: $aimbotPechoEnabled)
                patchRow(title: "NECK", subtitle: "Neck link", icon: "scope", color: .cyan, package: "PIRUNECKFFMAX.APPLE", state: $piruNeckEnabled)
            } else {
                patchRow(title: "HOLOGRAMA EXCLUSIVO", subtitle: "Shader display", icon: "sparkles", color: .purple, package: "HOLOGRAMAEXCLUSIVO.APPLE", state: $hologramaExclusivoEnabled)
            }
        }.padding(16).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func patchRow(title: String, subtitle: String, icon: String, color: Color, package: String, state: Binding<Bool>) -> some View {
        Button { togglePatch(packageFilename: package, state: state) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(state.wrappedValue ? .white : color).frame(width: 38, height: 38).background((state.wrappedValue ? color : color.opacity(0.14)), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 13, weight: .bold, design: .rounded)); Text(subtitle).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.secondary) }
                Spacer(); Text(state.wrappedValue ? "ON" : "OFF").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(state.wrappedValue ? .green : .secondary).padding(.horizontal, 9).padding(.vertical, 6).background((state.wrappedValue ? Color.green : Color.white).opacity(0.10), in: Capsule()); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.tertiary)
            }.padding(.vertical, 9)
        }.buttonStyle(.plain).disabled(patchOperationBusy || antennaFeedSyncing).opacity((patchOperationBusy || antennaFeedSyncing) ? 0.55 : 1).accessibilityLabel("\(title), \(state.wrappedValue ? "On" : "Off")")
    }

    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(licenseManager.isActive ? "ACCESS ACTIVE" : "ACCESS REQUIRED", systemImage: licenseManager.isActive ? "checkmark.seal.fill" : "lock.fill").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(licenseManager.isActive ? .green : .orange)
            if licenseManager.isActive {
                Text("Patch access until \(licenseManager.expirationText)").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Toggle(isOn: Binding(get: { licenseManager.rememberKey }, set: { licenseManager.setRememberKey($0) })) {
                        Label("Remember key", systemImage: "key.fill")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .tint(.pink)
                    Button("Remove key", role: .destructive) {
                        licenseManager.clear()
                        licenseKeyInput = ""
                        patchMessage = "KEY REMOVED — ENTER A KEY TO CONTINUE"
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                }
            } else {
                Text("Enter your access key to activate all nine patches.").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                HStack(spacing: 8) { TextField("TRY-XXXX-XXXX", text: $licenseKeyInput).textInputAutocapitalization(.characters).autocorrectionDisabled().font(.system(size: 12, weight: .bold, design: .monospaced)).padding(.horizontal, 12).frame(height: 42).background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 11, style: .continuous)); Button(licenseManager.isBusy ? "CHECKING" : "ACTIVATE") { licenseManager.activate(key: licenseKeyInput) }.font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.black).padding(.horizontal, 12).frame(height: 42).background(.pink, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).disabled(licenseManager.isBusy || licenseKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
                Toggle(isOn: Binding(get: { licenseManager.rememberKey }, set: { licenseManager.setRememberKey($0) })) {
                    Label("Remember key on this device", systemImage: "checkmark.shield")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .tint(.pink)
            }
            if let message = licenseManager.message { Text(message).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.orange) }
        }.padding(16).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke((licenseManager.isActive ? Color.green : Color.orange).opacity(0.22), lineWidth: 1))
    }

    private var launchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("OPEN GAME", systemImage: "gamecontroller.fill")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.pink)
            Button { openGame(scheme: "freefiremax") } label: {
                HStack(spacing: 12) {
                    Image(systemName: accessReady ? "play.fill" : "lock.fill")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("FREE FIRE MAX")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                        Text(accessReady ? "Launch the MAX game" : "Activate access to launch")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(accessReady ? .black : .white.opacity(0.42))
                .padding(12)
                .background(accessReady ? Color.pink : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!accessReady)
        }
        .padding(16)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.pink.opacity(0.22), lineWidth: 1))
    }

    private var statusCard: some View {
        HStack(spacing: 10) { Image(systemName: "waveform").foregroundStyle(.pink); VStack(alignment: .leading, spacing: 3) { Text("SESSION STATUS").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.secondary); Text(patchMessage).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1) }; Spacer(); Circle().fill(patchOperationBusy ? .orange : (activePatchCount > 0 ? .green : .secondary)).frame(width: 8, height: 8) }.foregroundStyle(.white).padding(15).background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func restoreRememberedLicenseKey() { guard licenseManager.rememberKey, licenseKeyInput.isEmpty else { return }; licenseKeyInput = licenseManager.rememberedKey() ?? "" }

    private func enforceLicenseExpiry() {
        guard licenseGateEnabled,
              !licenseManager.isActive,
              !licenseManager.isBusy,
              !patchOperationBusy,
              !antennaFeedSyncing,
              !expiryRestoreCompleted else { return }
        let hasActivePatch = activePatchCount > 0 || patchPackages.contains { isPatchActive($0) }
        guard hasActivePatch else {
            expiryRestoreCompleted = true
            return
        }
        expiryRestoreCompleted = true
        restoreAllPatchesAfterExpiry()
    }

    private func restoreAllPatchesAfterExpiry() {
        guard !patchOperationBusy, !antennaFeedSyncing else { return }
        let packages = patchPackages
        let restoreTargets = packages.compactMap { package -> (String, PatchTransactionReceipt)? in
            guard let item = patchStore.items.first(where: { matchesPackageFilename($0.packageURL.lastPathComponent, requested: package) }),
                  let receipt = DevicePatchService.latestReceipt(projectID: item.id) else { return nil }
            return (package, receipt)
        }
        patchOperationBusy = true
        patchMessage = "LICENSE EXPIRED — RESTORING ORIGINALS…"
        DispatchQueue.global(qos: .userInitiated).async {
            var restored = 0
            for (package, receipt) in restoreTargets {
                do {
                    try DevicePatchService.restore(receipt: receipt)
                    restored += 1
                } catch {
                    log("patch: expiry restore failed for \(package): \(error)")
                }
            }
            DispatchQueue.main.async {
                self.syncPatchStates()
                self.patchOperationBusy = false
                self.patchMessage = restored > 0 ? "LICENSE EXPIRED — ORIGINALS RESTORED" : "LICENSE EXPIRED — NO ACTIVE ARCHIVOS"
            }
        }
    }

    private func installBundledResources() {
        guard licenseManager.isActive else { return }
        if let bundleKey = licenseManager.patchBundleKey {
            patchStore.installBundledResources(bundleKey: bundleKey)
        }
        patchStore.installRemoteResources(credentials: licenseManager.patchFeedCredentials())
    }

    /// The retired visual packages are hidden from the library. If one was
    /// active before the update, restore it and delete it so the game returns
    /// to stock and the old tile cannot come back through a stale file.
    private func retireLegacyVisualPatches() {
        let retired = ["PERSONAJE-.APPLE"]
        let matches = patchStore.items.filter { item in
            retired.contains {
                matchesPackageFilename(item.packageURL.lastPathComponent, requested: $0)
            }
        }
        guard !matches.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async {
            for item in matches {
                if let receipt = DevicePatchService.latestReceipt(projectID: item.id) {
                    do {
                        try DevicePatchService.restore(receipt: receipt)
                    } catch {
                        log("patch: retired visual restore failed \(item.packageURL.lastPathComponent): \(error)")
                        continue
                    }
                }
                try? PatchProjectLibrary.delete(item)
                log("patch: retired visual package removed \(item.packageURL.lastPathComponent)")
            }
            DispatchQueue.main.async {
                self.patchStore.reload()
                self.syncPatchStates()
            }
        }
    }

    private func synchronizeAntennaFeed() {
        guard licenseManager.isActive, licenseManager.patchBundleKey != nil else {
            antennaFeedStatus = "LOCKED — ACTIVE LICENSE REQUIRED"
            return
        }
        guard !patchOperationBusy, !antennaFeedSyncing else { return }
        antennaFeedSyncing = true
        antennaFeedStatus = "SYNCING REMOTE ANTENA PATCHES…"
        Task { @MainActor in
            let status = await AppleAntennaPatchFeedService.sync(store: patchStore)
            patchStore.reload()
            syncPatchStates()
            antennaFeedStatus = status
            antennaFeedSyncing = false
            enforceLicenseExpiry()
        }
    }

    private func syncPatchStates() {
        aimDragEnabled = isPatchActive("HSPESSCOSO.APPLE")
        aimbotPechoEnabled = isPatchActive("HS SLA PECHO.APPLE")
        hologramaArmasEnabled = isPatchActive("PIRU_XITHOLOGRAMAARMAZ.APPLE")
        hologramaExclusivoEnabled = isPatchActive("HOLOGRAMAEXCLUSIVO.APPLE") || hologramaArmasEnabled
        piruNeckEnabled = isPatchActive("PIRUNECKFFMAX.APPLE")
        hologramaPersonajeEnabled = isPatchActive("PERSONAJE-.APPLE")
        balasMagicasEnabled = isPatchActive("BALAS MAGICAS.APPLE")
        dragConCuelloEnabled = isPatchActive("DRAG CON CUELLO.APPLE")
        pecho3105Enabled = isPatchActive("PECHO3105.APPLE")
        cuello3105Enabled = isPatchActive("CUELLO3105.APPLE")
        espFFMEnabled = false
    }

    private func isPatchActive(_ packageFilename: String) -> Bool {
        patchStore.items.first(where: { matchesPackageFilename($0.packageURL.lastPathComponent, requested: packageFilename) })
            .flatMap { DevicePatchService.latestReceipt(projectID: $0.id) } != nil
    }

    private func matchesPackageFilename(_ actual: String, requested: String) -> Bool {
        let normalize: (String) -> String = { value in
            value
                .replacingOccurrences(of: ".3105", with: "", options: [.caseInsensitive])
                .replacingOccurrences(of: ".APPLE", with: "", options: [.caseInsensitive])
                .filter { $0.isLetter || $0.isNumber }
                .lowercased()
        }
        let actualKey = normalize(actual)
        let requestedKey = normalize(requested)
        // Accept the uploaded V2 filename and the legacy bundled filename as
        // aliases so an app update cannot make the visual button lose its package.
        return actualKey == requestedKey
    }

    private enum PatchActionResult {
        case applied(restoredConflictCount: Int)
        case restored
        case unavailable(String)
    }

    private func setPatchState(for packageFilename: String, enabled: Bool) {
        switch packageFilename {
        case "HSPESSCOSO.APPLE": aimDragEnabled = enabled
        case "HS SLA PECHO.APPLE": aimbotPechoEnabled = enabled
        case "HOLOGRAMAEXCLUSIVO.APPLE": hologramaExclusivoEnabled = enabled
        case "PIRU_XITHOLOGRAMAARMAZ.APPLE":
            hologramaArmasEnabled = enabled
            hologramaExclusivoEnabled = enabled
        case "PIRUNECKFFMAX.APPLE": piruNeckEnabled = enabled
        case "PERSONAJE-.APPLE": hologramaPersonajeEnabled = enabled
        case "BALAS MAGICAS.APPLE": balasMagicasEnabled = enabled
        case "DRAG CON CUELLO.APPLE": dragConCuelloEnabled = enabled
        case "PECHO3105.APPLE": pecho3105Enabled = enabled
        case "CUELLO3105.APPLE": cuello3105Enabled = enabled
        case "EspFFM.3105": espFFMEnabled = enabled
        default: break
        }
    }

    private func patchDisplayName(for packageFilename: String) -> String {
        switch packageFilename.uppercased() {
        case "HOLOGRAMAEXCLUSIVO.APPLE", "PIRU_XITHOLOGRAMAARMAZ.APPLE":
            return "HOLOGRAMA EXCLUSIVO"
        case "BALAS MAGICAS.APPLE":
            return "Balas Magicas"
        case "DRAG CON CUELLO.APPLE":
            return "Drag con Cuello"
        case "PECHO3105.APPLE":
            return "Pecho3105"
        case "CUELLO3105.APPLE":
            return "CUELLO3105"
        default:
            return packageFilename
        }
    }

    private func targetKeys(for project: PatchProject) -> Set<String> {
        Set(project.rules.map { "\($0.bundleID)\0\($0.relativePath)" })
    }

    private func isFeedOnlyVisual(_ packageFilename: String) -> Bool {
        PatchResourceBundle.feedOnlyAssets.contains {
            $0.resourceName.caseInsensitiveCompare(packageFilename) == .orderedSame
        }
    }

    private func togglePatch(packageFilename: String, state: Binding<Bool>, feedRetry: Int = 0) {
        guard !patchOperationBusy else { return }
        guard !licenseGateEnabled || licenseManager.isActive else {
            patchMessage = "LOCKED — ACTIVATE YOUR 30-DAY KEY ABOVE"
            return
        }
        guard appState.canUseProtectedFeatures else {
            patchMessage = protectedFeatureBlockMessage
            return
        }
        guard let bundleKey = licenseManager.patchBundleKey else {
            patchMessage = "LOCKED — PATCH DATA KEY UNAVAILABLE"
            return
        }
        patchStore.installBundledResources(bundleKey: bundleKey)
        patchStore.installRemoteResources(credentials: licenseManager.patchFeedCredentials())
        patchStore.reload()
        guard let item = patchStore.items.first(where: { matchesPackageFilename($0.packageURL.lastPathComponent, requested: packageFilename) }) else {
            if AppleAntennaPatchFeedService.managesPackageFilename(packageFilename) {
                patchMessage = "FETCHING REMOTE ANTENA PACKAGE"
                synchronizeAntennaFeed()
                return
            }
            if isFeedOnlyVisual(packageFilename), feedRetry < 6 {
                patchMessage = "SYNCING — HOLOGRAMA PACKAGE…"
                patchStore.installRemoteResources(
                    credentials: licenseManager.patchFeedCredentials(),
                    force: true
                )
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    self.togglePatch(packageFilename: packageFilename, state: state, feedRetry: feedRetry + 1)
                }
                return
            }
            if isFeedOnlyVisual(packageFilename) {
                patchMessage = "ERROR — HOLOGRAMA FEED UNAVAILABLE"
                log("patch: holograma feed package unavailable after \(feedRetry) retries")
                return
            }
            let packageIssues = patchStore.packageLoadFailures.map { failure in
                guard let separator = failure.range(of: ": ") else { return failure }
                return String(failure[separator.upperBound...])
            }
            let expectedAsset = PatchResourceBundle.assets.first { $0.resourceName == packageFilename }?.assetName
            let bundleIssues = patchStore.bundleInstallFailures.filter { failure in
                guard let expectedAsset else { return true }
                return !PatchResourceBundle.assets.contains {
                    $0.assetName != expectedAsset && failure.contains($0.assetName)
                }
            }
            let diagnostics = bundleIssues + packageIssues
            let detail = diagnostics.first ?? "Patch package was not found after installation"
            patchMessage = "ERROR — \(detail)"
            log("patch: load failed after reload: \(patchDisplayName(for: packageFilename)); \(diagnostics.joined(separator: "; "))")
            return
        }

        let wasEnabled = state.wrappedValue
        if !wasEnabled,
           AppleAntennaPatchFeedService.managesPackageFilename(packageFilename),
           !AppleAntennaPatchFeedService.isVerifiedInstalledPackage(item, filename: packageFilename) {
            patchMessage = "ANTENA PACKAGE NOT VERIFIED — TAP REFRESH"
            synchronizeAntennaFeed()
            return
        }
        if hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        patchOperationBusy = true
        patchMessage = "PROCESSING — \(patchDisplayName(for: packageFilename))"
        let project = item.project
        let projectID = item.id
        let incomingTargets = project.map { targetKeys(for: $0) } ?? []
        let conflictingReceipts: [PatchTransactionReceipt] = wasEnabled ? [] : patchStore.items.compactMap { candidate in
            guard candidate.id != projectID,
                  let otherProject = candidate.project,
                  !targetKeys(for: otherProject).isDisjoint(with: incomingTargets),
                  let receipt = DevicePatchService.latestReceipt(projectID: candidate.id) else { return nil }
            return receipt
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let result: PatchActionResult
            do {
                if wasEnabled {
                    guard let receipt = DevicePatchService.latestReceipt(projectID: projectID) else {
                        DispatchQueue.main.async {
                            self.setPatchState(for: packageFilename, enabled: false)
                            self.patchMessage = "OFF — NO ACTIVE ARCHIVO FOUND"
                            self.patchOperationBusy = false
                        }
                        return
                    }
                    try DevicePatchService.restore(receipt: receipt)
                    result = .restored
                } else {
                    guard let project else {
                        DispatchQueue.main.async {
                            self.patchMessage = "LOCKED — PASSWORD REQUIRED"
                            self.syncPatchStates()
                            self.patchOperationBusy = false
                        }
                        return
                    }
                    var restoredConflictCount = 0
                    for receipt in conflictingReceipts {
                        try DevicePatchService.restore(receipt: receipt)
                        restoredConflictCount += 1
                    }
                    _ = try DevicePatchService.apply(project: project)
                    result = .applied(restoredConflictCount: restoredConflictCount)
                }
            } catch {
                result = .unavailable("FAILED — \(String(describing: error))")
            }

            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.18)) {
                    switch result {
                    case .applied(let restoredConflictCount):
                        self.syncPatchStates()
                        self.patchMessage = restoredConflictCount > 0
                            ? "SUCCESS — SWITCHED SAME-TARGET PATCH"
                            : "SUCCESS — BYPASS ACTIVATED"
                        PatchAudioFeedback.bypassActivated()
                        PatchAudioFeedback.announce(packageFilename, enabled: true)
                    case .restored:
                        self.syncPatchStates()
                        self.patchMessage = "SUCCESS — BYPASS DEACTIVATED"
                        PatchAudioFeedback.originalRestored()
                        PatchAudioFeedback.announce(packageFilename, enabled: false)
                    case .unavailable(let message):
                        self.syncPatchStates()
                        self.patchMessage = message
                    }
                    self.patchOperationBusy = false
                }
            }
        }
    }

    private func openGame(scheme: String) {
        guard !licenseGateEnabled || licenseManager.isActive else {
            patchMessage = "LOCKED — ACTIVATE YOUR 30-DAY KEY ABOVE"
            return
        }
        guard appState.canUseProtectedFeatures else {
            patchMessage = protectedFeatureBlockMessage
            return
        }
        guard let url = URL(string: "\(scheme)://") else { return }
        UIApplication.shared.open(url, options: [:]) { success in
            log("launch: \(scheme) success=\(success)")
            DispatchQueue.main.async {
                self.patchMessage = success ? "FREE FIRE MAX OPENING…" : "FREE FIRE MAX IS NOT INSTALLED"
            }
        }
    }
}

private struct WaveformMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let step = rect.width / 8
        path.move(to: CGPoint(x: 0, y: midY))
        path.addLine(to: CGPoint(x: step * 0.8, y: midY))
        path.addLine(to: CGPoint(x: step * 0.95, y: rect.minY + 4))
        path.addLine(to: CGPoint(x: step * 1.08, y: rect.maxY - 4))
        path.addLine(to: CGPoint(x: step * 1.22, y: midY))
        path.addLine(to: CGPoint(x: step * 3.0, y: midY))
        path.addLine(to: CGPoint(x: step * 3.15, y: rect.minY + 3))
        path.addLine(to: CGPoint(x: step * 3.30, y: rect.maxY - 3))
        path.addLine(to: CGPoint(x: step * 3.45, y: midY))
        path.addLine(to: CGPoint(x: step * 5.25, y: midY))
        path.addLine(to: CGPoint(x: step * 5.40, y: rect.minY + 5))
        path.addLine(to: CGPoint(x: step * 5.55, y: rect.maxY - 5))
        path.addLine(to: CGPoint(x: step * 5.70, y: midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: midY))
        return path
    }
}

private struct PatchOptionCard: View {
    let name: String
    let target: String
    let fileExcerpt: String
    let color: Color
    @Binding var isEnabled: Bool
    let isBusy: Bool
    let isCompact: Bool
    let showFileExcerpt: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(color.opacity(isEnabled ? 0.25 : 0.11))
                        .frame(width: 48, height: 48)
                    Image(systemName: isEnabled ? "bolt.fill" : "scope")
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(color)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(name)
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    HStack(spacing: 6) {
                        Text(target)
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .tracking(0.65)
                            .foregroundStyle(color)
                            .lineLimit(1)
                        if showFileExcerpt {
                            Text("•")
                                .foregroundStyle(.white.opacity(0.30))
                            Text(fileExcerpt)
                                .font(.system(size: 8, weight: .black, design: .rounded))
                                .tracking(0.65)
                                .foregroundStyle(.white.opacity(0.46))
                        }
                    }
                    Text(isEnabled ? "ARCHIVO ACTIVE" : "TAP TO ACTIVATE")
                        .font(.system(size: 8, weight: .black, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(isEnabled ? .green : .white.opacity(0.40))
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 7) {
                    Text(isEnabled ? "ON" : "OFF")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(isEnabled ? .green : .white.opacity(0.56))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background((isEnabled ? Color.green : Color.white).opacity(0.10), in: Capsule())
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(.white.opacity(0.26))
                }
            }
            .padding(isCompact ? 10 : 12)
            .frame(maxWidth: .infinity, minHeight: isCompact ? 68 : 82, alignment: .leading)
            .background {
                if isEnabled {
                    LinearGradient(colors: [color.opacity(0.20), Color.black.opacity(0.52)], startPoint: .leading, endPoint: .trailing)
                } else {
                    LinearGradient(colors: [color.opacity(0.07), Color.black.opacity(0.43)], startPoint: .leading, endPoint: .trailing)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(isEnabled ? color.opacity(0.78) : color.opacity(0.24), lineWidth: isEnabled ? 1.4 : 1)
            )
            .shadow(color: isEnabled ? color.opacity(0.18) : .black.opacity(0.18), radius: isEnabled ? 12 : 5, y: 4)
        }
        .buttonStyle(GoldPatchButtonStyle())
        .disabled(isBusy)
        .opacity(isBusy ? 0.55 : 1)
        .accessibilityLabel("\(name), \(target), \(showFileExcerpt ? fileExcerpt : "file hidden"), \(isEnabled ? "On" : "Off")")
    }
}

private struct GoldPatchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.90 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private enum PatchAudioFeedback {
    private static var activationPlayer: AVAudioPlayer?
    private static var deactivationPlayer: AVAudioPlayer?

    static func bypassActivated() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.duckOthers])
        try? session.setActive(true, options: [])

        guard let url = Bundle.main.url(forResource: "PatchActivated", withExtension: "mp3") else { log("audio: PatchActivated.mp3 is missing"); return }

        do {
            activationPlayer = try AVAudioPlayer(contentsOf: url)
            activationPlayer?.prepareToPlay()
            activationPlayer?.play()
        } catch {
            log("audio: activation sound unavailable: \(error)")
        }
    }

    static func originalRestored() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.duckOthers])
        try? session.setActive(true, options: [])

        guard let url = Bundle.main.url(forResource: "PatchDeactivated", withExtension: "mp3") else { log("audio: PatchDeactivated.mp3 is missing"); return }

        do {
            deactivationPlayer = try AVAudioPlayer(contentsOf: url)
            deactivationPlayer?.prepareToPlay()
            deactivationPlayer?.play()
        } catch {
            log("audio: deactivation sound unavailable: \(error)")
        }
    }

    static func announce(_ packageFilename: String, enabled: Bool) { }
}

struct ControlDeckBackdrop: View {
    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(red: 0.004, green: 0.010, blue: 0.026)
                Image("AppleMusicLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width * 1.12, height: proxy.size.height * 0.74)
                    .opacity(0.18)
                    .blur(radius: 1.2)
                    .scaleEffect(animate ? 1.02 : 1.0)
                    .offset(y: animate ? -6 : 6)
                    .mask(LinearGradient(colors: [.clear, .white.opacity(0.72), .white.opacity(0.72), .clear], startPoint: .top, endPoint: .bottom))
                Circle()
                    .fill(AppTheme.accent.opacity(0.12))
                    .frame(width: 310, height: 310)
                    .blur(radius: 64)
                    .offset(x: animate ? 130 : -120, y: -proxy.size.height * 0.30)
                Circle()
                    .fill(AppTheme.palette[4].color.opacity(0.08))
                    .frame(width: 250, height: 250)
                    .blur(radius: 68)
                    .offset(x: animate ? -110 : 100, y: proxy.size.height * 0.26)
                Circle()
                    .fill(Color.purple.opacity(0.10))
                    .frame(width: 220, height: 220)
                    .blur(radius: 62)
                    .offset(x: animate ? -80 : 120, y: -proxy.size.height * 0.08)
                GridOverlay()
            }
            .onAppear {
                guard !reduceMotion, UIDevice.current.userInterfaceIdiom != .pad else { return }
                withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                    animate = true
                }
            }
        }
    }
}

private struct ParticleField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                canvas(time: 0)
            } else {
                TimelineView(.animation) { timeline in
                    canvas(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func canvas(time: TimeInterval) -> some View {
        Canvas { context, size in
            for index in 0..<24 {
                let seed = Double(index)
                let baseX = (seed * 0.61803398875).truncatingRemainder(dividingBy: 1.0)
                let baseY = (seed * 0.38196601125 + 0.17).truncatingRemainder(dividingBy: 1.0)
                let x = (baseX + sin(time * 0.10 + seed * 1.7) * 0.035).truncatingRemainder(dividingBy: 1.0) * size.width
                let fall = time * (0.014 + seed.truncatingRemainder(dividingBy: 5.0) * 0.0015)
                let y = (baseY + fall + cos(time * 0.08 + seed * 1.2) * 0.025 + 1.0).truncatingRemainder(dividingBy: 1.0) * size.height
                let radius = 1.0 + seed.truncatingRemainder(dividingBy: 3.0) * 0.55
                let pulse = 0.55 + 0.45 * sin(time * 0.7 + seed)
                let color = index.isMultiple(of: 4) ? Color.cyan : AppTheme.accent
                let alpha = (0.16 + seed.truncatingRemainder(dividingBy: 4.0) * 0.035) * pulse
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                let glow = rect.insetBy(dx: -radius * 2.8, dy: -radius * 2.8)
                context.fill(Path(ellipseIn: glow), with: .color(color.opacity(alpha * 0.16)))
            }
        }
    }
}

private struct FallingNeonParticles: View {
    var body: some View {
        GeometryReader { proxy in
            TimelineView(.periodic(from: Date(), by: 0.10)) { timeline in
                fallingCanvas(time: timeline.date.timeIntervalSinceReferenceDate, size: proxy.size)
            }
        }
    }

    private func fallingCanvas(time: TimeInterval, size: CGSize) -> some View {
        Canvas { context, canvasSize in
            let width = max(canvasSize.width, size.width)
            let height = max(canvasSize.height, size.height)
            for index in 0..<30 {
                let seed = Double(index)
                let x = (seed * 0.754877666 + sin(seed * 2.1) * 0.025).truncatingRemainder(dividingBy: 1.0) * width
                let speed = 0.010 + seed.truncatingRemainder(dividingBy: 5.0) * 0.0014
                let y = (seed * 0.413731 + time * speed).truncatingRemainder(dividingBy: 1.0) * height
                let length = 3.0 + seed.truncatingRemainder(dividingBy: 5.0) * 2.0
                let radius = 0.8 + seed.truncatingRemainder(dividingBy: 3.0) * 0.42
                let pulse = 0.62 + 0.38 * sin(time * 0.9 + seed)
                let color = index.isMultiple(of: 5) ? Color.white : (index.isMultiple(of: 2) ? Color.cyan : AppTheme.accent)
                let alpha = (0.42 + seed.truncatingRemainder(dividingBy: 4.0) * 0.045) * pulse
                var streak = Path()
                streak.move(to: CGPoint(x: x, y: y))
                streak.addLine(to: CGPoint(x: x, y: y + length))
                context.stroke(streak, with: .color(color.opacity(alpha * 0.95)), lineWidth: radius * 1.35)
                let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dot), with: .color(color.opacity(alpha)))
            }
        }
        .drawingGroup(opaque: false, colorMode: .linear)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AnimatedAtmosphere: View {
    var body: some View {
        GeometryReader { proxy in
            TimelineView(.periodic(from: Date(), by: 0.12)) { timeline in
                atmosphere(time: timeline.date.timeIntervalSinceReferenceDate, size: proxy.size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func atmosphere(time: TimeInterval, size: CGSize) -> some View {
        let phase = time * 0.12
        let driftX = CGFloat(sin(phase) * Double(size.width * 0.28))
        let driftY = CGFloat(cos(phase * 0.83) * Double(size.height * 0.12))
        return ZStack {
            Circle()
                .fill(Color.cyan.opacity(0.10))
                .frame(width: 310, height: 310)
                .blur(radius: 54)
                .offset(x: -size.width * 0.34 + driftX, y: -size.height * 0.30 + driftY)
            Circle()
                .fill(Color.purple.opacity(0.12))
                .frame(width: 270, height: 270)
                .blur(radius: 56)
                .offset(x: size.width * 0.34 - driftX, y: size.height * 0.18 - driftY)
            Circle()
                .fill(AppTheme.accent.opacity(0.07))
                .frame(width: 220, height: 220)
                .blur(radius: 46)
                .offset(x: driftX * 0.5, y: size.height * 0.34)
        }
        .frame(width: size.width, height: size.height)
    }
}

private struct GridOverlay: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let spacing: CGFloat = 44
            stride(from: CGFloat(0), through: size.width, by: spacing).forEach { x in
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            stride(from: CGFloat(0), through: size.height, by: spacing).forEach { y in
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(path, with: .color(AppTheme.accent.opacity(0.045)), lineWidth: 1)
        }
    }
}
