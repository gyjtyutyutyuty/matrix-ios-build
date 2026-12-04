import SwiftUI

/// Fail-closed screen shown when the launch or interval probe finds a
/// debugger, an injected image, a weakened signature or a modified binary.
/// It offers no bypass: the only path back is removing the tooling and
/// relaunching a clean build.
struct SecurityBlockView: View {
    let reason: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.07),
                    Color(red: 0.09, green: 0.06, blue: 0.08),
                    Color(red: 0.04, green: 0.04, blue: 0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(Color.red.opacity(0.32))
                .frame(width: 260, height: 260)
                .blur(radius: 90)
                .offset(y: -180)

            VStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(Color.red.opacity(0.92))
                }
                .frame(width: 84, height: 84)
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
                }

                Text("PROTECTED")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(2.4)
                    .foregroundStyle(Color.white.opacity(0.4))
                    .padding(.top, 26)

                Text("Access paused")
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-1.2)
                    .foregroundStyle(.white)
                    .padding(.top, 6)

                Text(reason)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .padding(.horizontal, 34)
                    .padding(.top, 10)

                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                    Text("Remove the tooling, then relaunch")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.white.opacity(0.62))
                .padding(.horizontal, 16)
                .frame(height: 42)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.75) }
                .padding(.top, 26)

                Text("APP ATTEST · HARDENING · SIGNATURE")
                    .font(.system(size: 7.5, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Color.white.opacity(0.22))
                    .padding(.top, 22)
            }
            .padding(.horizontal, 28)
        }
    }
}
