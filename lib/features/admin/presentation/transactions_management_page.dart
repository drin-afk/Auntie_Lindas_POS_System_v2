import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/cloud_sync_dialog.dart';
import '../../../core/widgets/pos_success_dialog.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../cashier/presentation/receipt_dialog.dart';
import '../../menu/presentation/menu_providers.dart';
import 'admin_rail.dart';

enum TransactionsPanelTab {
  ledger('All Transactions & Receipts'),
  settlement('Payment & Channel Settlement'),
  audit('Transaction Audit Trail');

  const TransactionsPanelTab(this.label);
  final String label;
}

final transactionsTabProvider =
    StateProvider<TransactionsPanelTab>((_) => TransactionsPanelTab.ledger);
final transactionsPaymentFilterProvider =
    StateProvider<PaymentMethod?>((_) => null);
final transactionsStatusFilterProvider = StateProvider<String>((_) => 'All');
final transactionsSearchProvider = StateProvider<String>((_) => '');
final transactionsAuditTypeFilterProvider =
    StateProvider<TransactionAuditType?>((_) => null);
final transactionsAuditCategoryProvider = StateProvider<String>(
    (_) => 'All'); // 'All', 'Sales', 'Reversals', 'Reconciliations'
final selectedTransactionIdProvider = StateProvider<String?>((_) => null);
final settlementVerificationFilterProvider =
    StateProvider<String>((_) => 'All'); // 'All', 'Pending', 'Verified'

String _formatTxnDateTime(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $h:$m $ampm';
}

Color _paymentAccentColor(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => const Color(0xFF2E7D32),
    PaymentMethod.gcash => const Color(0xFF0057E7),
    PaymentMethod.maya => const Color(0xFF00897B),
    PaymentMethod.maribank => const Color(0xFFE65100),
  };
}

IconData _paymentIcon(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => Icons.payments_rounded,
    PaymentMethod.gcash => Icons.account_balance_wallet_rounded,
    PaymentMethod.maya => Icons.qr_code_2_rounded,
    PaymentMethod.maribank => Icons.account_balance_rounded,
  };
}

Color _auditTypeColor(TransactionAuditType type) {
  return switch (type) {
    TransactionAuditType.saleRecorded => const Color(0xFF2E7D32),
    TransactionAuditType.paymentVerified => const Color(0xFF0057E7),
    TransactionAuditType.fullRefund ||
    TransactionAuditType.partialRefund =>
      const Color(0xFFE65100),
    TransactionAuditType.transactionVoided => const Color(0xFFC62828),
    TransactionAuditType.receiptReprinted ||
    TransactionAuditType.notesUpdated =>
      const Color(0xFF4527A0),
  };
}

IconData _auditTypeIcon(TransactionAuditType type) {
  return switch (type) {
    TransactionAuditType.saleRecorded => Icons.point_of_sale_rounded,
    TransactionAuditType.paymentVerified => Icons.verified_rounded,
    TransactionAuditType.fullRefund ||
    TransactionAuditType.partialRefund =>
      Icons.currency_exchange_rounded,
    TransactionAuditType.transactionVoided => Icons.block_rounded,
    TransactionAuditType.receiptReprinted => Icons.print_rounded,
    TransactionAuditType.notesUpdated => Icons.edit_note_rounded,
  };
}

bool _matchesAuditCategory(TransactionAuditType type, String category) {
  return switch (category) {
    'Sales' => type == TransactionAuditType.saleRecorded,
    'Reversals' => type == TransactionAuditType.transactionVoided ||
        type == TransactionAuditType.fullRefund ||
        type == TransactionAuditType.partialRefund,
    'Reconciliations' => type == TransactionAuditType.paymentVerified ||
        type == TransactionAuditType.receiptReprinted ||
        type == TransactionAuditType.notesUpdated,
    _ => true,
  };
}

class TransactionsManagementPage extends ConsumerStatefulWidget {
  const TransactionsManagementPage({super.key});

  @override
  ConsumerState<TransactionsManagementPage> createState() =>
      _TransactionsManagementPageState();
}

