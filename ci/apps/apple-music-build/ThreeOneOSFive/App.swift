import SwiftUI
import UIKit

@main
struct ThreeOneOSFiveApp: App {
    @UIApplicationDelegateAdaptor(ThreeOneOSFiveAppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var licenseManager = LicenseManager()
    @AppStorage("trystore.hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("trystore.themeMode") private var themeMode = "dark"
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var fileOperationCoordinator = FileOperationCoordinator();
    @StateObject private var tamperMonitor = TamperMonitor()
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @Environment(\.scenePhase) private var scenePhase

    init() {
        setupLogCapture()
        SecuritySuiteProbe.denyDebugger()
        log("app: 3105 launching — iOS \(AppInfo.osVersion) (\(AppInfo.osBuild)) \(AppInfo.machineName)")
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: languageCode) ?? .english
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if appState.securityBlocked {
                    SecurityBlockView(reason: appState.securityMessage)
                } else if !hasCompletedOnboarding {
                    OnboardingView { hasCompletedOnboarding = true }
                } else {
                    ContentView()
                        .environmentObject(licenseManager)
                }
            }
                .environmentObject(appState)
                .environmentObject(patchDraftCoordinator)
                .environmentObject(fileOperationCoordinator)
                .environment(\.appLanguage, language)
                .environment(\.locale, language.locale)
                .onAppear {
                    appState.evaluateRuntimeSecurity()
                    if appState.securityBlocked {
                        licenseManager.handleRuntimeTamper()
                    }
                    tamperMonitor.start { issue in
                        appState.blockForTamper(issue)
                        licenseManager.handleRuntimeTamper()
                    }
                    licenseManager.beginLaunchSession()
                    appState.detectSupport()
                }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                appState.evaluateRuntimeSecurity()
                if appState.securityBlocked {
                    licenseManager.handleRuntimeTamper()
                }
                licenseManager.beginLaunchSession()
                appState.detectSupport()
            }
            .onOpenURL { url in
                patchDraftCoordinator.presentImport(url)
            }
            .preferredColorScheme(.dark)
        }
    }
}

final class ThreeOneOSFiveAppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) {
        let restored = DevicePatchService.restoreAllExistingReceipts()
        log("patch: app termination restored \(restored) active receipt(s)")
    }
}

class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?
    @Published var kernelExploitRunning = false
    @Published private(set) var integrityStatus: DeviceIntegrityReport.Status = .trusted
    @Published private(set) var integrityCheckedAt: Date?
    @Published private(set) var isReconcilingPatches = false
    @Published var securityBlocked = false
    @Published var securityMessage = ""

    private var autoRunAttempted = false

    var canUseProtectedFeatures: Bool {
        isSupported && integrityStatus.isTrusted && !securityBlocked
    }

    var integrityLabel: String { integrityStatus.label }
    var integrityDetail: String { integrityStatus.detail }

    var exploitMethodName: String { KernelExploit.methodName }

    /// Hardware-backed launch gate. A debugger, an injected dylib or a
    /// modified binary closes the gate before the licence view renders.
    func evaluateRuntimeSecurity() {
        switch RuntimeProbe.currentState() {
        case .ok, .unavailable:
            securityBlocked = false
            securityMessage = ""
        case .blockedByDebug:
            securityBlocked = true
            securityMessage = "Debugger attached. Detach it and relaunch Apple Music."
        case .blockedBySimulator:
            securityBlocked = true
            securityMessage = "Simulator execution is not permitted for this build."
        case .blockedByTamper:
            securityBlocked = true
            securityMessage = "This device or process has been tampered with. Remove the tooling and relaunch."
        }
    }

    func blockForTamper(_ issue: HardeningIssue) {
        securityBlocked = true
        securityMessage = "Security check failed: \(issue.logDescription)."
    }

    var kernelExploitApplicable: Bool {
        KernelExploit.isApplicable(
            major: AppInfo.versionTuple.major,
            minor: AppInfo.versionTuple.minor,
            patch: AppInfo.versionTuple.patch,
            build: AppInfo.osBuild
        )
    }

    var isSupported: Bool { unsupportedMessage == nil }

    @MainActor
    func reconcilePatchesIfNeeded(licenseManager: LicenseManager) {
        guard (licenseManager.requiresPatchRestore || licenseManager.isExpired), !isReconcilingPatches else { return }
        isReconcilingPatches = true
        log("patch: reconciling existing receipts before protected access")
        DispatchQueue.global(qos: .userInitiated).async {
            let restored = DevicePatchService.restoreAllExistingReceipts()
            DispatchQueue.main.async {
                self.isReconcilingPatches = false
                if restored > 0 {
                    licenseManager.markPatchRestoreCompleted()
                    log("patch: launch reconciliation restored \(restored) receipt(s)")
                } else {
                    log("patch: launch reconciliation found no restorable receipts")
                }
            }
        }
    }

    func detectSupport() {
        evaluateRuntimeSecurity()
        guard !securityBlocked else {
            unsupportedMessage = nil
            exploitStatus = .unsupported("security gate")
            return
        }
        let integrity = DeviceIntegrityReport.evaluate()
        integrityStatus = integrity.status
        integrityCheckedAt = integrity.checkedAt
        if !integrity.status.isTrusted {
            log("security: protected actions blocked — \(integrity.status.detail)")
        }

        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            exploitStatus = .success(method: "Simulator preview")
        }
#endif

        unsupportedMessage = supported ? nil : "iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))"
        if let unsupportedMessage {
            exploitStatus = .unsupported(unsupportedMessage)
            return
        }

        let applicable = KernelExploit.isApplicable(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
        guard applicable else { return }

        SandboxAccess.prepare()
        log("sandbox: backend=\(SandboxAccess.backend.displayName) group=\(SandboxAccess.appGroup ?? "none")")
        refreshKernelExploitStatus()
        maybeAutoRunKernelExploit()
    }

    private func maybeAutoRunKernelExploit() {
        guard UIDevice.current.userInterfaceIdiom != .pad else {
            log("app: iPad safety mode — automatic kernel exploit disabled")
            return
        }
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed,
              !autoRunAttempted else { return }
        autoRunAttempted = true
        log("app: starting kernel exploit automatically")
        runKernelExploitIfNeeded()
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }

        // iOS < 26: kernel R/W success persists (no sandbox probe)
        // iOS >= 26: verify full sandbox escape is still active
        if KernelExploit.requiresSandboxEscape {
            if KernelExploit.hasSandboxAccess() {
                if !exploitStatus.isSuccess {
                    exploitStatus = .success(method: KernelExploit.methodName)
                    log("app: existing sandbox access is still active; skipping \(KernelExploit.methodName)")
                }
            } else if exploitStatus.isSuccess {
                exploitStatus = .notStarted
                log("app: sandbox access is no longer active")
            }
        }
    }

    func runKernelExploitIfNeeded() {
        guard UIDevice.current.userInterfaceIdiom != .pad else {
            log("app: iPad safety mode — kernel exploit request blocked")
            return
        }
        refreshKernelExploitStatus()
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed else { return }
        kernelExploitRunning = true
        exploitStatus = .notStarted
        let method = KernelExploit.methodName
        log("app: running \(method) on background...")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.run()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                if ok {
                    self.exploitStatus = .success(method: method)
                    if KernelExploit.requiresSandboxEscape {
                        log("app: \(method) success — sandbox access verified")
                    } else {
                        log("app: \(method) success — kernel access active")
                    }
                } else {
                    self.exploitStatus = .failed(method: method, code: -1)
                    log("app: \(method) failed — relaunch the app before retrying")
                }
            }
        }
    }
}
