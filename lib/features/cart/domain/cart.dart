import '../../menu/domain/product.dart';

enum PaymentMethod {
  cash('CASH', 'Cash', 'CASH'),
  gcash('GCASH', 'GCash', 'GC'),
  maya('MAYA', 'Maya', 'MY'),
  maribank('MARIBANK', 'MariBank', 'MB');

  const PaymentMethod(this.label, this.displayName, this.refPrefix);
  final String label;
  final String displayName;
  final String refPrefix;

  bool get isOnline => this != PaymentMethod.cash;

  static const List<PaymentMethod> onlineMethods = [
    PaymentMethod.gcash,
    PaymentMethod.maya,
    PaymentMethod.maribank,
  ];
}

enum OrderFulfillmentType {
  dineIn('Dine-In'),
  takeOut('Take-Out'),
  pickup('Pickup');

  const OrderFulfillmentType(this.label);
  final String label;
}

enum DiscountType {
  none('NONE'),
  percent('PERCENT'),
  fixed('FIXED');

  const DiscountType(this.code);
  final String code;
}

class DiscountOption {
  const DiscountOption({
    required this.label,
    required this.percent,
    this.type = DiscountType.percent,
    this.fixedCentavos = 0,
  });

  final String label;
  final int percent;
  final DiscountType type;
  final int fixedCentavos;

  String get discountTypeCode =>
      percent == 0 && fixedCentavos == 0 ? DiscountType.none.code : type.code;

  int get discountValue => type == DiscountType.fixed ? fixedCentavos : percent;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DiscountOption &&
          runtimeType == other.runtimeType &&
          label == other.label &&
          percent == other.percent &&
          type == other.type &&
          fixedCentavos == other.fixedCentavos;

  @override
  int get hashCode => Object.hash(label, percent, type, fixedCentavos);
}

const discountOptions = <DiscountOption>[
  DiscountOption(
    label: 'None (0%)',
    percent: 0,
    type: DiscountType.none,
  ),
  DiscountOption(
    label: 'Senior / PWD (20%)',
    percent: 20,
    type: DiscountType.percent,
  ),
];

/// Represents a line item in the active cart and maps to `transaction_items` in the ERD:
/// `item_id`, `transaction_id`, `product_id`, `batch_id`, `quantity`, `unit_price`, `line_total`.
class CartItem {
  const CartItem(
    this.product,
    this.variant,
    this.qty, {
    this.batchId,
  });

  final Product product;
  final ProductVariant variant;
  final int qty;
  final String? batchId;

  static String keyOf(Product p, ProductVariant v) => '${p.id}::${v.label}';

  String get key => keyOf(product, variant);

  /// Resolved `batch_id` from the ERD (`batches` -> `transaction_items`).
  String get resolvedBatchId =>
      batchId ?? product.activeBatch?.batchId ?? 'BTH-STD';

  /// Maps to `unit_price` in the ERD.
  int get unitPriceCentavos => variant.priceCentavos;

  /// Maps to `line_total` in the ERD.
  int get lineTotal => variant.priceCentavos * qty;

  CartItem withQty(int newQty, {String? batchId}) => CartItem(
        product,
        variant,
        newQty,
        batchId: batchId ?? this.batchId,
      );
}

class CartState {
  const CartState({
    this.items = const [],
    this.customer = '',
    this.notes = '',
    this.discount = const DiscountOption(
      label: 'None (0%)',
      percent: 0,
      type: DiscountType.none,
    ),
    this.payment = PaymentMethod.cash,
    this.fulfillmentType = OrderFulfillmentType.dineIn,
    this.tenderedCentavos = 0,
    this.referenceNo = '',
    this.linkedCustomOrderId,
  });

  final List<CartItem> items;
  final String customer;
  final String notes;
  final DiscountOption discount;
  final PaymentMethod payment;
  final OrderFulfillmentType fulfillmentType;
  final int tenderedCentavos;
  final String referenceNo;
  final String? linkedCustomOrderId;

  // ==========================================================================
  // BASKET AGGREGATION & INTEGER FINANCIAL FORMULAS
  // ==========================================================================
  // CS Note (Data Structures & Complexity):
  // Uses functional list reduction (.fold) in O(N) time over N cart line items.
  // All calculations use 64-bit integer centavos (no IEEE-754 floats) to ensure
  // exact financial determinism.
  // ==========================================================================

