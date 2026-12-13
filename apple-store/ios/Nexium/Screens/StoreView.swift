import SwiftUI

/// Store is closed for the new catalogue. Cart, products and currency stay in
/// the model so reopening it later is a one-line change.
struct StoreView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScreenScroll(topPadding: 14) {
            ScreenHeader(
                eyebrow: "Catálogo",
                title: "Tienda",
                subtitle: "El nuevo catálogo de drops y canjes está en taller."
            )

            SoonCard(
                mark: "bag",
                eyebrow: "DROP 05 · EN TALLER",
                title: "PRÓXIMAMENTE",
                copy: "Vuelve con el próximo drop. Tu key no cambia: cuando abra, entras con la misma.",
                actionTitle: "Volver al inicio",
                actionSymbol: "house.fill"
            ) {
                Haptics.tap()
                state.screen = .home
            }

            HStack(spacing: 10) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
                Text("Los canjes requieren una key activa en este dispositivo.")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(0.22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
        }
    }
}
