# Auntie Linda's Bakeshop — Point of Sale (POS) & Inventory System (Production Edition v2.2.0)

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.3%2B-0175C2?logo=dart&logoColor=white)
![State Management](https://img.shields.io/badge/State-Riverpod%202.6-2D79C7)
![Navigation](https://img.shields.io/badge/Routing-GoRouter%2014.x-00B4AB)
![Backend](https://img.shields.io/badge/Database-Supabase%20PostgreSQL%20%2B%20Local%20JSON-3ECF8E?logo=supabase&logoColor=white)
![Architecture](https://img.shields.io/badge/Architecture-Clean%20Feature--First-5E0E10)

An offline-first, mobile- and tablet-responsive **Point of Sale (POS) and Batch Inventory Management System** built with **Flutter**, **Riverpod**, and **Supabase PostgreSQL** for **Auntie Linda's Bakeshop, Cakes & Cafe**.

Engineered around **Feature-First Clean Architecture**, **FEFO/FIFO Bakery Batch Tracking**, **Role-Based Access Control (RBAC)**, **Idempotent Offline Synchronization**, and **Exact Integer Minor-Unit (`centavos`) Financial Arithmetic** to guarantee zero floating-point rounding discrepancies during checkout, refunds, and financial reporting.

---

## Table of Contents

1. [System Highlights & Key Capabilities](#1-system-highlights--key-capabilities)
2. [Architecture & Engineering Standards](#2-architecture--engineering-standards)
3. [Database Schema, ERD & Supabase RPCs](#3-database-schema-erd--supabase-rpcs)
4. [Role-Based Access Control (RBAC) & Demo Credentials](#4-role-based-access-control-rbac--demo-credentials)
5. [Project Directory Structure](#5-project-directory-structure)
6. [Getting Started, Simulator & Cloud Setup](#6-getting-started-simulator--cloud-setup)
7. [Production Build & Deployment Guide](#7-production-build--deployment-guide)
8. [Quality Assurance & Automated Testing](#8-quality-assurance--automated-testing)
9. [Design & Database Artifacts](#9-design--database-artifacts)

---

## 1. System Highlights & Key Capabilities

### Terminal Authentication & Security (`lib/features/auth`)
- **Dual Authentication Modes:** Sign in using **Username & Password** or a touch-friendly **Quick 4-Digit Staff PIN** keypad.
- **Cryptographic Credential Verification:** Passwords and PINs are hashed using salted `HMAC-SHA256` (`PasswordHasher`) and verified in constant time to prevent timing attacks and username enumeration.
- **Brute-Force Lockout & Supervisor Override:** Automatically locks the terminal after 5 consecutive failed attempts. Authorized **Managers** and **Administrators** can immediately clear a terminal lockout via the **Supervisor PIN Override** modal.
- **Shift Sales Summary & Security Audit Log:** Displays a session confirmation dialog upon login (`Terminal ID`, `Employee Code`, `Role`, and `Auth Mode`), summarizes completed shift sales on logout, and records all authentication events in an inspectable audit trail.

### Cashier POS & Checkout Terminal (`lib/features/cashier`, `lib/features/cart`)
- **Touch-Optimized Product Catalog & Per-Option Inventory:**
  - Filter by category (*All*, *Cakes*, *Bread & Pastry*, *Drinks*) or stock/freshness state (*All Stock*, *In Stock*, *Low Stock*, *Near Expiry*).
  - Per-option variant stock tracking (*Sliced*, *Tub*, *Whole*, *Hot*, *Cold*) ensures a product card stays available if only one variant is sold out.
  - Instant search by product name, category, SKU (`CK-001`, `BP-001`, `DR-001`), or batch ID (`BTH-2610-01`).
- **Batch-Aware Basket & Hold/Recall Queue:**
  - Supports **Dine-In**, **Take-Out**, and **Pickup** fulfillment modes.
  - **Hold & Recall Order Queue:** Park active customer baskets and recall them in a single tap during peak counter hours.
  - **Senior / PWD 20% Discount** and custom discounts computed in exact integer centavos.
- **Multi-Channel Payment Settlement (`checkout_payment_dialog.dart`):**
  - **Cash Payments:** Touch numeric keypad, quick denomination buttons (`Exact`, `₱100`, `₱200`, `₱500`, `₱1,000`), live `change_amount` calculation, and under-tender validation.
  - **Digital Wallet Payments (`GCash`, `Maya`, `MariBank`):** Captures and validates wallet reference numbers (`payments.reference_no`) with 1-tap admin reconciliation.
- **Official Receipt, Refunds & Voids (`receipt_dialog.dart`):**
  - Generates sequential official receipt numbers (`OR-YYYYMMDD-XXXX`) with full itemization, batch traceability, discount breakdowns, and payment settlement details.
  - Supports **Supervisor PIN-Protected Transaction Voiding** and **Full / Partial Item-Level Refunds** with configurable FIFO batch restock vs. spoilage write-off.

### Custom Cake & Pickup Orders (`lib/features/custom_orders`)
- Manage made-to-order cakes and pastry boxes with customer contact details, cake specifications/dedications, pickup date & time, total price, deposit paid, computed balance due, cashier attribution, and lifecycle statuses (*In Progress*, *Ready*, *Picked-up*).

### Enterprise Admin Suite (`lib/features/admin`, `lib/features/reports`)
- **Sales Report Dashboard (`/admin`):** Compare *Daily*, *Weekly*, and *Monthly* gross revenue, net revenue, transaction volume, average ticket size, revenue trend charts, and top-selling product shares.
- **Products Management (`/admin/products`):** Full catalog CRUD with single or multi-variant pricing, image picker, category/status filters, and deletion guards.
- **Stocks & Batch Inventory Management (`/admin/stocks`):** 3 integrated views (*Stock Levels & Batches*, *FIFO Batch & Shelf-Life*, and *Inventory Movement Log*), retail valuation KPIs, restocking, spoilage/damage write-offs, and batch expiry controls.
- **Transactions & Official Receipts Management (`/admin/transactions`):** 3 integrated views (*All Transactions & Receipts*, *Payment & Channel Settlement*, and *Transaction Audit Trail*), E-wallet reference verification queue, full/partial refunds, and voids.
- **Users & Staff Management (`/admin/users`):** 3 integrated views (*Staff Directory & Profiles*, *Roles & Permission Matrix*, and *Security & Access Audit Log*), staff creation, credential resets, granular RBAC overrides, and last-admin protection.

### Offline-First Persistence & Multi-Device Cloud Sync (`lib/core/backend`)
- **Atomic Local Storage (`LocalPosStore`):** Persists catalog, batches, transactions, audit logs, custom orders, and the offline mutation outbox to `<app_documents>/pos_local_db/pos_state_v1.json` via atomic temp-file replacement.
- **Idempotent Cloud Synchronization (`PosSyncController` & `SupabasePosGateway`):** Synchronizes across devices via **Supabase PostgreSQL (`001_pos_schema_and_rpcs.sql`)** or the zero-setup cloud relay fallback.

---

## 2. Architecture & Engineering Standards

- **Feature-First Clean Architecture:** Domain models, state controllers (`StateNotifier`), backend sync services, and UI components are modularized by business capability under `lib/core/` and `lib/features/`.
- **Exact Integer Minor-Unit Financial Math (`lib/core/utils/money.dart`):**
  - All monetary values (prices, subtotals, discounts, deposits, tendered amounts, refunds, and change) are stored and computed in integer **centavos** (`₱180.00` = `18000`).
  - Floating-point (`double`) arithmetic is never used for financial calculations.
- **FEFO/FIFO Batch Inventory Integrity:** Completing a sale atomically deducts quantities from the selected or oldest active `ProductBatch` (`qty_remaining`), transitioning depleted batches automatically. Voiding or restocking a refunded transaction restores the exact quantities back to the batch.
- **Responsive Mobile & Tablet Layouts:** Adapts seamlessly between mobile phone screens (`< 760px` with bottom navigation and modal inspector sheets) and wide tablet/desktop terminals (`3-pane SideRail + Workspace + Inspector`). Includes an interactive `PhoneEmulatorShell` for instant viewport previewing on desktop/tablet.

---

## 3. Database Schema, ERD & Supabase RPCs

![Auntie Linda's POS Database ERD](database/erd.png)

The application domain models and PostgreSQL migration ([`supabase/migrations/001_pos_schema_and_rpcs.sql`](supabase/migrations/001_pos_schema_and_rpcs.sql)) map directly to the relational entities defined in [`database/erd.png`](database/erd.png):

| Database Table / ERD Entity | Primary / Foreign Keys & Core Columns | Domain Implementation |
| :--- | :--- | :--- |
| **`products`** & **`product_variants`** | `PK id`, `sku`, `name`, `category_id`, `base_stock`, `shelf_life_hours`, `price_centavos`, `stock` | `Product` & `ProductVariant` (`lib/features/menu/domain/product.dart`) |
| **`product_batches`** | `PK batch_id`, `FK product_id`, `baked_at`, `qty_baked`, `qty_remaining`, `status` | `ProductBatch` & `BatchStatus` (`lib/features/menu/domain/product.dart`) |
| **`stock_movement_logs`** | `PK movement_id`, `FK product_id`, `batch_id`, `movement_type`, `qty_delta`, `unit_value_centavos` | `StockMovementLog` (`lib/features/menu/presentation/menu_providers.dart`) |
| **`pos_transactions`** | `PK transaction_id`, `idempotency_key`, `user_id`, `receipt_no`, `subtotal_centavos`, `discount_amount_centavos`, `total_amount_centavos`, `refunded_amount_centavos`, `status` | `PosTransaction` (`lib/features/cart/domain/cart.dart`) |
| **`transaction_items`** | `PK item_id`, `FK transaction_id`, `FK product_id`, `batch_id`, `quantity`, `unit_price_centavos`, `line_total_centavos` | `CartItem` & `TransactionItemRecord` (`lib/features/cart/domain/cart.dart`) |
| **`payments`** | `PK payment_id`, `FK transaction_id`, `payment_method`, `amount_paid_centavos`, `change_amount_centavos`, `reference_no`, `verified` | `PaymentRecord` (`lib/features/cart/domain/cart.dart`) |
| **`transaction_audit_logs`** | `PK audit_id`, `FK transaction_id`, `receipt_no`, `audit_type`, `amount_impact_centavos`, `performed_by`, `authorized_by` | `TransactionAuditLog` (`lib/features/cart/domain/cart.dart`) |
| **`employees`** (`users`) | `PK id`, `employee_code`, `username`, `display_name`, `role`, `password_hash`, `pin_hash`, `active` | `AppUser` & `UserRole` (`lib/features/auth/domain/auth.dart`) |
| **`custom_orders`** | `PK id`, `customer_name`, `contact_no`, `details`, `pickup`, `total_centavos`, `deposit_centavos`, `status` | `CustomOrder` (`lib/features/custom_orders/domain/custom_order.dart`) |
| **`pos_cloud_snapshots`** | `PK store_id`, `payload (JSONB)`, `updated_by`, `updated_at` | `PosLocalSnapshot` (`lib/core/backend/sync_outbox_item.dart`) |

---

## 4. Role-Based Access Control (RBAC) & Demo Credentials

### Permission Matrix

| Capability | Cashier | Manager | Administrator |
| :--- | :---: | :---: | :---: |
| Access Cashier POS & Custom Orders | Yes | Yes | Yes |
| Apply Standard Discounts | Yes | Yes | Yes |
| Void / Refund Completed Transactions | Supervisor PIN | Yes | Yes |
| Authorize Terminal Lockout Override | No | Yes | Yes |
| View Sales Reports & Analytics | No | Yes | Yes |
| Manage Products, Batches & Inventory | No | Yes | Yes |
| Reconcile Transactions & E-Wallet Refs | No | Yes | Yes |
| Manage Staff Accounts & Permissions | No | No | Yes |

### Pre-Seeded Staff Accounts

| Role | Display Name | Username | Password | Quick 4-Digit PIN | Employee Code | Default Route |
| :--- | :--- | :--- | :--- | :---: | :---: | :--- |
| **Cashier** | Claire | `claire` | `password123` | `1234` | `CSH-001` | `/cashier` |
| **Cashier** | Cashier 1 | `cashier` | `cashier123` | `2222` | `CSH-002` | `/cashier` |
| **Manager** | Marco | `manager` | `manager123` | `5678` | `MGR-001` | `/admin` |
| **Administrator** | Auntie Linda | `linda` | `linda123` | `0000` | `ADM-001` | `/admin` |
| **Administrator** | System Admin | `admin` | `admin123` | `9999` | `ADM-002` | `/admin` |

---

## 5. Project Directory Structure

```text
Auntie_Lindas_POS_System_Production/
├── .github/
│   └── workflows/
│       └── ci.yml                           # GitHub Actions CI pipeline (analyze + test)
├── android/                                 # Android tablet/phone target & release signing config
├── assets/
│   └── images/                              # Brand logo, background, and bakery product photography
├── database/
│   ├── erd.png                              # Full Entity-Relationship Diagram (ERD)
│   ├── receipt_model_canva.pdf              # Vector PDF specification for thermal receipts
│   ├── receipt_model_canva.png              # PNG preview of the thermal receipt layout
│   └── receipt_model_canva.svg              # SVG specification of the thermal receipt layout
├── ios/                                     # iOS / iPadOS platform configuration
├── lib/
│   ├── core/
│   │   ├── backend/
│   │   │   ├── backend_config.dart          # Compile-time & runtime Supabase/Cloud configuration
│   │   │   ├── local_pos_store.dart         # Atomic JSON file storage engine
│   │   │   ├── pos_sync_controller.dart     # Riverpod bidirectional sync & outbox controller
│   │   │   ├── supabase_pos_gateway.dart    # Supabase PostgREST/RPC & Cloud Relay client
│   │   │   └── sync_outbox_item.dart        # Durable FIFO outbox item & snapshot serialization
│   │   ├── security/
│   │   │   └── password_hasher.dart         # Salted HMAC-SHA256 hashing & constant-time verification
│   │   ├── theme/
│   │   │   └── app_theme.dart               # Material 3 theme & Auntie Linda's color palette
│   │   ├── utils/
│   │   │   ├── money.dart                   # Integer-centavo Peso formatter & parser
│   │   │   └── product_photo_service.dart   # Product image picker & storage helper
│   │   └── widgets/
│   │       ├── app_background.dart          # Branded background container
│   │       ├── cloud_sync_dialog.dart       # Cloud sync status pill & configuration modal
│   │       ├── phone_emulator_shell.dart    # Live mobile viewport simulator frame
│   │       ├── pos_success_dialog.dart      # Confirmation feedback modal
│   │       ├── product_image_view.dart      # Resilient asset & file image renderer
│   │       └── stock_alert.dart             # Non-stacking top stock alert banner
│   ├── features/
│   │   ├── admin/
│   │   │   └── presentation/
│   │   │       ├── admin_rail.dart          # Admin side navigation rail & mobile bottom nav bar
│   │   │       ├── product_form_dialog.dart # Add/edit product & variant modal
│   │   │       ├── products_management_page.dart
│   │   │       ├── restock_dialog.dart      # FIFO batch restock modal
│   │   │       ├── stocks_management_page.dart
│   │   │       ├── transactions_management_page.dart
│   │   │       └── users_management_page.dart
│   │   ├── auth/
│   │   │   ├── domain/
│   │   │   │   └── auth.dart                # UserRole, Permission, AppUser, AuthSession, AuthException
│   │   │   └── presentation/
│   │   │       ├── auth_controller.dart     # Auth state notifier, lockout timer & staff CRUD
│   │   │       └── login_page.dart          # Credentials & Quick PIN login UI
│   │   ├── cart/
│   │   │   ├── domain/
│   │   │   │   └── cart.dart                # CartState, PosTransaction, PaymentRecord, AuditLog
│   │   │   └── presentation/
│   │   │       └── cart_controller.dart     # CartController, TransactionsController, HeldOrdersController
│   │   ├── cashier/
│   │   │   └── presentation/
│   │   │       ├── cashier_menu_page.dart   # Main POS terminal screen & catalog filters
│   │   │       ├── checkout_payment_dialog.dart # Cash keypad & E-Wallet settlement modal
│   │   │       ├── item_edit_dialog.dart    # Variant, batch, and quantity line editor
│   │   │       ├── order_panel.dart         # Active basket, fulfillment selector & summary panel
│   │   │       ├── product_card.dart        # Touch product card with code, batch & stock badges
│   │   │       ├── receipt_dialog.dart      # Official receipt preview & transactions history modal
│   │   │       └── side_rail.dart           # Cashier navigation rail & shift logout modal
│   │   ├── custom_orders/
│   │   │   ├── domain/
│   │   │   │   └── custom_order.dart        # CustomOrder model & status enum
│   │   │   └── presentation/
│   │   │       ├── custom_order_details_panel.dart
│   │   │       ├── custom_orders_page.dart
│   │   │       ├── custom_orders_providers.dart
│   │   │       └── new_custom_order_dialog.dart
│   │   ├── menu/
│   │   │   ├── domain/
│   │   │   │   └── product.dart             # Product, ProductVariant, ProductBatch, ProductCategory
│   │   │   └── presentation/
│   │   │       └── menu_providers.dart      # Seed catalog, FEFO/FIFO batch deduction & stock logs
│   │   └── reports/
│   │       ├── domain/
│   │       │   └── sales_report.dart        # SalesReport & ProductSaleShare models
│   │       └── presentation/
│   │           ├── charts.dart              # Custom trend line & donut chart painters
│   │           ├── reports_providers.dart
│   │           └── sales_report_page.dart
│   └── main.dart                            # Application root, GoRouter RBAC guard & Welcome dialog
├── linux/                                   # Linux desktop target
├── macos/                                   # macOS desktop target
├── supabase/
│   └── migrations/
│       └── 001_pos_schema_and_rpcs.sql      # PostgreSQL schema, RLS policies & ACID RPCs
├── test/
│   └── widget_test.dart                     # 27-test automated unit & widget test suite
├── web/                                     # Progressive Web App (PWA) target
├── windows/                                 # Windows desktop POS target
├── .env.example.json                        # Template for compile-time environment variables
├── CHANGELOG.md                             # Detailed feature & release history
├── PRODUCTION_ANALYSIS_REPORT.md            # Full Technology Stack & Production Readiness Report
└── pubspec.yaml                             # Dart/Flutter package configuration
```

---

## 6. Getting Started, Simulator & Cloud Setup

### Prerequisites
- **Flutter SDK:** `>=3.3.0 <4.0.0`
- **Target Device:** Android Phone/Tablet, Windows Desktop, or Web Browser

### Step-by-Step Setup

1. **Install dependencies:**
   ```powershell
   flutter pub get
   ```

2. **Configure environment variables (optional for Supabase Cloud Sync):**
   Copy `.env.example.json` to `.env.json` (which is gitignored) and populate your Supabase project credentials:
   ```powershell
   Copy-Item .env.example.json .env.json
   ```
   *(If you are using Supabase PostgreSQL, run [`supabase/migrations/001_pos_schema_and_rpcs.sql`](supabase/migrations/001_pos_schema_and_rpcs.sql) in your Supabase SQL Editor).*

3. **Run the application:**
   ```powershell
   flutter run --dart-define-from-file=.env.json
   ```

---

## 7. Production Build & Deployment Guide

### A. Android APK / App Bundle (Tablet & Mobile POS Terminals)
1. Copy `android/key.properties.example` to `android/key.properties` and configure your release keystore path and passwords.
2. Build the production APK or App Bundle:
   ```powershell
   flutter build apk --release --dart-define-from-file=.env.json
   # Or for Google Play Store distribution:
   flutter build appbundle --release --dart-define-from-file=.env.json
   ```

### B. Windows Desktop POS Terminal
```powershell
flutter build windows --release --dart-define-from-file=.env.json
```

### C. Web / PWA Deployment
```powershell
flutter build web --release --dart-define-from-file=.env.json
```
Deploy the generated `build/web` directory to any static hosting provider (Firebase Hosting, Cloudflare Pages, Vercel, or Netlify).

---

## 8. Quality Assurance & Automated Testing

Run static code analysis and the automated unit/widget test suite before deploying:

```powershell
flutter analyze
flutter test
```

The 27-test suite in [`test/widget_test.dart`](test/widget_test.dart) verifies:
- Exact integer-centavo currency formatting and string parsing (`formatPeso`, `parsePesoToCentavos`).
- Constant-time `HMAC-SHA256` secret hashing, password/PIN sign-in, 5-attempt terminal lockout, Supervisor PIN override, and Staff RBAC CRUD with last-admin protection.
- Cart stock limit enforcement, per-option variant stock isolation, variant merging, and integer discount calculations.
- ERD `ProductBatch` FIFO/FEFO stock deduction, `PosTransaction` & `PaymentRecord` creation, idempotency protection, partial/full refunds, and void stock restoration.
- Offline JSON snapshot serialization/deserialization and idempotent outbox flushing via `SupabasePosGateway`.
- Responsive phone (`390×844`) and tablet (`1280×800`) viewport rendering across Cashier, Custom Orders, and Admin pages.

---

## 9. Design & Database Artifacts

Reference assets are stored in [`database/`](database/):

| Artifact | Purpose |
| :--- | :--- |
| [`database/erd.png`](database/erd.png) | Full Entity-Relationship Diagram for the POS database schema |
| [`database/receipt_model_canva.pdf`](database/receipt_model_canva.pdf) | Editable vector PDF specification for the B&W ink-saving thermal receipt |
| [`database/receipt_model_canva.svg`](database/receipt_model_canva.svg) | Scalable vector graphic (`.svg`) of the thermal receipt layout |
| [`database/receipt_model_canva.png`](database/receipt_model_canva.png) | High-resolution PNG preview of the thermal receipt layout |
