# Device tests

Things that cannot be verified in the Simulator and need a physical iPhone. Tick each one off and write down what you saw. Items are grouped by the milestone that introduced them.

**Before the first device run:** sign in to Xcode with the Kira team's Apple ID; the project is set up for its team and `sg.kiraapp.Kira`. See the README.

## Milestone 1 — foundation

Verified in the Simulator already: build, unit tests, and a visual check of Home, Transactions, detail, manual add and empty states in light and dark mode. The items below need hands and a real device.

### Storage

- [ ] App launches on device with your own App Group and no crash. In Xcode's console there must be **no** "App Group container unavailable" log line (that line means the entitlement is not applied and data is being stored in the app sandbox instead).
- [ ] Add an expense, force-quit, relaunch: it is still there.

### Manual add

- [ ] Keypad: type `12.50`, save. It appears at the top of Home's Recent list and under Today in Transactions, and the month total rises by exactly $12.50.
- [ ] Typing a third decimal digit or a second `.` is refused: the amount shakes and you feel an error haptic.
- [ ] Each key press gives a light haptic; holding delete repeats.
- [ ] Tapping the merchant or note field hides the keypad; Done brings it back.
- [ ] The sheet is comfortable on the smallest phone you own (nothing essential is cut off).

### Home

- [ ] The month total counts up when the screen first appears and when a new expense is added.
- [ ] The comparison pill reads sensibly against your real data, and doesn't appear when there's nothing to compare.
- [ ] The Today row shows today's spending; tapping it, or any day's ring, shows that day, and the whole of Home follows (Spending card, payments list).
- [ ] "‹ December", or tapping the same ring again, goes back to the month.
- [ ] The selected day is obvious at a glance: a teal disc inside its ring and its weekday in teal; the disc slides when you change days; the date on it is readable in light and dark mode.
- [ ] ‹ stops at the month (or day) of your oldest entry, › at today; with neither possible there are no arrows.
- [ ] The label opens the month: this week stays put and the other weeks fade in around it, and the cards below slide down with it rather than jumping. A day tapped there opens that day.
- [ ] Choosing a day, stepping with ‹ ›, and "‹ December" all animate smoothly, Home's sections included; with Reduce Motion on, nothing slides.
- [ ] Look at a past day, leave Kira for more than 5 minutes, come back: Home is on this month.
- [ ] Spending switches between Category and Paid With: the switch slides cleanly (no lag or wobble, also when scrolled to the bottom of Home), the rows change in place, and the bars add up with Other.
- [ ] The "needs review" banner (only shown when something needs review) opens Transactions filtered to those entries.

### Transactions

- [ ] Swipe left deletes with a haptic and shows "Deleted … · Undo" above the tab bar for five seconds; Undo brings the payment back with its category, card, note and split; swipe right opens the category picker and the row updates.
- [ ] Undo after deleting a split bill: the shares, who paid in cash and the linked paybacks are back. Undo after deleting a payback: the share it paid is marked paid again.
- [ ] Deleting in Review shows the Undo bar inside Review.
- [ ] Search finds by merchant, category, note and amount.
- [ ] Filter menu: category, card, needs-review; active filters show as removable chips.
- [ ] Tapping a row zooms into the detail screen and back (matched transition).
- [ ] Detail: change category, Edit (amount, merchant, date, note), Delete with confirmation, then the Undo bar on the list.

### Accessibility and appearance

- [ ] VoiceOver: every row, button and chart sector is announced meaningfully; the keypad keys read as digits, "Decimal point" and "Delete".
- [ ] Dynamic Type at the largest accessibility size: text is readable and nothing overlaps badly. (Not yet checked in the Simulator; expect issues to be fixed in the milestone 4 polish pass.)
- [ ] Reduce Motion on: no count-up, sweep or shake; state changes apply instantly.
- [ ] Dark mode looks right on an OLED screen.
- [ ] Haptics feel light and appropriate (the Simulator cannot play them).

## Milestone 2 — Apple Pay capture

Verified without a device: 104 unit tests (amount parsing, merchant clean-up, categorisation, duplicate guard, review fallback, journal), both intents present in the build's App Intents metadata, and the full capture path run in the Simulator against the real App Group store through the debug launch arguments.

**Not verified at all, because it is impossible off-device:** anything the Shortcuts app or Wallet does. The Transaction trigger cannot run in the Simulator, and Apple does not document what it passes. Everything in this section is untested until you do it.

### Set up

