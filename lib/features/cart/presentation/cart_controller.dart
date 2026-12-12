import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../custom_orders/domain/custom_order.dart';
import '../../menu/domain/product.dart';
import '../domain/cart.dart';

/// Manages the active cashier shopping basket, stock limits, discounts, and payment inputs.
///
/// Uses Riverpod's [StateNotifier] so any UI widget watching [cartProvider]
/// automatically redraws whenever items, quantities, or discounts change.
class CartController extends StateNotifier<CartState> {
  /// Creates an empty shopping cart with default payment settings.
  CartController() : super(const CartState());

  // Products with per-option stock (e.g. Sliced / Whole) are validated per
  // option; other products share one stock across all of their variants.
  int _qtyOf(Product p, {String? excludeKey}) => state.items
      .where((e) => e.product.id == p.id && e.key != excludeKey)
      .fold(0, (s, e) => s + e.qty);

  int _qtyOfOption(Product p, ProductVariant v, {String? excludeKey}) => state
      .items
      .where((e) =>
          e.product.id == p.id &&
          e.variant.label == v.label &&
          e.key != excludeKey)
      .fold(0, (s, e) => s + e.qty);

  /// Calculates how many more units of [v] for product [p] can be added to the cart.
  ///
  /// Subtracts units already in the basket, optionally skipping the line with
  /// [excludeKey] when editing an existing cart row.
  int availableFor(Product p, ProductVariant v, {String? excludeKey}) {
    final remaining = p.tracksVariantStock
        ? p.stockFor(v) - _qtyOfOption(p, v, excludeKey: excludeKey)
        : p.stock - _qtyOf(p, excludeKey: excludeKey);
    return remaining < 0 ? 0 : remaining;
  }

  /// Returns the total quantity of [productId] currently in the cart across all variants.
  int qtyInCartForProduct(String productId) => state.items
      .where((e) => e.product.id == productId)
      .fold(0, (s, e) => s + e.qty);

  /// Adds [qty] units of [p] (and optional [variant] or [batchId]) to the cart.
  ///
  /// Returns `false` if the product has no options or adding [qty] would exceed
  /// available stock.
  bool add(
    Product p, {
    ProductVariant? variant,
    String? batchId,
    int qty = 1,
  }) {
    // Step 1: Reject invalid quantities or products without configured options.
    if (p.options.isEmpty || qty < 1) return false;

    // Step 2: Select the requested variant, or fall back to the first in-stock variant.
    final v = variant ?? p.firstAvailableOption ?? p.options.first;

    // Step 3: Prevent adding more units than are physically available in stock.
    if (qty > availableFor(p, v)) return false;

    // Step 4: Build a unique line key (productId::variantLabel) and bind the oldest active FIFO batch.
    final key = CartItem.keyOf(p, v);
    final resolvedBatch = batchId ?? p.activeBatch?.batchId;
    final items = [...state.items];
    final i = items.indexWhere((e) => e.key == key);

    // Step 5: Insert a new basket line or increment the quantity if the same variant is already in the cart.
    if (i < 0) {
      items.add(CartItem(p, v, qty, batchId: resolvedBatch));
    } else {
      items[i] = items[i].withQty(
        items[i].qty + qty,
        batchId: batchId ?? items[i].batchId ?? resolvedBatch,
      );
    }
    state = state.copyWith(items: items);
    return true;
  }

  /// Decreases the quantity of the cart line matching [key] by `1`, removing it at `0`.
  void decrement(String key) {
    final items = <CartItem>[];
    for (final e in state.items) {
      if (e.key != key) {
        items.add(e);
      } else if (e.qty > 1) {
        // Keep the item with quantity reduced by 1; items with qty == 1 are dropped.
        items.add(e.withQty(e.qty - 1));
      }
    }
    state = state.copyWith(items: items);
  }

  /// Removes the entire cart line matching [key].
  void remove(String key) => state =
      state.copyWith(items: state.items.where((e) => e.key != key).toList());

