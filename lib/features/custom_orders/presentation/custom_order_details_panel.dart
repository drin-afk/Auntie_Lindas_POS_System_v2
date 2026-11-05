import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../cashier/presentation/receipt_dialog.dart';
import '../domain/custom_order.dart';
import 'custom_orders_page.dart' show CustomOrderStatusDropdown;
import 'custom_orders_providers.dart';
import 'new_custom_order_dialog.dart';

String formatDate(DateTime d) =>
    '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}/${d.year}';

String formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// Ensures a [PosTransaction] & Official Receipt exists for [order], links it to
/// the custom order, and opens the Official Receipt dialog.
Future<PosTransaction> openOrGenerateCustomOrderReceipt(
  BuildContext context,
  WidgetRef ref,
  CustomOrder order,
) async {
  final txnCtrl = ref.read(transactionsProvider.notifier);
  var txn = txnCtrl.findTransactionForCustomOrder(order);
  final expectedAmount = order.status == CustomOrderStatus.pickedUp
      ? order.totalCentavos
      : (order.depositCentavos > 0
          ? order.depositCentavos
          : order.totalCentavos);

  if (txn == null || txn.totalAmountCentavos != expectedAmount) {
    final user = ref.read(authControllerProvider).valueOrNull;
    final cashierName = (user == null || user.displayName.isEmpty)
        ? order.cashierName
        : user.displayName;
    final effectiveOrder = order.status == CustomOrderStatus.pickedUp
        ? order.copyWith(depositCentavos: order.totalCentavos)
        : order;

    txn = txnCtrl.recordCustomOrderTransaction(
      order: effectiveOrder,
      userId: user?.id ?? order.userId,
      cashierName: cashierName,
    );

    final updatedOrder = effectiveOrder.copyWith(
      transactionId: txn.transactionId,
      receiptNo: txn.receiptNo,
    );
    ref.read(customOrdersProvider.notifier).update(updatedOrder);

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: txn.transactionId,
          receiptNo: txn.receiptNo,
          type: TransactionAuditType.saleRecorded,
          amountImpactCentavos: txn.totalAmountCentavos,
          paymentMethod: txn.payment.paymentMethod,
          performedBy: cashierName,
          reason:
              'Custom Order #${order.id.toUpperCase()} (${order.customerName}) • ${txn.items.first.variantLabel}',
          timestamp: txn.date,
        );
  }

  if (context.mounted) {
    await showReceiptDialog(context, txn);
  }
  return txn;
}

/// Updates [order]'s status and automatically records the sale transaction &
/// receipt when marked as [CustomOrderStatus.pickedUp] (or updates existing).
void handleCustomOrderStatusChange(
  BuildContext context,
  WidgetRef ref,
  CustomOrder order,
  CustomOrderStatus newStatus,
) {
  final user = ref.read(authControllerProvider).valueOrNull;
  final cashierName = (user == null || user.displayName.isEmpty)
      ? order.cashierName
      : user.displayName;

  final updatedDeposit = newStatus == CustomOrderStatus.pickedUp
      ? order.totalCentavos
      : order.depositCentavos;
  final candidateOrder = order.copyWith(
    status: newStatus,
    depositCentavos: updatedDeposit,
  );

  PosTransaction? recordedTxn;
  if (newStatus == CustomOrderStatus.pickedUp || updatedDeposit > 0) {
    recordedTxn =
        ref.read(transactionsProvider.notifier).recordCustomOrderTransaction(
              order: candidateOrder,
              userId: user?.id ?? order.userId,
              cashierName: cashierName,
              timestamp: DateTime.now(),
            );
    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: recordedTxn.transactionId,
          receiptNo: recordedTxn.receiptNo,
          type: TransactionAuditType.saleRecorded,
          amountImpactCentavos: recordedTxn.totalAmountCentavos,
          paymentMethod: recordedTxn.payment.paymentMethod,
          performedBy: cashierName,
          reason:
              'Custom Order #${order.id.toUpperCase()} status -> ${newStatus.name} (${formatPeso(recordedTxn.totalAmountCentavos)})',
        );
  }

  ref.read(customOrdersProvider.notifier).setStatus(
        order.id,
        newStatus,
        transactionId: recordedTxn?.transactionId ?? order.transactionId,
        receiptNo: recordedTxn?.receiptNo ?? order.receiptNo,
        depositCentavos: updatedDeposit,
      );

  if (recordedTxn != null && context.mounted) {
    final txnToView = recordedTxn;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            newStatus == CustomOrderStatus.pickedUp
                ? 'Sale recorded (${formatPeso(txnToView.totalAmountCentavos)}) • Receipt ${txnToView.receiptNo}'
                : 'Order updated • Receipt ${txnToView.receiptNo}',
          ),
          action: SnackBarAction(
            label: 'View Receipt',
            onPressed: () {
              showReceiptDialog(context, txnToView);
            },
          ),
          duration: const Duration(seconds: 4),
        ),
      );
  }
}

