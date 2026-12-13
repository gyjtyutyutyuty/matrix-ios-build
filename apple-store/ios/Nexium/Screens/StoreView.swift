import SwiftUI

struct StoreView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        SoonPage(
            eyebrow: "Catálogo",
            title: "Store",
            cardEyebrow: "Drop 05 · En taller",
            copy: "El Store reaparece con el nuevo catálogo de drops, créditos y canjes. Las keys no cambian: cuando abra, entra con la misma.",
            symbol: "bag",
            actionTitle: "VOLVER AL INICIO"
        ) {
            Haptics.tap()
            state.screen = .home
        }
    }
}
