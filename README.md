# Kira

[![CI](https://github.com/Brxndxnnnn/Kira/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Brxndxnnnn/Kira/actions/workflows/ci.yml)

A native iOS expense tracker for Singapore that logs payments automatically through Shortcuts automations: Apple Pay taps, plus the payment notifications from Wallet, DBS digibank, DBS PayLah! and the mail app. Everything stays on the device: no accounts, no analytics, no network calls, no third-party dependencies.

## What it does

- **Logs payments by itself.** One shared shortcut, Kira Auto Track, sends Apple Pay taps and payment notifications to Kira: Apple Pay in shops, online and in apps; PayNow sent and received; NETS QR paid in digibank; PayLah! received; PayLah! sent and Scan & Pay (from PayLah!'s email). See [Capture](#capture).
- **Sorts them.** Merchant names are cleaned up and categorised from a built-in list of Singapore merchants and the rules the user's own corrections leave behind. Transfers to people ask what they were for.
- **Shows where the money goes.** Home has the month's total against last month, a spend ring for each day (its categories, against your usual day), and spending by category or by what paid; tap a day to see just that day. There are Home Screen and Lock Screen widgets and a Live Activity after each payment.
- **Splits bills.** Divide a payment evenly, by amount, or item by item from a scanned receipt, then track who has paid back.
- **Keeps it reviewable.** Anything Kira can't read in full waits in Review with the original text, rather than being dropped or guessed.

**Status:** version 1 is complete, and everything since is listed in [CHANGELOG.md](CHANGELOG.md). Capture runs on a real iPhone; the Simulator can't fire the Shortcuts triggers, so there it is exercised through a debug hook. What can only be checked on a device is tracked in [DEVICE_TESTS.md](DEVICE_TESTS.md).

## Requirements

- Xcode 26 or later (developed with Xcode 27.2), Swift 6 language mode
- iOS 18.0 minimum, iPhone only, portrait

## Build and test

```sh
xcodebuild -project Kira.xcodeproj -scheme Kira \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build

xcodebuild -project Kira.xcodeproj -scheme Kira \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

To run on a real iPhone, open the project in Xcode and sign in with the Apple ID of the Kira developer team (team `8NYV5KFPH3`), which owns the bundle identifier `sg.kiraapp.Kira` (plus `.Widgets` and `.NotificationContent`) and the App Group `group.sg.kiraapp.Kira`. These are final: the App Group name is also in `KiraShared.appGroupID` and both entitlements files, so change them together if ever needed. To build with another team, change the team and all four identifiers locally, and don't commit that.

Data doesn't carry over between builds signed by different teams: iOS treats them as different apps. Back up in Settings first, then delete the app, install the other build and restore.

### Debug launch arguments

Debug builds accept these, which is how screens are inspected from the command line. None of them touch the real store.

| Argument | Effect |
| --- | --- |
| `-sampleData` | Run against a throwaway in-memory store filled with two months of sample expenses |
| `-emptyData` | Run against an empty throwaway store |
| `-tab transactions` / `-tab settings` | Open on that tab |
| `-addExpense` | Open the manual-add sheet |
| `-calendarExpanded` | Open Home with the month grid showing |
| `-homeDay` | Open Home showing today instead of the month |
| `-openFirst` | With `-tab transactions`, push the newest expense's detail |
| `-deleteFirst` | With `-tab transactions`, delete the newest expense to show the Undo bar (uses whichever store the launch is using) |
| `-showOnboarding` / `-skipOnboarding` | Force or suppress the welcome screens (demo-data launches skip them by default) |
| `-showSetup`, `-setupStep N` | Open the setup guide, optionally at step N (`SetupStep` raw value: 0–2 Kira Auto Track from its link, 3–11 the Apple Pay automation by hand before iOS 27, 12 notifications, 13 Verify) |
| `-showReview` | Open the Review queue |
| `-settingsScreen categories\|rules\|cards` | Open a Settings sub-screen |
| `-exportNow` | With `-tab settings`: write the CSV export and show the export sheet |
| `-captureDelay N` | Wait N seconds before the simulated capture below, to watch the UI react |
| `-captureMerchant "…" -captureAmount "…" -captureCard "…"` | Run one capture through the same path as the Wallet automation (the Simulator cannot fire the real trigger). Uses whichever store the launch is using, so without `-sampleData` it writes to the real one |

Example:

```sh
xcrun simctl launch booted sg.kiraapp.Kira \
  -captureMerchant "TOAST BOX 0123 SINGAPORE SG" -captureAmount 'S$12.50' -captureCard "DBS Altitude Visa"
```

## Architecture

SwiftUI + SwiftData, MVVM with a small service layer. The project uses Xcode's synchronized folders, so adding a file under `Kira/` or `KiraTests/` adds it to the target with no project-file edit.

```
Kira/
  App/            KiraApp (entry point), RootView (tab shell and AppRouter, cross-tab navigation)
  DesignSystem/   Theme (spacing, radii, motion, palette, fonts), Components (cards, rows, chips, empty states),
                  FlowLayout, Monogram, ScrollToTop
  Models/         SwiftData models: Expense, Category, MerchantRule, Card, SplitShare (+ SplitMath)
  Services/       KiraStore (container), Seeder (default categories), ExpenseEditor and SplitEditor
                  (user-driven changes), DeletedExpense (undo), SpendingSnapshotWriter (widget data), CSVExporter,
                  Backup, DataEraser, SampleData (debug only)
    Capture/      RawCapture + CapturePipeline, AmountParser, MerchantCleaner, Categorizer,
                  NotificationReader + NotificationCapture, CaptureCoordinator, CaptureJournal,
                  CaptureNotifier, CaptureStatus, PaymentActivity
    Calendar/     SpendCalendar (day totals, usual day, ring segments, month grid)
    SplitBill/    ReceiptScanner, the two extractors, ReceiptTextParser, ReceiptReconciler,
                  ReceiptValidator, ReceiptSplit, SplitAllocator, ReceiptImagePreflight
  Intents/        LogPayment (Kira Auto Track), LogWalletTransaction, LogPaymentNotification, AddExpense
  Features/
    Home/         HomeView, HomePeriodView + PeriodData, HomePeriod (date arithmetic), OverviewCard,
                  SpendingBreakdownCard, HomeSummary (pure derivation), CaptureWarning, CaptureStatusView
    Calendar/     SpendRing
    Transactions/ TransactionsViewModel (search, filters, day grouping), list, detail, category picker,
                  SortTransfersSheet
    Editor/       AmountEntry (amount rules), ExpenseEditorViewModel, sheet
    Onboarding/   OnboardingView (welcome pages, then the guide)
    Setup/        SetupStep (the guide's steps and screenshots), SetupGuideView, SetupScreenshotView,
                  VerifySetupView, NotificationSetupView, NotificationPreview
    Review/       ReviewView (queue of needs-review captures)
    Split/        SplitBillSheet, SplitCard (who owes what, linking payments)
    SplitBill/    ReceiptScanSheet (scan / photo), ReceiptReviewView (check the scan)
    Settings/     SettingsView, CategoriesView, MerchantRulesView, CardsView,
                  ExportSheet, SwatchPickers (colour and icon pickers)
KiraShared/       Code shared with the extensions: Money, SpendingSnapshot, PaymentSummary, PaymentCardView,
                  WidgetNameSize
KiraWidgets/      Home Screen and Lock Screen widgets, payment Live Activity
KiraNotificationContent/  The expanded "payment logged" notification
KiraTests/        Swift Testing unit tests
Config/           Entitlements
```

### Conventions

- **Money is `Decimal`.** `Double` appears only where a drawing API requires it (chart geometry, animation interpolation) through `Decimal.doubleValue`, and never flows back into arithmetic.
- **Totals are home-currency only.** With no network there are no exchange rates, so foreign-currency spending is listed and reported per currency rather than converted.
- **Main-actor by default.** The targets set `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. Pure value types that should be usable anywhere (`AmountEntry`, `Money`, `ExpenseSource`) are marked `nonisolated`.
- **Logic lives outside views.** Anything worth testing is a plain type (`HomeSummary`, `TransactionsViewModel`, `AmountEntry`, `ExpenseEditorViewModel`) that tests drive with an in-memory store.
- **Design tokens, not literals.** Screens take spacing, radii, animations and colours from `Theme` and build from the shared components. Animations go through `kiraAnimation` / `Theme.Motion.resolve` so Reduce Motion is honoured.
- **Previews are wrapped in `#if DEBUG`** because they use `SampleData`, which is not compiled into release builds.

### Data

The store is a single SwiftData file in the App Group container (`KiraStore.storeURL()`), ready to be shared with widgets and extensions. `KiraStore.shared` is the one container used by both the UI and App Intents.

| Model | Notes |
| --- | --- |
| `Expense` | `amount` (Decimal), `currencyCode`, cleaned `merchant` plus `rawMerchant`, `category`, `card`, `date`, `source`, `status` (`confirmed` / `needsReview`), `kind` (`spent` / `received`), `needsCategory`, `categoryIsManual` (chosen by hand, so "update past payments" leaves it alone), `alsoReportedBy`, `note`, `rawInput` |
| `Category` | `name`, SF Symbol, hex colour, sort order. Deleting one un-categorises its expenses and removes its rules |
| `MerchantRule` | normalised `pattern` → `category`. `forTransfers` marks a rule made with "Always" on a transfer, matched only on that person's exact name and only for transfers |
| `SplitShare` | One person's part of a split bill: `name` (empty shows "Person N"), `amount`, `order` (0 is you), `paidInCash`, `paidAt`, the bill (`expense`) and the money-received entry that paid it (`payment`). Deleting a bill deletes its shares; deleting the money received makes the share unpaid again |
| `Card` | A card, bank account or wallet, named as its source reports it ("DBS Altitude Visa", "DBS A/C 1234", "PayLah!"), optional `nickname`, colour, `lastUsedAt`. Home shows them under "Paid With" |

Money received (`kind == .received`, such as a friend's PayNow) is listed with a green "+" amount but never counted in spending totals, category and card breakdowns, day totals or the widget. It has no category. The CSV export marks each row Spent or Received. `kindRaw` has a default, so stores from before it existed open unchanged.

`Expense.source` is stored as an open string (`ExpenseSource` is a `RawRepresentable` struct, not a closed enum), so a new source needs no schema migration.

## Split bills

Any expense you paid, with its amount known, has a **Split Bill** button. You choose how many people (you included) and whether to split evenly. Even splits share leftover cents from the top, you first ($10 three ways is 3.34, 3.33, 3.33). Uneven splits take an amount per person, and Save stays off until they add up to the bill (`SplitMath`). Names are optional.

The bill then shows who owes what. Each friend's share can be marked **Paid in Cash**, or linked to a money-received entry (`LinkPaymentSheet`). Linking offers entries in the same currency from the day before the bill onwards, not already tied to another share, with amounts matching the share listed first. Matching is never automatic: one person's share can differ from another's, and bank notifications hide names, so the user picks. Lists show "$20.00 owed" on a bill until everyone has paid, and a linked payment shows which bill it paid back.

Editing a split keeps who has paid, by position. Changing the bill's amount re-divides an even split; an uneven one shows that its shares no longer add up. Spending totals still count the whole bill, which is what left your account; money paid back is money received, which is never counted as spending.

## Settings, export, backup and erase

- **Tapping the tab you are on** goes back to the list if inside an entry, otherwise scrolls to the top, as across iOS (`AppRouter.reselect`). The scroll goes through UIKit (`scrollsToTop(on:)`) so large titles and the search bar open out again, as tapping the status bar does. There is no floating scroll-to-top button, which isn't an iOS convention.
- **Categories** can be added, renamed, recoloured, reordered and deleted. Names are unique (ignoring case), because Shortcuts and the Add Expense intent refer to a category by name. Deleting a category leaves its expenses Uncategorised and removes the merchant rules that pointed to it.
- **Merchant rules** are written by Kira when a category is corrected by hand, and can be added or edited directly. A rule matches when the merchant name contains its text; the longest matching rule wins. Rules apply to new captures; past payments change only when the user accepts Kira's offer to update them (see [Calendar and spend rings](#calendar-and-spend-rings)). Transfer rules, made with "Always" on a transfer, are listed in their own section.
- **Cards** are created by the pipeline; the user can give one a nickname and a colour, or delete it (its payments stay, without a card).
- **CSV export** (`CSVExporter`) writes every expense, newest first, to a file in the app's temporary folder and hands it to the share sheet. The format is RFC 4180 with CRLF line endings and a UTF-8 byte-order mark (for Excel). Columns: Date, Time, Merchant, Amount, Currency, Category, Card, Source, Status, Note, Original Merchant. Dates are in the device's time zone; amounts are plain decimals with the currency's usual decimal places; an unread amount is left blank. Text that a spreadsheet would run as a formula (starting with `=`, `+`, `-` or `@`) gets a leading apostrophe. Each export deletes the previous file.
- **Back Up Data and Restore from Backup** (`Backup.swift`). With no account, a backup file is how data moves to a new iPhone, survives deleting the app, or moves between builds signed by different teams. `BackupService.make` writes everything a CSV can't hold: categories (icons, colours, order), cards (nicknames, colours), merchant rules, split bills and which payment paid each share back. Records refer to each other by position in the file. Amounts are text and dates are Foundation's own seconds, so both come back exactly. The file, `Kira Backup YYYY-MM-DD.json`, goes to the share sheet like the CSV. Restore reads a file picked in Files and checks it in full (format version, every reference) before asking to replace what's on the iPhone, naming how many payments and which dates it holds; a bad file changes nothing. Preferences, the setup state and the Shortcuts automation aren't in it.
- **Erase All Data** (`DataEraser`) deletes every expense, card, rule and category, reinstalls the default categories, resets preferences, empties the capture journal and export folder, clears Kira's notifications, and shows onboarding again. It cannot remove the automation in Shortcuts, and says so before erasing.

## Accessibility

- **Dynamic Type:** text uses system text styles throughout. At accessibility sizes, expense rows and Review cards switch to a stacked layout so nothing is truncated. One thing deliberately stops growing: the setup guide's drawings, which are fixed-size and would otherwise clip.
- **Reduce Motion:** animations go through `kiraAnimation` or `Theme.Motion.resolve`, which turn them off; the confetti is skipped.
- **VoiceOver:** rows are read as one element with a full description; decorative drawings and icons are hidden; pickers announce their selection.
- **Dark mode:** colours come from system semantic colours plus a fixed palette chosen to read on both backgrounds.

## Capture

### Setting up the automation

Kira cannot create the automation itself, but on iOS 27 it doesn't have to be built by hand. **Kira Auto Track** is a ready-made shortcut shared from iCloud (`SetupStep.autoTrackURL`) with two triggers joined by "or" — **When I receive a notification from Wallet, DBS digibank, DBS PayLah!, Gmail, Mail or Outlook**, and **When Any Card is tapped** — and one action, **Log Payment** (Kira), whose seven fields are already filled from the triggers: App, Title, Subtitle and Body from the Notification, Amount, Merchant and Card or Pass from the Transaction. Show When Run and Notify are off. Each run, only the trigger that fired fills its fields; `PaymentRun` decides which one that was, and a run with nothing in either is ignored.

A shared shortcut keeps its triggers, apps and field mappings, but arrives with each trigger's **Automation** switch off (iOS 27.3 labels it **Enabled**), and apps the user doesn't have show as greyed-out placeholders. So setup is: open the link → **Add Shortcut** → touch and hold Kira Auto Track → **Edit** → **Edit** → tap the arrow on each trigger and switch Automation on → back. To change the shortcut, edit it, share it again (Copy iCloud Link) and replace the URL: a shared link is a snapshot.

Before iOS 27 shortcuts can't hold triggers, so the guide builds the Apple Pay automation by hand instead: **+ → Edit → Automation → Wallet** ("When Any Card is tapped", with Automation on) → add **Log Apple Pay Transaction** (Kira) → fill its Amount, Merchant and Card fields from the trigger's **Transaction** → turn off **Show When Run**.

The in-app setup guide (`Features/Setup`) walks through this one instruction per page, with real screenshots of each Shortcuts screen: on iOS 27 five pages (add Kira Auto Track, open it, turn on both switches, notifications, Verify), before that the hand-built Apple Pay automation. Where a step has several pictures, the next one peeks in at the edge, the strip nudges once, and Next stays locked until every picture has been seen (not under VoiceOver, which reads their captions). Its content lives in `SetupStep`; the guide remembers the current step so the user can go back and forth to Shortcuts. The last step, Verify, records when it was first reached and waits for an automatic capture (an Apple Pay tap or a payment notification) created after that moment, then celebrates it.

**Capture status** ("Last captured 2h ago" / "Not set up yet") is derived from the newest automatically captured expense, anything not added by hand or through Siri (`CaptureStatus`), and shown in Settings. Home shows only the set-up prompt before the first capture and a warning when captures stop. Kira has no way to see whether the automation exists in Shortcuts, so a received payment is the only evidence.

### What is and is not known about the trigger

Apple's Shortcuts User Guide confirms only that a Transaction automation exists and can run without asking. It does not document the fields the trigger provides or their format. Developer-forum reports (not confirmed by Apple) say that Merchant and Amount sometimes arrive empty or as 0, that the trigger can fire for declined payments, that it sometimes times out before running, and that it cannot be tested in the Simulator.

The intent is therefore built to accept anything:

- All three parameters are **optional text**. Shortcuts converts whatever it has to a string, and a missing value never makes the system stop and ask (which would stall a background run).
- `openAppWhenRun` is false and `authenticationPolicy` is `.alwaysAllowed`, so it runs with Kira closed and the phone locked.
- Anything that cannot be read is still saved, as `needsReview`, with the verbatim input in `rawInput`.

The real formats are recorded per scenario in [DEVICE_TESTS.md](DEVICE_TESTS.md).

### The pipeline

Every source builds a `RawCapture` (merchant text, amount text, card text, date, source) and passes it to `CapturePipeline.ingest`, which:

1. **Parses the amount** (`AmountParser`) into a `Decimal` and ISO currency code. Handles `S$12.50`, `$12.50`, `SGD 12.50`, `12,50`, `1.234,56 €`, `US$1,234.56`, signs, other digit sets. A bare `$` or no symbol means the home currency. Returns nil instead of guessing when the text is not clearly one amount.
2. **Cleans the merchant** (`MerchantCleaner`): strips processor prefixes (`SQ *`), trailing store codes, `SINGAPORE SG`, `PTE LTD`; fixes shouting capitals while keeping initialisms (NTUC, KFC) and brand spellings (McDonald's). The raw value is kept in `rawMerchant`.
3. **Marks it complete or not.** A missing or unparseable amount, an amount of zero or less, or an empty merchant makes the entry `needsReview`.
4. **Checks for a duplicate**: same source, kind (spent or received), card, amount, currency and merchant within 10 seconds returns the existing expense instead of saving another: an automation firing twice. The window is short so two real purchases of the same thing a minute apart stay two. Bank notifications carry the bank's own minute, so a repeated one has the very same time. The Wallet trigger and Wallet's notification are paired separately (below). Incomplete captures are never deduplicated, because two unreadable captures may be two payments.
5. **Finds or creates the card** by the name Wallet reported.
6. **Categorises** (`Categorizer`): the user's `MerchantRule`s first (longest matching pattern wins), then a built-in list of common Singapore merchants and keywords. Rules are learned whenever the user sets a category by hand (swipe, detail screen, or the editor).
7. **Saves.**

`CaptureCoordinator` wraps this for intents: it runs the pipeline on the shared store, posts the optional confirmation notification (`CaptureNotifier`, local only, off-switch in Settings) and returns the dialog text ("Logged $12.50 at Toast Box"). If the store cannot be opened or the save fails, the raw capture is appended to `pending-captures.jsonl` beside the store (`CaptureJournal`) and replayed on the next app launch.

`AddExpense(amount, merchant, category)` is the Siri/manual-shortcut intent. Its amount is an `IntentCurrencyAmount` (a `Decimal`), and it goes through the same pipeline with preset values.

### Payment notifications (iOS 27)

Kira Auto Track's notification trigger catches what the Wallet tap trigger can't. iOS 27 added a Shortcuts **Notification** trigger that runs when a chosen app posts a notification and hands over its App, Title, Subtitle, Body and Date. Settings → Payment Notifications explains what it covers and links to the shortcut.

`LogPayment` (and the older `LogPaymentNotification`, kept so hand-built shortcuts keep working) passes the text to `NotificationReader`, which recognises wording seen in real notifications (samples in `NotificationCaptureTests`) and ignores everything else, so it is safe to run on every notification from those apps. Ignored notifications never open the store.

| Notification | Reading |
| --- | --- |
| digibank "Successful PayNow: S$… from A/C ending … to NAME (…), 06 Dec 16:57 SGT" | Money spent, to NAME, at the bank's time |
| digibank "Your NETS Scan & Pay transaction of S$… from A/C ending … to SHOP on 08 Dec 12:49 SGT was successful" | Money spent at SHOP (source `netsQR`), categorised from the shop's name like a card payment |
| digibank "You received SGD … from NAME to your A/C ending … on 06 Dec 16:57 SGT" | Money received |
| PayLah! "NAME has sent you S$…" | Money received |
| PayLah! "Transfer" and "Scan & Pay Transfer" emails, via the mail app | PayLah! has no push for money sent, and the mail notification is cut off before the amount, so it is logged as a "PayLah! transfer" waiting in Review for the amount. An amount is only used if it is visibly complete (two decimals followed by more text). Waiting amounts are filled in one after another, with an Open PayLah! button to check History |
| DBS PayNow emails | Ignored: the digibank notification already has every detail |
| Wallet | Always a payment. Its wording isn't confirmed yet; Title as card, Subtitle as merchant and Body as amount is tried first, and anything unreadable goes to Review with the text kept |

A tap is reported by both automations. The pipeline treats an Apple Pay capture and a Wallet notification with the same amount within 5 minutes as one payment (`applePayPairWindow`), whichever arrives first. Pairing is one to one: an entry records the report that matched it (`alsoReportedBy`) and absorbs no other, and the nearest unmatched entry is chosen. So two equal taps a minute apart stay two, and a trigger that timed out never makes the next equal payment disappear. `DuplicateTests` covers each ordering.

Notifications are routed by where they came from (`NotificationReader.origin`): bank-app wording is only read from app notifications and email wording only from the mail app (a sender address in the title also marks email). A bank email quoting the app's sentence can't log a payment twice. Only "Successful PayNow" and "NETS Scan & Pay" count as money out; other "Successful …" notifications include top-ups to your own PayLah! wallet, which aren't spending.

**Transfers out ask what they were for.** A PayNow or PayLah! payment goes to a person, and the same person can be paid for dinner one day and groceries the next, so Kira doesn't guess or learn ordinary merchant rules from the name; only an explicit "Always" makes a transfer rule. The entry is saved without a category and with `needsCategory`; Kira's notification asks "What was it for?", Home's "things to check" card opens `SortTransfersSheet` (one transfer at a time, a tap per category), after Review if payments there need details first, and the detail screen asks too. "Leave Uncategorised" stops the question.

**PayLah! money sent** has no amount in its notification, so the entry waits in Review (`isAwaitingAmount`) with its own wording ("We noticed you sent money with PayLah!…"). The detail screen shows an **Add Amount** button where the amount would be; tapping any amount opens the editor.

The trigger cannot be tested in the Simulator: it fires, but iOS refuses to run the shortcut ("failed Spotlight content hydration").

## Home and spend rings

Home is one card for a period, then what needs you, then the period's spending:

1. **Overview card** (`OverviewCard`). Month is the usual view: `‹ DECEMBER ▾ ›`, the total with "Spent this month" under it, and a comparison pill, shown only when there is something to compare (this month against the same point last month; a past month against the whole month before). Spending more is never coloured; only less is, in green. Foreign-currency spending, which has no rate to convert, is listed under the total. Below that, the week's spend rings and a **Today** row with today's total, which opens today.
   - Tapping a day's ring (or the Today row) shows that day, marked as calendars mark a chosen date: a solid accent disc inside its ring (which slides from day to day) and its weekday in the accent colour, while today keeps a thin outline. The day view shows "Spent today", how it compares with your usual day ("3.7× your usual day"), the top category, and "‹ December" to go back. Tapping the same ring again also goes back.
   - The label opens the whole month, a ring on every day, without changing what's shown: the selected week stays in place and the other weeks join it. `‹ ›` step by day or month, whichever the label shows; `‹` stops at the oldest entry and `›` at today, and with nowhere to go either way there are no arrows.
   - After more than 5 minutes away, Home opens on this month again.
2. **Anything that needs you**, whatever period is showing, above the overview card so it's never missed: the set-up prompt before the first automatic capture, "Notifications are off" when iOS blocks them (`NotificationAccess`), the capture warning (`CaptureWarning`: no automatic capture for 3 or more days), and Things to check. With nothing waiting, this takes no space.

   Captures run in the background, where iOS can't ask for notification permission and silently drops a notification it hasn't allowed. So Home asks in the foreground once an automatic payment has been logged and iOS hasn't asked yet (never over onboarding or the setup guide, which ask at their own step), and Settings shows Allow Notifications or Turn On in Settings under Confirm Each Payment when the switch is on but nothing can arrive.
3. **Spending** (`SpendingBreakdownCard`): the period's categories, or what paid (Paid With: cards, bank accounts, PayLah!, cash), as ranked bars, top 4 and Other. Switching changes the rows in place, so the card only grows or shrinks by the difference.
4. **Payments**: the day's payments, or the month's latest.

Everything below the card follows the period it shows, so no two numbers on the screen describe different stretches of time. `HomePeriodView` reads the selected month and the one before, the week in the strip and the 30 days before today; `PeriodData` works out what each view shows, and `HomePeriod` the date arithmetic (both unit-tested).

| Piece | Where | What it does |
| --- | --- | --- |
| Day summaries | `SpendCalendar`, `DaySpendSummary` | One month at a time. Counts what Home counts: money spent in the home currency, transfers out included; money received and other currencies are shown but never in the ring. |
| Denominator | `SpendDenominator` | What a full ring means: the median of the last 30 days that had spending (today left out; needs 5 such days), else the month's biggest day. The month grid says which ("Rings fill vs your usual $42/day"). |
| Status | `SpendStatus` | Only against a usual day: under 70% is green, as good news; anything more is uncoloured, because spending more isn't a mistake. Always also said in words ("18% over your usual day", or "2.7× your usual day" past double). Against the month's biggest day there's no verdict, since next to the biggest day every day is "light"; Home shows the payment count instead. |
| Ring | `SpendRing` | `Canvas` drawing. Arc length = spend ÷ denominator; categories largest first from 12 o'clock with small gaps; at most 4 segments (top 3 + Other, anything under 8° folded in), fractions exact and summing to 1. Over 100% the ring completes and a thin grey outer arc shows the overflow, up to one more turn (not white, which marks today). No denominator: 40% grey. |

Weeks start on the iPhone's first weekday. Every change the card makes (opening the month, choosing a day, stepping, going back) runs in one spring animation, so the card and everything below it move together; with Reduce Motion, nothing moves.

**Categorising for the calendar.** Choosing a category by hand marks it as the user's (`categoryIsManual`) and then offers to update past payments to the same merchant that weren't sorted by hand, saying how many. For a transfer it offers "Always put payments to TAN WEI MING in Food & Drink": a transfer rule (`MerchantRule.forTransfers`) matched only on that exact name, which new transfers from then on follow. Without it transfers still ask, as before. `MerchantCleaner` also strips Singapore payment prefixes and references ("NETSQR 8821 KOPITIAM" → "Kopitiam", "PAYNOW-OUT TAN WEI MING REF 88213" → "Tan Wei Ming").

Not built from the spec: a two-level taxonomy (subcategories), the LLM classifier (needs a backend), categorising from receipt items (receipts aren't saved), a stored day-summary table (a month is a few hundred rows, summarised in memory), and snapshot tests.

## Scanning a receipt to split

The Split Bill sheet has a **Scan Receipt** button for splitting by item. Kira reads the receipt on the iPhone (VisionKit's document camera, or a photo from the library), the user checks what was read, then taps who had each item. Each person's amount is filled in from their items, and the split is saved as ordinary `SplitShare`s, so everything in Split bills above (paid back, linking, the full bill counting as spending) works the same. The receipt itself isn't saved, only the amounts.

There is no backend: nothing is uploaded and no API key exists.

| Piece | Where | What it does |
| --- | --- | --- |
| Preflight | `ReceiptImagePreflight` | Checks the format from the file's first bytes (JPEG, PNG, WebP, HEIC), rejects files over 40 MB (a 48 MP JPEG is often 12–20 MB; it's scaled down when re-encoded) or with a long edge outside 200–8192 px, then decodes and re-encodes a JPEG with no metadata (EXIF and location are dropped). Runs before any recognition. |
| Extraction | `ReceiptExtractor` protocol, `DocumentReceiptExtractor` (iOS 26+), `VisionReceiptExtractor`, `ReceiptLineBuilder`, `ReceiptTextParser` | On iOS 26 and later, Vision's document reader; its table guess isn't used (it is unreliable on receipts), only its text lines and their positions, which go through the same row builder as Vision. Earlier versions use plain text recognition. If the document reader's reading doesn't add up, the Vision reading also runs and the closer one wins. Then plain parsing rules; dates and times are never prices. Missing values stay nil; nothing is inferred. |
| Reading rows | `ReceiptLineBuilder` | Groups names into rows, then gives each price read on its own to a row: never across a dashed rule (rules split the items, the totals and the payment), preferring the row at or just below the price, since printed prices often sit a little high. |
| Reading lines | `ReceiptTextParser` | Labels without a price (Date & Time, Table, Member…) are left out; a priceless line under an item is its wrapped end or its other language; a quantity on its own line ("(1x)", "− 2 +", "Qty: 2") belongs to the item above. Quantities in four positions (`3x Kopi`, `Kopi (2x)`, own line, stepper), with `*2`, `✕2` and a bare `(2)` as misreads of ×, never a pack size (`6 pcs`, `10串`, `330ml`). A price after `@` (`Coffee 3 @ 1.20`) is the price of one. Decimal commas (`16,80`) and a gap inside a number (`$1 6.80`) are read; Cyrillic or Greek look-alike letters in English words are put back to Latin. |
| Reconciling | `ReceiptReconciler` | Tries every reading of what can't be told from the layout: a price beside a quantity as the line's total or the price of one (line totals when neither adds up), and each tax line as added on or already inside the prices (even with a "+"). Keeps the one whose items make the subtotal and whose subtotal and charges make the total, with a printed item count ("Total Qty: 5") as a tiebreak. Formats are never detected: arithmetic picks. |
| Check the scan | `ReceiptReviewView`, `ReceiptValidator` | Every line read, beside the photo. Tapping a line includes or leaves it out, and its label can be changed (Item, Subtotal, Tax / charge, Total, Ignore). Warnings show when the items don't add up to the subtotal or the subtotal and charges don't make the total. |
| Amounts | `ReceiptSplit`, `SplitAllocator` | `ratio = bill / subtotal` (the items' sum when no subtotal was printed); each person pays their items × ratio, a shared item divided equally unless who had how many is set (each person's units, at the item's price for one; units nobody claims go to you), rounded half-up; leftover cents go to you, so the amounts add up to the bill exactly. Unassigned items are never given to anyone: the sheet's usual check says what is still to share out and Save stays off. |

**Adding support for a receipt that fails:** save its recognised text and boxes (never the photo) as a fixture in `ReceiptFixtureData`, add its expected items to `ReceiptFixtureTests`, and ask whether it is a new *layout* (widen a reading in the line builder or parser, which helps every receipt) or a new *rule of arithmetic* (add a reading to the reconciler). Merchant-specific code is a sign one of those is too narrow. Never change a threshold to pass one fixture without running them all; never delete a fixture.

**Photos are never stored.** The image lives in memory only while it is read and checked.

**Item names are untrusted** (they are whatever was printed). They are cleaned and cut to 200 characters, shown with `Text(verbatim:)`, and never used in a query, path, command or prompt.

**Known limits:** one receipt per photo; amounts must have two decimals to be read; discounts, weight-priced items and individually tax-exempt items aren't handled (the ratio spreads charges evenly); Vision is weaker than a large model on crumpled or faded receipts, which is what the check-the-scan step is for. The fixtures are rebuilt from the figures of four real receipts (Mufiz, Ma La, Oddle, Chagee), not captured from them.

**Swapping the extractor:** conform to `ReceiptExtractor` and pass it to `ReceiptScanner(extractor:)`. A server-backed extractor must call Kira's own backend, which holds the key; the key must never ship in the app.

## Adding a capture source

To add a source such as bank notifications:

1. Add a constant to `ExpenseSource` (`static let bankNotification = ExpenseSource(rawValue: "bankNotification")`) with its label and symbol. `source` is stored as an open string, so no migration is needed.
2. Write the entry point (an App Intent, an extension, a share action) that collects whatever the source provides.
3. Build a `RawCapture(source: .bankNotification, merchant:, amount:, card:, date:)` from the unprocessed text and call `CaptureCoordinator.handle(_:)` (or `CapturePipeline().ingest(_:in:)` directly if you manage the context yourself). If the source already has structured values, set `presetAmount` / `presetCurrencyCode` / `presetCategoryName` instead of text.

Parsing, merchant clean-up, categorisation, the duplicate guard, the `needsReview` fallback, the journal and the notification are shared, and nothing in the UI needs to change: lists, totals and the detail screen read `source` generically. If the new source can report the same payment as another source, extend `findDuplicate` to compare across them, as `findApplePayPair` does for the Wallet trigger and Wallet's notification.

## Widget, Live Activity and notification card

Three folders sit beside the app:

- `KiraShared/` is compiled into the app and both extensions: money formatting, the `SpendingSnapshot` the widget reads, the `PaymentSummary` a confirmation shows, the shared `PaymentCardView`, and `WidgetNameSize`, which gives the widget's category names one size.
- `KiraWidgets/` is the WidgetKit extension: the "This Month" widget (small, medium, Lock Screen) and the payment Live Activity. The Home Screen widgets are always dark, with their own copy of the silver wordmark (`KiraWidgets/Assets.xcassets`), and rank the biggest categories with bars drawn against the largest.
- `KiraNotificationContent/` draws Kira's card when a "payment logged" notification is expanded.

Neither extension opens the data store. The app writes a small `SpendingSnapshot` to the App Group's preferences after every capture and whenever it moves to the background (`SpendingSnapshotWriter`), then asks WidgetKit to reload; the widget only reads it and resets itself on the 1st of the month. Payment details reach the Live Activity through ActivityKit and reach the notification card through the notification's `userInfo`.

`LogWalletTransaction` and `LogPaymentNotification` are plain `AppIntent`s, not `LiveActivityIntent`s: as a Live Activity intent, a Wallet automation on a locked phone could fail before calling Kira at all. Kira saves the payment first, then tries the Live Activity and skips it if the system refuses. The activity is live for about 20 seconds (Dynamic Island), then stays on the Lock Screen for 10 minutes (`PaymentActivity`).

The widget needs the App Group, so it shows "Open Kira to start" in builds signed without that entitlement.

## Development workflow

`main` is always releasable and is changed only through pull requests. Every pull request is built and tested by CI (`scripts/ci.sh`, the same script you run locally). A release is a version tag on `main`, which uploads the build to TestFlight. Branch naming, the pull request checklist, versioning, releasing and hotfixes are described in [CONTRIBUTING.md](CONTRIBUTING.md); user-visible changes are recorded in [CHANGELOG.md](CHANGELOG.md).

## Milestones

1. **Done** — Design system, data model, sample data, tab shell, Home, Transactions, manual add.
2. **Done** — `LogWalletTransaction` and `AddExpense` intents, amount parsing, merchant clean-up, categorisation, duplicate guard.
3. **Done** — Onboarding, setup guide, Verify setup, capture status, Review.
4. **Done** — Settings (categories, merchant rules, cards, notifications, CSV export, erase all data) and a polish pass on motion, empty states and accessibility.

Since version 1: split bills and paying back, payment notifications and one-tap setup with Kira Auto Track, widgets and the Live Activity, receipt scanning, spend rings and a simpler Home built around them, and NETS QR. [CHANGELOG.md](CHANGELOG.md) has the details.

Anything that can only be checked on a physical iPhone is tracked in [DEVICE_TESTS.md](DEVICE_TESTS.md).
