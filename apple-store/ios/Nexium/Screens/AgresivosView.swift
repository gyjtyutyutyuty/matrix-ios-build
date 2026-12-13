import SwiftUI

struct AgresivosView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        SoonPage(
            eyebrow: "Colección",
            title: "Agresivos",
            cardEyebrow: "Colección · reescribiendo",
            copy: "La colección completa vuelve en el próximo drop. Mientras tanto, los parches AIM se activan desde Inicio con un botón.",
            symbol: "scope",
            actionTitle: "ACTIVAR PARCHES"
        ) {
            Haptics.tap()
            state.screen = .home
        }
    }
}
