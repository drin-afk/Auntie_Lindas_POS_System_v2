import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../cashier/presentation/side_rail.dart';
import '../domain/custom_order.dart';
import 'custom_order_details_panel.dart';
import 'custom_orders_providers.dart';
import 'new_custom_order_dialog.dart';

final customOrderStatusFilterProvider =
    StateProvider<CustomOrderStatus?>((_) => null);

class CustomOrdersPage extends ConsumerWidget {
  const CustomOrdersPage({super.key});

  void _openMobileOrderDetails(
    BuildContext context,
    WidgetRef ref,
    String orderId,
  ) {
    HapticFeedback.selectionClick();
    ref.read(selectedCustomOrderIdProvider.notifier).state = orderId;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Consumer(
        builder: (ctx, ref, _) {
          final currentOrder = ref.watch(selectedCustomOrderProvider);
          if (currentOrder == null) {
            return const SizedBox.shrink();
          }
          return FractionallySizedBox(
            heightFactor: 0.86,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Container(
                color: Colors.white,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Expanded(
                      child: CustomOrderDetailsPanel(
                        order: currentOrder,
                        width: double.infinity,
                        onClose: () => Navigator.pop(sheetCtx),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allOrders = ref.watch(customOrdersProvider);
    final salesSummary = ref.watch(customOrderSalesSummaryProvider);
    final searchOrders = ref.watch(filteredCustomOrdersProvider);
    final statusFilter = ref.watch(customOrderStatusFilterProvider);
    final orders = statusFilter == null
        ? searchOrders
        : searchOrders.where((o) => o.status == statusFilter).toList();
    final selected = ref.watch(selectedCustomOrderProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompact = constraints.maxWidth < 1060;

        return Scaffold(
          bottomNavigationBar: isPhone
              ? const CashierBottomNavBar(current: 'custom')
              : null,
          body: AppBackground(
            child: SafeArea(
              bottom: !isPhone,
              child: Row(
                children: [
                  if (!isPhone) const SideRail(current: 'custom'),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isPhone ? 14 : 40,
                        isPhone ? 12 : 20,
                        isPhone ? 14 : 40,
                        isPhone ? 12 : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isPhone)
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Colors.white,
                                  backgroundImage:
                                      AssetImage('assets/images/logo.png'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Custom Orders',
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                          blurRadius: 6,
                                          color: Colors.black38,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    showDialog(
                                      context: context,
                                      builder: (_) =>
                                          const NewCustomOrderDialog(),
                                    );
                                  },
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text(
                                    'New Order',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 32,
                                  backgroundColor: Colors.white,
                                  backgroundImage:
                                      AssetImage('assets/images/logo.png'),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    'Custom Orders',
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: 48,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                          blurRadius: 6,
                                          color: Colors.black38,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          SizedBox(height: isPhone ? 8 : 10),

                          // Custom Orders Sales Tracking Bar
                          _CustomOrderSalesSummaryBar(
                            summary: salesSummary,
                            compact: isPhone,
                          ),
                          SizedBox(height: isPhone ? 8 : 12),

                          // Search Bar + Desktop New Order CTA
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: isPhone ? 44 : null,
                                  child: TextField(
                                    onChanged: (v) => ref
                                        .read(
                                          customOrderSearchProvider.notifier,
                                        )
                                        .state = v,
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search by customer, details, or cashier...',
                                      prefixIcon: const Icon(Icons.search),
                                      fillColor: Colors.white
                                          .withValues(alpha: isPhone ? .88 : .6),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(30),
                                        borderSide: BorderSide.none,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (!isPhone) ...[
                                const SizedBox(width: 24),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(220, 52),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    showDialog(
                                      context: context,
                                      builder: (_) =>
                                          const NewCustomOrderDialog(),
                                    );
                                  },
                                  child: const Text(
                                    '+ New Orders',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Interactive Status Filter Pills
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _StatusFilterChip(
                                  label: 'All (${allOrders.length})',
                                  selected: statusFilter == null,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    ref
                                        .read(
                                          customOrderStatusFilterProvider
                                              .notifier,
                                        )
                                        .state = null;
                                  },
                                ),
                                for (final s in CustomOrderStatus.values) ...[
                                  const SizedBox(width: 8),
                                  _StatusFilterChip(
                                    label:
                                        '${customOrderStatusStyle(s).$1} (${allOrders.where((o) => o.status == s).length})',
                                    selected: statusFilter == s,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      ref
                                          .read(
                                            customOrderStatusFilterProvider
                                                .notifier,
                                          )
                                          .state = statusFilter == s ? null : s;
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: isPhone ? 10 : 14),

                          // Orders List / Table + Split Details Panel
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: isPhone
                                      ? (orders.isEmpty
                                          ? Container(
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: .9),
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                              ),
                                              child: const Center(
                                                child: Text('No orders found'),
                                              ),
                                            )
                                          : ListView.separated(
                                              itemCount: orders.length,
                                              separatorBuilder: (_, __) =>
                                                  const SizedBox(height: 10),
                                              itemBuilder: (_, i) {
                                                final o = orders[i];
                                                return _MobileCustomOrderCard(
                                                  order: o,
                                                  selected:
                                                      o.id == selected?.id,
                                                  onTap: () =>
                                                      _openMobileOrderDetails(
                                                    context,
                                                    ref,
                                                    o.id,
                                                  ),
                                                  onReceiptTap: () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    openOrGenerateCustomOrderReceipt(
                                                      context,
                                                      ref,
                                                      o,
                                                    );
                                                  },
                                                  onStatusChanged: (newStatus) {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    handleCustomOrderStatusChange(
                                                      context,
                                                      ref,
                                                      o,
                                                      newStatus,
                                                    );
                                                  },
                                                );
                                              },
                                            ))
                                      : Container(
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: .9),
                                            borderRadius:
                                                BorderRadius.circular(24),
                                          ),
                                          child: Column(
                                            children: [
                                              const _Row(
                                                header: true,
                                                cells: [
                                                  'Customer Name',
                                                  'Placed By',
                                                  'Order Items',
                                                  'Pickup',
                                                  'Total / Paid',
                                                  'Status',
                                                  'Receipt',
                                                ],
                                              ),
                                              const Divider(height: 1),
                                              Expanded(
                                                child: orders.isEmpty
                                                    ? const Center(
                                                        child: Text(
                                                          'No orders found',
                                                        ),
                                                      )
                                                    : ListView.separated(
                                                        itemCount:
                                                            orders.length,
                                                        separatorBuilder:
                                                            (_, __) =>
                                                                const Divider(
                                                          height: 1,
                                                        ),
                                                        itemBuilder: (_, i) {
                                                          final o = orders[i];
                                                          final totalStr =
                                                              formatPeso(
                                                            o.totalCentavos,
                                                          ).replaceAll(
                                                            '.00',
                                                            '',
                                                          );
                                                          final paidStr =
                                                              formatPeso(
                                                            o.status ==
                                                                    CustomOrderStatus
                                                                        .pickedUp
                                                                ? o.totalCentavos
                                                                : o.depositCentavos,
                                                          ).replaceAll(
                                                            '.00',
                                                            '',
                                                          );
                                                          return InkWell(
                                                            onTap: () {
                                                              if (isCompact) {
                                                                _openMobileOrderDetails(
                                                                  context,
                                                                  ref,
                                                                  o.id,
                                                                );
                                                              } else {
                                                                HapticFeedback
                                                                    .selectionClick();
                                                                ref
                                                                    .read(
                                                                      selectedCustomOrderIdProvider
                                                                          .notifier,
                                                                    )
                                                                    .state = o.id;
                                                              }
                                                            },
                                                            child: _Row(
                                                              selected: o.id ==
                                                                  selected?.id,
                                                              cells: [
                                                                o.customerName,
                                                                '${o.cashierName} (${o.cashierCode})',
                                                                '${o.itemCount}',
                                                                formatDate(
                                                                    o.pickup),
                                                                '$totalStr ($paidStr)',
                                                              ],
                                                              status: o.status,
                                                              onStatusChanged:
                                                                  (newStatus) {
                                                                HapticFeedback
                                                                    .selectionClick();
                                                                handleCustomOrderStatusChange(
                                                                  context,
                                                                  ref,
                                                                  o,
                                                                  newStatus,
                                                                );
                                                              },
                                                              onReceiptTap: () {
                                                                HapticFeedback
                                                                    .selectionClick();
                                                                openOrGenerateCustomOrderReceipt(
                                                                  context,
                                                                  ref,
                                                                  o,
                                                                );
                                                              },
                                                            ),
                                                          );
                                                        },
                                                      ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                                if (!isCompact)
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 200),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        scale: Tween<double>(
                                          begin: 0.96,
                                          end: 1.0,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    ),
                                    child: selected == null
                                        ? const SizedBox.shrink()
                                        : Padding(
                                            key: ValueKey(selected.id),
                                            padding: const EdgeInsets.only(
                                              left: 24,
                                            ),
                                            child: CustomOrderDetailsPanel(
                                              order: selected,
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CustomOrderSalesSummaryBar extends StatelessWidget {
  const _CustomOrderSalesSummaryBar({
    required this.summary,
    required this.compact,
  });

  final CustomOrderSalesSummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        'CUSTOM SALES COLLECTED',
        formatPeso(summary.collectedSalesCentavos),
        const Color(0xFF2E7D32),
        Icons.payments_rounded,
      ),
      (
        'CONTRACT ORDER VALUE',
        formatPeso(summary.totalContractValueCentavos),
        AppColors.maroon,
        Icons.cake_rounded,
      ),
      (
        'BALANCE RECEIVABLE',
        formatPeso(summary.pendingBalanceCentavos),
        const Color(0xFFD97706),
        Icons.account_balance_wallet_outlined,
      ),
      (
        'SETTLED / RECEIPTS',
        '${summary.fullyPaidCount}/${summary.totalOrdersCount} Paid • ${summary.receiptsIssuedCount} OR',
        const Color(0xFF1A0FB0),
        Icons.receipt_long_rounded,
      ),
    ];

    if (compact) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .92),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.black12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(items[i].$4, size: 18, color: items[i].$3),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          items[i].$1,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          items[i].$2,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: items[i].$3,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .92),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.black12),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: items[i].$3.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(items[i].$4, size: 20, color: items[i].$3),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          items[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.black54,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            items[i].$2,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: items[i].$3,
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
        ],
      ],
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.maroon
              : Colors.white.withValues(alpha: .88),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Colors.white : Colors.black12,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.maroon,
          ),
        ),
      ),
    );
  }
}

class _MobileCustomOrderCard extends StatelessWidget {
  const _MobileCustomOrderCard({
    required this.order,
    required this.selected,
    required this.onTap,
    required this.onReceiptTap,
    required this.onStatusChanged,
  });

  final CustomOrder order;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onReceiptTap;
  final ValueChanged<CustomOrderStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final paidCentavos = order.status == CustomOrderStatus.pickedUp
        ? order.totalCentavos
        : order.depositCentavos;

    return Material(
      color: selected
          ? const Color(0xFFF3E3D3)
          : Colors.white.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(20),
      elevation: selected ? 4 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.orange : Colors.black12,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.customerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.maroon,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Official Receipt',
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFF6EFEA),
                      foregroundColor: AppColors.maroon,
                    ),
                    onPressed: onReceiptTap,
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  ),
                  const SizedBox(width: 4),
                  CustomOrderStatusDropdown(
                    status: order.status,
                    onChanged: onStatusChanged,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                order.details,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.black87,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6EFEA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.brown.withValues(alpha: .35),
                      ),
                    ),
                    child: Text(
                      '${order.cashierName} (${order.cashierCode})',
                      style: const TextStyle(
                        color: AppColors.maroon,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.event_rounded,
                        size: 14,
                        color: Colors.black54,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Pickup: ${formatDate(order.pickup)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Total: ${formatPeso(order.totalCentavos).replaceAll('.00', '')} • Paid: ${formatPeso(paidCentavos).replaceAll('.00', '')}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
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

class _Row extends StatelessWidget {
  const _Row({
    required this.cells,
    this.header = false,
    this.status,
    this.selected = false,
    this.onStatusChanged,
    this.onReceiptTap,
  });
  final List<String> cells;
  final bool header;
  final bool selected;
  final CustomOrderStatus? status;
  final ValueChanged<CustomOrderStatus>? onStatusChanged;
  final VoidCallback? onReceiptTap;

  @override
  Widget build(BuildContext context) {
    final style = header
        ? const TextStyle(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          )
        : const TextStyle(
            color: Colors.black,
            fontSize: 15,
            fontWeight: FontWeight.w500,
          );
    Widget cell(String t, int flex, {bool left = false}) => Expanded(
          flex: flex,
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: left ? TextAlign.left : TextAlign.center,
            style: style,
          ),
        );
    return Container(
      color: selected ? const Color(0xFFF3E3D3) : null,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: header ? 12 : 12),
      child: Row(
        children: [
          cell(cells[0], 3, left: !header),
          Expanded(
            flex: 3,
            child: header
                ? Text(cells[1], textAlign: TextAlign.center, style: style)
                : Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6EFEA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.brown.withValues(alpha: .35),
                        ),
                      ),
                      child: Text(
                        cells[1],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.maroon,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
          ),
          cell(cells[2], 2),
          cell(cells[3], 2),
          cell(cells[4], 3),
          Expanded(
            flex: 3,
            child: header
                ? Text(cells[5], textAlign: TextAlign.center, style: style)
                : Center(
                    child: CustomOrderStatusDropdown(
                      status: status!,
                      onChanged: onStatusChanged,
                    ),
                  ),
          ),
          Expanded(
            flex: 2,
            child: header
                ? Text(cells[6], textAlign: TextAlign.center, style: style)
                : Center(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        foregroundColor: AppColors.maroon,
                        side: BorderSide(
                          color: AppColors.maroon.withValues(alpha: .45),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: onReceiptTap,
                      icon: const Icon(Icons.receipt_long_rounded, size: 15),
                      label: const Text(
                        'Receipt',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

(String, Color, Color) customOrderStatusStyle(CustomOrderStatus status) {
  return switch (status) {
    CustomOrderStatus.ready => (
        'Ready',
        const Color(0xFFD3D9B5),
        const Color(0xFF4F6B12),
      ),
    CustomOrderStatus.inProgress => (
        'In progress',
        const Color(0xFFFBF2C8),
        const Color(0xFFE08A1E),
      ),
    CustomOrderStatus.pickedUp => (
        'Picked-up',
        const Color(0xFFD2CCEE),
        const Color(0xFF1A0FB0),
      ),
  };
}

class CustomOrderStatusDropdown extends StatelessWidget {
  const CustomOrderStatusDropdown({
    super.key,
    required this.status,
    required this.onChanged,
  });

  final CustomOrderStatus status;
  final ValueChanged<CustomOrderStatus>? onChanged;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = customOrderStatusStyle(status);

    return PopupMenuButton<CustomOrderStatus>(
      initialValue: null,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: Colors.white,
      elevation: 6,
      tooltip: 'Update order status',
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      popUpAnimationStyle: const AnimationStyle(
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
        duration: Duration(milliseconds: 180),
      ),
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final s in CustomOrderStatus.values)
          PopupMenuItem<CustomOrderStatus>(
            value: s,
            height: 40,
            child: Builder(
              builder: (_) {
                final (sLabel, sBg, sFg) = customOrderStatusStyle(s);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      s == status
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 16,
                      color: sFg,
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: sBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        sLabel,
                        style: TextStyle(
                          color: sFg,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
      child: Container(
        width: 126,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: fg.withValues(alpha: .35),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: fg,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 20,
              color: fg,
            ),
          ],
        ),
      ),
    );
  }
}
