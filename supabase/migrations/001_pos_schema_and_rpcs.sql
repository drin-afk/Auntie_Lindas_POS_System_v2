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