/// Opens a settlement modal for collecting the remaining balance (or full payment)
/// of a Custom Order and immediately issues its Official Receipt.
Future<PosTransaction?> showCustomOrderSettlementDialog(
  BuildContext context,
  WidgetRef ref,
  CustomOrder order,
) {
  return showDialog<PosTransaction>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CustomOrderSettlementDialog(order: order),
  );
}

class _CustomOrderSettlementDialog extends ConsumerStatefulWidget {
  const _CustomOrderSettlementDialog({required this.order});
  final CustomOrder order;

  @override
  ConsumerState<_CustomOrderSettlementDialog> createState() =>
      _CustomOrderSettlementDialogState();
}

class _CustomOrderSettlementDialogState
    extends ConsumerState<_CustomOrderSettlementDialog> {
  late PaymentMethod _method;
  late final TextEditingController _tenderedCtrl;
  late final TextEditingController _refCtrl;
  late CustomOrderStatus _targetStatus;
  String? _errorText;

  int get _amountDueCentavos => widget.order.balanceCentavos > 0
      ? widget.order.balanceCentavos
      : widget.order.totalCentavos;

  @override
  void initState() {
    super.initState();
    _method = widget.order.paymentMethod;
    _tenderedCtrl = TextEditingController(
      text: (_amountDueCentavos / 100).toStringAsFixed(2),
    );
    _refCtrl = TextEditingController(text: widget.order.paymentReferenceNo);
    _targetStatus = CustomOrderStatus.pickedUp;
  }

  @override
  void dispose() {
    _tenderedCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  void _completeSettlement() {
    final tendered = parsePesoToCentavos(_tenderedCtrl.text) ?? 0;
    final String resolvedRef;

    if (_method == PaymentMethod.cash) {
      if (tendered < _amountDueCentavos) {
        setState(() {
          _errorText =
              'Cash tendered must be at least ${formatPeso(_amountDueCentavos)}.';
        });
        return;
      }
      resolvedRef = 'CASH-TENDER';
    } else {
      final rawRef = _refCtrl.text.trim();
      if (rawRef.length < 4) {
        setState(() {
          _errorText =
              'Enter a valid ${_method.displayName} reference number.';
        });
        return;
      }
      resolvedRef = rawRef.toUpperCase();
    }

    final user = ref.read(authControllerProvider).valueOrNull;
    final cashierName = (user == null || user.displayName.isEmpty)
        ? widget.order.cashierName
        : user.displayName;
    final change =
        _method == PaymentMethod.cash ? (tendered - _amountDueCentavos) : 0;
    final totalTenderedForOrder = widget.order.totalCentavos + change;

    final settledOrder = widget.order.copyWith(
      depositCentavos: widget.order.totalCentavos,
      status: _targetStatus,
      paymentMethod: _method,
      paymentReferenceNo: resolvedRef,
    );

    final txn =
        ref.read(transactionsProvider.notifier).recordCustomOrderTransaction(
              order: settledOrder,
              paymentMethod: _method,
              amountTenderedCentavos: totalTenderedForOrder,
              referenceNo: resolvedRef,
              userId: user?.id ?? widget.order.userId,
              cashierName: cashierName,
              timestamp: DateTime.now(),
            );

    final finalOrder = settledOrder.copyWith(
      transactionId: txn.transactionId,
      receiptNo: txn.receiptNo,
    );
    ref.read(customOrdersProvider.notifier).update(finalOrder);

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: txn.transactionId,
          receiptNo: txn.receiptNo,
          type: TransactionAuditType.saleRecorded,
          amountImpactCentavos: txn.totalAmountCentavos,
          paymentMethod: _method,
          performedBy: cashierName,
          reason:
              'Custom Order #${widget.order.id.toUpperCase()} settled in full (${formatPeso(txn.totalAmountCentavos)}) via ${_method.displayName}',
          timestamp: txn.date,
        );

    Navigator.pop(context, txn);
  }

  @override
  Widget build(BuildContext context) {
    final due = _amountDueCentavos;
    final parsedCash = parsePesoToCentavos(_tenderedCtrl.text) ?? 0;
    final change = _method == PaymentMethod.cash && parsedCash > due
        ? parsedCash - due
        : 0;

    return Dialog(
      backgroundColor: const Color(0xFFF6EFEA),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.point_of_sale_rounded,
                    color: AppColors.maroon,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Settle Custom Order & Issue Receipt',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: AppColors.maroon,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.order.customerName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.maroon,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.order.details,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black87,
                      ),
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Contract Total:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          formatPeso(widget.order.totalCentavos),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Deposit Paid:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          formatPeso(widget.order.depositCentavos),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.order.balanceCentavos > 0
                              ? 'Balance Due Now:'
                              : 'Total Settled Amount:',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          formatPeso(due),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.maroon,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Payment Channel',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in PaymentMethod.values)
                    ChoiceChip(
                      label: Text(m.displayName),
                      selected: _method == m,
                      selectedColor: AppColors.maroon,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _method == m ? Colors.white : AppColors.maroon,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _method = m;
                          _errorText = null;
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_method == PaymentMethod.cash) ...[
                TextField(
                  controller: _tenderedCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() => _errorText = null),
                  decoration: InputDecoration(
                    labelText: 'Cash Tendered (₱)',
                    prefixText: '₱ ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Change Due:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.black54,
                      ),
                    ),
                    Text(
                      formatPeso(change),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF2E7D32),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                TextField(
                  controller: _refCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setState(() => _errorText = null),
                  decoration: InputDecoration(
                    labelText: '${_method.displayName} Reference No.',
                    hintText: 'e.g. ${_method.refPrefix}-12345678',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    'Update Status:',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(width: 12),
                  CustomOrderStatusDropdown(
                    status: _targetStatus,
                    onChanged: (s) => setState(() => _targetStatus = s),
                  ),
                ],
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB3261E),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: const Color(0xFF2E7D32),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _completeSettlement,
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      label: const Text(
                        'Record Sale & Receipt',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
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

class CustomOrderDetailsPanel extends ConsumerWidget {
  const CustomOrderDetailsPanel({
    super.key,
    required this.order,
    this.width = 380,
    this.onClose,
  });

  final CustomOrder order;
  final double width;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const label = TextStyle(
      fontWeight: FontWeight.w800,
      color: AppColors.maroon,
      fontSize: 15,
    );
    const value = TextStyle(color: AppColors.maroon, fontSize: 15);
    final paidRatio = order.totalCentavos > 0
        ? (order.depositCentavos / order.totalCentavos).clamp(0.0, 1.0)
        : 0.0;
    final linkedTxn = ref
        .watch(transactionsProvider)
        .where(
          (t) =>
              (order.transactionId != null &&
                  t.transactionId == order.transactionId) ||
              t.linkedCustomOrderId == order.id,
        )
        .firstOrNull;
    final receiptLabel = linkedTxn?.receiptNo ?? order.receiptNo;

    return Container(
      width: width,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.customerName,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(
                    onClose != null
                        ? Icons.close_rounded
                        : Icons.chevron_left,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    if (onClose != null) {
                      onClose!();
                    } else {
                      ref
                          .read(selectedCustomOrderIdProvider.notifier)
                          .state = null;
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6EFEA),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.brown.withValues(alpha: .35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.badge_outlined,
                        size: 16,
                        color: AppColors.maroon,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Placed by: ${order.cashierName} (${order.cashierCode})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (receiptLabel != null && receiptLabel.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF2E7D32).withValues(alpha: .35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.receipt_long_rounded,
                          size: 15,
                          color: Color(0xFF2E7D32),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          receiptLabel,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF2E7D32),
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
                const Text('Status:', style: label),
                const SizedBox(width: 12),
                CustomOrderStatusDropdown(
                  status: order.status,
                  onChanged: (newStatus) {
                    HapticFeedback.selectionClick();
                    handleCustomOrderStatusChange(
                      context,
                      ref,
                      order,
                      newStatus,
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Order Details:', style: label),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 100),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF6F2),
                border:
                    Border.all(color: AppColors.maroon.withValues(alpha: .5)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(order.details, style: value),
            ),
            const SizedBox(height: 14),
            _Pair('Contact No.:', order.contactNo),
            _Pair(
              'Pickup Date and Time:',
              '${formatDate(order.pickup)}\n${formatTime(order.pickup)}',
            ),
            _Pair(
              'Payment Method:',
              order.paymentReferenceNo.isNotEmpty
                  ? '${order.paymentMethod.displayName} (${order.paymentReferenceNo})'
                  : order.paymentMethod.displayName,
            ),
            const Divider(height: 20),
            _Pair('Total:', formatPeso(order.totalCentavos)),
            _Pair('Deposit / Paid:', formatPeso(order.depositCentavos)),
            _Pair('Balance:', formatPeso(order.balanceCentavos)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: paidRatio,
                minHeight: 7,
                backgroundColor: const Color(0xFFEAD8C8),
                color: order.balanceCentavos <= 0
                    ? const Color(0xFF2E7D32)
                    : AppColors.orange,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              order.balanceCentavos <= 0
                  ? 'Fully Paid (100%) • Tracked in POS Sales'
                  : 'Deposit Paid: ${(paidRatio * 100).round()}% • Balance Due: ${formatPeso(order.balanceCentavos)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 16),
            if (order.balanceCentavos > 0) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 46),
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    final settledTxn = await showCustomOrderSettlementDialog(
                      context,
                      ref,
                      order,
                    );
                    if (settledTxn != null && context.mounted) {
                      await showReceiptDialog(context, settledTxn);
                    }
                  },
                  label: Text(
                    'Settle Balance (${formatPeso(order.balanceCentavos)}) & Receipt',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                  foregroundColor: AppColors.maroon,
                  side: const BorderSide(color: AppColors.maroon, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                icon: const Icon(Icons.receipt_long_rounded, size: 18),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  openOrGenerateCustomOrderReceipt(context, ref, order);
                },
                label: Text(
                  receiptLabel != null
                      ? 'View / Print Receipt ($receiptLabel)'
                      : 'Generate & View Official Receipt',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  final result = await showDialog<bool>(
                    context: context,
                    builder: (_) => NewCustomOrderDialog(existingOrder: order),
                  );
                  if (!context.mounted) return;
                  if (result == true) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Custom order updated.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  } else if (result == false) {
                    if (onClose != null) onClose!();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Custom order deleted.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
                label: const Text('Edit Order'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair(this.k, this.v);
  final String k, v;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$k ',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.maroon,
                fontSize: 15,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                v,
                style: const TextStyle(color: AppColors.maroon, fontSize: 15),
              ),
            ),
          ],
        ),
      );
}
