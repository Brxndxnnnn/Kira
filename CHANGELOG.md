# Changelog

User-visible changes to Kira. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Paid in cash? The round camera button beside the tab bar scans a receipt and fills in a new payment from it: the shop, the total, the date and time printed, Cash as how it was paid, a category guessed from the shop, and the items in the note. Check it and tap Add Expense; nothing is saved until then. "Type It In Instead" opens a blank one.
- On a wide screen (an unfolded iPhone Duo, or an iPad), Home puts the month's calendar on the left, always open with larger rings, and everything else on the right, each side scrolling on its own. Tap a day on the left to see it on the right; the month arrows move both. Folded, Home is one column as before.
- Back up and restore. Settings → Back Up Data saves everything (payments, categories, cards, merchant rules and split bills) in one file to keep in Files or iCloud Drive. Restore from Backup brings it back on a new iPhone or after reinstalling, replacing what's there once you confirm. Kira has no account, so this is how your data moves with you.
- Scan a receipt to split a bill item by item. Kira reads it on the iPhone (camera or photo), shows what it read beside the photo to check, and keeps the reading whose items, tax and total add up. Then tap who had each item. An item with a quantity shows the price of one ("4 × $2.00"); shared, it's split evenly, or set who had how many ("You had 3, Person 2 had 1"), with any not claimed going to you. The photo is never saved.
- Spend rings on Home: a ring for each day fills against your usual day, coloured by category. Tap a day to see its spending and payments; open the month to see every day.
- After changing a payment's category, Kira offers to update past payments to the same merchant, and for a transfer to always put payments to that person in that category. Categories you picked yourself are never changed.
- NETS QR payments made in DBS digibank are logged from digibank's "NETS Scan & Pay" notification. They're saved as payments to the shop and categorised from its name, like an Apple Pay payment, instead of asking what they were for.
- PayLah! payments waiting for their amount are filled in one after another: each says when it was made ("PayLah! payment, 7 Dec at 2:16 pm"), has an Open PayLah! button to check History, and Save and Next opens the next one.
- One-tap setup on iOS 27: the guide adds Kira Auto Track, a ready-made shortcut that logs Apple Pay taps and reads payment notifications from Wallet, DBS digibank, DBS PayLah! and the Gmail, Mail and Outlook apps. Setup is five pages instead of eighteen: add the shortcut, open it, turn on its two switches, allow notifications, make a payment. Before iOS 27 the guide still builds the Apple Pay automation by hand.
- Kira's new Log Payment action takes both the notification's and the card tap's details, so one shortcut handles both. Log Apple Pay Transaction and Log Payment Notification still work for shortcuts made by hand.
- Settings → Payment Notifications has an Add Kira Auto Track button.
- In the setup guide, steps with several pictures show the next picture at the edge, arrows and a "Swipe to see all" hint, and Next unlocks once every picture has been seen.
- The guide's notification preview shows Kira's new app icon.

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

- Amounts with cents keep both digits when a payment is edited ("10.90", not "10.9").
- Check the Scan shows the items first, then the charges and total with "Matches the receipt" or what's missing, which updates as you change lines. Lines that aren't counted (subtotal, payments, promotions, receipt details) fold into one row, "3 other lines not counted", each with the reason it's left out, and open by themselves when the figures don't add up. Tap one to count it as an item. A name that starts with "Total", like "Total Recall DVD", is no longer taken for the total.
- Deleting a payment can be undone. A swipe in Transactions, Review or Delete on a payment's screen shows "Deleted … · Undo" for five seconds; Undo puts it back exactly, with its split and who has paid back.
- Kira's app identifier is now `sg.kiraapp.Kira`, signed by the Kira developer team. iOS treats it as a different app from earlier test builds: back up in Settings first, then delete the old app, install the new one and restore. Kira Auto Track needs adding again.
- Home is laid out around one card: this month's spending ("Spent this month"), a week of spend rings (each day's spending by category, against your usual day) and today's total. Tap a day to see that day, and the whole of Home follows it; tap the month to see every day's ring. Things to check comes straight after. Spending by category and by what paid (card, account, PayLah! or cash) is one card with a Category / Paid With switch, as ranked bars instead of a donut.
- Home's recent payments show the time for today and "Yesterday" for yesterday, without the card name, so the line isn't cut off.

- New Home Screen widget design: dark, with the silver Kira wordmark, the month's total and the biggest categories as ranked bars. The small widget shows the top two; the medium one shows the top three with each one's share of the month and the number of payments.
- The setup guide's test payment, and the "Last captured" status, also count a PayNow or PayLah! transfer, not only an Apple Pay tap.
- New app icon: "Kira" in silver script on black, matching the Home wordmark, with dark and tinted versions for iOS's Home Screen styles. Home shows the "Kira" wordmark at the top left in place of the title.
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

- Receipts: "Coffee 3 @ 1.20" is three at $1.20, not one "Coffee 3 @" for $1.20, and "@ 3.50 each" no longer leaves "@" in the name. A gap the reader puts inside a price ("$1 6.80") no longer turns it into $6.80. "*2", "✕2" and a bare "(2)" count as quantities. When nothing adds up, prices are read as line totals instead of whichever reading came closest, and a line printing both prices that disagree ("2 x 3.50  7.50") is flagged.
- Receipts: a line like "Total Tax (9% GST)" is read as the tax, not the bill's total, so the real Total line is no longer left out. A service charge printed above the subtotal is counted as part of it instead of making the items look short. A "1-for-1" item becomes two, to give each to a different person. An inch mark misread as accented letters ("12ịḷỏiPizza") reads as 12".
- When a receipt's total is different from what you paid (say a voucher covered part of the bill), Check the Scan and the split now say both amounts, and that the split shares out what you paid. Choosing Total or Subtotal for a line leaves out the line that had it before.
- After reinstalling Kira, or skipping the setup guide, notifications never arrived: Kira hadn't been allowed to send them, and nothing said so, so transfers waited silently for a category. Kira now asks as soon as you open it once a payment has been logged, Settings says when notifications are blocked with a button to fix it, and Home warns if they're turned off.
- Things to check (payments missing details, transfers to sort) is now at the top of Home instead of under the month, so it isn't missed.
- Paying a shop by scanning a PayLah! QR code is now logged. Its email says "Scan & Pay Transfer", which Kira didn't recognise, and names a shop rather than a person.
- Kira's notifications showed a blank icon on iPhones that had Kira installed before it had an app icon. The build number is raised with each icon change, so iOS picks up the new one.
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
