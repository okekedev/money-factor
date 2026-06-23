import SwiftUI

struct ContentView: View {
    @State private var inputs: LeaseInputs = Self.loadOrDefault()
    @FocusState private var focused: Field?

    enum Field: Hashable { case price, down, tradeIn, residual, monthly, tax }

    private var result: LeaseResult { LeaseCalculator.compute(inputs) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    resultCard
                    inputCard
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("LeaseAPR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .keyboard) {
                    HStack {
                        Spacer()
                        Button("Done") { focused = nil }
                    }
                }
            }
        }
        .onChange(of: inputs) { _, new in Self.save(new) }
    }

    // MARK: - Result

    private var resultCard: some View {
        VStack(spacing: 12) {
            Text("Real APR")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(1.2)

            Group {
                if let apr = result.apr {
                    Text(percentFormat(apr / 100))
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .foregroundStyle(aprColor(apr))
                } else {
                    Text("—")
                        .font(.system(size: 64, weight: .bold, design: .rounded))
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
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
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
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var divider: some View {
        Rectangle()
            .fill(Color(.separator))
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

    private func aprColor(_ apr: Double) -> Color {
        switch apr {
        case ..<5: .green
        case 5..<8: .primary
        case 8..<12: .orange
        default: .red
        }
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
