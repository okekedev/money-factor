import SwiftUI
import StoreKit

struct PaywallView: View {
    @Environment(SubscriptionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onSubscribed: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                hero
                features
                pricing
                trustFooter
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(backgroundLayer)
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(
                        Circle()
                            .fill(Color(.tertiarySystemBackground))
                    )
                    .padding(16)
            }
        }
    }

    // MARK: - Background

    private var backgroundLayer: some View {
        ZStack {
            Color(.systemBackground)
            LinearGradient(
                colors: [
                    Color.accentColor.opacity(0.12),
                    Color.accentColor.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.accentColor.opacity(0.22),
                                Color.accentColor.opacity(0.04)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .frame(width: 112, height: 112)
                Image("CarMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .foregroundStyle(
                        .linearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .padding(.top, 56)

            VStack(spacing: 8) {
                Text("See the Real APR")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)

                Text("Decode the money factor your dealer\nhopes you'll skip.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
        }
    }

    // MARK: - Features

    private var features: some View {
        VStack(spacing: 14) {
            featureRow(
                icon: "percent",
                title: "True APR",
                description: "Reverse-engineer the rate hidden in your dealer's quote."
            )
            featureRow(
                icon: "speedometer",
                title: "Cost per mile",
                description: "See what every mile of your lease actually costs."
            )
            featureRow(
                icon: "bookmark.fill",
                title: "Compare offers",
                description: "Save and pit Dealer A against Dealer B side by side."
            )
            featureRow(
                icon: "infinity",
                title: "Unlimited",
                description: "No caps. No daily limits. Use it as many times as you need."
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    private func featureRow(icon: String, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                Text(description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Pricing + CTA

    private var pricing: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("LeaseAPR Pro")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .tracking(1.2)
                if let p = store.product {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(p.displayPrice)
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        Text("/ month")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("$2.99")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(.tertiary)
                        Text("/ month")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            subscribeButton
        }
        .padding(.horizontal, 4)
    }

    private var subscribeButton: some View {
        Button {
            Task {
                await store.purchase()
                if store.isSubscribed {
                    onSubscribed()
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: 8) {
                if store.purchaseInFlight {
                    ProgressView().tint(.white)
                    Text("Processing…")
                        .font(.body.weight(.semibold))
                } else {
                    Text("Subscribe")
                        .font(.body.weight(.semibold))
                    Image(systemName: "arrow.right")
                        .font(.body.weight(.semibold))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.accentColor.opacity(0.35), radius: 14, y: 6)
            )
        }
        .disabled(store.purchaseInFlight || store.product == nil)
        .buttonStyle(PressableButton())
    }

    // MARK: - Trust footer

    private var trustFooter: some View {
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                Button("Restore") {
                    Task {
                        await store.restore()
                        if store.isSubscribed {
                            onSubscribed()
                            dismiss()
                        }
                    }
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                Text("·").foregroundStyle(.tertiary)
                Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("·").foregroundStyle(.tertiary)
                Link("Privacy", destination: URL(string: "https://okekedev.github.io/LeaseAPR/privacy.html")!)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text("Auto-renews monthly. Cancel anytime in Settings.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
    }
}

private struct PressableButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.18, bounce: 0.3), value: configuration.isPressed)
    }
}