  /// Updates the variant [v], quantity [qty], or [batchId] of the cart line matching [key].
  ///
  /// Merges lines automatically if the new variant already exists in the basket.
  /// Returns `false` if [qty] is invalid or exceeds available stock.
  bool update(
    String key,
    ProductVariant v,
    int qty, {
    String? batchId,
  }) {
    final idx = state.items.indexWhere((e) => e.key == key);
    if (idx < 0) return false;
    final old = state.items[idx];
    if (qty < 1) return false;
    // When switching options, the target option's existing line will be merged,
    // so validate against everything except the line being edited.
    if (qty > availableFor(old.product, v, excludeKey: key)) {
      return false;
    }
    final newKey = CartItem.keyOf(old.product, v);
    final targetBatch =
        batchId ?? old.batchId ?? old.product.activeBatch?.batchId;
    final items = state.items.where((e) => e.key != key).toList();
    final j = items.indexWhere((e) => e.key == newKey);
    if (j >= 0) {
      // Merge into the existing line for the same product + variant.
      items[j] = items[j].withQty(
        items[j].qty + qty,
        batchId: targetBatch,
      );
    } else {
      // Re-insert the updated line at its original position in the basket.
      items.insert(
        idx.clamp(0, items.length),
        CartItem(old.product, v, qty, batchId: targetBatch),
      );
    }
    state = state.copyWith(items: items);
    return true;
  }

  /// Empties the basket after checkout while remembering the last selected payment method.
  void clear() => state = CartState(payment: state.payment);

  /// Updates the walk-in customer name printed on the receipt.
  void setCustomer(String v) => state = state.copyWith(customer: v);

  /// Updates optional kitchen or counter notes attached to the order.
  void setNotes(String v) => state = state.copyWith(notes: v);

  /// Applies a [DiscountOption] (such as Senior/PWD 20%) to the basket.
  void setDiscount(DiscountOption d) => state = state.copyWith(discount: d);

  /// Selects the active [PaymentMethod] (`CASH`, `GCASH`, `MAYA`, or `MARIBANK`).
  void setPayment(PaymentMethod m) => state = state.copyWith(payment: m);

  /// Sets whether the order is Dine-In, Take-Out, or Pickup.
  void setFulfillmentType(OrderFulfillmentType t) =>
      state = state.copyWith(fulfillmentType: t);

  /// Sets the cash tendered in integer centavos, clamping negative inputs to `0`.
  void setTenderedCentavos(int c) =>
      state = state.copyWith(tenderedCentavos: c < 0 ? 0 : c);

  /// Stores the e-wallet reference number entered by the cashier.
  void setReferenceNo(String refNo) =>
      state = state.copyWith(referenceNo: refNo);

  /// Links this checkout to a custom cake order ID, or clears the link when `null`.
  void setLinkedCustomOrderId(String? orderId) => state = state.copyWith(
        linkedCustomOrderId: orderId,
        clearLinkedCustomOrder: orderId == null,
      );

  /// Replaces the entire basket state when recalling a previously held order.
  void restoreState(CartState restored) => state = restored;
}

final cartProvider =
    StateNotifierProvider<CartController, CartState>((_) => CartController());