1. Install Kira on your iPhone and open it once.
2. Follow the in-app setup guide (see Milestone 3 below), which includes allowing notifications. The manual steps are listed here for reference.
3. Shortcuts app → All Shortcuts → **+** → **Edit** → **Automation** → under Apps, **Wallet** ("When Any Card is tapped"). Tap the arrow after "tapped": **Automation** on, **Notify** off.
4. Swipe up the actions panel → **Kira** → **Log Apple Pay Transaction**. For each field (Amount, Merchant, Card): tap it → **Select Variable** → **Transaction** → tap the inserted Transaction → choose **Amount**, **Merchant** or **Card or Pass**. Then open the action's options and turn off **Show When Run**, and tap back to save.

Things to note during set-up:

- [ ] The action appears when you search for "Kira" or "Log Apple Pay".
- [ ] Each of the three fields accepts the matching Transaction property. Write down the exact property names offered: ________
- [ ] Whether Shortcuts shows a permission prompt the first time it runs ("Allow … to run actions from Kira?"), and whether **Always Allow** sticks for later payments. A developer report says it may not persist in some configurations.

### What the trigger passes

After each test payment, open the expense in Kira and copy the **Raw input** card here exactly. This is the main thing milestone 2 could not verify: the parser is written to cope with every format we could think of, but the real ones are unknown.

| Case | Raw input shown in Kira (merchant / amount / card) | Logged correctly? | Notes |
| --- | --- | --- | --- |
| In-store tap (iPhone) | | | |
| Online Apple Pay purchase (app or Safari) | | | |
| Apple Watch payment | | | Does the iPhone automation fire at all for a Watch payment? |
| Foreign-currency payment | | | Is the amount in the foreign currency or in SGD? Is the currency shown? |
| Kira force-quit | | | |
| Phone locked | | | |
| Low Power Mode on | | | |
| Background App Refresh off (Settings → General) | | | |

Questions each row answers:

- [ ] Is Amount text with a symbol (`S$12.50`, `$12.50`), text with a code, or a bare number (`12.5`)?
- [ ] Is Merchant the cleaned Wallet name or the raw network string?
- [ ] Is Card the name shown in Wallet?
- [ ] Did Kira's cleaned merchant and chosen category look right? List any merchant that was cleaned badly or mis-categorised: ________

### Behaviour

- [ ] Kira never comes to the foreground when a payment is logged.
- [ ] The expense is in Kira within about a second of the payment (check the time on the notification against the payment).
- [ ] The confirmation notification appears quietly (no sound) and reads like "Toast Box — $12.50 · Food & Drink · Card name". Note whether the intent's own dialog ("Logged $12.50 at Toast Box") is shown anywhere when the automation runs immediately: ________
- [ ] With **Confirm Each Payment** off, no notification appears but the expense is still logged.
- [ ] One payment produces exactly one expense. If the automation ever fires twice, the second is suppressed (only one row) — or note that two rows appeared.
- [ ] Two genuinely separate identical payments more than a minute apart both appear.
- [ ] A declined payment: does the automation fire, and what does Kira record? (A developer report says the trigger fires for declined payments. Kira cannot tell a declined payment from a successful one.)
- [ ] An empty or zero capture (if it ever happens) shows up as "Needs review" with the raw input, not as nothing.
- [ ] A payment made before Kira has ever been opened after install is still logged.
- [ ] Change a captured expense's category (swipe right), then pay at the same merchant again: the new payment gets the corrected category.
- [ ] A new card used for the first time appears as its own row under "By Card".
- [ ] Reliability over a week of normal use: count payments made versus payments logged. Developers report the trigger itself sometimes times out before running any action; if payments are missing, note whether the automation shows as having run in Shortcuts.

### Add Expense (Siri and Shortcuts)

- [ ] "Add an expense in Kira" works with Siri; it asks for the amount and the merchant. Note how the amount/currency prompt behaves and whether it defaults to SGD: ________
- [ ] The **Add Expense** action in the Shortcuts app accepts an amount, merchant and optional category, and the category picker lists Kira's categories.
- [ ] Leaving the category empty auto-categorises a known merchant (try "Grab").
- [ ] It works with Kira closed and does not open the app.

## Milestone 3 — onboarding, setup guide, Verify, Review

Verified in the Simulator: 118 unit tests; screenshots of the first onboarding page, guide steps 1, 5, 7 and Verify (waiting and captured), Review in light and dark, the Home setup card and the Settings capture section. Verify was exercised by simulating a capture three seconds after the screen appeared. Not exercised: tapping through any of it, the notification permission step, and Open Shortcuts.

### The guide against the real Shortcuts app

The guide's screenshots were captured from Shortcuts in the iOS 27.2 Simulator. Walk through it on the phone with Shortcuts open and note every mismatch (label, order, a missing or extra screen), with your iOS version: ________

On iOS 27 (Kira Auto Track, five steps). Delete any Kira shortcut or automation made by hand first, or taps are logged twice:

