import SwiftUI

/// Orbit's glass surface uses the native Liquid Glass renderer on iOS 26 and later,
/// with a translucent material fallback on earlier supported iOS releases.
extension View {
    @ViewBuilder
    func orbitGlass<S: Shape>(in shape: S, tint: Color = .white.opacity(0.12)) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint).interactive(true), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.22), lineWidth: 0.8))
                .shadow(color: tint.opacity(0.22), radius: 14, y: 5)
        }
    }
}

/// Groups nearby Liquid Glass controls together so iOS can blend them efficiently.
struct OrbitGlassContainer<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 14) { content }
        } else {
            content
        }
    }
}

struct OrbitAtmosphere: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.035, green: 0.055, blue: 0.16), Color(red: 0.12, green: 0.10, blue: 0.28), Color(red: 0.05, green: 0.17, blue: 0.27)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color.indigo.opacity(0.45))
                    .frame(width: proxy.size.width * 0.86)
                    .blur(radius: 80)
                    .offset(x: proxy.size.width * 0.34, y: -proxy.size.height * 0.38)
                Circle()
                    .fill(Color.cyan.opacity(0.30))
                    .frame(width: proxy.size.width * 0.72)
                    .blur(radius: 90)
                    .offset(x: -proxy.size.width * 0.36, y: proxy.size.height * 0.40)
                Circle()
                    .stroke(.white.opacity(0.10), lineWidth: 1)
                    .frame(width: proxy.size.width * 1.25, height: proxy.size.width * 0.55)
                    .rotationEffect(.degrees(-20))
                    .offset(y: -proxy.size.height * 0.15)
            }
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}
