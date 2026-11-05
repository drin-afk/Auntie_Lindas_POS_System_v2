import '../../features/auth/domain/auth.dart';
import '../../features/cart/domain/cart.dart';
import '../../features/custom_orders/domain/custom_order.dart';
import '../../features/menu/domain/product.dart';
import '../../features/menu/presentation/menu_providers.dart';

enum SyncOperationType {
  recordSale('RECORD_SALE', 'process_pos_sale'),
  voidOrRefundSale('VOID_OR_REFUND_SALE', 'void_or_refund_transaction'),
  verifyPaymentRef('VERIFY_PAYMENT_REF', 'payments'),
  recordTransactionAudit('RECORD_TRANSACTION_AUDIT', 'transaction_audit_logs'),
  upsertProduct('UPSERT_PRODUCT', 'products'),
  deleteProduct('DELETE_PRODUCT', 'products'),
  recordStockMovement('RECORD_STOCK_MOVEMENT', 'stock_movement_logs'),
  upsertCustomOrder('UPSERT_CUSTOM_ORDER', 'custom_orders'),
  deleteCustomOrder('DELETE_CUSTOM_ORDER', 'custom_orders'),
  upsertStaffAccount('UPSERT_STAFF_ACCOUNT', 'employees'),
  deleteStaffAccount('DELETE_STAFF_ACCOUNT', 'employees');

  const SyncOperationType(this.code, this.endpointTarget);
  final String code;
  final String endpointTarget;

  bool get isRpc =>
      this == SyncOperationType.recordSale ||
      this == SyncOperationType.voidOrRefundSale;
}

enum SyncOutboxStatus {
  pending('PENDING'),
  syncing('SYNCING'),
  synced('SYNCED'),
  failed('FAILED');

  const SyncOutboxStatus(this.code);
  final String code;
}

/// Represents a durable offline mutation in the local outbox queue.
/// Guaranteed to be replayed in FIFO order with idempotency protection.
class SyncOutboxItem {
  const SyncOutboxItem({
    required this.outboxId,
    required this.idempotencyKey,
    required this.operation,
    required this.entityId,
    required this.payload,
    required this.createdAt,
    this.status = SyncOutboxStatus.pending,
    this.retryCount = 0,
    this.lastError,
  });

  final String outboxId;
  final String idempotencyKey;
  final SyncOperationType operation;
  final String entityId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final SyncOutboxStatus status;
  final int retryCount;
  final String? lastError;

  SyncOutboxItem copyWith({
    SyncOutboxStatus? status,
    int? retryCount,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncOutboxItem(
      outboxId: outboxId,
      idempotencyKey: idempotencyKey,
      operation: operation,
      entityId: entityId,
      payload: payload,
      createdAt: createdAt,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
        'outboxId': outboxId,
        'idempotencyKey': idempotencyKey,
        'operation': operation.code,
        'entityId': entityId,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
        'status': status.code,
        'retryCount': retryCount,
        'lastError': lastError,
      };

  factory SyncOutboxItem.fromJson(Map<String, dynamic> json) {
    final opStr = json['operation'] as String? ?? 'RECORD_SALE';
    final op = SyncOperationType.values.firstWhere(
      (o) => o.code == opStr || o.name == opStr,
      orElse: () => SyncOperationType.recordSale,
    );
    final statusStr = json['status'] as String? ?? 'PENDING';
    final status = SyncOutboxStatus.values.firstWhere(
      (s) => s.code == statusStr || s.name == statusStr,
      orElse: () => SyncOutboxStatus.pending,
    );
    return SyncOutboxItem(
      outboxId: json['outboxId'] as String? ?? '',
      idempotencyKey: json['idempotencyKey'] as String? ?? '',
      operation: op,
      entityId: json['entityId'] as String? ?? '',
      payload: Map<String, dynamic>.from(
        json['payload'] as Map? ?? const <String, dynamic>{},
      ),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      status: status,
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
      lastError: json['lastError'] as String?,
    );
  }
}

/// Complete offline snapshot of Auntie Linda's POS local database state.
class PosLocalSnapshot {
  const PosLocalSnapshot({
    required this.products,
    required this.stockMovements,
    required this.transactions,
    required this.transactionAudits,
    required this.customOrders,
    required this.outbox,
    required this.savedAt,
    this.staffAccounts = const [],
    this.authAudits = const [],
  });

  final List<Product> products;
  final List<StockMovementLog> stockMovements;
  final List<PosTransaction> transactions;
  final List<TransactionAuditLog> transactionAudits;
  final List<CustomOrder> customOrders;
  final List<SyncOutboxItem> outbox;
  final DateTime savedAt;
  final List<StoredStaffAccount> staffAccounts;
  final List<AuthAuditEntry> authAudits;

  Map<String, dynamic> toJson() => {
        'savedAt': savedAt.toIso8601String(),
        'products': products.map((p) => p.toJson()).toList(),
        'stockMovements': stockMovements.map((m) => m.toJson()).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
        'transactionAudits': transactionAudits.map((a) => a.toJson()).toList(),
        'customOrders': customOrders.map((c) => c.toJson()).toList(),
        'staffAccounts': staffAccounts.map((s) => s.toJson()).toList(),
        'authAudits': authAudits.map((a) => a.toJson()).toList(),
        'outbox': outbox.map((o) => o.toJson()).toList(),
      };

  factory PosLocalSnapshot.fromJson(Map<String, dynamic> json) {
    final rawProducts = json['products'] as List<dynamic>? ?? const [];
    final rawMovements = json['stockMovements'] as List<dynamic>? ?? const [];
    final rawTxns = json['transactions'] as List<dynamic>? ?? const [];
    final rawAudits = json['transactionAudits'] as List<dynamic>? ?? const [];
    final rawOrders = json['customOrders'] as List<dynamic>? ?? const [];
    final rawStaff = json['staffAccounts'] as List<dynamic>? ?? const [];
    final rawAuthAudits = json['authAudits'] as List<dynamic>? ?? const [];
    final rawOutbox = json['outbox'] as List<dynamic>? ?? const [];

    return PosLocalSnapshot(
      savedAt: DateTime.tryParse(json['savedAt'] as String? ?? '') ??
          DateTime.now(),
      products: rawProducts
          .whereType<Map<String, dynamic>>()
          .map(Product.fromJson)
          .toList(),
      stockMovements: rawMovements
          .whereType<Map<String, dynamic>>()
          .map(StockMovementLog.fromJson)
          .toList(),
      transactions: rawTxns
          .whereType<Map<String, dynamic>>()
          .map(PosTransaction.fromJson)
          .toList(),
      transactionAudits: rawAudits
          .whereType<Map<String, dynamic>>()
          .map(TransactionAuditLog.fromJson)
          .toList(),
      customOrders: rawOrders
          .whereType<Map<String, dynamic>>()
          .map(CustomOrder.fromJson)
          .toList(),
      staffAccounts: rawStaff
          .whereType<Map<String, dynamic>>()
          .map(StoredStaffAccount.fromJson)
          .toList(),
      authAudits: rawAuthAudits
          .whereType<Map<String, dynamic>>()
          .map(AuthAuditEntry.fromJson)
          .toList(),
      outbox: rawOutbox
          .whereType<Map<String, dynamic>>()
          .map(SyncOutboxItem.fromJson)
          .toList(),
    );
  }
}
