# Auntie Linda’s Bakeshop — POS & Inventory Management System
**Client Presentation Guide: App Description & System Flowcharts**

---

## 1. Executive Summary (What the App Is)

**Auntie Linda’s POS & Inventory System** is a production-ready, offline-first Point of Sale (POS), Inventory, Custom Cake Order, and Staff Management application purpose-built for bakeshop operations on **Android phones, iPhones/iPads, tablets, and desktop terminals**.

It replaces manual logbooks, calculators, and spreadsheets with a single unified platform where **Cashiers**, **Store Managers**, and **Administrators** can process daily counter sales, track custom cake orders from deposit to pickup, monitor batch shelf-life using **FIFO (First-In, First-Out)** inventory deduction, and review real-time financial analytics.

---

## 2. Core Value Proposition for the Client

| Business Challenge | How Auntie Linda’s POS Solves It |
| :--- | :--- |
| **Manual computation errors at checkout** | Exact integer-centavo Philippine Peso (`₱`) math handles variants (Whole/Sliced/Box), discounts (Senior/PWD 20%, Promo), Cash change, GCash, and Maya references automatically. |
| **Untracked custom cake deposits & balances** | Dedicated **Custom Orders** workflow tracks downpayments, remaining balances, fulfillment status (`Pending` → `In Progress` → `Ready` → `Completed`), and generates **Official Sales Receipts**. |
| **Spoilage & expired baked goods** | **FIFO Batch & Shelf-Life Tracking** deducts stock from the oldest active batch first (`FEFO/FIFO`) and flags batches nearing expiration. |
| **Unauthorized voids, refunds, or logins** | **Role-Based Access Control (RBAC)** with salted `HMAC-SHA256` passwords, 4-digit Quick PINs, terminal lockout after 5 failed attempts, and Supervisor PIN overrides. |
| **Internet outages stopping store operations** | **Offline-First Architecture** saves every sale, stock movement, custom order, and staff update locally on the device first, then syncs automatically to the cloud database when online. |

---

## 3. Technology Stack & Engineering Architecture

| Layer / Category | Technology Used | Why It Was Chosen for Auntie Linda’s POS |
| :--- | :--- | :--- |
| **Cross-Platform Framework** | **Flutter (Material 3)** | Single codebase that runs natively on **Android**, **iOS (iPhone/iPad)**, **Web (PWA)**, **Windows**, and **macOS** at 60–120 FPS. |
| **Programming Language** | **Dart 3 (`>=3.3.0 <4.0.0`)** | Strongly typed, null-safe language with pattern matching and ahead-of-time (AOT) compilation for fast startup on POS terminals. |
| **State Management** | **Flutter Riverpod (`flutter_riverpod ^2.5.1`)** | Reactive, compile-safe state management (`StateNotifierProvider`, `AsyncNotifierProvider`) connecting the Cashier Cart, FIFO Inventory, Custom Orders, Staff RBAC, and Sales Reports in real time. |
| **Navigation & Routing Guard** | **GoRouter (`go_router ^14.2.0`)** | Declarative URL/route navigation with automatic Role-Based Access Control (RBAC) redirect guards so Cashiers cannot access Admin routes. |
| **Offline-First Local Database** | **Atomic JSON Snapshot Engine (`path_provider ^2.1.6` + `dart:io`)** | Persists all products, batches, sales, custom orders, staff accounts, and the FIFO sync outbox (`pos_state_v1.json`) directly on the device so the POS works 100% offline. |
| **Cloud Backend & Database** | **Supabase (PostgreSQL + REST API + PL/pgSQL RPCs)** | Cloud PostgreSQL database with Row-Level Security (RLS), atomic stored procedures (`process_pos_sale`, `void_or_refund_transaction`), and real-time multi-device snapshot synchronization. |
| **Security & Cryptography** | **Dart Crypto (`crypto ^3.0.7` — Salted `HMAC-SHA256`)** | Hashes staff passwords and 4-digit Quick PINs with unique per-user salts and constant-time verification to prevent credential leaks and timing attacks. |
| **Financial Precision Engine** | **Integer Centavo Math (`Money` Utility)** | Stores and computes all Philippine Peso (`₱`) amounts in exact integer centavos (`₱150.00` = `15000` centavos) to eliminate floating-point rounding errors. |
| **Typography & Media** | **Google Fonts (`google_fonts ^6.2.1`) & Image Picker (`image_picker ^1.2.4`)** | Branded bakeshop UI using *League Spartan* & *Inter* fonts, plus camera/gallery product photo uploads. |
| **Quality Assurance & Testing** | **Flutter Test & Flutter Lints (`flutter_test`, `flutter_lints ^4.0.0`)** | Automated unit and multi-viewport widget tests covering checkout math, FIFO stock deduction, RBAC security, and offline-to-cloud outbox synchronization. |

