import SwiftUI

/// Animated plexus field. Nodes drift, links appear when two nodes come close,
/// the whole thing sits under a hex grid and a chrome vignette so the NEXIUM
/// geometry reads on every screen.
struct PlexusBackground: View {
    var intensity: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let nodeCount = 26
    private let linkDistance: CGFloat = 118

    var body: some View {
        ZStack {
            Theme.base

            LinearGradient(
                colors: [
                    Theme.base,
                    Color(hex: 0x0A0B0D).opacity(0.9),
                    Theme.base,
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            HexField()
                .opacity(0.5 * intensity)

            Group {
                if reduceMotion {
                    TimelineView(.periodic(from: .now, by: 4)) { context in
                        canvas(date: context.date)
                    }
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        canvas(date: context.date)
                    }
                }
            }
            .opacity(0.75 * intensity)

            RadialGradient(
                colors: [Theme.blue.opacity(0.18 * intensity), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
            .blendMode(.screen)

            LinearGradient(
                colors: [.clear, Theme.base.opacity(0.85)],
                startPoint: .center,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    private func canvas(date: Date) -> some View {
        Canvas { context, size in
            let time = date.timeIntervalSinceReferenceDate
            var points: [CGPoint] = []
            points.reserveCapacity(nodeCount)

            for index in 0..<nodeCount {
                let seed = Double(index + 1)
                let baseX = fract(sin(seed * 12.9898) * 43758.5453)
                let baseY = fract(sin(seed * 78.233) * 12345.6789)
                let driftX = sin(time * 0.16 + seed) * 0.045
                let driftY = cos(time * 0.13 + seed * 1.7) * 0.05
                let point = CGPoint(
                    x: (baseX + driftX) * size.width,
                    y: (baseY + driftY) * size.height
                )
                points.append(point)
            }

            for first in 0..<points.count {
                for second in (first + 1)..<points.count {
                    let a = points[first]
                    let b = points[second]
                    let distance = hypot(a.x - b.x, a.y - b.y)
                    guard distance < linkDistance else { continue }
                    let alpha = (1 - distance / linkDistance) * 0.34
                    var path = Path()
                    path.move(to: a)
                    path.addLine(to: b)
                    context.stroke(
                        path,
                        with: .color(Theme.blue.opacity(alpha)),
                        lineWidth: 0.7
                    )
                }
            }

            for (index, point) in points.enumerated() {
                let radius = index % 5 == 0 ? 2.2 : 1.4
                let rect = CGRect(
                    x: point.x - radius,
                    y: point.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(
                    Path(ellipseIn: rect),
                    with: .color(Theme.ice.opacity(index % 4 == 0 ? 0.7 : 0.35))
                )
            }
        }
        .blur(radius: 0.2)
    }

    private func fract(_ value: Double) -> Double {
        value - floor(value)
    }
}

/// Static hex lattice, matching the logo geometry.
private struct HexField: View {
    var body: some View {
        Canvas { context, size in
            let radius: CGFloat = 34
            let stepX = radius * 1.5
            let stepY = radius * sqrt(3)
            let columns = Int(size.width / stepX) + 3
            let rows = Int(size.height / stepY) + 3

            for column in 0..<columns {
                for row in 0..<rows {
                    let offset = column % 2 == 0 ? 0 : stepY / 2
                    let center = CGPoint(
                        x: CGFloat(column) * stepX,
                        y: CGFloat(row) * stepY + offset
                    )
                    var path = Path()
                    for corner in 0..<6 {
                        let angle = CGFloat(corner) * .pi / 3 - .pi / 6
                        let point = CGPoint(
                            x: center.x + radius * cos(angle),
                            y: center.y + radius * sin(angle)
                        )
                        if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    path.closeSubpath()
                    context.stroke(
                        path,
                        with: .color(Theme.blue.opacity(0.055)),
                        lineWidth: 0.6
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}
