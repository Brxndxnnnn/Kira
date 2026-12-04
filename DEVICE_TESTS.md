# Device tests

Things that cannot be verified in the Simulator and need a physical iPhone. Tick each one off and write down what you saw. Items are grouped by the milestone that introduced them.

**Before the first device run:** set your team in Xcode (Kira target → Signing & Capabilities) and replace the placeholder bundle identifier `app.kira.Kira` and App Group `group.app.kira.Kira` with ones you own. See the README.

## Milestone 1 — foundation

Verified in the Simulator already: build, 51 unit tests, and a visual check of Home, Transactions, detail, manual add and empty states in light and dark mode. The items below need hands and a real device.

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

## Milestone 2 onwards — Apple Pay capture

To be filled in when the capture intent exists. For every case below, record **exactly** what the Shortcuts Transaction trigger passed for Merchant, Amount and Card (Kira stores it verbatim as the expense's raw input).

| Case | Merchant received | Amount received | Card received | Logged correctly? | Notes |
| --- | --- | --- | --- | --- | --- |
| In-store tap (iPhone) | | | | | |
| Online Apple Pay purchase (app or Safari) | | | | | |
| Apple Watch payment | | | | | |
| Foreign-currency payment | | | | | |
| Kira force-quit | | | | | |
| Phone locked | | | | | |
| Low Power Mode on | | | | | |
| Background App Refresh off | | | | | |
