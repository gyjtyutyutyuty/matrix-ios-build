import SwiftUI
import UIKit
import Combine

enum Screen: String, CaseIterable, Identifiable {
    case home
    case panel
    case intel
    case stats
    case store
    case agresivos
    case social
    case tutoriales
    case noticias
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Inicio"
        case .panel: return "Panel"
        case .intel: return "Jugador"
        case .stats: return "Stats"
        case .store: return "Tienda"
        case .agresivos: return "Agresivos"
        case .social: return "Social"
        case .tutoriales: return "Tutoriales"
        case .noticias: return "Noticias"
        case .settings: return "Ajustes"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .panel: return "square.grid.2x2.fill"
        case .intel: return "person.crop.rectangle.fill"
        case .stats: return "chart.bar.fill"
        case .store: return "bag.fill"
        case .agresivos: return "flame.fill"
        case .social: return "bubble.left.and.bubble.right.fill"
        case .tutoriales: return "play.rectangle.fill"
        case .noticias: return "newspaper.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// Screens shown in the floating dock.
    static let dock: [Screen] = [.home, .panel, .stats, .store, .settings]
}

@MainActor
final class AppState: ObservableObject {
    // Navigation
    @Published var screen: Screen = .home
    @Published var pendingPatchID: String?
    @Published var presentedSheet: Screen?

    /// True for the first frame of the process only. The intro consumes it and
    /// nothing sets it back, so a background/foreground cycle never replays it.
    @Published var introPending = true

    /// The patch the voice command applies. It follows the last pill the user
    /// picked and survives a relaunch.
    @Published var selectedPatchID: String = UserDefaults.standard.string(forKey: "nexium.patch.selected") ?? "drag" {
        didSet {
            UserDefaults.standard.set(selectedPatchID, forKey: "nexium.patch.selected")
            warmSelection()
        }
    }

    // Gate
    @Published var ready = false
    @Published private(set) var unlocked = false
    @Published var keyInput = ""
    @Published var udidInput = DeviceIdentity.udid
    @Published var keyError: String?
    @Published var activating = false
    @Published var license: LicenseSnapshot = .empty

    // Security
    @Published var threat: ThreatReport?

    // Player
    @Published var player: PlayerService.Snapshot?
    @Published var playerLoading = false
    @Published var playerError: String?
    @Published var playerIntel: PlayerIntelSnapshot?
    @Published var playerIntelLoading = false
    @Published var playerIntelError: String?

    // Chrome
    @Published var toast: Toast?
    @Published var cart: [CartLine] = []
    @Published var showCart = false

    // Content (feed overrides the shipped copy when present)
    @Published var feed: RemoteFeed?

    var products: [StoreProduct] {
        if let list = feed?.store, !list.isEmpty { return list }
        return ContentData.storeProducts
    }

    var tutorials: [Tutorial] {
        if let list = feed?.tutorials, !list.isEmpty { return list }
        return ContentData.tutorials
    }

    var news: [NewsItem] {
        if let list = feed?.news, !list.isEmpty { return list }
        return ContentData.news
    }

    var socials: [SocialLink] {
        ContentData.socials
    }

    var aimPatches: [AimPatch] {
        // A signed feed revision wins over the pins compiled into the build:
        // package bytes live in the edge KV, so a corrected patch reaches
        // every install without shipping a new IPA. ContentData stays as the
        // offline fallback and as the first-launch catalogue.
        if let list = feed?.patches, !list.isEmpty {
            return list.sorted { $0.order < $1.order }
        }
        return ContentData.aimPatches.sorted { $0.order < $1.order }
    }

    var updateRequired: Bool {
        guard let feed else { return false }
        if feed.killSwitch == true { return true }
        return BuildInfo.isBehind(BuildInfo.version, minBuild: feed.minBuild)
    }

    var notice: RemoteFeed.Notice? {
        guard let feed, feed.noticeIsLive else { return nil }
        return feed.notice
    }

