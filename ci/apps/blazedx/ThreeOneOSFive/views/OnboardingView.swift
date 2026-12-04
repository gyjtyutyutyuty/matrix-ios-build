import SwiftUI

private enum OnboardingStep: Int, CaseIterable {
    case language = 0, welcome, versions, install

    var next: OnboardingStep? { Self(rawValue: rawValue + 1) }
    var prev: OnboardingStep? { Self(rawValue: rawValue - 1) }
}

struct OnboardingView: View {
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @State private var step: OnboardingStep = .language
    @State private var dragOffset: CGFloat = 0
    var onComplete: () -> Void

    private var language: AppLanguage { AppLanguage(rawValue: languageCode) ?? .english }

    var body: some View {
        ZStack {
            BlazedInterfaceBackground()

            VStack(spacing: 0) {
                header
                pageContent
                controls
            }
        }
        .tint(AppTheme.accent)
        .buttonStyle(BlazePulseButtonStyle())
        .animation(.spring(response: 0.38, dampingFraction: 0.84), value: step)
        .animation(.spring(response: 0.38, dampingFraction: 0.84), value: languageCode)
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { s in
                    Capsule()
                        .fill(s.rawValue <= step.rawValue ? AppTheme.accent : Color.secondary.opacity(0.22))
                        .frame(height: 4)
                        .frame(maxWidth: s == step ? 28 : 18)
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
                }
            }
            .padding(.horizontal, AppTheme.pageInset)
            .padding(.top, 18)

            Text(language.text("onboarding.step", "\(step.rawValue + 1)", "\(OnboardingStep.allCases.count)"))
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.72))
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        ZStack {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { s in
                if s == step {
                    page(for: s)
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                        .id("page-\(s.rawValue)-\(languageCode)")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func page(for s: OnboardingStep) -> some View {
        switch s {
        case .language: languagePage
        case .welcome: welcomePage
        case .versions: versionsPage
        case .install: installPage
        }
    }

    private func languageNativeName(for option: AppLanguage) -> String {
        switch option.rawValue {
        case "en": return "English"
        case "es": return "Español"
        case "pt-BR": return "Português"
        case "vi": return "Tiếng Việt"
        default: return "简体中文"
        }
    }

    private var languagePage: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            BlazedBrandArtwork(size: 104)
            VStack(spacing: 8) {
                Text(language.text("onboarding.language_title"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(language.text("onboarding.language_subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            VStack(spacing: 10) {
                ForEach(AppLanguage.allCases) { option in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            languageCode = option.rawValue
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.displayName)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text(languageNativeName(for: option))
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.64))
                            }
                            Spacer()
                            if languageCode == option.rawValue {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppTheme.accent)
                                    .font(.title3)
                                    .transition(.scale.combined(with: .opacity))
                            } else {
                                Image(systemName: "circle")
                                    .foregroundStyle(.secondary.opacity(0.5))
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.42))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(AppTheme.glow.opacity(languageCode == option.rawValue ? 0.16 : 0.06))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(languageCode == option.rawValue ? AppTheme.glow : Color.white.opacity(0.08), lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(BlazePulseButtonStyle())
                }
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 12)
        }
    }

    private var welcomePage: some View {
        VStack {
            Spacer(minLength: 10)
            VStack(spacing: 18) {
                BlazedBrandArtwork(size: 104)
                VStack(spacing: 10) {
                    Text(language.text("onboarding.welcome_title"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text(language.text("onboarding.welcome_message"))
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                Label(language.text("onboarding.welcome_badge"), systemImage: "checkmark.seal.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.glow)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.32), in: Capsule())
                    .overlay(Capsule().stroke(AppTheme.glow.opacity(0.38), lineWidth: 1))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.black.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(AppTheme.glow.opacity(0.09))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(AppTheme.glow.opacity(0.42), lineWidth: 1)
            )
            .padding(.horizontal, 20)
            Spacer(minLength: 10)
        }
    }

    private var versionsPage: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)
             ZStack {
                 RoundedRectangle(cornerRadius: 18, style: .continuous)
                     .fill(Color.black.opacity(0.38))
                     .overlay(
                         RoundedRectangle(cornerRadius: 18, style: .continuous)
                             .fill(AppTheme.glow.opacity(0.12))
                     )
                     .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AppTheme.glow.opacity(0.4), lineWidth: 1))
                     .frame(width: 72, height: 72)
                 Image(systemName: "iphone.gen2")
                     .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(AppTheme.accent)
            }
            VStack(spacing: 8) {
                Text(language.text("onboarding.versions_title"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(language.text("onboarding.versions_subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(ExploitSupportPolicy.supportedMajorVersions, id: \.self) { major in
                    versionRow(
                        icon: "checkmark.circle.fill",
                        title: "iOS \(major)",
                        value: language.text(
                            "onboarding.build_count",
                            "\(ExploitSupportPolicy.buildCount(forMajor: major))"
                        ),
                        color: .green
                    )
                }
            }
            .padding(.horizontal, 20)
            Text(language.text("onboarding.versions_footer", AppInfo.osVersion, AppInfo.osBuild))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.64))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer(minLength: 8)
        }
    }

    private var installPage: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)
             ZStack {
                 RoundedRectangle(cornerRadius: 10, style: .continuous)
                     .fill(Color.black.opacity(0.38))
                     .overlay(
                         RoundedRectangle(cornerRadius: 10, style: .continuous)
                             .fill(AppTheme.glow.opacity(0.12))
                     )
                     .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AppTheme.glow.opacity(0.4), lineWidth: 1))
                     .frame(width: 72, height: 72)
                 Image(systemName: "exclamationmark.shield.fill")
                     .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(AppTheme.glow)
            }
            VStack(spacing: 8) {
                Text(language.text("onboarding.install_title"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(language.text("onboarding.install_message"))
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)
            }
            VStack(alignment: .leading, spacing: 10) {
                installBullet(icon: "checkmark.seal.fill", text: language.text("onboarding.install_ok"), color: .green)
                installBullet(icon: "xmark.octagon.fill", text: language.text("onboarding.install_bad"), color: .red)
            }
            .padding(14)
             .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.40))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AppTheme.glow.opacity(0.09)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AppTheme.glow.opacity(0.32), lineWidth: 1))
             )
            .padding(.horizontal, 20)
            Text(language.text("onboarding.install_footer"))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.64))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer(minLength: 8)
        }
    }

    private func versionRow(icon: String, title: String, value: String, color: Color) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            Spacer()
            Text(value).font(.subheadline.monospaced()).foregroundStyle(.white.opacity(0.64))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(0.40))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(AppTheme.glow.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AppTheme.glow.opacity(0.32), lineWidth: 1))
        )
    }

    private func installBullet(icon: String, text: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.body.weight(.semibold))
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                if step != .language {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                            if let prev = step.prev { step = prev }
                        }
                    } label: {
                        Label(language.text("common.back"), systemImage: "chevron.left")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BlazeButtonStyle())
                    .controlSize(.large)
                }

                Button {
                    if let next = step.next {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                            step = next
                        }
                    } else {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            onComplete()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(language.text(step == .install ? "common.finish" : "common.next"))
                        if step != .install {
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(BlazeButtonStyle())
                .controlSize(.large)
            }
            .padding(.horizontal, 20)

            if step == .language {
                Text(language.text("onboarding.language_hint"))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.66))
            }
        }
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.34))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppTheme.glow.opacity(0.24))
                .frame(height: 1)
        }
    }
}

