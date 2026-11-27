import SwiftUI

/// Three-page welcome shown once, on a fresh install, before the calculator.
/// People updating from an earlier version already have saved inputs and
/// skip it. The review prompt only fires after three finished calculations,
/// so it always comes after this.
struct WelcomeView: View {
    static let seenKey = "welcome.seen"

    /// True on a fresh install that hasn't seen the welcome yet.
    static var shouldShow: Bool {
        let defaults = UserDefaults.standard
        return !defaults.bool(forKey: seenKey) && defaults.data(forKey: "lease.inputs.v2") == nil
    }

    var onFinish: () -> Void
    @State private var page = 0

    private struct Page {
        let symbol: String
        let title: String
        let body: String
    }

    private let pages: [Page] = [
        Page(symbol: "car.fill",
             title: "Is your lease a good deal?",
             body: "Dealers quote a money factor. Money Factor turns it into the APR you'd actually pay, so you can compare it with a loan."),
        Page(symbol: "number.square.fill",
             title: "Start with the price",
             body: "Enter the car's price, your down payment, the term and the monthly payment from the quote. Tap any field to change it."),
        Page(symbol: "arrow.left.arrow.right.circle.fill",
             title: "Lease or loan",
             body: "Switch between Lease and Loan at the bottom to see which costs less. Save a quote to compare it with the next one."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip", action: finish)
                    .foregroundStyle(.secondary)
                    .opacity(page < pages.count - 1 ? 1 : 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    let item = pages[index]
                    VStack(spacing: 20) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 64, weight: .semibold))
                            .foregroundStyle(.tint)
                        Text(item.title)
                            .font(.title.bold())
                            .multilineTextAlignment(.center)
                        Text(item.body)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    finish()
                }
            } label: {
                Text(page < pages.count - 1 ? "Next" : "Get started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Color(red: 0.97, green: 0.96, blue: 0.94).ignoresSafeArea())
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: Self.seenKey)
        onFinish()
    }
}

#Preview {
    WelcomeView(onFinish: {})
}
