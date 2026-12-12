-- ============================================================================
-- Auntie Linda's POS System — Full Supabase Backup (Schema + Live Snapshot)
-- Backup Generated: 2026-12-12T21:42:03+08:00
-- Source Project: wwrpxtcdfbaeuauoninb.supabase.co
-- ============================================================================

-- ============================================================================
-- Auntie Linda's POS System — Supabase PostgreSQL Schema, RLS & ACID RPCs
-- Migration: 001_pos_schema_and_rpcs.sql
-- Standards:
--   * All monetary values stored in integer minor units (centavos, BIGINT)
--   * Strict FIFO/FEFO batch tracking & per-option variant stock
--   * Idempotency key protection on all financial & inventory mutations
--   * Role-Based Access Control (Admin, Manager, Cashier) via RLS
-- ============================================================================

BEGIN;

-- 1. ENUMS & EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

DO $$ BEGIN
    CREATE TYPE user_role AS ENUM ('Admin', 'Manager', 'Cashier');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- 2. USERS / EMPLOYEES TABLE
CREATE TABLE IF NOT EXISTS public.employees (
    id TEXT PRIMARY KEY,
    auth_user_id UUID UNIQUE REFERENCES auth.users(id) ON DELETE SET NULL,
    employee_code TEXT UNIQUE NOT NULL,
    username TEXT UNIQUE NOT NULL,
    display_name TEXT NOT NULL,
    role user_role NOT NULL DEFAULT 'Cashier',
    password_hash TEXT NOT NULL,
    pin_hash TEXT NOT NULL,
    active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. PRODUCTS & PER-OPTION VARIANTS
CREATE TABLE IF NOT EXISTS public.products (
    id TEXT PRIMARY KEY,
    sku TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    category_id TEXT NOT NULL,        -- 'cat-cakes', 'cat-bread-pastry', 'cat-drinks'
    category_label TEXT NOT NULL,     -- 'Cakes', 'Bread & Pastry', 'Drinks'
    base_stock INT NOT NULL DEFAULT 0 CHECK (base_stock >= 0),
    shelf_life_hours INT NOT NULL DEFAULT 48 CHECK (shelf_life_hours > 0),
    active BOOLEAN NOT NULL DEFAULT true,
    image_asset TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.product_variants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    label TEXT NOT NULL,
    price_centavos BIGINT NOT NULL CHECK (price_centavos >= 0),
    stock INT CHECK (stock IS NULL OR stock >= 0),
    sort_order INT NOT NULL DEFAULT 0,
    UNIQUE (product_id, label)
);

-- 4. FIFO / FEFO BAKING BATCHES
CREATE TABLE IF NOT EXISTS public.product_batches (
    batch_id TEXT PRIMARY KEY,
    product_id TEXT NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    baked_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    qty_baked INT NOT NULL CHECK (qty_baked > 0),
    qty_remaining INT NOT NULL CHECK (qty_remaining >= 0),
    status TEXT NOT NULL DEFAULT 'Fresh', -- 'Fresh', 'Expiring Soon', 'Expired', 'Depleted'
    manual_fresh_override BOOLEAN NOT NULL DEFAULT false,
    quality_note TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. INVENTORY MOVEMENT AUDIT LOG
CREATE TABLE IF NOT EXISTS public.stock_movement_logs (
    movement_id TEXT PRIMARY KEY,
    product_id TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    product_name TEXT NOT NULL,
    product_code TEXT NOT NULL,
    variant_label TEXT,
    batch_id TEXT,
    movement_type TEXT NOT NULL,
    qty_delta INT NOT NULL,
    previous_stock INT NOT NULL,
    new_stock INT NOT NULL,
    unit_value_centavos BIGINT NOT NULL CHECK (unit_value_centavos >= 0),
    performed_by TEXT NOT NULL DEFAULT 'Admin',
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 6. SALES TRANSACTIONS, LINE ITEMS & PAYMENTS
CREATE TABLE IF NOT EXISTS public.pos_transactions (
    transaction_id TEXT PRIMARY KEY,
    idempotency_key TEXT UNIQUE,
    user_id TEXT NOT NULL,
    cashier_name TEXT NOT NULL,
    receipt_no TEXT UNIQUE NOT NULL,
    date TIMESTAMPTZ NOT NULL DEFAULT now(),
    subtotal_centavos BIGINT NOT NULL CHECK (subtotal_centavos >= 0),
    discount_type TEXT NOT NULL DEFAULT 'NONE',
    discount_value BIGINT NOT NULL DEFAULT 0,
    discount_amount_centavos BIGINT NOT NULL DEFAULT 0 CHECK (discount_amount_centavos >= 0),
    total_amount_centavos BIGINT NOT NULL CHECK (total_amount_centavos >= 0),
    status TEXT NOT NULL DEFAULT 'COMPLETED', -- 'COMPLETED', 'VOIDED', 'REFUNDED'
    customer_name TEXT NOT NULL DEFAULT 'Walk-in Customer',
    notes TEXT NOT NULL DEFAULT '',
    fulfillment_type TEXT NOT NULL DEFAULT 'Dine-In',
    linked_custom_order_id TEXT,
    void_or_refund_reason TEXT,
    authorized_by TEXT,
    action_at TIMESTAMPTZ,
    refunded_amount_centavos BIGINT NOT NULL DEFAULT 0 CHECK (refunded_amount_centavos >= 0),
    restocked_on_return BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.transaction_items (
    item_id TEXT PRIMARY KEY,
    transaction_id TEXT NOT NULL REFERENCES public.pos_transactions(transaction_id) ON DELETE CASCADE,
    product_id TEXT NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    product_code TEXT NOT NULL,
    product_name TEXT NOT NULL,
    variant_label TEXT NOT NULL,
    batch_id TEXT NOT NULL,
    quantity INT NOT NULL CHECK (quantity > 0),
    unit_price_centavos BIGINT NOT NULL CHECK (unit_price_centavos >= 0),
    line_total_centavos BIGINT NOT NULL CHECK (line_total_centavos >= 0)
);

CREATE TABLE IF NOT EXISTS public.payments (
    payment_id TEXT PRIMARY KEY,
    transaction_id TEXT UNIQUE NOT NULL REFERENCES public.pos_transactions(transaction_id) ON DELETE CASCADE,
    payment_method TEXT NOT NULL,     -- 'CASH', 'GCASH', 'MAYA', 'MARIBANK'
    amount_paid_centavos BIGINT NOT NULL CHECK (amount_paid_centavos >= 0),
    change_amount_centavos BIGINT NOT NULL DEFAULT 0 CHECK (change_amount_centavos >= 0),
    reference_no TEXT NOT NULL,
    paid_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    verified BOOLEAN NOT NULL DEFAULT true,
    verified_by TEXT,
    verified_at TIMESTAMPTZ
);

-- 7. TRANSACTION FINANCIAL AUDIT TRAIL (IMMUTABLE)
CREATE TABLE IF NOT EXISTS public.transaction_audit_logs (
    audit_id TEXT PRIMARY KEY,
    transaction_id TEXT NOT NULL REFERENCES public.pos_transactions(transaction_id) ON DELETE CASCADE,
    receipt_no TEXT NOT NULL,
    audit_type TEXT NOT NULL,
    amount_impact_centavos BIGINT NOT NULL,
    payment_method TEXT NOT NULL,
    performed_by TEXT NOT NULL,
    authorized_by TEXT,
    reason TEXT NOT NULL DEFAULT '',
    timestamp TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 8. CUSTOM CAKE & PASTRY ORDERS
CREATE TABLE IF NOT EXISTS public.custom_orders (
    id TEXT PRIMARY KEY,
    customer_name TEXT NOT NULL,
    contact_no TEXT NOT NULL,
    details TEXT NOT NULL,
    pickup TIMESTAMPTZ NOT NULL,
    total_centavos BIGINT NOT NULL CHECK (total_centavos >= 0),
    deposit_centavos BIGINT NOT NULL DEFAULT 0 CHECK (deposit_centavos >= 0),
    item_count INT NOT NULL DEFAULT 1 CHECK (item_count > 0),
    status TEXT NOT NULL DEFAULT 'inProgress', -- 'inProgress', 'ready', 'pickedUp'
    user_id TEXT NOT NULL,
    cashier_name TEXT NOT NULL,
    cashier_code TEXT NOT NULL,
    transaction_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================================
-- 9. ACID STORED PROCEDURES (RPCs)
-- ============================================================================

-- RPC 1: Process POS Sale Atomically with Idempotency & FIFO Deduction
CREATE OR REPLACE FUNCTION public.process_pos_sale(payload JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_txn_id TEXT := payload->>'transactionId';
    v_idem_key TEXT := NULLIF(TRIM(COALESCE(payload->>'idempotencyKey', '')), '');
    v_existing_id TEXT;
    v_item JSONB;
    v_payment JSONB := payload->'payment';
BEGIN
    -- 1. Idempotency Guard: prevent duplicate sales on offline queue retry
    IF v_idem_key IS NOT NULL THEN
        SELECT transaction_id INTO v_existing_id
        FROM public.pos_transactions
        WHERE idempotency_key = v_idem_key
        LIMIT 1;

        IF v_existing_id IS NOT NULL THEN
            RETURN jsonb_build_object(
                'status', 'duplicate_ignored',
                'transactionId', v_existing_id
            );
        END IF;
    END IF;

    -- 2. Insert Transaction Header
    INSERT INTO public.pos_transactions (
        transaction_id, idempotency_key, user_id, cashier_name, receipt_no,
        date, subtotal_centavos, discount_type, discount_value,
        discount_amount_centavos, total_amount_centavos, status,
        customer_name, notes, fulfillment_type, linked_custom_order_id
    ) VALUES (
        v_txn_id,
        v_idem_key,
        payload->>'userId',
        payload->>'cashierName',
        payload->>'receiptNo',
        COALESCE((payload->>'date')::timestamptz, now()),
        (payload->>'subtotalCentavos')::bigint,
        COALESCE(payload->>'discountType', 'NONE'),
        COALESCE((payload->>'discountValue')::bigint, 0),
        COALESCE((payload->>'discountAmountCentavos')::bigint, 0),
        (payload->>'totalAmountCentavos')::bigint,
        COALESCE(payload->>'status', 'COMPLETED'),
        COALESCE(payload->>'customerName', 'Walk-in Customer'),
        COALESCE(payload->>'notes', ''),
        COALESCE(payload->>'fulfillmentType', 'Dine-In'),
        payload->>'linkedCustomOrderId'
    )
    ON CONFLICT (transaction_id) DO NOTHING;

    -- 3. Insert Payment Record
    IF v_payment IS NOT NULL THEN
        INSERT INTO public.payments (
            payment_id, transaction_id, payment_method,
            amount_paid_centavos, change_amount_centavos,
            reference_no, paid_at, verified, verified_by, verified_at
        ) VALUES (
            v_payment->>'paymentId',
            v_txn_id,
            v_payment->>'paymentMethod',
            (v_payment->>'amountPaidCentavos')::bigint,
            COALESCE((v_payment->>'changeAmountCentavos')::bigint, 0),
            COALESCE(v_payment->>'referenceNo', 'CASH-TENDER'),
            COALESCE((v_payment->>'paidAt')::timestamptz, now()),
            COALESCE((v_payment->>'verified')::boolean, true),
            v_payment->>'verifiedBy',
            (v_payment->>'verifiedAt')::timestamptz
        )
        ON CONFLICT (payment_id) DO NOTHING;
    END IF;

    -- 4. Insert Line Items & Deduct Variant/Batch Stock
    FOR v_item IN SELECT * FROM jsonb_array_elements(COALESCE(payload->'items', '[]'::jsonb))
    LOOP
        INSERT INTO public.transaction_items (
            item_id, transaction_id, product_id, product_code,
            product_name, variant_label, batch_id, quantity,
            unit_price_centavos, line_total_centavos
        ) VALUES (
            v_item->>'itemId',
            v_txn_id,
            v_item->>'productId',
            v_item->>'productCode',
            v_item->>'productName',
            v_item->>'variantLabel',
            v_item->>'batchId',
            (v_item->>'quantity')::int,
            (v_item->>'unitPriceCentavos')::bigint,
            (v_item->>'lineTotalCentavos')::bigint
        )
        ON CONFLICT (item_id) DO NOTHING;

        -- Deduct variant stock if tracked
        UPDATE public.product_variants
        SET stock = GREATEST(0, stock - (v_item->>'quantity')::int)
        WHERE product_id = (v_item->>'productId')
          AND label = (v_item->>'variantLabel')
          AND stock IS NOT NULL;

        -- Deduct base stock
        UPDATE public.products
        SET base_stock = GREATEST(0, base_stock - (v_item->>'quantity')::int),
            updated_at = now()
        WHERE id = (v_item->>'productId');

        -- Deduct FIFO batch remaining quantity
        UPDATE public.product_batches
        SET qty_remaining = GREATEST(0, qty_remaining - (v_item->>'quantity')::int),
            status = CASE
                WHEN GREATEST(0, qty_remaining - (v_item->>'quantity')::int) = 0 THEN 'Depleted'
                ELSE status
            END,
            updated_at = now()
        WHERE batch_id = (v_item->>'batchId')
          AND product_id = (v_item->>'productId');
    END LOOP;

    RETURN jsonb_build_object(
        'status', 'committed',
        'transactionId', v_txn_id
    );
END;
$$;

-- RPC 2: Void or Refund Transaction Atomically with Optional FIFO Stock Restoration
CREATE OR REPLACE FUNCTION public.void_or_refund_transaction(payload JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_txn_id TEXT := payload->>'transactionId';
    v_new_status TEXT := payload->>'status'; -- 'VOIDED' or 'REFUNDED'
    v_refund_centavos BIGINT := COALESCE((payload->>'refundedAmountCentavos')::bigint, 0);
    v_restock BOOLEAN := COALESCE((payload->>'restockedOnReturn')::boolean, true);
    v_reason TEXT := COALESCE(payload->>'voidOrRefundReason', 'Authorized reversal');
    v_auth_by TEXT := COALESCE(payload->>'authorizedBy', 'Admin');
    v_item RECORD;
BEGIN
    UPDATE public.pos_transactions
    SET status = v_new_status,
        refunded_amount_centavos = v_refund_centavos,
        restocked_on_return = v_restock,
        void_or_refund_reason = v_reason,
        authorized_by = v_auth_by,
        action_at = COALESCE((payload->>'actionAt')::timestamptz, now()),
        updated_at = now()
    WHERE transaction_id = v_txn_id;

    IF v_restock THEN
        FOR v_item IN
            SELECT product_id, variant_label, batch_id, quantity
            FROM public.transaction_items
            WHERE transaction_id = v_txn_id
        LOOP
            UPDATE public.product_variants
            SET stock = stock + v_item.quantity
            WHERE product_id = v_item.product_id
              AND label = v_item.variant_label
              AND stock IS NOT NULL;

            UPDATE public.products
            SET base_stock = base_stock + v_item.quantity,
                updated_at = now()
            WHERE id = v_item.product_id;

            UPDATE public.product_batches
            SET qty_remaining = LEAST(qty_baked, qty_remaining + v_item.quantity),
                status = CASE
                    WHEN status = 'Depleted' AND (qty_remaining + v_item.quantity) > 0 THEN 'Fresh'
                    ELSE status
                END,
                updated_at = now()
            WHERE batch_id = v_item.batch_id
              AND product_id = v_item.product_id;
        END LOOP;
    END IF;

    RETURN jsonb_build_object(
        'status', 'updated',
        'transactionId', v_txn_id,
        'newStatus', v_new_status
    );
END;
$$;

-- ============================================================================
-- 10. ROW-LEVEL SECURITY (RLS) POLICIES
-- ============================================================================
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.product_variants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.product_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movement_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pos_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.custom_orders ENABLE ROW LEVEL SECURITY;

-- Allow authenticated POS terminals to read catalog, batches, transactions & orders
CREATE POLICY "Authenticated read access" ON public.products FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read variants" ON public.product_variants FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read batches" ON public.product_batches FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read movements" ON public.stock_movement_logs FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read transactions" ON public.pos_transactions FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read items" ON public.transaction_items FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read payments" ON public.payments FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read audits" ON public.transaction_audit_logs FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated read custom orders" ON public.custom_orders FOR SELECT TO authenticated USING (true);

-- Audit logs are strictly append-only (INSERT + SELECT only, no UPDATE or DELETE)
CREATE POLICY "Append-only transaction audit logs" ON public.transaction_audit_logs
    FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY "Append-only stock movement logs" ON public.stock_movement_logs
    FOR INSERT TO authenticated WITH CHECK (true);

-- ============================================================================
-- 11. REAL-TIME MULTI-PHONE CLOUD SNAPSHOT TABLE (REMOTE ADMIN MONITORING)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.pos_cloud_snapshots (
    store_id      TEXT PRIMARY KEY,
    payload       JSONB NOT NULL,
    updated_by    TEXT NOT NULL DEFAULT 'POS-TERM-01',
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.pos_cloud_snapshots ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow POS terminals and Remote Admin cloud snapshot sync"
    ON public.pos_cloud_snapshots;
CREATE POLICY "Allow POS terminals and Remote Admin cloud snapshot sync"
    ON public.pos_cloud_snapshots
    FOR ALL
    TO anon, authenticated
    USING (true)
    WITH CHECK (true);

COMMIT;


-- ============================================================================
-- LIVE CLOUD SNAPSHOT DATA (public.pos_cloud_snapshots)
-- ============================================================================
BEGIN;
INSERT INTO public.pos_cloud_snapshots (store_id, payload, updated_by, updated_at)
VALUES (
    'auntie-linda-main',
    $pos_snapshot_json${"outbox":[{"status":"FAILED","payload":{"id":"u-admin-1796217178096496","role":"Admin","active":true,"pin_hash":"s-jessie.anne-661a66:c35341c09e41d0751b3207d3ea4150d63fdd426923af912187e515ea3b67ffb5","username":"jessie.anne","created_at":"2026-12-02T13:12:58.096496Z","updated_at":"2026-12-02T13:13:11.999008Z","display_name":"Jessie","employee_code":"ADM-003","password_hash":"s-jessie.anne-661a66:92d27aefde060024f78a0cfe40c2ee1a215e7b187e0532f218b68d734d73d2d1"},"entityId":"u-admin-1796217178096496","outboxId":"OUT-0001","createdAt":"2026-12-12T16:59:47.573336","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":9,"idempotencyKey":"EMP-u-admin-1796217178096496-1796217191999008"},{"status":"FAILED","payload":{"id":"u-cashier-1","role":"Cashier","active":true,"pin_hash":"s-claire-9f2a:eafce6f9b8ddf2e7ee00e97909b0073a5d2caeef0cc1f1f6ba36f9af85f41a4c","username":"claire","created_at":"2026-03-11T23:45:00.000Z","updated_at":"2026-12-12T09:09:52.104529Z","display_name":"Claire","employee_code":"CSH-001","password_hash":"s-claire-9f2a:2d82769c616b5b2f7a8b373f077975cb5f9bd100a7880cf76ee4263ff19492f8"},"entityId":"u-cashier-1","outboxId":"OUT-0002","createdAt":"2026-12-12T17:09:52.108888","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":9,"idempotencyKey":"EMP-u-cashier-1-1797066592104529"},{"status":"FAILED","payload":{"id":"u-admin-1","role":"Admin","active":true,"pin_hash":"s-admin-3e5f:2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","username":"admin","created_at":"2026-01-15T01:00:00.000Z","updated_at":"2026-12-12T09:11:23.638724Z","display_name":"System Admin","employee_code":"ADM-002","password_hash":"s-admin-3e5f:1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},"entityId":"u-admin-1","outboxId":"OUT-0003","createdAt":"2026-12-12T17:11:23.639048","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":8,"idempotencyKey":"EMP-u-admin-1-1797066683638724"},{"status":"FAILED","payload":{"id":"u-admin-1","role":"Admin","active":true,"pin_hash":"s-admin-3e5f:2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","username":"admin","created_at":"2026-01-15T01:00:00.000Z","updated_at":"2026-12-12T09:12:24.180848Z","display_name":"System Admin","employee_code":"ADM-002","password_hash":"s-admin-3e5f:1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},"entityId":"u-admin-1","outboxId":"OUT-0004","createdAt":"2026-12-12T17:12:24.181246","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":7,"idempotencyKey":"EMP-u-admin-1-1797066744180848"},{"status":"FAILED","payload":{"id":"u-admin-1","role":"Admin","active":true,"pin_hash":"s-admin-3e5f:2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","username":"admin","created_at":"2026-01-15T01:00:00.000Z","updated_at":"2026-12-12T09:14:28.235725Z","display_name":"System Admin","employee_code":"ADM-002","password_hash":"s-admin-3e5f:1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},"entityId":"u-admin-1","outboxId":"OUT-0005","createdAt":"2026-12-12T17:14:28.236069","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":6,"idempotencyKey":"EMP-u-admin-1-1797066868235725"},{"status":"FAILED","payload":{"id":"u-admin-1","role":"Admin","active":true,"pin_hash":"s-admin-3e5f:2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","username":"admin","created_at":"2026-01-15T01:00:00.000Z","updated_at":"2026-12-12T09:21:41.640303Z","display_name":"System Admin","employee_code":"ADM-002","password_hash":"s-admin-3e5f:1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},"entityId":"u-admin-1","outboxId":"OUT-0006","createdAt":"2026-12-12T17:21:41.643113","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":5,"idempotencyKey":"EMP-u-admin-1-1797067301640303"},{"status":"FAILED","payload":{"id":"u-admin-1","role":"Admin","active":true,"pin_hash":"s-admin-3e5f:2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","username":"admin","created_at":"2026-01-15T01:00:00.000Z","updated_at":"2026-12-12T09:29:41.267725Z","display_name":"System Admin","employee_code":"ADM-002","password_hash":"s-admin-3e5f:1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},"entityId":"u-admin-1","outboxId":"OUT-0008","createdAt":"2026-12-12T17:29:41.268117","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":3,"idempotencyKey":"EMP-u-admin-1-1797067781267725"},{"status":"FAILED","payload":{"id":"u-admin-2","role":"Admin","active":false,"pin_hash":"s-linda-1a9d:ee332c782315133dc67533a791aabd9fcf9242a2dd00586ab5a3ff741f16b518","username":"linda","created_at":"2026-01-10T00:00:00.000Z","updated_at":"2026-12-12T09:36:28.735104Z","display_name":"Auntie Linda","employee_code":"ADM-001","password_hash":"s-linda-1a9d:609b063f46eabed910aa5b4ab2f18a443d64ab018bc14db13133a2beea12b607"},"entityId":"u-admin-2","outboxId":"OUT-0009","createdAt":"2026-12-12T17:36:28.740073","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":2,"idempotencyKey":"EMP-u-admin-2-1797068188735104"},{"status":"FAILED","payload":{"id":"u-admin-2","role":"Admin","active":true,"pin_hash":"s-linda-1a9d:ee332c782315133dc67533a791aabd9fcf9242a2dd00586ab5a3ff741f16b518","username":"linda","created_at":"2026-01-10T00:00:00.000Z","updated_at":"2026-12-12T09:36:41.438771Z","display_name":"Auntie Linda","employee_code":"ADM-001","password_hash":"s-linda-1a9d:609b063f46eabed910aa5b4ab2f18a443d64ab018bc14db13133a2beea12b607"},"entityId":"u-admin-2","outboxId":"OUT-0010","createdAt":"2026-12-12T17:36:41.454743","lastError":"HTTP 401: {\"code\":\"42501\",\"details\":null,\"hint\":null,\"message\":\"new row violates row-level security policy for table \\\"employees\\\"\"}","operation":"UPSERT_STAFF_ACCOUNT","retryCount":1,"idempotencyKey":"EMP-u-admin-2-1797068201438771"}],"savedAt":"2026-12-12T17:38:08.675050","products":[{"id":"p-carrot-cake","sku":"CK-001","name":"Carrot Cake","stock":20,"active":true,"batches":[{"status":"Fresh","bakedAt":"2026-12-11T08:59:00.941838","batchId":"BTH-2610-01","qtyBaked":12,"productId":"p-carrot-cake","qualityNote":null,"qtyRemaining":8,"manualFreshOverride":false},{"status":"Fresh","bakedAt":"2026-12-12T10:59:00.941838","batchId":"BTH-2610-09","qtyBaked":12,"productId":"p-carrot-cake","qualityNote":null,"qtyRemaining":12,"manualFreshOverride":false}],"options":[{"label":"Sliced","stock":12,"priceCentavos":18000},{"label":"Tub","stock":6,"priceCentavos":36000},{"label":"Whole","stock":2,"priceCentavos":85000}],"category":"cat-cakes","createdAt":"2026-10-01T08:00:00.000","imageAsset":"assets/images/carrot.jpg","shelfLifeHours":72},{"id":"p-strawberry-cake","sku":"CK-002","name":"Strawberry Cake","stock":15,"active":true,"batches":[{"status":"Expiring Soon","bakedAt":"2026-12-10T21:59:00.941838","batchId":"BTH-2610-02","qtyBaked":10,"productId":"p-strawberry-cake","qualityNote":null,"qtyRemaining":5,"manualFreshOverride":false},{"status":"Fresh","bakedAt":"2026-12-12T11:59:00.941838","batchId":"BTH-2610-10","qtyBaked":10,"productId":"p-strawberry-cake","qualityNote":null,"qtyRemaining":10,"manualFreshOverride":false}],"options":[{"label":"Sliced","stock":10,"priceCentavos":19000},{"label":"Tub","stock":5,"priceCentavos":38000},{"label":"Whole","stock":0,"priceCentavos":92000}],"category":"cat-cakes","createdAt":"2026-10-01T08:00:00.000","imageAsset":"assets/images/strawcake.jpg","shelfLifeHours":48},{"id":"p-chocolate-cake","sku":"CK-003","name":"Chocolate Moist Cake","stock":18,"active":true,"batches":[{"status":"Fresh","bakedAt":"2026-12-12T02:59:00.941838","batchId":"BTH-2610-03","qtyBaked":20,"productId":"p-chocolate-cake","qualityNote":null,"qtyRemaining":18,"manualFreshOverride":false}],"options":[{"label":"Sliced","stock":16,"priceCentavos":17500},{"label":"Whole","stock":2,"priceCentavos":80000}],"category":"cat-cakes","createdAt":"2026-10-01T08:00:00.000","imageAsset":"assets/images/carrot.jpg","shelfLifeHours":72},{"id":"p-cookies","sku":"BP-001","name":"Choco Chip Cookies","stock":36,"active":true,"batches":[{"status":"Fresh","bakedAt":"2026-12-11T18:59:00.941838","batchId":"BTH-2610-04","qtyBaked":40,"productId":"p-cookies","qualityNote":null,"qtyRemaining":36,"manualFreshOverride":false}],"options":[{"label":"Piece","stock":30,"priceCentavos":6500},{"label":"Box of 6","stock":6,"priceCentavos":35000}],"category":"cat-bread-pastry","createdAt":"2026-10-02T08:00:00.000","imageAsset":"assets/images/cookies.jpg","shelfLifeHours":96},{"id":"p-croissant","sku":"BP-002","name":"Butter Croissant","stock":4,"active":true,"batches":[{"status":"Expiring Soon","bakedAt":"2026-12-11T20:59:00.941838","batchId":"BTH-2610-05","qtyBaked":24,"productId":"p-croissant","qualityNote":null,"qtyRemaining":4,"manualFreshOverride":false}],"options":[{"label":"Regular","stock":4,"priceCentavos":9500}],"category":"cat-bread-pastry","createdAt":"2026-10-02T08:00:00.000","imageAsset":"assets/images/cookies.jpg","shelfLifeHours":24},{"id":"p-ensaymada","sku":"BP-003","name":"Cheese Ensaymada","stock":30,"active":true,"batches":[{"status":"Fresh","bakedAt":"2026-12-12T06:59:00.941838","batchId":"BTH-2610-06","qtyBaked":32,"productId":"p-ensaymada","qualityNote":null,"qtyRemaining":30,"manualFreshOverride":false}],"options":[{"label":"Solo","stock":24,"priceCentavos":7500},{"label":"Box of 4","stock":6,"priceCentavos":28000}],"category":"cat-bread-pastry","createdAt":"2026-10-03T08:00:00.000","imageAsset":"assets/images/cookies.jpg","shelfLifeHours":48},{"id":"p-strawberry-matcha","sku":"DR-001","name":"Strawberry Matcha","stock":25,"active":true,"batches":[],"options":[{"label":"Medium (Cold)","stock":null,"priceCentavos":19000},{"label":"Large (Cold)","stock":null,"priceCentavos":22000},{"label":"Medium (Hot)","stock":null,"priceCentavos":17500},{"label":"Large (Hot)","stock":null,"priceCentavos":20500}],"category":"cat-drinks","createdAt":"2026-10-04T08:00:00.000","imageAsset":"assets/images/matcha.jpg","shelfLifeHours":0},{"id":"p-mocha","sku":"DR-002","name":"Mocha","stock":30,"active":true,"batches":[],"options":[{"label":"Medium (Hot)","stock":null,"priceCentavos":15000},{"label":"Medium (Cold)","stock":null,"priceCentavos":16500},{"label":"Large (Hot)","stock":null,"priceCentavos":18000},{"label":"Large (Cold)","stock":null,"priceCentavos":19500}],"category":"cat-drinks","createdAt":"2026-10-04T08:00:00.000","imageAsset":"assets/images/matcha.jpg","shelfLifeHours":0},{"id":"p-americano","sku":"DR-003","name":"Americano","stock":40,"active":true,"batches":[],"options":[{"label":"Medium (Hot)","stock":null,"priceCentavos":12000},{"label":"Medium (Cold)","stock":null,"priceCentavos":13500},{"label":"Large (Hot)","stock":null,"priceCentavos":14500},{"label":"Large (Cold)","stock":null,"priceCentavos":16000}],"category":"cat-drinks","createdAt":"2026-10-04T08:00:00.000","imageAsset":null,"shelfLifeHours":0},{"id":"p-matcha-latte","sku":"DR-004","name":"Matcha Latte","stock":28,"active":true,"batches":[],"options":[{"label":"Medium (Hot)","stock":null,"priceCentavos":16500},{"label":"Medium (Cold)","stock":null,"priceCentavos":18000},{"label":"Large (Hot)","stock":null,"priceCentavos":19500},{"label":"Large (Cold)","stock":null,"priceCentavos":21000}],"category":"cat-drinks","createdAt":"2026-10-04T08:00:00.000","imageAsset":"assets/images/matcha.jpg","shelfLifeHours":0}],"authAudits":[{"id":"1797068266685656","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-12T17:37:46.685672","terminalId":"POS-TERM-01"},{"id":"1797068201438883","role":"admin","message":"Activated staff account \"Auntie Linda\" (ADM-001) by System Admin (ADM-002) (active).","username":"linda","eventType":"statusChanged","timestamp":"2026-12-12T17:36:41.438898","terminalId":"POS-TERM-01"},{"id":"1797068188735202","role":"admin","message":"Suspended staff account \"Auntie Linda\" (ADM-001) by System Admin (ADM-002) (on leave).","username":"linda","eventType":"statusChanged","timestamp":"2026-12-12T17:36:28.735265","terminalId":"POS-TERM-01"},{"id":"1797067781267974","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-12T17:29:41.267994","terminalId":"POS-TERM-01"},{"id":"1797067672054350","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-12T17:27:52.054497","terminalId":"POS-TERM-01"},{"id":"1797067301640451","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-12T17:21:41.640460","terminalId":"POS-TERM-01"},{"id":"1797066868235925","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-12T17:14:28.235937","terminalId":"POS-TERM-01"},{"id":"1797066830867056","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-12T17:13:50.867065","terminalId":"POS-TERM-01"},{"id":"1797066744181075","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-12T17:12:24.181093","terminalId":"POS-TERM-01"},{"id":"1797066710370307","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-12T17:11:50.370317","terminalId":"POS-TERM-01"},{"id":"1797066683638917","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-12T17:11:23.638932","terminalId":"POS-TERM-01"},{"id":"1797066631405459","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-12T17:10:31.405471","terminalId":"POS-TERM-01"},{"id":"1797066592105025","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-12T17:09:52.105033","terminalId":"POS-TERM-01"},{"id":"aud-seed-3","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-12T16:17:01.001228","terminalId":"POS-TERM-01"},{"id":"aud-seed-2","role":"manager","message":"Signed in via Username \u0026 Password (Manager • MGR-001).","username":"manager","eventType":"loginSuccess","timestamp":"2026-12-12T14:44:01.001228","terminalId":"POS-TERM-01"},{"id":"aud-seed-1","role":"admin","message":"Verified morning shift roster \u0026 Quick PIN access for POS-TERM-01.","username":"linda","eventType":"userUpdated","timestamp":"2026-12-12T11:49:01.001228","terminalId":"POS-TERM-01"},{"id":"1796896582274238","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-10T17:56:22.274245","terminalId":"POS-TERM-01"},{"id":"1796896576459831","role":null,"message":"Incorrect 4-digit PIN for Auntie Linda. (4 attempts left)","username":"linda","eventType":"loginFailed","timestamp":"2026-12-10T17:56:16.459839","terminalId":"POS-TERM-01"},{"id":"1796637021594858","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-07T17:50:21.594866","terminalId":"POS-TERM-01"},{"id":"1796217191999098","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-003).","username":"jessie.anne","eventType":"loginSuccess","timestamp":"2026-12-02T21:13:11.999105","terminalId":"POS-TERM-01"},{"id":"1796217187658546","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-02T21:13:07.658555","terminalId":"POS-TERM-01"},{"id":"1796217178110347","role":"admin","message":"Created staff account \"Jessie\" (Admin • ADM-003) by System Admin (ADM-002).","username":"jessie.anne","eventType":"userCreated","timestamp":"2026-12-02T21:12:58.110354","terminalId":"POS-TERM-01"},{"id":"1796216973950057","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-02T21:09:33.950064","terminalId":"POS-TERM-01"},{"id":"1796216972763889","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-02T21:09:32.763894","terminalId":"POS-TERM-01"},{"id":"1796216971401225","role":null,"message":"Incorrect 4-digit PIN for Auntie Linda. (4 attempts left)","username":"linda","eventType":"loginFailed","timestamp":"2026-12-02T21:09:31.401233","terminalId":"POS-TERM-01"},{"id":"1796216964523365","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-02T21:09:24.523376","terminalId":"POS-TERM-01"},{"id":"1796216938567525","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-02T21:08:58.567531","terminalId":"POS-TERM-01"},{"id":"1796216851918744","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T21:07:31.918751","terminalId":"POS-TERM-01"},{"id":"1796216848967663","role":null,"message":"Incorrect 4-digit PIN for Claire. (4 attempts left)","username":"claire","eventType":"loginFailed","timestamp":"2026-12-02T21:07:28.967672","terminalId":"POS-TERM-01"},{"id":"1796216844234698","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-02T21:07:24.234706","terminalId":"POS-TERM-01"},{"id":"1796216774142729","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T21:06:14.142735","terminalId":"POS-TERM-01"},{"id":"1796216733608330","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T21:05:33.608334","terminalId":"POS-TERM-01"},{"id":"1796216728437398","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-02T21:05:28.437404","terminalId":"POS-TERM-01"},{"id":"1796216702102447","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T21:05:02.102457","terminalId":"POS-TERM-01"},{"id":"1796213723981800","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T20:15:23.981807","terminalId":"POS-TERM-01"},{"id":"1796213670464467","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T20:14:30.464475","terminalId":"POS-TERM-01"},{"id":"1796213550265321","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T20:12:30.265327","terminalId":"POS-TERM-01"},{"id":"1796210493233687","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T19:21:33.233694","terminalId":"POS-TERM-01"},{"id":"1796210489244416","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-12-02T19:21:29.244424","terminalId":"POS-TERM-01"},{"id":"1796210476883624","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-12-02T19:21:16.883631","terminalId":"POS-TERM-01"},{"id":"1796210474720665","role":null,"message":"Incorrect 4-digit PIN for System Admin. (4 attempts left)","username":"admin","eventType":"loginFailed","timestamp":"2026-12-02T19:21:14.720671","terminalId":"POS-TERM-01"},{"id":"1796210469365999","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-12-02T19:21:09.366006","terminalId":"POS-TERM-01"},{"id":"1796210462637893","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-12-02T19:21:02.637898","terminalId":"POS-TERM-01"},{"id":"1795182366694290","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-11-20T21:46:06.694294","terminalId":"POS-TERM-01"},{"id":"1795182361595879","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-11-20T21:46:01.595885","terminalId":"POS-TERM-01"},{"id":"1795138965306423","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-11-20T09:42:45.306426","terminalId":"POS-TERM-01"},{"id":"1794879645775449","role":"cashier","message":"User signed out from terminal.","username":"claire","eventType":"logout","timestamp":"2026-11-17T09:40:45.775455","terminalId":"POS-TERM-01"},{"id":"1794879642810531","role":"cashier","message":"Signed in via Quick PIN (Cashier • CSH-001).","username":"claire","eventType":"loginSuccess","timestamp":"2026-11-17T09:40:42.810535","terminalId":"POS-TERM-01"},{"id":"1794642375606787","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-11-14T15:46:15.606793","terminalId":"POS-TERM-01"},{"id":"1794310962164638","role":"admin","message":"User signed out from terminal.","username":"admin","eventType":"logout","timestamp":"2026-11-10T19:42:42.164643","terminalId":"POS-TERM-01"},{"id":"1794310945369124","role":"admin","message":"Signed in via Quick PIN (Admin • ADM-002).","username":"admin","eventType":"loginSuccess","timestamp":"2026-11-10T19:42:25.369131","terminalId":"POS-TERM-01"}],"customOrders":[{"id":"co-1","pickup":"2026-10-22T14:00:00.000","status":"inProgress","userId":"u-cashier-1","details":"2-Tier Carrot Cake with cream cheese frosting, \"Happy 60th Birthday Lola!\" dedication","contactNo":"09171234567","createdAt":null,"itemCount":1,"receiptNo":null,"cashierCode":"CSH-001","cashierName":"Claire","customerName":"Maria Santos","paymentMethod":"GCASH","totalCentavos":240000,"transactionId":null,"depositCentavos":120000,"paymentReferenceNo":"GC-55182930"},{"id":"co-2","pickup":"2026-10-21T10:30:00.000","status":"ready","userId":"u-cashier-2","details":"Whole Strawberry Shortcake + 2 Boxes of Choco Chip Cookies","contactNo":"09189876543","createdAt":null,"itemCount":3,"receiptNo":null,"cashierCode":"CSH-002","cashierName":"Marco","customerName":"Carlo Reyes","paymentMethod":"CASH","totalCentavos":162000,"transactionId":null,"depositCentavos":100000,"paymentReferenceNo":"CASH-TENDER"},{"id":"co-3","pickup":"2026-10-19T16:00:00.000","status":"pickedUp","userId":"u-cashier-1","details":"Custom Bento Cake (Matcha \u0026 Chocolate) with gold leaf","contactNo":"09205554321","createdAt":null,"itemCount":2,"receiptNo":"OR-20261019-CO03","cashierCode":"CSH-001","cashierName":"Claire","customerName":"Angela Dela Cruz","paymentMethod":"MAYA","totalCentavos":95000,"transactionId":null,"depositCentavos":95000,"paymentReferenceNo":"MY-66291044"}],"transactions":[{"date":"2026-12-02T20:32:21.324477","items":[{"itemId":"TI-0012-1","batchId":"BTH-2610-02","quantity":10,"productId":"p-strawberry-cake","productCode":"CK-002","productName":"Strawberry Cake","variantLabel":"Sliced","transactionId":"TXN-20261202-0012","lineTotalCentavos":190000,"unitPriceCentavos":19000},{"itemId":"TI-0012-2","batchId":"BTH-2610-02","quantity":5,"productId":"p-strawberry-cake","productCode":"CK-002","productName":"Strawberry Cake","variantLabel":"Tub","transactionId":"TXN-20261202-0012","lineTotalCentavos":190000,"unitPriceCentavos":38000},{"itemId":"TI-0012-3","batchId":"BTH-2610-03","quantity":16,"productId":"p-chocolate-cake","productCode":"CK-003","productName":"Chocolate Moist Cake","variantLabel":"Sliced","transactionId":"TXN-20261202-0012","lineTotalCentavos":280000,"unitPriceCentavos":17500},{"itemId":"TI-0012-4","batchId":"BTH-2610-03","quantity":2,"productId":"p-chocolate-cake","productCode":"CK-003","productName":"Chocolate Moist Cake","variantLabel":"Whole","transactionId":"TXN-20261202-0012","lineTotalCentavos":160000,"unitPriceCentavos":80000},{"itemId":"TI-0012-5","batchId":"BTH-2610-04","quantity":30,"productId":"p-cookies","productCode":"BP-001","productName":"Choco Chip Cookies","variantLabel":"Piece","transactionId":"TXN-20261202-0012","lineTotalCentavos":195000,"unitPriceCentavos":6500},{"itemId":"TI-0012-6","batchId":"BTH-2610-04","quantity":6,"productId":"p-cookies","productCode":"BP-001","productName":"Choco Chip Cookies","variantLabel":"Box of 6","transactionId":"TXN-20261202-0012","lineTotalCentavos":210000,"unitPriceCentavos":35000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-12-02T20:32:21.324477","verified":true,"paymentId":"PAY-20261202-0012","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261202-0012","amountPaidCentavos":1225000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261202-0012","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261202-0012","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":1225000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":1225000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-12-02T20:14:54.324518","items":[{"itemId":"TI-0011-1","batchId":"BTH-2610-01","quantity":12,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","transactionId":"TXN-20261202-0011","lineTotalCentavos":216000,"unitPriceCentavos":18000},{"itemId":"TI-0011-2","batchId":"BTH-2610-01","quantity":6,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Tub","transactionId":"TXN-20261202-0011","lineTotalCentavos":216000,"unitPriceCentavos":36000},{"itemId":"TI-0011-3","batchId":"BTH-2610-01","quantity":2,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Whole","transactionId":"TXN-20261202-0011","lineTotalCentavos":170000,"unitPriceCentavos":85000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-12-02T20:14:54.324518","verified":true,"paymentId":"PAY-20261202-0011","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261202-0011","amountPaidCentavos":602000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261202-0011","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261202-0011","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":602000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":602000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-12-02T19:22:23.763475","items":[{"itemId":"TI-0010-1","batchId":"BTH-2610-01","quantity":8,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","transactionId":"TXN-20261202-0010","lineTotalCentavos":144000,"unitPriceCentavos":18000},{"itemId":"TI-0010-2","batchId":"BTH-2610-01","quantity":6,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Tub","transactionId":"TXN-20261202-0010","lineTotalCentavos":216000,"unitPriceCentavos":36000},{"itemId":"TI-0010-3","batchId":"BTH-2610-01","quantity":2,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Whole","transactionId":"TXN-20261202-0010","lineTotalCentavos":170000,"unitPriceCentavos":85000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-12-02T19:22:23.763475","verified":true,"paymentId":"PAY-20261202-0010","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261202-0010","amountPaidCentavos":530000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261202-0010","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261202-0010","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":530000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":530000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-11-20T21:46:16.978228","items":[{"itemId":"TI-0009-1","batchId":"BTH-2610-01","quantity":4,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","transactionId":"TXN-20261120-0009","lineTotalCentavos":72000,"unitPriceCentavos":18000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-11-20T21:46:16.978228","verified":true,"paymentId":"PAY-20261120-0009","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261120-0009","amountPaidCentavos":72000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261120-0009","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261120-0009","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":72000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":72000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-11-10T19:42:17.687075","items":[{"itemId":"TI-0008-1","batchId":"BTH-STD","quantity":1,"productId":"p-matcha-latte","productCode":"DR-004","productName":"Matcha Latte","variantLabel":"Medium (Hot)","transactionId":"TXN-20261110-0008","lineTotalCentavos":16500,"unitPriceCentavos":16500}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-11-10T19:42:17.687075","verified":true,"paymentId":"PAY-20261110-0008","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261110-0008","amountPaidCentavos":16500,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261110-0008","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261110-0008","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":16500,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":16500,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-11-10T11:22:49.811455","items":[{"itemId":"TI-0007-1","batchId":"BTH-2610-05","quantity":4,"productId":"p-croissant","productCode":"BP-002","productName":"Butter Croissant","variantLabel":"Regular","transactionId":"TXN-20261110-0007","lineTotalCentavos":38000,"unitPriceCentavos":9500}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-11-10T11:22:49.811455","verified":true,"paymentId":"PAY-20261110-0007","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261110-0007","amountPaidCentavos":38000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261110-0007","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261110-0007","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":38000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":38000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-11-09T14:58:07.207221","items":[{"itemId":"TI-0006-1","batchId":"BTH-2610-01","quantity":7,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","transactionId":"TXN-20261109-0006","lineTotalCentavos":126000,"unitPriceCentavos":18000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-11-09T14:58:07.207221","verified":true,"paymentId":"PAY-20261109-0006","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261109-0006","amountPaidCentavos":126000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261109-0006","cashierName":"Claire","authorizedBy":null,"customerName":"Walk-in Customer","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261109-0006","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":126000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":126000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-10-24T15:20:00.000","items":[{"itemId":"TI-1008","batchId":"BTH-2610-09","quantity":2,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","transactionId":"TXN-20261024-005","lineTotalCentavos":36000,"unitPriceCentavos":18000},{"itemId":"TI-1009","batchId":"BTH-2610-06","quantity":1,"productId":"p-ensaymada","productCode":"BP-003","productName":"Cheese Ensaymada","variantLabel":"Box of 4","transactionId":"TXN-20261024-005","lineTotalCentavos":28000,"unitPriceCentavos":28000}],"notes":"Include extra napkins and pastry fork","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-10-24T15:20:00.000","verified":true,"paymentId":"PAY-20261024-005","verifiedAt":"2026-12-12T17:34:27.126251","verifiedBy":"System Admin","referenceNo":"MY-8841029374","paymentMethod":"MAYA","transactionId":"TXN-20261024-005","amountPaidCentavos":64000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261024-0005","cashierName":"Claire","authorizedBy":null,"customerName":"Elena Villanueva","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261024-005","idempotencyKey":null,"fulfillmentType":"Dine-In","subtotalCentavos":64000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":64000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-10-24T13:05:00.000","items":[{"itemId":"TI-1006","batchId":"BTH-2610-03","quantity":1,"productId":"p-chocolate-cake","productCode":"CK-003","productName":"Chocolate Moist Cake","variantLabel":"Whole","transactionId":"TXN-20261024-004","lineTotalCentavos":80000,"unitPriceCentavos":80000}],"notes":"Office meeting pastry box","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-10-24T13:05:00.000","verified":true,"paymentId":"PAY-20261024-004","verifiedAt":"2026-10-24T14:00:00.000","verifiedBy":"Manager","referenceNo":"MB-7729103845","paymentMethod":"MARIBANK","transactionId":"TXN-20261024-004","amountPaidCentavos":80000,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261024-0004","cashierName":"Claire","authorizedBy":null,"customerName":"Marco Reyes","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261024-004","idempotencyKey":null,"fulfillmentType":"Take-Out","subtotalCentavos":80000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":80000,"discountAmountCentavos":0,"refundedAmountCentavos":0},{"date":"2026-10-23T16:30:00.000","items":[{"itemId":"TI-1005","batchId":"BTH-2610-04","quantity":1,"productId":"p-cookies","productCode":"BP-001","productName":"Choco Chip Cookies","variantLabel":"Box of 6","transactionId":"TXN-20261023-003","lineTotalCentavos":35000,"unitPriceCentavos":35000}],"notes":"Returned 1 Box of 6 cookies (switched to cake order)","status":"REFUNDED","userId":"u-cashier-1","payment":{"paidAt":"2026-10-23T16:30:00.000","verified":true,"paymentId":"PAY-20261023-003","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261023-003","amountPaidCentavos":40000,"changeAmountCentavos":5000},"actionAt":"2026-10-23T16:45:00.000","receiptNo":"OR-20261023-0003","cashierName":"Claire","authorizedBy":"Manager","customerName":"Patricia Gomez","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261023-003","idempotencyKey":null,"fulfillmentType":"Take-Out","subtotalCentavos":35000,"restockedOnReturn":true,"voidOrRefundReason":"Customer exchanged sealed cookie box within 15 mins","linkedCustomOrderId":null,"totalAmountCentavos":35000,"discountAmountCentavos":0,"refundedAmountCentavos":35000},{"date":"2026-10-21T10:42:00.000","items":[{"itemId":"TI-1003","batchId":"BTH-2610-02","quantity":1,"productId":"p-strawberry-cake","productCode":"CK-002","productName":"Strawberry Cake","variantLabel":"Whole","transactionId":"TXN-20261021-002","lineTotalCentavos":92000,"unitPriceCentavos":92000}],"notes":"Happy Birthday dedication on box","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-10-21T10:42:00.000","verified":true,"paymentId":"PAY-20261021-002","verifiedAt":"2026-10-21T17:00:00.000","verifiedBy":"Admin","referenceNo":"GC-9048271632","paymentMethod":"GCASH","transactionId":"TXN-20261021-002","amountPaidCentavos":73600,"changeAmountCentavos":0},"actionAt":null,"receiptNo":"OR-20261021-0002","cashierName":"Claire","authorizedBy":null,"customerName":"Lola Rosa (Senior ID)","discountType":"PERCENT","discountValue":20,"transactionId":"TXN-20261021-002","idempotencyKey":null,"fulfillmentType":"Pickup","subtotalCentavos":92000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":73600,"discountAmountCentavos":18400,"refundedAmountCentavos":0},{"date":"2026-10-21T09:15:00.000","items":[{"itemId":"TI-1001","batchId":"BTH-2610-01","quantity":1,"productId":"p-carrot-cake","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Tub","transactionId":"TXN-20261021-001","lineTotalCentavos":36000,"unitPriceCentavos":36000},{"itemId":"TI-1002","batchId":"BTH-2610-12","quantity":1,"productId":"p-matcha-latte","productCode":"DR-004","productName":"Matcha Latte","variantLabel":"Cold","transactionId":"TXN-20261021-001","lineTotalCentavos":18000,"unitPriceCentavos":18000}],"notes":"","status":"COMPLETED","userId":"u-cashier-1","payment":{"paidAt":"2026-10-21T09:15:00.000","verified":true,"paymentId":"PAY-20261021-001","verifiedAt":null,"verifiedBy":null,"referenceNo":"CASH-TENDER","paymentMethod":"CASH","transactionId":"TXN-20261021-001","amountPaidCentavos":60000,"changeAmountCentavos":6000},"actionAt":null,"receiptNo":"OR-20261021-0001","cashierName":"Claire","authorizedBy":null,"customerName":"Maria Santos","discountType":"NONE","discountValue":0,"transactionId":"TXN-20261021-001","idempotencyKey":null,"fulfillmentType":"Take-Out","subtotalCentavos":54000,"restockedOnReturn":true,"voidOrRefundReason":null,"linkedCustomOrderId":null,"totalAmountCentavos":54000,"discountAmountCentavos":0,"refundedAmountCentavos":0}],"staffAccounts":[{"salt":"s-linda-1a9d","user":{"id":"u-admin-2","role":"admin","email":"linda@auntielindas.ph","notes":"Bakeshop founder \u0026 primary system administrator.","active":true,"username":"linda","contactNo":"0917-888-0101","createdAt":"2026-01-10T08:00:00.000","pinEnabled":true,"displayName":"Auntie Linda","lastLoginAt":"2026-10-24T07:30:00.000","employeeCode":"ADM-001","lastLoginMode":"credentials","shiftSchedule":"Full Day / Owner-Executive","customPermissions":null},"pinHash":"ee332c782315133dc67533a791aabd9fcf9242a2dd00586ab5a3ff741f16b518","updatedAt":"2026-12-12T17:36:41.438771","passwordHash":"609b063f46eabed910aa5b4ab2f18a443d64ab018bc14db13133a2beea12b607"},{"salt":"s-admin-3e5f","user":{"id":"u-admin-1","role":"admin","email":"admin@auntielindas.ph","notes":"IT \u0026 POS system configuration administrator.","active":true,"username":"admin","contactNo":"0917-888-0102","createdAt":"2026-01-15T09:00:00.000","pinEnabled":true,"displayName":"System Admin","lastLoginAt":"2026-12-12T17:29:41.267725","employeeCode":"ADM-002","lastLoginMode":"quickPin","shiftSchedule":"Full Day / Flexible","customPermissions":null},"pinHash":"2d8fdaa6fdc4a40857a107127b6ed9970c7a87ae62f48b02940b6bb0ce9bde4f","updatedAt":"2026-12-12T17:29:41.267725","passwordHash":"1a62fe78bdb76de2d96c9cff1f5e68370e82a45d011afccde97ce9f227c29b18"},{"salt":"s-manager-7d8e","user":{"id":"u-manager-1","role":"manager","email":"marco.mgr@auntielindas.ph","notes":"Store manager overseeing FIFO bakes, voids, refunds, and daily settlement.","active":true,"username":"manager","contactNo":"0917-555-0201","createdAt":"2026-02-01T08:30:00.000","pinEnabled":true,"displayName":"Marco","lastLoginAt":"2026-10-24T09:45:00.000","employeeCode":"MGR-001","lastLoginMode":"credentials","shiftSchedule":"Morning Shift (6:00 AM – 2:00 PM)","customPermissions":null},"pinHash":"a55a8715926e65383dd3b9847a14bc2311648846b35cae3b80650ade3c0617df","updatedAt":"2026-02-01T08:30:00.000","passwordHash":"c6f22b8089c014a7ed04658988a26ce4e1c9d15da3c4715fb055330d82e46e4d"},{"salt":"s-claire-9f2a","user":{"id":"u-cashier-1","role":"cashier","email":"claire@auntielindas.ph","notes":"Lead front-counter cashier \u0026 custom cake order specialist.","active":true,"username":"claire","contactNo":"0917-333-0301","createdAt":"2026-03-12T07:45:00.000","pinEnabled":true,"displayName":"Claire","lastLoginAt":"2026-12-12T17:09:52.104529","employeeCode":"CSH-001","lastLoginMode":"quickPin","shiftSchedule":"Morning Shift (6:00 AM – 2:00 PM)","customPermissions":null},"pinHash":"eafce6f9b8ddf2e7ee00e97909b0073a5d2caeef0cc1f1f6ba36f9af85f41a4c","updatedAt":"2026-12-12T17:09:52.104529","passwordHash":"2d82769c616b5b2f7a8b373f077975cb5f9bd100a7880cf76ee4263ff19492f8"},{"salt":"s-cashier-4b1c","user":{"id":"u-cashier-2","role":"cashier","email":"cashier1@auntielindas.ph","notes":"Afternoon \u0026 closing shift POS counter cashier.","active":true,"username":"cashier","contactNo":"0917-333-0302","createdAt":"2026-04-05T13:30:00.000","pinEnabled":true,"displayName":"Cashier 1","lastLoginAt":"2026-10-23T21:50:00.000","employeeCode":"CSH-002","lastLoginMode":"quickPin","shiftSchedule":"Afternoon Shift (2:00 PM – 10:00 PM)","customPermissions":null},"pinHash":"3ed87666cef4a8a91fa07b884af61177fcf7b86d4d766af0bf9e10845aa4c183","updatedAt":"2026-04-05T13:30:00.000","passwordHash":"216c266e3d4948105ff9f269c64bc981835cf376ed2e0970031eb57193c65c15"},{"salt":"s-jessie.anne-661a66","user":{"id":"u-admin-1796217178096496","role":"admin","email":"jessie@gmail.com","notes":"Admin","active":true,"username":"jessie.anne","contactNo":"09456761","createdAt":"2026-12-02T21:12:58.096496","pinEnabled":true,"displayName":"Jessie","lastLoginAt":"2026-12-02T21:13:11.999008","employeeCode":"ADM-003","lastLoginMode":"quickPin","shiftSchedule":"Morning Shift (6:00 AM – 2:00 PM)","customPermissions":null},"pinHash":"c35341c09e41d0751b3207d3ea4150d63fdd426923af912187e515ea3b67ffb5","updatedAt":"2026-12-02T21:13:11.999008","passwordHash":"92d27aefde060024f78a0cfe40c2ee1a215e7b187e0532f218b68d734d73d2d1"}],"stockMovements":[{"type":"Spoilage / Expired","notes":"End-of-morning pastry tray quality check; 2 pieces overly dry.","batchId":"BTH-2610-05","newStock":4,"qtyDelta":-2,"productId":"p-croissant","timestamp":"2026-10-21T09:45:00.000","movementId":"MOV-2610-004","performedBy":"Admin","productCode":"BP-002","productName":"Butter Croissant","variantLabel":"Regular","previousStock":6,"unitValueCentavos":9500},{"type":"Fresh Batch (Bake-In)","notes":"Morning oven batch #2 freshly frosted.","batchId":"BTH-2610-09","newStock":20,"qtyDelta":12,"productId":"p-carrot-cake","timestamp":"2026-10-21T07:00:00.000","movementId":"MOV-2610-003","performedBy":"Admin","productCode":"CK-001","productName":"Carrot Cake","variantLabel":"Sliced","previousStock":8,"unitValueCentavos":18000},{"type":"Damaged / Crushed","notes":"Top glaze smudged during chiller transfer; pulled from display.","batchId":"BTH-2610-02","newStock":0,"qtyDelta":-1,"productId":"p-strawberry-cake","timestamp":"2026-10-20T17:15:00.000","movementId":"MOV-2610-002","performedBy":"Manager","productCode":"CK-002","productName":"Strawberry Cake","variantLabel":"Whole","previousStock":1,"unitValueCentavos":92000},{"type":"Fresh Batch (Bake-In)","notes":"Standard morning brioche bake.","batchId":"BTH-2610-06","newStock":30,"qtyDelta":24,"productId":"p-ensaymada","timestamp":"2026-10-20T06:45:00.000","movementId":"MOV-2610-001","performedBy":"Admin","productCode":"BP-003","productName":"Cheese Ensaymada","variantLabel":"Solo","previousStock":6,"unitValueCentavos":7500}],"transactionAudits":[{"type":"Payment Ref Verified","reason":"Updated Ref: MY-8841029374 • Customer: Elena Villanueva","auditId":"AUD-1015","receiptNo":"OR-20261024-0005","timestamp":"2026-12-12T17:34:27.126313","performedBy":"System Admin","authorizedBy":"System Admin","paymentMethod":"MAYA","transactionId":"TXN-20261024-005","amountImpactCentavos":64000},{"type":"Customer / Notes Updated","reason":"Updated Ref: MY-8841029374 • Customer: Elena Villanueva","auditId":"AUD-1014","receiptNo":"OR-20261024-0005","timestamp":"2026-12-12T17:27:29.387457","performedBy":"System Admin","authorizedBy":"System Admin","paymentMethod":"MAYA","transactionId":"TXN-20261024-005","amountImpactCentavos":64000},{"type":"Payment Ref Verified","reason":"Verified Maya reference MY-8841029374","auditId":"AUD-1013","receiptNo":"OR-20261024-0005","timestamp":"2026-12-12T17:27:24.593163","performedBy":"System Admin","authorizedBy":"System Admin","paymentMethod":"MAYA","transactionId":"TXN-20261024-005","amountImpactCentavos":64000},{"type":"Sale Recorded","reason":"Dine-In order (69 items) • Ref: CASH-TENDER","auditId":"AUD-1012","receiptNo":"OR-20261202-0012","timestamp":"2026-12-02T20:32:21.324477","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261202-0012","amountImpactCentavos":1225000},{"type":"Sale Recorded","reason":"Dine-In order (20 items) • Ref: CASH-TENDER","auditId":"AUD-1011","receiptNo":"OR-20261202-0011","timestamp":"2026-12-02T20:14:54.324518","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261202-0011","amountImpactCentavos":602000},{"type":"Sale Recorded","reason":"Dine-In order (16 items) • Ref: CASH-TENDER","auditId":"AUD-1010","receiptNo":"OR-20261202-0010","timestamp":"2026-12-02T19:22:23.763475","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261202-0010","amountImpactCentavos":530000},{"type":"Sale Recorded","reason":"Dine-In order (4 items) • Ref: CASH-TENDER","auditId":"AUD-1009","receiptNo":"OR-20261120-0009","timestamp":"2026-11-20T21:46:16.978228","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261120-0009","amountImpactCentavos":72000},{"type":"Sale Recorded","reason":"Dine-In order (1 items) • Ref: CASH-TENDER","auditId":"AUD-1008","receiptNo":"OR-20261110-0008","timestamp":"2026-11-10T19:42:17.687075","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261110-0008","amountImpactCentavos":16500},{"type":"Sale Recorded","reason":"Dine-In order (4 items) • Ref: CASH-TENDER","auditId":"AUD-1007","receiptNo":"OR-20261110-0007","timestamp":"2026-11-10T11:22:49.811455","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261110-0007","amountImpactCentavos":38000},{"type":"Sale Recorded","reason":"Dine-In order (7 items) • Ref: CASH-TENDER","auditId":"AUD-1006","receiptNo":"OR-20261109-0006","timestamp":"2026-11-09T14:58:07.207221","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261109-0006","amountImpactCentavos":126000},{"type":"Sale Recorded","reason":"Dine-In order settled via Maya (Ref: MY-8841029374)","auditId":"AUD-1005","receiptNo":"OR-20261024-0005","timestamp":"2026-10-24T15:20:00.000","performedBy":"Claire","authorizedBy":null,"paymentMethod":"MAYA","transactionId":"TXN-20261024-005","amountImpactCentavos":64000},{"type":"Payment Ref Verified","reason":"Verified MariBank settlement ref MB-7729103845","auditId":"AUD-1004","receiptNo":"OR-20261024-0004","timestamp":"2026-10-24T14:00:00.000","performedBy":"Manager","authorizedBy":"Manager","paymentMethod":"MARIBANK","transactionId":"TXN-20261024-004","amountImpactCentavos":80000},{"type":"Full Refund Issued","reason":"Customer exchanged sealed cookie box within 15 mins (Restocked to BTH-2610-04)","auditId":"AUD-1003","receiptNo":"OR-20261023-0003","timestamp":"2026-10-23T16:45:00.000","performedBy":"Claire","authorizedBy":"Manager","paymentMethod":"CASH","transactionId":"TXN-20261023-003","amountImpactCentavos":35000},{"type":"Sale Recorded","reason":"Senior / PWD 20% discount applied • GCash Ref GC-9048271632","auditId":"AUD-1002","receiptNo":"OR-20261021-0002","timestamp":"2026-10-21T10:42:00.000","performedBy":"Claire","authorizedBy":null,"paymentMethod":"GCASH","transactionId":"TXN-20261021-002","amountImpactCentavos":73600},{"type":"Sale Recorded","reason":"Take-Out order settled in Cash (Tendered ₱600.00, Change ₱60.00)","auditId":"AUD-1001","receiptNo":"OR-20261021-0001","timestamp":"2026-10-21T09:15:00.000","performedBy":"Claire","authorizedBy":null,"paymentMethod":"CASH","transactionId":"TXN-20261021-001","amountImpactCentavos":54000}]}$pos_snapshot_json$::jsonb,
    'POS-TERM-01',
    '2026-12-12T09:38:08.950879+00:00'::timestamptz
)
ON CONFLICT (store_id) DO UPDATE
SET payload = EXCLUDED.payload,
    updated_by = EXCLUDED.updated_by,
    updated_at = EXCLUDED.updated_at;
COMMIT;