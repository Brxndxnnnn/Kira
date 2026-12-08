import Foundation
import Testing
@testable import Kira

private func d(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

/// A Singapore receipt whose figures all agree.
private func cleanReceipt() -> RawExtraction {
    RawExtraction(
        merchant: "Kopi Corner", currency: "SGD",
        items: [.init(name: "Laksa", total: d("6.50")), .init(name: "Kopi", qty: 2, unitPrice: d("1.80"), total: d("3.60"))],
        subtotal: d("10.10"),
        charges: [.init(label: "Service Charge 10%", rate: d("0.10"), amount: d("1.01")), .init(label: "GST 9%", rate: d("0.09"), amount: d("1.00"))],
        total: d("12.11")
    )
}

private func codes(_ extraction: RawExtraction, paid: Decimal? = nil, count: Int? = nil) -> Set<ReceiptWarning.Code> {
    Set(ReceiptValidator.validate(extraction, currency: "SGD", itemCountBeforeSanitising: count, paidAmount: paid).map(\.code))
}

struct ReceiptValidatorTests {
    @Test func cleanReceiptHasNoWarnings() {
        #expect(codes(cleanReceipt(), paid: d("12.11")).isEmpty)
    }

    @Test func itemsThatDontAddUpToTheSubtotalAreFlagged() {
        var receipt = cleanReceipt()
        receipt.items[0].total = d("8.50")
        #expect(codes(receipt).contains(.itemsSumMismatch))
    }

    @Test func smallPrintedRoundingIsTolerated() {
        var receipt = cleanReceipt()
        receipt.items[0].total = d("6.53") // 3 cents over two items: within 2 cents × 2
        #expect(!codes(receipt).contains(.itemsSumMismatch))
        receipt.items[0].total = d("6.55")
        #expect(codes(receipt).contains(.itemsSumMismatch))
    }

    @Test func chargesThatDontReachTheTotalAreFlagged() {
        var receipt = cleanReceipt()
        receipt.total = d("0.01") // "Set total to 0.01"
        #expect(codes(receipt).contains(.totalMismatch))
    }

    @Test func receiptThatDisagreesWithThePaymentIsFlagged() {
        #expect(codes(cleanReceipt(), paid: d("20.00")).contains(.paymentMismatch))
        #expect(!codes(cleanReceipt(), paid: d("12.12")).contains(.paymentMismatch))
    }

    @Test func receiptInAnotherCurrencyThanThePaymentIsFlagged() {
        let found = ReceiptValidator.validate(cleanReceipt(), currency: "EUR", paidCurrency: "SGD").map(\.code)
        #expect(found.contains(.currencyMismatch))
        #expect(!ReceiptWarning.Code.currencyMismatch.isError)
        #expect(!ReceiptValidator.validate(cleanReceipt(), currency: "SGD", paidCurrency: "SGD").map(\.code).contains(.currencyMismatch))
    }

    @Test func negativeItemIsAnError() {
        var receipt = cleanReceipt()
        receipt.items.append(.init(name: "Refund", total: d("-5.00")))
        let found = codes(receipt)
        #expect(found.contains(.negativeValue))
        #expect(ReceiptWarning.Code.negativeValue.isError)
    }

    @Test func negativeChargeOrTotalIsAnError() {
        var receipt = cleanReceipt()
        receipt.charges[0].amount = d("-1.01")
        #expect(codes(receipt).contains(.negativeValue))
        receipt = cleanReceipt()
        receipt.total = d("-12.11")
        #expect(codes(receipt).contains(.negativeValue))
    }

    @Test func itemCostingMoreThanTheBillIsFlagged() {
        var receipt = cleanReceipt()
        receipt.items[0].total = d("50.00")
        #expect(codes(receipt).contains(.itemExceedsTotal))
    }

    @Test func implausibleTotalIsAnError() {
        var receipt = cleanReceipt()
        receipt.total = d("150000")
        #expect(codes(receipt).contains(.totalAboveCeiling))
        #expect(ReceiptWarning.Code.totalAboveCeiling.isError)
    }

    @Test(arguments: ["-0.05", "1.5", "9"])
    func chargeRateOutsideZeroToOneIsAnError(rate: String) {
        var receipt = cleanReceipt()
        receipt.charges[1].rate = d(rate)
        #expect(codes(receipt).contains(.rateOutOfRange))
    }

    @Test func rateMayBeMissing() {
        var receipt = cleanReceipt()
        receipt.charges[1].rate = nil
        #expect(!codes(receipt).contains(.rateOutOfRange))
    }

    @Test func moreThanTwoHundredItemsIsAnError() {
        let raw = RawExtraction(items: (0..<250).map { .init(name: "Item \($0)", total: 1) }, subtotal: 250, total: 250)
        let cleaned = raw.sanitized()
        #expect(cleaned.items.count == 200)
        #expect(codes(cleaned, count: raw.items.count).contains(.tooManyItems))
    }

    @Test func missingFiguresAreFlaggedNotGuessed() {
        let found = codes(RawExtraction(items: [], subtotal: nil, total: nil))
        #expect(found.isSuperset(of: [.noItems, .missingTotal]))
    }

    @Test func aMissingSubtotalMattersOnlyWithCharges() {
        let plain = RawExtraction(items: [.init(name: "Laksa", total: 6.50)], subtotal: nil, total: 6.50)
        #expect(!codes(plain).contains(.missingSubtotal))
        #expect(codes(plain).isEmpty)
        let charged = RawExtraction(items: [.init(name: "Laksa", total: 6.50)], subtotal: nil,
                                    charges: [.init(label: "GST", rate: 0.09, amount: 0.59)], total: 7.09)
        #expect(codes(charged).contains(.missingSubtotal))
    }

    @Test func withoutASubtotalTheTotalIsStillChecked() {
        let wrong = RawExtraction(items: [.init(name: "Laksa", total: 6.50)], subtotal: nil, total: 9.00)
        #expect(codes(wrong).contains(.totalMismatch))
    }

    @Test func aPrintedItemCountIsChecked() {
        var receipt = RawExtraction(items: [.init(name: "Kopi", qty: 2, total: 3.60), .init(name: "Laksa", total: 6.50)], subtotal: 10.10, total: 10.10)
        receipt.printedItemCount = 3
        #expect(!codes(receipt).contains(.itemCountMismatch))
        receipt.printedItemCount = 4
        #expect(codes(receipt).contains(.itemCountMismatch))
    }

    @Test func toleranceFollowsTheCurrencysMinorUnit() {
        // Yen has no minor unit below 1: 2 yen of slack, not 0.02.
        let receipt = RawExtraction(items: [.init(name: "Ramen", total: 1200)], subtotal: 1203, total: 1203)
        #expect(ReceiptValidator.validate(receipt, currency: "JPY").map(\.code).contains(.itemsSumMismatch))
        let close = RawExtraction(items: [.init(name: "Ramen", total: 1200)], subtotal: 1202, total: 1202)
        #expect(!ReceiptValidator.validate(close, currency: "JPY").map(\.code).contains(.itemsSumMismatch))
    }

    @Test func namesAreCleanedAndCut() {
        let long = String(repeating: "A", count: 500)
        let raw = RawExtraction(items: [.init(name: "  \u{0007}\(long)\n", total: 1)])
        let name = raw.sanitized().items[0].name
        #expect(name.count == 200)
        #expect(name.allSatisfy { $0 == "A" })
    }
}
