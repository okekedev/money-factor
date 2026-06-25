import Foundation

struct LeaseInputs: Codable, Equatable {
    var price: Double          // sale price
    var down: Double           // cash at signing
    var tradeIn: Double        // trade-in credit
    var leaseTermMonths: Int = 36   // lease contract length
    var loanTermMonths: Int = 60    // loan amortization length
    var residualPercent: Double // 0...100 — lease residual (bank's number)
    var loanEndValuePercent: Double = 0  // 0...100 — your estimate of resale at end of loan
    var monthly: Double        // post-tax monthly
    var apr: Double            // %
    var leaseMileagePerYear: Int = 10_000
    var loanMileagePerYear: Int = 12_000
    var taxPercent: Double     // 0...100

    var residualDollars: Double { price * residualPercent / 100 }
    var loanEndValueDollars: Double { price * loanEndValuePercent / 100 }

    static let porsche911Turbo = LeaseInputs(
        price: 231_000,
        down: 10_000,
        tradeIn: 0,
        leaseTermMonths: 36,
        loanTermMonths: 60,
        residualPercent: 58,
        loanEndValuePercent: 41,
        monthly: 4_024,
        apr: 8.79,
        leaseMileagePerYear: 10_000,
        loanMileagePerYear: 12_000,
        taxPercent: 8.25
    )
}

/// Standard US auto-depreciation curve. ~20% drop in year 1, then
/// declining percent loss each year after. Returns a % of original
/// price (0...100). Used to auto-suggest 'Value at End' when the
/// user changes the loan term.
func suggestedLoanEndValue(termMonths: Int) -> Double {
    let years = Double(termMonths) / 12.0
    switch years {
    case ..<2: return 75   // ~2yr: 75%
    case ..<3: return 60   // ~3yr: 60%
    case ..<4: return 50   // ~4yr: 50%
    case ..<5: return 41   // ~5yr: 41%
    case ..<6: return 36   // ~6yr: 36%
    case ..<7: return 31   // ~7yr: 31%
    default:   return 25   // 7yr+: 25% (deep depreciation tail)
    }
}

struct LeaseResult {
    let totalCost: Double
    let totalInterest: Double
    let costPerMile: Double?
    let warning: Warning?

    enum Warning {
        case monthlyBelowDepreciation
        case residualExceedsPrice
        case invalidInputs
    }
}

enum LeaseCalculator {
    /// Derive APR from monthly + other inputs. Returns nil if math doesn't compute.
    static func aprFromMonthly(_ i: LeaseInputs) -> Double? {
        let capCost = i.price - i.down - i.tradeIn
        guard i.leaseTermMonths > 0, capCost > 0, i.residualDollars < capCost else { return nil }
        let depreciation = (capCost - i.residualDollars) / Double(i.leaseTermMonths)
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        let financeCharge = preTaxMonthly - depreciation
        guard financeCharge >= 0 else { return nil }
        let mf = financeCharge / (capCost + i.residualDollars)
        return mf * 2400
    }

    /// Derive monthly from APR + other inputs. Returns nil if math doesn't compute.
    static func monthlyFromAPR(_ i: LeaseInputs) -> Double? {
        let capCost = i.price - i.down - i.tradeIn
        guard i.leaseTermMonths > 0, capCost > 0, i.residualDollars < capCost else { return nil }
        let depreciation = (capCost - i.residualDollars) / Double(i.leaseTermMonths)
        let mf = i.apr / 2400
        let financeCharge = (capCost + i.residualDollars) * mf
        guard financeCharge >= 0 else { return nil }
        let preTaxMonthly = depreciation + financeCharge
        return preTaxMonthly * (1 + i.taxPercent / 100)
    }

    /// "Recommended" monthly for a given price under standard assumptions.
    /// Used in the free-tier preview before user enters dealer numbers.
    static func recommendedMonthly(price: Double, mileagePerYear: Int = 10_000) -> Double {
        var est = LeaseInputs.porsche911Turbo
        est.price = price
        est.down = 0
        est.tradeIn = 0
        est.residualPercent = 55
        est.monthly = 0
        est.apr = 6.5
        est.leaseMileagePerYear = mileagePerYear
        est.taxPercent = 8.0
        return monthlyFromAPR(est) ?? 0
    }

    /// Cost-per-mile estimate for free tier based on standard assumptions.
    static func recommendedCostPerMile(price: Double, mileagePerYear: Int = 10_000) -> Double {
        let monthly = recommendedMonthly(price: price, mileagePerYear: mileagePerYear)
        let totalCost = monthly * 36
        let totalMiles = Double(mileagePerYear) * 3
        return totalMiles > 0 ? totalCost / totalMiles : 0
    }

    /// Summary metrics (total, interest, cost-per-mile, warnings) for current state.
    static func summarize(_ i: LeaseInputs) -> LeaseResult {
        let capCost = i.price - i.down - i.tradeIn
        guard i.leaseTermMonths > 0, capCost > 0 else {
            return LeaseResult(totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .invalidInputs)
        }
        guard i.residualDollars < capCost else {
            return LeaseResult(totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .residualExceedsPrice)
        }
        let depreciation = (capCost - i.residualDollars) / Double(i.leaseTermMonths)
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        let financeCharge = preTaxMonthly - depreciation
        guard financeCharge >= -0.01 else {
            return LeaseResult(totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .monthlyBelowDepreciation)
        }
        let totalCost = i.monthly * Double(i.leaseTermMonths) + i.down + i.tradeIn
        let totalInterest = max(0, financeCharge * Double(i.leaseTermMonths))
        let totalMiles = Double(i.leaseMileagePerYear) * Double(i.leaseTermMonths) / 12.0
        let costPerMile = totalMiles > 0 ? totalCost / totalMiles : nil
        return LeaseResult(totalCost: totalCost, totalInterest: totalInterest, costPerMile: costPerMile, warning: nil)
    }
}

struct SavedLease: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var inputs: LeaseInputs
    var savedAt: Date
    var mode: CalcMode

    init(name: String, inputs: LeaseInputs, mode: CalcMode) {
        self.id = UUID()
        self.name = name
        self.inputs = inputs
        self.savedAt = Date()
        self.mode = mode
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, inputs, savedAt, mode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        inputs = try c.decode(LeaseInputs.self, forKey: .inputs)
        savedAt = try c.decode(Date.self, forKey: .savedAt)
        // Older saves predate the mode field — default to .lease.
        mode = (try? c.decode(CalcMode.self, forKey: .mode)) ?? .lease
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(inputs, forKey: .inputs)
        try c.encode(savedAt, forKey: .savedAt)
        try c.encode(mode, forKey: .mode)
    }
}

@MainActor
final class SavedLeaseStore: ObservableObject {
    @Published private(set) var leases: [SavedLease] = []
    private static let key = "lease.saved.v1"

    init() { load() }

    func save(_ lease: SavedLease) {
        leases.insert(lease, at: 0)
        persist()
    }

    func remove(_ lease: SavedLease) {
        leases.removeAll { $0.id == lease.id }
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let arr = try? JSONDecoder().decode([SavedLease].self, from: data)
        else { return }
        leases = arr
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(leases) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
