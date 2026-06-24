import SwiftUI

struct NumberPad: View {
    @Binding var draft: String
    let mode: Mode
    var onCommit: (() -> Void)? = nil

    enum Mode { case integer, decimal }

    private var keys: [[Key]] {
        [
            [.digit("1"), .digit("2"), .digit("3")],
            [.digit("4"), .digit("5"), .digit("6")],
            [.digit("7"), .digit("8"), .digit("9")],
            [.ok, .digit("0"), .backspace]
        ]
    }

    enum Key: Equatable {
        case digit(String)
        case dot
        case backspace
        case blank
        case ok
    }

    var body: some View {
        VStack(spacing: 8) {
            if mode == .decimal {
                decimalRow
            }
            ForEach(0..<keys.count, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<keys[row].count, id: \.self) { col in
                        keyButton(keys[row][col])
                    }
                }
            }
        }
    }

    private var decimalRow: some View {
        HStack(spacing: 8) {
            Spacer()
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                appendDot()
            } label: {
                Text(".")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .frame(width: 80, height: 36)
                    .foregroundStyle(.primary)
                    .background(
                        Capsule()
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
            }
            .buttonStyle(PressableButtonStyle())
        }
    }

    @ViewBuilder
    private func keyButton(_ key: Key) -> some View {
        switch key {
        case .digit(let d):
            padButton(label: d) { append(d) }
        case .dot:
            padButton(label: ".") { appendDot() }
        case .backspace:
            padButton(systemImage: "delete.left.fill") { backspace() }
        case .blank:
            Color.clear.frame(maxWidth: .infinity).frame(height: 48)
        case .ok:
            okButton
        }
    }

    private var okButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onCommit?()
        } label: {
            Text("OK")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor)
                )
        }
        .buttonStyle(PressableButtonStyle())
    }

    @ViewBuilder
    private func padButton(label: String? = nil, systemImage: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Group {
                if let label {
                    Text(label)
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .medium))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )
        }
        .buttonStyle(PressableButtonStyle())
    }

    private func append(_ digit: String) {
        if draft == "0" { draft = digit } else { draft += digit }
    }

    private func appendDot() {
        guard mode == .decimal, !draft.contains(".") else { return }
        if draft.isEmpty { draft = "0." } else { draft += "." }
    }

    private func backspace() {
        if !draft.isEmpty { draft.removeLast() }
    }
}

private struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.18, bounce: 0.3), value: configuration.isPressed)
    }
}

#Preview {
    @Previewable @State var draft = "231000"
    return VStack {
        Text(draft).font(.title)
        NumberPad(draft: $draft, mode: .integer)
            .padding()
    }
}