  /// Total unit count across all line items in the basket: O(N) time.
  int get itemCount => items.fold(0, (sum, e) => sum + e.qty);

  /// Gross subtotal in centavos before discounts: sum(unitPriceCentavos * qty).
  int get subtotal => items.fold(0, (sum, e) => sum + e.lineTotal);

  /// Computes the exact discount in integer centavos.
  /// - Fixed discount: clamped to [0, subtotal] so total never turns negative.
  /// - Percentage discount (e.g., Senior/PWD 20%): uses truncating integer
  ///   division `(subtotal * percent) ~/ 100`.
  int get discountAmount {
    if (subtotal <= 0) return 0;
    if (discount.type == DiscountType.fixed) {
      return discount.fixedCentavos.clamp(0, subtotal);
    }
    return (subtotal * discount.percent) ~/ 100;
  }

  /// Net payable total in centavos after subtracting the discount.
  int get total => (subtotal - discountAmount).clamp(0, subtotal);

  /// Effective `amount_paid` for `payments` table in the ERD.
  /// Online wallets (GCash/Maya/MariBank) default to exact `total` if no custom tender is set.
  int get effectiveAmountPaid => payment.isOnline
      ? (tenderedCentavos > 0 ? tenderedCentavos : total)
      : tenderedCentavos;

  /// Computed `change_amount` for `payments` table in the ERD (`paid - total`).
  int get changeAmount =>
      effectiveAmountPaid > total ? effectiveAmountPaid - total : 0;

  /// Poka-Yoke (Error-Prevention) Guard:
  /// Blocks checkout if the cart is empty, if E-Wallet reference number is missing (< 4 chars),
  /// or if Cash tendered is less than the net payable total.
  bool get isPaymentSufficient {
    if (items.isEmpty) return false;
    if (payment.isOnline) {
      return referenceNo.trim().length >= 4;
    }
    return effectiveAmountPaid >= total;
  }

  CartState copyWith({
    List<CartItem>? items,
    String? customer,
    String? notes,
    DiscountOption? discount,
    PaymentMethod? payment,
    OrderFulfillmentType? fulfillmentType,
    int? tenderedCentavos,
    String? referenceNo,
    String? linkedCustomOrderId,
    bool clearLinkedCustomOrder = false,
  }) {
    return CartState(
      items: items ?? this.items,
      customer: customer ?? this.customer,
      notes: notes ?? this.notes,
      discount: discount ?? this.discount,
      payment: payment ?? this.payment,
      fulfillmentType: fulfillmentType ?? this.fulfillmentType,
      tenderedCentavos: tenderedCentavos ?? this.tenderedCentavos,
      referenceNo: referenceNo ?? this.referenceNo,
      linkedCustomOrderId: clearLinkedCustomOrder
          ? null
          : (linkedCustomOrderId ?? this.linkedCustomOrderId),
    );
  }
}

enum TransactionStatus {
  completed('COMPLETED'),
  voided('VOIDED'),
  refunded('REFUNDED');

  const TransactionStatus(this.code);
  final String code;
}

/// Maps directly to `transaction_items` in the ERD:
/// `item_id`, `transaction_id`, `product_id`, `batch_id`, `quantity`, `unit_price`, `line_total`.
class TransactionItemRecord {
  const TransactionItemRecord({
    required this.itemId,
    required this.transactionId,
    required this.productId,
    required this.productCode,
    required this.productName,
    required this.variantLabel,
    required this.batchId,
    required this.quantity,
    required this.unitPriceCentavos,
    required this.lineTotalCentavos,
  });

  final String itemId;
  final String transactionId;
  final String productId;
  final String productCode;
  final String productName;
  final String variantLabel;
  final String batchId;
  final int quantity;
  final int unitPriceCentavos;
  final int lineTotalCentavos;

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'transactionId': transactionId,
        'productId': productId,
        'productCode': productCode,
        'productName': productName,
        'variantLabel': variantLabel,
        'batchId': batchId,
        'quantity': quantity,
        'unitPriceCentavos': unitPriceCentavos,
        'lineTotalCentavos': lineTotalCentavos,
      };

  factory TransactionItemRecord.fromJson(Map<String, dynamic> json) =>
      TransactionItemRecord(
        itemId: json['itemId'] as String? ?? '',
        transactionId: json['transactionId'] as String? ?? '',
        productId: json['productId'] as String? ?? '',
        productCode: json['productCode'] as String? ?? '',
        productName: json['productName'] as String? ?? '',
        variantLabel: json['variantLabel'] as String? ?? '',
        batchId: json['batchId'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
        unitPriceCentavos: (json['unitPriceCentavos'] as num?)?.toInt() ?? 0,
        lineTotalCentavos: (json['lineTotalCentavos'] as num?)?.toInt() ?? 0,
      );
}

