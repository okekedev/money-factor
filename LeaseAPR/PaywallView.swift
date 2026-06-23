import SwiftUI
import StoreKit

struct PaywallView: View {
    @Environment(SubscriptionStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onSubscribed: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0.05)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .frame(width: 96, height: 96)
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(Color.accentColor)
                }
                .padding(.top, 32)

                Text("Unlock Real APR")
                    .font(.title.bold())

                Text("See the actual rate the dealer is charging you.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(alignment: .leading, spacing: 14) {
                feature("checkmark.seal.fill", "Reverse-engineer hidden APR")
                feature("speedometer", "Cost per mile breakdown")
                feature("bookmark.fill", "Save & compare dealer offers")
                feature("infinity", "Unlimited calculations")
            }
            .padding(.horizontal, 32)

            Spacer()

            VStack(spacing: 12) {
                if let p = store.product {
                    Button {
                        Task {
                            await store.purchase()
                            if store.isSubscribed {
                                onSubscribed()
                                dismiss()
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if store.isLoading {
                                ProgressView().tint(.white)
                            }
                            Text(store.isLoading ? "Processing…" : "Subscribe for \(p.displayPrice) / month")
                                .font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .foregroundStyle(.white)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.accentColor)
                        )
                    }
                    .disabled(store.isLoading)
                    .buttonStyle(.plain)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }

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
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    Text("•").foregroundStyle(.secondary)
                    Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("•").foregroundStyle(.secondary)
                    Link("Privacy", destination: URL(string: "https://okekedev.github.io/LeaseAPR/privacy.html")!)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Text("Auto-renews monthly. Cancel anytime in Settings.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .background(Color(.systemBackground))
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .padding()
            }
        }
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            Text(text)
                .font(.body)
        }
    }
}