    private let licenseService = LicenseService.shared
    private let feedService = FeedService.shared
    private let playerService = PlayerService.shared
    private let playerIntelService = PlayerIntelService.shared
    private var lastPlayerFetch: Date?
    private var lastIntelFetch: Date?
    private var intelToken = UUID()
    private var bootTask: Task<Void, Never>?

    var prefs: Prefs { Prefs.shared }

    var playerRank: RankTier {
        if let code = player?.rankCode, code > 0 {
            return RankTier.forRankCode(code)
        }
        return RankTier.forPoints(player?.rankPoints ?? 0)
    }

    var csRank: RankTier {
        if let code = player?.csRankCode, code > 0 {
            return RankTier.forRankCode(code)
        }
        return RankTier.forPoints(player?.csPoints ?? 0)
    }

    var cartTotal: Int {
        cart.reduce(0) { $0 + $1.total }
    }

    var cartCount: Int {
        cart.reduce(0) { $0 + $1.quantity }
    }

    // MARK: - Boot

    /// Deep link `matrix://patch/<id>` and the Atajos intent both land here.
    func requestPatch(_ id: String) {
        let clean = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return }
        // A queued patch outranks the intro: the shortcut is the user asking
        // for an action, not for the opening animation.
        introPending = false
        screen = .home
        pendingPatchID = clean
    }

    func consumePendingPatch() {
        if let id = PendingPatchStore.take() {
            requestPatch(id)
        }
    }

    /// Re-runs the gate a debugger cannot edit at runtime. Called when the app
    /// returns to the foreground and after every license operation.
    func syncEntitlement() {
        let granted = Entitlement.isUnlocked
        if unlocked != granted {
            unlocked = granted
        }
    }

    func handleURL(_ url: URL) {
        guard url.scheme?.lowercased() == "matrix" else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        let identifier: String?
        let host = url.host?.lowercased()
        if host == "patch" {
            identifier = parts.first
        } else if host == "restore" {
            identifier = parts.first.map { "restore:" + $0 }
        } else if parts.first?.lowercased() == "patch" {
            identifier = parts.dropFirst().first
        } else if parts.first?.lowercased() == "restore" {
            identifier = parts.dropFirst().first.map { "restore:" + $0 }
        } else {
            identifier = nil
        }
        if let identifier {
            requestPatch(identifier)
        }
    }

    func boot() {
        guard bootTask == nil else { return }
        if playerIntel == nil {
            playerIntel = PlayerIntelCache.load(uid: prefs.uid)
        }
        // A shortcut launched the app: skip the intro and run the patch.
        if PendingPatchStore.peek() != nil {
            introPending = false
        }
        bootTask = Task { [weak self] in
            await self?.runBoot()
        }
    }

    private func runBoot() async {
        AntiDebug.denyAttach()
        PrologueGuard.capture()
        DeviceIdentity.markInstallOnce()
        Diagnostics.markLaunch()
        SandboxAccess.prepare()

        // Pay the escape and the container lookup while the intro or the
        // shell is on screen. Without this the first tap of a cold launch
        // paid both: the grant and the ladder, one to two minutes.
        if SandboxAccess.isSupported, SandboxAccess.backend != .kernel {
            Task.detached(priority: .userInitiated) {
                if SandboxAccess.backend != .badQuery {
                    _ = SandboxAccess.activate()
                }
                _ = PatchInstaller.container(for: PatchTargets.freeFire.first ?? "com.dts.freefiremax")
            }
        } else if SandboxAccess.backend == .kernel {
            // iOS 17/18: never run the kernel chain silently at cold launch.
            // A lost race can hang the app or reboot the device before the user
            // sees anything. It runs only from the explicit apply/probe paths.
            Diagnostics.log(.sandbox, "kernel: esperando acción explícita (sin auto-activación al arrancar)")
        }

        // Feed first: the gate itself can be closed remotely by minBuild.
        if let cached = feedService.cached() {
            feed = cached
        }
        Task { [weak self] in
            guard let self else { return }
            if let fresh = await self.feedService.refresh() {
                self.feed = fresh
            }
        }

        let report = SecurityCore.evaluate()
        threat = report
        Sentinel.start()

        if report.isBlocking {
            license = LicenseSnapshot(
                state: .hostile,
                key: "",
                plan: "",
                expiresAt: nil,
                daysLeft: 0,
                features: [],
                tokenID: "",
                verifiedAt: nil
            )
            unlocked = false
            ready = true
            await reportThreat(report)
            return
        }

        if report.signals.contains(where: { $0.code == "clock.rollback" }) {
            // Do not extend offline grace from a clock that moved backwards.
            // Online activation still works, so an honest user can recover.
            license = .empty
        } else if let cached = licenseService.restoreCached(fallbackKey: "") {
            license = cached
        }

        // The panel opens only when the token and the clock agree, not
        // because a cached snapshot said `active`. The binary seal is reported
        // in Ajustes but no longer gates a re-signed or decrypted install.
        unlocked = Entitlement.isUnlocked

        ready = true

        if unlocked {
            // Start the downloads before the license/player round-trips.
            // The selected patch goes first: it is the package the first tap
            // will ask for, not HOLO at the end of the catalogue.
            let key = Entitlement.key
            var catalogue = aimPatches
            if let index = catalogue.firstIndex(where: { $0.id == selectedPatchID }) {
                catalogue.insert(catalogue.remove(at: index), at: 0)
            }
            Task.detached(priority: .userInitiated) {
                await PatchService.shared.prefetch(catalogue, licenseKey: key)
            }

            await refreshLicense(quiet: true)
            await refreshPlayerIntel(force: true)
            await refreshPlayer(force: true)

            // A badge that says ACTIVO must mean the container still holds the
            // patch, not that a previous launch said so. Re-check off the main
            // thread and let the pill follow the result.
            let pending = aimPatches.filter { patch in
                let state = PatchActivationStore.load()[PatchActivationStore.slot(patch)]
                switch state {
                case .applied, .installed, .delivered, .active: return true
                default: return false
                }
            }
            guard !pending.isEmpty else { return }
            Task.detached(priority: .utility) {
                for patch in pending {
                    _ = await PatchRunner.verify(patch, quiet: true)
                }
            }
        }
    }

    /// A pill tap should never be the moment the package starts downloading.
    /// Pulling the selected package in the background makes the first tap a
    /// local file read when the user takes a second to choose.
    private func warmSelection() {
        guard unlocked else { return }
        let key = Entitlement.key
        guard !key.isEmpty, let patch = aimPatches.first(where: { $0.id == selectedPatchID }) else { return }
        Task.detached(priority: .userInitiated) {
            _ = try? await PatchService.shared.package(for: patch, licenseKey: key)
        }
    }

    // MARK: - Activation

    func activate() async {
        guard !activating else { return }

        // Hard gate: no key is read, normalized or sent before consent.
        guard Terms.Store.isAccepted else {
            keyError = Terms.lockHint
            Haptics.error()
            return
        }

        let key = licenseService.normalize(keyInput)
        guard !licenseService.isPlaceholder(key) else {
            keyError = "Esa es la plantilla del ejemplo, no una key."
            Haptics.error()
            return
        }
        guard licenseService.isWellFormed(key) else {
            keyError = "La key no tiene el formato correcto."
            Haptics.error()
            return
        }

        // The UDID is never typed: read it from the device at the moment of
        // activation so a locked Keychain at launch cannot leave it stale.
        let deviceUDID = DeviceIdentity.udid
        udidInput = deviceUDID
        let udid = DeviceIdentity.normalizeUDID(deviceUDID)
        guard DeviceIdentity.isValidUDID(udid) else {
            keyError = "No se pudo leer el UDID de este iPhone. Reintenta."
            Haptics.error()
            return
        }
        guard DeviceIdentity.setUDID(udid) else {
            keyError = "No se pudo guardar el UDID."
            Haptics.error()
            return
        }
        udidInput = udid

        guard let threat, !threat.isBlocking else {
            keyError = "Entorno no verificado. No se puede activar."
            Haptics.error()
            return
        }

        activating = true
        keyError = nil
        defer { activating = false }

        do {
            let snapshot = try await licenseService.activate(key: key, udid: udid, threat: threat)
            license = snapshot
            unlocked = Entitlement.isUnlocked
            if snapshot.isActive, unlocked {
                keyInput = ""
                Haptics.success()
                Diagnostics.log(.license, "Key activa · \(snapshot.plan) · \(snapshot.daysLeft) días")
                show(Toast(text: "Bienvenido a MATRIX.", kind: .success))
                await refreshPlayerIntel(force: true)
                await refreshPlayer(force: true)
            } else {
                keyError = snapshot.state == .deviceMismatch
                    ? "Key activa en otro dispositivo. Libérala desde ese equipo."
                    : "La key no está activa."
                Haptics.error()
            }
        } catch {
            keyError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            Diagnostics.log(.license, "Activación falló: \(keyError ?? "sin detalle")")
            Haptics.error()
        }
    }

    func refreshLicense(quiet: Bool = false) async {
        let key = licenseService.currentKey(fallback: license.key)
        guard !key.isEmpty else { return }
        do {
            let snapshot = try await licenseService.verify(key: key, udid: DeviceIdentity.udid)
            license = snapshot
            unlocked = Entitlement.isUnlocked
        } catch {
            Diagnostics.log(.license, "Verificación falló: \(error.localizedDescription)")
            if !quiet {
                show(Toast(text: "No se pudo verificar la licencia.", kind: .error))
            }
        }
    }

    func release() async {
        let key = licenseService.currentKey(fallback: license.key)
        guard !key.isEmpty else { return }
        do {
            _ = try await licenseService.release(key: key, udid: DeviceIdentity.udid)
            license = .empty
            unlocked = false
            screen = .home
            show(Toast(text: "Key liberada de este dispositivo.", kind: .info))
        } catch {
            Diagnostics.log(.license, "Liberar falló: \(error.localizedDescription)")
            show(Toast(text: (error as? LocalizedError)?.errorDescription ?? "No se pudo liberar.", kind: .error))
        }
    }

    func renew() async {
        let key = licenseService.currentKey(fallback: license.key)
        guard !key.isEmpty else { return }
        do {
            let snapshot = try await licenseService.renew(key: key, udid: DeviceIdentity.udid)
            license = snapshot
            show(Toast(text: "Licencia renovada \(snapshot.daysLeft) días.", kind: .success))
            Haptics.success()
        } catch {
            Diagnostics.log(.license, "Renovar falló: \(error.localizedDescription)")
            show(Toast(text: (error as? LocalizedError)?.errorDescription ?? "No se pudo renovar.", kind: .error))
        }
    }

    func signOutLocal() {
        SecureStore.remove(account: S.keychainLicense)
        ClockGuard.reset()
        license = .empty
        unlocked = false
        player = nil
        playerIntel = nil
        playerIntelError = nil
        playerIntelLoading = false
        lastPlayerFetch = nil
        lastIntelFetch = nil
        intelToken = UUID()
        screen = .home
    }

    // MARK: - Player

    func refreshPlayerIntel(force: Bool = false) async {
        let uid = prefs.uid.filter(Self.isASCIIDigit)
        guard (5...15).contains(uid.count) else {
            playerIntel = nil
            playerIntelError = "UID inválido. Usa entre 5 y 15 dígitos."
            playerIntelLoading = false
            return
        }

        if playerIntel?.profile.uid != uid {
            playerIntel = PlayerIntelCache.load(uid: uid)
        }
        if !force, let last = lastIntelFetch, Date().timeIntervalSince(last) < 45 {
            return
        }

        let token = UUID()
        intelToken = token
        playerIntelLoading = true
        playerIntelError = nil
        defer {
            if intelToken == token {
                playerIntelLoading = false
            }
        }

        do {
            let snapshot = try await playerIntelService.lookup(uid: uid)
            guard !Task.isCancelled, intelToken == token, prefs.uid == uid else { return }
            playerIntel = snapshot
            lastIntelFetch = Date()
            PlayerIntelCache.save(snapshot)
            let detected = snapshot.profile.region.uppercased()
            if detected.count == 2, detected != prefs.region {
                prefs.region = detected
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, intelToken == token, prefs.uid == uid else { return }
            if playerIntel?.profile.uid != uid {
                playerIntel = PlayerIntelCache.load(uid: uid)
            }
            playerIntelError = (error as? LocalizedError)?.errorDescription
                ?? "No se pudo consultar el jugador."
        }
    }

    /// Keeps the equipped set current while Home or Jugador is on screen.
    /// The Cloudflare edge watches the provider and pushes a new snapshot over
    /// Server-Sent Events when the clothes change; the same snapshot carries a
    /// fresh outfit URL, so the stage downloads the new merged GLB without a
    /// manual retry. Older edges without /watch fall back to the 20s lookup.
    func watchPlayerIntel() async {
        var since: String?
        var watchedUID: String?
        var failures = 0

        while !Task.isCancelled {
            let uid = prefs.uid.filter(Self.isASCIIDigit)
            guard (5...15).contains(uid.count) else {
                await refreshPlayerIntel(force: true)
                return
            }
            if watchedUID != uid {
                watchedUID = uid
                since = nil
                failures = 0
            }

            do {
                let stream = await playerIntelService.watch(uid: uid, since: since)
                var received = false
                for try await update in stream {
                    received = true
                    failures = 0
                    guard !Task.isCancelled else { return }
                    guard prefs.uid == uid else { break }
                    since = update.etag
                    playerIntel = update.snapshot
                    lastIntelFetch = Date()
                    playerIntelError = nil
                    PlayerIntelCache.save(update.snapshot)
                    let detected = update.snapshot.profile.region.uppercased()
                    if detected.count == 2, detected != prefs.region {
                        prefs.region = detected
                    }
                }
                if Task.isCancelled { return }
                if prefs.uid != uid {
                    since = nil
                }
                if received {
                    // Stream reached the end of its edge lifetime; resume from the last etag.
                    if !(await pauseUnlessCancelled(400_000_000)) { return }
                } else {
                    failures += 1
                    if !(await pauseUnlessCancelled(Self.watchBackoff(failures))) { return }
                }
            } catch is CancellationError {
                return
            } catch PlayerIntelError.unsupported {
                await pollPlayerIntel(every: 20_000_000_000)
                return
            } catch PlayerIntelError.rateLimited {
                // The edge asked to back off; do not hammer it on reconnect.
                if !(await pauseUnlessCancelled(10_000_000_000)) { return }
            } catch {
                guard !Task.isCancelled else { return }
                failures += 1
                if playerIntel?.profile.uid != uid {
                    playerIntel = PlayerIntelCache.load(uid: uid)
                }
                if !(await pauseUnlessCancelled(Self.watchBackoff(failures))) { return }
            }
        }
    }

    private static func watchBackoff(_ failures: Int) -> UInt64 {
        let seconds = min(15, 1 << min(max(failures, 0), 4))
        return UInt64(seconds) * 1_000_000_000
    }

    private func pauseUnlessCancelled(_ nanoseconds: UInt64) async -> Bool {
        do {
            try await Task.sleep(nanoseconds: nanoseconds)
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    private func pollPlayerIntel(every nanoseconds: UInt64) async {
        await refreshPlayerIntel(force: true)
        while !Task.isCancelled {
            if !(await pauseUnlessCancelled(nanoseconds)) { return }
            await refreshPlayerIntel(force: true)
        }
    }

    /// Resolves any numeric UID; the edge detects the region, so the linked
    /// stats request reuses that region without a manual picker.
    func lookupPlayer(uid raw: String) async {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...15).contains(trimmed.count), trimmed.allSatisfy(Self.isASCIIDigit) else {
            playerIntelError = PlayerIntelError.invalidID.errorDescription
            Haptics.error()
            return
        }

        if prefs.uid != trimmed {
            prefs.uid = trimmed
            playerIntel = PlayerIntelCache.load(uid: trimmed)
            lastIntelFetch = nil
            lastPlayerFetch = nil
            playerError = nil
        }

        await refreshPlayerIntel(force: true)
        if playerIntel?.profile.uid == trimmed {
            await refreshPlayer(force: true)
        }
    }

    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    func refreshPlayer(force: Bool = false) async {
        guard Entitlement.isUnlocked else {
            unlocked = false
            return
        }
        if !force, let last = lastPlayerFetch, Date().timeIntervalSince(last) < 45 {
            return
        }
        guard !playerLoading else { return }

        playerLoading = true
        playerError = nil
        defer { playerLoading = false }

        let key = licenseService.currentKey(fallback: license.key)
        do {
            let snapshot = try await playerService.fetch(
                uid: prefs.uid,
                region: prefs.region,
                licenseKey: key
            )
            player = snapshot
            lastPlayerFetch = Date()
        } catch {
            let raw = (error as? LocalizedError)?.errorDescription ?? "Datos no disponibles."
            if raw.contains("429") {
                playerError = "Free Fire está limitando las consultas. Reintenta en un minuto."
            } else if raw.contains("403") {
                playerError = "El servidor rechazó la consulta. Revisa tu key."
            } else {
                playerError = raw
            }
        }
    }

    func savePlayerIdentity(uid: String, region: String) {
        let cleanUID = uid.filter(Self.isASCIIDigit)
        let cleanRegion = region.uppercased().filter { $0.isLetter }
        let uidChanged = prefs.uid != cleanUID
        prefs.uid = cleanUID
        prefs.region = cleanRegion
        if uidChanged {
            playerIntel = PlayerIntelCache.load(uid: cleanUID)
            lastIntelFetch = nil
            lastPlayerFetch = nil
            playerError = nil
        }
        Task {
            await refreshPlayerIntel(force: true)
            await refreshPlayer(force: true)
        }
    }

    // MARK: - Cart

    func addToCart(_ product: StoreProduct) {
        if let index = cart.firstIndex(where: { $0.product.id == product.id }) {
            cart[index].quantity += 1
        } else {
            cart.append(CartLine(product: product, quantity: 1))
        }
        Haptics.tap()
        show(Toast(text: "\(product.name) añadido.", kind: .info))
    }

    func removeFromCart(_ product: StoreProduct) {
        cart.removeAll { $0.product.id == product.id }
    }

    func clearCart() {
        cart.removeAll()
    }

    func checkout() {
        guard !cart.isEmpty else { return }
        let total = cartTotal
        cart.removeAll()
        showCart = false
        Haptics.success()
        show(Toast(text: "Orden creada por \(total) 💎. Soporte te contacta.", kind: .success))
    }

    // MARK: - Chrome

    func show(_ toast: Toast) {
        self.toast = toast
        let id = toast.id
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self?.toast?.id == id {
                self?.toast = nil
            }
        }
    }

    func copyKey() {
        UIPasteboard.general.string = license.key
        Haptics.tap()
        show(Toast(text: "Key copiada.", kind: .info))
    }

    // MARK: - Attestation

    private func reportThreat(_ report: ThreatReport) async {
        guard let body = try? JSONSerialization.data(withJSONObject: [
            "device": DeviceIdentity.fingerprint,
            "build": BuildInfo.version,
            "report": report.encoded,
        ]) else { return }

        let _: EmptyPayload? = try? await APIClient.shared.request(
            path: S.attestPath,
            method: "POST",
            body: body,
            licenseKey: ""
        )
    }
}

struct EmptyPayload: Decodable {}
