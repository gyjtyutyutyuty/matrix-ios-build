import SwiftUI
import UIKit

/// Registro de Ajustes: feed, sandbox, licencia y parches en un solo sitio.
///
/// Es el mismo buffer que escribe `Diagnostics`: estilo iOS, sin consola ni
/// Xcode. Los filtros se aplican en memoria sobre 300 entradas como máximo.
struct LogsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var filter: Diagnostics.Category?
    @State private var entries: [Diagnostics.Entry] = []
    @State private var copied = false

    var body: some View {
        ZStack {
            PlexusBackground(intensity: 0.45)
            ScreenScroll(topPadding: 8) {
                header
                filterRow
                if entries.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 8) {
                        ForEach(entries) { entry in
                            row(entry)
                        }
                    }
                }
            }
        }
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: Diagnostics.changed)) { _ in
            reload()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("REGISTRO")
                        .font(Theme.body(10, weight: .heavy))
                        .tracking(2.4)
                        .foregroundStyle(Theme.blue)
                    Text("Eventos del dispositivo")
                        .font(Theme.display(22))
                        .foregroundStyle(Theme.text)
                }
                Spacer()
                Button {
                    Haptics.tap()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .padding(10)
                        .background(Circle().fill(Theme.surface))
                }
                .buttonStyle(PressStyle())
            }

            HStack(spacing: 10) {
                GhostButton(title: "Copiar", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = Diagnostics.text
                    copied = true
                    Haptics.success()
                }
                .disabled(entries.isEmpty)
                GhostButton(title: "Limpiar", systemImage: "trash", tint: Theme.danger) {
                    Diagnostics.clear()
                    reload()
                    Haptics.tap()
                }
                .disabled(entries.isEmpty)
            }
        }
    }

    // MARK: - Filters

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "Todo", active: filter == nil) { filter = nil }
                ForEach(Diagnostics.Category.allCases) { category in
                    chip(title: category.title, active: filter == category) { filter = category }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func chip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
            reload()
        } label: {
            Text(title.uppercased())
                .font(Theme.body(9, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(active ? Theme.base : Theme.textMuted)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(active ? Theme.ice : Theme.surface)
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(active ? .clear : Theme.stroke, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(PressStyle(scale: 0.96))
    }

    // MARK: - Rows

    private func row(_ entry: Diagnostics.Entry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.kind.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint(entry.kind))
                .frame(width: 22, height: 22)
                .background(Circle().fill(tint(entry.kind).opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.kind.title.uppercased())
                        .font(Theme.body(8, weight: .heavy))
                        .tracking(1)
                        .foregroundStyle(tint(entry.kind))
                    Text(time(entry.date))
                        .font(Theme.mono(9, weight: .regular))
                        .foregroundStyle(Theme.textFaint)
                    Spacer(minLength: 0)
                }
                Text(entry.message)
                    .font(Theme.mono(10, weight: .regular))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.textFaint)
            Text("Sin eventos")
                .font(Theme.body(13, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
            Text("Feed, sandbox y parches aparecen aquí en cuanto ocurre algo.")
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: - Data

    private func reload() {
        let all = Diagnostics.entries
        if let filter {
            entries = all.filter { $0.category == filter.rawValue }
        } else {
            entries = all
        }
        if entries.isEmpty { copied = false }
    }

    private func tint(_ category: Diagnostics.Category) -> Color {
        switch category {
        case .feed: return Theme.blue
        case .sandbox: return Theme.ice
        case .license: return Theme.success
        case .patch: return Theme.blue
        case .app: return Theme.textMuted
        }
    }

    private func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}
