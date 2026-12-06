# Changelog

User-visible changes to Kira. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Tap the tab you're on to go back to the list, or to scroll to the top.
- Settings → Appearance: System, Light or Dark, for Kira alone.
- Split Bill on any expense: split evenly or by amount per person, then mark each friend as paid in cash or link the PayNow or PayLah! payment they sent you. Lists show how much is still owed.
- Logs PayNow and PayLah! transfers, and Apple Pay checkouts online and in apps, from their notifications (iOS 27). Set it up in Settings → Payment Notifications.
- Money received, such as a friend paying you back by PayNow or PayLah!, is logged with a green "+" amount. It is never counted as spending.
- A PayLah! transfer you send is logged as a reminder waiting in Review for its amount, because PayLah! only emails these and the email's notification doesn't show the amount.
- The CSV export has a Type column: Spent or Received.
- PayNow and PayLah! payments ask what they were for: from Kira's notification, from Home (one at a time), or the payment's own screen.
- Entries without a category show the payee's initials ("TA") or the merchant's first letter instead of a question mark.
- Home's month comparison names the category behind a rise ("Mostly Food & Drink, up $95.93").
- An entry without an amount shows an Add Amount button where the amount would be, and tapping an amount opens the editor.
- Home Screen widget ("This Month") in small and medium sizes, plus Lock Screen versions, showing spending so far this month.
- Live Activity for each captured payment: Kira's own card in the Dynamic Island and on the Lock Screen. Can be switched off in Settings.
- Kira's own card when a "payment logged" notification is expanded.

### Changed

- New app icon: a chrome K on black, with dark and tinted versions for iOS's Home Screen styles. Home shows the "Kira" wordmark at the top left in place of the title.
- The amount in Add Expense is typed on the iPhone's own number pad instead of a large keypad that took half the screen. Add Expense sits just above the keyboard.

- Home shows one "things to check" card instead of a banner each for Review and transfers. It goes through Review, then the transfers, and says "All caught up" when done.
- Every entry in Review explains in a sentence why it's there. What the capture delivered word for word is folded under "What Kira received".
- Review's labels all say what to do: "Add the amount", "Add where you paid", "Check the amount".
- Spending more than last month is shown in grey instead of orange; less is still green.
- "Private by design" moved from the top of Settings to the bottom.
- "Uncategorised" is spelled the British way throughout, like the rest of Kira.

- "By Card" on Home is now "Paid With", and Settings → Cards is "Cards & Accounts", since bank accounts and PayLah! appear there too.
- Two equal Apple Pay payments a few seconds or a minute apart are no longer merged into one.

- The setup guide follows the Shortcuts app in iOS 27 and shows real screenshots of each screen, with the control to tap outlined. Filling in the action's three fields is shown one tap at a time.

### Fixed

- The "payment logged" confirmation now appears as a banner at the top of the screen instead of going silently to Notification Center.
- Apple Pay payments are logged again when the phone is locked. Since the Live Activity was added, the Wallet automation could stop before reaching Kira, so the payment was never logged and no notification appeared.
- Kira no longer crashes after you add an expense in a category that isn't on the "By Category" chart yet. The expense was always saved.

## [1.0.0]

First version. Not yet released.

### Added

- Automatic logging of Apple Pay payments through a Shortcuts Wallet automation, including when Kira is closed.
- Amount parsing for Singapore dollars and foreign currencies; payments Kira can't fully read are kept for review rather than dropped.
- Merchant name clean-up, automatic categories, and rules learned from your corrections.
- Home: this month's total, comparison with last month, spending by category and by card.
- Transactions: search, filters, and manual add and edit.
- Review queue for payments that need attention.
- Setup guide with a live check that the first payment arrives.
- Settings: categories, merchant rules, cards, confirmation notifications, CSV export and erase all data.
- "Add Expense" action for Siri and Shortcuts.
