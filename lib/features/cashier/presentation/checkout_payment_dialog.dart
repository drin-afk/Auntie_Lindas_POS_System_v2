import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../custom_orders/domain/custom_order.dart';
import '../../custom_orders/presentation/custom_orders_providers.dart';
import '../../menu/presentation/menu_providers.dart';

Future<PosTransaction?> showCheckoutPaymentDialog(BuildContext context) {
  return showDialog<PosTransaction>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _CheckoutPaymentDialog(),
  );
}

class _CheckoutPaymentDialog extends ConsumerStatefulWidget {
  const _CheckoutPaymentDialog();

  @override
  ConsumerState<_CheckoutPaymentDialog> createState() =>
      _CheckoutPaymentDialogState();
}

class _CheckoutPaymentDialogState
    extends ConsumerState<_CheckoutPaymentDialog> {
  /// Maximum allowed cash tendered: ₱1,000,000.00 (100,000,000 centavos).
  static const int _maxCashCentavos = 100000000;

  late PaymentMethod _method;
  late final TextEditingController _cashInputCtrl;
  late final TextEditingController _refNoCtrl;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final cart = ref.read(cartProvider);
    _method = cart.payment;
    final initialCentavos = cart.tenderedCentavos >= cart.total
        ? cart.tenderedCentavos
        : cart.total;
    _cashInputCtrl = TextEditingController(
      text: (initialCentavos / 100).toStringAsFixed(2),
    );
    _refNoCtrl = TextEditingController(text: cart.referenceNo);
  }

  @override
  void dispose() {
    _cashInputCtrl.dispose();
    _refNoCtrl.dispose();
    super.dispose();
  }

  void _selectOnlineMethod(PaymentMethod m) {
    HapticFeedback.selectionClick();
    setState(() {
      _method = m;
      _errorText = null;
    });
  }

  int get _parsedCashCentavos => parsePesoToCentavos(_cashInputCtrl.text) ?? 0;

  void _setCashCentavos(int centavos) {
    HapticFeedback.selectionClick();
    final clamped = centavos.clamp(0, _maxCashCentavos);
    setState(() {
      _errorText = null;
      _cashInputCtrl.text = (clamped / 100).toStringAsFixed(2);
    });
  }

  void _appendKey(String key) {
    HapticFeedback.lightImpact();
    var current = _cashInputCtrl.text.trim();
    if (key == 'CLR') {
      setState(() {
        _errorText = null;
        _cashInputCtrl.text = '';
      });
      return;
    }
    if (key == 'BS') {
      if (current.isNotEmpty) {
        setState(() {
          _errorText = null;
          _cashInputCtrl.text = current.substring(0, current.length - 1);
        });
      }
      return;
    }
    if (key == '.' && current.contains('.')) return;
    if (current == '0.00' || current == '0') {
      current = key == '.' ? '0.' : key;
    } else {
      final dotIdx = current.indexOf('.');
      if (dotIdx != -1 && current.length - dotIdx > 2) return;
      current = '$current$key';
    }

    final candidateCentavos = parsePesoToCentavos(current) ?? 0;
    if (candidateCentavos > _maxCashCentavos) {
      setState(() {
        _errorText = 'Maximum cash tendered limit is ₱1,000,000.00.';
      });
      return;
    }

    setState(() {
      _errorText = null;
      _cashInputCtrl.text = current;
    });
  }

  void _completeCheckout() {
    if (_submitting) return;
    final cart = ref.read(cartProvider);
    if (cart.items.isEmpty) return;

    final total = cart.total;
    final int amountPaid;
    final String refNo;

    if (_method == PaymentMethod.cash) {
      amountPaid = _parsedCashCentavos;
      if (amountPaid > _maxCashCentavos) {
        setState(() {
          _errorText = 'Maximum cash tendered limit is ₱1,000,000.00.';
        });
        return;
      }
      if (amountPaid < total) {
        setState(() {
          _errorText =
              'Insufficient cash received. Need at least ${formatPeso(total)}.';
        });
        return;
      }
      refNo = 'CASH-TENDER';
    } else {
      final rawRef = _refNoCtrl.text.trim();
      if (rawRef.length < 6) {
        setState(() {
          _errorText =
              'Enter a valid ${_method.displayName} reference number (at least 6 characters).';
        });
        return;
      }
      amountPaid = total;
      refNo = rawRef.toUpperCase();
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    final user = ref.read(authControllerProvider).valueOrNull;
    final userId = user?.id ?? 'u-cashier-1';
    final cashierName = (user == null || user.displayName.isEmpty)
        ? 'Claire'
        : user.displayName;

    // 1. Deduct stock from products and their FIFO/FEFO batches (`batches` table in ERD)
    final productsCtrl = ref.read(productsProvider.notifier);
    for (final item in cart.items) {
      productsCtrl.deductStock(
        item.product.id,
        item.qty,
        preferredBatchId: item.resolvedBatchId,
        variantLabel: item.variant.label,
      );
    }

    // 2. Sync payment method & record transaction (`transactions`, `transaction_items`, `payments`)
    final cartCtrl = ref.read(cartProvider.notifier);
    cartCtrl.setPayment(_method);
    cartCtrl.setTenderedCentavos(amountPaid);
    cartCtrl.setReferenceNo(refNo);

    final updatedCart = ref.read(cartProvider);
    final txn = ref.read(transactionsProvider.notifier).recordTransaction(
          cart: updatedCart,
          userId: userId,
          cashierName: cashierName,
          amountPaidCentavos: amountPaid,
          referenceNo: refNo,
        );

    ref.read(transactionAuditLogsProvider.notifier).recordAudit(
          transactionId: txn.transactionId,
          receiptNo: txn.receiptNo,
          type: TransactionAuditType.saleRecorded,
          amountImpactCentavos: txn.totalAmountCentavos,
          paymentMethod: txn.payment.paymentMethod,
          performedBy: cashierName,
          reason:
              '${txn.fulfillmentType.label} order (${txn.totalUnits} items) • Ref: ${txn.payment.referenceNo}',
          timestamp: txn.date,
        );

    // 3. If linked to a Custom Order (`Customer_Orders` table in ERD), update its status
    if (updatedCart.linkedCustomOrderId != null) {
      ref.read(customOrdersProvider.notifier).setStatus(
            updatedCart.linkedCustomOrderId!,
            CustomOrderStatus.pickedUp,
            transactionId: txn.transactionId,
          );
    }

    // 4. Clear cart and return the completed transaction
    cartCtrl.clear();
    Navigator.pop(context, txn);
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final nextReceiptNo =
        ref.read(transactionsProvider.notifier).peekNextReceiptNo();
    final total = cart.total;
    final tendered =
        _method == PaymentMethod.cash ? _parsedCashCentavos : total;
    final change = tendered - total;
    final screenW = MediaQuery.sizeOf(context).width;
    final isPhone = screenW < 680;

    Widget buildSummaryAndMethods() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.all(isPhone ? 12 : 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.black12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TRANSACTION SUMMARY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.black54,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                _SummaryRow(
                  'Customer',
                  cart.customer.trim().isEmpty
                      ? 'Walk-in Customer'
                      : cart.customer.trim(),
                ),
                _SummaryRow(
                  'Subtotal (${cart.itemCount} units)',
                  formatPeso(cart.subtotal),
                ),
                _SummaryRow(
                  'Discount (${cart.discount.label})',
                  '-${formatPeso(cart.discountAmount)}',
                  valueColor: cart.discountAmount > 0
                      ? const Color(0xFF2E7D32)
                      : Colors.black54,
                ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL DUE',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.maroon,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatPeso(total),
                          style: TextStyle(
                            fontSize: isPhone ? 22 : 26,
                            fontWeight: FontWeight.w900,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'PAYMENT METHOD',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.black54,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MethodTile(
                  label: 'CASH',
                  subtitle: 'Cash drawer & change',
                  icon: Icons.payments_outlined,
                  selected: _method == PaymentMethod.cash,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _method = PaymentMethod.cash;
                      _errorText = null;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MethodTile(
                  label: 'GCASH',
                  subtitle: 'GCash e-wallet ref #',
                  icon: Icons.qr_code_scanner_rounded,
                  selected: _method == PaymentMethod.gcash,
                  onTap: () => _selectOnlineMethod(PaymentMethod.gcash),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _MethodTile(
                  label: 'MAYA',
                  subtitle: 'Maya e-wallet ref #',
                  icon: Icons.account_balance_wallet_outlined,
                  selected: _method == PaymentMethod.maya,
                  onTap: () => _selectOnlineMethod(PaymentMethod.maya),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MethodTile(
                  label: 'MARIBANK',
                  subtitle: 'MariBank online ref #',
                  icon: Icons.account_balance_outlined,
                  selected: _method == PaymentMethod.maribank,
                  onTap: () => _selectOnlineMethod(PaymentMethod.maribank),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live Change / Payment Status Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: change >= 0
                  ? const Color(0xFFE8F5E9)
                  : const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: change >= 0
                    ? const Color(0xFF81C784)
                    : const Color(0xFFE57373),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  change >= 0 ? 'CHANGE DUE' : 'BALANCE SHORT',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: change >= 0
                        ? const Color(0xFF1B5E20)
                        : const Color(0xFFB71C1C),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formatPeso(change.abs()),
                      style: TextStyle(
                        fontSize: isPhone ? 19 : 22,
                        fontWeight: FontWeight.w900,
                        color: change >= 0
                            ? const Color(0xFF1B5E20)
                            : const Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: TextStyle(
                color: Colors.red.shade800,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      );
    }

    Widget buildPaymentInputControls() {
      return _method == PaymentMethod.cash
          ? _buildCashTenderControls(total)
          : _buildOnlinePaymentControls(total);
    }

    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 12 : 24,
        vertical: isPhone ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isPhone ? 16 : 24,
                vertical: isPhone ? 12 : 16,
              ),
              decoration: const BoxDecoration(
                color: AppColors.maroon,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.point_of_sale_rounded,
                    color: Colors.white,
                    size: isPhone ? 24 : 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Checkout & Payment Settlement',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isPhone ? 16.5 : 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Receipt: $nextReceiptNo • ${cart.fulfillmentType.label} • ${cart.itemCount} items',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .85),
                            fontSize: isPhone ? 11.5 : 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isPhone ? 14 : 22),
                child: isPhone
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          buildSummaryAndMethods(),
                          const SizedBox(height: 16),
                          buildPaymentInputControls(),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: buildSummaryAndMethods()),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 6,
                            child: buildPaymentInputControls(),
                          ),
                        ],
                      ),
              ),
            ),

            // Bottom Action Bar
            Container(
              padding: EdgeInsets.fromLTRB(
                isPhone ? 14 : 22,
                10,
                isPhone ? 14 : 22,
                isPhone ? 14 : 18,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      isPhone ? 'Back' : 'Back to Basket',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: SizedBox(
                          width: double.infinity,
                          height: isPhone ? 46 : 52,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: _submitting ? null : _completeCheckout,
                            icon: const Icon(Icons.check_circle, size: 20),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Confirm & Issue Receipt (${formatPeso(total)})',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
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

  Widget _buildCashTenderControls(int totalCentavos) {
    final presets = <({String label, int centavos})>[
      (label: 'Exact', centavos: totalCentavos),
      (label: '₱100', centavos: 10000),
      (label: '₱200', centavos: 20000),
      (label: '₱500', centavos: 50000),
      (label: '₱1,000', centavos: 100000),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _cashInputCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (val) {
            final parsed = parsePesoToCentavos(val) ?? 0;
            if (parsed > _maxCashCentavos) {
              setState(() {
                _cashInputCtrl.text = '1000000.00';
                _cashInputCtrl.selection = TextSelection.fromPosition(
                  TextPosition(offset: _cashInputCtrl.text.length),
                );
                _errorText = 'Maximum cash tendered limit is ₱1,000,000.00.';
              });
            } else {
              setState(() => _errorText = null);
            }
          },
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: AppColors.maroon,
          ),
          decoration: InputDecoration(
            labelText: 'Amount Paid (Cash Received ₱ • Max ₱1,000,000)',
            prefixText: '₱ ',
            isDense: true,
            suffixIcon: IconButton(
              tooltip: 'Exact Amount',
              onPressed: () => _setCashCentavos(totalCentavos),
              icon: const Icon(Icons.bolt_rounded, color: AppColors.orange),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              ActionChip(
                backgroundColor: _parsedCashCentavos == p.centavos
                    ? AppColors.brown
                    : Colors.white,
                label: Text(
                  p.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: _parsedCashCentavos == p.centavos
                        ? Colors.white
                        : AppColors.brown,
                  ),
                ),
                onPressed: () => _setCashCentavos(p.centavos),
              ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.3,
          children: [
            for (final k in [
              '1',
              '2',
              '3',
              '4',
              '5',
              '6',
              '7',
              '8',
              '9',
              'CLR',
              '0',
              'BS',
            ])
              Material(
                color: k == 'CLR' || k == 'BS'
                    ? const Color(0xFFEFE3D7)
                    : Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _appendKey(k),
                  child: Center(
                    child: k == 'BS'
                        ? const Icon(
                            Icons.backspace_outlined,
                            size: 20,
                            color: AppColors.maroon,
                          )
                        : Text(
                            k,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: k == 'CLR'
                                  ? AppColors.maroon
                                  : Colors.black87,
                            ),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildOnlinePaymentControls(int totalCentavos) {
    final (accentColor, iconData) = switch (_method) {
      PaymentMethod.maya => (
          const Color(0xFF00B14F),
          Icons.account_balance_wallet_rounded,
        ),
      PaymentMethod.maribank => (
          const Color(0xFFE65100),
          Icons.account_balance_rounded,
        ),
      _ => (
          const Color(0xFF0057E7),
          Icons.qr_code_2_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  iconData,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_method.displayName} Online / E-Wallet Payment',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Exact Amount Charged: ${formatPeso(totalCentavos)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.black54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _refNoCtrl,
            onChanged: (_) => setState(() => _errorText = null),
            decoration: InputDecoration(
              labelText:
                  '${_method.displayName} Reference Number (payments.reference_no)',
              hintText:
                  'Enter ${_method.displayName} reference / serial number',
              prefixIcon: const Icon(Icons.tag),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Verify the customer\'s ${_method.displayName} confirmation screen and record the Reference No. before completing the transaction.',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black54,
              fontWeight: FontWeight.w600,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                color: valueColor ?? Colors.black87,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.brown : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.brown : Colors.black26,
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : AppColors.brown,
                size: 20,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : AppColors.brown,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: selected
                            ? Colors.white.withValues(alpha: .85)
                            : Colors.black54,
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
  }
}
