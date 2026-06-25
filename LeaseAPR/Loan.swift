import Foundation

enum CalcMode: String, Codable, CaseIterable {
    case lease
    case loan
}

/// Standard amortization (loan) math:
///
///     Monthly = P · r / (1 − (1 + r)^−n)
///
/// Where P = principal (price − down − tradeIn), r = monthly rate (APR/1200),
/// n = term in months. Post-tax monthly multiplies by (1 + tax%).
enum LoanCalculator {

    /// Compute the post-tax monthly payment given APR and other inputs.
    static func monthlyFromAPR(_ i: LeaseInputs) -> Double? {
        let principal = i.price - i.down - i.tradeIn
        guard principal > 0, i.termMonths > 0 else { return nil }
        let r = i.apr / 1200
        let n = Double(i.termMonths)
        let preTaxMonthly: Double
        if r == 0 {
            preTaxMonthly = principal / n
        } else {
            preTaxMonthly = principal * r / (1 - pow(1 + r, -n))
        }
        guard preTaxMonthly.isFinite, preTaxMonthly >= 0 else { return nil }
        return preTaxMonthly * (1 + i.taxPercent / 100)
    }

    /// Reverse-solve for APR (%) given the post-tax monthly payment. Uses
    /// binary search since the loan formula isn't algebraically invertible.
    static func aprFromMonthly(_ i: LeaseInputs) -> Double? {
        let principal = i.price - i.down - i.tradeIn
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        guard principal > 0, i.termMonths > 0, preTaxMonthly > 0 else { return nil }
        let n = Double(i.termMonths)

        let minPossible = principal / n  // r = 0 case
        guard preTaxMonthly >= minPossible - 0.01 else { return nil }

        var lo = 0.0
        var hi = 0.5   // ~600% APR upper bound

        for _ in 0..<80 {
            let r = (lo + hi) / 2
            let computed: Double
            if r == 0 {
                computed = principal / n
            } else {
                computed = principal * r / (1 - pow(1 + r, -n))
            }
            if computed < preTaxMonthly {
                lo = r
            } else {
                hi = r
            }
        }
        let r = (lo + hi) / 2
        return r * 1200
    }

    /// Summary metrics for loan mode. Cost-per-mile = (total cost - value at
    /// end) / total miles. If user leaves Value at End at 0, simplifies to
    /// total cost / total miles.
    static func summarize(_ i: LeaseInputs) -> LeaseResult {
        let principal = i.price - i.down - i.tradeIn
        guard i.termMonths > 0, principal > 0 else {
            return LeaseResult(totalCost: 0, totalInterest: 0, costPerMile: nil, warning: .invalidInputs)
        }
        let totalCost = i.monthly * Double(i.termMonths) + i.down + i.tradeIn
        let preTaxMonthly = i.monthly / (1 + i.taxPercent / 100)
        let totalPreTaxPaid = preTaxMonthly * Double(i.termMonths)
        let totalInterest = max(0, totalPreTaxPaid - principal)

        let valueAtEnd = i.price * i.residualPercent / 100
        let netCost = max(0, totalCost - valueAtEnd)
        let totalMiles = Double(i.mileagePerYear) * Double(i.termMonths) / 12.0
        let costPerMile = totalMiles > 0 ? netCost / totalMiles : nil

        return LeaseResult(totalCost: totalCost, totalInterest: totalInterest, costPerMile: costPerMile, warning: nil)
    }

    /// "Expected" monthly for free-tier preview (loan defaults).
    static func recommendedMonthly(price: Double) -> Double {
        let est = LeaseInputs(
            price: price,
            down: 0,
            tradeIn: 0,
            termMonths: 60,
            residualPercent: 0,
            monthly: 0,
            apr: 6.5,
            mileagePerYear: 10_000,
            taxPercent: 8.0
        )
        return monthlyFromAPR(est) ?? 0
    }

    /// Estimated cost-per-mile (free tier).
    static func recommendedCostPerMile(price: Double) -> Double {
        let monthly = recommendedMonthly(price: price)
        let totalPaid = monthly * 60
        let totalMiles = 10_000.0 * 5
        return totalMiles > 0 ? totalPaid / totalMiles : 0
    }
}
