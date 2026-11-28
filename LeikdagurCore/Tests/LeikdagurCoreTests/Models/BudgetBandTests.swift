@testable import LeikdagurCore
import Testing

@Suite("Budget band thresholds")
struct BudgetBandTests {
    @Test func freeTierBands() {
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 90).budgetBand == .green)
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 15).budgetBand == .amber)
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 12).budgetBand == .amber)
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 3).budgetBand == .red)
        #expect(QuotaSnapshot(dailyLimit: 100, dailyRemaining: 0).budgetBand == .red)
    }

    @Test func paidTierBandsScaleByPercent() {
        #expect(QuotaSnapshot(dailyLimit: 7500, dailyRemaining: 5000).budgetBand == .green)
        #expect(QuotaSnapshot(dailyLimit: 7500, dailyRemaining: 1000).budgetBand == .amber)  // ~13%
        #expect(QuotaSnapshot(dailyLimit: 7500, dailyRemaining: 200).budgetBand == .red)      // ~2.7%
    }

    @Test func nilWhenBoundsUnknown() {
        #expect(QuotaSnapshot(dailyRemaining: 50).budgetBand == nil)
        #expect(QuotaSnapshot(dailyLimit: 0, dailyRemaining: 0).budgetBand == nil)
    }
}
