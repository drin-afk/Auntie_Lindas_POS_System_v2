import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../cashier/presentation/receipt_dialog.dart';
import '../domain/custom_order.dart';
import 'custom_order_details_panel.dart' show formatDate, formatTime;
import 'custom_orders_page.dart' show CustomOrderStatusDropdown;
import 'custom_orders_providers.dart';

class NewCustomOrderDialog extends ConsumerStatefulWidget {
  const NewCustomOrderDialog({super.key, this.existingOrder});

  final CustomOrder? existingOrder;

  @override
  ConsumerState<NewCustomOrderDialog> createState() => _State();
}

class _State extends ConsumerState<NewCustomOrderDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _contact;
  late final TextEditingController _details;
  late final TextEditingController _pickupText;
  late final TextEditingController _total;
  late final TextEditingController _deposit;
  late final TextEditingController _refNo;
  DateTime? _pickup;
  late CustomOrderStatus _status;
  late PaymentMethod _paymentMethod;
  bool _issueReceiptOnSave = true;
  bool _saving = false;

  bool get _isEditing => widget.existingOrder != null;

  static String _centavosToInput(int centavos) {
    final pesos = centavos ~/ 100;
    final cents = centavos % 100;
    if (cents == 0) return '$pesos';
    return '$pesos.${cents.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existingOrder;
    _name = TextEditingController(text: existing?.customerName ?? '');
    _contact = TextEditingController(text: existing?.contactNo ?? '');
    _details = TextEditingController(text: existing?.details ?? '');
    _pickup = existing?.pickup;
    _pickupText = TextEditingController(
      text: existing != null
          ? '${formatDate(existing.pickup)}  ${formatTime(existing.pickup)}'
          : '',
    );
    _total = TextEditingController(
      text: existing != null ? _centavosToInput(existing.totalCentavos) : '',
    );
    _deposit = TextEditingController(
      text: existing != null ? _centavosToInput(existing.depositCentavos) : '',
    );
    _refNo = TextEditingController(
      text: existing?.paymentReferenceNo ?? '',
    );
    _status = existing?.status ?? CustomOrderStatus.inProgress;
    _paymentMethod = existing?.paymentMethod ?? PaymentMethod.cash;
    _issueReceiptOnSave = !(_isEditing);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _contact,
      _details,
      _pickupText,
      _total,
      _deposit,
      _refNo,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  InputDecoration _dec({String? prefix, Widget? suffix, String? hintText}) =>
      InputDecoration(
        isDense: true,
        prefixText: prefix,
        suffixIcon: suffix,
        hintText: hintText,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: Colors.black54, width: .6),
        ),
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(left: 4, top: 12, bottom: 4),
        child: Text(
          t,
          style: const TextStyle(fontSize: 17, color: Colors.black),
        ),
      );

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentPickup = _pickup;
    final firstDate = (currentPickup != null && currentPickup.isBefore(today))
        ? DateTime(currentPickup.year, currentPickup.month, currentPickup.day)
        : today;

    final date = await showDatePicker(
      context: context,
      initialDate: currentPickup ?? now,
      firstDate: firstDate,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final defaultTime = currentPickup ?? now.add(const Duration(hours: 1));
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(defaultTime),
    );
    if (time == null) return;
    setState(() {
      _pickup =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _pickupText.text = '${formatDate(_pickup!)}  ${formatTime(_pickup!)}';
    });
  }

  String? _required(String? v, String msg) =>
      (v == null || v.trim().isEmpty) ? msg : null;

  Future<void> _confirm() async {
    if (_saving || !_form.currentState!.validate()) return;
    _saving = true; // duplicate-submit guard

    final total = parsePesoToCentavos(_total.text)!;
    final rawDeposit = parsePesoToCentavos(_deposit.text) ?? 0;
    final deposit =
        _status == CustomOrderStatus.pickedUp ? total : rawDeposit;
    final cleanedRef = _paymentMethod == PaymentMethod.cash
        ? 'CASH-TENDER'
        : (_refNo.text.trim().isEmpty
            ? '${_paymentMethod.refPrefix}-CUSTOM'
            : _refNo.text.trim().toUpperCase());

    final user = ref.read(authControllerProvider).valueOrNull;
    final cashierName = (user == null || user.displayName.isEmpty)
        ? 'Claire'
        : user.displayName;
    final cashierCode = user?.employeeCode ?? 'CSH-001';
    final userId = user?.id ?? 'u-cashier-1';

    final existing = widget.existingOrder;
    if (existing != null) {
      var updated = existing.copyWith(
        customerName: _name.text.trim(),
        contactNo: _contact.text.trim(),
        details: _details.text.trim(),
        pickup: _pickup!,
        totalCentavos: total,
        depositCentavos: deposit,
        status: _status,
        paymentMethod: _paymentMethod,
        paymentReferenceNo: cleanedRef,
      );

      PosTransaction? recordedTxn;
      if (deposit > 0 ||
          _status == CustomOrderStatus.pickedUp ||
          _issueReceiptOnSave) {
        recordedTxn = ref
            .read(transactionsProvider.notifier)
            .recordCustomOrderTransaction(
              order: updated,
              paymentMethod: _paymentMethod,
              referenceNo: cleanedRef,
              userId: userId,
              cashierName: cashierName,
            );
        updated = updated.copyWith(
          transactionId: recordedTxn.transactionId,
          receiptNo: recordedTxn.receiptNo,
        );
        ref.read(transactionAuditLogsProvider.notifier).recordAudit(
              transactionId: recordedTxn.transactionId,
              receiptNo: recordedTxn.receiptNo,
              type: TransactionAuditType.saleRecorded,
              amountImpactCentavos: recordedTxn.totalAmountCentavos,
              paymentMethod: _paymentMethod,
              performedBy: cashierName,
              reason:
                  'Custom Order #${updated.id.toUpperCase()} updated (${formatPeso(recordedTxn.totalAmountCentavos)})',
            );
      }

      ref.read(customOrdersProvider.notifier).update(updated);
      ref.read(selectedCustomOrderIdProvider.notifier).state = updated.id;
      Navigator.pop(context, true);
      if (_issueReceiptOnSave && recordedTxn != null && context.mounted) {
        await showReceiptDialog(context, recordedTxn);
      }
      return;
    }

    var order = CustomOrder(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      customerName: _name.text.trim(),
      contactNo: _contact.text.trim(),
      details: _details.text.trim(),
      pickup: _pickup!,
      totalCentavos: total,
      depositCentavos: deposit,
      itemCount: 1,
      status: CustomOrderStatus.inProgress,
      userId: userId,
      cashierName: cashierName,
      cashierCode: cashierCode,
      paymentMethod: _paymentMethod,
      paymentReferenceNo: cleanedRef,
      createdAt: DateTime.now(),
    );

    PosTransaction? recordedTxn;
    if (deposit > 0 || _issueReceiptOnSave) {
      recordedTxn =
          ref.read(transactionsProvider.notifier).recordCustomOrderTransaction(
                order: order,
                paymentMethod: _paymentMethod,
                referenceNo: cleanedRef,
                userId: userId,
                cashierName: cashierName,
                timestamp: order.createdAt,
              );
      order = order.copyWith(
        transactionId: recordedTxn.transactionId,
        receiptNo: recordedTxn.receiptNo,
      );
      ref.read(transactionAuditLogsProvider.notifier).recordAudit(
            transactionId: recordedTxn.transactionId,
            receiptNo: recordedTxn.receiptNo,
            type: TransactionAuditType.saleRecorded,
            amountImpactCentavos: recordedTxn.totalAmountCentavos,
            paymentMethod: _paymentMethod,
            performedBy: cashierName,
            reason:
                'Custom Order #${order.id.toUpperCase()} (${order.customerName}) • ${recordedTxn.items.first.variantLabel}',
            timestamp: recordedTxn.date,
          );
    }

    ref.read(customOrdersProvider.notifier).add(order);
    ref.read(selectedCustomOrderIdProvider.notifier).state = order.id;
    Navigator.pop(context, true);
    if (_issueReceiptOnSave && recordedTxn != null && context.mounted) {
      await showReceiptDialog(context, recordedTxn);
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.existingOrder;
    if (existing == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
            decoration: BoxDecoration(
              color: const Color(0xFFF6EFEA),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: const Color(0xFFD99A5B),
                width: 4,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFFB3261E).withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.delete_forever_rounded,
                    color: Color(0xFFB3261E),
                    size: 34,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Delete Custom Order?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Are you sure you want to remove the custom order for ${existing.customerName}?',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFD99A5B).withValues(alpha: .55),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Customer',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              existing.customerName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Order Total',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                          Text(
                            formatPeso(existing.totalCentavos),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: AppColors.maroon,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: AppColors.brown,
                          side: const BorderSide(
                            color: AppColors.brown,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: const Color(0xFFB3261E),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text(
                          'Delete',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) {
      ref.read(customOrdersProvider.notifier).remove(existing.id);
      if (ref.read(selectedCustomOrderIdProvider) == existing.id) {
        ref.read(selectedCustomOrderIdProvider.notifier).state = null;
      }
      Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existingOrder;
    final user = ref.watch(authControllerProvider).valueOrNull;
    final cashierName = existing?.cashierName ??
        ((user == null || user.displayName.isEmpty)
            ? 'Claire'
            : user.displayName);
    final cashierCode =
        existing?.cashierCode ?? (user?.employeeCode ?? 'CSH-001');
    final isPhone = MediaQuery.sizeOf(context).width < 580;

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 12 : 24,
        vertical: isPhone ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isPhone ? 18 : 40,
            isPhone ? 20 : 28,
            isPhone ? 18 : 40,
            isPhone ? 20 : 28,
          ),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing
                                ? 'Edit Custom Order'
                                : 'New Custom Order',
                            style: GoogleFonts.leagueSpartan(
                              fontSize: isPhone ? 28 : 38,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _isEditing
                                ? 'Placed by: $cashierName ($cashierCode)'
                                : 'Recorded by: $cashierName ($cashierCode)',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.maroon,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Close',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.orange,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text(
                        'Order Status:',
                        style: TextStyle(fontSize: 17, color: Colors.black),
                      ),
                      const SizedBox(width: 12),
                      CustomOrderStatusDropdown(
                        status: _status,
                        onChanged: (s) => setState(() => _status = s),
                      ),
                    ],
                  ),
                ],
                _label('Customer Name'),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: _dec(),
                  validator: (v) => _required(v, 'Enter the customer name'),
                ),
                _label('Contact No.'),
                TextFormField(
                  controller: _contact,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: _dec(),
                  validator: (v) {
                    final d = (v ?? '').replaceAll(RegExp(r'[\s\-+()]'), '');
                    return RegExp(r'^\d{7,15}$').hasMatch(d)
                        ? null
                        : 'Enter a valid contact number';
                  },
                ),
                _label('Order Details'),
                TextFormField(
                  controller: _details,
                  maxLines: 3,
                  decoration: _dec().copyWith(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide:
                          const BorderSide(color: Colors.black54, width: .6),
                    ),
                  ),
                  validator: (v) => _required(v, 'Describe the order'),
                ),
                _label('Pickup Date and Time'),
                TextFormField(
                  controller: _pickupText,
                  readOnly: true,
                  onTap: _pickDateTime,
                  decoration: _dec(suffix: const Icon(Icons.event)),
                  validator: (_) {
                    if (_pickup == null) return 'Choose a pickup date and time';
                    if (!_isEditing) {
                      final nowMinute =
                          DateTime.now().subtract(const Duration(minutes: 1));
                      if (_pickup!.isBefore(nowMinute)) {
                        return 'Pickup must be in the future';
                      }
                    }
                    return null;
                  },
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Total:'),
                          TextFormField(
                            controller: _total,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: _dec(prefix: '₱ '),
                            validator: (v) {
                              final c = parsePesoToCentavos(v ?? '');
                              return (c == null || c <= 0)
                                  ? 'Enter the total'
                                  : null;
                            },
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: isPhone ? 12 : 32),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _label('Deposit:'),
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                ),
                                onPressed: () {
                                  if (_total.text.trim().isNotEmpty) {
                                    setState(() {
                                      _deposit.text = _total.text.trim();
                                    });
                                  }
                                },
                                child: const Text(
                                  'Full Paid (100%)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.maroon,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          TextFormField(
                            controller: _deposit,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: _dec(prefix: '₱ '),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return null; // optional
                              }
                              final d = parsePesoToCentavos(v);
                              if (d == null) return 'Invalid amount';
                              final t = parsePesoToCentavos(_total.text);
                              if (t != null && d > t) {
                                return 'More than the total';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                _label('Payment Method (for Sales & Receipt Tracking)'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in PaymentMethod.values)
                      ChoiceChip(
                        label: Text(m.displayName),
                        selected: _paymentMethod == m,
                        selectedColor: AppColors.maroon,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _paymentMethod == m
                              ? Colors.white
                              : AppColors.maroon,
                        ),
                        onSelected: (_) => setState(() => _paymentMethod = m),
                      ),
                  ],
                ),
                if (_paymentMethod != PaymentMethod.cash) ...[
                  _label('${_paymentMethod.displayName} Reference No.'),
                  TextFormField(
                    controller: _refNo,
                    textCapitalization: TextCapitalization.characters,
                    decoration: _dec(
                      hintText: 'e.g. ${_paymentMethod.refPrefix}-88410293',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: _issueReceiptOnSave,
                  onChanged: (v) =>
                      setState(() => _issueReceiptOnSave = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.maroon,
                  title: const Text(
                    'Generate & Show Official Sales Receipt upon save',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isEditing) ...[
                      Expanded(
                        flex: isPhone ? 1 : 0,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: Size(isPhone ? 0 : 160, 52),
                            foregroundColor: const Color(0xFFB3261E),
                            side: const BorderSide(
                              color: Color(0xFFB3261E),
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                          onPressed: _confirmDelete,
                          icon: const Icon(Icons.delete_outline, size: 20),
                          label: Text(
                            isPhone ? 'Delete' : 'Delete Order',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      SizedBox(width: isPhone ? 10 : 16),
                    ],
                    Expanded(
                      flex: isPhone ? 1 : 0,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: Size(
                            isPhone ? 0 : (_isEditing ? 240 : 280),
                            52,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        onPressed: _confirm,
                        child: Text(
                          _isEditing ? 'Save Changes' : 'Confirm Order',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