/// Maps directly to `payments` in the ERD:
/// `payment_id`, `transaction_id`, `payment_method`, `amount_paid`, `change_amount`, `reference_no`, `paid_at`.
class PaymentRecord {
  const PaymentRecord({
    required this.paymentId,
    required this.transactionId,
    required this.paymentMethod,
    required this.amountPaidCentavos,
    required this.changeAmountCentavos,
    required this.referenceNo,
    required this.paidAt,
    this.verified = true,
    this.verifiedBy,
    this.verifiedAt,
  });

  final String paymentId;
  final String transactionId;
  final PaymentMethod paymentMethod;
  final int amountPaidCentavos;
  final int changeAmountCentavos;
  final String referenceNo;
  final DateTime paidAt;
  final bool verified;
  final String? verifiedBy;
  final DateTime? verifiedAt;

  PaymentRecord copyWith({
    String? referenceNo,
    bool? verified,
    String? verifiedBy,
    DateTime? verifiedAt,
  }) {
    return PaymentRecord(
      paymentId: paymentId,
      transactionId: transactionId,
      paymentMethod: paymentMethod,
      amountPaidCentavos: amountPaidCentavos,
      changeAmountCentavos: changeAmountCentavos,
      referenceNo: referenceNo ?? this.referenceNo,
      paidAt: paidAt,
      verified: verified ?? this.verified,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      verifiedAt: verifiedAt ?? this.verifiedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'paymentId': paymentId,
        'transactionId': transactionId,
        'paymentMethod': paymentMethod.label,
        'amountPaidCentavos': amountPaidCentavos,
        'changeAmountCentavos': changeAmountCentavos,
        'referenceNo': referenceNo,
        'paidAt': paidAt.toIso8601String(),
        'verified': verified,
        'verifiedBy': verifiedBy,
        'verifiedAt': verifiedAt?.toIso8601String(),
      };

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    final methodStr = json['paymentMethod'] as String? ?? 'CASH';
    final method = PaymentMethod.values.firstWhere(
      (m) => m.label == methodStr || m.name == methodStr,
      orElse: () => PaymentMethod.cash,
    );
    return PaymentRecord(
      paymentId: json['paymentId'] as String? ?? '',
      transactionId: json['transactionId'] as String? ?? '',
      paymentMethod: method,
      amountPaidCentavos: (json['amountPaidCentavos'] as num?)?.toInt() ?? 0,
      changeAmountCentavos:
          (json['changeAmountCentavos'] as num?)?.toInt() ?? 0,
      referenceNo: json['referenceNo'] as String? ?? '',
      paidAt: DateTime.tryParse(json['paidAt'] as String? ?? '') ??
          DateTime.now(),
      verified: json['verified'] as bool? ?? true,
      verifiedBy: json['verifiedBy'] as String?,
      verifiedAt: json['verifiedAt'] != null
          ? DateTime.tryParse(json['verifiedAt'] as String)
          : null,
    );
  }
}

/// Maps directly to `transactions` in the ERD:
/// `transaction_id`, `user_id`, `receipt_no`, `date`, `subtotal`, `discount_type`,
/// `discount_value`, `discount_amount`, `total_amount`, `status`.
class PosTransaction {
  const PosTransaction({
    required this.transactionId,
    required this.userId,
    required this.cashierName,
    required this.receiptNo,
    required this.date,
    required this.subtotalCentavos,
    required this.discountType,
    required this.discountValue,
    required this.discountAmountCentavos,
    required this.totalAmountCentavos,
    required this.status,
    required this.items,
    required this.payment,
    this.customerName = 'Walk-in Customer',
    this.notes = '',
    this.fulfillmentType = OrderFulfillmentType.dineIn,
    this.linkedCustomOrderId,
    this.voidOrRefundReason,
    this.authorizedBy,
    this.actionAt,
    this.refundedAmountCentavos = 0,
    this.restockedOnReturn = true,
    this.idempotencyKey,
  });