final _seedTransactions = <PosTransaction>[
  PosTransaction(
    transactionId: 'TXN-20261024-005',
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    receiptNo: 'OR-20261024-0005',
    date: DateTime(2026, 10, 24, 15, 20),
    subtotalCentavos: 64000,
    discountType: 'NONE',
    discountValue: 0,
    discountAmountCentavos: 0,
    totalAmountCentavos: 64000,
    status: TransactionStatus.completed,
    customerName: 'Elena Villanueva',
    notes: 'Include extra napkins and pastry fork',
    fulfillmentType: OrderFulfillmentType.dineIn,
    items: const [
      TransactionItemRecord(
        itemId: 'TI-1008',
        transactionId: 'TXN-20261024-005',
        productId: 'p-carrot-cake',
        productCode: 'CK-001',
        productName: 'Carrot Cake',
        variantLabel: 'Sliced',
        batchId: 'BTH-2610-09',
        quantity: 2,
        unitPriceCentavos: 18000,
        lineTotalCentavos: 36000,
      ),
      TransactionItemRecord(
        itemId: 'TI-1009',
        transactionId: 'TXN-20261024-005',
        productId: 'p-ensaymada',
        productCode: 'BP-003',
        productName: 'Cheese Ensaymada',
        variantLabel: 'Box of 4',
        batchId: 'BTH-2610-06',
        quantity: 1,
        unitPriceCentavos: 28000,
        lineTotalCentavos: 28000,
      ),
    ],
    payment: PaymentRecord(
      paymentId: 'PAY-20261024-005',
      transactionId: 'TXN-20261024-005',
      paymentMethod: PaymentMethod.maya,
      amountPaidCentavos: 64000,
      changeAmountCentavos: 0,
      referenceNo: 'MY-8841029374',
      paidAt: DateTime(2026, 10, 24, 15, 20),
      verified: false,
    ),
  ),
  PosTransaction(
    transactionId: 'TXN-20261024-004',
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    receiptNo: 'OR-20261024-0004',
    date: DateTime(2026, 10, 24, 13, 05),
    subtotalCentavos: 80000,
    discountType: 'NONE',
    discountValue: 0,
    discountAmountCentavos: 0,
    totalAmountCentavos: 80000,
    status: TransactionStatus.completed,
    customerName: 'Marco Reyes',
    notes: 'Office meeting pastry box',
    fulfillmentType: OrderFulfillmentType.takeOut,
    items: const [
      TransactionItemRecord(
        itemId: 'TI-1006',
        transactionId: 'TXN-20261024-004',
        productId: 'p-chocolate-cake',
        productCode: 'CK-003',
        productName: 'Chocolate Moist Cake',
        variantLabel: 'Whole',
        batchId: 'BTH-2610-03',
        quantity: 1,
        unitPriceCentavos: 80000,
        lineTotalCentavos: 80000,
      ),
    ],
    payment: PaymentRecord(
      paymentId: 'PAY-20261024-004',
      transactionId: 'TXN-20261024-004',
      paymentMethod: PaymentMethod.maribank,
      amountPaidCentavos: 80000,
      changeAmountCentavos: 0,
      referenceNo: 'MB-7729103845',
      paidAt: DateTime(2026, 10, 24, 13, 05),
      verified: true,
      verifiedBy: 'Manager',
      verifiedAt: DateTime(2026, 10, 24, 14, 00),
    ),
  ),
  PosTransaction(
    transactionId: 'TXN-20261023-003',
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    receiptNo: 'OR-20261023-0003',
    date: DateTime(2026, 10, 23, 16, 30),
    subtotalCentavos: 35000,
    discountType: 'NONE',
    discountValue: 0,
    discountAmountCentavos: 0,
    totalAmountCentavos: 35000,
    status: TransactionStatus.refunded,
    customerName: 'Patricia Gomez',
    notes: 'Returned 1 Box of 6 cookies (switched to cake order)',
    fulfillmentType: OrderFulfillmentType.takeOut,
    voidOrRefundReason: 'Customer exchanged sealed cookie box within 15 mins',
    authorizedBy: 'Manager',
    actionAt: DateTime(2026, 10, 23, 16, 45),
    refundedAmountCentavos: 35000,
    restockedOnReturn: true,
    items: const [
      TransactionItemRecord(
        itemId: 'TI-1005',
        transactionId: 'TXN-20261023-003',
        productId: 'p-cookies',
        productCode: 'BP-001',
        productName: 'Choco Chip Cookies',
        variantLabel: 'Box of 6',
        batchId: 'BTH-2610-04',
        quantity: 1,
        unitPriceCentavos: 35000,
        lineTotalCentavos: 35000,
      ),
    ],
    payment: PaymentRecord(
      paymentId: 'PAY-20261023-003',
      transactionId: 'TXN-20261023-003',
      paymentMethod: PaymentMethod.cash,
      amountPaidCentavos: 40000,
      changeAmountCentavos: 5000,
      referenceNo: 'CASH-TENDER',
      paidAt: DateTime(2026, 10, 23, 16, 30),
    ),
  ),
  PosTransaction(
    transactionId: 'TXN-20261021-002',
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    receiptNo: 'OR-20261021-0002',
    date: DateTime(2026, 10, 21, 10, 42),
    subtotalCentavos: 92000,
    discountType: 'PERCENT',
    discountValue: 20,
    discountAmountCentavos: 18400,
    totalAmountCentavos: 73600,
    status: TransactionStatus.completed,
    customerName: 'Lola Rosa (Senior ID)',
    notes: 'Happy Birthday dedication on box',
    fulfillmentType: OrderFulfillmentType.pickup,
    items: const [
      TransactionItemRecord(
        itemId: 'TI-1003',
        transactionId: 'TXN-20261021-002',
        productId: 'p-strawberry-cake',
        productCode: 'CK-002',
        productName: 'Strawberry Cake',
        variantLabel: 'Whole',
        batchId: 'BTH-2610-02',
        quantity: 1,
        unitPriceCentavos: 92000,
        lineTotalCentavos: 92000,
      ),
    ],
    payment: PaymentRecord(
      paymentId: 'PAY-20261021-002',
      transactionId: 'TXN-20261021-002',
      paymentMethod: PaymentMethod.gcash,
      amountPaidCentavos: 73600,
      changeAmountCentavos: 0,
      referenceNo: 'GC-9048271632',
      paidAt: DateTime(2026, 10, 21, 10, 42),
      verified: true,
      verifiedBy: 'Admin',
      verifiedAt: DateTime(2026, 10, 21, 17, 00),
    ),
  ),
  PosTransaction(
    transactionId: 'TXN-20261021-001',
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    receiptNo: 'OR-20261021-0001',
    date: DateTime(2026, 10, 21, 9, 15),
    subtotalCentavos: 54000,
    discountType: 'NONE',
    discountValue: 0,
    discountAmountCentavos: 0,
    totalAmountCentavos: 54000,
    status: TransactionStatus.completed,
    customerName: 'Maria Santos',
    fulfillmentType: OrderFulfillmentType.takeOut,
    items: const [
      TransactionItemRecord(
        itemId: 'TI-1001',
        transactionId: 'TXN-20261021-001',
        productId: 'p-carrot-cake',
        productCode: 'CK-001',
        productName: 'Carrot Cake',
        variantLabel: 'Tub',
        batchId: 'BTH-2610-01',
        quantity: 1,
        unitPriceCentavos: 36000,
        lineTotalCentavos: 36000,
      ),
      TransactionItemRecord(
        itemId: 'TI-1002',
        transactionId: 'TXN-20261021-001',
        productId: 'p-matcha-latte',
        productCode: 'DR-004',
        productName: 'Matcha Latte',
        variantLabel: 'Cold',
        batchId: 'BTH-2610-12',
        quantity: 1,
        unitPriceCentavos: 18000,
        lineTotalCentavos: 18000,
      ),
    ],
    payment: PaymentRecord(
      paymentId: 'PAY-20261021-001',
      transactionId: 'TXN-20261021-001',
      paymentMethod: PaymentMethod.cash,
      amountPaidCentavos: 60000,
      changeAmountCentavos: 6000,
      referenceNo: 'CASH-TENDER',
      paidAt: DateTime(2026, 10, 21, 9, 15),
    ),
  ),
];