- [ ] Step 1: **Add Kira Auto Track** opens the shortcut's iCloud page in Shortcuts; **Add Shortcut** adds it to All Shortcuts.
- [ ] Step 2: touch and hold → **Edit**, then **Edit** again, opens the editor; both triggers say "Automation is turned off".
- [ ] Step 3: each trigger's arrow shows an **Automation** (or **Enabled**) switch; with both on, a tap, a PayNow transfer and a PayLah! transfer are each logged once, and nothing empty appears in Review.
- [ ] Settings → Payment Notifications → **Add Kira Auto Track** opens the same page.

Before iOS 27 (the Apple Pay automation by hand):

- [ ] Steps 1–4: **+**, **Edit**, the **Automation** button and the **Wallet** trigger look and sit where the screenshots show.
- [ ] Step 5: the trigger's options show **Automation** (on) and **Notify** (off).
- [ ] Steps 6–7: Kira is in the app list and **Log Apple Pay Transaction** is under Capture.
- [ ] Step 8: on the phone, **Select Variable** appears just above the keyboard; the Transaction properties are Amount, Merchant and **Card or Pass**.
- [ ] Step 9: **Show When Run** is in the action's options, and turning it off stops Shortcuts' own banner after a payment.
- [ ] On a step with several pictures, Next stays greyed out with "See all N pictures to continue" until each picture has been swiped to; with VoiceOver on, Next is never locked.
- [ ] **Allow Notifications** shows the system prompt once; the page then shows "Confirmations are on".
- [ ] Leaving for Shortcuts and coming back returns to the same step, including after force-quitting Kira.

### Verify setup

- [ ] On the Verify step, make a real Apple Pay payment with Kira in the background: on return, "It works" appears with the payment and confetti, and you feel a success haptic.
- [ ] The same, with Kira force-quit while you pay.
- [ ] A PayNow transfer on the Verify step also shows "It works".
- [ ] If the payment arrives with details missing, the success page says so and that it's waiting in Review.
- [ ] "I'll Check Later" closes the guide; once a payment has arrived, Home's "Set up Apple Pay capture" card goes away and Settings shows "Last captured …".

### NETS QR in digibank

- [ ] Pay a shop's NETS QR code in DBS digibank: an entry appears with the shop's name, the amount, "DBS A/C" and the bank's time, already categorised if Kira knows the shop, and with no "What was it for?" question.

### PayLah! payments waiting for their amount

- [ ] Pay twice by PayLah! QR, then open Review → Add Amount on one: the sheet reads "Payment 1 of 2", says when it was made, and the keypad is open.
- [ ] **Open PayLah!** opens PayLah! (or its App Store page, with Open). Note which: ________
- [ ] **Save and Next** opens the second straight away; its button reads Save Changes. Cancel at any point ends the run.

### Onboarding and status

- [ ] A fresh install opens on the welcome pages; Skip goes straight to the app and they never reappear.
- [ ] "Set Up Apple Pay Capture" on the last page continues into the guide.
- [ ] Before any capture, Home shows the "Set up Apple Pay capture" card and Settings shows "Not set up yet". After one, the card goes and Settings shows "Last captured …", and the time advances.

### Review

- [ ] The Home banner and Settings → Review open the queue.
- [ ] **Confirm** shows a tick, the card slides away, with a success haptic.
- [ ] **Fix** / **Add Amount** opens the editor; saving removes the card from the queue.
- [ ] Delete removes the card with a haptic.
- [ ] After the last card, "All caught up" appears.
- [ ] VoiceOver reads each card's merchant, amount, issue and raw input, and the three actions.

## Milestone 4 — Settings, export, erase, polish

Verified in the Simulator: 141 unit tests (CSV format and escaping, export file contents, erase, category and rule management); screenshots of Settings, Categories, Merchant Rules (with rules, empty, dark), Cards, the export sheet, and Home, Transactions, Review, manual add, the setup guide, Categories and expense detail at an accessibility text size. The exported file was read back from the Simulator. Not exercised: any tapping (editing, reordering, deleting, the erase confirmation), the share sheet, haptics and VoiceOver.

### Categories, rules, cards

- [ ] Add a category with a name, colour and icon; it appears last, and in the category picker when editing an expense.
- [ ] A name that already exists (any capitalisation) can't be saved and the reason is shown.
- [ ] Edit a category's name, colour and icon; its expenses and Home's breakdown follow.
- [ ] Edit → drag to reorder; the picker order follows.
- [ ] Swipe to delete a category: the dialog states how many expenses and rules are affected, and afterwards those expenses show Uncategorized.
- [ ] Change an expense's category by hand, then check Merchant Rules: a rule for that merchant has appeared.
- [ ] Add a rule by hand (for a merchant you will pay next), pay there, and check the payment lands in that category.
- [ ] Edit and swipe-delete a rule.
- [ ] Cards lists each card you have paid with; give one a nickname and colour and check Home and Transactions show them.
- [ ] Delete a card: its payments remain without a card; paying with it again adds it back.

