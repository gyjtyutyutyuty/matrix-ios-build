import SwiftUI
import Foundation

// MARK: - HUD primitives
//
// Shared chrome for the tactical screens. Everything here is monochrome and
// derived from the app mark: grid paper, hairline brackets, chrome arcs, tick
// bars. No colour accents beyond the token greys.

struct HUDGrid: View {
    var spacing: CGFloat = 22
    var lineOpacity: Double = 0.045

    var body: some View {
        GeometryReader { geo in
            Path { path in
                var x: CGFloat = 0
                while x <= geo.size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    x += spacing
                }
                var y: CGFloat = 0
                while y <= geo.size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    y += spacing
                }
            }
            .stroke(Color.white.opacity(lineOpacity), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

struct BracketCorners: View {
    var length: CGFloat = 10
    var color: Color = Color.white.opacity(0.22)

    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                path.move(to: CGPoint(x: 0, y: length))
                path.addLine(to: .zero)
                path.addLine(to: CGPoint(x: length, y: 0))

                path.move(to: CGPoint(x: w - length, y: 0))
                path.addLine(to: CGPoint(x: w, y: 0))
                path.addLine(to: CGPoint(x: w, y: length))

                path.move(to: CGPoint(x: w, y: h - length))
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: w - length, y: h))

                path.move(to: CGPoint(x: length, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.addLine(to: CGPoint(x: 0, y: h - length))
            }
            .stroke(color, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

struct HUDSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var run = false

    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.4), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1)
            .offset(y: run ? geo.size.height + 2 : -2)
            .opacity(reduceMotion ? 0 : 0.6)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 4.8).repeatForever(autoreverses: false),
                value: run
            )
        }
        .allowsHitTesting(false)
        .onAppear { run = true }
    }
}

private struct HUDPanelStyle: ViewModifier {
    var radius: CGFloat
    var grid: Bool
    var corners: Bool
    var sweep: Bool
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Theme.cardGradient)
                    if grid {
                        HUDGrid(spacing: 22)
                            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    }
                }
            )
            .overlay {
                if corners {
                    BracketCorners(length: 9)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
            }
            .overlay {
                if sweep {
                    HUDSweep()
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func hudPanel(
        radius: CGFloat = Theme.cardRadius,
        grid: Bool = true,
        corners: Bool = true,
        sweep: Bool = false,
        padding: CGFloat = 18
    ) -> some View {
        modifier(HUDPanelStyle(radius: radius, grid: grid, corners: corners, sweep: sweep, padding: padding))
    }
}

// MARK: - Section furniture

struct HUDHead: View {
    let title: String
    var meta: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(Theme.body(9, weight: .heavy))
                .tracking(1.8)
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: 8)
            if let meta {
                Text(meta.uppercased())
                    .font(Theme.mono(8, weight: .regular))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }
        }
    }
}

struct HUDStrip: View {
    let left: String
    let right: String
    var live = true

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle()
                    .fill(live ? Theme.ice : Theme.textFaint)
                    .frame(width: 4, height: 4)
                    .shadow(color: Theme.ice.opacity(live ? 0.8 : 0), radius: 4)
                Text(left.uppercased())
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.4)
            }
            .foregroundStyle(Theme.textMuted)
            Rectangle()
                .fill(Theme.stroke)
                .frame(height: 1)
            Text(right.uppercased())
                .font(Theme.mono(8, weight: .regular))
                .tracking(1)
                .foregroundStyle(Theme.textFaint)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bars and gauges

struct TickBar: View {
    let fraction: Double
    var tint: Color = Theme.ice
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.07))
                Capsule()
                    .fill(LinearGradient(colors: [tint, Theme.blueDeep], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * CGFloat(min(max(fraction, 0), 1))))
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { _ in
                        Spacer(minLength: 0)
                        Rectangle()
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 0.6)
                    }
                    Spacer(minLength: 0)
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: height)
    }
}

struct HUDMeter: View {
    let label: String
    let value: String
    let fraction: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label.uppercased())
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text(value)
                    .font(Theme.mono(9))
                    .foregroundStyle(Theme.text)
            }
            TickBar(fraction: fraction)
        }
    }
}

