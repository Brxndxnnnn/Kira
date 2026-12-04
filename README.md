# Kira

A native iOS expense tracker for Singapore that logs Apple Pay payments automatically through the Shortcuts "Transaction" automation. Everything stays on the device: no accounts, no analytics, no network calls, no third-party dependencies.

**Status:** milestone 1 of 4 is built (design system, data model, Home, Transactions, manual add). Automatic capture arrives in milestone 2. See [Milestones](#milestones).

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

## Architecture

SwiftUI + SwiftData, MVVM with a small service layer. The project uses Xcode's synchronized folders, so adding a file under `Kira/` or `KiraTests/` adds it to the target with no project-file edit.

```
Kira/
  App/            KiraApp (entry point), RootView (tab shell), AppRouter (cross-tab navigation)
  DesignSystem/   Theme (spacing, radii, motion, palette, fonts), Components (cards, rows, chips, empty states)
  Models/         SwiftData models: Expense, Category, MerchantRule, Card
  Services/       KiraStore (container), Seeder (default categories), Money (formatting),
                  ExpenseEditor (user-driven mutations), SampleData (debug only)
  Features/
    Home/         HomeSummary (pure derivation), HomeView, CategoryBreakdownCard
    Transactions/ TransactionsViewModel (search, filters, day grouping), list, detail, category picker
    Editor/       AmountEntry (keypad state), ExpenseEditorViewModel, sheet, keypad
    Settings/     SettingsView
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
| `Expense` | `amount` (Decimal), `currencyCode`, cleaned `merchant` plus `rawMerchant`, `category`, `card`, `date`, `source`, `status` (`confirmed` / `needsReview`), `note`, `rawInput` |
| `Category` | `name`, SF Symbol, hex colour, sort order. Deleting one un-categorises its expenses and removes its rules |
| `MerchantRule` | normalised `pattern` → `category` |
| `Card` | `name` as Wallet reports it, optional `nickname`, colour, `lastUsedAt` |

`Expense.source` is stored as an open string (`ExpenseSource` is a `RawRepresentable` struct, not a closed enum), so a new source needs no schema migration.

## Adding a capture source

> The capture pipeline is built in milestone 2; this section describes the seam that exists today and will be completed then.

Every expense records where it came from in `source`. To add a source such as bank notifications:

1. Add a constant to `ExpenseSource` (`static let bankNotification = ExpenseSource(rawValue: "bankNotification")`) with its label and symbol.
2. Turn whatever the source provides into the pipeline's raw-capture input (merchant text, amount text, card text, the verbatim raw input) and hand it to the capture pipeline. Parsing, merchant clean-up, categorisation, duplicate detection and the `needsReview` fallback are shared by all sources.
3. Add the entry point (an App Intent, an extension, a share action) that collects the input and calls the pipeline.

Nothing in the UI needs to change: lists, totals and the detail screen read `source` generically.

## Milestones

1. **Done** — Design system, data model, sample data, tab shell, Home, Transactions, manual add.
2. `LogWalletTransaction` and `AddExpense` intents, amount parsing, merchant clean-up, categorisation, duplicate guard.
3. Onboarding, setup guide, Verify setup, capture status, Review.
4. Settings, CSV export, polish pass.

Anything that can only be checked on a physical iPhone is tracked in [DEVICE_TESTS.md](DEVICE_TESTS.md).
