import SwiftUI

struct ContentView: View {
    @State private var inputs: LeaseInputs = Self.loadOrDefault()
    @State private var expanded: Set<Field> = [.price]
    @State private var confettiTrigger: Int = 0
    @State private var showPaywall: Bool = false
    @State private var showSaveSheet: Bool = false
    @State private var showSavedSheet: Bool = false
    @State private var showShareSheet: Bool = false
    @State private var saveName: String = ""
    @FocusState private var focused: Field?
    @StateObject private var savedStore = SavedLeaseStore()
    @State private var subStore = SubscriptionStore()

    enum Field: String, Hashable, CaseIterable {
        case price, down, tradeIn, term, residual, monthly, apr, mileage, tax
    }

    private var result: LeaseResult { LeaseCalculator.summarize(inputs) }
    private var validInputs: Bool { result.warning == nil }
    private var isPro: Bool { subStore.isSubscribed }

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundLayer
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 18) {
                            resultCard
                            inputCard
                            if isPro && !savedStore.leases.isEmpty {
                                savedSection
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                    }
                    .scrollDismissesKeyboard(.interactively)

                    bottomActionBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }

                ConfettiBurst(trigger: confettiTrigger)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if focused != nil {
                    focused = nil
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isPro {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSavedSheet = true
                        } label: {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
                    .environment(subStore)
            }
            .sheet(isPresented: $showSaveSheet) {
                saveSheet
                    .presentationDetents([.height(240)])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showSavedSheet) {
                savedListSheet
            }
            .sheet(isPresented: $showShareSheet) {
                if let img = renderShareImage() {
                    ShareSheet(items: [img])
                        .presentationDetents([.medium, .large])
                }
            }
            .task {
                await subStore.load()
            }
            .onChange(of: inputs) { _, new in
                Self.save(new)
            }
            .onChange(of: subStore.isSubscribed) { wasSubscribed, isSubscribed in
                if !wasSubscribed && isSubscribed {
                    confettiTrigger += 1
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
        }
    }

    // MARK: - Bindings (live recompute)

    private var bindMonthly: Binding<Double> {
        Binding(
            get: { inputs.monthly },
            set: { newMonthly in
                inputs.monthly = newMonthly
                if let newAPR = LeaseCalculator.aprFromMonthly(inputs) {
                    inputs.apr = newAPR
                }
            }
        )
    }

    private var bindAPR: Binding<Double> {
        Binding(
            get: { inputs.apr },
            set: { newAPR in
                inputs.apr = newAPR
                if let newMonthly = LeaseCalculator.monthlyFromAPR(inputs) {
                    inputs.monthly = newMonthly
                }
            }
        )
    }

    private func bindOther<V>(_ kp: WritableKeyPath<LeaseInputs, V>) -> Binding<V> {
        Binding(
            get: { inputs[keyPath: kp] },
            set: { newValue in
                inputs[keyPath: kp] = newValue
                if let newMonthly = LeaseCalculator.monthlyFromAPR(inputs) {
                    inputs.monthly = newMonthly
                }
            }
        )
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

    // MARK: - Result card

    private var resultCard: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top) {
                Spacer()
                carMark
                Spacer()
            }
            .overlay(alignment: .trailing) {
                if isPro && validInputs {
                    Button { showShareSheet = true } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.tint)
                            .padding(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            if isPro {
                proResultView
            } else {
                freeResultView
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 20)
        .background(cardBackground)
        .animation(.smooth(duration: 0.35), value: isPro)
    }

    private var carMark: some View {
        Image("CarMark")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 44, height: 44)
            .foregroundStyle(
                .linearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.65)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }

    @ViewBuilder
    private var freeResultView: some View {
        let estMonthly = LeaseCalculator.recommendedMonthly(price: inputs.price)
        let estCPM = LeaseCalculator.recommendedCostPerMile(price: inputs.price)
        VStack(spacing: 8) {
            metricLabel("Expected Monthly")
            Text("~\(currencyFormat(estMonthly))")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
                .monospacedDigit()
                .foregroundStyle(.primary)
            Text("36mo · 10K mi/yr · 6.5% APR estimate")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.bottom, 4)

        Divider().padding(.horizontal, 32)

        VStack(spacing: 6) {
            metricLabel("Cost Per Mile")
            Text(currencyFormatPrecise(estCPM))
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
                .monospacedDigit()
                .foregroundStyle(.linearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
        }
    }

    @ViewBuilder
    private var proResultView: some View {
        VStack(spacing: 6) {
            metricLabel("Real APR")
            Text(percentFormat(inputs.apr / 100))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
                .monospacedDigit()
                .foregroundStyle(aprGradient(inputs.apr))
        }

        if validInputs {
            HStack(spacing: 24) {
                miniMetric("Total", currencyFormat(result.totalCost))
                Divider().frame(height: 28)
                miniMetric("Interest", currencyFormat(result.totalInterest))
            }

            Divider().padding(.horizontal, 32)

            VStack(spacing: 6) {
                metricLabel("Cost Per Mile")
                Text(currencyFormatPrecise(result.costPerMile ?? 0))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .monospacedDigit()
                    .foregroundStyle(.linearGradient(
                        colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
            }
        } else if let warning = result.warning {
            Label(warningText(warning), systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private func metricLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .tracking(1.2)
    }

    private func miniMetric(_ label: String, _ value: String) -> some View {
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

    @ViewBuilder
    private var inputCard: some View {
        if isPro {
            proInputCard
        } else {
            freeInputCard
        }
    }

    private var freeInputCard: some View {
        VStack(spacing: 0) {
            row(.price, icon: "tag.fill", label: "Price",
                summary: currencyFormat(inputs.price)) {
                currencyField(bindOther(\.price), field: .price)
            }
        }
        .background(cardBackground)
    }

    private var proInputCard: some View {
        VStack(spacing: 0) {
            row(.price, icon: "tag.fill", label: "Price",
                summary: currencyFormat(inputs.price)) {
                currencyField(bindOther(\.price), field: .price)
            }
            divider
            row(.down, icon: "dollarsign.circle.fill", label: "Down",
                summary: currencyFormat(inputs.down)) {
                currencyField(bindOther(\.down), field: .down)
            }
            divider
            row(.tradeIn, icon: "arrow.left.arrow.right.circle.fill", label: "Trade-in",
                summary: currencyFormat(inputs.tradeIn)) {
                currencyField(bindOther(\.tradeIn), field: .tradeIn)
            }
            divider
            row(.term, icon: "clock.fill", label: "Term",
                summary: "\(inputs.termMonths) mo") {
                Picker("", selection: bindOther(\.termMonths)) {
                    ForEach([24, 27, 30, 33, 36, 39, 42, 48], id: \.self) { m in
                        Text("\(m) months").tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 110)
            }
            divider
            row(.residual, icon: "chart.line.downtrend.xyaxis", label: "Residual",
                summary: currencyFormat(inputs.residual)) {
                currencyField(bindOther(\.residual), field: .residual)
            }
            divider
            row(.monthly, icon: "calendar", label: "Monthly",
                summary: currencyFormat(inputs.monthly)) {
                currencyField(bindMonthly, field: .monthly)
            }
            divider
            row(.apr, icon: "percent", label: "APR",
                summary: "\(inputs.apr.formatted(.number.precision(.fractionLength(0...2))))%") {
                percentField(bindAPR, field: .apr)
            }
            divider
            row(.mileage, icon: "speedometer", label: "Mileage",
                summary: "\(inputs.mileagePerYear.formatted()) / yr") {
                Picker("", selection: bindOther(\.mileagePerYear)) {
                    ForEach([5_000, 7_500, 10_000, 12_000, 15_000, 18_000, 20_000], id: \.self) { m in
                        Text("\(m.formatted()) / yr").tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 110)
            }
            divider
            row(.tax, icon: "dollarsign.circle", label: "Tax",
                summary: "\(inputs.taxPercent.formatted(.number.precision(.fractionLength(0...2))))%") {
                percentField(bindOther(\.taxPercent), field: .tax)
            }
        }
        .background(cardBackground)
    }

    @ViewBuilder
    private func row<Content: View>(
        _ field: Field, icon: String, label: String, summary: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isOpen = expanded.contains(field)
        VStack(spacing: 0) {
            Button {
                withAnimation(.smooth(duration: 0.28)) {
                    if isOpen { expanded.remove(field) } else { expanded.insert(field) }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.tint)
                        .frame(width: 24)
                    Text(label).font(.body).foregroundStyle(.primary)
                    Spacer()
                    Text(summary)
                        .font(.body)
                        .foregroundStyle(isOpen ? .secondary : .primary)
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                content()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .padding(.top, 2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func currencyField(_ value: Binding<Double>, field: Field) -> some View {
        TextField("", value: value, format: .currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0)))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.leading)
            .monospacedDigit()
            .font(.title3.weight(.semibold))
            .focused($focused, equals: field)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )
    }

    private func percentField(_ value: Binding<Double>, field: Field) -> some View {
        HStack {
            TextField("", value: value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.leading)
                .monospacedDigit()
                .font(.title3.weight(.semibold))
                .focused($focused, equals: field)
            Text("%").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(.tertiarySystemGroupedBackground))
        )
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

    // MARK: - Bottom action bar (sticky)

    @ViewBuilder
    private var bottomActionBar: some View {
        if isPro {
            saveButton
        } else {
            unlockProBanner
        }
    }

    // MARK: - Unlock Pro banner (free tier)

    private var unlockProBanner: some View {
        Button {
            showPaywall = true
        } label: {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "lock.open.fill")
                        .font(.title3)
                    Text("Unlock LeaseAPR Pro")
                        .font(.body.weight(.semibold))
                }
                Text("Enter your dealer's numbers. See your Real APR, edit every field, save and compare offers.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 12)
            }
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: Color.accentColor.opacity(0.3), radius: 14, y: 6)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Save button (pro)

    private var saveButton: some View {
        Button {
            saveName = ""
            showSaveSheet = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "bookmark.fill")
                Text("Save Payment")
            }
            .font(.body.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(validInputs ? Color.accentColor : Color.gray.opacity(0.4))
            )
        }
        .disabled(!validInputs)
        .buttonStyle(.plain)
    }

    // MARK: - Saved section

    private var savedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Saved")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(1.0)
                Spacer()
                Button("See all") { showSavedSheet = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)

            VStack(spacing: 0) {
                let topThree = Array(savedStore.leases.prefix(3))
                ForEach(topThree) { lease in
                    savedRow(lease)
                    if lease.id != topThree.last?.id {
                        divider
                    }
                }
            }
            .background(cardBackground)
        }
    }

    private func savedRow(_ lease: SavedLease) -> some View {
        let r = LeaseCalculator.summarize(lease.inputs)
        return Button {
            inputs = lease.inputs
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lease.name).font(.body).foregroundStyle(.primary).lineLimit(1)
                    Text(currencyFormat(lease.inputs.monthly) + " / mo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(percentFormat(lease.inputs.apr / 100))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(aprGradient(lease.inputs.apr))
                    if let cpm = r.costPerMile {
                        Text(currencyFormatPrecise(cpm) + " / mi")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sheets

    private var saveSheet: some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()
                Text("Save this lease").font(.headline)
                Spacer()
            }
            .padding(.top, 24)

            TextField("Name (e.g. Porsche Dealer A)", text: $saveName)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
                .padding(.horizontal, 20)

            Button {
                let name = saveName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                savedStore.save(SavedLease(name: name, inputs: inputs))
                showSaveSheet = false
            } label: {
                Text("Save")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(saveName.trimmingCharacters(in: .whitespaces).isEmpty
                                  ? Color.gray.opacity(0.4) : Color.accentColor)
                    )
            }
            .disabled(saveName.trimmingCharacters(in: .whitespaces).isEmpty)
            .buttonStyle(.plain)
            .padding(.horizontal, 20)

            Spacer()
        }
    }

    private var savedListSheet: some View {
        NavigationStack {
            Group {
                if savedStore.leases.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bookmark")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(.secondary)
                        Text("No saved leases yet")
                            .font(.headline)
                        Text("Save a calculation to compare dealer offers.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(savedStore.leases) { lease in
                            Button {
                                inputs = lease.inputs
                                showSavedSheet = false
                            } label: {
                                savedRow(lease).padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { idx in
                            idx.map { savedStore.leases[$0] }.forEach(savedStore.remove)
                        }
                    }
                }
            }
            .navigationTitle("Saved Leases")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showSavedSheet = false }
                }
            }
        }
    }

    // MARK: - Share

    @MainActor
    private func renderShareImage() -> UIImage? {
        let view = ShareCardView(inputs: inputs, result: result)
            .frame(width: 380)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }

    // MARK: - Formatters

    private func currencyFormat(_ value: Double) -> String {
        value.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0)))
    }

    private func currencyFormatPrecise(_ value: Double) -> String {
        value.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(2)))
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