struct CombatRing: View {
    let score: Int
    var size: CGFloat = 120

    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: size * 0.055)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.chromeGradient, style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Color.white.opacity(0.35), radius: 7)
            ticks
            VStack(spacing: 1) {
                Text(score > 0 ? "\(score)" : "—")
                    .font(Theme.display(size * 0.26))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                Text("COMBATE")
                    .font(Theme.body(size * 0.055, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .frame(width: size, height: size)
        .onAppear { animate(to: score) }
        .onChange(of: score) { _, value in animate(to: value) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Índice de combate \(score) de 100")
    }

    private var ticks: some View {
        ForEach(0..<24, id: \.self) { index in
            let major = index % 6 == 0
            Capsule()
                .fill(Color.white.opacity(major ? 0.5 : 0.22))
                .frame(width: 1, height: major ? 5 : 3)
                .offset(y: -size / 2 + 9)
                .rotationEffect(.degrees(Double(index) / 24 * 360))
        }
    }

    private func animate(to value: Int) {
        let target = CGFloat(min(100, max(0, value))) / 100
        withAnimation(.easeOut(duration: 0.9)) { progress = target }
    }
}

struct HUDGauge: View {
    let fraction: Double
    let value: String
    let caption: String
    var size: CGFloat = 78

    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.chromeGradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Color.white.opacity(0.28), radius: 5)
            VStack(spacing: 0) {
                Text(value)
                    .font(Theme.mono(size * 0.19))
                    .foregroundStyle(Theme.text)
                Text(caption.uppercased())
                    .font(Theme.body(size * 0.082, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .frame(width: size, height: size)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { progress = CGFloat(min(1, max(0, fraction))) } }
        .onChange(of: fraction) { _, value in
            withAnimation(.easeOut(duration: 0.5)) { progress = CGFloat(min(1, max(0, value))) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption) \(value)")
    }
}

// MARK: - Radar

struct RadarGridShape: Shape {
    var rings: Int = 3
    var spokes: Int = 6

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()

        for ring in 1...max(1, rings) {
            let r = radius * CGFloat(ring) / CGFloat(max(1, rings))
            for index in 0..<spokes {
                let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / Double(spokes))
                let point = CGPoint(
                    x: center.x + CGFloat(cos(angle)) * r,
                    y: center.y + CGFloat(sin(angle)) * r
                )
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }

        for index in 0..<spokes {
            let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / Double(spokes))
            path.move(to: center)
            path.addLine(to: CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            ))
        }
        return path
    }
}

struct RadarShape: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let count = max(3, values.count)
        var path = Path()

        for index in 0..<count {
            let value = index < values.count ? values[index] : 0
            let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / Double(count))
            let scaled = CGFloat(min(1, max(0.02, value)))
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius * scaled,
                y: center.y + CGFloat(sin(angle)) * radius * scaled
            )
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct RadarDots: View {
    var values: [Double]

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width, geo.size.height) / 2
            let count = max(3, values.count)
            ForEach(0..<count, id: \.self) { index in
                let value = index < values.count ? values[index] : 0
                let angle = -Double.pi / 2 + Double(index) * (2 * Double.pi / Double(count))
                let scaled = CGFloat(min(1, max(0.02, value)))
                Circle()
                    .fill(Color.white)
                    .frame(width: 3.4, height: 3.4)
                    .position(
                        x: center.x + CGFloat(cos(angle)) * radius * scaled,
                        y: center.y + CGFloat(sin(angle)) * radius * scaled
                    )
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Hologram halo (Home avatar deck)

struct HoloHalo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spin = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                Circle()
                    .stroke(Color.white.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [2, 6]))
                    .rotationEffect(.degrees(spin ? -360 : 0))
                Circle()
                    .trim(from: 0.08, to: 0.32)
                    .stroke(Theme.chromeGradient, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .shadow(color: Color.white.opacity(0.35), radius: 5)
                Circle()
                    .trim(from: 0.6, to: 0.7)
                    .stroke(Color.white.opacity(0.55), style: StrokeStyle(lineWidth: 1, lineCap: .round))
                    .rotationEffect(.degrees(spin ? -360 : 0))
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .allowsHitTesting(false)
        .animation(
            reduceMotion ? nil : .linear(duration: 26).repeatForever(autoreverses: false),
            value: spin
        )
        .onAppear { spin = true }
    }
}
