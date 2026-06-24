import SwiftUI

struct ContentView: View {
    @State private var inputs: LeaseInputs = Self.loadOrDefault()
    @State private var mode: CalcMode = .lease
    @State private var editingField: Field? = nil
    @State private var draft: String = ""
    @State private var expandedSections: Set<String> = ["Vehicle"]
    @State private var confettiTrigger: Int = 0
    @State private var devUnlock: Bool = false
    @State private var carTapCount: Int = 0
    @State private var carTapWindowStart: Date? = nil
    @State private var showPaywall: Bool = false
    @State private var showSaveSheet: Bool = false
    @State private var showSavedSheet: Bool = false
    @State private var showShareSheet: Bool = false
    @State private var saveName: String = ""
    @StateObject private var savedStore = SavedLeaseStore()
    @State private var subStore = SubscriptionStore()

    enum Field: String, Hashable, CaseIterable {
        case price, down, tradeIn, term, residual, monthly, apr, mileage, tax
    }

    private var result: LeaseResult {
        switch mode {
        case .lease: LeaseCalculator.summarize(inputs)
        case .loan: LoanCalculator.summarize(inputs)
        }
    }
    private var validInputs: Bool { result.warning == nil }
    private var isPro: Bool { subStore.isSubscribed || devUnlock }

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundLayer
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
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
                        .onChange(of: editingField) { _, new in
                            guard let new else { return }
                            withAnimation(.smooth(duration: 0.35)) {
                                proxy.scrollTo(new, anchor: .center)
                            }
                        }
                    }

                    modeToggle
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                    bottomActionBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                }

                if editingField != nil {
                    centeredEditor
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .center)))
                        .zIndex(10)
                }

                ConfettiBurst(trigger: confettiTrigger)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .zIndex(20)
            }
            .animation(.smooth(duration: 0.25), value: editingField)
            .contentShape(Rectangle())
            .onTapGesture {
                if editingField != nil {
                    commitDraft()
                    editingField = nil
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

    // MARK: - Picker binding (live recompute for Term, Mileage)

    private func bindOther<V>(_ kp: WritableKeyPath<LeaseInputs, V>) -> Binding<V> {
        Binding(
            get: { inputs[keyPath: kp] },
            set: { newValue in
                inputs[keyPath: kp] = newValue
                recomputeMonthly()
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
                Color(red: 0.97, green: 0.96, blue: 0.94),
                Color(red: 0.96, green: 0.95, blue: 0.92),
                Color(red: 0.97, green: 0.96, blue: 0.94),
                Color(red: 0.96, green: 0.94, blue: 0.91),
                Color(red: 0.98, green: 0.97, blue: 0.94),
                Color(red: 0.96, green: 0.95, blue: 0.92),
                Color(red: 0.96, green: 0.95, blue: 0.93),
                Color(red: 0.95, green: 0.94, blue: 0.91),
                Color(red: 0.97, green: 0.96, blue: 0.94)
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
            .contentShape(Rectangle())
            .onTapGesture {
                handleCarTap()
            }
    }

    private func handleCarTap() {
        let now = Date()
        let windowSeconds: TimeInterval = 2
        if let start = carTapWindowStart, now.timeIntervalSince(start) <= windowSeconds {
            carTapCount += 1
        } else {
            carTapWindowStart = now
            carTapCount = 1
        }
        if carTapCount >= 5 && !devUnlock {
            devUnlock = true
            carTapCount = 0
            carTapWindowStart = nil
            confettiTrigger += 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    @ViewBuilder
    private var freeResultView: some View {
        let estMonthly = mode == .lease
            ? LeaseCalculator.recommendedMonthly(price: inputs.price)
            : LoanCalculator.recommendedMonthly(price: inputs.price)
        VStack(spacing: 8) {
            metricLabel("Expected Monthly")
            Text(currencyFormat(estMonthly))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .padding(.bottom, 4)

        Divider().padding(.horizontal, 32)

        if mode == .lease {
            let estCPM = LeaseCalculator.recommendedCostPerMile(price: inputs.price)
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
        } else {
            let estTotal = estMonthly * 60
            VStack(spacing: 6) {
                metricLabel("Total Paid")
                Text(currencyFormat(estTotal))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .monospacedDigit()
                    .foregroundStyle(.linearGradient(
                        colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
            }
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

            if mode == .lease {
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
            } else {
                VStack(spacing: 6) {
                    metricLabel("Total Paid")
                    Text(currencyFormat(result.totalCost))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .foregroundStyle(.linearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.6)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                }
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
        VStack(spacing: 16) {
            section("Vehicle") {
                padRow(.price, icon: "tag.fill", label: "Price",
                       summary: currencyFormat(inputs.price), mode: .integer)
            }
            section("Initial Equity") {
                lockedRow(icon: "dollarsign.circle.fill", label: "Down")
                divider
                lockedRow(icon: "arrow.left.arrow.right.circle.fill", label: "Trade-in")
            }
            section(mode == .lease ? "Lease Terms" : "Loan Terms") {
                lockedRow(icon: "clock.fill", label: "Term")
                if mode == .lease {
                    divider
                    lockedRow(icon: "chart.line.downtrend.xyaxis", label: "Residual")
                    divider
                    lockedRow(icon: "speedometer", label: "Mileage")
                }
            }
            section("Payment") {
                lockedRow(icon: "calendar", label: "Monthly")
                divider
                lockedRow(icon: "percent", label: "APR")
                divider
                lockedRow(icon: "dollarsign.circle", label: "Tax")
            }
        }
    }

    private func lockedRow(icon: String, label: String) -> some View {
        Button {
            showPaywall = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.tint)
                    .frame(width: 24)
                Text(label).font(.body).foregroundStyle(.primary)
                Spacer()
                Text("•••")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .tracking(2)
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(0.32)
    }

    private var proInputCard: some View {
        VStack(spacing: 16) {
            section("Vehicle") {
                padRow(.price, icon: "tag.fill", label: "Price",
                       summary: currencyFormat(inputs.price), mode: .integer)
            }
            section("Initial Equity") {
                padRow(.down, icon: "dollarsign.circle.fill", label: "Down",
                       summary: currencyFormat(inputs.down), mode: .integer)
                divider
                padRow(.tradeIn, icon: "arrow.left.arrow.right.circle.fill", label: "Trade-in",
                       summary: currencyFormat(inputs.tradeIn), mode: .integer)
            }
            section(mode == .lease ? "Lease Terms" : "Loan Terms") {
                pickerRow(.term, icon: "clock.fill", label: "Term",
                          summary: "\(inputs.termMonths) mo")
                if mode == .lease {
                    divider
                    padRow(.residual, icon: "chart.line.downtrend.xyaxis", label: "Residual",
                           summary: "\(inputs.residualPercent.formatted(.number.precision(.fractionLength(0...1))))% · \(currencyFormat(inputs.residualDollars))",
                           mode: .decimal)
                    divider
                    pickerRow(.mileage, icon: "speedometer", label: "Mileage",
                              summary: "\(inputs.mileagePerYear.formatted()) / yr")
                }
            }
            section("Payment") {
                padRow(.monthly, icon: "calendar", label: "Monthly",
                       summary: currencyFormat(inputs.monthly), mode: .integer)
                divider
                padRow(.apr, icon: "percent", label: "APR",
                       summary: "\(inputs.apr.formatted(.number.precision(.fractionLength(0...2))))%",
                       mode: .decimal)
                divider
                padRow(.tax, icon: "dollarsign.circle", label: "Tax",
                       summary: "\(inputs.taxPercent.formatted(.number.precision(.fractionLength(0...2))))%",
                       mode: .decimal)
            }
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let isOpen = expandedSections.contains(title)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.smooth(duration: 0.28)) {
                    if isOpen { expandedSections.remove(title) }
                    else { expandedSections.insert(title) }
                }
            } label: {
                HStack {
                    Text(title.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .tracking(1.2)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                VStack(spacing: 0) {
                    content()
                }
                .background(cardBackground)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.98, anchor: .top)),
                    removal: .opacity
                ))
            }
        }
        .clipped()
    }

    /// Row that opens the centered keypad editor.
    private func padRow(_ field: Field, icon: String, label: String, summary: String, mode: NumberPad.Mode) -> some View {
        let isActive = editingField == field
        return Button {
            handleRowTap(field, mode: mode)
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
                    .foregroundStyle(isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Row that opens the centered picker editor (Term, Mileage).
    private func pickerRow(_ field: Field, icon: String, label: String, summary: String) -> some View {
        let isActive = editingField == field
        return Button {
            if editingField != nil { commitDraft() }
            withAnimation(.smooth(duration: 0.25)) { editingField = field }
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
                    .foregroundStyle(isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary))
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }


    private func handleRowTap(_ field: Field, mode: NumberPad.Mode) {
        if editingField == field {
            withAnimation(.smooth(duration: 0.28)) {
                commitDraft()
                editingField = nil
            }
        } else {
            if editingField != nil { commitDraft() }
            withAnimation(.smooth(duration: 0.28)) {
                editingField = field
                draft = initialDraft(for: field, mode: mode)
            }
        }
    }

    private func initialDraft(for field: Field, mode: NumberPad.Mode) -> String {
        switch field {
        case .price: return String(Int(inputs.price))
        case .down: return String(Int(inputs.down))
        case .tradeIn: return String(Int(inputs.tradeIn))
        case .residual: return formatDecimal(inputs.residualPercent)
        case .monthly: return String(Int(inputs.monthly))
        case .apr: return formatDecimal(inputs.apr)
        case .tax: return formatDecimal(inputs.taxPercent)
        case .term, .mileage: return ""
        }
    }

    private func formatDecimal(_ value: Double) -> String {
        if value == floor(value) { return String(Int(value)) }
        return String(format: "%.2f", value)
    }

    private func commitDraft() {
        guard let field = editingField else { return }
        let parsed = Double(draft) ?? 0
        switch field {
        case .price:
            inputs.price = parsed
            recomputeMonthly()
        case .down:
            inputs.down = parsed
            recomputeMonthly()
        case .tradeIn:
            inputs.tradeIn = parsed
            recomputeMonthly()
        case .residual:
            inputs.residualPercent = parsed
            recomputeMonthly()
        case .monthly:
            inputs.monthly = parsed
            if let newAPR = aprFromMonthly(inputs) { inputs.apr = newAPR }
        case .apr:
            inputs.apr = parsed
            recomputeMonthly()
        case .tax:
            inputs.taxPercent = parsed
            recomputeMonthly()
        case .term, .mileage:
            break
        }
    }

    private func recomputeMonthly() {
        if let newMonthly = monthlyFromAPR(inputs) {
            inputs.monthly = newMonthly
        }
    }

    private func monthlyFromAPR(_ i: LeaseInputs) -> Double? {
        switch mode {
        case .lease: LeaseCalculator.monthlyFromAPR(i)
        case .loan: LoanCalculator.monthlyFromAPR(i)
        }
    }

    private func aprFromMonthly(_ i: LeaseInputs) -> Double? {
        switch mode {
        case .lease: LeaseCalculator.aprFromMonthly(i)
        case .loan: LoanCalculator.aprFromMonthly(i)
        }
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

    // MARK: - Centered editor overlay

    @ViewBuilder
    private var centeredEditor: some View {
        if let field = editingField {
            ZStack {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        commitDraft()
                        editingField = nil
                    }

                editorCard(for: field)
                    .padding(.horizontal, 24)
            }
        }
    }

    @ViewBuilder
    private func editorCard(for field: Field) -> some View {
        VStack(spacing: 16) {
            Text(labelFor(field).uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(1.4)

            switch field {
            case .term:
                Picker("", selection: bindOther(\.termMonths)) {
                    ForEach([24, 27, 30, 33, 36, 39, 42, 48], id: \.self) { m in
                        Text("\(m) months").tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .frame(height: 180)

            case .mileage:
                Picker("", selection: bindOther(\.mileagePerYear)) {
                    ForEach([5_000, 7_500, 10_000, 12_000, 15_000, 18_000, 20_000], id: \.self) { m in
                        Text("\(m.formatted()) / yr").tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .frame(height: 180)

            default:
                let mode = modeFor(field)
                draftDisplay(mode: mode, field: field)
                NumberPad(draft: $draft, mode: mode) {
                    commitDraft()
                    editingField = nil
                }
            }
        }
        .padding(24)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.18), radius: 30, y: 10)
        )
    }

    private func draftDisplay(mode: NumberPad.Mode, field: Field) -> some View {
        let display: String = {
            if draft.isEmpty { return "0" }
            if mode == .integer {
                let n = Double(draft) ?? 0
                return n.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD").precision(.fractionLength(0)))
            } else {
                return "\(draft)%"
            }
        }()
        return Text(display)
            .font(.system(size: 36, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 12)
    }

    private func labelFor(_ field: Field) -> String {
        switch field {
        case .price: "Price"
        case .down: "Down"
        case .tradeIn: "Trade-in"
        case .term: "Term"
        case .residual: "Residual"
        case .monthly: "Monthly"
        case .apr: "APR"
        case .mileage: "Mileage"
        case .tax: "Tax"
        }
    }

    private func modeFor(_ field: Field) -> NumberPad.Mode {
        switch field {
        case .price, .down, .tradeIn, .monthly: return .integer
        case .residual, .apr, .tax: return .decimal
        case .term, .mileage: return .integer
        }
    }

    // MARK: - Mode toggle (Lease | Loan)

    private var modeToggle: some View {
        HStack(spacing: 4) {
            modeChip(.lease, label: "Lease", icon: "key.fill")
            modeChip(.loan, label: "Loan", icon: "creditcard.fill")
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.tertiarySystemGroupedBackground))
        )
    }

    private func modeChip(_ chip: CalcMode, label: String, icon: String) -> some View {
        let isActive = mode == chip
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.smooth(duration: 0.25)) {
                mode = chip
                recomputeMonthly()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                Text(label)
                    .font(.body.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .foregroundStyle(isActive ? AnyShapeStyle(Color.white) : AnyShapeStyle(.secondary))
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isActive ? Color.accentColor : Color.clear)
            )
        }
        .buttonStyle(.plain)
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

    private static let storeKey = "lease.inputs.v2"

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