  final String transactionId;
  final String userId;
  final String cashierName;
  final String receiptNo;
  final DateTime date;
  final int subtotalCentavos;
  final String discountType;
  final int discountValue;
  final int discountAmountCentavos;
  final int totalAmountCentavos;
  final TransactionStatus status;
  final List<TransactionItemRecord> items;
  final PaymentRecord payment;
  final String customerName;
  final String notes;
  final OrderFulfillmentType fulfillmentType;
  final String? linkedCustomOrderId;
  final String? voidOrRefundReason;
  final String? authorizedBy;
  final DateTime? actionAt;
  final int refundedAmountCentavos;
  final bool restockedOnReturn;
  final String? idempotencyKey;

  int get totalUnits => items.fold(0, (s, e) => s + e.quantity);

  bool get isCompleted => status == TransactionStatus.completed;
  bool get isVoided => status == TransactionStatus.voided;
  bool get isRefunded => status == TransactionStatus.refunded;

  /// Effective net revenue retained after voids or partial/full refunds.
  int get netAmountCentavos {
    if (status == TransactionStatus.voided) return 0;
    if (status == TransactionStatus.refunded) {
      return (totalAmountCentavos - refundedAmountCentavos)
          .clamp(0, totalAmountCentavos);
    }
    return totalAmountCentavos;
  }

