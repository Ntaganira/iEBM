# iEBM · Smart Invoice Client

Flutter migration of the RRA EBM 2.1 Windows client (WPF) with the visual
language of the Smart Invoice mockup, adapted to Rwanda (TIN, RWF, VAT 18%,
RRA VSDC).

## Features in this iteration

- **Login** with device TIN, user ID and password (demo: `admin` / `1234`).
- **Dashboard** with sales, invoices, pending VSDC submissions, credit notes,
  VAT collected, stock levels and recent transactions.
- **Sales Management**: issue invoices, apply 18% VAT-inclusive tax buckets
  (A/B/C/D), value and partial credit notes, modify/delete unsent invoices,
  submit receipts to RRA (simulated VSDC queue), Z report and CSV sales report.
- **Item Management**, **Customer Management** and **Stock Management** with
  full create / edit / delete flows and stock adjusted by sales and credits.
- **Environment**: user management, change password, system settings
  (configurable VSDC server URL, taxpayer/branch/device identity) and
  reference code lists (currencies, units, payment & tax codes).
- **Purchase & Import Management** views for supplier invoices and customs
  declarations.
- Local persistence through `shared_preferences` (JSON snapshots) with seeded
  demo data on first launch.

## Demo accounts

| User ID | Password | Role          |
|---------|----------|---------------|
| admin   | 1234     | Administrator |
| cashier | 1234     | Cashier       |

## Project layout

```
lib/
  core/        theme tokens, formatters, tax engine, navigation model
  data/        AppStore (ChangeNotifier) + StoreScope + demo seed
  models/      sale, item, customer, user, settings, purchase models
  shared/      reusable widgets (cards, tables, dialogs, inputs)
  features/    auth, shell, dashboard, sales, items, customers,
               environment, operations
test/          tax engine and store business-rule tests
```

## Planned next phases

- Drift + SQLite (SQLCipher) local database mirroring the 27 EBM tables.
- Real VSDC HTTP client (selectInitInfo, saveTrnsSales, signing with
  HMAC-SHA1 + AES, receipt QR, offline upload queue, OTP cancellation).
- ESC/POS / OS receipt printing and PDF exports.
- English / French / Kinyarwanda localization.

## Run

```bash
flutter pub get
flutter run -d chrome    # or -d windows / -d android
flutter test
flutter analyze
```
