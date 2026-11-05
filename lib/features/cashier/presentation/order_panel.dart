import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/stock_alert.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import 'checkout_payment_dialog.dart';
import 'item_edit_dialog.dart';
import 'receipt_dialog.dart';

const _brown = Color(0xFF7A4A12);

class OrderPanel extends ConsumerWidget {
  const OrderPanel({super.key, this.width = 420});
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final ctrl = ref.read(cartProvider.notifier);
    final heldOrders = ref.watch(heldOrdersProvider);
    ref.watch(transactionsProvider);
    final nextReceiptNo =
        ref.read(transactionsProvider.notifier).peekNextReceiptNo();

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF3E1F0D).withValues(alpha: .42),
        border: Border(
          left: BorderSide(
            color: Colors.white.withValues(alpha: .18),
            width: 1.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Order Header with Receipt No. & Hold/Recall
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Orders',
                      style: GoogleFonts.leagueSpartan(
                        fontSize: 36,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Next Receipt: $nextReceiptNo',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (heldOrders.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _showHeldOrdersSheet(context, ref);
                    },
                    icon: const Icon(Icons.pause_circle_filled, size: 16),
                    label: Text('Recall (${heldOrders.length})'),
                  ),
                ),
              IconButton.filledTonal(
                tooltip: 'Hold Current Order',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .2),
                  foregroundColor: Colors.white,
                ),
                onPressed: cart.items.isEmpty
                    ? null
                    : () {
                        HapticFeedback.mediumImpact();
                        final held = ref
                            .read(heldOrdersProvider.notifier)
                            .holdOrder(cart);
                        ctrl.clear();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Order held as ${held.holdId}.'),
                          ),
                        );
                      },
                icon: const Icon(Icons.pause_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Fulfillment Type Bar (Dine-In / Take-Out / Pickup)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .25),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                for (final t in OrderFulfillmentType.values)
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ctrl.setFulfillmentType(t);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: cart.fulfillmentType == t
                              ? Colors.white
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Text(
                          t.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: cart.fulfillmentType == t
                                ? AppColors.maroon
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Basket Counter & Clear Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .88),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_basket_outlined,
                  size: 18,
                  color: AppColors.maroon,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${cart.itemCount} Items in Basket',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.maroon,
                  ),
                  onPressed: cart.items.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          ctrl.clear();
                        },
                  child: const Text(
                    'Clear',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Itemized Basket (maps to `transaction_items` & `batches` in ERD)
          Expanded(
            child: cart.items.isEmpty
                ? Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .16),
                      ),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.touch_app_outlined,
                            color: Colors.white70,
                            size: 38,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Tap a product to add it',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Tap line to edit • Swipe left to remove',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: cart.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 7),
                    itemBuilder: (_, i) {
                      final item = cart.items[i];
                      return Dismissible(
                        key: ValueKey('cart-row-${item.key}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(
                            color: const Color(0xFFB71C1C),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.delete_sweep_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Remove',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        onDismissed: (_) {
                          HapticFeedback.mediumImpact();
                          ctrl.remove(item.key);
                        },
                        child: _CartRow(item: item),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),

          // Customer, Discount, and Totals Summary (maps to `transactions` in ERD)
          _Summary(cart: cart),
          const SizedBox(height: 10),

          // Checkout CTA Button
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.maroon,
              disabledBackgroundColor: Colors.white.withValues(alpha: .22),
              minimumSize: const Size(double.infinity, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: cart.items.isEmpty
                ? null
                : () async {
                    HapticFeedback.mediumImpact();
                    final txn = await showCheckoutPaymentDialog(context);
                    if (txn != null && context.mounted) {
                      await showReceiptDialog(context, txn);
                    }
                  },
            icon: const Icon(Icons.point_of_sale_rounded, size: 22),
            label: Text(
              cart.items.isEmpty
                  ? 'Place Order'
                  : 'Place Order • ${formatPeso(cart.total)}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showHeldOrdersSheet(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final list = ref.watch(heldOrdersProvider);
          return AlertDialog(
            title: const Text('Held Orders Queue'),
            content: SizedBox(
              width: 420,
              child: list.isEmpty
                  ? const Text('No held orders.')
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, i) {
                        final h = list[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${h.holdId} • ${h.label}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'Total: ${formatPeso(h.cartState.total)} • ${h.cartState.fulfillmentType.label}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(84, 36),
                                  textStyle: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: () {
                                  final taken = ref
                                      .read(heldOrdersProvider.notifier)
                                      .takeHeldOrder(h.holdId);
                                  if (taken != null) {
                                    ref
                                        .read(cartProvider.notifier)
                                        .restoreState(taken.cartState);
                                  }
                                  Navigator.pop(ctx);
                                },
                                child: const Text('Recall'),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () => ref
                                    .read(heldOrdersProvider.notifier)
                                    .removeHeldOrder(h.holdId),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({required this.item});
  final CartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(cartProvider.notifier);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        showItemEditDialog(context, item);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            formatPeso(item.lineTotal),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: AppColors.maroon,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${item.variant.label} • ${formatPeso(item.variant.priceCentavos)}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3E5D8),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.resolvedBatchId,
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: _brown,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: 98,
                decoration: const BoxDecoration(
                  color: _brown,
                  borderRadius:
                      BorderRadius.horizontal(right: Radius.circular(12)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'QUANTITY',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 7.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _QtyBtn(Icons.remove, () {
                          HapticFeedback.lightImpact();
                          ctrl.decrement(item.key);
                        }),
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${item.qty}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        _QtyBtn(Icons.add, () {
                          HapticFeedback.lightImpact();
                          if (!ctrl.add(
                            item.product,
                            variant: item.variant,
                            batchId: item.batchId,
                          )) {
                            StockAlert.show(
                              context,
                              productName: item.product.tracksVariantStock
                                  ? '${item.product.name} (${item.variant.label})'
                                  : item.product.name,
                              available: item.product.stockFor(item.variant),
                            );
                          }
                        }),
                      ],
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

class _QtyBtn extends StatelessWidget {
  const _QtyBtn(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkResponse(
        onTap: onTap,
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      );
}

class _Summary extends ConsumerStatefulWidget {
  const _Summary({required this.cart});
  final CartState cart;
  @override
  ConsumerState<_Summary> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<_Summary> {
  late final TextEditingController _customerCtrl =
      TextEditingController(text: widget.cart.customer);

  @override
  void didUpdateWidget(covariant _Summary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cart.customer != _customerCtrl.text) {
      _customerCtrl.text = widget.cart.customer;
    }
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    final ctrl = ref.read(cartProvider.notifier);

    final selectedDiscount = discountOptions.firstWhere(
      (d) => d.percent == cart.discount.percent,
      orElse: () => discountOptions.first,
    );

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .92),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 36,
            child: TextFormField(
              controller: _customerCtrl,
              onChanged: ctrl.setCustomer,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Customer (${cart.fulfillmentType.label})',
                prefixIcon: const Icon(Icons.person_outline, size: 18),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _Line('Subtotal:', formatPeso(cart.subtotal)),
          Row(
            children: [
              const Text(
                'Discount:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PopupMenuButton<DiscountOption>(
                  initialValue: null,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 4),
                  color: Colors.white,
                  elevation: 6,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  popUpAnimationStyle: const AnimationStyle(
                    curve: Curves.easeOutCubic,
                    reverseCurve: Curves.easeInCubic,
                    duration: Duration(milliseconds: 180),
                  ),
                  onSelected: (d) {
                    HapticFeedback.selectionClick();
                    ctrl.setDiscount(d);
                  },
                  itemBuilder: (context) => [
                    for (final d in discountOptions)
                      PopupMenuItem<DiscountOption>(
                        value: d,
                        height: 38,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              d == selectedDiscount
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 15,
                              color: AppColors.maroon,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              d.label,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            selectedDiscount.label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.arrow_drop_down_rounded,
                          size: 22,
                          color: Colors.black54,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '-${formatPeso(cart.discountAmount).replaceFirst('-', '')}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.maroon,
                ),
              ),
            ],
          ),
          const Divider(height: 10),
          Row(
            children: [
              const Text(
                'Total:',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppColors.maroon,
                ),
              ),
              const Spacer(),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Text(
                  formatPeso(cart.total),
                  key: ValueKey<int>(cart.total),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: AppColors.maroon,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.a, this.b);
  final String a, b;
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Text(
            a,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.maroon,
            ),
          ),
          const Spacer(),
          Text(
            b,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.maroon,
            ),
          ),
        ],
      );
}
