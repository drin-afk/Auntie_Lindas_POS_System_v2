# Auntie Linda's POS System — Features & Change Log

This document tracks all features, architectural standards, and chronological changes implemented in the **Auntie Linda's POS System**.

> **Note for Developers and AI Agents:** This file must be updated with every new feature, design adjustment, bug fix, or schema change made to the codebase.

---

## 1. System Overview & Technology Stack

- **Framework:** Flutter (Material 3) & Dart
- **State Management:** Riverpod 2.6 (StateNotifier, StateProvider, Provider)
- **Routing & Navigation:** GoRouter with smooth POS micro-transitions
- **Typography & Theming:** Google Fonts (`League Spartan` headings & `Poppins` body), custom bakery palette (`Maroon: #5E0E10`, `Orange: #E8963F`, `Brown: #7A4A12`, `Caramel: #D9A06B`, `Cream: #F6EFEA`)
- **Financial Arithmetic:** Integer minor units (`centavos`), zero floating-point math
- **Architecture:** Feature-driven modular Clean Architecture (`core`, `auth`, `cart`, `cashier`, `custom_orders`, `menu`, `admin`)
- **Testing:** Comprehensive test suite with unit, widget, and business logic tests in `test/widget_test.dart`

---

## 2. Core Features Breakdown

### 2.1 Authentication & Shift Security
- **Role-Based Access Control (RBAC):** Permissions for `Admin`, `Manager`, and `Cashier`.
- **Dual Sign-In Modes:** Full username/password credentials mode + Quick PIN touchscreen numeric keypad.
- **Cryptographic Security:** PBKDF2/SHA-256 password hashing with constant-time string comparison.
- **Anti-Brute Force Lockout:** Automatically locks terminal for 60 seconds after 5 consecutive failed attempts; supports supervisor override PIN.
- **Cashier Shift Sales & Log-Out Modal:** Confirm dialog shows active cashier profile, completed transaction count, and live **Total Shift Sales** in PHP before ending the shift.

### 2.2 Menu, Product Catalog & Per-Option Inventory
- **Category Filter:** Cakes, Bread & Pastry, and Drinks.
- **Batch Tracking (FIFO / FEFO):** Products track batch IDs, baking timestamps, remaining quantities, and expiry status (`Fresh`, `Expiring Soon`, `Expired`, `Depleted`).
- **Interactive Horizontal Product Pop-up:** Tapping any product opens an interactive dialog displaying image, category, variant selectors, dynamic price calculation, and quantity stepper.
- **Per-Option Variant Stock Tracking:**
  - Individual stock counts tracked per option (e.g., *Carrot Cake Sliced* vs *Carrot Cake Whole*).
  - A product card **does not disable entirely** if only one option is out of stock.
  - Sold-out options display an orange banner (e.g., `Whole sold out`) with struck-through labels and disabled selection in the dialog.
  - The card only turns grey (`Out of stock` / `UNAVAILABLE`) when **all** options are depleted.
- **Non-Stacking Single Stock Alert:** Replaced standard stacked snackbars with a top-sliding `StockAlert` notification card that updates in-place if tapped repeatedly.

### 2.3 Cart & Order Panel
- **Basket Line Items:** Shows product name, variant pill, batch ID, unit price, quantity, and line total.
- **Stock Guard Stepper:** Quantity increments validate against real-time remaining stock (considering other lines in the cart).
- **Streamlined Workflow:** Removed redundant payment buttons and expandable notes from the main panel for a cleaner, professional checkout layout.
- **Discounts:** Senior / PWD 20% discount with exact centavo math.
- **Order Staging / Hold Orders:** Temporarily park orders and retrieve them later.

### 2.4 Checkout & Multi-Channel Payment Processing
- **Payment Methods:**
  - **CASH:** Touch keypad tender entry, capped at **₱1,000,000.00** (`100,000,000` centavos) to avoid overflow, with automatic change calculation.
  - **GCASH:** Electronic wallet transaction recording with manual reference number entry.
  - **MAYA:** Electronic wallet transaction recording with manual reference number entry.
  - **MARIBANK:** Electronic wallet transaction recording with manual reference number entry.
