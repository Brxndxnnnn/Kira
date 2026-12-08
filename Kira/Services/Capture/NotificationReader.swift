import Foundation

/// A notification as the Shortcuts "Notification" automation hands it over:
/// the app it came from and its three lines of text, all optional because a
/// field the user left unmapped simply arrives empty.
nonisolated struct PaymentNotification: Equatable, Sendable {
    var app: String?
    var title: String?
    var subtitle: String?
    var body: String?

    /// Every non-empty line, in display order.
    var lines: [String] {
        [title, subtitle, body].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// All the text on one line, which is how the readers below search it.
    var text: String { lines.joined(separator: " ") }

    /// What arrived, verbatim, for the entry's `rawInput`.
    var rawInput: String {
        func show(_ value: String?) -> String { value.map { "\"\($0)\"" } ?? "<none>" }
        return "app=\(show(app)) | title=\(show(title)) | subtitle=\(show(subtitle)) | body=\(show(body))"
    }
}

/// A transfer or payment read from a notification.
nonisolated struct NotificationPayment: Equatable, Sendable {
    var amount: Decimal
    var currencyCode: String
    /// Who was paid, or who sent the money.
    var counterparty: String
    /// Where the money left from or arrived in, e.g. "DBS A/C 1234" or "PayLah!".
    var account: String?
    var service: String
    /// When the bank says it happened, if the text carries a time.
    var date: Date?
}

/// What Kira makes of one notification.
nonisolated enum NotificationReading: Equatable, Sendable {
    /// Money out, with everything Kira needs.
    case spent(NotificationPayment)
    /// Money in.
    case received(NotificationPayment)
    /// A transfer went out but the notification doesn't show the amount (the
    /// PayLah! email is cut off before it). Logged for the user to complete.
    case transferWithoutAmount(service: String, account: String?)
    /// A card payment from Wallet, as text for the pipeline to parse. Wallet's
    /// wording isn't confirmed yet, so whatever can't be read lands in review with
    /// the text intact rather than being lost.
    case cardPayment(merchant: String?, amount: String?, card: String?)
    /// Not a payment (a chat, a promotion, a one-time code) or a payment another
    /// notification already covers. Nothing is saved.
    case ignored
}

/// Reads payment notifications from the apps Singapore banking actually uses.
///
/// Each reader matches wording seen in real notifications (the samples are in
/// NotificationReaderTests). Anything else is ignored rather than guessed at,
/// except Wallet, whose every notification is about a payment.
///
/// Which app sent it is only a hint: the user may not have mapped App, so the
/// bank readers match on the text alone.
nonisolated enum NotificationReader {
    static func read(_ notification: PaymentNotification, now: Date = .now) -> NotificationReading {
        let text = notification.text
        guard !text.isEmpty else { return .ignored }

        let origin = origin(of: notification)

        // App notifications. Never applied to email, so a bank email quoting the
        // same sentence can't log the payment a second time.
        if origin != .mail {
            if let payment = digibankPayNowSent(text, now: now) { return .spent(payment) }
            if let payment = digibankNETSScanAndPay(text, now: now) { return .spent(payment) }
            if let payment = digibankReceived(text, now: now) { return .received(payment) }
            if let payment = notification.lines.lazy.compactMap(payLahReceived).first { return .received(payment) }
        }
        // Email, as the mail app's notification shows it.
        if origin != .app {
            if let reading = payLahEmail(text, now: now) { return reading }
            if isDBSEmailCoveredElsewhere(text) { return .ignored }
        }
        if isFromWallet(notification) { return wallet(notification) }
        return .ignored
    }

    enum Origin: Equatable { case app, mail, unknown }

    /// Where a notification came from: a mail app, any other app, or unknown when
    /// App wasn't mapped and nothing in the text gives it away.
    static func origin(of notification: PaymentNotification) -> Origin {
        let mailApps = ["gmail", "mail", "outlook", "yahoo", "spark", "proton"]
        if let app = notification.app?.lowercased().trimmingCharacters(in: .whitespaces), !app.isEmpty {
            return mailApps.contains { app.contains($0) } ? .mail : .app
        }
        // Mail notifications put the sender first: "ibanking.alert@dbs.com".
        if notification.title?.contains("@") == true { return .mail }
        return .unknown
    }

    // MARK: DBS digibank

    /// "Fr DBS: Successful PayNow: S$1.00 from A/C ending 1234 to TAN AH KOW (MOBILE ending 5678), 06 Dec 16:57 SGT. If unauthorised, call DBS hotline."
    ///
    /// The payee's name can contain commas ("TAN, AH KOW"), so it runs up to the
    /// bracketed proxy or the date, whichever comes first.
    private static func digibankPayNowSent(_ text: String, now: Date) -> NotificationPayment? {
        // PayNow only. Other "Successful …" notifications include moving money
        // between your own accounts (a PayLah! top-up), which isn't spending.
        let pattern = #"Successful (PayNow):\s*"# + amountPattern
            + #"\s+from\s+(.+?)\s+to\s+(.+?)(?:\s*\([^)]*\))?,\s*"# + datePattern
        guard let match = firstMatch(pattern, in: text),
              let amount = decimal(match[3]) else { return nil }
        return NotificationPayment(
            amount: amount,
            currencyCode: currency(match[2]),
            counterparty: personName(match[5]),
            account: dbsAccount(match[4]),
            service: serviceName(match[1]),
            date: bankDate(match[6], now: now)
        )
    }

    /// "Your NETS Scan & Pay transaction of S$8.80 from A/C ending 1234 to KOPI CORNER
    /// on 08 Dec 12:49 SGT was successful. If unauthorised, call …"
    ///
    /// A NETS QR code scanned in digibank: the payee is a shop, so its name is kept
    /// as the bank wrote it for the merchant cleaner, not turned into a person's name.
    private static func digibankNETSScanAndPay(_ text: String, now: Date) -> NotificationPayment? {
        let pattern = #"NETS\s+Scan\s*&\s*Pay\s+transaction\s+of\s+"# + amountPattern
            + #"\s+from\s+(.+?)\s+to\s+(.+?)\s+on\s+"# + datePattern
        guard let match = firstMatch(pattern, in: text),
              let amount = decimal(match[2]) else { return nil }
        return NotificationPayment(
            amount: amount,
            currencyCode: currency(match[1]),
            counterparty: match[4].trimmingCharacters(in: .whitespaces),
            account: dbsAccount(match[3]),
            service: "NETS",
            date: bankDate(match[5], now: now)
        )
    }

    /// "You received SGD 1.00 from TAN AH KOW to your A/C ending 1234 on 06 Dec 16:57 SGT. Didn't expect this? …"
    private static func digibankReceived(_ text: String, now: Date) -> NotificationPayment? {
        let pattern = #"You received\s+"# + amountPattern + #"\s+from\s+(.+?)\s+to your\s+(.+?)\s+on\s+"# + datePattern
        guard let match = firstMatch(pattern, in: text),
              let amount = decimal(match[2]) else { return nil }
        return NotificationPayment(
            amount: amount,
            currencyCode: currency(match[1]),
            counterparty: personName(match[3]),
            account: dbsAccount(match[4]),
            service: "PayNow",
            date: bankDate(match[5], now: now)
        )
    }

    // MARK: DBS PayLah!

    /// "tan ah kow has sent you S$1.00." Matched line by line, so the name can't
    /// swallow a title above it.
    private static func payLahReceived(_ line: String) -> NotificationPayment? {
        let pattern = #"^(.+?)\s+has sent you\s+"# + amountPattern
        guard let match = firstMatch(pattern, in: line),
              let amount = decimal(match[3]) else { return nil }
        return NotificationPayment(
            amount: amount,
            currencyCode: currency(match[2]),
            counterparty: personName(match[1]),
            account: "PayLah!",
            service: "PayLah!",
            date: nil
        )
    }

    /// The email PayLah! sends for money sent, as the mail app's notification shows it.
    /// PayLah! has no push notification for this, so the email is the only signal.
    /// A transfer to a friend is a "PayLah! Transfer"; paying a shop by QR code is a
    /// "PayLah! Scan & Pay Transfer", whose payee is the shop, with no mobile number.
    ///
    /// The notification shows only the start of the email, which usually stops
    /// before the amount. The amount is used only when it is visibly complete
    /// (two decimals followed by more text); "SGD1." is a number cut in half.
    private static func payLahEmail(_ text: String, now: Date) -> NotificationReading? {
        guard firstMatch(#"PayLah!\s+(?:Scan\s*&\s*Pay\s+)?Transfer"#, in: text) != nil,
              text.range(of: "refer to your", options: .caseInsensitive) != nil else { return nil }

        let amountPattern = #"Amount:\s*(SGD|S\$)\s?(\d[\d,]*\.\d{2})(?=\s)"#
        guard let amount = firstMatch(amountPattern, in: text), let value = decimal(amount[2]) else {
            return .transferWithoutAmount(service: "PayLah!", account: "PayLah!")
        }
        // The payee runs up to a friend's "(Mobile ending …)" or, for a shop, the next sentence.
        let payee = firstMatch(#"To:\s*(.+?)\s*(?:\(|To view|$)"#, in: text).map { personName($0[1]) } ?? ""
        let date = firstMatch(#"Date & Time:\s*"# + datePattern, in: text).flatMap { bankDate($0[1], now: now) }
        return .spent(NotificationPayment(
            amount: value, currencyCode: "SGD", counterparty: payee, account: "PayLah!", service: "PayLah!", date: date
        ))
    }

    /// DBS emails whose payment the digibank app already announced in full. Logging
    /// them too would only add duplicates with amounts cut off mid-number.
    private static func isDBSEmailCoveredElsewhere(_ text: String) -> Bool {
        let markers = ["refer to your PAYNOW", "You've received a transfer", "You have received SGD"]
        return markers.contains { text.range(of: $0, options: .caseInsensitive) != nil }
    }

    // MARK: Wallet

    private static func isFromWallet(_ notification: PaymentNotification) -> Bool {
        if let app = notification.app?.lowercased() { return app.contains("wallet") }
        // App wasn't mapped: a notification with a line that is nothing but an amount
        // is Wallet's style; the bank apps write whole sentences.
        return notification.lines.contains { AmountParser.parse($0) != nil && $0.count <= 20 }
    }

    /// Wallet's wording isn't confirmed yet. Guides for the same trigger show the
    /// card as the title, the merchant as the subtitle and the amount as the body,
    /// so that is tried first; the pipeline files anything incomplete for review.
    private static func wallet(_ notification: PaymentNotification) -> NotificationReading {
        let lines = [notification.title, notification.subtitle, notification.body].map {
            $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        }
        let (title, subtitle, body) = (lines[0], lines[1], lines[2])
        if let body, AmountParser.parse(body) != nil {
            return .cardPayment(merchant: subtitle ?? title, amount: body, card: subtitle == nil ? nil : title)
        }
        // "S$12.50 at Toast Box" style.
        if let body, let match = firstMatch(#"((?:S\$|SGD|US\$|\$)\s?\d[\d,]*(?:\.\d+)?)\s+(?:at|to|with)\s+(.+?)\.?$"#, in: body) {
            return .cardPayment(merchant: match[2], amount: match[1], card: title)
        }
        return .cardPayment(merchant: subtitle ?? title, amount: body, card: nil)
    }

    // MARK: Pieces

    private static let amountPattern = #"(S\$|SGD)\s?(\d[\d,]*(?:\.\d{1,2})?)"#
    /// "06 Dec 16:57" or "06 Dec 2026 16:57".
    private static let datePattern = #"(\d{1,2} [A-Za-z]{3}(?: \d{4})? \d{1,2}:\d{2})"#

    /// Both spellings the banks use, "S$" and "SGD", are Singapore dollars.
    private static func currency(_ symbol: String) -> String { "SGD" }

    private static func decimal(_ text: String) -> Decimal? {
        let value = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX"))
        guard let value, value > 0 else { return nil }
        return value
    }

    private static func serviceName(_ raw: String) -> String {
        raw.caseInsensitiveCompare("PayNow") == .orderedSame ? "PayNow" : raw.trimmingCharacters(in: .whitespaces)
    }

    /// "A/C ending 1234" → "DBS A/C 1234".
    private static func dbsAccount(_ raw: String) -> String? {
        guard let digits = firstMatch(#"ending\s+(\d{3,})"#, in: raw)?[1] else { return nil }
        return "DBS A/C \(digits)"
    }

    /// Names arrive in capitals or lowercase ("TAN AH KOW", "tan ah kow"). Each
    /// word gets a leading capital; mixed case is left as the bank wrote it.
    static func personName(_ raw: String) -> String {
        let name = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,"))
        let letters = name.filter(\.isLetter)
        guard !letters.isEmpty, letters.allSatisfy(\.isUppercase) || letters.allSatisfy(\.isLowercase) else { return name }
        return name.split(separator: " ").map { word in
            word.lowercased().split(separator: "-", omittingEmptySubsequences: false)
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: "-")
        }.joined(separator: " ")
    }

    /// The bank's own timestamp, in Singapore time. Most omit the year, so it's the
    /// latest such date that isn't in the future. Nil when it can't be read or is
    /// implausibly far from now (a delayed or replayed notification keeps its arrival time).
    static func bankDate(_ raw: String, now: Date) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Singapore")!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone

        formatter.dateFormat = "d MMM yyyy H:mm"

        let parsed: Date?
        if raw.range(of: #" \d{4} "#, options: .regularExpression) != nil {
            parsed = formatter.date(from: raw)
        } else {
            let year = calendar.component(.year, from: now)
            let thisYear = formatter.date(from: raw.replacingOccurrences(
                of: #"^(\d{1,2} [A-Za-z]{3})"#, with: "$1 \(year)", options: .regularExpression))
            if let thisYear, thisYear > now.addingTimeInterval(86_400) {
                parsed = calendar.date(byAdding: .year, value: -1, to: thisYear)
            } else {
                parsed = thisYear
            }
        }
        guard let parsed, abs(parsed.timeIntervalSince(now)) <= 3 * 86_400 else { return nil }
        return parsed
    }

    /// Capture groups of the first match; index 0 is the whole match, missing groups are "".
    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }
}

private nonisolated extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