final _seedTransactionAudits = <TransactionAuditLog>[
  TransactionAuditLog(
    auditId: 'AUD-1005',
    transactionId: 'TXN-20261024-005',
    receiptNo: 'OR-20261024-0005',
    type: TransactionAuditType.saleRecorded,
    amountImpactCentavos: 64000,
    paymentMethod: PaymentMethod.maya,
    performedBy: 'Claire',
    reason: 'Dine-In order settled via Maya (Ref: MY-8841029374)',
    timestamp: DateTime(2026, 10, 24, 15, 20),
  ),
  TransactionAuditLog(
    auditId: 'AUD-1004',
    transactionId: 'TXN-20261024-004',
    receiptNo: 'OR-20261024-0004',
    type: TransactionAuditType.paymentVerified,
    amountImpactCentavos: 80000,
    paymentMethod: PaymentMethod.maribank,
    performedBy: 'Manager',
    authorizedBy: 'Manager',
    reason: 'Verified MariBank settlement ref MB-7729103845',
    timestamp: DateTime(2026, 10, 24, 14, 00),
  ),
  TransactionAuditLog(
    auditId: 'AUD-1003',
    transactionId: 'TXN-20261023-003',
    receiptNo: 'OR-20261023-0003',
    type: TransactionAuditType.fullRefund,
    amountImpactCentavos: 35000,
    paymentMethod: PaymentMethod.cash,
    performedBy: 'Claire',
    authorizedBy: 'Manager',
    reason:
        'Customer exchanged sealed cookie box within 15 mins (Restocked to BTH-2610-04)',
    timestamp: DateTime(2026, 10, 23, 16, 45),
  ),
  TransactionAuditLog(
    auditId: 'AUD-1002',
    transactionId: 'TXN-20261021-002',
    receiptNo: 'OR-20261021-0002',
    type: TransactionAuditType.saleRecorded,
    amountImpactCentavos: 73600,
    paymentMethod: PaymentMethod.gcash,
    performedBy: 'Claire',
    reason: 'Senior / PWD 20% discount applied • GCash Ref GC-9048271632',
    timestamp: DateTime(2026, 10, 21, 10, 42),
  ),
  TransactionAuditLog(
    auditId: 'AUD-1001',
    transactionId: 'TXN-20261021-001',
    receiptNo: 'OR-20261021-0001',
    type: TransactionAuditType.saleRecorded,
    amountImpactCentavos: 54000,
    paymentMethod: PaymentMethod.cash,
    performedBy: 'Claire',
    reason: 'Take-Out order settled in Cash (Tendered ₱600.00, Change ₱60.00)',
    timestamp: DateTime(2026, 10, 21, 9, 15),
  ),
];

