# Ryadom

**English** | [Русский](README.ru.md)

A family app for iPhone that brings shared budgeting, reminders, and shopping lists together. Family members share a single journal through an iCloud Drive folder, with no custom server or sign-up required.

![Four app sections in the light and evening themes](docs/screenshots/overview.png)

*Today, Finance, Reminders, and Lists. The Warm theme is shown above and Evening below. All screenshot data is fictional.*

## Features

- **Monthly budget.** Remaining budget, spending, income, and balance on one card. Spending by category, annual reports, and comparisons with the previous month.
- **Quick expense entry.** Add an amount, category, date, and note in a few taps. Create custom categories with an icon and color.
- **Multiple currencies.** Record expenses in the purchase currency and convert them using the exchange rate for that date. Rates come from the National Bank of Belarus, with Frankfurter covering missing currencies.
- **Statement import.** Import CSV files with different encodings and delimiters, and PDFs containing text. Columns are detected from their headers; importing the same statement again does not create duplicates.
- **Family reminders.** Assign a person, receive local notifications, and see who completed a task.
- **Shopping lists.** Check off items, add notes, and use a Live Activity on the Lock Screen.
- **Widgets.** View the budget, reminders, and shopping lists on the Home Screen, with quick actions through App Intents.
- **Serverless sync.** The journal lives in a shared iCloud Drive folder. Changes merge per record using modification timestamps; deletions are preserved, and conflicting iCloud file versions are merged too.
- **Appearance.** Two card styles and several themes, including the dark Evening theme. The interface supports Russian, English, and Spanish.
- **Privacy.** Hide amounts and lock the app with Face ID.

## Tech stack

Swift and SwiftUI, iOS 17+. Observation, Swift Charts, WidgetKit, ActivityKit, App Intents, PDFKit, UserNotifications, and LocalAuthentication. No third-party dependencies.

Approximately 20,000 lines of app code and 12,000 lines of tests, with around 420 unit and UI tests using Swift Testing and XCTest.

## Project structure

| Directory | Contents |
|---|---|
| `Ryadom/` | App screens, journal storage (`FamilyStore`), folder sync (`FolderSync`, `JournalMerge`), statement import, and exchange rates |
| `RyadomShoppingWidget/` | Budget, reminder, and shopping list widgets |
| `ShoppingActivityShared/` | Shared app and widget code: Live Activity, widget snapshots, and amount visibility |
| `RyadomTests/`, `RyadomUITests/` | Unit and UI tests |
| `promo/` | Remotion promo video built from simulator recordings (see [`promo/README.md`](promo/README.md)) |

## Getting started

Requires Xcode 26 or later.

**In the simulator.** Open `Ryadom.xcodeproj`, select the `Ryadom` scheme and an iPhone simulator, then press **Run**. Simulator builds do not require signing. A new journal starts empty. To populate it with the demo data shown in the screenshots, add these launch arguments under **Edit Scheme → Run → Arguments**:

```text
-ryadom-ui-testing -ryadom-demo
```

**On your iPhone.** In **Signing & Capabilities**, select your own development team. Replace the `com.mestif.ryadom` prefix in the app and widget bundle identifiers, and replace the `group.com.mestif.ryadom` App Group in `Ryadom.xcodeproj/QuickJournal.entitlements` and the `ShoppingActivityShared` code with your own identifiers. Enable iCloud Drive on the device to use family sharing.

## Tests

```sh
xcodebuild test -project Ryadom.xcodeproj -scheme Ryadom \
  -destination 'platform=iOS Simulator,name=<your simulator name>'
```

Unit tests cover journal merging, folder exchange, storage, amount and date parsing, currency conversion, categories, and statement import. UI tests exercise the main flows across all appearance styles. In testing mode (`-ryadom-ui-testing`), the app uses a temporary journal and does not connect to the family folder.

## Visual references

The budget card presentation draws on [Runway](https://winners.webbyawards.com/2024/websites-and-mobile-sites/general-desktop-mobile-sites/financial-servicesbanking/275371/runway), the transition from a color breakdown to categories on [Searching for Birds](https://winners.webbyawards.com/2026/websites-and-mobile-sites/features-design/best-data-visualization/384216/searching-for-birds), and the cool-toned themes on [WWF Blue Corridors](https://winners.webbyawards.com/2026/websites-and-mobile-sites/features-design/best-data-visualization/364937/wwf--blue-corridors).

## License

[MIT](LICENSE)