### Export

- [ ] Export as CSV → the sheet shows the right count → Share or Save opens the share sheet.
- [ ] Save to Files, then open in Numbers: columns line up, dates and amounts are read as dates and numbers, and merchants with commas or quotes stay in one cell.
- [ ] If you use Excel or Google Sheets, check the same there, including a non-English merchant name.
- [ ] A foreign currency payment shows its own currency code; a needs-review payment with no amount has a blank Amount.
- [ ] With no expenses, Export is disabled.

### Back up and restore

- [ ] Back Up Data → the sheet shows the payment count → Share or Save → Save to Files (On My iPhone or iCloud Drive).
- [ ] Restore from Backup → pick that file → the confirmation names the payment count, the dates and what it replaces → Replace with Backup → "Backup restored".
- [ ] After restoring: Home, Transactions, categories (icons and order), cards (nicknames), merchant rules and a split bill with a paid-back share all match the original.
- [ ] Moving to a build signed by another team: back up, delete Kira, install the new build, restore. The file must be outside Kira (Files), since deleting the app deletes Kira's own folder.
- [ ] Picking a CSV export or another JSON file says it isn't a Kira backup and changes nothing.
- [ ] With no payments, Back Up Data is disabled and Restore from Backup still works.

### Erase All Data

- [ ] The confirmation explains that it is permanent and that the Shortcuts automation is not removed.
- [ ] After erasing: onboarding appears; Home is empty and says "Not set up yet"; Transactions is empty; categories are back to the ten defaults; rules and cards are gone; Kira's notifications are gone from Notification Centre.
- [ ] Erase while an expense's detail screen is open on another tab: no crash.
- [ ] With the automation still in Shortcuts, pay once more: the payment is logged into the now-empty app (expected, and what the confirmation warned about).

### Polish and accessibility

- [ ] Settings → Display & Text Size → Larger Text at the maximum: walk Home, Transactions, an expense, manual add, Review, the setup guide and Settings. Nothing important is cut off, and everything can be reached by scrolling.
- [ ] Reduce Motion on: no count-up, sliding, bouncing or confetti; state still changes correctly.
- [ ] VoiceOver: swipe through Home, a day of Transactions, a Review card, the Categories list and the colour and icon pickers; everything has a sensible spoken label.
- [ ] Dark mode: every screen, including the editors and export sheet.
- [ ] Haptics feel light and appropriate: saving, deleting, selecting a colour or icon, erasing.

## Confirmation banner

- [ ] A new install that skipped the setup guide (or one restored from a backup): opening Kira after the first automatic payment asks for notifications once.
- [ ] With notifications turned off for Kira in the Settings app: Home shows "Notifications are off" at the top, and tapping it opens Kira's notification settings; Settings shows Turn On in Settings under Confirm Each Payment. Both disappear on coming back after turning them on.
- [ ] A PayNow to someone new: "Paid NAME · What was it for?" arrives, and Things to check at the top of Home says 1 transfer to sort.
- [ ] After an Apple Pay payment with the phone unlocked, Kira's confirmation appears as a banner at the top of the screen (merchant as the title; amount, category and card below).
- [ ] With the phone locked, the same confirmation appears on the Lock Screen.
- [ ] With "Show When Run" switched off on the Log Apple Pay Transaction action, Shortcuts shows no notification of its own, and Kira's banner still appears.

## Widget, Live Activity and notification card

Checked in the Simulator: the Live Activity's Dynamic Island and Lock Screen card when a capture arrives with Kira in front, and the small and medium widgets with data. Still to check on a real iPhone:

- [ ] After an Apple Pay payment with Kira closed, the Live Activity appears (this is the case the Simulator cannot run: started from the Shortcuts automation in the background).
- [ ] The first time, iOS asks "Allow Live Activities from Kira?" on the Lock Screen; choose Allow.
- [ ] The activity leaves the Dynamic Island after about 20 seconds and the Lock Screen after about 10 minutes.
- [ ] Long-press Kira's notification banner: Kira's own card appears (icon, merchant, amount, month total).
- [ ] The "This Month" widget updates within a few seconds of a payment, and after editing an expense and leaving the app.
- [ ] With Settings → Live Activity off, no activity appears.
- [ ] The widget needs a build signed with the App Group; with a Personal Team build it shows "Open Kira to start".
