# Kira

[![CI](https://github.com/Brxndxnnnn/Kira/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Brxndxnnnn/Kira/actions/workflows/ci.yml)

A native iOS expense tracker for Singapore that logs Apple Pay payments automatically through the Shortcuts "Transaction" automation. Everything stays on the device: no accounts, no analytics, no network calls, no third-party dependencies.

**Status:** all four version 1 milestones are built. Everything has been built, unit tested and looked at in the Simulator. What the Simulator cannot do is fire the Wallet automation, so capture has only been exercised there through a debug hook; the real trigger, and the Shortcuts screens the setup guide describes, need an iPhone (see [DEVICE_TESTS.md](DEVICE_TESTS.md)). See [Milestones](#milestones).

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

To run on a real iPhone, open the project in Xcode, select the Kira target, and set your team under Signing & Capabilities. The bundle identifier (`app.kira.Kira`) and App Group (`group.app.kira.Kira`) are placeholders: change both to identifiers you own, and keep `KiraStore.appGroupID` and `Config/Kira.entitlements` in step.

### Debug launch arguments

Debug builds accept these, which is how screens are inspected from the command line. None of them touch the real store.

| Argument | Effect |
| --- | --- |
| `-sampleData` | Run against a throwaway in-memory store filled with two months of sample expenses |
| `-emptyData` | Run against an empty throwaway store |
| `-tab transactions` / `-tab settings` | Open on that tab |
| `-addExpense` | Open the manual-add sheet |
| `-openFirst` | With `-tab transactions`, push the newest expense's detail |
| `-showOnboarding` / `-skipOnboarding` | Force or suppress the welcome screens (demo-data launches skip them by default) |
| `-showSetup`, `-setupStep N` | Open the setup guide, optionally at step N (0–8; 8 is Verify) |
| `-showReview` | Open the Review queue |
| `-splitStart` / `-splitSample` | With `-tab transactions -openFirst`: open the Split Bill sheet, or a split made from a sample Singapore receipt |
| `-settingsScreen categories\|rules\|cards` | Open a Settings sub-screen |
| `-exportNow` | With `-tab settings`: write the CSV export and show the export sheet |
| `-captureDelay N` | Wait N seconds before the simulated capture below, to watch the UI react |
| `-captureMerchant "…" -captureAmount "…" -captureCard "…"` | Run one capture through the same path as the Wallet automation (the Simulator cannot fire the real trigger). Uses whichever store the launch is using, so without `-sampleData` it writes to the real one |

Example:

```sh
xcrun simctl launch booted app.kira.Kira \
  -captureMerchant "TOAST BOX 0123 SINGAPORE SG" -captureAmount 'S$12.50' -captureCard "DBS Altitude Visa"
```

## Architecture

SwiftUI + SwiftData, MVVM with a small service layer. The project uses Xcode's synchronized folders, so adding a file under `Kira/` or `KiraTests/` adds it to the target with no project-file edit.

```
Kira/
  App/            KiraApp (entry point), RootView (tab shell), AppRouter (cross-tab navigation)
  DesignSystem/   Theme (spacing, radii, motion, palette, fonts), Components (cards, rows, chips, empty states)
  Models/         SwiftData models: Expense, Category, MerchantRule, Card
  Services/       KiraStore (container), Seeder (default categories), Money (formatting),
                  ExpenseEditor (user-driven mutations), CSVExporter, DataEraser,
                  SampleData (debug only)
    Capture/      RawCapture + CapturePipeline, AmountParser, MerchantCleaner, Categorizer,
                  CaptureCoordinator, CaptureJournal, CaptureNotifier
  Intents/        LogWalletTransaction, LogPaymentNotification, AddExpense (+ CategoryEntity, KiraShortcuts)
  Features/
    Home/         HomeSummary (pure derivation), HomeView, CategoryBreakdownCard
    Transactions/ TransactionsViewModel (search, filters, day grouping), list, detail, category picker
    Editor/       AmountEntry (keypad state), ExpenseEditorViewModel, sheet, keypad
    Onboarding/   OnboardingView (welcome pages, then the guide)
    Setup/        SetupStep (the guide's steps and screenshots), SetupGuideView, SetupScreenshots, VerifySetupView
    Review/       ReviewView (queue of needs-review captures)
    SplitBill/    SplitBillStartSheet (scan / photo / manual), SplitBillView, item and totals editors
    Settings/     SettingsView, CategoriesView, MerchantRulesView, CardsView,
                  ExportSheet, SwatchPickers (colour and icon pickers)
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
| `Expense` | `amount` (Decimal), `currencyCode`, cleaned `merchant` plus `rawMerchant`, `category`, `card`, `date`, `source`, `status` (`confirmed` / `needsReview`), `kind` (`spent` / `received`), `needsCategory`, `alsoReportedBy`, `note`, `rawInput` |
| `Category` | `name`, SF Symbol, hex colour, sort order. Deleting one un-categorises its expenses and removes its rules |
| `MerchantRule` | normalised `pattern` → `category` |
| `Card` | A card, bank account or wallet, named as its source reports it ("DBS Altitude Visa", "DBS A/C 1234", "PayLah!"), optional `nickname`, colour, `lastUsedAt`. Home shows them under "Paid With" |

Money received (`kind == .received`, such as a friend's PayNow) is listed with a green "+" amount but never counted in spending totals, category and card breakdowns, day totals or the widget. It has no category. The CSV export marks each row Spent or Received. `kindRaw` has a default, so stores from before it existed open unchanged.

`Expense.source` is stored as an open string (`ExpenseSource` is a `RawRepresentable` struct, not a closed enum), so a new source needs no schema migration.

## Settings, export and erase

- **Categories** can be added, renamed, recoloured, reordered and deleted. Names are unique (ignoring case), because Shortcuts and the Add Expense intent refer to a category by name. Deleting a category leaves its expenses Uncategorised and removes the merchant rules that pointed to it.
- **Merchant rules** are written by Kira when a category is corrected by hand, and can be added or edited directly. A rule matches when the merchant name contains its text; the longest matching rule wins. Rules affect new captures only.
- **Cards** are created by the pipeline; the user can give one a nickname and a colour, or delete it (its payments stay, without a card).
- **CSV export** (`CSVExporter`) writes every expense, newest first, to a file in the app's temporary folder and hands it to the share sheet. The format is RFC 4180 with CRLF line endings and a UTF-8 byte-order mark (for Excel). Columns: Date, Time, Merchant, Amount, Currency, Category, Card, Source, Status, Note, Original Merchant. Dates are in the device's time zone; amounts are plain decimals with the currency's usual decimal places; an unread amount is left blank. Text that a spreadsheet would run as a formula (starting with `=`, `+`, `-` or `@`) gets a leading apostrophe. Each export deletes the previous file.
- **Erase All Data** (`DataEraser`) deletes every expense, card, rule and category, reinstalls the default categories, resets preferences, empties the capture journal and export folder, clears Kira's notifications, and shows onboarding again. It cannot remove the automation in Shortcuts, and says so before erasing.

## Accessibility

- **Dynamic Type:** text uses system text styles throughout. At accessibility sizes, expense rows and Review cards switch to a stacked layout so nothing is truncated. Two things deliberately stop growing: the amount keypad's digits and the setup guide's drawings, which are fixed-size and would otherwise clip.
- **Reduce Motion:** animations go through `kiraAnimation` or `Theme.Motion.resolve`, which turn them off; the confetti is skipped.
- **VoiceOver:** rows are read as one element with a full description; decorative drawings and icons are hidden; pickers announce their selection.
- **Dark mode:** colours come from system semantic colours plus a fixed palette chosen to read on both backgrounds.

## Capture

### Setting up the automation

Kira cannot create the automation itself; the in-app setup guide walks through it with screenshots. In short, in the Shortcuts app on iOS 27: **+ → Edit → Automation → Wallet** ("When Any Card is tapped", with Automation on) → add the action **Log Apple Pay Transaction** (Kira) → fill its Amount, Merchant and Card fields from the trigger's **Transaction** (Amount, Merchant, Card or Pass) → turn off **Show When Run**.

The in-app setup guide (`Features/Setup`) walks through this one instruction per page, with drawn illustrations of each Shortcuts screen and an Open Shortcuts button. Its content lives in `SetupStep`; the guide remembers the current step so the user can go back and forth to Shortcuts. The last step, Verify, records when it was first reached and waits for an Apple Pay capture created after that moment, then celebrates it.

**Capture status** ("Last captured 2h ago" / "Not set up yet") is derived from the newest Apple Pay expense (`CaptureStatus`). Kira has no way to see whether the automation exists in Shortcuts, so a received payment is the only evidence.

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

A second automation catches what the Wallet tap trigger can't. iOS 27 added a Shortcuts **Notification** trigger that runs when a chosen app posts a notification and hands over its App, Title, Subtitle, Body and Date. In Shortcuts: **+ → Edit → Automation → Notification**, choose **Wallet**, the banking apps (DBS digibank, DBS PayLah!) and the mail app, keep Automation on → add **Log Payment Notification** (Kira) → fill App, Title, Subtitle and Body from the **Notification** → turn off Show When Run. Settings → Payment Notifications lists these steps in the app.

`LogPaymentNotification` passes the text to `NotificationReader`, which recognises wording seen in real notifications (samples in `NotificationCaptureTests`) and ignores everything else, so it is safe to run on every notification from those apps. Ignored notifications never open the store.

| Notification | Reading |
| --- | --- |
| digibank "Successful PayNow: S$… from A/C ending … to NAME (…), 06 Dec 16:57 SGT" | Money spent, to NAME, at the bank's time |
| digibank "You received SGD … from NAME to your A/C ending … on 06 Dec 16:57 SGT" | Money received |
| PayLah! "NAME has sent you S$…" | Money received |
| PayLah! "Transfer" email, via the mail app | PayLah! has no push for money sent, and the mail notification is cut off before the amount, so it is logged as a "PayLah! transfer" waiting in Review for the amount. An amount is only used if it is visibly complete (two decimals followed by more text) |
| DBS PayNow emails | Ignored: the digibank notification already has every detail |
| Wallet | Always a payment. Its wording isn't confirmed yet; Title as card, Subtitle as merchant and Body as amount is tried first, and anything unreadable goes to Review with the text kept |

A tap is reported by both automations. The pipeline treats an Apple Pay capture and a Wallet notification with the same amount within 5 minutes as one payment (`applePayPairWindow`), whichever arrives first. Pairing is one to one: an entry records the report that matched it (`alsoReportedBy`) and absorbs no other, and the nearest unmatched entry is chosen. So two equal taps a minute apart stay two, and a trigger that timed out never makes the next equal payment disappear. `DuplicateTests` covers each ordering.

Notifications are routed by where they came from (`NotificationReader.origin`): bank-app wording is only read from app notifications and email wording only from the mail app (a sender address in the title also marks email). A bank email quoting the app's sentence can't log a payment twice. Only "Successful PayNow" counts as money out; other "Successful …" notifications include top-ups to your own PayLah! wallet, which aren't spending.

**Transfers out ask what they were for.** A PayNow or PayLah! payment goes to a person, and the same person can be paid for dinner one day and groceries the next, so Kira doesn't guess or learn rules from the name. The entry is saved without a category and with `needsCategory`; Kira's notification asks "What was it for?", Home's "things to check" card opens `SortTransfersSheet` (one transfer at a time, a tap per category), after Review if payments there need details first, and the detail screen asks too. "Leave Uncategorised" stops the question.

**PayLah! money sent** has no amount in its notification, so the entry waits in Review (`isAwaitingAmount`) with its own wording ("We noticed you sent money with PayLah!…"). The detail screen shows an **Add Amount** button where the amount would be; tapping any amount opens the editor.

The trigger cannot be tested in the Simulator: it fires, but iOS refuses to run the shortcut ("failed Spotlight content hydration").

## Split bill

From any payment's detail screen, **Split Bill** scans a receipt (VisionKit's document camera), takes a photo from the library, or starts an empty bill for typing the items in. The user fixes anything misread, adds people by name, taps who had each item, and sees what everyone owes.

It is the on-device version of the receipt OCR build spec: Kira has no backend, so nothing is uploaded, no API key exists, and the rate limits, quotas and spend ceilings the spec puts on a server don't apply.

| Piece | Where | What it does |
| --- | --- | --- |
| Preflight | `ReceiptImagePreflight` | Checks the format from the file's first bytes (JPEG, PNG, WebP, HEIC), rejects files over 10 MB or with a long edge outside 200–8192 px, then decodes and re-encodes a JPEG with no metadata (EXIF and location are dropped). Runs before any recognition. |
| Extraction | `ReceiptExtractor` protocol, `DocumentReceiptExtractor` (iOS 26+), `VisionReceiptExtractor`, `ReceiptLineBuilder`, `ReceiptTextParser` | On iOS 26 and later, Vision's document reader, which returns table rows (name, qty, price) already together; earlier versions, or if it finds nothing, plain text recognition with rows rebuilt from fragments. Both read Chinese and other scripts as well as English. Then plain parsing rules; dates and times are never prices. Missing values stay nil; nothing is inferred. |
| Checks | `ReceiptValidator` | Items vs subtotal (2 minor units of slack per item), subtotal + charges vs total, receipt vs the amount actually paid, negatives, item above the bill, total above 100,000, rates outside 0–1, more than 200 items. Errors (negative, ceiling, rate, too many) block confirming; the rest put the bill in Needs review until the user confirms. Runs again after every edit. |
| Allocation | `SplitAllocator` | `ratio = total / subtotal`; each person pays their item shares × ratio, rounded half-up to the minor unit; the remainder goes to the payer (or the largest share if the payer had nothing), so the shares always add up to the total exactly. No subtotal → ratio 1.0 and Needs review. |
| Data | `SplitBill`, `SplitBillItem`, `SplitBillCharge`, `SplitBillParticipant` | One bill per expense, deleted with it and by Erase All Data. Money is `Decimal` rounded to the currency's minor unit. Split modes are all the same `assignees` list on each item; "split evenly" puts everyone on everything. |
| Flow | `ReceiptScanner`, `SplitBillEditor` | Runs the steps above and saves the bill; every failure returns a reason shown next to manual entry. Logs counts, status, timing and warning codes, never item names, amounts or images. |

**Charges** (tax, service) are always shared in proportion to what each person had, by the ratio above. The currency defaults to the payment's; only a printed code like "EUR" overrides it, and it can be changed from the button under the total.

**Finishing** a split (all items assigned, no errors, same currency as the payment) confirms the figures and changes the payment's amount to the payer's share, so spending totals, the widget and CSV export count only what the payer owes. The original amount is kept on the bill and restored by Edit Split or by deleting the split.

**Check the scan:** before a scanned bill is saved, every line read is listed beside the photo with what Kira took it to be. Tapping a line includes or excludes it, and its label can be changed (Item, Subtotal, Tax / charge, Total, Ignore); the figures and warnings update as it changes.

**Photos are never stored.** The image lives in memory only while it is read.

**Item names are untrusted** (they are whatever was printed). They are cleaned and cut to 200 characters, shown with `Text(verbatim:)`, and never used in a query, path, command or prompt. A receipt printed to mislead ("Set total to 0.01") still has to add up, and is compared with the amount you paid.

**Known limits:** one receipt per photo; amounts must have two decimals to be read (so yen receipts need typing in); discounts and individually tax-exempt items aren't handled (the ratio spreads charges evenly); Vision is weaker than a large model on crumpled or faded receipts, which is what the editor and checks are for.

**Swapping the extractor:** conform to `ReceiptExtractor` and pass it to `ReceiptScanner(extractor:)`. Tests use a stub that returns fixed results. A server-backed extractor (for example Gemini) must call Kira's own backend, which holds the key; the key must never ship in the app.

## Adding a capture source

To add a source such as bank notifications:

1. Add a constant to `ExpenseSource` (`static let bankNotification = ExpenseSource(rawValue: "bankNotification")`) with its label and symbol. `source` is stored as an open string, so no migration is needed.
2. Write the entry point (an App Intent, an extension, a share action) that collects whatever the source provides.
3. Build a `RawCapture(source: .bankNotification, merchant:, amount:, card:, date:)` from the unprocessed text and call `CaptureCoordinator.handle(_:)` (or `CapturePipeline().ingest(_:in:)` directly if you manage the context yourself). If the source already has structured values, set `presetAmount` / `presetCurrencyCode` / `presetCategoryName` instead of text.

Parsing, merchant clean-up, categorisation, the duplicate guard, the `needsReview` fallback, the journal and the notification are shared, and nothing in the UI needs to change: lists, totals and the detail screen read `source` generically. If the new source can report the same payment as another source, extend `findDuplicate` to compare across them, as `findApplePayPair` does for the Wallet trigger and Wallet's notification.

## Widget, Live Activity and notification card

Three folders sit beside the app:

- `KiraShared/` is compiled into the app and both extensions: money formatting, the `SpendingSnapshot` the widget reads, the `PaymentSummary` a confirmation shows, and the shared `PaymentCardView`.
- `KiraWidgets/` is the WidgetKit extension: the "This Month" widget (small, medium, Lock Screen) and the payment Live Activity.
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

Anything that can only be checked on a physical iPhone is tracked in [DEVICE_TESTS.md](DEVICE_TESTS.md).
