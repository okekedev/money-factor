import SwiftUI

struct ContentView: View {
    @State private var inputs: LeaseInputs = Self.loadOrDefault()
    @FocusState private var focused: Field?

    enum Field: Hashable { case price, down, tradeIn, residual, monthly, tax }

    private var result: LeaseResult { LeaseCalculator.compute(inputs) }

    var body: some View {
        ZStack {
            backgroundLayer
            ScrollView {
                VStack(spacing: 20) {
                    resultCard
                    inputCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .toolbar {
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
        }
        .onChange(of: inputs) { _, new in Self.save(new) }
    }

    // MARK: - Background

    private var backgroundLayer: some View {
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
            ],
            colors: [
                Color(red: 0.95, green: 0.97, blue: 0.95),
                Color(red: 0.93, green: 0.96, blue: 0.94),
                Color(red: 0.95, green: 0.97, blue: 0.95),
                Color(red: 0.92, green: 0.95, blue: 0.93),
                Color(red: 0.96, green: 0.98, blue: 0.96),
                Color(red: 0.93, green: 0.96, blue: 0.94),
                Color(red: 0.94, green: 0.96, blue: 0.94),
                Color(red: 0.93, green: 0.95, blue: 0.93),
                Color(red: 0.95, green: 0.97, blue: 0.95)
            ]
        )
        .ignoresSafeArea()
    }

    // MARK: - Result

    private var resultCard: some View {
        VStack(spacing: 14) {
            carHero
                .padding(.top, 4)

            Text("Real APR")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(1.4)

            Group {
                if let apr = result.apr {
                    Text(percentFormat(apr / 100))
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .foregroundStyle(aprGradient(apr))
                } else {
                    Text("—")
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            if let warning = result.warning {
                Label(warningText(warning), systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            } else if result.apr != nil {
                HStack(spacing: 24) {
                    metric("Total", currencyFormat(result.totalCost))
                    Divider().frame(height: 32)
                    metric("Interest", currencyFormat(result.totalInterest))
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 20)
        .background(cardBackground)
    }

    private var carHero: some View {
        Image(systemName: "car.side.fill")
            .font(.system(size: 56, weight: .light))
            .foregroundStyle(
                .linearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .symbolEffect(.breathe.plain, options: .repeating)
            .shadow(color: Color.accentColor.opacity(0.3), radius: 16, y: 6)
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.8)
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
        }
    }

    // MARK: - Inputs

    private var inputCard: some View {
        VStack(spacing: 0) {
            currencyRow(icon: "tag.fill", label: "Price", value: $inputs.price, field: .price)
            divider
            currencyRow(icon: "dollarsign.circle.fill", label: "Down", value: $inputs.down, field: .down)
            divider
            currencyRow(icon: "arrow.left.arrow.right.circle.fill", label: "Trade-in", value: $inputs.tradeIn, field: .tradeIn)
            divider
            termRow
            divider
            currencyRow(icon: "chart.line.downtrend.xyaxis", label: "Residual", value: $inputs.residual, field: .residual)
            divider
            currencyRow(icon: "calendar", label: "Monthly", value: $inputs.monthly, field: .monthly)
            divider
            percentRow(icon: "percent", label: "Tax", value: $inputs.taxPercent, field: .tax)
        }
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
            .shadow(color: Color.black.opacity(0.04), radius: 18, y: 6)
            .shadow(color: Color.black.opacity(0.03), radius: 2, y: 1)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color(.separator).opacity(0.5))
            .frame(height: 0.5)
            .padding(.leading, 52)
    }

    private func currencyRow(icon: String, label: String, value: Binding<Double>, field: Field) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 24)
            Text(label).font(.body)
            Spacer()
            TextField("", value: value, format: .currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0)))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($focused, equals: field)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func percentRow(icon: String, label: String, value: Binding<Double>, field: Field) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 24)
            Text(label).font(.body)
            Spacer()
            TextField("", value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($focused, equals: field)
                .frame(maxWidth: 80)
            Text("%").foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var termRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.fill")
                .font(.body.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: 24)
            Text("Term").font(.body)
            Spacer()
            Picker("", selection: $inputs.termMonths) {
                ForEach([24, 27, 30, 33, 36, 39, 42, 48], id: \.self) { m in
                    Text("\(m) mo").tag(m)
                }
            }
            .pickerStyle(.menu)
            .tint(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Formatters

    private func currencyFormat(_ value: Double) -> String {
        value.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0)))
    }

    private func percentFormat(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(2)))
    }

    private func aprGradient(_ apr: Double) -> LinearGradient {
        let colors: [Color] = switch apr {
        case ..<5: [.green, Color(red: 0.0, green: 0.55, blue: 0.35)]
        case 5..<8: [.primary, .primary.opacity(0.75)]
        case 8..<12: [.orange, Color(red: 0.85, green: 0.4, blue: 0.1)]
        default: [.red, Color(red: 0.7, green: 0.1, blue: 0.1)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func warningText(_ w: LeaseResult.Warning) -> String {
        switch w {
        case .monthlyBelowDepreciation: "Monthly is below depreciation. Recheck residual or monthly."
        case .residualExceedsPrice: "Residual exceeds cap cost. Recheck residual."
        case .invalidInputs: "Check inputs."
        }
    }

    // MARK: - Persistence

    private static let storeKey = "lease.inputs.v1"

    private static func loadOrDefault() -> LeaseInputs {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode(LeaseInputs.self, from: data) {
            return saved
        }
        return .porsche911Turbo
    }

    private static func save(_ inputs: LeaseInputs) {
        if let data = try? JSONEncoder().encode(inputs) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }
}

#Preview {
    ContentView()
}