class TransactionAuditLogsController
    extends StateNotifier<List<TransactionAuditLog>> {
  TransactionAuditLogsController() : super(_seedTransactionAudits);

  int _seq = 1006;

  TransactionAuditLog recordAudit({
    required String transactionId,
    required String receiptNo,
    required TransactionAuditType type,
    required int amountImpactCentavos,
    required PaymentMethod paymentMethod,
    required String performedBy,
    String? authorizedBy,
    String reason = '',
    DateTime? timestamp,
  }) {
    final entry = TransactionAuditLog(
      auditId: 'AUD-${_seq++}',
      transactionId: transactionId,
      receiptNo: receiptNo,
      type: type,
      amountImpactCentavos: amountImpactCentavos,
      paymentMethod: paymentMethod,
      performedBy: performedBy,
      authorizedBy: authorizedBy,
      reason: reason,
      timestamp: timestamp ?? DateTime.now(),
    );
    state = [entry, ...state];
    return entry;
  }

  /// Hydrates transaction audit logs from local/remote storage.
  void hydrate(List<TransactionAuditLog> logs) {
    if (logs.isEmpty) return;
    state = List<TransactionAuditLog>.unmodifiable(logs);
    _seq = 1001 + logs.length;
  }
}

final transactionAuditLogsProvider = StateNotifierProvider<
    TransactionAuditLogsController, List<TransactionAuditLog>>(
  (_) => TransactionAuditLogsController(),
);

class TransactionsController extends StateNotifier<List<PosTransaction>> {
  TransactionsController() : super(_seedTransactions);

  int _sequence = 6;

  String peekNextReceiptNo([DateTime? now]) {
    final d = now ?? DateTime.now();
    final ymd =
        '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
    return 'OR-$ymd-${_sequence.toString().padLeft(4, '0')}';
  }

  /// Creates an immutable [PosTransaction], [PaymentRecord], and itemized [TransactionItemRecord]s
  /// when a cashier completes a Cash, GCash, Maya, or MariBank checkout.
  PosTransaction recordTransaction({
    required CartState cart,
    required String userId,
    required String cashierName,
    required int amountPaidCentavos,
    required String referenceNo,
    DateTime? timestamp,
    String? idempotencyKey,
  }) {
    // Step 1 (Idempotency Guard): If the cashier double-taps Checkout or a network retry occurs
    // with the same idempotencyKey, return the already-created transaction instead of double-charging.
    if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty) {
      final existingIdx =
          state.indexWhere((t) => t.idempotencyKey == idempotencyKey.trim());
      if (existingIdx >= 0) {
        return state[existingIdx];
      }
    }

