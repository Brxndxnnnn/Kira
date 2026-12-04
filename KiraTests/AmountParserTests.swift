import Foundation
import Testing
@testable import Kira

struct AmountParserTests {
    /// input, expected amount, expected currency, currency explicit?
    typealias Case = (input: String, amount: String, currency: String, explicit: Bool)

    private func check(_ item: Case, sourceLocation: SourceLocation = #_sourceLocation) {
        let parsed = AmountParser.parse(item.input)
        #expect(parsed?.amount == Decimal(string: item.amount), "amount of \(item.input)", sourceLocation: sourceLocation)
        #expect(parsed?.currencyCode == item.currency, "currency of \(item.input)", sourceLocation: sourceLocation)
        #expect(parsed?.currencyWasExplicit == item.explicit, "explicitness of \(item.input)", sourceLocation: sourceLocation)
    }

    // MARK: The formats named in the brief

    @Test(arguments: [
        ("S$12.50", "12.50", "SGD", true),
        ("$12.50", "12.50", "SGD", false),
        ("SGD 12.50", "12.50", "SGD", true),
        ("12,50", "12.50", "SGD", false),
        ("US$12.50", "12.50", "USD", true),
    ] as [Case])
    func briefFormats(_ item: Case) { check(item) }

    // MARK: Plain numbers

    @Test(arguments: [
        ("12.50", "12.50", "SGD", false),
        ("12.5", "12.5", "SGD", false),
        ("12", "12", "SGD", false),
        ("0.05", "0.05", "SGD", false),
        (".50", "0.50", "SGD", false),
        ("$.50", "0.50", "SGD", false),
        ("12.", "12", "SGD", false),
        ("007", "7", "SGD", false),
        ("1234567.89", "1234567.89", "SGD", false),
        ("  12.50  ", "12.50", "SGD", false),
        ("12.50\n", "12.50", "SGD", false),
    ] as [Case])
    func plainNumbers(_ item: Case) { check(item) }

    // MARK: Singapore dollar spellings

    @Test(arguments: [
        ("S$ 12.50", "12.50", "SGD", true),
        ("SG$12.50", "12.50", "SGD", true),
        ("SGD12.50", "12.50", "SGD", true),
        ("sgd 12.50", "12.50", "SGD", true),
        ("12.50 SGD", "12.50", "SGD", true),
        ("12.50SGD", "12.50", "SGD", true),
        ("SGD $12.50", "12.50", "SGD", true),
        ("SGD$12.50", "12.50", "SGD", true),
        ("$12.50 SGD", "12.50", "SGD", true),
        ("SGD: 12.50", "12.50", "SGD", true),
        ("12.50 $", "12.50", "SGD", false),
        ("$ 12.50", "12.50", "SGD", false),
    ] as [Case])
    func singaporeDollars(_ item: Case) { check(item) }

    // MARK: Foreign currencies

    @Test(arguments: [
        ("USD 19.99", "19.99", "USD", true),
        ("US$1,234.56", "1234.56", "USD", true),
        ("$19.99 USD", "19.99", "USD", true),
        ("€12,50", "12.50", "EUR", true),
        ("12,50 €", "12.50", "EUR", true),
        ("1.234,56 €", "1234.56", "EUR", true),
        ("EUR 9", "9", "EUR", true),
        ("£3.20", "3.20", "GBP", true),
        ("¥1,200", "1200", "JPY", true),
        ("JP¥1,200", "1200", "JPY", true),
        ("JPY 1200", "1200", "JPY", true),
        ("CN¥88.00", "88.00", "CNY", true),
        ("RM 15.00", "15.00", "MYR", true),
        ("RM15", "15", "MYR", true),
        ("MYR 15.00", "15.00", "MYR", true),
        ("Rp 25.000", "25.000", "IDR", true),
        ("IDR 25,000", "25000", "IDR", true),
        ("HK$88", "88", "HKD", true),
        ("NT$100", "100", "TWD", true),
        ("A$5.00", "5.00", "AUD", true),
        ("AUD 5.00", "5.00", "AUD", true),
        ("฿120", "120", "THB", true),
        ("THB 120.00", "120.00", "THB", true),
        ("₩15,000", "15000", "KRW", true),
        ("₹499", "499", "INR", true),
        ("₫50,000", "50000", "VND", true),
        ("₱250.75", "250.75", "PHP", true),
        ("CHF 8.50", "8.50", "CHF", true),
        ("KWD 1.234", "1.234", "KWD", true),
    ] as [Case])
    func foreignCurrencies(_ item: Case) { check(item) }

    // MARK: Grouping and decimal conventions