---

## 4. User Roles & Access Levels

1. **Cashier (`Front Counter`)**
   - Sign in via Username/Password or 4-digit **Quick PIN**.
   - Browse & search the product catalog (`Cakes`, `Pastries`, `Drinks`, `Specialties`).
   - Build customer baskets, apply Senior/PWD/Promo discounts, and complete Cash/GCash/Maya checkouts.
   - Create and manage **Custom Cake Orders**, collect deposits or final balance settlements, and issue official receipts.
2. **Manager (`Store Supervisor`)**
   - Includes all Cashier capabilities.
   - Access to **Stocks & Inventory Management** (restocking batches, spoilage write-offs, shelf-life monitoring).
   - Access to **Transactions & Settlement Ledger** (verifying GCash/Maya reference numbers, authorizing voids and partial/full refunds).
   - Can unlock a locked POS terminal using **Supervisor Override PIN**.
3. **Administrator (`Business Owner`)**
   - Full system access across all Cashier, Manager, and Admin modules.
   - **Sales Reports & Executive Analytics** (KPI cards, revenue trends, category breakdown donut chart, top-selling items).
   - **Products Catalog Management** (add/edit products, pricing, variants, photos, reorder alerts).
   - **Users & Staff Management** (create staff accounts, reset passwords/PINs, customize granular RBAC permissions, view security audit trail, and sync staff across devices/database).

---

## 5. High-Level System Architecture & Navigation Flowchart

Use this diagram to show the client how the app is organized from login to each workspace based on staff role:

```mermaid
flowchart TD
    Start(["Open Auntie Linda's POS App"]) --> Login["POS Terminal Login Screen"]

    Login --> AuthMode{"Select Sign-In Method"}
    AuthMode -->|"Username + Password"| Verify["Salted HMAC-SHA256 Verification"]
    AuthMode -->|"4-Digit Quick PIN"| Verify

    Verify -->|"5 Failed Attempts"| Lockout["Terminal Lockout (60s Timer)"]
    Lockout -->|"Manager / Admin PIN"| Override["Supervisor Lockout Override"]
    Override --> Login

    Verify -->|"Authenticated"| RoleCheck{"Check User Role & RBAC"}

    %% Cashier Workspace
    RoleCheck -->|"Cashier / Manager / Admin"| CashierHub["Cashier POS Workspace"]
    CashierHub --> CounterPOS["Menu & Counter Checkout"]
    CashierHub --> CustomOrders["Custom Cake Orders & Receipts"]

    %% Admin & Manager Modules
    RoleCheck -->|"Manager / Admin"| OperationsHub["Store Operations & Inventory"]
    OperationsHub --> Stocks["Stocks & FIFO Batch Management"]
    OperationsHub --> TxnLedger["Transactions, Voids & E-Wallet Verification"]

    RoleCheck -->|"Admin Only"| AdminHub["Owner & Executive Administration"]
    AdminHub --> SalesReports["Sales Reports & Profit Analytics"]
    AdminHub --> ProductCatalog["Products & Variant Catalog Setup"]
    AdminHub --> StaffMgmt["Users, RBAC Permissions & Staff Sync"]

    %% Sync Engine
    CounterPOS & CustomOrders & Stocks & TxnLedger & ProductCatalog & StaffMgmt --> SyncEngine[("Offline-First Local Store + Cloud Database Sync")]
```

---

## 6. Counter Checkout & FIFO Inventory Flowchart

Use this diagram to explain how a normal walk-in customer order is processed from item selection to receipt generation and automatic stock deduction:

```mermaid
flowchart LR
    A(["Customer Orders at Counter"]) --> B["Cashier Selects Product & Option (e.g., Whole / Sliced)"]
    B --> C{"Stock Available?"}
    C -->|"Out of Stock"| D["Block Addition & Show Stock Alert"]
    C -->|"In Stock"| E["Add Item to Basket (Integer Centavo Math)"]

    E --> F["Optional: Apply Discount (Senior/PWD 20%, Promo, or Custom)"]
    F --> G["Select Payment Method"]

    G -->|"Cash"| H["Enter Cash Tendered & Auto-Compute Change"]
    G -->|"GCash / Maya"| I["Enter E-Wallet Reference Number"]

    H & I --> J["Complete Sale"]
    J --> K["Deduct Stock via FIFO (Oldest Active Batch First)"]
    K --> L["Record Immutable Transaction & Audit Log"]
    L --> M(["Display & Print Official POS Receipt"])
```

