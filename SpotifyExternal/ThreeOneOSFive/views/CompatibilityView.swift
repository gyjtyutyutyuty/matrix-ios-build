import SwiftUI
import UIKit

/// The access chain is not one exploit. This screen names every backend that
/// ships in the binary, the exact version ranges each one covers, and the
/// builds that were verified for it. It reads the same policy the runtime uses,
/// so the list cannot drift from what the next apply will actually do.
struct CompatibilityView: View {
    @EnvironmentObject private var appState: AppState

    private struct Backend: Identifiable {
        let id: String
        let title: String
        let range: String
        let detail: String
        let symbols: String
        let tint: Color
    }

    private let backends: [Backend] = [
        Backend(
            id: "kernel",
            title: "KERNEL R/W",
            range: "iOS 17.0 – 18.7.1",
            detail: "kexploit_opa334 establishes kernel read/write, sandbox_escape patches the credential, then the app writes the game container directly.",
            symbols: "kexploit_opa334.m · offsets.m · krw.m · sandbox_escape.m",
            tint: AppPalette.brand
        ),
        Backend(
            id: "bad_query",
            title: "BAD_QUERY",
            range: "iOS 26.0 – 26.6.x",
            detail: "Grant-based container access. Verified across the whole 26.6 line, including 26.6.2, which the older range stopped short of.",
            symbols: "bad_query.c · mcm_bridge.m",
            tint: Color(red: 0.36, green: 0.78, blue: 1.0)
        ),
        Backend(
            id: "worse_query",
            title: "WORSE_QUERY",
            range: "iOS 26.7 – 26.7.3 · 27.0 – 27.3",
            detail: "Local-only path for the 26.7 and 27 lines. It requires the App Group entitlement and a Caches recovery pass before the container probe.",
            symbols: "worse_query.m · sandbox_escape.m",
            tint: Color(red: 0.96, green: 0.63, blue: 0.28)
        ),
        Backend(
            id: "tunnel",
            title: "PAIRING TUNNEL",
            range: "iOS 18.7.2 +",
            detail: "Build-agnostic Airlift path over lockdownd and AirTraffic using the pairing record. No kernel offsets involved.",
            symbols: "PairingController.swift · PairingTunnelService.swift · GrappaHelper.m",
            tint: Color(red: 0.82, green: 0.55, blue: 0.98)
        )
    ]

    private var version: OperatingSystemVersion {
        ProcessInfo.processInfo.operatingSystemVersion
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppPremiumBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        header
                        currentDevice
                        ForEach(backends) { backend in
                            backendCard(backend)
                        }
                        verifiedBuilds
                        footer
                    }
                    .padding(.horizontal, AppSpacing.screenInset)
                    .padding(.top, AppSpacing.m)
                    .padding(.bottom, AppSpacing.xxl)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Status")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(AppPalette.textPrimary)
            Text("Access chain and verified builds on this device")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 2)
    }

    private var currentDevice: some View {
        VStack(alignment: .leading, spacing: 10) {
            ExternalSectionLabel(text: "THIS DEVICE", trailing: AppInfo.machineName)
            HStack(spacing: 10) {
                metric(
                    "IOS",
                    AppInfo.osVersion,
                    caption: AppInfo.osBuild
                )
                metric(
                    "BACKEND",
                    ExploitSupportPolicy.backendName(
                        major: version.majorVersion,
                        minor: version.minorVersion,
                        patch: version.patchVersion
                    ).uppercased(),
                    caption: appState.exploitStatus.isSuccess ? "ACTIVE" : "STANDBY"
                )
                metric(
                    "VERIFIED",
                    "\(ExploitSupportPolicy.verifiedVersions.count)",
                    caption: "BUILDS"
                )
            }
        }
        .padding(14)
        .externalCard(radius: 16)
    }

    private func metric(_ title: String, _ value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .default))
                .tracking(0.6)
                .foregroundStyle(AppPalette.textTertiary)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .default))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.system(size: 11, weight: .semibold, design: .default))
                .foregroundStyle(AppPalette.brand)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func backendCard(_ backend: Backend) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(backend.tint)
                    .frame(width: 8, height: 8)
                Text(backend.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppPalette.textPrimary)
                Spacer(minLength: 0)
                Text(backend.range)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(AppPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(backend.detail)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(backend.symbols)
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(AppPalette.textTertiary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
        .padding(14)
        .externalCard(radius: AppRadius.panel, selected: isCurrentBackend(backend.id))
    }

    private func isCurrentBackend(_ id: String) -> Bool {
        let name = ExploitSupportPolicy.backendName(
            major: version.majorVersion,
            minor: version.minorVersion,
            patch: version.patchVersion
        )
        return name == id
    }

    private var verifiedBuilds: some View {
        VStack(alignment: .leading, spacing: 10) {
            ExternalSectionLabel(
                text: "VERIFIED BUILDS",
                trailing: "\(ExploitSupportPolicy.verifiedVersions.reduce(0) { $0 + $1.builds.count }) TOTAL"
            )
            ForEach([17, 18, 26, 27], id: \.self) { major in
                let versions = ExploitSupportPolicy.verifiedVersions.filter { $0.major == major }
                if !versions.isEmpty {
                    majorGroup(major: major, versions: versions)
                }
            }
        }
        .padding(14)
        .externalCard(radius: 16)
    }

    private func majorGroup(
        major: Int,
        versions: [ExploitSupportPolicy.VerifiedVersion]
    ) -> some View {
        let builds = versions.reduce(0) { $0 + $1.builds.count }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("iOS \(major)")
                    .font(.system(size: 12, weight: .semibold, design: .default))
                    .tracking(0.8)
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                Text("\(versions.count) VERSIONS / \(builds) BUILDS")
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .tracking(0.8)
                    .foregroundStyle(AppPalette.textTertiary)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 82), spacing: 5)],
                alignment: .leading,
                spacing: 5
            ) {
                ForEach(versions) { item in
                    Text(item.version)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(AppPalette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            Text(versions.flatMap(\.builds).prefix(12).joined(separator: "  ·  "))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(AppPalette.textTertiary)
                .lineLimit(2)
        }
        .padding(10)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var footer: some View {
        Text("The runtime selects the chain at launch; unsupported builds stop at the status card instead of guessing offsets. All four backends are compiled into this binary.")
            .font(.system(size: 11, weight: .regular, design: .default))
            .foregroundStyle(AppPalette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
