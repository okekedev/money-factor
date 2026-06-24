import SwiftUI

struct ConfettiBurst: View {
    let trigger: Int

    private let colors: [Color] = [
        Color.accentColor,
        Color(red: 0.98, green: 0.50, blue: 0.30),   // coral orange
        Color(red: 1.00, green: 0.85, blue: 0.20),   // bright yellow
        Color(red: 0.95, green: 0.30, blue: 0.45),   // hot pink
        Color(red: 0.40, green: 0.75, blue: 0.95),   // sky
        Color(red: 0.85, green: 0.95, blue: 0.40),   // lime
        Color(red: 0.65, green: 0.45, blue: 0.95)    // violet
    ]

    var body: some View {
        ZStack {
            ForEach(0..<90, id: \.self) { i in
                ConfettiPiece(
                    index: i,
                    color: colors[i % colors.count],
                    trigger: trigger
                )
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ConfettiPiece: View {
    let index: Int
    let color: Color
    let trigger: Int

    var body: some View {
        // Random direction (true radial burst, not evenly fanned)
        let angle = Double.random(in: 0...(.pi * 2))
        // Vary outward distance per piece so the burst feels chaotic
        let distance = Double.random(in: 180...440)
        let fall = Double.random(in: 320...560)
        let rot = Double.random(in: 540...1440)
        let delay = Double.random(in: 0...0.05)
        let size = CGFloat.random(in: 6...12)
        let shape = index % 4

        Group {
            switch shape {
            case 0: Circle().fill(color)
            case 1: Rectangle().fill(color)
            case 2: RoundedRectangle(cornerRadius: 1).fill(color)
            default: Capsule().fill(color)
            }
        }
        .frame(width: size, height: size * 1.4)
        .keyframeAnimator(initialValue: PieceState(), trigger: trigger) { content, state in
            content
                .offset(
                    x: cos(angle) * distance * state.spread,
                    y: sin(angle) * distance * state.spread + state.fall * fall
                )
                .rotationEffect(.degrees(state.rotation * rot))
                .opacity(state.opacity)
                .scaleEffect(state.scale)
        } keyframes: { _ in
            // Smooth ease-out cubic — fast burst then decelerates
            KeyframeTrack(\.spread) {
                LinearKeyframe(0, duration: delay)
                CubicKeyframe(1, duration: 0.7)
            }
            // Gravity kicks in slightly later, accelerating
            KeyframeTrack(\.fall) {
                LinearKeyframe(0, duration: delay + 0.25)
                CubicKeyframe(1, duration: 1.45)
            }
            KeyframeTrack(\.rotation) {
                LinearKeyframe(0, duration: delay)
                LinearKeyframe(1, duration: 1.8)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(0, duration: delay)
                LinearKeyframe(1, duration: 0.08)
                LinearKeyframe(1, duration: 1.35)
                LinearKeyframe(0, duration: 0.45)
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(0, duration: delay)
                CubicKeyframe(1, duration: 0.2)
            }
        }
    }
}

private struct PieceState {
    var spread: Double = 0
    var fall: Double = 0
    var rotation: Double = 0
    var opacity: Double = 0
    var scale: Double = 0
}