    @Test(arguments: [
        ("1,234.56", "1234.56", "SGD", false),
        ("1.234,56", "1234.56", "SGD", false),
        ("1,234,567.89", "1234567.89", "SGD", false),
        ("1.234.567,89", "1234567.89", "SGD", false),
        ("1,234", "1234", "SGD", false),
        ("12,345", "12345", "SGD", false),
        ("1,234,567", "1234567", "SGD", false),
        ("1.234.567", "1234567", "SGD", false),
        ("12,5", "12.5", "SGD", false),
        ("0,50", "0.50", "SGD", false),
        ("0,500", "0.500", "SGD", false),
        ("1234,5", "1234.5", "SGD", false),
        ("1 234,50", "1234.50", "SGD", false),
        ("1 234.50", "1234.50", "SGD", false),
        ("1\u{00A0}234,50", "1234.50", "SGD", false),
        ("1\u{202F}234,50 €", "1234.50", "EUR", true),
        ("1'234.50", "1234.50", "SGD", false),
        ("CHF 1’234.50", "1234.50", "CHF", true),
        ("1.234", "1.234", "SGD", false),
    ] as [Case])
    func separators(_ item: Case) { check(item) }

    // MARK: Signs

    @Test(arguments: [
        ("-12.50", "-12.50", "SGD", false),
        ("-$12.50", "-12.50", "SGD", false),
        ("$-12.50", "-12.50", "SGD", false),
        ("−S$12.50", "-12.50", "SGD", true),
        ("(12.50)", "-12.50", "SGD", false),
        ("($12.50)", "-12.50", "SGD", false),
        ("+12.50", "12.50", "SGD", false),
        ("12.50-", "-12.50", "SGD", false),
    ] as [Case])
    func signs(_ item: Case) { check(item) }

    // MARK: Other digit sets and zero

    @Test(arguments: [
        ("１２.５０", "12.50", "SGD", false),
        ("￥１２００", "1200", "JPY", true),
        ("١٢٫٥٠", "12.50", "SGD", false),
        ("0", "0", "SGD", false),
        ("0.0", "0", "SGD", false),
        ("$0.00", "0", "SGD", false),
    ] as [Case])
    func unusualDigits(_ item: Case) { check(item) }

    // MARK: Things that are not an amount

    @Test(arguments: [
        "", " ", "\n", "abc", "$", "S$", "SGD", "-", ".", "N/A", "free",
        "twelve dollars",
        "12.50 abc",          // unknown word
        "about 12",           // unknown word
        "XYZ 12.50",          // not a currency code
        "USD 12.50 SGD",      // two different currencies
        "S$12.50 USD",
        "12.50 13.75",        // two numbers
        "12 50",              // a space is not a decimal separator
        "1,23,456",           // bad grouping
        "12,34.56",
        "1.2.3",
        "1..2",
        "12.50.",             // tolerated? see below: handled separately
        "1,2,3",
        "12:50",
        "12/50",
        "1e5",
    ].filter { $0 != "12.50." })
    func rejects(_ input: String) {
        #expect(AmountParser.parse(input) == nil, "\"\(input)\" should not parse")
    }

    @Test func nilInputIsNotAnAmount() {
        #expect(AmountParser.parse(nil) == nil)
    }

    @Test func toleratesTrailingFullStop() {
        #expect(AmountParser.parse("12.50.")?.amount == Decimal(string: "12.50"))
        #expect(AmountParser.parse("Total: SGD 12.50")?.amount == nil, "labels are not part of an amount")
    }

    // MARK: Behaviour

    @Test func bareDollarFollowsTheHomeCurrency() {
        let parsed = AmountParser.parse("$10", homeCurrency: "AUD")
        #expect(parsed?.currencyCode == "AUD")
        #expect(parsed?.currencyWasExplicit == false)
        #expect(AmountParser.parse("10", homeCurrency: "MYR")?.currencyCode == "MYR")
        #expect(AmountParser.parse("S$10", homeCurrency: "AUD")?.currencyCode == "SGD")
    }

    /// Values that binary floating point cannot represent must come out exact.
    @Test func resultsAreExactDecimals() {
        let a = AmountParser.parse("0.10")!.amount
        let b = AmountParser.parse("0.20")!.amount
        #expect(a + b == Decimal(string: "0.30"))
        #expect(AmountParser.parse("S$1,234,567.89")!.amount * 100 == 123_456_789)
        #expect(AmountParser.parse("4.35")!.amount * 100 == 435)
    }

    @Test func keepsTrailingZerosEquivalent() {
        #expect(AmountParser.parse("12.50")?.amount == AmountParser.parse("12.5")?.amount)
    }
}