    // Step 2: Generate sequential Transaction ID, Official Receipt Number (OR-YYYYMMDD-XXXX), and Payment ID.
    final now = timestamp ?? DateTime.now();
    final seqStr = _sequence.toString().padLeft(4, '0');
    final ymd =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final txnId = 'TXN-$ymd-$seqStr';
    final receiptNo = 'OR-$ymd-$seqStr';
    final payId = 'PAY-$ymd-$seqStr';
    _sequence++;

    // Step 3: Snapshot every cart line item (including SKU code, variant, batch ID, and integer centavo price).
    final itemRecords = <TransactionItemRecord>[];
    for (var i = 0; i < cart.items.length; i++) {
      final item = cart.items[i];
      itemRecords.add(
        TransactionItemRecord(
          itemId: 'TI-$seqStr-${i + 1}',
          transactionId: txnId,
          productId: item.product.id,
          productCode: item.product.code,
          productName: item.product.name,
          variantLabel: item.variant.label,
          batchId: item.resolvedBatchId,
          quantity: item.qty,
          unitPriceCentavos: item.unitPriceCentavos,
          lineTotalCentavos: item.lineTotal,
        ),
      );
    }

    // Step 4: Compute exact integer centavo payment settlement and customer change due.
    final total = cart.total;
    final paid = amountPaidCentavos >= total ? amountPaidCentavos : total;
    final change = paid - total;

    // Step 5: Build the PaymentRecord (Cash is marked verified immediately; E-Wallets await admin verification).
    final paymentRecord = PaymentRecord(
      paymentId: payId,
      transactionId: txnId,
      paymentMethod: cart.payment,
      amountPaidCentavos: paid,
      changeAmountCentavos: change,
      referenceNo: referenceNo.trim().isEmpty
          ? (cart.payment == PaymentMethod.cash
              ? 'CASH-TENDER'
              : '${cart.payment.refPrefix}-REF')
          : referenceNo.trim(),
      paidAt: now,
      verified: cart.payment == PaymentMethod.cash,
    );

    // Step 6: Assemble the final immutable PosTransaction and prepend it to the transaction ledger.
    final txn = PosTransaction(
      transactionId: txnId,
      userId: userId,
      cashierName: cashierName,
      receiptNo: receiptNo,
      date: now,
      subtotalCentavos: cart.subtotal,
      discountType: cart.discount.discountTypeCode,
      discountValue: cart.discount.discountValue,
      discountAmountCentavos: cart.discountAmount,
      totalAmountCentavos: total,
      status: TransactionStatus.completed,
      items: itemRecords,
      payment: paymentRecord,
      customerName: cart.customer.trim().isEmpty
          ? 'Walk-in Customer'
          : cart.customer.trim(),
      notes: cart.notes.trim(),
      fulfillmentType: cart.fulfillmentType,
      linkedCustomOrderId: cart.linkedCustomOrderId,
      idempotencyKey: idempotencyKey?.trim(),
    );

