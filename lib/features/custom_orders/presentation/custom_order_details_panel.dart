import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
            const SizedBox(height: 14),
            Row(
              children: [
                const Text('Status:', style: label),
                const SizedBox(width: 12),
                CustomOrderStatusDropdown(
                  status: order.status,
                  onChanged: (newStatus) {
                    HapticFeedback.selectionClick();
                    ref
                        .read(customOrdersProvider.notifier)
                        .setStatus(order.id, newStatus);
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
                border: Border.all(color: AppColors.maroon.withValues(alpha: .5)),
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
            const Divider(height: 20),
            _Pair('Total:', formatPeso(order.totalCentavos)),
            _Pair('Deposit:', formatPeso(order.depositCentavos)),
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
                  ? 'Fully Paid (100%)'
                  : 'Deposit Paid: ${(paidRatio * 100).round()}% • Balance Due: ${formatPeso(order.balanceCentavos)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 18),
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