// MARK: - Share card

private struct ShareCardView: View {
    let inputs: LeaseInputs
    let result: LeaseResult

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "car.side.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                Text("Lease Calculator: True APR")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("REAL APR").font(.caption.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                Text(percentString(inputs.apr / 100))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.orange)
            }
            Divider()
            HStack(spacing: 18) {
                miniRow("Price", currencyString(inputs.price, fraction: 0))
                miniRow("Monthly", currencyString(inputs.monthly, fraction: 0))
                miniRow("Term", "\(inputs.termMonths) mo")
            }
            HStack(spacing: 18) {
                miniRow("Total", currencyString(result.totalCost, fraction: 0))
                miniRow("Interest", currencyString(result.totalInterest, fraction: 0))
            }
            VStack(spacing: 4) {
                Text("COST PER MILE").font(.caption.weight(.semibold)).tracking(1).foregroundStyle(.secondary)
                Text(currencyString(result.costPerMile ?? 0, fraction: 2))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }
            Text("leaseapr.app")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(28)
        .background(
            LinearGradient(
                colors: [Color(red: 0.97, green: 0.99, blue: 0.97), Color(red: 0.92, green: 0.96, blue: 0.93)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func miniRow(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private func currencyString(_ value: Double, fraction: Int) -> String {
        value.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(fraction)))
    }

    private func percentString(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(2)))
    }
}

// MARK: - Share sheet wrapper

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    ContentView()
}