    state = [txn, ...state];
    return txn;
  }

  /// Finds an existing [PosTransaction] linked to [order], if any.
  PosTransaction? findTransactionForCustomOrder(CustomOrder order) {
    if (order.transactionId != null && order.transactionId!.trim().isNotEmpty) {
      for (final t in state) {
        if (t.transactionId == order.transactionId) return t;
      }
    }
    for (final t in state) {
      if (t.linkedCustomOrderId == order.id) return t;
    }
    return null;
  }

  /// Records or updates an official [PosTransaction] & Receipt for a [CustomOrder]
  /// so custom order sales and deposits are tracked in POS sales & receipts.
  PosTransaction recordCustomOrderTransaction({
    required CustomOrder order,
    PaymentMethod? paymentMethod,
    int? amountTenderedCentavos,
    String? referenceNo,
    String? userId,
    String? cashierName,
    DateTime? timestamp,
  }) {
    final now = timestamp ?? order.createdAt ?? DateTime.now();
    final method = paymentMethod ?? order.paymentMethod;
    final settledCentavos = order.depositCentavos > 0
        ? order.depositCentavos
        : order.totalCentavos;
    final tendered = amountTenderedCentavos != null &&
            amountTenderedCentavos >= settledCentavos
        ? amountTenderedCentavos
        : settledCentavos;
    final change = tendered - settledCentavos;
    final rawRef = (referenceNo ?? order.paymentReferenceNo).trim();
    final resolvedRef = rawRef.isEmpty
        ? (method == PaymentMethod.cash
            ? 'CASH-TENDER'
            : '${method.refPrefix}-${order.id.toUpperCase()}')
        : rawRef;

    final existingIdx = state.indexWhere(
      (t) =>
          (order.transactionId != null &&
              t.transactionId == order.transactionId) ||
          t.linkedCustomOrderId == order.id,
    );

    final String txnId;
    final String receiptNo;
    final String payId;

    if (existingIdx >= 0) {
      final existing = state[existingIdx];
      txnId = existing.transactionId;
      receiptNo = existing.receiptNo;
      payId = existing.payment.paymentId;
    } else {
      final seqStr = _sequence.toString().padLeft(4, '0');
      final ymd =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      txnId = 'TXN-$ymd-$seqStr';
      receiptNo = order.receiptNo ?? 'OR-$ymd-$seqStr';
      payId = 'PAY-$ymd-$seqStr';
      _sequence++;
    }

    final variantLabel = order.isFullyPaid
        ? 'Full Payment'
        : (order.depositCentavos > 0
            ? 'Deposit (${((order.depositCentavos / (order.totalCentavos > 0 ? order.totalCentavos : 1)) * 100).round()}%)'
            : 'Custom Order');

    final shortDetails = order.details.length > 42
        ? '${order.details.substring(0, 39)}...'
        : order.details;

    final itemRecord = TransactionItemRecord(
      itemId: 'TI-CO-${order.id}',
      transactionId: txnId,
      productId: 'custom-order-${order.id}',
      productCode: 'CO-${order.id.toUpperCase()}',
      productName: 'Custom Cake/Order: $shortDetails',
      variantLabel: variantLabel,
      batchId: 'BTH-CUSTOM',
      quantity: order.itemCount > 0 ? order.itemCount : 1,
      unitPriceCentavos: settledCentavos ~/
          (order.itemCount > 0 ? order.itemCount : 1),
      lineTotalCentavos: settledCentavos,
    );

    final paymentRecord = PaymentRecord(
      paymentId: payId,
      transactionId: txnId,
      paymentMethod: method,
      amountPaidCentavos: tendered,
      changeAmountCentavos: change,
      referenceNo: resolvedRef,
      paidAt: now,
      verified: method == PaymentMethod.cash,
    );

    final txn = PosTransaction(
      transactionId: txnId,
      userId: userId ?? order.userId,
      cashierName: cashierName ?? order.cashierName,
      receiptNo: receiptNo,
      date: now,
      subtotalCentavos: settledCentavos,
      discountType: 'NONE',
      discountValue: 0,
      discountAmountCentavos: 0,
      totalAmountCentavos: settledCentavos,
      status: TransactionStatus.completed,
      items: [itemRecord],
      payment: paymentRecord,
      customerName: order.customerName,
      notes: order.details,
      fulfillmentType: OrderFulfillmentType.pickup,
      linkedCustomOrderId: order.id,
      idempotencyKey: 'CO-TXN-${order.id}-$settledCentavos',
    );

    if (existingIdx >= 0) {
      final updated = [...state];
      updated[existingIdx] = txn;
      state = updated;
    } else {
      state = [txn, ...state];
    }
    return txn;
  }

  bool voidTransaction(
    String transactionId, {
    String reason = 'Voided by authorized staff',
    String authorizedBy = 'Admin',
    DateTime? timestamp,
  }) {
    final idx = state.indexWhere((t) => t.transactionId == transactionId);
    if (idx < 0) return false;
    if (state[idx].status == TransactionStatus.voided) return false;
    final updated = [...state];
    updated[idx] = updated[idx].copyWith(
      status: TransactionStatus.voided,
      voidOrRefundReason: reason.trim().isEmpty
          ? 'Voided by authorized staff'
          : reason.trim(),
      authorizedBy: authorizedBy,
      actionAt: timestamp ?? DateTime.now(),
    );
    state = updated;
    return true;
  }

  bool refundTransaction(
    String transactionId, {
    int? refundAmountCentavos,
    String reason = 'Customer return / refund',
    String authorizedBy = 'Admin',
    bool restockItems = true,
    DateTime? timestamp,
  }) {
    final idx = state.indexWhere((t) => t.transactionId == transactionId);
    if (idx < 0) return false;
    final current = state[idx];
    if (current.status == TransactionStatus.voided) return false;
    final targetRefund = (refundAmountCentavos ?? current.totalAmountCentavos)
        .clamp(1, current.totalAmountCentavos);

    final updated = [...state];
    updated[idx] = current.copyWith(
      status: TransactionStatus.refunded,
      refundedAmountCentavos: targetRefund,
      restockedOnReturn: restockItems,
      voidOrRefundReason:
          reason.trim().isEmpty ? 'Customer return / refund' : reason.trim(),
      authorizedBy: authorizedBy,
      actionAt: timestamp ?? DateTime.now(),
    );
    state = updated;
    return true;
  }

  bool verifyOrUpdatePaymentRef(
    String transactionId, {
    String? newReferenceNo,
    required bool verified,
    String verifiedBy = 'Admin',
    DateTime? timestamp,
  }) {
    final idx = state.indexWhere((t) => t.transactionId == transactionId);
    if (idx < 0) return false;
    final current = state[idx];
    final cleanedRef = newReferenceNo != null && newReferenceNo.trim().isNotEmpty
        ? newReferenceNo.trim().toUpperCase()
        : current.payment.referenceNo;

    final updated = [...state];
    updated[idx] = current.copyWith(
      payment: current.payment.copyWith(
        referenceNo: cleanedRef,
        verified: verified,
        verifiedBy: verified ? verifiedBy : null,
        verifiedAt: verified ? (timestamp ?? DateTime.now()) : null,
      ),
    );
    state = updated;
    return true;
  }

  bool updateTransactionNotes(
    String transactionId, {
    required String customerName,
    required String notes,
  }) {
    final idx = state.indexWhere((t) => t.transactionId == transactionId);
    if (idx < 0) return false;
    final current = state[idx];
    final updated = [...state];
    updated[idx] = current.copyWith(
      customerName: customerName.trim().isEmpty
          ? 'Walk-in Customer'
          : customerName.trim(),
      notes: notes.trim(),
    );
    state = updated;
    return true;
  }

  /// Hydrates POS transactions from local/remote storage.
  void hydrate(List<PosTransaction> transactions) {
    if (transactions.isEmpty) return;
    state = List<PosTransaction>.unmodifiable(transactions);
    _sequence = transactions.length + 1;
  }
}