class _TransactionsManagementPageState
    extends ConsumerState<TransactionsManagementPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(transactionsSearchProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openVoidDialog(
    BuildContext context,
    PosTransaction txn,
  ) async {
    final result = await showDialog<_VoidTxnResult>(
      context: context,
      builder: (_) => _VoidTransactionDialog(transaction: txn),
    );
    if (result != null && context.mounted) {
      await showPosSuccessDialog(
        context: context,
        title: 'Transaction Voided!',
        badgeText: 'RECEIPT VOIDED & STOCK RESTORED',
        productName: '${txn.receiptNo} • ${txn.customerName}',
        icon: Icons.block_rounded,
        highlightIcon: Icons.restore_rounded,
        accentColor: const Color(0xFFC62828),
        badgeBgColor: const Color(0xFFFFEBEE),
        badgeTextColor: const Color(0xFFB71C1C),
        highlight:
            '${formatPeso(txn.totalAmountCentavos)} reversed (${txn.totalUnits} units restored)',
        details: [
          'Transaction ID: ${txn.transactionId}',
          'Authorized By: ${result.authorizedBy}',
          'Reason: ${result.reason}',
          'All ${txn.items.length} line item(s) restored to FIFO batches',
        ],
      );
    }
  }

  Future<void> _openRefundDialog(
    BuildContext context,
    PosTransaction txn,
  ) async {
    final result = await showDialog<_RefundTxnResult>(
      context: context,
      builder: (_) => _RefundTransactionDialog(transaction: txn),
    );
    if (result != null && context.mounted) {
      final isFull = result.refundCentavos >= txn.totalAmountCentavos;
      await showPosSuccessDialog(
        context: context,
        title: isFull ? 'Full Refund Issued!' : 'Partial Refund Issued!',
        badgeText: isFull ? 'FULL RECEIPT REFUND' : 'PARTIAL RETURN SETTLED',
        productName: '${txn.receiptNo} • ${txn.customerName}',
        icon: Icons.currency_exchange_rounded,
        highlightIcon: Icons.assignment_return_rounded,
        accentColor: const Color(0xFFE65100),
        badgeBgColor: const Color(0xFFFFF3E0),
        badgeTextColor: const Color(0xFFE65100),
        highlight:
            'Refunded ${formatPeso(result.refundCentavos)} via ${txn.payment.paymentMethod.displayName}',
        details: [
          'Net Retained Sale: ${formatPeso((txn.totalAmountCentavos - result.refundCentavos).clamp(0, txn.totalAmountCentavos))}',
          'Inventory Handling: ${result.restocked ? "Restored to active FIFO batch" : "Logged as Spoilage / Damaged Return"}',
          'Authorized By: ${result.authorizedBy}',
          'Reason: ${result.reason}',
        ],
      );
    }
  }

  Future<void> _openInspectAndVerifyDialog(
    BuildContext context,
    PosTransaction txn,
  ) async {
    final result = await showDialog<_VerifyPaymentResult>(
      context: context,
      builder: (_) => _TransactionDetailsAndVerifyDialog(transaction: txn),
    );
    if (result != null && context.mounted) {
      await showPosSuccessDialog(
        context: context,
        title: result.paymentVerified
            ? 'Payment Reference Verified!'
            : 'Transaction Details Updated!',
        badgeText: result.paymentVerified
            ? 'E-WALLET RECONCILED'
            : 'RECEIPT METADATA SAVED',
        productName: '${txn.receiptNo} • ${result.customerName}',
        icon: Icons.verified_rounded,
        highlightIcon: Icons.receipt_long_rounded,
        accentColor: const Color(0xFF2E7D32),
        highlight:
            '${txn.payment.paymentMethod.displayName} • Ref: ${result.referenceNo}',
        details: [
          'Amount Settled: ${formatPeso(txn.netAmountCentavos)}',
          'Verification Status: ${result.paymentVerified ? "Verified & Reconciled" : "Pending Verification"}',
          if (result.notes.isNotEmpty) 'Notes: ${result.notes}',
        ],
      );
    }
  }

  void _quickVerifyPayment(BuildContext context, PosTransaction txn) {
    final user = ref.read(authControllerProvider).valueOrNull;
    final staffName = user?.displayName ?? 'Admin';
    final ok = ref.read(transactionsProvider.notifier).verifyOrUpdatePaymentRef(
          txn.transactionId,
          verified: true,
          verifiedBy: staffName,
        );
    if (ok) {
      ref.read(transactionAuditLogsProvider.notifier).recordAudit(
            transactionId: txn.transactionId,
            receiptNo: txn.receiptNo,
            type: TransactionAuditType.paymentVerified,
            amountImpactCentavos: txn.netAmountCentavos,
            paymentMethod: txn.payment.paymentMethod,
            performedBy: staffName,
            authorizedBy: staffName,
            reason:
                'Verified ${txn.payment.paymentMethod.displayName} reference ${txn.payment.referenceNo}',
          );
      showPosSuccessDialog(
        context: context,
        title: 'E-Wallet Payment Verified!',
        badgeText: 'SETTLEMENT CONFIRMED',
        productName: '${txn.receiptNo} • ${txn.customerName}',
        icon: Icons.verified_rounded,
        highlight:
            '${txn.payment.paymentMethod.displayName} Ref: ${txn.payment.referenceNo}',
        details: [
          'Settled Amount: ${formatPeso(txn.netAmountCentavos)}',
          'Verified By: $staffName',
          'Recorded in Transaction Audit Trail',
        ],
      );
    }
  }

  void _verifyAllPendingPayments(
    BuildContext context,
    List<PosTransaction> pendingTxns,
  ) {
    if (pendingTxns.isEmpty) return;
    final user = ref.read(authControllerProvider).valueOrNull;
    final staffName = user?.displayName ?? 'Admin';
    var totalVerifiedCentavos = 0;

    for (final txn in pendingTxns) {
      final ok =
          ref.read(transactionsProvider.notifier).verifyOrUpdatePaymentRef(
                txn.transactionId,
                verified: true,
                verifiedBy: staffName,
              );
      if (ok) {
        totalVerifiedCentavos += txn.netAmountCentavos;
        ref.read(transactionAuditLogsProvider.notifier).recordAudit(
              transactionId: txn.transactionId,
              receiptNo: txn.receiptNo,
              type: TransactionAuditType.paymentVerified,
              amountImpactCentavos: txn.netAmountCentavos,
              paymentMethod: txn.payment.paymentMethod,
              performedBy: staffName,
              authorizedBy: staffName,
              reason:
                  'Batch verified ${txn.payment.paymentMethod.displayName} reference ${txn.payment.referenceNo}',
            );
      }
    }

    showPosSuccessDialog(
      context: context,
      title: 'All Pending References Verified!',
      badgeText: 'BATCH E-WALLET RECONCILIATION',
      productName: '${pendingTxns.length} Digital Receipt(s) Reconciled',
      icon: Icons.fact_check_rounded,
      highlight: 'Total Verified Value: ${formatPeso(totalVerifiedCentavos)}',
      details: [
        'Verified By: $staffName',
        'Receipts: ${pendingTxns.map((e) => e.receiptNo).join(", ")}',
        'All entries logged in Transaction Audit Trail',
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final allTxns = ref.watch(transactionsProvider);
    final activeTab = ref.watch(transactionsTabProvider);
    final selectedPayment = ref.watch(transactionsPaymentFilterProvider);
    final selectedStatus = ref.watch(transactionsStatusFilterProvider);
    final query = ref.watch(transactionsSearchProvider).trim().toLowerCase();
    final auditLogs = ref.watch(transactionAuditLogsProvider);

    // Compute store-wide Transaction KPIs in exact integer centavos
    final activeTxns =
        allTxns.where((t) => t.status != TransactionStatus.voided).toList();
    final completedTxns =
        allTxns.where((t) => t.status == TransactionStatus.completed).toList();
    final voidedTxns =
        allTxns.where((t) => t.status == TransactionStatus.voided).toList();
    final refundedTxns =
        allTxns.where((t) => t.status == TransactionStatus.refunded).toList();
    final discountedTxns = allTxns
        .where((t) =>
            t.status != TransactionStatus.voided && t.discountAmountCentavos > 0)
        .toList();

    final netRevenueCentavos =
        allTxns.fold<int>(0, (sum, t) => sum + t.netAmountCentavos);
    final avgTicketCentavos = activeTxns.isEmpty
        ? 0
        : (netRevenueCentavos ~/ activeTxns.length);

    final cashNetCentavos = allTxns
        .where((t) => t.payment.paymentMethod == PaymentMethod.cash)
        .fold<int>(0, (sum, t) => sum + t.netAmountCentavos);
    final eWalletNetCentavos = allTxns
        .where((t) => t.payment.paymentMethod.isOnline)
        .fold<int>(0, (sum, t) => sum + t.netAmountCentavos);
    final unverifiedOnlineCount = allTxns
        .where((t) =>
            t.status != TransactionStatus.voided &&
            t.payment.paymentMethod.isOnline &&
            !t.payment.verified)
        .length;

    final totalDiscountsCentavos = discountedTxns.fold<int>(
      0,
      (sum, t) => sum + t.discountAmountCentavos,
    );

    final totalVoidedAndRefundedCentavos = voidedTxns.fold<int>(
          0,
          (sum, t) => sum + t.totalAmountCentavos,
        ) +
        refundedTxns.fold<int>(
          0,
          (sum, t) => sum + t.refundedAmountCentavos,
        );

    // Filter transactions for Ledger & Settlement tabs
    final filteredTxns = allTxns.where((t) {
      if (selectedPayment != null && t.payment.paymentMethod != selectedPayment) {
        return false;
      }
      switch (selectedStatus) {
        case 'Completed':
          if (t.status != TransactionStatus.completed) return false;
        case 'Refunded':
          if (t.status != TransactionStatus.refunded) return false;
        case 'Voided':
          if (t.status != TransactionStatus.voided) return false;
        case 'Discounted':
          if (t.discountAmountCentavos <= 0) return false;
        case 'Unverified':
          if (!t.payment.paymentMethod.isOnline || t.payment.verified) {
            return false;
          }
      }
      if (query.isNotEmpty) {
        final matchReceipt = t.receiptNo.toLowerCase().contains(query);
        final matchTxnId = t.transactionId.toLowerCase().contains(query);
        final matchCustomer = t.customerName.toLowerCase().contains(query);
        final matchCashier = t.cashierName.toLowerCase().contains(query);
        final matchRef = t.payment.referenceNo.toLowerCase().contains(query);
        final matchItem = t.items.any((i) =>
            i.productName.toLowerCase().contains(query) ||
            i.productCode.toLowerCase().contains(query) ||
            i.batchId.toLowerCase().contains(query));
        if (!matchReceipt &&
            !matchTxnId &&
            !matchCustomer &&
            !matchCashier &&
            !matchRef &&
            !matchItem) {
          return false;
        }
      }
      return true;
    }).toList();

    final selectedTxnId = ref.watch(selectedTransactionIdProvider);
    final selectedTxn = filteredTxns.isEmpty
        ? null
        : (filteredTxns
                .where((t) => t.transactionId == selectedTxnId)
                .firstOrNull ??
            filteredTxns.first);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompact = constraints.maxWidth < 1100;

        final kpi1 = _TxnKpiCard(
          title: 'NET SETTLED SALES',
          value: formatPeso(netRevenueCentavos),
          badgeText: '${completedTxns.length} Paid',
          subtitle: 'Avg ticket: ${formatPeso(avgTicketCentavos)}',
          icon: Icons.point_of_sale_rounded,
          accentColor: const Color(0xFF2E7D32),
          isSelected: selectedStatus == 'All' &&
              selectedPayment == null &&
              activeTab == TransactionsPanelTab.ledger,
          onTap: () {
            ref.read(transactionsStatusFilterProvider.notifier).state = 'All';
            ref.read(transactionsPaymentFilterProvider.notifier).state = null;
            ref.read(transactionsTabProvider.notifier).state =
                TransactionsPanelTab.ledger;
          },
        );
        final kpi2 = _TxnKpiCard(
          title: 'CASH vs E-WALLET SPLIT',
          value:
              '${formatPeso(cashNetCentavos)} / ${formatPeso(eWalletNetCentavos)}',
          badgeText: unverifiedOnlineCount > 0
              ? '$unverifiedOnlineCount Pending'
              : 'Verified',
          subtitle: unverifiedOnlineCount > 0
              ? '$unverifiedOnlineCount e-wallet ref awaiting check'
              : 'All digital refs reconciled',
          icon: Icons.qr_code_scanner_rounded,
          accentColor: const Color(0xFF0057E7),
          isSelected: selectedStatus == 'Unverified' ||
              activeTab == TransactionsPanelTab.settlement,
          onTap: () {
            ref.read(transactionsTabProvider.notifier).state =
                TransactionsPanelTab.settlement;
          },
        );
        final kpi3 = _TxnKpiCard(
          title: 'DISCOUNTS GRANTED',
          value: formatPeso(totalDiscountsCentavos),
          badgeText: '${discountedTxns.length} Senior/PWD',
          subtitle: '20% statutory discount applied',
          icon: Icons.discount_rounded,
          accentColor: const Color(0xFFED6C02),
          isSelected: selectedStatus == 'Discounted',
          onTap: () {
            final cur = ref.read(transactionsStatusFilterProvider);
            ref.read(transactionsStatusFilterProvider.notifier).state =
                cur == 'Discounted' ? 'All' : 'Discounted';
            if (activeTab == TransactionsPanelTab.audit) {
              ref.read(transactionsTabProvider.notifier).state =
                  TransactionsPanelTab.ledger;
            }
          },
        );
        final kpi4 = _TxnKpiCard(
          title: 'VOIDS & REFUNDS',
          value: formatPeso(totalVoidedAndRefundedCentavos),
          badgeText:
              '${voidedTxns.length} Void • ${refundedTxns.length} Refund',
          subtitle: 'Total reversed & returned value',
          icon: Icons.assignment_return_rounded,
          accentColor: const Color(0xFFB3261E),
          isSelected:
              selectedStatus == 'Voided' || selectedStatus == 'Refunded',
          onTap: () {
            final cur = ref.read(transactionsStatusFilterProvider);
            ref.read(transactionsStatusFilterProvider.notifier).state =
                cur == 'Refunded'
                    ? 'Voided'
                    : (cur == 'Voided' ? 'All' : 'Refunded');
            if (activeTab == TransactionsPanelTab.audit) {
              ref.read(transactionsTabProvider.notifier).state =
                  TransactionsPanelTab.ledger;
            }
          },
        );

        final viewSwitcher = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .34),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: .24),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tab in TransactionsPanelTab.values)
                _TxnTabPillButton(
                  label: tab.label,
                  icon: switch (tab) {
                    TransactionsPanelTab.ledger => Icons.receipt_long_rounded,
                    TransactionsPanelTab.settlement =>
                      Icons.account_balance_wallet_rounded,
                    TransactionsPanelTab.audit => Icons.verified_user_rounded,
                  },
                  badgeCount: switch (tab) {
                    TransactionsPanelTab.ledger => allTxns.length,
                    TransactionsPanelTab.settlement =>
                      unverifiedOnlineCount > 0 ? unverifiedOnlineCount : null,
                    TransactionsPanelTab.audit => auditLogs.length,
                  },
                  selected: activeTab == tab,
                  onTap: () => ref
                      .read(transactionsTabProvider.notifier)
                      .state = tab,
                ),
            ],
          ),
        );

        return Scaffold(
          bottomNavigationBar:
              isPhone ? const AdminBottomNavBar(current: 'transactions') : null,
          body: AppBackground(
            child: Row(
              children: [
                if (!isPhone) const AdminRail(current: 'transactions'),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isPhone ? 12 : 28,
                      isPhone ? 10 : 14,
                      isPhone ? 12 : 28,
                      isPhone ? 10 : 16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top Header Row — Balanced so Title & Subtitle never truncate
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: isPhone ? 20 : 25,
                              backgroundColor: Colors.white,
                              backgroundImage:
                                  const AssetImage('assets/images/logo.png'),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Transactions & Official Receipts',
                                      maxLines: 1,
                                      style: GoogleFonts.leagueSpartan(
                                        fontSize: isPhone ? 24 : 31,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        height: 1.05,
                                        shadows: const [
                                          Shadow(
                                            blurRadius: 6,
                                            color: Colors.black38,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Inspect official receipts, verify digital wallet references, and process returns or voids',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: .92),
                                      fontSize: isPhone ? 11.5 : 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            CloudSyncStatusPill(
                              compact: isPhone,
                              iconOnly: isPhone,
                            ),
                            if (!isCompact) ...[
                              const SizedBox(width: 10),
                              Flexible(
                                flex: 6,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: viewSwitcher,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (isCompact) ...[
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: viewSwitcher,
                          ),
                        ],
                        SizedBox(height: isPhone ? 8 : 10),

                        // KPI Summary Row (4 Interactive Quick-Filter Cards)
                        if (isCompact) ...[
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 8),
                              Expanded(child: kpi2),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: kpi3),
                              const SizedBox(width: 8),
                              Expanded(child: kpi4),
                            ],
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 10),
                              Expanded(child: kpi2),
                              const SizedBox(width: 10),
                              Expanded(child: kpi3),
                              const SizedBox(width: 10),
                              Expanded(child: kpi4),
                            ],
                          ),
                        SizedBox(height: isPhone ? 8 : 10),

                        // Consolidated Single-Row Filter & Search Toolbar
                        _buildFilterToolbar(
                          allTxns: allTxns,
                          selectedPayment: selectedPayment,
                          selectedStatus: selectedStatus,
                          activeTab: activeTab,
                          completedCount: completedTxns.length,
                          refundedCount: refundedTxns.length,
                          voidedCount: voidedTxns.length,
                          discountedCount: discountedTxns.length,
                          unverifiedCount: unverifiedOnlineCount,
                        ),
                        SizedBox(height: isPhone ? 8 : 10),

                        // Main Tab Content Area
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, tabConstraints) {
                              final tabView = switch (activeTab) {
                                TransactionsPanelTab.ledger =>
                                  _buildMasterDetailLedgerWorkspace(
                                    context,
                                    filteredTxns,
                                    selectedTxn,
                                  ),
                                TransactionsPanelTab.settlement =>
                                  _buildPaymentSettlementView(
                                    context,
                                    allTxns,
                                    filteredTxns,
                                  ),
                                TransactionsPanelTab.audit =>
                                  _buildAuditTrailView(
                                    context,
                                    auditLogs,
                                    allTxns,
                                    query,
                                  ),
                              };
                              if (tabConstraints.maxWidth >= 1040) {
                                return tabView;
                              }
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: 1040,
                                  height: tabConstraints.maxHeight,
                                  child: tabView,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Unified Single-Row Toolbar combining Non-Clipping Filter Pills, Compact Search, Status/Event Dropdown, and Reset.
  Widget _buildFilterToolbar({
    required List<PosTransaction> allTxns,
    required PaymentMethod? selectedPayment,
    required String selectedStatus,
    required TransactionsPanelTab activeTab,
    required int completedCount,
    required int refundedCount,
    required int voidedCount,
    required int discountedCount,
    required int unverifiedCount,
  }) {
    final auditLogs = ref.watch(transactionAuditLogsProvider);
    final auditType = ref.watch(transactionsAuditTypeFilterProvider);
    final auditCategory = ref.watch(transactionsAuditCategoryProvider);
    final settlementFilter = ref.watch(settlementVerificationFilterProvider);
    final hasActiveFilters = selectedPayment != null ||
        selectedStatus != 'All' ||
        auditType != null ||
        auditCategory != 'All' ||
        settlementFilter != 'All' ||
        ref.watch(transactionsSearchProvider).isNotEmpty;

    final salesAuditCount = auditLogs
        .where((a) => _matchesAuditCategory(a.type, 'Sales'))
        .length;
    final reversalsAuditCount = auditLogs
        .where((a) => _matchesAuditCategory(a.type, 'Reversals'))
        .length;
    final reconciliationsAuditCount = auditLogs
        .where((a) => _matchesAuditCategory(a.type, 'Reconciliations'))
        .length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .26),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Full-Size Touch-Friendly Channel Chips or 4 Audit Category Chips (Scrollable horizontally on phone — never shrunk!)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (activeTab != TransactionsPanelTab.audit) ...[
                  _TxnFilterChip(
                    label: 'All Channels',
                    count: allTxns.length,
                    icon: Icons.grid_view_rounded,
                    selected: selectedPayment == null,
                    onTap: () => ref
                        .read(transactionsPaymentFilterProvider.notifier)
                        .state = null,
                  ),
                  for (final method in PaymentMethod.values) ...[
                    const SizedBox(width: 8),
                    _TxnFilterChip(
                      label: method.displayName,
                      count: allTxns
                          .where((t) => t.payment.paymentMethod == method)
                          .length,
                      icon: _paymentIcon(method),
                      selected: selectedPayment == method,
                      onTap: () => ref
                          .read(transactionsPaymentFilterProvider.notifier)
                          .state = selectedPayment == method ? null : method,
                    ),
                  ],
                ] else ...[
                  _TxnFilterChip(
                    label: 'All Audit Events',
                    count: auditLogs.length,
                    icon: Icons.list_alt_rounded,
                    selected: auditCategory == 'All' && auditType == null,
                    onTap: () {
                      ref
                          .read(transactionsAuditCategoryProvider.notifier)
                          .state = 'All';
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = null;
                    },
                  ),
                  const SizedBox(width: 8),
                  _TxnFilterChip(
                    label: 'Sales Recorded',
                    count: salesAuditCount,
                    icon: Icons.point_of_sale_rounded,
                    selected: auditCategory == 'Sales' && auditType == null,
                    onTap: () {
                      ref
                          .read(transactionsAuditCategoryProvider.notifier)
                          .state = auditCategory == 'Sales' ? 'All' : 'Sales';
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = null;
                    },
                  ),
                  const SizedBox(width: 8),
                  _TxnFilterChip(
                    label: 'Refunds & Voids',
                    count: reversalsAuditCount,
                    icon: Icons.currency_exchange_rounded,
                    selected: auditCategory == 'Reversals' && auditType == null,
                    onTap: () {
                      ref
                          .read(transactionsAuditCategoryProvider.notifier)
                          .state = auditCategory == 'Reversals'
                              ? 'All'
                              : 'Reversals';
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = null;
                    },
                  ),
                  const SizedBox(width: 8),
                  _TxnFilterChip(
                    label: 'Verified & Edits',
                    count: reconciliationsAuditCount,
                    icon: Icons.verified_rounded,
                    selected: auditCategory == 'Reconciliations' &&
                        auditType == null,
                    onTap: () {
                      ref
                          .read(transactionsAuditCategoryProvider.notifier)
                          .state = auditCategory == 'Reconciliations'
                              ? 'All'
                              : 'Reconciliations';
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = null;
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Row 2: Full-Width Search Bar + Full-Size Status/Event Dropdown + Reset
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (v) => ref
                        .read(transactionsSearchProvider.notifier)
                        .state = v,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: activeTab == TransactionsPanelTab.audit
                          ? 'Search receipt no, staff, or reason...'
                          : 'Search OR-..., customer, cashier, or ref no...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      suffixIcon:
                          ref.watch(transactionsSearchProvider).isNotEmpty
                              ? IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref
                                        .read(transactionsSearchProvider
                                            .notifier)
                                        .state = '';
                                  },
                                )
                              : null,
                      fillColor: Colors.white.withValues(alpha: .96),
                      filled: true,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (activeTab != TransactionsPanelTab.audit)
                PopupMenuButton<String>(
                    tooltip: 'Filter by transaction status',
                    position: PopupMenuPosition.under,
                    onSelected: (val) => ref
                        .read(transactionsStatusFilterProvider.notifier)
                        .state = val,
                    itemBuilder: (ctx) => [
                      _buildStatusMenuItem(
                        'All',
                        'All Receipts',
                        allTxns.length,
                        Colors.blueGrey,
                      ),
                      _buildStatusMenuItem(
                        'Completed',
                        'Completed Sales',
                        completedCount,
                        const Color(0xFF2E7D32),
                      ),
                      _buildStatusMenuItem(
                        'Refunded',
                        'Refunded / Returned',
                        refundedCount,
                        const Color(0xFFE65100),
                      ),
                      _buildStatusMenuItem(
                        'Voided',
                        'Voided Receipts',
                        voidedCount,
                        const Color(0xFFC62828),
                      ),
                      _buildStatusMenuItem(
                        'Discounted',
                        'Senior / PWD Discounted',
                        discountedCount,
                        const Color(0xFFED6C02),
                      ),
                      _buildStatusMenuItem(
                        'Unverified',
                        'Unverified E-Wallet Ref',
                        unverifiedCount,
                        const Color(0xFF0057E7),
                      ),
                    ],
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: selectedStatus == 'All'
                            ? Colors.white.withValues(alpha: .96)
                            : AppColors.maroon,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selectedStatus == 'All'
                              ? Colors.transparent
                              : const Color(0xFFE8963F),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.filter_list_rounded,
                            size: 18,
                            color: selectedStatus == 'All'
                                ? AppColors.maroon
                                : Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            selectedStatus == 'All'
                                ? 'Status: All'
                                : selectedStatus,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: selectedStatus == 'All'
                                  ? AppColors.maroon
                                  : Colors.white,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: selectedStatus == 'All'
                                ? AppColors.maroon
                                : Colors.white,
                          ),
                        ],
                      ),
                    ),
                  )
              else
                PopupMenuButton<String>(
                  tooltip: 'Filter by specific audit event type',
                  position: PopupMenuPosition.under,
                  onSelected: (val) {
                    if (val == 'ALL') {
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = null;
                    } else {
                      final matched = TransactionAuditType.values
                          .where((e) => e.name == val)
                          .firstOrNull;
                      ref
                          .read(transactionsAuditTypeFilterProvider.notifier)
                          .state = matched;
                      ref
                          .read(transactionsAuditCategoryProvider.notifier)
                          .state = 'All';
                    }
                  },
                  itemBuilder: (ctx) => [
                    _buildStatusMenuItem(
                      'ALL',
                      'All Event Types',
                      auditLogs.length,
                      Colors.blueGrey,
                    ),
                    for (final t in TransactionAuditType.values)
                      _buildStatusMenuItem(
                        t.name,
                        t.label,
                        auditLogs.where((a) => a.type == t).length,
                        _auditTypeColor(t),
                      ),
                  ],
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    decoration: BoxDecoration(
                      color: auditType == null
                          ? Colors.white.withValues(alpha: .96)
                          : AppColors.maroon,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: auditType == null
                            ? Colors.transparent
                            : const Color(0xFFE8963F),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: auditType == null
                              ? AppColors.maroon
                              : Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          auditType == null ? 'Event: All' : auditType.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: auditType == null
                                ? AppColors.maroon
                                : Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: auditType == null
                              ? AppColors.maroon
                              : Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              if (hasActiveFilters) ...[
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _resetAllFilters,
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.restart_alt_rounded,
                          size: 17,
                          color: Color(0xFFC62828),
                        ),
                        SizedBox(width: 5),
                        Text(
                          'Reset',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFC62828),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  void _resetAllFilters() {
    _searchController.clear();
    ref.read(transactionsSearchProvider.notifier).state = '';
    ref.read(transactionsPaymentFilterProvider.notifier).state = null;
    ref.read(transactionsStatusFilterProvider.notifier).state = 'All';
    ref.read(transactionsAuditTypeFilterProvider.notifier).state = null;
    ref.read(transactionsAuditCategoryProvider.notifier).state = 'All';
    ref.read(settlementVerificationFilterProvider.notifier).state = 'All';
  }

  PopupMenuItem<String> _buildStatusMenuItem(
    String value,
    String label,
    int count,
    Color dotColor,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: dotColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: dotColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Master-Detail Split Workspace:
  /// Left: Clean, scannable Receipt Table.
  /// Right: Interactive Receipt & Action Inspector Card (`_TransactionInspectorCard`).
  Widget _buildMasterDetailLedgerWorkspace(
    BuildContext context,
    List<PosTransaction> transactions,
    PosTransaction? selectedTxn,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Left Master Table
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBF8).withValues(alpha: .97),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFD99A5B).withValues(alpha: .45),
                width: 1.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                // Table Column Headers
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3E5D8),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(21)),
                  ),
                  child: const Row(
                    children: [
                      Expanded(
                        flex: 25,
                        child: Text(
                          'OFFICIAL RECEIPT & TIME',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 23,
                        child: Text(
                          'CUSTOMER & CASHIER',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 23,
                        child: Text(
                          'ORDER SUMMARY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 16,
                        child: Text(
                          'PAYMENT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 15,
                        child: Text(
                          'NET TOTAL',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2CBB8)),

                // Receipt Rows
                Expanded(
                  child: transactions.isEmpty
                      ? _buildEmptyState(
                          'No transactions match your active filters.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: transactions.length,
                          separatorBuilder: (_, __) => const Divider(
                            height: 1,
                            color: Color(0xFFF0E4D8),
                          ),
                          itemBuilder: (context, index) {
                            final t = transactions[index];
                            final isSelected = selectedTxn != null &&
                                t.transactionId == selectedTxn.transactionId;
                            final isVoided = t.isVoided;
                            final isRefunded = t.isRefunded;
                            final methodColor =
                                _paymentAccentColor(t.payment.paymentMethod);

                            return Material(
                              color: isSelected
                                  ? const Color(0xFFF6E7D8)
                                  : Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  ref
                                      .read(selectedTransactionIdProvider
                                          .notifier)
                                      .state = t.transactionId;
                                  if (MediaQuery.sizeOf(context).width < 1040) {
                                    _openMobileInspectorSheet(
                                        context, t.transactionId);
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: Border(
                                      left: BorderSide(
                                        color: isSelected
                                            ? AppColors.maroon
                                            : Colors.transparent,
                                        width: 4,
                                      ),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    children: [
                                      // 1. Receipt No + Time + Fulfillment Pill
                                      Expanded(
                                        flex: 25,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    t.receiptNo,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: isSelected
                                                          ? AppColors.maroon
                                                          : const Color(
                                                              0xFF2B1912),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 1.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFFEAD8C8),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: Text(
                                                    t.fulfillmentType.label,
                                                    style: const TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: AppColors.brown,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _formatTxnDateTime(t.date),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // 2. Customer + Cashier + Discount Pill
                                      Expanded(
                                        flex: 23,
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                t.customerName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF2B1912),
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      'Cashier: ${t.cashierName}',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: Colors.black54,
                                                      ),
                                                    ),
                                                  ),
                                                  if (t.discountAmountCentavos >
                                                      0) ...[
                                                    const SizedBox(width: 5),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 5,
                                                        vertical: 1,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                            0xFFFFF3E0),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(5),
                                                      ),
                                                      child: const Text(
                                                        '20% DISC',
                                                        style: TextStyle(
                                                          fontSize: 9,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color:
                                                              Color(0xFFE65100),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      // 3. Order Summary (Units + Primary Item)
                                      Expanded(
                                        flex: 23,
                                        child: Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${t.totalUnits} ${t.totalUnits == 1 ? "unit" : "units"} (${t.items.length} ${t.items.length == 1 ? "line" : "lines"})',
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.maroon,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                t.items
                                                    .map((e) =>
                                                        '${e.productName} (${e.variantLabel})')
                                                    .join(', '),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),

                                      // 4. Payment Channel & Verification
                                      Expanded(
                                        flex: 16,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: methodColor
                                                          .withValues(
                                                              alpha: .12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      t.payment.paymentMethod
                                                          .displayName,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: methodColor,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                if (t.payment.paymentMethod
                                                    .isOnline) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    t.payment.verified
                                                        ? Icons.verified_rounded
                                                        : Icons
                                                            .pending_actions_rounded,
                                                    size: 14,
                                                    color: t.payment.verified
                                                        ? const Color(
                                                            0xFF2E7D32)
                                                        : const Color(
                                                            0xFFED6C02),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              t.payment.referenceNo,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // 5. Net Amount & Status Pill
                                      Expanded(
                                        flex: 15,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                formatPeso(t.netAmountCentavos),
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w900,
                                                  color: isVoided
                                                      ? Colors.grey
                                                      : AppColors.maroon,
                                                  decoration: isVoided
                                                      ? TextDecoration
                                                          .lineThrough
                                                      : null,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isVoided
                                                    ? const Color(0xFFFFEBEE)
                                                    : (isRefunded
                                                        ? const Color(
                                                            0xFFFFF3E0)
                                                        : const Color(
                                                            0xFFE8F5E9)),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                t.status.code,
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: isVoided
                                                      ? const Color(0xFFC62828)
                                                      : (isRefunded
                                                          ? const Color(
                                                              0xFFE65100)
                                                          : const Color(
                                                              0xFF2E7D32)),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),

        // Right-Side Live Receipt & Action Inspector Panel
        if (selectedTxn != null) ...[
          const SizedBox(width: 14),
          SizedBox(
            width: 365,
            child: _TransactionInspectorCard(
              transaction: selectedTxn,
              onPrintReceipt: () => showReceiptDialog(context, selectedTxn),
              onQuickVerify: () => _quickVerifyPayment(context, selectedTxn),
              onEditDetails: () =>
                  _openInspectAndVerifyDialog(context, selectedTxn),
              onRefund: () => _openRefundDialog(context, selectedTxn),
              onVoid: () => _openVoidDialog(context, selectedTxn),
            ),
          ),
        ],
      ],
    );
  }

  void _openMobileInspectorSheet(BuildContext context, String transactionId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final allTxns = sheetRef.watch(transactionsProvider);
          final current = allTxns
              .where((t) => t.transactionId == transactionId)
              .firstOrNull;
          if (current == null) return const SizedBox.shrink();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 28, 10, 10),
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * 0.84,
                child: _TransactionInspectorCard(
                  transaction: current,
                  onPrintReceipt: () => showReceiptDialog(ctx, current),
                  onQuickVerify: () => _quickVerifyPayment(ctx, current),
                  onEditDetails: () =>
                      _openInspectAndVerifyDialog(ctx, current),
                  onRefund: () => _openRefundDialog(ctx, current),
                  onVoid: () => _openVoidDialog(ctx, current),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPaymentSettlementView(
    BuildContext context,
    List<PosTransaction> allTxns,
    List<PosTransaction> filteredTxns,
  ) {
    final settlementFilter = ref.watch(settlementVerificationFilterProvider);
    final allOnlineTxns = filteredTxns
        .where((t) =>
            t.payment.paymentMethod.isOnline &&
            t.status != TransactionStatus.voided)
        .toList();
    final pendingOnlineTxns =
        allOnlineTxns.where((t) => !t.payment.verified).toList();
    final verifiedOnlineTxns =
        allOnlineTxns.where((t) => t.payment.verified).toList();

    final displayedOnlineTxns = switch (settlementFilter) {
      'Pending' => pendingOnlineTxns,
      'Verified' => verifiedOnlineTxns,
      _ => allOnlineTxns,
    };

    final totalStoreNetCentavos = allTxns
        .where((t) => t.status != TransactionStatus.voided)
        .fold<int>(0, (sum, t) => sum + t.netAmountCentavos);

    return Column(
      children: [
        // Channel Cards Row (Interactive — Tap any card to filter by channel)
        Row(
          children: [
            for (var i = 0; i < PaymentMethod.values.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _buildChannelSettlementCard(
                  PaymentMethod.values[i],
                  allTxns,
                  totalStoreNetCentavos,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),

        // E-Wallet & Payment Reference Verification Table
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBF8).withValues(alpha: .97),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFFD99A5B).withValues(alpha: .45),
                width: 1.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                // Top Queue Toolbar Header
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3E5D8),
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(21)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.maroon.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.fact_check_rounded,
                          size: 16,
                          color: AppColors.maroon,
                        ),
                      ),
                      const SizedBox(width: 9),
                      const Expanded(
                        child: Text(
                          'E-WALLET REFERENCE RECONCILIATION & VERIFICATION QUEUE (GCASH • MAYA • MARIBANK)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Sub-filter pills: All Digital | Pending | Verified
                      _SettlementQueueFilterPill(
                        label: 'All (${allOnlineTxns.length})',
                        selected: settlementFilter == 'All',
                        onTap: () => ref
                            .read(settlementVerificationFilterProvider.notifier)
                            .state = 'All',
                      ),
                      const SizedBox(width: 5),
                      _SettlementQueueFilterPill(
                        label: 'Pending (${pendingOnlineTxns.length})',
                        selected: settlementFilter == 'Pending',
                        activeColor: const Color(0xFFE65100),
                        onTap: () => ref
                            .read(settlementVerificationFilterProvider.notifier)
                            .state = 'Pending',
                      ),
                      const SizedBox(width: 5),
                      _SettlementQueueFilterPill(
                        label: 'Verified (${verifiedOnlineTxns.length})',
                        selected: settlementFilter == 'Verified',
                        activeColor: const Color(0xFF2E7D32),
                        onTap: () => ref
                            .read(settlementVerificationFilterProvider.notifier)
                            .state = 'Verified',
                      ),
                      if (pendingOnlineTxns.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _verifyAllPendingPayments(
                            context,
                            pendingOnlineTxns,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2E7D32),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.done_all_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Verify All (${pendingOnlineTxns.length})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE2CBB8)),

                // Explicit Column Headers for Pixel-Aligned Queue Rows
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  color: const Color(0xFFFAF3EC),
                  child: const Row(
                    children: [
                      Expanded(
                        flex: 28,
                        child: Text(
                          'OFFICIAL RECEIPT & CUSTOMER',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 24,
                        child: Text(
                          'CHANNEL & REFERENCE NO.',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 18,
                        child: Text(
                          'RECONCILIATION STATUS',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 13,
                        child: Text(
                          'NET SETTLED',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                      SizedBox(width: 14),
                      SizedBox(
                        width: 205,
                        child: Text(
                          'ACTIONS',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFEADBC9)),

                Expanded(
                  child: displayedOnlineTxns.isEmpty
                      ? _buildEmptyState(
                          'No digital e-wallet transactions match the current filter.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: displayedOnlineTxns.length,
                          separatorBuilder: (_, __) => const Divider(
                            height: 1,
                            color: Color(0xFFF0E4D8),
                          ),
                          itemBuilder: (context, index) {
                            final t = displayedOnlineTxns[index];
                            final methodColor =
                                _paymentAccentColor(t.payment.paymentMethod);

                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  // 1. Receipt No + Customer Name (Single-line with badge)
                                  Expanded(
                                    flex: 28,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.maroon
                                                    .withValues(alpha: .09),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                t.receiptNo,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w900,
                                                  color: AppColors.maroon,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Expanded(
                                              child: Text(
                                                t.customerName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF2B1912),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${_formatTxnDateTime(t.date)} • Cashier: ${t.cashierName}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.black54,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // 2. Channel Pill & Reference Number
                                  Expanded(
                                    flex: 24,
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: methodColor.withValues(
                                                alpha: .12),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _paymentIcon(
                                                    t.payment.paymentMethod),
                                                size: 12,
                                                color: methodColor,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                t.payment.paymentMethod
                                                    .displayName,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                  color: methodColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            t.payment.referenceNo,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.3,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // 3. Reconciliation Status Pill
                                  Expanded(
                                    flex: 18,
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: t.payment.verified
                                              ? const Color(0xFFE8F5E9)
                                              : const Color(0xFFFFF3E0),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: t.payment.verified
                                                ? const Color(0xFFA5D6A7)
                                                : const Color(0xFFFFCC80),
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                t.payment.verified
                                                    ? Icons.verified_rounded
                                                    : Icons
                                                        .pending_actions_rounded,
                                                size: 13.5,
                                                color: t.payment.verified
                                                    ? const Color(0xFF2E7D32)
                                                    : const Color(0xFFE65100),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                t.payment.verified
                                                    ? 'VERIFIED (${t.payment.verifiedBy ?? "Admin"})'
                                                    : 'PENDING VERIFICATION',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: t.payment.verified
                                                      ? const Color(0xFF2E7D32)
                                                      : const Color(0xFFE65100),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                  // 4. Net Settled Amount (Strictly Right-Aligned)
                                  Expanded(
                                    flex: 13,
                                    child: Text(
                                      formatPeso(t.netAmountCentavos),
                                      textAlign: TextAlign.right,
                                      style: GoogleFonts.leagueSpartan(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.maroon,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),

                                  // 5. Actions Column (Fixed 205px Width so Amounts Never Shift)
                                  SizedBox(
                                    width: 205,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          if (!t.payment.verified) ...[
                                            _TxnActionBtn(
                                              label: 'Verify Ref',
                                              icon: Icons.check_circle_rounded,
                                              bgColor: const Color(0xFF2E7D32),
                                              fgColor: Colors.white,
                                              onTap: () => _quickVerifyPayment(
                                                context,
                                                t,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          _TxnActionBtn(
                                            label: 'Edit Ref',
                                            icon: Icons.edit_note_rounded,
                                            bgColor: const Color(0xFFEDE7F6),
                                            fgColor: const Color(0xFF4527A0),
                                            onTap: () =>
                                                _openInspectAndVerifyDialog(
                                              context,
                                              t,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          _TxnActionBtn(
                                            label: 'Receipt',
                                            icon: Icons.receipt_rounded,
                                            bgColor: const Color(0xFFF3E5D8),
                                            fgColor: AppColors.maroon,
                                            onTap: () =>
                                                showReceiptDialog(context, t),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelSettlementCard(
    PaymentMethod method,
    List<PosTransaction> allTxns,
    int totalStoreNetCentavos,
  ) {
    final selectedPayment = ref.watch(transactionsPaymentFilterProvider);
    final isSelected = selectedPayment == method;
    final channelTxns = allTxns
        .where((t) =>
            t.payment.paymentMethod == method &&
            t.status != TransactionStatus.voided)
        .toList();
    final netCentavos =
        channelTxns.fold<int>(0, (sum, t) => sum + t.netAmountCentavos);
    final totalTendered = channelTxns.fold<int>(
        0, (sum, t) => sum + t.payment.amountPaidCentavos);
    final totalChange = channelTxns.fold<int>(
        0, (sum, t) => sum + t.payment.changeAmountCentavos);
    final unverified =
        channelTxns.where((t) => method.isOnline && !t.payment.verified).length;
    final color = _paymentAccentColor(method);
    final shareTenths = totalStoreNetCentavos <= 0
        ? 0
        : ((netCentavos * 1000) ~/ totalStoreNetCentavos).clamp(0, 1000);
    final sharePercentText =
        '${shareTenths ~/ 10}.${shareTenths % 10}% of sales';
    final receiptCountLabel =
        '${channelTxns.length} ${channelTxns.length == 1 ? "receipt" : "receipts"}';

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        ref.read(transactionsPaymentFilterProvider.notifier).state =
            isSelected ? null : method;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .97),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: .35),
            width: isSelected ? 2.2 : 1.4,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 7,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Single-line Header Row so all 4 cards align to identical baselines
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(_paymentIcon(method), color: color, size: 16),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${method.displayName.toUpperCase()} SETTLEMENT',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: color,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E5D8),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    receiptCountLabel,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Net Settled Value + Share Percentage Badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatPeso(netCentavos),
                      style: GoogleFonts.leagueSpartan(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: AppColors.maroon,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  sharePercentText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),

            // Revenue Share Progress Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: shareTenths / 1000.0,
                minHeight: 4,
                backgroundColor: color.withValues(alpha: .12),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 6),

            // Footer Reconciliation Status
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    method == PaymentMethod.cash
                        ? Icons.point_of_sale_rounded
                        : (unverified > 0
                            ? Icons.warning_amber_rounded
                            : Icons.verified_rounded),
                    size: 13,
                    color: method == PaymentMethod.cash
                        ? Colors.black54
                        : (unverified > 0
                            ? const Color(0xFFE65100)
                            : const Color(0xFF2E7D32)),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    method == PaymentMethod.cash
                        ? 'Tendered: ${formatPeso(totalTendered)} • Change: ${formatPeso(totalChange)}'
                        : (unverified > 0
                            ? '$unverified ref awaiting reconciliation'
                            : 'All ${channelTxns.length} ref verified'),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: method == PaymentMethod.cash
                          ? Colors.black54
                          : (unverified > 0
                              ? const Color(0xFFE65100)
                              : const Color(0xFF2E7D32)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuditTrailView(
    BuildContext context,
    List<TransactionAuditLog> logs,
    List<PosTransaction> allTxns,
    String query,
  ) {
    final selectedType = ref.watch(transactionsAuditTypeFilterProvider);
    final selectedCategory = ref.watch(transactionsAuditCategoryProvider);
    final filtered = logs.where((l) {
      if (selectedType != null && l.type != selectedType) return false;
      if (selectedType == null &&
          !_matchesAuditCategory(l.type, selectedCategory)) {
        return false;
      }
      if (query.isNotEmpty) {
        final matchReceipt = l.receiptNo.toLowerCase().contains(query);
        final matchTxnId = l.transactionId.toLowerCase().contains(query);
        final matchStaff = l.performedBy.toLowerCase().contains(query);
        final matchReason = l.reason.toLowerCase().contains(query);
        if (!matchReceipt && !matchTxnId && !matchStaff && !matchReason) {
          return false;
        }
      }
      return true;
    }).toList();

    final totalLoggedSalesCentavos = logs
        .where((l) => l.type == TransactionAuditType.saleRecorded)
        .fold<int>(0, (sum, l) => sum + l.amountImpactCentavos);
    final totalLoggedReversalsCentavos = logs
        .where((l) => l.type.isNegativeImpact)
        .fold<int>(0, (sum, l) => sum + l.amountImpactCentavos);
    final verifiedLogCount = logs
        .where((l) => l.type == TransactionAuditType.paymentVerified)
        .length;

    final emptyTitle = selectedType != null
        ? 'No "${selectedType.label}" Audit Events Recorded'
        : (query.isNotEmpty
            ? 'No Audit Events Match "$query"'
            : 'No Audit Events in This Category');
    final emptySubtitle = selectedType != null
        ? 'Whenever a ${selectedType.label.toLowerCase()} action occurs at the POS or Admin panel, its timestamp, staff attribution, and peso impact are permanently logged here.'
        : 'Try clearing the active search or category filter to view all recorded POS security and financial events.';

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8).withValues(alpha: .97),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFD99A5B).withValues(alpha: .45),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. Top Enterprise Audit Ledger Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF3E5D8),
              borderRadius: BorderRadius.vertical(top: Radius.circular(21)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.maroon.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.verified_user_rounded,
                    size: 16,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'SECURITY & FINANCIAL AUDIT LEDGER (IMMUTABLE POS TRAIL)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Summary Badges
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0xFFA5D6A7)),
                  ),
                  child: Text(
                    'Sales Logged: +${formatPeso(totalLoggedSalesCentavos)}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0xFFFFCC80)),
                  ),
                  child: Text(
                    'Reversals: -${formatPeso(totalLoggedReversalsCentavos)}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFE65100),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F2FD),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0xFF90CAF9)),
                  ),
                  child: Text(
                    'Verified Refs: $verifiedLogCount',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0057E7),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${filtered.length} of ${logs.length} Events',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brown,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2CBB8)),

          // 2. Explicit 6-Column Table Header Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: const Color(0xFFFAF3EC),
            child: const Row(
              children: [
                Expanded(
                  flex: 20,
                  child: Text(
                    'TIMESTAMP & AUDIT ID',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
                Expanded(
                  flex: 19,
                  child: Text(
                    'OFFICIAL RECEIPT & CHANNEL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
                Expanded(
                  flex: 19,
                  child: Text(
                    'AUDIT EVENT TYPE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
                Expanded(
                  flex: 18,
                  child: Text(
                    'STAFF & AUTHORIZATION',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
                Expanded(
                  flex: 26,
                  child: Text(
                    'AUDIT DETAILS & FIFO IMPACT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
                SizedBox(width: 12),
                SizedBox(
                  width: 165,
                  child: Text(
                    'PESO IMPACT & ACTION',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: Colors.black54,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFEADBC9)),

          // 3. Audit Log Rows or Structured Empty State Card
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(
                    emptyTitle,
                    subtitle: emptySubtitle,
                    onReset: _resetAllFilters,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF0E4D8)),
                    itemBuilder: (context, index) {
                      final log = filtered[index];
                      final isNeg = log.type.isNegativeImpact;
                      final badgeColor = _auditTypeColor(log.type);
                      final methodColor =
                          _paymentAccentColor(log.paymentMethod);
                      final linkedTxn = allTxns
                          .where((t) =>
                              t.transactionId == log.transactionId ||
                              t.receiptNo == log.receiptNo)
                          .firstOrNull;

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            // Col 1: Timestamp & Audit ID
                            Expanded(
                              flex: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _formatTxnDateTime(log.timestamp),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF2B1912),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF3E5D8),
                                          borderRadius:
                                              BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          log.auditId,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          log.transactionId,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black54,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Col 2: Official Receipt & Channel
                            Expanded(
                              flex: 19,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    log.receiptNo,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.maroon,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Icon(
                                        _paymentIcon(log.paymentMethod),
                                        size: 12,
                                        color: methodColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        log.paymentMethod.displayName,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: methodColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // Col 3: Audit Event Type Pill with Icon
                            Expanded(
                              flex: 19,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: .11),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: badgeColor.withValues(alpha: .35),
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _auditTypeIcon(log.type),
                                          size: 13,
                                          color: badgeColor,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          log.type.label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: badgeColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Col 4: Staff & Supervisor Authorization
                            Expanded(
                              flex: 18,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.person_outline_rounded,
                                        size: 13,
                                        color: Colors.black54,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          'By: ${log.performedBy}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF2B1912),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  if (log.authorizedBy != null)
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.verified_user_rounded,
                                          size: 12,
                                          color: Color(0xFF2E7D32),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            'Approved: ${log.authorizedBy}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF2E7D32),
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    const Text(
                                      'Standard POS Entry',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black45,
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            // Col 5: Audit Details & FIFO Impact
                            Expanded(
                              flex: 26,
                              child: Text(
                                log.reason.isEmpty
                                    ? 'Standard transaction event'
                                    : log.reason,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                  height: 1.25,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),

                            // Col 6: Peso Impact + 1-Tap Inspect Receipt Button
                            SizedBox(
                              width: 165,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '${isNeg ? "-" : "+"}${formatPeso(log.amountImpactCentavos)}',
                                        textAlign: TextAlign.right,
                                        style: GoogleFonts.leagueSpartan(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: isNeg
                                              ? const Color(0xFFC62828)
                                              : const Color(0xFF2E7D32),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (linkedTxn != null) ...[
                                    const SizedBox(width: 8),
                                    _TxnActionBtn(
                                      label: 'Receipt',
                                      icon: Icons.receipt_rounded,
                                      bgColor: const Color(0xFFF3E5D8),
                                      fgColor: AppColors.maroon,
                                      onTap: () => showReceiptDialog(
                                        context,
                                        linkedTxn,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    String message, {
    String? subtitle,
    VoidCallback? onReset,
  }) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE5D2C0), width: 1.4),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.maroon.withValues(alpha: .08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.manage_search_rounded,
                size: 28,
                color: AppColors.maroon,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.leagueSpartan(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.maroon,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle ??
                  'Adjust your active channel, status, or search filter to view matching POS records.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                backgroundColor: const Color(0xFFF3E5D8),
                foregroundColor: AppColors.maroon,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: onReset ?? _resetAllFilters,
              icon: const Icon(Icons.restart_alt_rounded, size: 16),
              label: const Text(
                'Show All Records',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Right-side live Receipt & Action Inspector Card for selected transaction.
class _TransactionInspectorCard extends StatelessWidget {
  const _TransactionInspectorCard({
    required this.transaction,
    required this.onPrintReceipt,
    required this.onQuickVerify,
    required this.onEditDetails,
    required this.onRefund,
    required this.onVoid,
  });

  final PosTransaction transaction;
  final VoidCallback onPrintReceipt;
  final VoidCallback onQuickVerify;
  final VoidCallback onEditDetails;
  final VoidCallback onRefund;
  final VoidCallback onVoid;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final isVoided = t.isVoided;
    final isRefunded = t.isRefunded;
    final methodColor = _paymentAccentColor(t.payment.paymentMethod);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8).withValues(alpha: .98),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFD99A5B).withValues(alpha: .55),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Inspector Header Banner
          Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            decoration: const BoxDecoration(
              color: AppColors.maroon,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: Color(0xFFE8963F),
                      size: 19,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        t.receiptNo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.leagueSpartan(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isVoided
                            ? const Color(0xFFFFEBEE)
                            : (isRefunded
                                ? const Color(0xFFFFF3E0)
                                : const Color(0xFFE8F5E9)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        t.status.code,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: isVoided
                              ? const Color(0xFFC62828)
                              : (isRefunded
                                  ? const Color(0xFFE65100)
                                  : const Color(0xFF1B5E20)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatTxnDateTime(t.date)} • ${t.fulfillmentType.label}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: .88),
                  ),
                ),
              ],
            ),
          ),

          // 2. Scrollable Receipt Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Customer & Cashier Card
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF3EC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5D2C0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.person_outline_rounded,
                              size: 16,
                              color: AppColors.maroon,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                t.customerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF2B1912),
                                ),
                              ),
                            ),
                            Text(
                              'Cashier: ${t.cashierName}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.brown,
                              ),
                            ),
                          ],
                        ),
                        if (t.notes.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            'Note: “${t.notes}”',
                            style: const TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Line Items & FIFO Batches Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'LINE ITEMS & FIFO BATCHES',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${t.totalUnits} total units',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Itemized Lines
                  for (final item in t.items)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFEAD8C8)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.maroon.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${item.quantity}×',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: AppColors.maroon,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item.productName} (${item.variantLabel})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF2B1912),
                                  ),
                                ),
                                Text(
                                  'SKU: ${item.productCode} • Batch: ${item.batchId}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formatPeso(item.lineTotalCentavos),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.maroon,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),

                  // Financial & Payment Summary Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2CBB8)),
                    ),
                    child: Column(
                      children: [
                        _InspectorKvRow(
                          'Subtotal',
                          formatPeso(t.subtotalCentavos),
                        ),
                        if (t.discountAmountCentavos > 0)
                          _InspectorKvRow(
                            'Discount (${t.discountValue}%)',
                            '-${formatPeso(t.discountAmountCentavos)}',
                            valueColor: const Color(0xFFE65100),
                          ),
                        if (isRefunded)
                          _InspectorKvRow(
                            'Refund Issued',
                            '-${formatPeso(t.refundedAmountCentavos)}',
                            valueColor: const Color(0xFFE65100),
                          ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Divider(height: 1),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'NET SETTLED',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: AppColors.maroon,
                              ),
                            ),
                            Text(
                              formatPeso(t.netAmountCentavos),
                              style: GoogleFonts.leagueSpartan(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: isVoided ? Colors.grey : AppColors.maroon,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _InspectorKvRow(
                          'Payment Channel',
                          '${t.payment.paymentMethod.displayName} (${t.payment.referenceNo})',
                          valueColor: methodColor,
                        ),
                        if (t.payment.paymentMethod == PaymentMethod.cash)
                          _InspectorKvRow(
                            'Cash Tendered / Change',
                            '${formatPeso(t.payment.amountPaidCentavos)} / ${formatPeso(t.payment.changeAmountCentavos)}',
                          ),
                        if (t.payment.paymentMethod.isOnline &&
                            !t.payment.verified &&
                            !isVoided) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                backgroundColor: const Color(0xFFE8F5E9),
                                foregroundColor: const Color(0xFF1B5E20),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: onQuickVerify,
                              icon: const Icon(
                                Icons.verified_rounded,
                                size: 15,
                              ),
                              label: const Text(
                                '1-Tap Verify E-Wallet Reference',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Audit Banner if Voided or Refunded
                  if (t.voidOrRefundReason != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isVoided
                            ? const Color(0xFFFFEBEE)
                            : const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SUPERVISOR AUDIT (${t.authorizedBy ?? "Admin"})',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: isVoided
                                  ? const Color(0xFFC62828)
                                  : const Color(0xFFE65100),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t.voidOrRefundReason!,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 3. Bottom Touch Action Bar
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: const BoxDecoration(
              color: Color(0xFFFAF3EC),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
              border: Border(top: BorderSide(color: Color(0xFFE2CBB8))),
            ),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      backgroundColor: AppColors.maroon,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onPrintReceipt,
                    icon: const Icon(Icons.print_rounded, size: 17),
                    label: const Text(
                      'View / Print Official Receipt',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _InspectorActionButton(
                        label: 'Edit / Ref',
                        icon: Icons.tune_rounded,
                        bgColor: const Color(0xFFEDE7F6),
                        fgColor: const Color(0xFF4527A0),
                        onTap: onEditDetails,
                      ),
                    ),
                    if (!isVoided) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: _InspectorActionButton(
                          label: 'Refund',
                          icon: Icons.currency_exchange_rounded,
                          bgColor: const Color(0xFFFFF3E0),
                          fgColor: const Color(0xFFE65100),
                          onTap: onRefund,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _InspectorActionButton(
                          label: 'Void',
                          icon: Icons.block_rounded,
                          bgColor: const Color(0xFFFFEBEE),
                          fgColor: const Color(0xFFC62828),
                          onTap: onVoid,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectorKvRow extends StatelessWidget {
  const _InspectorKvRow(this.label, this.value, {this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.black54,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: valueColor ?? Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectorActionButton extends StatelessWidget {
  const _InspectorActionButton({
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fgColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TxnTabPillButton extends StatelessWidget {
  const _TxnTabPillButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badgeCount,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.maroon : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (badgeCount != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFFE8963F)
                      : Colors.white.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TxnKpiCard extends StatelessWidget {
  const _TxnKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.isSelected,
    this.badgeText,
    this.onTap,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final String? badgeText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .97),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? accentColor
                : const Color(0xFFD99A5B).withValues(alpha: .4),
            width: isSelected ? 2.2 : 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ),
                      if (badgeText != null) ...[
                        const SizedBox(width: 5),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: .11),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badgeText!,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  color: accentColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: GoogleFonts.leagueSpartan(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF2B1912),
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettlementQueueFilterPill extends StatelessWidget {
  const _SettlementQueueFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.activeColor = AppColors.maroon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.white.withValues(alpha: .85),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? activeColor
                : const Color(0xFFD99A5B).withValues(alpha: .4),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.maroon,
          ),
        ),
      ),
    );
  }
}

class _TxnFilterChip extends StatelessWidget {
  const _TxnFilterChip({
    required this.label,
    required this.count,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9.5),
        decoration: BoxDecoration(
          color:
              selected ? AppColors.maroon : Colors.white.withValues(alpha: .95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFFE8963F)
                : Colors.brown.withValues(alpha: .22),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? Colors.white : AppColors.maroon,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : const Color(0xFF2B1912),
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: .22)
                    : const Color(0xFFF3E5D8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.maroon,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TxnActionBtn extends StatelessWidget {
  const _TxnActionBtn({
    required this.label,
    required this.icon,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: fgColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoidTxnResult {
  const _VoidTxnResult({
    required this.reason,
    required this.authorizedBy,
  });
  final String reason;
  final String authorizedBy;
}

class _VoidTransactionDialog extends ConsumerStatefulWidget {
  const _VoidTransactionDialog({required this.transaction});
  final PosTransaction transaction;

  @override
  ConsumerState<_VoidTransactionDialog> createState() =>
      _VoidTransactionDialogState();
}

class _VoidTransactionDialogState
    extends ConsumerState<_VoidTransactionDialog> {
  static const _reasons = [
    'Customer cancelled order before release',
    'Cashier key-in / variant selection error',
    'Payment method switch requested by customer',
    'Duplicate receipt entry',
  ];

  String _selectedReason = _reasons.first;
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  void _confirmVoid() {
    final user = ref.read(authControllerProvider).valueOrNull;
    final staffName = user?.displayName ?? 'Admin';
    final reasonText = _notesCtrl.text.trim().isEmpty
        ? _selectedReason
        : '$_selectedReason (${_notesCtrl.text.trim()})';

    final ok = ref.read(transactionsProvider.notifier).voidTransaction(
          widget.transaction.transactionId,
          reason: reasonText,
          authorizedBy: staffName,
        );
    if (!ok) return;

    // Restore each item back to its FIFO batch and product/variant stock
    for (final item in widget.transaction.items) {
      final prodBefore = ref
          .read(productsProvider)
          .where((p) => p.id == item.productId)
          .firstOrNull;
      final prevStock = prodBefore?.stock ?? 0;

      ref.read(productsProvider.notifier).restoreStock(
            item.productId,
            item.quantity,
            batchId: item.batchId,
            variantLabel: item.variantLabel,
          );

      if (prodBefore != null) {
        ref.read(stockMovementsProvider.notifier).recordMovement(
              product: prodBefore,
              variantLabel: item.variantLabel,
              batchId: item.batchId,
              type: StockMovementType.auditSurplus,
              qtyDelta: item.quantity,
              previousStock: prevStock,
              newStock: prevStock + item.quantity,
              performedBy: staffName,
              notes: 'Voided ${widget.transaction.receiptNo}: $reasonText',
            );
      }
    }

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: widget.transaction.transactionId,
          receiptNo: widget.transaction.receiptNo,
          type: TransactionAuditType.transactionVoided,
          amountImpactCentavos: widget.transaction.totalAmountCentavos,
          paymentMethod: widget.transaction.payment.paymentMethod,
          performedBy: staffName,
          authorizedBy: staffName,
          reason:
              '$reasonText • Restored ${widget.transaction.totalUnits} units to FIFO stock',
        );

    Navigator.pop(
      context,
      _VoidTxnResult(reason: reasonText, authorizedBy: staffName),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.block_rounded,
                      color: Color(0xFFC62828),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Void Official Receipt',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          '${t.receiptNo} • ${t.customerName} • ${formatPeso(t.totalAmountCentavos)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2CBB8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FIFO BATCH INVENTORY RESTORATION PREVIEW',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.maroon,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final item in t.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '• +${item.quantity} ${item.productName} (${item.variantLabel}) → Batch ${item.batchId}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Select Void Reason',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in _reasons)
                    ChoiceChip(
                      label: Text(
                        r,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _selectedReason == r
                              ? Colors.white
                              : Colors.black87,
                        ),
                      ),
                      selected: _selectedReason == r,
                      selectedColor: AppColors.maroon,
                      backgroundColor: Colors.white,
                      onSelected: (_) => setState(() => _selectedReason = r),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  labelText: 'Additional Audit Notes (Optional)',
                  isDense: true,
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: const Color(0xFFC62828),
                      ),
                      onPressed: _confirmVoid,
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Confirm Void'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RefundTxnResult {
  const _RefundTxnResult({
    required this.refundCentavos,
    required this.restocked,
    required this.reason,
    required this.authorizedBy,
  });
  final int refundCentavos;
  final bool restocked;
  final String reason;
  final String authorizedBy;
}

class _RefundTransactionDialog extends ConsumerStatefulWidget {
  const _RefundTransactionDialog({required this.transaction});
  final PosTransaction transaction;

  @override
  ConsumerState<_RefundTransactionDialog> createState() =>
      _RefundTransactionDialogState();
}

class _RefundTransactionDialogState
    extends ConsumerState<_RefundTransactionDialog> {
  bool _isFullRefund = true;
  bool _restockItems = true;
  late final TextEditingController _amountCtrl;
  final _reasonCtrl = TextEditingController(
    text: 'Customer return / item exchange',
  );
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: (widget.transaction.totalAmountCentavos / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _confirmRefund() {
    final maxCentavos = widget.transaction.totalAmountCentavos;
    final targetCentavos = _isFullRefund
        ? maxCentavos
        : (parsePesoToCentavos(_amountCtrl.text) ?? 0);

    if (targetCentavos <= 0 || targetCentavos > maxCentavos) {
      setState(() {
        _errorText =
            'Enter a valid refund amount between ₱0.01 and ${formatPeso(maxCentavos)}.';
      });
      return;
    }

    final user = ref.read(authControllerProvider).valueOrNull;
    final staffName = user?.displayName ?? 'Admin';
    final reasonText = _reasonCtrl.text.trim().isEmpty
        ? 'Customer return / refund'
        : _reasonCtrl.text.trim();

    final ok = ref.read(transactionsProvider.notifier).refundTransaction(
          widget.transaction.transactionId,
          refundAmountCentavos: targetCentavos,
          reason: reasonText,
          authorizedBy: staffName,
          restockItems: _restockItems,
        );
    if (!ok) return;

    if (_restockItems && _isFullRefund) {
      for (final item in widget.transaction.items) {
        final prodBefore = ref
            .read(productsProvider)
            .where((p) => p.id == item.productId)
            .firstOrNull;
        final prevStock = prodBefore?.stock ?? 0;

        ref.read(productsProvider.notifier).restoreStock(
              item.productId,
              item.quantity,
              batchId: item.batchId,
              variantLabel: item.variantLabel,
            );

        if (prodBefore != null) {
          ref.read(stockMovementsProvider.notifier).recordMovement(
                product: prodBefore,
                variantLabel: item.variantLabel,
                batchId: item.batchId,
                type: StockMovementType.auditSurplus,
                qtyDelta: item.quantity,
                previousStock: prevStock,
                newStock: prevStock + item.quantity,
                performedBy: staffName,
                notes:
                    'Returned on ${widget.transaction.receiptNo} (Restocked): $reasonText',
              );
        }
      }
    }

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: widget.transaction.transactionId,
          receiptNo: widget.transaction.receiptNo,
          type: targetCentavos >= maxCentavos
              ? TransactionAuditType.fullRefund
              : TransactionAuditType.partialRefund,
          amountImpactCentavos: targetCentavos,
          paymentMethod: widget.transaction.payment.paymentMethod,
          performedBy: staffName,
          authorizedBy: staffName,
          reason:
              '$reasonText (${_restockItems ? "Restocked to FIFO" : "Spoilage / No Restock"})',
        );

    Navigator.pop(
      context,
      _RefundTxnResult(
        refundCentavos: targetCentavos,
        restocked: _restockItems,
        reason: reasonText,
        authorizedBy: staffName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 490),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.currency_exchange_rounded,
                      color: Color(0xFFE65100),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Issue Customer Refund / Return',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          '${t.receiptNo} • Settled: ${formatPeso(t.totalAmountCentavos)} (${t.payment.paymentMethod.displayName})',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: Text(
                        'Full Refund (${formatPeso(t.totalAmountCentavos)})',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _isFullRefund ? Colors.white : Colors.black87,
                        ),
                      ),
                      selected: _isFullRefund,
                      selectedColor: AppColors.maroon,
                      onSelected: (_) => setState(() {
                        _isFullRefund = true;
                        _amountCtrl.text =
                            (t.totalAmountCentavos / 100).toStringAsFixed(2);
                        _errorText = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: Text(
                        'Partial / Item Return',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: !_isFullRefund ? Colors.white : Colors.black87,
                        ),
                      ),
                      selected: !_isFullRefund,
                      selectedColor: AppColors.maroon,
                      onSelected: (_) => setState(() {
                        _isFullRefund = false;
                        _errorText = null;
                      }),
                    ),
                  ),
                ],
              ),
              if (!_isFullRefund) ...[
                const SizedBox(height: 10),
                const Text(
                  'Quick Select Item to Refund:',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final item in t.items)
                      ActionChip(
                        backgroundColor: Colors.white,
                        label: Text(
                          '1× ${item.productName} (${formatPeso(item.unitPriceCentavos)})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            _errorText = null;
                            _amountCtrl.text = (item.unitPriceCentavos / 100)
                                .toStringAsFixed(2);
                            _reasonCtrl.text =
                                'Returned 1× ${item.productName} (${item.variantLabel})';
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Refund Amount (PHP)',
                    prefixText: '₱ ',
                    errorText: _errorText,
                    isDense: true,
                    fillColor: Colors.white,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                title: const Text(
                  'Restore Returned Items to Active FIFO Stock',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  _restockItems
                      ? 'Sealed / fresh items will be added back to batch inventory'
                      : 'Opened / damaged items will be written off as spoilage',
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
                value: _restockItems,
                activeThumbColor: const Color(0xFF2E7D32),
                onChanged: (v) => setState(() => _restockItems = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Return / Refund Reason',
                  isDense: true,
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: const Color(0xFFE65100),
                      ),
                      onPressed: _confirmRefund,
                      icon: const Icon(
                        Icons.currency_exchange_rounded,
                        size: 18,
                      ),
                      label: const Text('Issue Refund'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VerifyPaymentResult {
  const _VerifyPaymentResult({
    required this.customerName,
    required this.referenceNo,
    required this.notes,
    required this.paymentVerified,
  });

  final String customerName;
  final String referenceNo;
  final String notes;
  final bool paymentVerified;
}

class _TransactionDetailsAndVerifyDialog extends ConsumerStatefulWidget {
  const _TransactionDetailsAndVerifyDialog({required this.transaction});
  final PosTransaction transaction;

  @override
  ConsumerState<_TransactionDetailsAndVerifyDialog> createState() =>
      _TransactionDetailsAndVerifyDialogState();
}

class _TransactionDetailsAndVerifyDialogState
    extends ConsumerState<_TransactionDetailsAndVerifyDialog> {
  late final TextEditingController _customerCtrl;
  late final TextEditingController _refCtrl;
  late final TextEditingController _notesCtrl;
  late bool _verified;

  @override
  void initState() {
    super.initState();
    _customerCtrl =
        TextEditingController(text: widget.transaction.customerName);
    _refCtrl =
        TextEditingController(text: widget.transaction.payment.referenceNo);
    _notesCtrl = TextEditingController(text: widget.transaction.notes);
    _verified = widget.transaction.payment.verified;
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _saveChanges() {
    final user = ref.read(authControllerProvider).valueOrNull;
    final staffName = user?.displayName ?? 'Admin';
    final t = widget.transaction;

    ref.read(transactionsProvider.notifier).updateTransactionNotes(
          t.transactionId,
          customerName: _customerCtrl.text,
          notes: _notesCtrl.text,
        );

    ref.read(transactionsProvider.notifier).verifyOrUpdatePaymentRef(
          t.transactionId,
          newReferenceNo: _refCtrl.text,
          verified: _verified,
          verifiedBy: staffName,
        );

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: t.transactionId,
          receiptNo: t.receiptNo,
          type: _verified && t.payment.paymentMethod.isOnline
              ? TransactionAuditType.paymentVerified
              : TransactionAuditType.notesUpdated,
          amountImpactCentavos: t.netAmountCentavos,
          paymentMethod: t.payment.paymentMethod,
          performedBy: staffName,
          authorizedBy: staffName,
          reason:
              'Updated Ref: ${_refCtrl.text.trim().toUpperCase()} • Customer: ${_customerCtrl.text.trim()}',
        );

    Navigator.pop(
      context,
      _VerifyPaymentResult(
        customerName: _customerCtrl.text.trim().isEmpty
            ? 'Walk-in Customer'
            : _customerCtrl.text.trim(),
        referenceNo: _refCtrl.text.trim().toUpperCase(),
        notes: _notesCtrl.text.trim(),
        paymentVerified: _verified,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: Color(0xFF0057E7),
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Inspect Receipt & Verify Payment',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          '${t.receiptNo} • ${t.payment.paymentMethod.displayName} • ${formatPeso(t.netAmountCentavos)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _refCtrl,
                decoration: InputDecoration(
                  labelText:
                      '${t.payment.paymentMethod.displayName} Reference Number',
                  isDense: true,
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (t.payment.paymentMethod.isOnline)
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  tileColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  title: const Text(
                    'Mark E-Wallet Reference as Reconciled / Verified',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                  subtitle: const Text(
                    'Confirms payment landed in store merchant wallet',
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  value: _verified,
                  activeThumbColor: const Color(0xFF2E7D32),
                  onChanged: (v) => setState(() => _verified = v),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _customerCtrl,
                decoration: InputDecoration(
                  labelText: 'Customer Name',
                  isDense: true,
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  labelText: 'Order / Receipt Notes',
                  isDense: true,
                  fillColor: Colors.white,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: AppColors.maroon,
                      ),
                      onPressed: _saveChanges,
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: const Text('Save & Verify'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
