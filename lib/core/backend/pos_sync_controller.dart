import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/auth.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/cart/domain/cart.dart';
import '../../features/cart/presentation/cart_controller.dart';
import '../../features/custom_orders/domain/custom_order.dart';
import '../../features/custom_orders/presentation/custom_orders_providers.dart';
import '../../features/menu/domain/product.dart';
import '../../features/menu/presentation/menu_providers.dart';
import 'backend_config.dart';
import 'local_pos_store.dart';
import 'supabase_pos_gateway.dart';
import 'sync_outbox_item.dart';

class PosSyncState {
  const PosSyncState({
    this.outbox = const [],
    this.isSyncing = false,
    this.isHydrated = false,
    this.isCloudConfigured = false,
    this.config = const BackendConfig(),
    this.lastSyncedAt,
    this.lastPulledFromCloudAt,
    this.lastSavedLocallyAt,
    this.lastRemoteTerminalId,
    this.lastSyncError,
    this.syncedCount = 0,
  });

  final List<SyncOutboxItem> outbox;
  final bool isSyncing;
  final bool isHydrated;
  final bool isCloudConfigured;
  final BackendConfig config;
  final DateTime? lastSyncedAt;
  final DateTime? lastPulledFromCloudAt;
  final DateTime? lastSavedLocallyAt;
  final String? lastRemoteTerminalId;
  final String? lastSyncError;
  final int syncedCount;

  int get pendingCount => outbox
      .where(
        (i) =>
            i.status == SyncOutboxStatus.pending ||
            i.status == SyncOutboxStatus.failed,
      )
      .length;

  int get failedCount =>
      outbox.where((i) => i.status == SyncOutboxStatus.failed).length;

  String get statusLabel {
    if (isSyncing) return 'Syncing Cloud...';
    if (!isCloudConfigured) {
      return pendingCount > 0
          ? 'Offline Local Mode • $pendingCount Queued'
          : 'Offline Local Mode • Tap to Connect Cloud';
    }
    if (lastSyncError != null && lastSyncError!.trim().isNotEmpty) {
      return 'Waiting for Internet • Saved Locally';
    }
    if (failedCount > 0) return 'Sync Retry Needed ($failedCount)';
    return 'Cloud Live • Auto-Sync Active';
  }

  PosSyncState copyWith({
    List<SyncOutboxItem>? outbox,
    bool? isSyncing,
    bool? isHydrated,
    bool? isCloudConfigured,
    BackendConfig? config,
    DateTime? lastSyncedAt,
    DateTime? lastPulledFromCloudAt,
    DateTime? lastSavedLocallyAt,
    String? lastRemoteTerminalId,
    String? lastSyncError,
    bool clearError = false,
    int? syncedCount,
  }) {
    return PosSyncState(
      outbox: outbox ?? this.outbox,
      isSyncing: isSyncing ?? this.isSyncing,
      isHydrated: isHydrated ?? this.isHydrated,
      isCloudConfigured: isCloudConfigured ?? this.isCloudConfigured,
      config: config ?? this.config,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastPulledFromCloudAt:
          lastPulledFromCloudAt ?? this.lastPulledFromCloudAt,
      lastSavedLocallyAt: lastSavedLocallyAt ?? this.lastSavedLocallyAt,
      lastRemoteTerminalId: lastRemoteTerminalId ?? this.lastRemoteTerminalId,
      lastSyncError: clearError ? null : (lastSyncError ?? this.lastSyncError),
      syncedCount: syncedCount ?? this.syncedCount,
    );
  }
}

final backendConfigProvider = StateProvider<BackendConfig>(
  (_) => const BackendConfig(),
);

final localPosStoreProvider = Provider<LocalPosStore>(
  (_) => LocalPosStore(),
);

final supabasePosGatewayProvider = Provider<SupabasePosGateway>((ref) {
  final config = ref.watch(backendConfigProvider);
  return SupabasePosGateway(config: config);
});

class PosSyncController extends StateNotifier<PosSyncState> {
  PosSyncController(
    this._ref, {
    required LocalPosStore localStore,
    required SupabasePosGateway gateway,
  })  : _localStore = localStore,
        _gateway = gateway,
        super(
          PosSyncState(
            isCloudConfigured: gateway.isCloudConfigured,
            config: gateway.config,
          ),
        ) {
    _attachDomainListeners();
    hydrateFromLocalStore();
  }