final transactionsProvider =
    StateNotifierProvider<TransactionsController, List<PosTransaction>>(
  (_) => TransactionsController(),
);

class HeldOrdersController extends StateNotifier<List<HeldOrder>> {
  HeldOrdersController() : super(const []);

  int _seq = 1;

  HeldOrder holdOrder(CartState cart) {
    final now = DateTime.now();
    final hold = HeldOrder(
      holdId: 'HLD-${_seq.toString().padLeft(3, '0')}',
      label: cart.customer.trim().isEmpty
          ? 'Order #$_seq (${cart.itemCount} items)'
          : '${cart.customer.trim()} (${cart.itemCount} items)',
      createdAt: now,
      cartState: cart,
    );
    _seq++;
    state = [hold, ...state];
    return hold;
  }

  HeldOrder? takeHeldOrder(String holdId) {
    final idx = state.indexWhere((h) => h.holdId == holdId);
    if (idx < 0) return null;
    final target = state[idx];
    state = state.where((h) => h.holdId != holdId).toList();
    return target;
  }

  void removeHeldOrder(String holdId) {
    state = state.where((h) => h.holdId != holdId).toList();
  }
}

final heldOrdersProvider =
    StateNotifierProvider<HeldOrdersController, List<HeldOrder>>(
  (_) => HeldOrdersController(),
);
