import Foundation

struct LeaseInputs: Codable, Equatable {
    var price: Double          // sale price
    var down: Double           // cash at signing
    var tradeIn: Double        // trade-in credit
    var termMonths: Int        // 24, 27, 30, 36, 39, 48
    var residual: Double       // dollars
    var monthly: Double        // dealer's quoted payment (post-tax)
    var mileagePerYear: Int    // 7500, 10000, 12000, 15000
    var taxPercent: Double     // 0...100

    static let porsche911Turbo = LeaseInputs(
        price: 231_000,
        down: 10_000,
        tradeIn: 0,
        termMonths: 36,
        residual: 133_980,     // 58%
        monthly: 4_024,
        mileagePerYear: 10_000,
        taxPercent: 8.25
    )
}

struct LeaseResult {
    let apr: Double?           // nil if math doesn't compute
    let totalCost: Double
    let totalInterest: Double
    let costPerMile: Double?   // total cost / total miles allowed
    let warning: Warning?

    enum Warning {
        case monthlyBelowDepreciation
        case residualExceedsPrice
        case invalidInputs
    }
}

enum LeaseCalculator {
    static func compute(_ i: LeaseInputs) -> LeaseResult {
        let capCost = i.price - i.down - i.tradeIn
        guard i.termMonths > 0, capCost > 0 else {
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .invalidInputs)
        }
        guard i.residual < capCost else {
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .residualExceedsPrice)
        }

        let depreciation = (capCost - i.residual) / Double(i.termMonths)
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        let financeCharge = preTaxMonthly - depreciation

        guard financeCharge >= 0 else {
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .monthlyBelowDepreciation)
        }

        let moneyFactor = financeCharge / (capCost + i.residual)
        let apr = moneyFactor * 2400
        let totalCost = i.monthly * Double(i.termMonths) + i.down + i.tradeIn
        let totalInterest = financeCharge * Double(i.termMonths)
        let totalMiles = Double(i.mileagePerYear) * Double(i.termMonths) / 12.0
        let costPerMile = totalMiles > 0 ? totalCost / totalMiles : nil

        return LeaseResult(
            apr: apr,
            totalCost: totalCost,
            totalInterest: totalInterest,
            costPerMile: costPerMile,
            warning: nil
        )
    }
}

struct SavedLease: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var inputs: LeaseInputs
    var savedAt: Date

    init(name: String, inputs: LeaseInputs) {
        self.id = UUID()
        self.name = name
        self.inputs = inputs
        self.savedAt = Date()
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
