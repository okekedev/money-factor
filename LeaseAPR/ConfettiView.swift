import SwiftUI

struct ConfettiBurst: View {
    let trigger: Int

    private let colors: [Color] = [
        Color.accentColor,
        Color(red: 0.95, green: 0.75, blue: 0.2),   // gold
        Color(red: 0.95, green: 0.45, blue: 0.4),   // coral
        Color(red: 0.4, green: 0.7, blue: 0.95),    // sky
        Color(red: 0.85, green: 0.9, blue: 0.4),    // lime
        .mint
    ]

    var body: some View {
        ZStack {
            ForEach(0..<60, id: \.self) { i in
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
        let angle = Double(index) / 60.0 * .pi * 2 + Double.random(in: -0.2...0.2)
        let distance = Double.random(in: 120...260)
        let fall = Double.random(in: 280...420)
        let rot = Double.random(in: 360...1080)
        let delay = Double.random(in: 0...0.08)
        let size = CGFloat.random(in: 6...10)
        let shape = index % 3

        Group {
            switch shape {
            case 0: Circle().fill(color)
            case 1: Rectangle().fill(color)
            default: RoundedRectangle(cornerRadius: 1).fill(color)
            }
        }
        .frame(width: size, height: size * 1.5)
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
            KeyframeTrack(\.spread) {
                LinearKeyframe(0, duration: delay)
                SpringKeyframe(1, duration: 0.6, spring: .bouncy)
            }
            KeyframeTrack(\.fall) {
                LinearKeyframe(0, duration: 0.5 + delay)
                LinearKeyframe(1, duration: 1.4)
            }
            KeyframeTrack(\.rotation) {
                LinearKeyframe(0, duration: delay)
                LinearKeyframe(1, duration: 1.8)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(0, duration: delay)
                LinearKeyframe(1, duration: 0.1)
                LinearKeyframe(1, duration: 1.3)
                LinearKeyframe(0, duration: 0.4)
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(0, duration: delay)
                SpringKeyframe(1, duration: 0.3, spring: .bouncy)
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
