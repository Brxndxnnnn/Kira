import Foundation

/// Turns a merchant string as a card network reports it ("TOAST BOX 0123
/// SINGAPORE SG") into something pleasant to read ("Toast Box"). The raw value
/// is always stored alongside, so this can afford to be opinionated.
nonisolated enum MerchantCleaner {
    static func clean(_ raw: String?) -> String {
        guard let raw else { return "" }
        var text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return "" }

        text = stripRailPrefix(text)
        text = stripProcessorPrefix(text)
        let tokens = stripTrailingNoise(text.split(separator: " ").map(String.init))
        let joined = tokens.joined(separator: " ")
        if let alias = aliases[joined.uppercased()] { return alias }

        // Only re-case shouty or all-lowercase names; mixed case is assumed deliberate.
        let letters = joined.filter(\.isLetter)
        let needsRecasing = !letters.isEmpty && (letters.allSatisfy(\.isUppercase) || letters.allSatisfy(\.isLowercase))
        guard needsRecasing else { return joined }
        return tokens.enumerated()
            .map { titleCase($0.element, isFirst: $0.offset == 0) }
            .joined(separator: " ")
    }

    // MARK: Prefixes

    /// How the money moved, which banks put before the merchant: "NETSQR 8821 KOPITIAM",
    /// "PAYNOW-OUT TAN WEI MING". Longest first, so "NETS POS" wins over "NETS".
    private static let railPrefixes: [String] = [
        "PAYNOW-OUT", "PAYNOW-IN", "PAYNOW TRANSFER", "PAYNOW UEN", "PAYNOW QR", "NETS POS", "NETSQR", "NETS QR",
        "FAST TRF TO", "GIRO COLLECTION", "GIRO", "POS PURCHASE", "VISA DEBIT PURCHASE", "CARD PAYMENT TO",
        "ATM CASH WITHDRAWAL", "INWARD PAYNOW", "OUTWARD PAYNOW", "ADVICE FAST PAYMENT", "POINT-OF-SALE TRANSACTION",
    ].sorted { $0.count > $1.count }

    /// Short forms banks print for well-known merchants.
    private static let aliases: [String: String] = [
        "NTUC FP": "NTUC FairPrice", "NTUC FAIRPRICE": "NTUC FairPrice", "FP XTRA": "FairPrice Xtra",
    ]

    private static func stripRailPrefix(_ text: String) -> String {
        let upper = text.uppercased()
        guard let rail = railPrefixes.first(where: { upper.hasPrefix($0 + " ") }) else { return text }
        var tokens = text.dropFirst(rail.count + 1).split(separator: " ").map(String.init)
        // The terminal or outlet number that follows: "NETSQR 8821 KOPITIAM".
        while tokens.count > 1, let first = tokens.first, first.allSatisfy(\.isNumber) { tokens.removeFirst() }
        return tokens.isEmpty ? text : tokens.joined(separator: " ")
    }

    /// Payment processors that put their own tag before the real merchant: "SQ *BLUE BOTTLE".
    private static let processors: Set<String> = [
        "SQ", "TST", "SP", "PP", "PAYPAL", "SMP", "IPY", "2C2P", "NETS", "FAVE", "ATOME",
        "STRIPE", "SUMUP", "IZ", "ZTL", "DNH", "PAY", "WWW",
    ]

    private static func stripProcessorPrefix(_ text: String) -> String {
        guard let star = text.firstIndex(of: "*") else { return text }
        let left = text[..<star].trimmingCharacters(in: .whitespaces)
        let right = text[text.index(after: star)...]
            .replacingOccurrences(of: "*", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if left.isEmpty { return right.isEmpty ? text : right }
        if right.isEmpty { return left }
        // "SQ *CAFE" keeps the right side; "GRAB*A-12345" keeps the brand on the left.
        return processors.contains(left.uppercased()) ? right : left
    }

    // MARK: Trailing noise

    private static let locationSuffixes: Set<String> = ["SG", "SGP", "SINGAPORE", "S'PORE", "SPORE"]
    private static let companySuffixes: Set<String> = ["PTE", "LTD", "LLP", "LIMITED", "PL"]
    /// Left behind once a reference or card number is dropped: "REF 88213", "CARD 1234".
    private static let referenceWords: Set<String> = ["REF", "REF:", "CARD", "TRF", "TXN"]

    /// Drops location tags, company suffixes and store/reference codes from the end,
    /// always leaving at least one word. A reference word ("CARD", "TRF") goes
    /// only when it came right before a code just removed, so "HALLMARK CARD"
    /// stays whole while "CARD 1234" goes.
    private static func stripTrailingNoise(_ input: [String]) -> [String] {
        var tokens = input
        var removedCode = false
        while tokens.count > 1, let last = tokens.last {
            let bare = last.uppercased().trimmingCharacters(in: CharacterSet(charactersIn: ".,-"))
            if isCode(last) {
                tokens.removeLast()
                removedCode = true
            } else if bare.isEmpty || locationSuffixes.contains(bare) || companySuffixes.contains(bare)
                        || (removedCode && referenceWords.contains(bare)) {
                tokens.removeLast()
            } else {
                break
            }
        }
        return tokens
    }

    /// Store numbers ("0123", "#04-12") and reference codes ("A-12345XY").
    private static func isCode(_ token: String) -> Bool {
        if token.hasPrefix("#") { return true }
        let digits = token.filter(\.isNumber).count
        let letters = token.filter(\.isLetter).count
        if letters == 0 { return digits >= 2 }
        return digits >= 3
    }

    // MARK: Casing

    /// Words that stay uppercase even though they contain vowels.
    private static let acronyms: Set<String> = [
        "NTUC", "OCBC", "UOB", "POSB", "IKEA", "NUS", "SIA", "AXS", "ION", "USA", "UK", "ATM", "EZ", "SAFRA", "HSBC", "AIA", "KOI",
    ]
    private static let smallWords: Set<String> = ["and", "of", "the", "at", "by", "for", "in", "on", "to", "@"]
    /// Brands whose own capitalisation plain title-casing would get wrong.
    private static let brands: [String: String] = [
        "mcdonald's": "McDonald's", "mcdonalds": "McDonald's", "fairprice": "FairPrice",
        "7-eleven": "7-Eleven", "foodpanda": "foodpanda", "grabfood": "GrabFood", "grabpay": "GrabPay",
        "simplygo": "SimplyGo", "ez-link": "EZ-Link", "redmart": "RedMart", "airasia": "AirAsia",
        "shopback": "ShopBack", "youtube": "YouTube", "iherb": "iHerb", "liho": "LiHO",
        "paypal": "PayPal", "starhub": "StarHub", "h&m": "H&M", "bus/mrt": "Bus/MRT",
    ]

    private static func titleCase(_ token: String, isFirst: Bool) -> String {
        let lower = token.lowercased()
        if let brand = brands[lower] { return brand }
        if !isFirst, smallWords.contains(lower) { return lower }
        // Web addresses read best lowercase with a leading capital: "Apple.com/bill".
        if lower.contains("."), lower.contains(where: \.isLetter), !lower.hasSuffix(".") {
            return lower.prefix(1).uppercased() + lower.dropFirst()
        }
        // Capitalise each part of hyphenated or slashed words separately.
        var result = ""
        var part = ""
        for character in token {
            if character == "-" || character == "/" {
                result += titleCasePart(part) + String(character)
                part = ""
            } else {
                part.append(character)
            }
        }
        return result + titleCasePart(part)
    }

    private static func titleCasePart(_ part: String) -> String {
        let upper = part.uppercased()
        let letters = upper.filter(\.isLetter)
        guard !letters.isEmpty else { return part }
        // Short all-consonant words are almost always initialisms: KFC, DBS, NTUC, SMRT.
        let isInitialism = letters.count <= 4 && letters.count == upper.count && !letters.contains(where: { "AEIOU".contains($0) })
        if acronyms.contains(upper) || isInitialism { return upper }
        let lower = part.lowercased()
        guard let firstLetter = lower.firstIndex(where: \.isLetter) else { return lower }
        return lower[..<firstLetter] + lower[firstLetter...].prefix(1).uppercased() + lower[firstLetter...].dropFirst()
    }
}