  PosTransaction copyWith({
    TransactionStatus? status,
    PaymentRecord? payment,
    String? customerName,
    String? notes,
    String? voidOrRefundReason,
    String? authorizedBy,
    DateTime? actionAt,
    int? refundedAmountCentavos,
    bool? restockedOnReturn,
    String? idempotencyKey,
  }) {
    return PosTransaction(
      transactionId: transactionId,
      userId: userId,
      cashierName: cashierName,
      receiptNo: receiptNo,
      date: date,
      subtotalCentavos: subtotalCentavos,
      discountType: discountType,
      discountValue: discountValue,
      discountAmountCentavos: discountAmountCentavos,
      totalAmountCentavos: totalAmountCentavos,
      status: status ?? this.status,
      items: items,
      payment: payment ?? this.payment,
      customerName: customerName ?? this.customerName,
      notes: notes ?? this.notes,
      fulfillmentType: fulfillmentType,
      linkedCustomOrderId: linkedCustomOrderId,
      voidOrRefundReason: voidOrRefundReason ?? this.voidOrRefundReason,
      authorizedBy: authorizedBy ?? this.authorizedBy,
      actionAt: actionAt ?? this.actionAt,
      refundedAmountCentavos:
          refundedAmountCentavos ?? this.refundedAmountCentavos,
      restockedOnReturn: restockedOnReturn ?? this.restockedOnReturn,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  Map<String, dynamic> toJson() => {
        'transactionId': transactionId,
        'userId': userId,
        'cashierName': cashierName,
        'receiptNo': receiptNo,
        'date': date.toIso8601String(),
        'subtotalCentavos': subtotalCentavos,
        'discountType': discountType,
        'discountValue': discountValue,
        'discountAmountCentavos': discountAmountCentavos,
        'totalAmountCentavos': totalAmountCentavos,
        'status': status.code,
        'items': items.map((i) => i.toJson()).toList(),
        'payment': payment.toJson(),
        'customerName': customerName,
        'notes': notes,
        'fulfillmentType': fulfillmentType.label,
        'linkedCustomOrderId': linkedCustomOrderId,
        'voidOrRefundReason': voidOrRefundReason,
        'authorizedBy': authorizedBy,
        'actionAt': actionAt?.toIso8601String(),
        'refundedAmountCentavos': refundedAmountCentavos,
        'restockedOnReturn': restockedOnReturn,
        'idempotencyKey': idempotencyKey,
      };

  factory PosTransaction.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String? ?? 'COMPLETED';
    final status = TransactionStatus.values.firstWhere(
      (s) => s.code == statusStr || s.name == statusStr,
      orElse: () => TransactionStatus.completed,
    );
    final fulfillStr = json['fulfillmentType'] as String? ?? 'Dine-In';
    final fulfillment = OrderFulfillmentType.values.firstWhere(
      (f) => f.label == fulfillStr || f.name == fulfillStr,
      orElse: () => OrderFulfillmentType.dineIn,
    );
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final rawPayment =
        json['payment'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return PosTransaction(
      transactionId: json['transactionId'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      cashierName: json['cashierName'] as String? ?? 'Cashier',
      receiptNo: json['receiptNo'] as String? ?? '',
      date:
          DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      subtotalCentavos: (json['subtotalCentavos'] as num?)?.toInt() ?? 0,
      discountType: json['discountType'] as String? ?? 'NONE',
      discountValue: (json['discountValue'] as num?)?.toInt() ?? 0,
      discountAmountCentavos:
          (json['discountAmountCentavos'] as num?)?.toInt() ?? 0,
      totalAmountCentavos: (json['totalAmountCentavos'] as num?)?.toInt() ?? 0,
      status: status,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(TransactionItemRecord.fromJson)
          .toList(),
      payment: PaymentRecord.fromJson(rawPayment),
      customerName: json['customerName'] as String? ?? 'Walk-in Customer',
      notes: json['notes'] as String? ?? '',
      fulfillmentType: fulfillment,
      linkedCustomOrderId: json['linkedCustomOrderId'] as String?,
      voidOrRefundReason: json['voidOrRefundReason'] as String?,
      authorizedBy: json['authorizedBy'] as String?,
      actionAt: json['actionAt'] != null
          ? DateTime.tryParse(json['actionAt'] as String)
          : null,
      refundedAmountCentavos:
          (json['refundedAmountCentavos'] as num?)?.toInt() ?? 0,
      restockedOnReturn: json['restockedOnReturn'] as bool? ?? true,
      idempotencyKey: json['idempotencyKey'] as String?,
    );
  }
}

enum TransactionAuditType {
  saleRecorded('Sale Recorded'),
  transactionVoided('Transaction Voided'),
  fullRefund('Full Refund Issued'),
  partialRefund('Partial Return / Refund'),
  paymentVerified('Payment Ref Verified'),
  receiptReprinted('Official Receipt Reprinted'),
  notesUpdated('Customer / Notes Updated');

  const TransactionAuditType(this.label);
  final String label;

  bool get isNegativeImpact =>
      this == TransactionAuditType.transactionVoided ||
      this == TransactionAuditType.fullRefund ||
      this == TransactionAuditType.partialRefund;
}

class TransactionAuditLog {
  const TransactionAuditLog({
    required this.auditId,
    required this.transactionId,
    required this.receiptNo,
    required this.type,
    required this.amountImpactCentavos,
    required this.paymentMethod,
    required this.performedBy,
    this.authorizedBy,
    this.reason = '',
    required this.timestamp,
  });

  final String auditId;
  final String transactionId;
  final String receiptNo;
  final TransactionAuditType type;
  final int amountImpactCentavos;
  final PaymentMethod paymentMethod;
  final String performedBy;
  final String? authorizedBy;
  final String reason;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'auditId': auditId,
        'transactionId': transactionId,
        'receiptNo': receiptNo,
        'type': type.label,
        'amountImpactCentavos': amountImpactCentavos,
        'paymentMethod': paymentMethod.label,
        'performedBy': performedBy,
        'authorizedBy': authorizedBy,
        'reason': reason,
        'timestamp': timestamp.toIso8601String(),
      };

  factory TransactionAuditLog.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'Sale Recorded';
    final matchedType = TransactionAuditType.values.firstWhere(
      (t) => t.label == typeStr || t.name == typeStr,
      orElse: () => TransactionAuditType.saleRecorded,
    );
    final methodStr = json['paymentMethod'] as String? ?? 'CASH';
    final method = PaymentMethod.values.firstWhere(
      (m) => m.label == methodStr || m.name == methodStr,
      orElse: () => PaymentMethod.cash,
    );
    return TransactionAuditLog(
      auditId: json['auditId'] as String? ?? '',
      transactionId: json['transactionId'] as String? ?? '',
      receiptNo: json['receiptNo'] as String? ?? '',
      type: matchedType,
      amountImpactCentavos:
          (json['amountImpactCentavos'] as num?)?.toInt() ?? 0,
      paymentMethod: method,
      performedBy: json['performedBy'] as String? ?? 'Cashier',
      authorizedBy: json['authorizedBy'] as String?,
      reason: json['reason'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class HeldOrder {
  const HeldOrder({
    required this.holdId,
    required this.label,
    required this.createdAt,
    required this.cartState,
  });

  final String holdId;
  final String label;
  final DateTime createdAt;
  final CartState cartState;
}
