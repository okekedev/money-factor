import Foundation

struct LeaseInputs: Codable, Equatable {
    var price: Double          // sale price
    var down: Double           // cash at signing
    var tradeIn: Double        // trade-in credit
    var termMonths: Int        // 24, 27, 30, 36, 39, 48
    var residual: Double       // dollars, not percent
    var monthly: Double        // dealer's quoted payment (post-tax)
    var taxPercent: Double     // 0...100

    static let porsche911Turbo = LeaseInputs(
        price: 231_000,
        down: 10_000,
        tradeIn: 0,
        termMonths: 36,
        residual: 133_980,     // 58%
        monthly: 4_024,
        taxPercent: 8.25
    )
}

struct LeaseResult {
    let apr: Double?           // nil if math doesn't compute
    let totalCost: Double
    let totalInterest: Double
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
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, warning: .invalidInputs)
        }
        guard i.residual < capCost else {
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, warning: .residualExceedsPrice)
        }

        let depreciation = (capCost - i.residual) / Double(i.termMonths)
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        let financeCharge = preTaxMonthly - depreciation

        guard financeCharge >= 0 else {
            return LeaseResult(apr: nil, totalCost: 0, totalInterest: 0, warning: .monthlyBelowDepreciation)
        }

        let moneyFactor = financeCharge / (capCost + i.residual)
        let apr = moneyFactor * 2400
        let totalCost = i.monthly * Double(i.termMonths) + i.down + i.tradeIn
        let totalInterest = financeCharge * Double(i.termMonths)

        return LeaseResult(apr: apr, totalCost: totalCost, totalInterest: totalInterest, warning: nil)
    }
}