  final Ref _ref;
  final LocalPosStore _localStore;
  SupabasePosGateway _gateway;
  Timer? _autoSyncTimer;
  int _outboxSeq = 1;
  bool _isHydrating = false;

  @override
  void dispose() {
    _autoSyncTimer?.cancel();
    super.dispose();
  }

  void _configureAutoSyncTimer() {
    _autoSyncTimer?.cancel();
    if (_gateway.isCloudConfigured && state.config.autoSyncEnabled) {
      _autoSyncTimer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => pullAndMergeCloudSnapshot(pushAfterMerge: false),
      );
    }
  }

  /// Updates runtime Supabase Cloud credentials & Store ID from the in-app
  /// Cloud Sync Settings modal, persists them to disk, and triggers an
  /// immediate bidirectional sync.
  Future<bool> updateCloudConfig(BackendConfig nextConfig) async {
    await _localStore.saveCloudConfig(nextConfig);
    _gateway = _gateway.copyWithConfig(nextConfig);
    state = state.copyWith(
      config: nextConfig,
      isCloudConfigured: _gateway.isCloudConfigured,
      clearError: true,
    );
    _configureAutoSyncTimer();
    if (_gateway.isCloudConfigured) {
      return syncNow();
    }
    return true;
  }

  /// Disconnects runtime cloud credentials and returns to local-only mode.
  Future<void> clearCloudConfig() async {
    const emptyConfig = BackendConfig(
      supabaseUrl: '',
      supabaseAnonKey: '',
      autoSyncEnabled: false,
    );
    await _localStore.saveCloudConfig(emptyConfig);
    _gateway = _gateway.copyWithConfig(emptyConfig);
    _autoSyncTimer?.cancel();
    state = state.copyWith(
      config: emptyConfig,
      isCloudConfigured: _gateway.isCloudConfigured,
      clearError: true,
    );
  }

  void _attachDomainListeners() {
    // 1. Automatically enqueue new sales or status reversals (void/refund)
    _ref.listen<List<PosTransaction>>(transactionsProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      if (next.length > prev.length) {
        final added = next.first;
        enqueueSaleTransaction(added);
        return;
      }
      for (final txn in next) {
        final oldIdx =
            prev.indexWhere((t) => t.transactionId == txn.transactionId);
        if (oldIdx >= 0) {
          final old = prev[oldIdx];
          if (old.status != txn.status ||
              old.refundedAmountCentavos != txn.refundedAmountCentavos ||
              old.payment.verified != txn.payment.verified ||
              old.payment.referenceNo != txn.payment.referenceNo) {
            enqueueVoidOrRefund(txn);
            return;
          }
        }
      }
      persistCurrentSnapshot(pushToCloud: true);
    });

    // 2. Automatically enqueue new stock movements
    _ref.listen<List<StockMovementLog>>(stockMovementsProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      if (next.length > prev.length) {
        enqueueStockMovement(next.first);
        return;
      }
      persistCurrentSnapshot(pushToCloud: true);
    });

    // 3. Automatically persist product & batch changes
    _ref.listen(productsProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      persistCurrentSnapshot(pushToCloud: true);
    });

    // 4. Automatically persist transaction audit logs
    _ref.listen<List<TransactionAuditLog>>(
      transactionAuditLogsProvider,
      (prev, next) {
        if (_isHydrating || prev == null) return;
        persistCurrentSnapshot(pushToCloud: true);
      },
    );

    // 5. Automatically enqueue custom order creations/updates
    _ref.listen<List<CustomOrder>>(customOrdersProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      if (next.length > prev.length) {
        enqueueCustomOrder(next.first);
        return;
      }
      persistCurrentSnapshot(pushToCloud: true);
    });

    // 6. Automatically enqueue & sync Users & Staff Management changes
    _ref.listen<List<StoredStaffAccount>>(staffAccountsProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      if (next.length > prev.length) {
        final prevIds = prev.map((a) => a.user.id).toSet();
        final added = next.firstWhere(
          (a) => !prevIds.contains(a.user.id),
          orElse: () => next.last,
        );
        enqueueStaffAccount(added);
        return;
      }
      if (next.length < prev.length) {
        final nextIds = next.map((a) => a.user.id).toSet();
        for (final old in prev) {
          if (!nextIds.contains(old.user.id)) {
            enqueueDeleteStaffAccount(old.user.id);
            return;
          }
        }
      }
      for (final cur in next) {
        final oldIdx = prev.indexWhere((a) => a.user.id == cur.user.id);
        if (oldIdx >= 0) {
          final old = prev[oldIdx];
          if (old.updatedAt != cur.updatedAt ||
              old.passwordHash != cur.passwordHash ||
              old.pinHash != cur.pinHash ||
              old.user.active != cur.user.active ||
              old.user.role != cur.user.role ||
              old.user.displayName != cur.user.displayName ||
              old.user.username != cur.user.username ||
              old.user.employeeCode != cur.user.employeeCode ||
              old.user.pinEnabled != cur.user.pinEnabled) {
            enqueueStaffAccount(cur);
            return;
          }
        }
      }
      persistCurrentSnapshot(pushToCloud: true);
    });

    // 7. Automatically persist security & staff audit log entries
    _ref.listen<AuthSecurityStatus>(authSecurityProvider, (prev, next) {
      if (_isHydrating || prev == null) return;
      if (prev.auditLog.length != next.auditLog.length) {
        persistCurrentSnapshot(pushToCloud: true);
      }
    });
  }

  /// Loads any previously saved local snapshot & cloud config and hydrates the POS controllers.
  Future<bool> hydrateFromLocalStore() async {
    final savedCfg = await _localStore.loadCloudConfig();
    if (!mounted) return false;
    if (savedCfg != null &&
        (savedCfg.isCloudConfigured || !_gateway.config.isCloudConfigured)) {
      _gateway = _gateway.copyWithConfig(savedCfg);
      state = state.copyWith(
        config: savedCfg,
        isCloudConfigured: _gateway.isCloudConfigured,
      );
    }
    _configureAutoSyncTimer();

    final snapshot = await _localStore.loadSnapshot();
    if (!mounted) return false;
    if (snapshot == null) {
      state = state.copyWith(isHydrated: true);
      await persistCurrentSnapshot(pushToCloud: false);
      if (mounted && _gateway.isCloudConfigured) {
        unawaited(pullAndMergeCloudSnapshot(pushAfterMerge: true));
      }
      return false;
    }

    _isHydrating = true;
    try {
      if (snapshot.products.isNotEmpty) {
        _ref.read(productsProvider.notifier).hydrate(snapshot.products);
      }
      if (snapshot.stockMovements.isNotEmpty) {
        _ref
            .read(stockMovementsProvider.notifier)
            .hydrate(snapshot.stockMovements);
      }
      if (snapshot.transactions.isNotEmpty) {
        _ref.read(transactionsProvider.notifier).hydrate(snapshot.transactions);
      }
      if (snapshot.transactionAudits.isNotEmpty) {
        _ref
            .read(transactionAuditLogsProvider.notifier)
            .hydrate(snapshot.transactionAudits);
      }
      if (snapshot.customOrders.isNotEmpty) {
        _ref.read(customOrdersProvider.notifier).hydrate(snapshot.customOrders);
      }
      if (snapshot.staffAccounts.isNotEmpty || snapshot.authAudits.isNotEmpty) {
        _ref.read(authControllerProvider.notifier).hydrateStaffAccounts(
              snapshot.staffAccounts,
              auditLog:
                  snapshot.authAudits.isNotEmpty ? snapshot.authAudits : null,
            );
      }
    } finally {
      _isHydrating = false;
    }

    _outboxSeq = snapshot.outbox.length + 1;
    state = state.copyWith(
      outbox: snapshot.outbox,
      isHydrated: true,
      lastSavedLocallyAt: snapshot.savedAt,
    );

    if (_gateway.isCloudConfigured) {
      unawaited(pullAndMergeCloudSnapshot(pushAfterMerge: true));
    }
    return true;
  }

  /// Captures the current state of all POS domain providers and saves atomically to disk.
  /// When [pushToCloud] is true and cloud is configured, also pushes the merged
  /// snapshot to Supabase `pos_cloud_snapshots` so remote Admin phones receive it.
  Future<PosLocalSnapshot> persistCurrentSnapshot({
    bool pushToCloud = false,
  }) async {
    final now = DateTime.now();
    final snapshot = PosLocalSnapshot(
      products: _ref.read(productsProvider),
      stockMovements: _ref.read(stockMovementsProvider),
      transactions: _ref.read(transactionsProvider),
      transactionAudits: _ref.read(transactionAuditLogsProvider),
      customOrders: _ref.read(customOrdersProvider),
      staffAccounts: _ref.read(staffAccountsProvider),
      authAudits: _ref.read(authSecurityProvider).auditLog,
      outbox: state.outbox,
      savedAt: now,
    );
    await _localStore.saveSnapshot(snapshot);
    if (!mounted) return snapshot;
    state = state.copyWith(lastSavedLocallyAt: now);

    if (pushToCloud && _gateway.isCloudConfigured) {
      unawaited(_pushSnapshotQuietly(snapshot));
    }
    return snapshot;
  }

  Future<void> _pushSnapshotQuietly(PosLocalSnapshot snapshot) async {
    final res = await _gateway.pushCloudSnapshot(snapshot);
    if (!mounted) return;
    if (res.isSuccess) {
      final now = DateTime.now();
      state = state.copyWith(
        lastSyncedAt: now,
        clearError: true,
      );
    } else if (res.errorMessage != null) {
      state = state.copyWith(lastSyncError: res.errorMessage);
    }
  }

  /// Performs an immediate two-way synchronization:
  /// 1. Pulls remote store snapshot (`pos_cloud_snapshots` or zero-setup Cloud Relay)
  ///    and merges any transactions, audits, stock movements, custom orders, products, and staff accounts.
  /// 2. Pushes the unified snapshot back to the cloud so both phones are 100% in sync.
  /// 3. Flushes any pending RPC outbox mutations if Supabase is configured.
  Future<bool> syncNow() async {
    if (!_gateway.isCloudConfigured) return false;
    final pulledOk = await pullAndMergeCloudSnapshot(pushAfterMerge: true);
    if (state.pendingCount > 0 && _gateway.isSupabaseConfigured) {
      await syncPendingOutbox();
    }
    return pulledOk;
  }

  /// Pulls the latest cloud snapshot and non-destructively merges remote
  /// transactions, audits, stock movements, custom orders, product stocks,
  /// and staff accounts into the local Riverpod providers.
  Future<bool> pullAndMergeCloudSnapshot({
    bool pushAfterMerge = false,
  }) async {
    if (!mounted || !_gateway.isCloudConfigured || state.isSyncing) {
      return false;
    }

    state = state.copyWith(isSyncing: true, clearError: true);

    try {
      final pullRes = await _gateway.pullCloudSnapshot();
      if (!mounted) return false;

      if (!pullRes.isSuccess) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncError: pullRes.errorMessage,
        );
        return false;
      }

      final remote = pullRes.snapshot;
      final localSavedAt = state.lastSavedLocallyAt ?? DateTime(2000);
      final remoteSavedAt =
          pullRes.updatedAt ?? remote?.savedAt ?? DateTime(2000);
      final remoteIsNewer = remoteSavedAt.isAfter(localSavedAt);

      if (remote != null) {
        // 1. Merge Transactions by transactionId
        final localTxns = _ref.read(transactionsProvider);
        final mergedTxnsMap = <String, PosTransaction>{
          for (final t in localTxns) t.transactionId: t,
        };
        var txnChanged = false;

        for (final rTxn in remote.transactions) {
          final existing = mergedTxnsMap[rTxn.transactionId];
          if (existing == null) {
            mergedTxnsMap[rTxn.transactionId] = rTxn;
            txnChanged = true;
          } else {
            // Prefer voided/refunded status, higher refunded amount, or verified payment
            final rActionAt = rTxn.actionAt ?? rTxn.date;
            final lActionAt = existing.actionAt ?? existing.date;
            final shouldTakeRemote =
                (rTxn.status != existing.status &&
                    rTxn.status != TransactionStatus.completed) ||
                rTxn.refundedAmountCentavos > existing.refundedAmountCentavos ||
                (rTxn.payment.verified && !existing.payment.verified) ||
                rActionAt.isAfter(lActionAt);
            if (shouldTakeRemote) {
              mergedTxnsMap[rTxn.transactionId] = rTxn;
              txnChanged = true;
            }
          }
        }

        // 2. Merge Transaction Audit Logs by auditId
        final localAudits = _ref.read(transactionAuditLogsProvider);
        final mergedAuditsMap = <String, TransactionAuditLog>{
          for (final a in localAudits) a.auditId: a,
        };
        var auditsChanged = false;
        for (final rAudit in remote.transactionAudits) {
          if (!mergedAuditsMap.containsKey(rAudit.auditId)) {
            mergedAuditsMap[rAudit.auditId] = rAudit;
            auditsChanged = true;
          }
        }

        // 3. Merge Stock Movements by movementId
        final localMoves = _ref.read(stockMovementsProvider);
        final mergedMovesMap = <String, StockMovementLog>{
          for (final m in localMoves) m.movementId: m,
        };
        var movesChanged = false;
        for (final rMove in remote.stockMovements) {
          if (!mergedMovesMap.containsKey(rMove.movementId)) {
            mergedMovesMap[rMove.movementId] = rMove;
            movesChanged = true;
          }
        }

        // 4. Merge Custom Orders by id
        final localOrders = _ref.read(customOrdersProvider);
        final mergedOrdersMap = <String, CustomOrder>{
          for (final o in localOrders) o.id: o,
        };
        var ordersChanged = false;
        for (final rOrder in remote.customOrders) {
          final existing = mergedOrdersMap[rOrder.id];
          if (existing == null) {
            mergedOrdersMap[rOrder.id] = rOrder;
            ordersChanged = true;
          } else if (remoteIsNewer &&
              (existing.status != rOrder.status ||
                  existing.depositCentavos != rOrder.depositCentavos ||
                  existing.totalCentavos != rOrder.totalCentavos ||
                  existing.receiptNo != rOrder.receiptNo)) {
            mergedOrdersMap[rOrder.id] = rOrder;
            ordersChanged = true;
          }
        }

        // 5. Merge Products & Stock Batches when remote is newer or has new products
        final localProducts = _ref.read(productsProvider);
        final mergedProductsMap = <String, Product>{
          for (final p in localProducts) p.id: p,
        };
        var productsChanged = false;
        for (final rProd in remote.products) {
          final existing = mergedProductsMap[rProd.id];
          if (existing == null) {
            mergedProductsMap[rProd.id] = rProd;
            productsChanged = true;
          } else if (remoteIsNewer &&
              (existing.stock != rProd.stock ||
                  existing.active != rProd.active ||
                  existing.name != rProd.name ||
                  existing.batches.length != rProd.batches.length)) {
            mergedProductsMap[rProd.id] = rProd;
            productsChanged = true;
          }
        }

        // 6. Merge Staff Accounts & Auth Audit Logs
        final localStaff = _ref.read(staffAccountsProvider);
        final mergedStaffMap = <String, StoredStaffAccount>{
          for (final s in localStaff) s.user.id: s,
        };
        var staffChanged = false;
        for (final rStaff in remote.staffAccounts) {
          final existing = mergedStaffMap[rStaff.user.id];
          if (existing == null) {
            mergedStaffMap[rStaff.user.id] = rStaff;
            staffChanged = true;
          } else {
            final rUpdated = rStaff.updatedAt ?? DateTime(2000);
            final lUpdated = existing.updatedAt ?? DateTime(2000);
            if (rUpdated.isAfter(lUpdated) ||
                (remoteIsNewer &&
                    (existing.user.active != rStaff.user.active ||
                        existing.user.role != rStaff.user.role ||
                        existing.user.displayName != rStaff.user.displayName ||
                        existing.passwordHash != rStaff.passwordHash ||
                        existing.pinHash != rStaff.pinHash))) {
              mergedStaffMap[rStaff.user.id] = rStaff;
              staffChanged = true;
            }
          }
        }

        final localAuthAudits = _ref.read(authSecurityProvider).auditLog;
        final mergedAuthAuditsMap = <String, AuthAuditEntry>{
          for (final a in localAuthAudits) a.id: a,
        };
        var authAuditsChanged = false;
        for (final rAuthAudit in remote.authAudits) {
          if (!mergedAuthAuditsMap.containsKey(rAuthAudit.id)) {
            mergedAuthAuditsMap[rAuthAudit.id] = rAuthAudit;
            authAuditsChanged = true;
          }
        }

        if (txnChanged ||
            auditsChanged ||
            movesChanged ||
            ordersChanged ||
            productsChanged ||
            staffChanged ||
            authAuditsChanged) {
          _isHydrating = true;
          try {
            if (txnChanged) {
              final sortedTxns = mergedTxnsMap.values.toList()
                ..sort((a, b) => b.date.compareTo(a.date));
              _ref.read(transactionsProvider.notifier).hydrate(sortedTxns);
            }
            if (auditsChanged) {
              final sortedAudits = mergedAuditsMap.values.toList()
                ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
              _ref
                  .read(transactionAuditLogsProvider.notifier)
                  .hydrate(sortedAudits);
            }
            if (movesChanged) {
              final sortedMoves = mergedMovesMap.values.toList()
                ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
              _ref
                  .read(stockMovementsProvider.notifier)
                  .hydrate(sortedMoves);
            }
            if (ordersChanged) {
              _ref
                  .read(customOrdersProvider.notifier)
                  .hydrate(mergedOrdersMap.values.toList());
            }
            if (productsChanged) {
              _ref
                  .read(productsProvider.notifier)
                  .hydrate(mergedProductsMap.values.toList());
            }
            if (staffChanged || authAuditsChanged) {
              final sortedAuthAudits = mergedAuthAuditsMap.values.toList()
                ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
              _ref.read(authControllerProvider.notifier).hydrateStaffAccounts(
                    mergedStaffMap.values.toList(),
                    auditLog: sortedAuthAudits,
                  );
            }
          } finally {
            _isHydrating = false;
          }
        }
      }

      final now = DateTime.now();
      final mergedSnapshot = await persistCurrentSnapshot(pushToCloud: false);

      if (pushAfterMerge || remote == null) {
        final pushRes = await _gateway.pushCloudSnapshot(mergedSnapshot);
        if (!mounted) return false;
        if (!pushRes.isSuccess) {
          state = state.copyWith(
            isSyncing: false,
            lastPulledFromCloudAt: now,
            lastRemoteTerminalId: pullRes.updatedBy,
            lastSyncError: pushRes.errorMessage,
          );
          return false;
        }
      }

      state = state.copyWith(
        isSyncing: false,
        lastSyncedAt: now,
        lastPulledFromCloudAt: now,
        lastRemoteTerminalId: pullRes.updatedBy,
        clearError: true,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isSyncing: false,
        lastSyncError: e.toString(),
      );
      return false;
    }
  }

  /// Enqueues an idempotent mutation into the durable offline outbox and saves to disk.
  /// If an entry with the same [idempotencyKey] already exists, returns the existing entry.
  Future<SyncOutboxItem> enqueueMutation({
    required SyncOperationType operation,
    required String entityId,
    required Map<String, dynamic> payload,
    String? idempotencyKey,
    bool autoFlushIfOnline = true,
  }) async {
    final resolvedKey = (idempotencyKey != null &&
            idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : 'IDEM-${operation.code}-$entityId-${DateTime.now().microsecondsSinceEpoch}';

    final existingIdx = state.outbox.indexWhere(
      (i) => i.idempotencyKey == resolvedKey,
    );
    if (existingIdx >= 0) {
      return state.outbox[existingIdx];
    }

    final item = SyncOutboxItem(
      outboxId: 'OUT-${_outboxSeq.toString().padLeft(4, '0')}',
      idempotencyKey: resolvedKey,
      operation: operation,
      entityId: entityId,
      payload: payload,
      createdAt: DateTime.now(),
    );
    _outboxSeq++;

    state = state.copyWith(
      outbox: [...state.outbox, item],
      clearError: true,
    );
    await persistCurrentSnapshot(pushToCloud: autoFlushIfOnline);

    if (autoFlushIfOnline &&
        (_gateway.hasCustomTransport || _gateway.isSupabaseConfigured)) {
      await syncPendingOutbox();
    }
    return item;
  }

  /// Helper to enqueue a newly recorded POS sale transaction.
  Future<SyncOutboxItem> enqueueSaleTransaction(PosTransaction txn) {
    return enqueueMutation(
      operation: SyncOperationType.recordSale,
      entityId: txn.transactionId,
      idempotencyKey: txn.idempotencyKey ?? 'SALE-${txn.transactionId}',
      payload: txn.toJson(),
    );
  }

  /// Helper to enqueue a transaction void or refund.
  Future<SyncOutboxItem> enqueueVoidOrRefund(PosTransaction txn) {
    return enqueueMutation(
      operation: SyncOperationType.voidOrRefundSale,
      entityId: txn.transactionId,
      idempotencyKey:
          'REV-${txn.transactionId}-${txn.status.code}-${txn.refundedAmountCentavos}',
      payload: txn.toJson(),
    );
  }

  /// Helper to enqueue a stock movement record.
  Future<SyncOutboxItem> enqueueStockMovement(StockMovementLog log) {
    return enqueueMutation(
      operation: SyncOperationType.recordStockMovement,
      entityId: log.movementId,
      idempotencyKey: 'MOV-${log.movementId}',
      payload: log.toJson(),
    );
  }

  /// Helper to enqueue a custom order upsert.
  Future<SyncOutboxItem> enqueueCustomOrder(CustomOrder order) {
    return enqueueMutation(
      operation: SyncOperationType.upsertCustomOrder,
      entityId: order.id,
      idempotencyKey:
          'CO-${order.id}-${order.status.name}-${order.depositCentavos}',
      payload: order.toJson(),
    );
  }

  /// Helper to enqueue a staff account upsert to `public.employees`.
  Future<SyncOutboxItem> enqueueStaffAccount(StoredStaffAccount account) {
    final ts = account.updatedAt?.microsecondsSinceEpoch ?? 0;
    return enqueueMutation(
      operation: SyncOperationType.upsertStaffAccount,
      entityId: account.user.id,
      idempotencyKey: 'EMP-${account.user.id}-$ts',
      payload: account.toSupabaseEmployeeRow(),
    );
  }

  /// Helper to enqueue a staff account deletion from `public.employees`.
  Future<SyncOutboxItem> enqueueDeleteStaffAccount(String userId) {
    return enqueueMutation(
      operation: SyncOperationType.deleteStaffAccount,
      entityId: userId,
      idempotencyKey:
          'EMP-DEL-$userId-${DateTime.now().microsecondsSinceEpoch}',
      payload: {'id': userId},
    );
  }

  /// Flushes all pending/failed outbox mutations in strict FIFO order to Supabase.
  Future<int> syncPendingOutbox({String? accessToken}) async {
    if (state.isSyncing) return 0;
    if (state.pendingCount == 0) {
      await persistCurrentSnapshot();
      return 0;
    }

    state = state.copyWith(isSyncing: true, clearError: true);

    var flushedThisRun = 0;
    String? latestError;
    final updatedOutbox = <SyncOutboxItem>[];

    for (final item in state.outbox) {
      if (item.status == SyncOutboxStatus.synced) {
        updatedOutbox.add(item);
        continue;
      }

      final result = await _gateway.dispatchOutboxItem(
        item,
        accessToken: accessToken,
      );
      if (!mounted) return flushedThisRun;

      if (result.isSuccess) {
        flushedThisRun++;
      } else {
        latestError = result.errorMessage;
        updatedOutbox.add(
          item.copyWith(
            status: SyncOutboxStatus.failed,
            retryCount: item.retryCount + 1,
            lastError: result.errorMessage,
          ),
        );
      }
    }

    state = state.copyWith(
      outbox: updatedOutbox,
      isSyncing: false,
      lastSyncedAt: flushedThisRun > 0 ? DateTime.now() : state.lastSyncedAt,
      lastSyncError: latestError,
      syncedCount: state.syncedCount + flushedThisRun,
    );

    await persistCurrentSnapshot();
    return flushedThisRun;
  }
}

final posSyncProvider = StateNotifierProvider<PosSyncController, PosSyncState>(
  (ref) {
    final localStore = ref.watch(localPosStoreProvider);
    final gateway = ref.watch(supabasePosGatewayProvider);
    return PosSyncController(
      ref,
      localStore: localStore,
      gateway: gateway,
    );
  },
);
