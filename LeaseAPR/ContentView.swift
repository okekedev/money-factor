import SwiftUI
import StoreKit

struct ContentView: View {
    @State private var inputs: LeaseInputs = Self.loadOrDefault()
    @State private var mode: CalcMode = .lease
    @State private var editingField: Field? = nil
    @State private var draft: String = ""
    @State private var expandedSections: Set<String> = ["Vehicle"]
    @State private var confettiTrigger: Int = 0
    @State private var showSaveSheet: Bool = false
    @State private var showSavedPage: Bool = false
    @State private var showShareSheet: Bool = false
    @State private var expandedSavedSections: Set<CalcMode> = []
    @State private var saveName: String = ""
    @StateObject private var savedStore = SavedLeaseStore()
    @StateObject private var proStore = ProStore()
    @State private var showPaywall: Bool = false
    @State private var inputsBeforeEdit: LeaseInputs? = nil
    @Environment(\.requestReview) private var requestReview
    @State private var showWelcome = WelcomeView.shouldShow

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

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundLayer
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 18) {
                            resultCard
                            inputCard
                            if !savedStore.leases.isEmpty {
                                savedSection
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 28)
                    }
                    .onChange(of: editingField) { _, new in
                        guard let new else { return }
                        withAnimation(.smooth(duration: 0.35)) {
                            proxy.scrollTo(new, anchor: .center)
                        }
                    }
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
            .safeAreaInset(edge: .bottom) {
                bottomTabBar
            }
            .fullScreenCover(isPresented: $showWelcome) {
                WelcomeView { showWelcome = false }
            }
            .sheet(isPresented: $showSaveSheet) {
                saveSheet
                    .presentationDetents([.height(240)])
                    .presentationDragIndicator(.visible)
            }
            .navigationDestination(isPresented: $showSavedPage) {
                savedPage
            }
            .sheet(isPresented: $showShareSheet) {
                ShareSheet(items: shareItems())
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: inputs) { _, new in
                Self.save(new)
            }
            .onChange(of: editingField) { old, new in
                if old == nil, new != nil {
                    inputsBeforeEdit = inputs
                } else if old != nil, new == nil {
                    calculationCompleted()
                }
            }
        }
        .sheet(isPresented: $showPaywall) {
            ProPaywallView(store: proStore)
        }
    }

    // MARK: - Picker binding (live recompute)

    /// Loan term picker — also auto-updates loanEndValuePercent from
    /// the standard depreciation curve so cost-per-mile reflects how
    /// much less the car will be worth at the end of a longer term.
    private var bindLoanTerm: Binding<Int> {
        Binding(
            get: { inputs.loanTermMonths },
            set: { newTerm in
                inputs.loanTermMonths = newTerm
                inputs.loanEndValuePercent = suggestedLoanEndValue(termMonths: newTerm)
                recomputeMonthly()
            }
        )
    }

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
                if validInputs {
                    Button { showShareSheet = true } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.tint)
                            .padding(8)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 6) {
                metricLabel(mode == .lease ? "Lease" : "Loan")
                Text(percentFormat(inputs.apr / 100))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .monospacedDigit()
                    .foregroundStyle(aprGradient(inputs.apr))
                if mode == .lease {
                    Text("MF \(moneyFactorFormat(inputs.apr / 2400))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                        .tracking(0.5)
                }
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
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 20)
        .background(cardBackground)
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
                confettiTrigger += 1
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

    private var inputCard: some View {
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
            section(mode == .lease ? "Lease Terms" : "Loan Estimates") {
                let term = mode == .lease ? inputs.leaseTermMonths : inputs.loanTermMonths
                pickerRow(.term, icon: "clock.fill", label: "Term",
                          summary: "\(term) mo")
                divider
                let residualPct = mode == .lease ? inputs.residualPercent : inputs.loanEndValuePercent
                let residualDol = mode == .lease ? inputs.residualDollars : inputs.loanEndValueDollars
                padRow(.residual,
                       icon: "chart.line.downtrend.xyaxis",
                       label: mode == .lease ? "Residual" : "Value at End",
                       summary: "\(residualPct.formatted(.number.precision(.fractionLength(0...1))))% · \(currencyFormat(residualDol))",
                       mode: .decimal)
                divider
                let miles = mode == .lease ? inputs.leaseMileagePerYear : inputs.loanMileagePerYear
                pickerRow(.mileage, icon: "speedometer", label: "Mileage",
                          summary: "\(miles.formatted()) / yr")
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

    // MARK: - Centered editor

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
            HStack {
                Text(labelFor(field).uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .tracking(1.4)
                Spacer()
                if field == .monthly, let auto = monthlyFromAPR(inputs) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        draft = String(Int(auto.rounded()))
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.caption.weight(.bold))
                            Text("Auto")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(Color.accentColor.opacity(0.14))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            switch field {
            case .term:
                Picker("", selection: mode == .lease
                       ? bindOther(\.leaseTermMonths)
                       : bindLoanTerm) {
                    ForEach([24, 36, 48, 60, 72], id: \.self) { m in
                        Text("\(m) months").tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .frame(height: 180)
            case .mileage:
                Picker("", selection: mode == .lease
                       ? bindOther(\.leaseMileagePerYear)
                       : bindOther(\.loanMileagePerYear)) {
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
        case .residual: mode == .lease ? "Residual" : "Value at End"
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
        case .residual: return formatDecimal(self.mode == .lease ? inputs.residualPercent : inputs.loanEndValuePercent)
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
            if mode == .lease {
                inputs.residualPercent = parsed
            } else {
                inputs.loanEndValuePercent = parsed
            }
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

    // MARK: - Bottom tab bar

    private var bottomTabBar: some View {
        HStack(spacing: 0) {
            tabButton(icon: "key.fill", label: "Lease", isActive: mode == .lease) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.smooth(duration: 0.25)) {
                    mode = .lease
                    recomputeMonthly()
                }
            }
            tabButton(icon: "creditcard.fill", label: "Loan", isActive: mode == .loan) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.smooth(duration: 0.25)) {
                    mode = .loan
                    recomputeMonthly()
                }
            }
            tabButton(icon: "square.and.arrow.down", label: "Save",
                      isActive: false, disabled: !validInputs) {
                startSave()
            }
            tabButton(icon: "bookmark.fill", label: "Saved",
                      isActive: false) {
                showSavedPage = true
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            .ultraThinMaterial,
            in: Rectangle()
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color(.separator).opacity(0.5))
                .frame(height: 0.5)
        }
    }

    private func tabButton(icon: String, label: String, isActive: Bool,
                            disabled: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                Text(label)
                    .font(.caption2.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(
                disabled ? AnyShapeStyle(.tertiary)
                : isActive ? AnyShapeStyle(Color.accentColor)
                           : AnyShapeStyle(.secondary)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - Save button

    private var saveButton: some View {
        Button {
            startSave()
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

    /// Free users keep up to `ProStore.freeSavedLimit` offers. One more
    /// opens the Pro sheet instead of the save sheet.
    private func startSave() {
        if proStore.isAtSavedLimit(savedCount: savedStore.leases.count) {
            showPaywall = true
        } else {
            saveName = ""
            showSaveSheet = true
        }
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
                Button("See all") { showSavedPage = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)

            VStack(spacing: 0) {
                let topThree = Array(savedStore.leases.prefix(3))
                ForEach(topThree) { lease in
                    savedRow(lease)
                        .contextMenu { deleteSavedButton(lease) }
                    if lease.id != topThree.last?.id {
                        divider
                    }
                }
            }
            .background(cardBackground)
        }
    }

    private func deleteSavedButton(_ lease: SavedLease) -> some View {
        Button(role: .destructive) {
            withAnimation { savedStore.remove(lease) }
        } label: {
            Label("Delete", systemImage: "trash")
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
                Text(mode == .lease ? "Save this lease" : "Save this loan").font(.headline)
                Spacer()
            }
            .padding(.top, 24)
            TextField(mode == .lease ? "Name (e.g. Porsche Dealer A)" : "Name (e.g. Honda Loan A)", text: $saveName)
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
                if proStore.isAtSavedLimit(savedCount: savedStore.leases.count) {
                    showSaveSheet = false
                    // Let the save sheet finish closing before the Pro sheet opens.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { showPaywall = true }
                    return
                }
                savedStore.save(SavedLease(name: name, inputs: inputs, mode: mode))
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

    private var savedPage: some View {
        ZStack {
            backgroundLayer
            ScrollView {
                if savedStore.leases.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bookmark")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(.secondary)
                        Text("No saved deals yet")
                            .font(.headline)
                        Text("Save a calculation to compare dealer offers.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 80)
                } else {
                    VStack(spacing: 14) {
                        savedSectionGroup(.lease, title: "Leases")
                        savedSectionGroup(.loan, title: "Loans")
                        if !proStore.isPro {
                            Text("Free keeps \(ProStore.freeSavedLimit) offers. Press and hold one to delete it, or unlock Pro to save them all.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                                .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
        }
        .navigationTitle("Saved")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !proStore.isPro {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Unlock Pro") { showPaywall = true }
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
    }

    @ViewBuilder
    private func savedSectionGroup(_ section: CalcMode, title: String) -> some View {
        let items = savedStore.leases.filter { $0.mode == section }
        let isOpen = expandedSavedSections.contains(section)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.smooth(duration: 0.28)) {
                    if isOpen { expandedSavedSections.remove(section) }
                    else { expandedSavedSections.insert(section) }
                }
            } label: {
                HStack {
                    Text(title.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .tracking(1.2)
                    Text("\(items.count)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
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
                if items.isEmpty {
                    Text("None yet.")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardBackground)
                } else {
                    VStack(spacing: 0) {
                        ForEach(items) { lease in
                            Button {
                                inputs = lease.inputs
                                mode = lease.mode
                                showSavedPage = false
                            } label: {
                                savedRow(lease).padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                            .contextMenu { deleteSavedButton(lease) }
                            if lease.id != items.last?.id {
                                divider
                            }
                        }
                    }
                    .background(cardBackground)
                }
            }
        }
        .clipped()
    }

    // MARK: - Share

    @MainActor
    private func renderShareImage() -> UIImage? {
        let view = ShareCardView(inputs: inputs, result: result, mode: mode)
            .frame(width: 380)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage
    }

    /// What we hand to UIActivityViewController. Order matters:
    /// some destinations (Messages, Mail) attach the image AND the text +
    /// URL, others (Twitter/X) only pick the most relevant ones.
    @MainActor
    private func shareItems() -> [Any] {
        var items: [Any] = []
        if let img = renderShareImage() {
            items.append(img)
        }
        let aprString = percentFormat(inputs.apr / 100)
        let cpmString = currencyFormatPrecise(result.costPerMile ?? 0)
        let monthlyString = currencyFormat(inputs.monthly)
        items.append(
            "Decoded my dealer's offer with Money Factor — real APR \(aprString), "
            + "\(monthlyString)/mo, \(cpmString)/mile. Try it:"
        )
        if let url = URL(string: "https://apps.apple.com/app/id6784068163") {
            items.append(url)
        }
        return items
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

    private func moneyFactorFormat(_ value: Double) -> String {
        String(format: "%.5f", value)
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

    // MARK: - Review prompt

    /// The editor just closed. If the user changed an input and the result
    /// is valid, count it as a finished calculation; on the 3rd (over 2+
    /// launches) ask for a review ~1.5 s later, only if nothing is open.
    private func calculationCompleted() {
        defer { inputsBeforeEdit = nil }
        guard validInputs, let before = inputsBeforeEdit, before != inputs,
              ReviewPrompt.recordCalculation()
        else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard editingField == nil, !showSaveSheet, !showShareSheet, !showSavedPage, !showPaywall else { return }
            requestReview()
            ReviewPrompt.markPrompted()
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
    let mode: CalcMode

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                Image("CarMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(Color.accentColor)
                Text("Money Factor: Lease & Loan")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text(mode == .lease ? "LEASE" : "LOAN")
                    .font(.caption.weight(.semibold))
                    .tracking(1)
                    .foregroundStyle(.secondary)
                Text(percentString(inputs.apr / 100))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.orange)
            }
            Divider()
            HStack(spacing: 18) {
                miniRow("Price", currencyString(inputs.price, fraction: 0))
                miniRow("Monthly", currencyString(inputs.monthly, fraction: 0))
                miniRow("Term", "\(mode == .lease ? inputs.leaseTermMonths : inputs.loanTermMonths) mo")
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
        }
        .padding(28)
        .background(
            LinearGradient(
                colors: [Color(red: 0.97, green: 0.96, blue: 0.94), Color(red: 0.95, green: 0.94, blue: 0.91)],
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