---

## 7. Custom Cake Orders & Sales Receipt Flowchart

Use this diagram to explain how custom pre-orders (birthday cakes, wedding cakes, bulk boxes) are tracked and recorded into store sales:

```mermaid
flowchart TD
    Start(["Customer Requests Custom Cake / Bulk Order"]) --> Create["Click '+ New Custom Order'"]
    Create --> Details["Enter Customer Info, Cake Specs, Pickup Date & Price"]
    Details --> PaymentType{"Initial Payment Type"}

    PaymentType -->|"Downpayment (e.g., 50% Deposit)"| Deposit["Record Deposit Amount + Payment Method (Cash/GCash/Maya)"]
    PaymentType -->|"Full Payment (100% Paid)"| FullPay["Record Full Payment + Payment Method"]

    Deposit & FullPay --> SaveOrder["Save Custom Order & Auto-Generate Official Receipt"]
    SaveOrder --> Production["Kitchen Workflow: Pending -> In Progress -> Ready for Pickup"]

    Production --> Pickup{"Customer Arrives for Pickup"}
    Pickup -->|"Has Remaining Balance"| Settle["Click 'Settle Balance & Receipt'"]
    Settle --> CollectBal["Collect Remaining Balance (Cash / GCash / Maya)"]
    CollectBal --> Complete["Mark Order 'Completed' & Update Official Receipt"]

    Pickup -->|"Already 100% Paid"| Complete
    Complete --> SalesSync(["Automatically Counted in Store Sales Reports & Ledger"])
```

---

## 8. Users, Staff RBAC & Multi-Device Sync Flowchart

Use this diagram to explain how the business owner manages employees, security permissions, and database synchronization:

```mermaid
sequenceDiagram
    actor Admin as Business Owner (Admin)
    participant UI as Users & Staff Management
    participant Auth as AuthController (HMAC-SHA256)
    participant Sync as PosSyncController (Local + Cloud)
    participant DB as POS Database (employees & snapshots)

    Admin->>UI: Add Staff / Edit Profile / Reset PIN / Update RBAC
    UI->>Auth: Validate Rules (Prevent deleting last Admin, hash Password & PIN)
    Auth-->>UI: Update Staff Roster & Record Security Audit Entry
    Auth->>Sync: Emit Staff Account & Audit Change
    Sync->>Sync: Save Immediately to Local Device Snapshot
    Sync->>DB: Enqueue & Push to Cloud Database (employees table)
    Admin->>UI: Tap "Sync Staff" Button (Optional Manual Trigger)
    UI->>Sync: Pull & Merge Remote Staff Updates + Flush Outbox
    Sync-->>UI: Confirm All Staff Accounts & Permissions Synced
```

---

## 9. Module-by-Module Talking Points for Your Client Demo

1. **Start at the Login Screen (`/login`):**
   - Show the clean production interface with **Password Login** and **Quick 4-Digit PIN Pad** for fast cashier switching during busy hours.
   - Mention the automatic **5-attempt security lockout** and **Supervisor PIN Override**.
2. **Demonstrate a Counter Sale (`/cashier`):**
   - Filter by category (`Cakes`, `Pastries`, `Drinks`), pick a product variant, add to basket, apply a **Senior/PWD 20% discount**, and pay via **Cash** or **GCash**.
   - Show the generated **Official POS Receipt** with receipt number, cashier name, and itemized breakdown.
3. **Demonstrate Custom Cake Orders (`/custom-orders`):**
   - Point out the **Custom Orders Sales Summary Bar** at the top (Booked Value, Collected Sales, Collectible Balance, and Issued Receipts).
   - Create a custom order or click **Settle Balance & Receipt** on an existing order to show how deposits and balance settlements generate official sales receipts.
4. **Show FIFO Inventory & Batch Control (`/admin/stocks`):**
   - Show how each product tracks individual baking batches with **Expiration Dates**, **Reorder Thresholds**, and a full **Stock Movement Audit Log**.
5. **Show Transactions & Refunds (`/admin/transactions`):**
   - Show how Managers/Admins can verify GCash/Maya reference numbers, issue partial or full refunds, or void a transaction (which automatically restores product stock).
6. **Show Users & Staff Management (`/admin/users`):**
   - Show the **Staff Directory**, **Roles & Permission Matrix** (15 granular permissions), **Security Audit Log**, and the **Sync Staff** button that syncs staff accounts to the app storage and database.
7. **Finish with Executive Sales Reports (`/admin/reports`):**
   - Show the owner how both **Counter Sales** and **Custom Order Receipts** roll up into real-time revenue, order count, average basket value, and category performance charts.
