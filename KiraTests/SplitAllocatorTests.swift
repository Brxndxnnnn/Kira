import Foundation
import Testing
@testable import Kira

private func d(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

private typealias Item = SplitAllocator.Item<String>

struct SplitAllocatorTests {
    @Test func singaporeServiceChargeThenGSTCompounds() {
        // $100 of food, 10% service charge = $10, 9% GST on $110 = $9.90.
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("30"), assignees: ["alice"]), Item(total: d("40"), assignees: ["bob"]), Item(total: d("30"), assignees: ["me"])],
            participants: ["me", "alice", "bob"], creator: "me",
            subtotal: d("100"), total: d("119.90"), minorUnitDigits: 2
        )
        #expect(allocation.ratio == d("1.199"))
        #expect(allocation.shares["alice"] == d("35.97"))
        #expect(allocation.shares["bob"] == d("47.96"))
        #expect(allocation.shares["me"] == d("35.97"))
        #expect(allocation.assignedTotal == d("119.90"))
        #expect(allocation.unassigned == 0)
        #expect(!allocation.usedFallbackRatio)
    }

    @Test func usFlatSalesTax() {
        // 8.875% on $50 = $4.44 (printed, rounded).
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("20"), assignees: ["a"]), Item(total: d("30"), assignees: ["me"])],
            participants: ["me", "a"], creator: "me",
            subtotal: d("50"), total: d("54.44"), minorUnitDigits: 2
        )
        #expect(allocation.shares["a"] == d("21.78"))
        #expect(allocation.shares["me"] == d("32.66"))
        #expect(allocation.assignedTotal == d("54.44"))
    }

    @Test func euPricesIncludeVATSoRatioIsOne() {
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("12.50"), assignees: ["a"]), Item(total: d("29.50"), assignees: ["me"])],
            participants: ["me", "a"], creator: "me",
            subtotal: d("42"), total: d("42"), minorUnitDigits: 2
        )
        #expect(allocation.ratio == 1)
        #expect(allocation.shares["a"] == d("12.50"))
        #expect(allocation.shares["me"] == d("29.50"))
    }

    @Test(arguments: [Decimal?.none, Decimal(0)])
    func missingOrZeroSubtotalFallsBackToRatioOne(subtotal: Decimal?) {
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("10"), assignees: ["a"]), Item(total: d("15"), assignees: ["me"])],
            participants: ["me", "a"], creator: "me",
            subtotal: subtotal, total: d("25"), minorUnitDigits: 2
        )
        #expect(allocation.ratio == 1)
        #expect(allocation.usedFallbackRatio)
        #expect(allocation.shares["a"] == d("10"))
        #expect(allocation.assignedTotal == d("25"))
    }

    @Test func sharedItemSplitsAcrossPeopleAndTheCentGoesToThePayer() {
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("10"), assignees: ["me", "a", "b"])],
            participants: ["me", "a", "b"], creator: "me",
            subtotal: d("10"), total: d("10"), minorUnitDigits: 2
        )
        #expect(allocation.shares["a"] == d("3.33"))
        #expect(allocation.shares["b"] == d("3.33"))
        #expect(allocation.shares["me"] == d("3.34"))
        #expect(allocation.assignedTotal == d("10"))
    }

    @Test func roundsHalfUp() {
        // 0.25 between two is 0.125 each: rounds up to 0.13; the payer absorbs the extra cent.
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("0.25"), assignees: ["a", "me"])],
            participants: ["me", "a"], creator: "me",
            subtotal: d("0.25"), total: d("0.25"), minorUnitDigits: 2
        )
        #expect(allocation.shares["a"] == d("0.13"))
        #expect(allocation.shares["me"] == d("0.12"))
    }

    @Test func payerWithNothingNeverOwesLessThanZero() {
        // Three people at 0.125 each round up to 0.13: 0.39 against 0.375 → 0.38 total.
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("0.375"), assignees: ["a", "b", "c"])],
            participants: ["me", "a", "b", "c"], creator: "me",
            subtotal: d("0.375"), total: d("0.38"), minorUnitDigits: 2
        )
        #expect(allocation.shares["me"] == 0)
        #expect(allocation.shares.values.allSatisfy { $0 >= 0 })
        #expect(allocation.assignedTotal == d("0.38"))
    }

    @Test func moneyNoItemExplainsIsNeverGivenToThePayer() {
        // The scan missed a $5 item: everything listed is assigned, but $5 of the bill isn't on any item.
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("10"), assignees: ["a"]), Item(total: d("5"), assignees: ["me"])],
            participants: ["me", "a"], creator: "me",
            subtotal: d("20"), total: d("20"), minorUnitDigits: 2
        )
        #expect(allocation.shares["me"] == d("5"))
        #expect(allocation.shares["a"] == d("10"))
        #expect(allocation.unassigned == d("5"))
    }

    @Test func unassignedItemsAreReportedNotGivenToAnyone() {
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("30"), assignees: ["a"]), Item(total: d("70"), assignees: [])],
            participants: ["me", "a"], creator: "me",
            subtotal: d("100"), total: d("119.90"), minorUnitDigits: 2
        )
        #expect(allocation.shares["a"] == d("35.97"))
        #expect(allocation.shares["me"] == 0)
        #expect(allocation.unassigned == d("83.93"))
        #expect(allocation.assignedTotal + allocation.unassigned == d("119.90"))
    }

    @Test func splittingEverythingEvenlyIsJustEveryoneOnEveryItem() {
        let everyone = ["me", "a", "b", "c"]
        let allocation = SplitAllocator.allocate(
            items: [Item(total: d("18.80"), assignees: everyone), Item(total: d("6.40"), assignees: everyone)],
            participants: everyone, creator: "me",
            subtotal: d("25.20"), total: d("30.21"), minorUnitDigits: 2
        )
        #expect(allocation.assignedTotal == d("30.21"))
        for person in ["a", "b", "c"] { #expect(allocation.shares[person] == d("7.55")) }
        #expect(allocation.shares["me"] == d("7.56"))
    }

    /// The core promise: whatever the receipt, the shares add up to the total exactly.
    @Test(arguments: [("SGD", 2), ("JPY", 0), ("KWD", 3)])
    func sharesAlwaysSumToTheTotalExactly(currency: String, digits: Int) {
        var random = SeededRandom(seed: 0x5EED + UInt64(digits))
        let minor = Decimal(sign: .plus, exponent: -digits, significand: 1)
        for _ in 0..<500 {
            let people = (0..<random.int(in: 1...7)).map { "p\($0)" }
            let items = (0..<random.int(in: 1...15)).map { _ -> Item in
                let total = Decimal(random.int(in: 1...20_000)) * minor
                var assignees = people.filter { _ in random.int(in: 0...2) == 0 }
                if assignees.isEmpty { assignees = [people[random.int(in: 0...(people.count - 1))]] }
                return Item(total: total, assignees: assignees)
            }
            let subtotal = items.reduce(Decimal.zero) { $0 + $1.total }
            let chargeRate = Decimal(random.int(in: 0...2500)) / 10_000
            let total = subtotal + (subtotal * chargeRate).rounded(scale: digits)

            let allocation = SplitAllocator.allocate(
                items: items, participants: people, creator: "p0",
                subtotal: subtotal, total: total, minorUnitDigits: digits
            )
            #expect(allocation.assignedTotal == total, "\(currency): \(allocation.shares) vs \(total)")
            #expect(allocation.unassigned == 0)
            for share in allocation.shares.values {
                #expect(share >= 0)
                #expect(share.rounded(scale: digits) == share, "share \(share) isn't in whole minor units")
            }
        }
    }
}

/// Deterministic generator so a failing random case can be reproduced.
private struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}