enum OnboardingStore {
    static let completedVersionKey = "onboarding.completedVersion"
    static let completedFingerprintKey = "onboarding.completedFingerprint"

    static var currentVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(v) (\(b))"
    }

    /// Per-install token: executable mtime changes on every overwrite even if version stays the same.
    static var bundleToken: String {
        if let exe = Bundle.main.executablePath,
           let attrs = try? FileManager.default.attributesOfItem(atPath: exe),
           let date = attrs[.modificationDate] as? Date {
            return String(Int(date.timeIntervalSince1970))
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: Bundle.main.bundlePath),
           let date = (attrs[.creationDate] as? Date) ?? (attrs[.modificationDate] as? Date) {
            return String(Int(date.timeIntervalSince1970))
        }
        return "0"
    }

    static var currentFingerprint: String { "\(currentVersion)#\(bundleToken)" }

    static var completedVersion: String? {
        UserDefaults.standard.string(forKey: completedVersionKey)
    }

    static var completedFingerprint: String? {
        UserDefaults.standard.string(forKey: completedFingerprintKey)
    }

    static func shouldShow() -> Bool {
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--skip-onboarding") { return false }
        if ProcessInfo.processInfo.arguments.contains("--reset-onboarding") { return true }
#endif
        let fp = currentFingerprint
        if let stored = completedFingerprint, !stored.isEmpty {
            return stored != fp
        }
        // Migration: old installs only have completedVersion
        if let completed = completedVersion, !completed.isEmpty {
            if completed == currentVersion {
                // Same version, migrate silently — next overwrite will be detected via fingerprint
                UserDefaults.standard.set(fp, forKey: completedFingerprintKey)
                return false
            }
            return true
        }
        return true
    }

    static func markCompleted() {
        UserDefaults.standard.set(currentVersion, forKey: completedVersionKey)
        UserDefaults.standard.set(currentFingerprint, forKey: completedFingerprintKey)
    }
}
