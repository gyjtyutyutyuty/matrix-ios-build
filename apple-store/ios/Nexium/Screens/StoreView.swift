import SwiftUI

struct StoreView: View {
    @EnvironmentObject private var state: AppState

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScreenScroll(topPadding: 14) {
            header
            featured
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(state.products) { product in
                    productCard(product)
                }
            }
            note
        }
        .sheet(isPresented: $state.showCart) {
            CartSheet()
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.base.opacity(0.98))
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            ScreenHeader(
                eyebrow: "Catálogo",
                title: "Tienda",
                subtitle: "Diamantes, pases y servicios. Entrega por soporte."
            )
            Spacer(minLength: 8)
            Button {
                Haptics.tap()
                state.showCart = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bag.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.surface))
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                    if state.cartCount > 0 {
                        Text("\(state.cartCount)")
                            .font(Theme.body(9, weight: .heavy))
                            .foregroundStyle(.black)
                            .frame(minWidth: 16, minHeight: 16)
                            .padding(2)
                            .background(Circle().fill(Theme.ice))
                            .offset(x: 4, y: -4)
                    }
                }
            }
            .buttonStyle(PressStyle())
            .padding(.top, 18)
        }
    }

    private var featured: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Pill(text: "DROP 04", tint: Theme.ice)
                Text("Pase Élite Plus")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.text)
                Text("20 niveles + 400 tokens + skins de temporada")
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let product = state.products.first(where: { $0.id == "pass-elite-plus" }) {
                        state.addToCart(product)
                    }
                } label: {
                    Text("Añadir · 599 💎")
                        .font(Theme.body(12, weight: .heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.iceGradient))
                }
                .buttonStyle(PressStyle())
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
            Image("BunnyPoster")
                .resizable()
                .scaledToFit()
                .frame(width: 110)
                .offset(y: 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.blue.opacity(0.28), Theme.blueDeep.opacity(0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .stroke(Theme.blue.opacity(0.35), lineWidth: 1)
                )
        )
        .clipped()
    }

    private func productCard(_ product: StoreProduct) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol(for: product.glyph))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ice)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.blue.opacity(0.16)))
                Spacer()
                if let tag = product.tag {
                    Pill(text: tag, tint: Theme.blue)
                }
            }
            Text(product.name)
                .font(Theme.title(14))
                .foregroundStyle(Theme.text)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Text(product.subtitle)
                .font(Theme.body(10))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                Text("\(product.price) 💎")
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.ice)
                Spacer()
                Button {
                    state.addToCart(product)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.iceGradient))
                }
                .buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private var note: some View {
        Text("Los precios están en diamantes del juego. La entrega se coordina con soporte tras confirmar el pago.")
            .font(Theme.body(10))
            .foregroundStyle(Theme.textFaint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func symbol(for glyph: String) -> String {
        switch glyph {
        case "ticket": return "ticket.fill"
        case "star": return "star.fill"
        case "bolt": return "bolt.fill"
        case "diamond": return "diamond.fill"
        case "calendar": return "calendar"
        case "chart": return "chart.line.uptrend.xyaxis"
        case "shield": return "shield.lefthalf.filled"
        case "pencil": return "pencil"
        case "sliders": return "slider.horizontal.3"
        default: return "cube.fill"
        }
    }
}

struct CartSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PlexusBackground(intensity: 0.4)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("CARRITO")
                            .font(Theme.body(11, weight: .heavy))
                            .tracking(2)
                            .foregroundStyle(Theme.textMuted)
                        Spacer()
                        if !state.cart.isEmpty {
                            Button("Vaciar") {
                                state.clearCart()
                                Haptics.tap()
                            }
                            .font(Theme.body(11, weight: .semibold))
                            .foregroundStyle(Theme.danger)
                        }
                    }

                    if state.cart.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "bag")
                                .font(.system(size: 26, weight: .light))
                                .foregroundStyle(Theme.textFaint)
                            Text("El carrito está vacío.")
                                .font(Theme.body(13))
                                .foregroundStyle(Theme.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                    } else {
                        ForEach(state.cart) { line in
                            HStack(spacing: 12) {
                                Image(systemName: "cube.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.ice)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Theme.surface))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(line.product.name)
                                        .font(Theme.title(13))
                                        .foregroundStyle(Theme.text)
                                    Text("\(line.quantity) × \(line.product.price) 💎")
                                        .font(Theme.mono(10, weight: .regular))
                                        .foregroundStyle(Theme.textMuted)
                                }
                                Spacer()
                                Text("\(line.total) 💎")
                                    .font(Theme.mono(12))
                                    .foregroundStyle(Theme.ice)
                                Button {
                                    state.removeFromCart(line.product)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Theme.textFaint)
                                        .padding(6)
                                }
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Theme.surface)
                            )
                        }

                        DividerLine()

                        HStack {
                            Text("Total")
                                .font(Theme.body(13, weight: .semibold))
                                .foregroundStyle(Theme.textMuted)
                            Spacer()
                            Text("\(state.cartTotal) 💎")
                                .font(Theme.display(22))
                                .foregroundStyle(Theme.text)
                        }

                        PrimaryButton(title: "Crear orden", systemImage: "checkmark.seal.fill") {
                            state.checkout()
                            dismiss()
                        }
                    }
                }
                .padding(Theme.gutter)
                .padding(.bottom, 30)
            }
        }
    }
}
