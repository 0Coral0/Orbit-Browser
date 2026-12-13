import Foundation
import SwiftUI

struct OrbitLogoView: View {
    var size: CGFloat = 128
    @EnvironmentObject private var browser: BrowserStore

    private var palette: OrbitPalette { browser.palette }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let scale = size / 128
            let seconds = timeline.date.timeIntervalSince1970
            let angle = (seconds.truncatingRemainder(dividingBy: 7) / 7) * Double.pi * 2
            let ex = 53 * cos(angle)
            let ey = 19 * sin(angle)
            let rotated = -38 * Double.pi / 180
            let mx = 64 + (ex * cos(rotated) - ey * sin(rotated))
            let my = 64 + (ex * sin(rotated) + ey * cos(rotated))

            ZStack {
                Circle()
                    .stroke(palette.mist, lineWidth: 8 * scale)
                    .frame(width: 58 * scale, height: 58 * scale)
                Ellipse()
                    .stroke(palette.ring, lineWidth: 8 * scale)
                    .frame(width: 106 * scale, height: 38 * scale)
                    .rotationEffect(.degrees(-38))
                Circle()
                    .fill(palette.sun)
                    .frame(width: 15 * scale, height: 15 * scale)
                    .offset(x: (mx - 64) * scale, y: (my - 64) * scale)
            }
            .frame(width: size, height: size)
        }
    }
}
