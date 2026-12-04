import SwiftUI

/// Full compatibility table.
///
/// Every row is a supported version line, the backend it uses, and — when the
/// running device falls inside it — a green check plus a CURRENT badge. The
/// rows come from `CompatibilityMatrix`, which delegates to
/// `ExploitSupportPolicy`, so this screen cannot advertise a build the exploit
/// would refuse.
struct CompatibilityView: View {
    @Environment(\.appLanguage) private var language
    @EnvironmentObject private var appState: AppState

    private var currentRow: CompatibilityRange? {
        let v = AppInfo.versionTuple
        return CompatibilityMatrix.row(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.cachedOSBuild,
            isA10: DeviceCPU.isA10
        )
    }

    var body: some View {
        List {
            Section {
                deviceSummary
            } header: {
                Text(language.text("compat.this_device"))
            }

            Section {
                ForEach(CompatibilityMatrix.rows) { row in
                    rowView(row)
                }
            } header: {
                Text(language.text("settings.verified_versions"))
            } footer: {
                Text(language.text("settings.supported_versions_footer"))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                TelegramChannelRow()
            } header: {
                Text("community.section")
            } footer: {
                Text("community.telegram_footer")
            }
        }
        .navigationTitle(language.text("settings.compatibility"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var deviceSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(AppInfo.osVersion) (\(AppInfo.cachedOSBuild))")
                    .font(.headline)
                Spacer(minLength: 8)
                Text(language.text(appState.isSupported ? "settings.supported" : "settings.unsupported"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(appState.isSupported ? Color.green : Color.red)
            }

            Text(AppInfo.displayMachineName)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text(language.text("compat.backend"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(SandboxAccess.backend.displayName)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(AppTheme.accent.opacity(0.15))
                    )
                    .foregroundStyle(AppTheme.accent)
            }

            if let message = appState.unsupportedMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    private func rowView(_ row: CompatibilityRange) -> some View {
        let active = row.id == currentRow?.id
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(active ? Color.green : Color.secondary)

                Text(row.osLabel)
                    .font(.body.weight(.medium))

                Spacer(minLength: 6)

                Text(row.backend.rawValue)
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(AppTheme.accent.opacity(0.15)))
                    .foregroundStyle(AppTheme.accent)

                if active {
                    Text(language.text("compat.current"))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.green.opacity(0.18)))
                        .foregroundStyle(Color.green)
                }
            }

            Text(row.range)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let noteKey = row.noteKey {
                Text(language.text(noteKey))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
