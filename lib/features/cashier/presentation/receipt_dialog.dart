import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../auth/domain/auth.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../custom_orders/domain/custom_order.dart';
import '../../custom_orders/presentation/custom_orders_providers.dart';
import '../../menu/presentation/menu_providers.dart';

String _formatDateTime(DateTime dt) {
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

/// Formats DateTime as `YYYY-MM-DD  |  HH:mm` matching the receipt PNG design.
String _formatReceiptTimestamp(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$y-$mo-$d  |  $h:$m';
}

/// Formats DateTime as `YYYY-MM-DD  HH:mm` for custom order pickup lines.
String _formatPickupTimestamp(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$y-$mo-$d  $h:$m';
}

/// Formats integer centavos as `1,234.56` (without currency prefix).
String _formatPlainNumber(int centavos) {
  final negative = centavos < 0;
  final abs = centavos.abs();
  final pesos = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  final formattedPesos = pesos.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
  return '${negative ? '-' : ''}$formattedPesos.$cents';
}

/// Formats integer centavos as `PHP 1,234.56` matching the receipt PNG design.
String _formatPhp(int centavos, {bool showMinusWhenPositive = false}) {
  final plain = _formatPlainNumber(centavos.abs());
  if (showMinusWhenPositive && centavos > 0) {
    return '-PHP $plain';
  }
  return 'PHP $plain';
}

TextStyle _monoStyle({
  double fontSize = 11.5,
  FontWeight fontWeight = FontWeight.w500,
  Color color = Colors.black,
  double? letterSpacing,
  double? height,
}) {
  return GoogleFonts.jetBrainsMono(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );
}

Future<void> showReceiptDialog(
  BuildContext context,
  PosTransaction transaction,
) {
  return showDialog(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ReceiptDialog(transaction: transaction),
  );
}

Future<void> showTransactionsHistoryDialog(BuildContext context) {
  return showDialog(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _TransactionsHistoryDialog(),
  );
}

class _ReceiptDialog extends ConsumerWidget {
  const _ReceiptDialog({required this.transaction});
  final PosTransaction transaction;

  CustomOrder? _findLinkedCustomOrder(List<CustomOrder> orders) {
    final id = transaction.linkedCustomOrderId;
    if (id != null) {
      for (final o in orders) {
        if (o.id == id) return o;
      }
    }
    for (final o in orders) {
      if (o.transactionId == transaction.transactionId) return o;
    }
    return null;
  }

  String _discountParenthetical() {
    if (transaction.discountAmountCentavos <= 0 ||
        transaction.discountType == 'NONE') {
      return '';
    }
    if (transaction.discountType == 'PERCENT') {
      return '${transaction.discountValue}%';
    }
    return transaction.discountType;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isVoided = transaction.status == TransactionStatus.voided;
    final customOrders = ref.watch(customOrdersProvider);
    final linkedOrder = _findLinkedCustomOrder(customOrders);

    final orderIdLabel = linkedOrder != null
        ? '#${linkedOrder.id.toUpperCase()}'
        : (transaction.linkedCustomOrderId != null
            ? '#${transaction.linkedCustomOrderId}'
            : '#ORD-042');
    final orderCustomerLabel = linkedOrder != null
        ? '${linkedOrder.customerName} (${linkedOrder.contactNo})'
        : transaction.customerName;
    final orderPickupLabel = linkedOrder != null
        ? _formatPickupTimestamp(linkedOrder.pickup)
        : _formatPickupTimestamp(transaction.date);
    final orderDepositLabel = linkedOrder != null
        ? _formatPlainNumber(linkedOrder.depositCentavos)
        : '0.00';
    final orderBalanceLabel = linkedOrder != null
        ? _formatPlainNumber(linkedOrder.balanceCentavos)
        : '0.00';
    final orderNoteLabel = linkedOrder != null && linkedOrder.details.isNotEmpty
        ? '“${linkedOrder.details}”'
        : (transaction.notes.isNotEmpty
            ? '“${transaction.notes}”'
            : '“${transaction.fulfillmentType.label} Order”');

    final isPhone = MediaQuery.sizeOf(context).width < 520;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 12 : 24,
        vertical: isPhone ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 860),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isPhone ? 18 : 32,
                  isPhone ? 20 : 28,
                  isPhone ? 18 : 32,
                  20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Store Circular Logo
                    Center(
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: const Color(0xFFD88535),
                            width: 2.5,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/logo.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                              child: Text(
                                "AUNTIE\nLINDA'S",
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.maroon,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. Store Name & Address Header
                    Text(
                      'Auntie Linda’s',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      'Bakeshop',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'San Jose St., Pob. 1, Bailen, Cavite',
                      textAlign: TextAlign.center,
                      style: _monoStyle(fontSize: 11.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'VAT Reg TIN: 000-123-456-000 | Tel: 09569960056',
                      textAlign: TextAlign.center,
                      style: _monoStyle(fontSize: 11),
                    ),
                    const SizedBox(height: 12),

                    // 3. OFFICIAL RECEIPT Banner
                    Container(height: 1.2, color: Colors.black),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        isVoided
                            ? 'OFFICIAL RECEIPT (VOIDED)'
                            : (transaction.isRefunded
                                ? 'OFFICIAL RECEIPT (REFUNDED)'
                                : 'OFFICIAL RECEIPT'),
                        textAlign: TextAlign.center,
                        style: _monoStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    Container(height: 1.2, color: Colors.black),
                    const SizedBox(height: 10),

                    // 4. Transaction Metadata Rows
                    _ReceiptKvRow('Receipt No.', transaction.receiptNo),
                    _ReceiptKvRow('Transaction ID:', transaction.transactionId),
                    _ReceiptKvRow(
                      'Date & Time:',
                      _formatReceiptTimestamp(transaction.date),
                    ),
                    _ReceiptKvRow('Cashier:', transaction.cashierName),
                    const SizedBox(height: 10),

                    // 5. Line Items Table Header
                    const _DashedLine(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 44,
                            child: Text(
                              'QTY',
                              textAlign: TextAlign.center,
                              style: _monoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ITEM DESCRIPTION',
                              textAlign: TextAlign.center,
                              style: _monoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 72,
                            child: Text(
                              'PRICE',
                              textAlign: TextAlign.center,
                              style: _monoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 78,
                            child: Text(
                              'AMOUNT',
                              textAlign: TextAlign.right,
                              style: _monoStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _DashedLine(),
                    const SizedBox(height: 8),

                    // 6. Line Items
                    for (final item in transaction.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${item.quantity}',
                                    textAlign: TextAlign.center,
                                    style: _monoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${item.productName} (${item.variantLabel})',
                                    style: _monoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 72,
                                  child: Text(
                                    _formatPlainNumber(item.unitPriceCentavos),
                                    textAlign: TextAlign.center,
                                    style: _monoStyle(fontSize: 11.5),
                                  ),
                                ),
                                SizedBox(
                                  width: 78,
                                  child: Text(
                                    _formatPlainNumber(item.lineTotalCentavos),
                                    textAlign: TextAlign.right,
                                    style: _monoStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Padding(
                              padding: const EdgeInsets.only(left: 52),
                              child: Text(
                                'SKU: ${item.productCode}  | ${item.batchId}',
                                style: _monoStyle(
                                  fontSize: 9.5,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 2),
                    const _DashedLine(),
                    const SizedBox(height: 8),

                    // 7. Subtotal, Discount & Double-Ruled Total
                    _ReceiptKvRow(
                      'Subtotal (${transaction.totalUnits} items):',
                      _formatPhp(transaction.subtotalCentavos),
                    ),
                    _ReceiptKvRow(
                      'Discount (${_discountParenthetical()}):',
                      _formatPhp(
                        transaction.discountAmountCentavos,
                        showMinusWhenPositive: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(height: 1.2, color: Colors.black),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'TOTAL AMOUNT',
                            style: _monoStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _formatPhp(transaction.totalAmountCentavos),
                            style: _monoStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 1.2, color: Colors.black),
                    const SizedBox(height: 2.5),
                    Container(height: 1.0, color: Colors.black),
                    const SizedBox(height: 10),

                    // 8. Payment Details
                    _ReceiptKvRow(
                      'Payment Method:',
                      transaction.payment.paymentMethod.label,
                    ),
                    _ReceiptKvRow(
                      'Amount Tendered:',
                      _formatPhp(transaction.payment.amountPaidCentavos),
                    ),
                    _ReceiptKvRow(
                      'Change:',
                      _formatPhp(transaction.payment.changeAmountCentavos),
                      boldLeft: true,
                      boldRight: true,
                    ),
                    _ReceiptKvRow(
                      'Payment Ref No:',
                      transaction.payment.referenceNo,
                    ),
                    _ReceiptKvRow(
                      'Status:',
                      transaction.status.code,
                    ),
                    if (transaction.isRefunded) ...[
                      _ReceiptKvRow(
                        'Refunded Amount:',
                        _formatPhp(
                          transaction.refundedAmountCentavos,
                          showMinusWhenPositive: true,
                        ),
                        boldLeft: true,
                        boldRight: true,
                      ),
                      _ReceiptKvRow(
                        'Net Settled:',
                        _formatPhp(transaction.netAmountCentavos),
                      ),
                    ],
                    if ((transaction.isVoided || transaction.isRefunded) &&
                        transaction.voidOrRefundReason != null) ...[
                      _ReceiptKvRow(
                        'Authorized By:',
                        transaction.authorizedBy ?? 'Supervisor',
                      ),
                      _ReceiptKvRow(
                        'Audit Reason:',
                        transaction.voidOrRefundReason!,
                      ),
                    ],
                    const SizedBox(height: 10),
                    const _DashedLine(),
                    const SizedBox(height: 10),

                    // 9. Custom Order / Pickup Details (Optional) Box
                    _DashedBorderBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CUSTOM ORDER / PICKUP DETAILS (OPTIONAL)',
                            style: _monoStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Order:  $orderIdLabel  |  Customer: $orderCustomerLabel',
                            style: _monoStyle(fontSize: 10.5),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Pickup:  $orderPickupLabel  |  Deposit:  $orderDepositLabel  |  Bal: $orderBalanceLabel',
                            style: _monoStyle(fontSize: 10.5),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Note:  $orderNoteLabel',
                            style: _monoStyle(fontSize: 10.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 10. Barcode & Number
                    const Center(
                      child: SizedBox(
                        width: 240,
                        height: 46,
                        child: CustomPaint(
                          painter: _BarcodePainter(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '0 35545 62336 78 1',
                      textAlign: TextAlign.center,
                      style: _monoStyle(fontSize: 9.5),
                    ),
                    const SizedBox(height: 14),

                    // 11. Footer
                    Text(
                      'Thank you for purchasing at Auntie Linda’s!',
                      textAlign: TextAlign.center,
                      style: _monoStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Please retain this receipt for return or order pickup.',
                      textAlign: TextAlign.center,
                      style: _monoStyle(fontSize: 10.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'This serve’s as your Official Sales Receipt.',
                      textAlign: TextAlign.center,
                      style: _monoStyle(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Dialog Action Buttons
            Container(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.black12)),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(12),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        foregroundColor: Colors.black,
                        side: const BorderSide(color: Colors.black, width: 1.2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        final user =
                            ref.read(authControllerProvider).valueOrNull;
                        ref
                            .read(transactionAuditLogsProvider.notifier)
                            .recordAudit(
                              transactionId: transaction.transactionId,
                              receiptNo: transaction.receiptNo,
                              type: TransactionAuditType.receiptReprinted,
                              amountImpactCentavos:
                                  transaction.netAmountCentavos,
                              paymentMethod: transaction.payment.paymentMethod,
                              performedBy: user?.displayName ?? 'Cashier',
                              reason:
                                  'Official Receipt reprinted to thermal queue',
                            );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Receipt ${transaction.receiptNo} queued to thermal printer.',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: Text(
                        'Print Receipt',
                        style: _monoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(
                        'Done / New Sale',
                        style: _monoStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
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
}

class _ReceiptKvRow extends StatelessWidget {
  const _ReceiptKvRow(
    this.label,
    this.value, {
    this.boldLeft = false,
    this.boldRight = false,
  });

  final String label;
  final String value;
  final bool boldLeft;
  final bool boldRight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: _monoStyle(
              fontSize: 11,
              fontWeight: boldLeft ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: _monoStyle(
                fontSize: 11,
                fontWeight: boldRight ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) {
        const dashWidth = 4.0;
        const dashSpace = 2.5;
        final count =
            (constraints.constrainWidth() / (dashWidth + dashSpace)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => const SizedBox(
              width: dashWidth,
              height: 1.1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.black),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DashedBorderBox extends StatelessWidget {
  const _DashedBorderBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRectPainter(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: child,
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;

    const dashWidth = 4.0;
    const dashSpace = 2.5;

    void drawDashedSegment(Offset start, Offset end) {
      final totalLen = (end - start).distance;
      final dir = (end - start) / totalLen;
      var dist = 0.0;
      while (dist < totalLen) {
        final next = (dist + dashWidth).clamp(0.0, totalLen);
        canvas.drawLine(start + dir * dist, start + dir * next, paint);
        dist += dashWidth + dashSpace;
      }
    }

    drawDashedSegment(Offset.zero, Offset(size.width, 0));
    drawDashedSegment(Offset(size.width, 0), Offset(size.width, size.height));
    drawDashedSegment(Offset(size.width, size.height), Offset(0, size.height));
    drawDashedSegment(Offset(0, size.height), Offset.zero);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter();

  static const List<int> _pattern = [
    2,
    1,
    1,
    2,
    3,
    1,
    2,
    1,
    1,
    3,
    2,
    1,
    1,
    2,
    1,
    3,
    1,
    2,
    1,
    1,
    2,
    3,
    1,
    1,
    2,
    1,
    3,
    1,
    2,
    1,
    1,
    2,
    2,
    1,
    3,
    1,
    1,
    2,
    1,
    2,
    3,
    1,
    1,
    2,
    1,
    1,
    3,
    2,
    1,
    2,
    1,
    1,
    2,
    3,
    1,
    2,
    1,
    1,
    2,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    final totalUnits = _pattern.fold<int>(0, (s, v) => s + v);
    final unitWidth = size.width / totalUnits;
    var x = 0.0;
    for (var i = 0; i < _pattern.length; i++) {
      final w = _pattern[i] * unitWidth;
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      }
      x += w;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TransactionsHistoryDialog extends ConsumerStatefulWidget {
  const _TransactionsHistoryDialog();

  @override
  ConsumerState<_TransactionsHistoryDialog> createState() =>
      _TransactionsHistoryDialogState();
}

class _TransactionsHistoryDialogState
    extends ConsumerState<_TransactionsHistoryDialog> {
  String _search = '';
  String _quickFilter = 'ALL'; // ALL, COMPLETED, CASH, EWALLET, EXCEPTION

  @override
  Widget build(BuildContext context) {
    final txns = ref.watch(transactionsProvider);
    final user = ref.watch(authControllerProvider).valueOrNull;
    final filtered = txns.where((t) {
      if (_quickFilter == 'COMPLETED' && !t.isCompleted) return false;
      if (_quickFilter == 'CASH' &&
          t.payment.paymentMethod != PaymentMethod.cash) {
        return false;
      }
      if (_quickFilter == 'EWALLET' &&
          t.payment.paymentMethod == PaymentMethod.cash) {
        return false;
      }
      if (_quickFilter == 'EXCEPTION' && t.isCompleted) return false;

      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return t.receiptNo.toLowerCase().contains(q) ||
          t.transactionId.toLowerCase().contains(q) ||
          t.customerName.toLowerCase().contains(q) ||
          t.payment.referenceNo.toLowerCase().contains(q);
    }).toList();

    final completedRevenue = txns.fold(0, (s, t) => s + t.netAmountCentavos);
    final isPhone = MediaQuery.sizeOf(context).width < 640;

    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 12 : 24,
        vertical: isPhone ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 700),
        child: Padding(
          padding: EdgeInsets.all(isPhone ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history_edu_rounded,
                    color: AppColors.maroon,
                    size: isPhone ? 26 : 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Transactions & Payments Log',
                          style: TextStyle(
                            fontSize: isPhone ? 18 : 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          '${txns.length} recorded transactions • Shift Net Sales: ${formatPeso(completedRevenue)}',
                          style: TextStyle(
                            fontSize: isPhone ? 11.5 : 13,
                            color: Colors.black54,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText:
                            'Search by Receipt No (OR-...), Customer, or Payment Ref No...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildQuickFilterChip('ALL', 'All (${txns.length})'),
                    const SizedBox(width: 8),
                    _buildQuickFilterChip(
                      'COMPLETED',
                      'Completed (${txns.where((t) => t.isCompleted).length})',
                    ),
                    const SizedBox(width: 8),
                    _buildQuickFilterChip(
                      'CASH',
                      'Cash (${txns.where((t) => t.payment.paymentMethod == PaymentMethod.cash).length})',
                    ),
                    const SizedBox(width: 8),
                    _buildQuickFilterChip(
                      'EWALLET',
                      'E-Wallet / Bank (${txns.where((t) => t.payment.paymentMethod != PaymentMethod.cash).length})',
                    ),
                    const SizedBox(width: 8),
                    _buildQuickFilterChip(
                      'EXCEPTION',
                      'Refunded / Voided (${txns.where((t) => !t.isCompleted).length})',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching transactions found.',
                          style: TextStyle(color: Colors.black54, fontSize: 16),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final t = filtered[i];
                          final isVoided = t.status == TransactionStatus.voided;
                          final isRefunded =
                              t.status == TransactionStatus.refunded;
                          final detailsColumn = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    t.receiptNo,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: AppColors.maroon,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isVoided
                                          ? Colors.red.shade50
                                          : isRefunded
                                          ? const Color(0xFFFFF3E0)
                                          : const Color(0xFFE8F5E9),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      t.status.code,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isVoided
                                            ? Colors.red.shade700
                                            : isRefunded
                                            ? const Color(0xFFE65100)
                                            : const Color(0xFF2E7D32),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${t.customerName} • ${t.fulfillmentType.label} • ${_formatDateTime(t.date)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                              Text(
                                'Items: ${t.items.map((e) => '${e.productName} (${e.variantLabel}) ×${e.quantity} [${e.batchId}]').join(', ')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          );

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isVoided
                                    ? Colors.red.shade200
                                    : isRefunded
                                    ? Colors.orange.shade200
                                    : Colors.black12,
                              ),
                            ),
                            child: isPhone
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      detailsColumn,
                                      const Divider(height: 16),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  formatPeso(
                                                    t.netAmountCentavos,
                                                  ),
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
                                                Text(
                                                  '${t.payment.paymentMethod.label} • ${t.payment.referenceNo}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.black54,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(74, 34),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                  ),
                                            ),
                                            onPressed: () =>
                                                showReceiptDialog(context, t),
                                            child: const Text('Receipt'),
                                          ),
                                          if (!isVoided) ...[
                                            const SizedBox(width: 4),
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                foregroundColor:
                                                    Colors.red.shade700,
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              onPressed: () =>
                                                  _handleVoid(context, t, user),
                                              child: const Text(
                                                'Void',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Expanded(flex: 4, child: detailsColumn),
                                      Expanded(
                                        flex: 2,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              formatPeso(t.netAmountCentavos),
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w900,
                                                color: isVoided
                                                    ? Colors.grey
                                                    : AppColors.maroon,
                                                decoration: isVoided
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                            ),
                                            Text(
                                              '${t.payment.paymentMethod.label} • ${t.payment.referenceNo}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: Colors.black54,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(84, 38),
                                        ),
                                        onPressed: () =>
                                            showReceiptDialog(context, t),
                                        child: const Text('Receipt'),
                                      ),
                                      const SizedBox(width: 8),
                                      if (!isVoided)
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            foregroundColor:
                                                Colors.red.shade700,
                                          ),
                                          onPressed: () =>
                                              _handleVoid(context, t, user),
                                          child: const Text(
                                            'Void',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildQuickFilterChip(String code, String label) {
    final selected = _quickFilter == code;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _quickFilter = code),
      selectedColor: const Color(0xFF4E2311),
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        color: selected ? Colors.white : const Color(0xFF4E2311),
      ),
      side: BorderSide(
        color: selected ? const Color(0xFF4E2311) : const Color(0xFFD6C2B2),
      ),
      visualDensity: VisualDensity.compact,
    );
  }

  Future<void> _handleVoid(
    BuildContext context,
    PosTransaction txn,
    AppUser? currentUser,
  ) async {
    final canVoidDirectly =
        currentUser?.can(Permission.voidOrderItems) ?? false;
    var authorized = canVoidDirectly;

    if (!authorized) {
      authorized = await _requestSupervisorPin(context) ?? false;
    }
    if (!authorized || !context.mounted) return;

    final voided = ref.read(transactionsProvider.notifier).voidTransaction(
          txn.transactionId,
          reason: 'Voided from Cashier Receipts Log',
          authorizedBy:
              canVoidDirectly ? (currentUser?.displayName ?? 'Manager') : 'Supervisor PIN',
        );
    if (voided) {
      for (final item in txn.items) {
        ref.read(productsProvider.notifier).restoreStock(
              item.productId,
              item.quantity,
              batchId: item.batchId,
              variantLabel: item.variantLabel,
            );
      }
      ref.read(transactionAuditLogsProvider.notifier).recordAudit(
            transactionId: txn.transactionId,
            receiptNo: txn.receiptNo,
            type: TransactionAuditType.transactionVoided,
            amountImpactCentavos: txn.totalAmountCentavos,
            paymentMethod: txn.payment.paymentMethod,
            performedBy: currentUser?.displayName ?? 'Cashier',
            authorizedBy: canVoidDirectly
                ? (currentUser?.displayName ?? 'Manager')
                : 'Supervisor PIN',
            reason:
                'Voided from Cashier Receipts Log (Restored ${txn.totalUnits} units to FIFO stock)',
          );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Transaction ${txn.receiptNo} voided and batch inventory restored.',
          ),
        ),
      );
    }
  }

  Future<bool?> _requestSupervisorPin(BuildContext context) {
    final userCtrl = TextEditingController(text: 'manager');
    final pinCtrl = TextEditingController();
    String? err;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: const Color(0xFFF6EFEA),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.verified_user_rounded,
                        color: AppColors.maroon,
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Supervisor Authorization Required',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF422110),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Voiding a completed transaction requires Manager or Admin PIN approval.',
                    style: TextStyle(fontSize: 12.5, color: Colors.black54),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: userCtrl,
                    decoration: InputDecoration(
                      labelText: 'Supervisor Username (manager / admin)',
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pinCtrl,
                    obscureText: true,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: '4-Digit Supervisor PIN',
                      errorText: err,
                      filled: true,
                      fillColor: Colors.white,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFB71C1C),
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            final ok = ref
                                .read(authControllerProvider.notifier)
                                .unlockTerminalWithSupervisorPin(
                                  userCtrl.text,
                                  pinCtrl.text,
                                );
                            if (ok) {
                              Navigator.pop(ctx, true);
                            } else {
                              setModalState(
                                () => err = 'Invalid supervisor credentials',
                              );
                            }
                          },
                          child: const Text('Authorize Void'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
