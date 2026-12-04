# Device tests

Things that cannot be verified in the Simulator and need a physical iPhone. Tick each one off and write down what you saw. Items are grouped by the milestone that introduced them.

**Before the first device run:** set your team in Xcode (Kira target → Signing & Capabilities) and replace the placeholder bundle identifier `app.kira.Kira` and App Group `group.app.kira.Kira` with ones you own. See the README.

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
- [ ] The donut sweeps in. Touching a sector highlights it and shows its name, amount and share in the centre; tapping a legend row does the same and tapping it again clears it.
- [ ] The comparison pill reads sensibly against your real data.
- [ ] The "needs review" banner (only shown when something needs review) opens Transactions filtered to those entries.

### Transactions

- [ ] Swipe left deletes with a haptic; swipe right opens the category picker and the row updates.
- [ ] Search finds by merchant, category, note and amount.
- [ ] Filter menu: category, card, needs-review; active filters show as removable chips.
- [ ] Tapping a row zooms into the detail screen and back (matched transition).
- [ ] Detail: change category, Edit (amount, merchant, date, note), Delete with confirmation.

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
2. Settings tab → turn **Confirm Each Payment** off and on again, and allow notifications when asked. (Onboarding will ask for this in milestone 3.)
3. Shortcuts app → Automation → New Automation → **Transaction** (may be labelled **Wallet**) → select your cards → **Run Immediately** → Next → New Blank Automation → add action **Log Apple Pay Transaction** (search "Kira").
4. Tap each field of the action and choose **Shortcut Input**, then tap the inserted variable and pick the matching property: Merchant, Amount, Card (the card property may be called "Card or Pass").

Things to note during set-up:

- [ ] The action appears when you search for "Kira" or "Log Apple Pay".
- [ ] Each of the three fields accepts the Shortcut Input property. Write down the exact property names offered: ________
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