- **Clean Input Flow:** Removed fake auto-fill reference numbers and shuffle buttons; requires genuine cashier entry or manual validation.
- **Automatic Inventory Updates:** Deducts batch quantities and product/variant stock immediately on order completion.
- **Digital Receipts & Voids:** Full transaction history with receipt reprinting and transaction voiding (which automatically restores deducted stock back to its respective batch and variant).

### 2.5 Custom Orders Management
- **Dedicated Orders Dashboard:** Filter and search custom cake and pastry orders.
- **Cashier Attribution:** Every order records and displays the recording cashier (`Placed by: <Name> (<Code>)`), allowing team visibility across shifts.
- **Interactive Status Dropdown:** Downward-opening popup menu directly on table rows and in the details panel to switch between:
  - `In progress` (Yellow)
  - `Ready` (Green)
  - `Picked-up` (Blue)
- **Edit Custom Order:** Comprehensive dialog allowing modifications to customer info, contact number, details, pickup date/time, total, deposit, and status.
- **Delete Order:** Styled modal with order summary confirmation to delete or cancel custom orders.

### 2.6 Admin Suite
- **Products Management (Catalog Master Data):** Dedicated catalog management suite featuring Add/Edit product modal forms, single or multi-variant pricing, image asset picker, category/status filter pills, and deletion guards. Stock modifications are strictly decoupled from catalog editing to protect FIFO batch and audit log integrity.
- **Stocks & Batch Inventory Management:** Dedicated bakeshop inventory control panel (`/admin/stocks`) with 3 integrated views (`Stock Levels & Batches`, `FIFO Batch & Shelf-Life`, and `Inventory Movement Log`), exact integer-centavo retail valuation KPIs, per-variant stock pills, spoilage/damage/audit adjustments, and batch expiry write-offs.
- **Transactions & Official Receipts Management:** Full transaction & settlement control center (`/admin/transactions`) with 3 integrated views (`All Transactions & Receipts`, `Payment & Channel Settlement`, and `Transaction Audit Trail`), idempotency duplicate-submission protection, Full & Partial Refunds with optional FIFO restock vs. spoilage write-off, Receipt Voids with automatic batch stock restoration, and E-Wallet Reference Reconciliation (`GCash`, `Maya`, `MariBank`).
- **Users & Staff Management (RBAC & Security Control Center):** Full POS employee & security administration suite (`/admin/users`) with 3 integrated views (`Staff Directory & Profiles`, `Roles & Permission Matrix`, and `Security & Access Audit Log`), salted HMAC-SHA256 password & 4-digit Quick PIN provisioning/reset, shift assignment, live per-employee sales & order attribution metrics, granular RBAC permission overrides, account suspension/activation with last-admin protection, and terminal lockout reset.
- **Sales Reports & Analytics:** Computes total gross sales, net sales, transaction counts, and trend percentage differences.
- **Offline-First Backend & Cloud Sync Engine (`lib/core/backend/` & `supabase/migrations/`):** Full PostgreSQL schema & ACID RPC stored procedures (`process_pos_sale`, `void_or_refund_transaction`), Row-Level Security (RLS), atomic local disk persistence (`LocalPosStore`), idempotent offline mutation queue (`SyncOutboxItem`), and Riverpod synchronization controller (`PosSyncController`).

---

## 3. Chronological Change Log

### [v2.2.1] - 2026-12-04
#### Added
- **Student-Friendly Code Documentation (`CODE_DOCUMENTATION.md`):** Added a plain-language guide covering the 4-layer architecture, folder structure, integer-centavo math, Riverpod state management, FIFO batch inventory, offline-first sync, module-by-module function reference, and defense Q&A cheat sheet.
- **Non-Technical User Manual (`USER_MANUAL.md`):** Added a step-by-step bakeshop operations manual for Cashiers, Managers, and Admins.
- **In-Code Documentation Comments:** Added Effective Dart `///` doc comments and beginner-friendly inline comments to `cart_controller.dart`, `custom_orders_providers.dart`, `menu_providers.dart`, and `reports_providers.dart`.

#### Changed / Improved
- **Supabase Cloud Connection (`backend_config.dart`, `.vscode/launch.json`):** Configured default publishable Supabase URL/key and added `--dart-define-from-file=database_connection.json` to all VS Code launch configurations.
- **Android Build Compatibility (`android/settings.gradle.kts`):** Upgraded Android Gradle Plugin `9.1.0` → `9.1.1` for release APK builds.

### [v2.2.0] - 2026-11-05
#### Added & Fixed
- **Phone-Responsive Confirm Log-Out & POS Modals (`side_rail.dart`, `product_form_dialog.dart`, `restock_dialog.dart`, `stocks_management_page.dart`, `transactions_management_page.dart`, `pos_success_dialog.dart`, `main.dart`):**
  - Fixed the `Confirm Log-Out` modal (`showLogoutConfirmDialog` in [`side_rail.dart`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/cashier/presentation/side_rail.dart#L15-L255)) on phone viewports: reduced horizontal dialog `insetPadding` (`14px`), wrapped the `Cashier` (`System Admin (Admin • ADM-002)`) and `Completed Orders` values inside `Expanded` + right-aligned `FittedBox(fit: BoxFit.scaleDown)` so long names/roles never overflow, and wrapped the `Cancel` / `Log Out` button labels in `FittedBox` so `Log Out` stays on a single horizontal line.
  - Upgraded `ProductFormDialog`, `RestockDialog`, `_StockAdjustDialog`, `_BatchPullDialog`, `_ProductBatchesDialog`, `_BatchFreshnessDialog`, `_VoidTransactionDialog`, `_RefundTransactionDialog`, `_TransactionDetailsAndVerifyDialog`, `PosSuccessDialog`, and `_WelcomeLoginDialog` with compact phone `insetPadding`, scrollable bodies, and responsive field stacking.
- **Phone-Responsive Staff Profile & RBAC Dialogs (`users_management_page.dart`):**
  - Redesigned [`_UserFormDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart#L3187-L3955) (*Edit Staff Profile* / *Add New Staff Member*), [`_ResetCredentialsDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart#L3968-L4260), [`_UserPermissionsDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart#L4262-L4520), [`_ToggleUserStatusDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart#L4522-L4655), and [`_DeleteUserConfirmDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart#L4657-L4765) for phone screens (`< 620px`): widened modal inset padding (`horizontal: 12`), converted cramped 3-column role cards into clean vertical icon+title badges (`FittedBox`, `maxLines: 1`) so role names never wrap letter-by-letter, stacked Full Name / Contact / Email / Switch toggles cleanly, and wrapped the `Save Profile Changes` action button in `Flexible` + `FittedBox` so it never overflows the dialog border.
- **Built-In Live Phone Emulator Preview Shell (`phone_emulator_shell.dart`, `main.dart`):**
  - Added [`PhoneEmulatorShell`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/core/widgets/phone_emulator_shell.dart#L65-L300) wrapping the application router so developers/admins running on desktop or tablet (`>= 760px`) can click the bottom-left **Phone Preview** floating button to instantly frame and test the app inside realistic phone dimensions (`iPhone 15 Pro 393×852`, `Samsung Galaxy S24 360×780`, `Google Pixel 8 412×915`, `Compact Phone SE 375×667`, `iPad Mini 1024×768`) with 1-tap **Rotate (Portrait/Landscape)** without compiling or downloading an APK.
- **Zero-Hassle Automatic Internet Sync Across Phones (`pos_sync_controller.dart`, `supabase_pos_gateway.dart`, `cloud_sync_dialog.dart`, `001_pos_schema_and_rpcs.sql`):**
  - Enabled **out-of-the-box automatic internet cloud sync** (`autoSyncEnabled: true` by default on shared store channel `auntie-linda-main`) so both the Store Phone and the Remote Admin Phone automatically push and pull transactions, refunds/voids, stock movements, custom orders, and catalog changes over the internet every 8 seconds with **zero account creation, zero API keys, and zero manual setup required**.
  - Also supports optional enterprise Supabase PostgreSQL (`public.pos_cloud_snapshots`) via [`CloudSyncStatusPill`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/core/widgets/cloud_sync_dialog.dart#L34-L128) and [`showCloudSyncSettingsDialog`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/core/widgets/cloud_sync_dialog.dart#L130-L135).
- **Enabled Users & Staff Management Navigation Across Mobile & Tablet (`admin_rail.dart`, `users_management_page.dart`):**
  - Enabled the `Users` (`/admin/users`) route in [`AdminRail`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/admin_rail.dart#L10-L108) (`_built` set) and added the `Users` tab (`Icons.people_alt_rounded`, `/admin/users`) to [`AdminBottomNavBar`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/admin_rail.dart#L111-L248) so `Users & Staff Management` is directly accessible on both mobile phones and tablets.
  - Upgraded [`UsersManagementPage`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/users_management_page.dart) with responsive `LayoutBuilder` adaptation (`isPhone < 760px`, `isCompact < 980px`), `AdminBottomNavBar` integration on phones, a 2×2 KPI summary grid on compact screens, horizontal scroll wrappers for wide tables, and a modal bottom-sheet Staff Inspector (`_showMobileUserInspectorSheet`) when tapping a staff member on phones.
- **Custom Auntie Linda's Bakeshop Launcher Icons (`android/app/src/main/res/`):**
  - Generated standard, round, and Android 8.0+ Adaptive Icon foregrounds from `assets/images/logo.png` with matching warm cream background (`#DCCAB7`).
- **Full-Size Phone-Compatible Filter & Search Toolbar (`transactions_management_page.dart`):**
  - Replaced the single-row `FittedBox(fit: BoxFit.scaleDown)` toolbar in [`TransactionsManagementPage`](file:///c:/Users/ading/Desktop/School_Files/Auntie_Lindas_POS_System/lib/features/admin/presentation/transactions_management_page.dart#L737-L1159) (which shrank channel pills, search bar, and `Status: All` dropdown to microscopic size on phone screens) with a two-row full-size layout: Row 1 renders horizontally scrollable, touch-friendly `_TxnFilterChip` pills (`padding: 15×9.5`, `fontSize: 13.5`, `icon: 17px` — never scaled down), and Row 2 renders a full-width `44px`-tall Search input alongside a `44px`-tall `Status: All` / `Event: All` dropdown and `Reset` button.
  - Added `_openMobileInspectorSheet` so tapping any transaction row on phone/compact screens (`< 1040px`) opens `_TransactionInspectorCard` in an interactive modal bottom sheet.

### [v1.9.0] - 2026-10-24
#### Added
- **Transactions & Official Receipts Management Suite (`TransactionsManagementPage`, route `/admin/transactions`):**
  - Enabled the `Transactions` navigation tab in `AdminRail` and registered `/admin/transactions` in `GoRouter`.
  - **KPI Summary Cards:** Real-time metrics in exact integer centavos (`formatPeso`) for Net Settled Sales & Average Ticket Size, Cash vs. E-Wallet Split & Pending Reference Verifications, Senior/PWD Discounts Granted, and Voids & Refunds.
  - **Master-Detail Split Workspace (`All Transactions & Receipts`):**
    - **Left Scannable Ledger Table:** Clean 5-column layout (`OFFICIAL RECEIPT & TIME`, `CUSTOMER & CASHIER`, `ORDER SUMMARY`, `PAYMENT`, `NET TOTAL`) with active row highlight (`selectedTransactionIdProvider`) and status indicators (`COMPLETED`, `REFUNDED`, `VOIDED`).
    - **Right Live Receipt Inspector Card (`_TransactionInspectorCard`):** Displays the selected receipt's full line items & FIFO batches, subtotal/discount/refund/net settled breakdown, a 1-tap `1-Tap Verify E-Wallet Reference` button for unverified digital payments, supervisor audit banner, and touch-friendly action buttons (`View / Print Official Receipt`, `Edit / Ref`, `Refund`, `Void`).
  - **Payment & Channel Settlement & Audit Trail Views:**
    - `Payment & Channel Settlement`: Per-channel settlement reconciliation cards (`CASH`, `GCASH`, `MAYA`, `MARIBANK`) and an **E-Wallet Reference Verification Queue** for 1-tap reference reconciliation.
    - `Transaction Audit Trail`: Full security and financial audit ledger (`TransactionAuditLog` & `transactionAuditLogsProvider`) tracking `Sale Recorded`, `Transaction Voided`, `Full Refund Issued`, `Partial Return / Refund`, `Payment Ref Verified`, `Official Receipt Reprinted`, and `Customer / Notes Updated`.
  - **1-Tap Item-Level Partial Refund Chips (`_RefundTransactionDialog`):**
    - Added interactive `Quick Select Item to Refund` chips so staff can tap any purchased line item during a partial return to auto-fill its exact PHP amount and return reason without manual math.
- **Enhanced Transaction Domain & Controller Functions (`cart.dart`, `cart_controller.dart` & `receipt_dialog.dart`):**
  - Added idempotency duplicate-submission protection (`idempotencyKey`) to `TransactionsController.recordTransaction`.
  - Added `refundTransaction` supporting both Full and Partial PHP refunds with configurable FIFO inventory restoration (`restockItems`) vs. spoilage write-off.
  - Added `verifyOrUpdatePaymentRef` and `updateTransactionNotes` for e-wallet settlement reconciliation and receipt metadata updates.
  - Upgraded the Cashier **Receipts & Payments Log** modal (`_TransactionsHistoryDialog`) with 1-tap status/channel filter chips (`All`, `Completed`, `Cash`, `E-Wallet / Bank`, `Refunded / Voided`) and custom POS supervisor PIN modal styling.
  - Enhanced `ReceiptDialog` to render `OFFICIAL RECEIPT (REFUNDED)` and display audit metadata (`Authorized By`, `Audit Reason`, `Refunded Amount`, and `Net Settled`).

### [v1.8.0] - 2026-10-24
#### Added
- **Stocks & Batch Inventory Management Panel (`StocksManagementPage`, route `/admin/stocks`):**
  - Enabled the `Stocks` navigation tab in `AdminRail` and registered `/admin/stocks` in `GoRouter`.
  - **KPI Summary Cards:** Real-time store-wide metrics for Total Units in Stock, Retail Stock Valuation (in exact integer centavos via `formatPeso`), Low & Out-of-Stock Alerts (`≤ 5 units`), and Near Expiry FIFO Batches.
  - **3-View Workspace Switcher:**
    1. `Stock Levels & Batches`: Interactive product inventory table with HD thumbnail (`ProductImageView`), SKU & category badges, per-variant stock pills (`Sliced`, `Tub`, `Whole`, etc.), active FIFO batch & shelf-life indicator, retail valuation, and 1-tap `Restock`, `Adjust`, and `Inspect Batches` actions.
    2. `FIFO Batch & Shelf-Life`: Prioritized batch monitor sorting `Expiring Soon` batches first, with remaining/baked progress bars, `Flag Near Expiry` toggle, and 1-tap `Pull` (batch write-off with automatic spoilage log).
    3. `Inventory Movement Log`: Full audit ledger (`StockMovementLog` & `stockMovementsProvider`) tracking `Fresh Batch (Bake-In)`, `Spoilage / Expired`, `Damaged / Crushed`, `Quality / Sample Pull`, `Audit Shortage (-Qty)`, and `Audit Surplus (+Qty)` with timestamps, staff attribution, stock delta, and peso value impact.
  - **Professional Confirmation Pop-Ups:** Integrated `showPosSuccessDialog` across Fresh Batch Restocks, Stock Adjustments/Write-Offs, and Batch Expiry Pulls.

#### Changed / Improved
- **Strict Separation of Catalog (`Products`) vs. Inventory (`Stocks`):**
  - Removed the `Restock` button from `ProductsManagementPage` (`lib/features/admin/presentation/products_management_page.dart`) so the Products panel focuses exclusively on catalog maintenance (`Edit` and `Delete`).
  - Removed editable stock inputs when editing an existing product in `ProductFormDialog` (`lib/features/admin/presentation/product_form_dialog.dart`), preserving existing stock counts and directing all restocking/adjustments to the **Stocks** panel so FIFO batches and `StockMovementLog` audit records are never bypassed.

### [v1.7.0] - 2026-10-24
#### Added
- **HD Product Photo Upload & Camera Capture:**
  - Added `ProductPhotoService` with `image_picker` integration allowing staff to upload product photos from device storage/gallery or capture bakery items instantly with the tablet camera.
  - Automatically resizes high-resolution camera images down to crisp HD (max 1024x1024, 92% quality) to optimize memory and maintain lightning-fast POS rendering.
  - Automatically persists uploaded product images into `<app_documents>/product_photos/` so photos survive application cache clearing.
- **Universal Product Image View (`ProductImageView`):**
  - Created a unified, high-performance image widget that seamlessly handles bundled bakery assets, local storage image files, network URLs, and graceful fallback placeholders with Auntie Linda's bakery styling.
  - Replaced hardcoded `Image.asset` calls in `ProductCard`, `ProductsManagementPage`, and `item_edit_dialog.dart` with `ProductImageView` and `getProductImageProvider`.
- **Live "Exact Product Panel / Box Preview" in Add/Edit Product Modal:**
  - Added an interactive live cashier card preview directly inside `ProductFormDialog`.
  - Dynamically displays the exact 1:1 aspect ratio, SKU badge, stock badge, product name, and price in real-time as the user types.
  - Added confirmation badge (`Exact Panel Fit` • `HD Auto-Resized (1:1 Fit)`) giving staff visual assurance of how the product will appear in the cashier grid.
- **Expanded Bakery Asset Presets:**
  - Added full presets for Carrot Cake, Strawberry Cake, Cookies & Pastry, Matcha & Drinks, and Auntie Linda's Default Logo, alongside custom photo upload.
- **Automated Tests:**
  - Added automated widget tests in `test/widget_test.dart` verifying `ProductImageView` placeholder fallbacks, provider resolution, and photo dialog controls.

### [v1.6.0] - 2026-10-24
#### Added
- **Full Product Management Suite (`ProductFormDialog` & `RestockDialog`):**
  - Built `ProductFormDialog` allowing administrators to create and edit products with validated names, SKUs, category selection, shelf-life, active toggle, and image thumbnail selection.
  - Added support for both **Single Price & Stock** items and dynamic **Multi-Variant / Multi-Option** configurations (label, price in PHP, individual stock, and add/remove variant controls).
  - Built `RestockDialog` providing quick +5, +10, +20, +50 batch restocking directly from the management table rows with automatic FEFO batch creation.
  - Added interactive category filter pills (`All Categories`, `Cakes`, `Bread & Pastry`, `Drinks`) and status pills (`All`, `Active`, `Low Stock`, `Out of Stock`, `Inactive`).
  - Added live catalog summary stats counter (e.g. `12 items in catalog • 2 low stock • 1 out of stock`).
  - Upgraded table actions with smooth, responsive `Restock`, `Edit`, and `Delete` action pills with fitted layout protection.
- **Commercial Custom Date Range & Cut-off Presets (`ReportPeriod.custom`):**
  - Added `ReportPeriod.custom` to `SalesReport` domain model and `[ Custom ]` period chip to the sales panel.
  - Added `reportCustomRangeProvider` in `reports_providers.dart` supporting arbitrary start-to-end date spans via `showDateRangePicker`.
  - Added 1-tap Philippine payroll/accounting cut-off quick preset chips:
    - `[ Last 3 Days ]`
    - `[ Last 7 Days ]`
    - `[ 1st–15th Cut-off ]`
    - `[ 16th–End Cut-off ]`
  - Added adaptive trend charts that scale dynamically: daily breakdown for intervals under 7 days, or equal segmented buckets for longer periods.
- **Interactive Sales Date Picker & Calendar Navigation:**
  - Added `reportSelectedDateProvider` in `reports_providers.dart` allowing managers/admins to pick any custom date.
  - Added branded bakeshop date picker dialog modal (`showDatePicker` styled with `#5E0E10` maroon and `#E8963F` orange).
  - Tapping the date badge opens the calendar picker to view historical sales for that chosen day, week, or month.
  - Added a one-tap `Reset to Today` button that appears whenever a historical date is selected.
  - Dynamically computes period-aligned date ranges and metrics based on the chosen date.
- **Dynamic Date Range Display:**
  - Added `dateRange` metadata to `SalesReport` domain model.
  - Added a stylized calendar badge under the "Sales Report" header displaying the active time span (e.g. `Today, Oct 24, 2026`, `Oct 18 – Oct 24, 2026`, `Oct 1 – Oct 31, 2026`).
- **Donut Chart Center Metric:**
  - Added center metric support (`centerValue` and `centerLabel`) to `DonutChart`.
  - Displays live total units sold (e.g., `830 Units Sold`) inside the donut hole using `GoogleFonts.leagueSpartan`.
- **Bar Chart Value Labels & Responsive Axis:**
  - Formatted compact peso values (`_compactPeso`) directly above each bar (e.g., `₱4.1M`, `₱4.35M`, `₱85k`).
  - Added clean compact Y-axis step formatting (`_compactAxisValue`).
  - Added widget tests validating date range rendering, 4 best-seller legend items, period switches, and donut center metrics.

#### Fixed
- **Product Management White Screen Layout Error:**
  - Resolved `RenderFlex` infinite width layout exception in `ProductsManagementPage` triggered by `FilledButton.icon` (`+ Add Product`) inheriting `minimumSize: Size(double.infinity, 52)` from the global theme inside an unconstrained horizontal flex `Row`.
  - Added explicit `minimumSize: const Size(0, 52)` to `+ Add Product` and `minimumSize: const Size(120, 44)` to the Delete confirmation dialog button, preventing infinite width propagation.
  - Updated widget tests in `test/widget_test.dart` to test under `theme: buildTheme()` ensuring regression-free button layout across all dialogs and panels.

#### Changed / Improved
- **Best-Selling Products 4th Item Display:**
  - Refactored `_BestSellers` list spacing to use `Expanded` with `MainAxisAlignment.spaceEvenly` instead of rigid spacers, guaranteeing all top 4 products (including `Choco Chip Cookies`) are fully visible without clipping.
  - Enhanced product items to show both quantity and percentage share (e.g., `280 pcs (34%)`).
- **Chart Margin & Cut-off Label Fixes:**
  - Expanded `BarChart` canvas margins (`left: 56.0`, `bottom: 32.0`, `top: 26.0`) to eliminate X-axis label clipping (`Wk 1`, `Wk 2`, etc.) and prevent Y-axis numerical truncation.
- **KPI Card Delta Layout Safety:**
  - Wrapped `_Kpi` percentage change deltas with `FittedBox` to prevent horizontal render overflow across varying tablet screen dimensions.
  - Increased card background opacity to `.93` for better readability against the bakery background.

### [v1.5.0] - 2026-10-22
#### Added
- **Per-Option Stock Tracking (`ProductVariant.stock`):**
  - Added optional individual stock tracking on `ProductVariant` in `product.dart`.
  - Added `tracksVariantStock`, `stockFor(v)`, `isOptionSoldOut(v)`, and `soldOutOptions` helpers on `Product`.
  - Added option-specific stock deduction (`deductStock(..., variantLabel: ...)`) and restoration (`restoreStock(..., variantLabel: ...)`).
  - Seeded cake and pastry variants with distinct stock levels (e.g. *Strawberry Cake Whole: 0*, *Sliced: 10*).
- **Smart Product Card Status:**
  - Product card now shows orange `Whole sold out` badge when only some options are depleted.
  - Variant chips on the card display strikethrough text and `Sold out` state.
  - Card only locks to `Out of stock` / `UNAVAILABLE` when all options are exhausted.
- **Pop-up Option Sold-Out Handling:**
  - Disabled sold-out items in `_OptionPillDropdown` with strikethrough styling and a red `Sold out` badge.
  - Pre-selects the first available option rather than defaulting to an out-of-stock one.
- **Single-Instance Non-Stacking `StockAlert`:**
  - Built `StockAlert` overlay notification widget sliding down from the top.
  - Replaced duplicate `ScaffoldMessenger` snackbars in menu, cart stepper, and product pop-up.
- **Comprehensive Change Log (`CHANGELOG.md`):**
  - Created centralized living document to track all POS system features and ongoing revisions.

#### Changed / Improved
- **Edit Custom Order:**
  - Made the "Edit Order" button in `CustomOrderDetailsPanel` open `NewCustomOrderDialog(existingOrder: order)` pre-filled with data.
  - Added option to update status, customer details, schedule, pricing, or delete the order with a styled POS modal.
- **Modal Dialog Redesign:**
  - Replaced raw Flutter `AlertDialog` with custom-styled POS modal (`420px` width, `#F6EFEA` background, `#D99A5B` border, side-by-side action buttons) to prevent button stretching.
- **Interactive Custom Order Status:**
  - Replaced static status chips with interactive downward-opening `CustomOrderStatusDropdown` (`PopupMenuButton` with `PopupMenuPosition.under`) on the table and details panel.

---

### [v1.4.0] - 2026-10-22
#### Added
- **Cashier Attribution for Custom Orders:**
  - Added `cashierName`, `cashierCode`, and `userId` fields to `CustomOrder`.
  - Automatically captures the logged-in cashier's identity when creating orders.
  - Displays `Placed by: <Name> (<Code>)` badge in custom orders list and details panel.
- **Log-Out Shift Summary Modal:**
  - Added confirmation dialog on log-out displaying completed transactions count and live **Total Shift Sales**.

#### Changed / Improved
- **Expanded E-Wallet Providers:**
  - Added `MAYA` and `MARIBANK` alongside `GCASH` and `CASH`.
  - Removed auto-fill dummy reference numbers and shuffle button.
- **Cash Limit Protection:**
  - Enforced a maximum cash tender limit of **₱1,000,000.00** (`100,000,000` centavos) to eliminate integer overflow risk.
- **Order Panel Cleanup:**
  - Removed redundant payment chips and collapsible notes from `OrderPanel`, consolidating payment choice exclusively into the Place Order checkout dialog.
- **Search Bar Cleanup:**
  - Removed unused QR scan icon from the menu product search bar.

---

### [v1.3.0] - 2026-10-21
#### Added
- **Item Order Pop-up Dialog (`_ProductOrderPopup`):**
  - Tap-to-customize horizontal popup for products with drink split selectors (Size + Temp) and pastry variant dropdowns.
  - Replaced inline card variant selection with focused configuration window.
- **Micro-Animations & Transitions:**
  - Added smooth 180ms fade and subtle scale route transitions between POS views.
  - Added `AnimatedSwitcher` on the custom order details panel.

#### Changed / Improved
- **Downward Dropdowns:**
  - Migrated variant and discount pickers from jumping `DropdownButton` to strictly downward `PopupMenuButton` (`position: PopupMenuPosition.under`).
- **Discount Structure:**
  - Simplified discount options to `None (0%)` and `Senior / PWD (20%)`.

---

### [v1.2.0] - 2026-10-21
#### Added
- **Batch Tracking (FIFO / FEFO):**
  - Linked batches with expiration tracking, auto-deduction of oldest batches first, and stock restoration on receipt void.
- **Receipt Dialog & Transaction History:**
  - Added digital printable receipt preview and transaction voiding with supervisor/cashier audit trail.

---

### [v1.1.0] - 2026-10-21
#### Added
- **Quick PIN Touchpad:**
  - Added 4-digit PIN authentication with dedicated onscreen keypad.
- **Brute-Force Lockout:**
  - Implemented 5-attempt failure limit and lockout countdown.

---

### [v1.0.0] - 2026-10-20
#### Added
- Initial project architecture, Flutter setup, Riverpod integration, and core POS catalog/cart foundation.
