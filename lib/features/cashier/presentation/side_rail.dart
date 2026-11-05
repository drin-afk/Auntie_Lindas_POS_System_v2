import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../auth/domain/auth.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../custom_orders/domain/custom_order.dart';
import '../../custom_orders/presentation/custom_orders_providers.dart';
import 'receipt_dialog.dart';

Future<void> showLogoutConfirmDialog(
  BuildContext context,
  WidgetRef ref, {
  bool showCashierShiftSales = true,
}) async {
  final user = ref.read(authControllerProvider).valueOrNull;
  final txns = ref.read(transactionsProvider);

  final name =
      (user == null || user.displayName.isEmpty) ? 'Claire' : user.displayName;
  final roleLabel = user?.role.label ?? 'Cashier';
  final empCode = user?.employeeCode ?? 'CSH-001';

  final completedTxns =
      txns.where((t) => t.status == TransactionStatus.completed).toList();
  final totalShiftSales =
      completedTxns.fold<int>(0, (sum, t) => sum + t.totalAmountCentavos);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) {
      final isCompact = MediaQuery.sizeOf(ctx).width < 520;
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 40,
          vertical: 20,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Container(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 18 : 26,
                isCompact ? 22 : 26,
                isCompact ? 18 : 26,
                isCompact ? 18 : 22,
              ),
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
                      color: AppColors.maroon.withValues(alpha: .12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.maroon,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Confirm Log-Out',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Are you sure you want to log out, $name?',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  if (showCashierShiftSales) ...[
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(isCompact ? 13 : 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color:
                              const Color(0xFFD99A5B).withValues(alpha: .55),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            'CASHIER SHIFT SUMMARY',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.black54,
                              letterSpacing: 0.7,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Cashier',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black54,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '$name ($roleLabel • $empCode)',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black87,
                                      ),
                                    ),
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
                                'Completed Orders',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black54,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${completedTxns.length} transactions',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Shift Sales',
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
                                    formatPeso(totalShiftSales),
                                    style: const TextStyle(
                                      fontSize: 22,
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
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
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
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            backgroundColor: AppColors.maroon,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Log Out',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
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
    },
  );

  if (confirmed == true) {
    await ref.read(authControllerProvider.notifier).signOut();
    if (context.mounted) context.go('/');
  }
}

class SideRail extends ConsumerWidget {
  const SideRail({super.key, required this.current});
  final String current; // menu | custom

  static const _items = [
    ('menu', 'Menu', Icons.storefront_rounded, '/cashier'),
    ('custom', 'Custom Orders', Icons.cake_rounded, '/cashier/custom'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final txns = ref.watch(transactionsProvider);
    final name =
        user == null || user.displayName.isEmpty ? 'Claire' : user.displayName;
    final role = user?.role.label ?? 'Cashier';
    final empCode = user?.employeeCode ?? 'CSH-001';
    final canViewAdmin = user?.can(Permission.viewSalesReports) ?? false;

    return Container(
      width: 148,
      decoration: BoxDecoration(
        color: const Color(0xFFD99A5B).withValues(alpha: .92),
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: .22),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.maroon,
              child: Icon(Icons.person_rounded, color: Colors.white, size: 28),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 3, left: 8, right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$role • $empCode',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          for (final (id, label, icon, route) in _items)
            InkWell(
              onTap: () => context.go(route),
              child: Container(
                height: 56,
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: id == current
                      ? AppColors.maroon.withValues(alpha: .82)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(icon, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          InkWell(
            onTap: () => showTransactionsHistoryDialog(context),
            child: Container(
              height: 54,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Receipts (${txns.length})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (canViewAdmin)
            InkWell(
              onTap: () => context.go('/admin'),
              child: Container(
                height: 50,
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      color: Colors.white,
                      size: 19,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Admin View',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Spacer(),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF1B5E20).withValues(alpha: .85),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.cloud_done_rounded, color: Colors.white, size: 13),
                  SizedBox(width: 5),
                  Text(
                    'POS READY',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: () => showLogoutConfirmDialog(
              context,
              ref,
              showCashierShiftSales: true,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 18, horizontal: 16),
              child: Column(
                children: [
                  Icon(Icons.logout_rounded, color: Colors.white, size: 32),
                  SizedBox(height: 2),
                  Text(
                    'Log-out',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Phone-friendly bottom navigation bar for Cashier screens (`maxWidth < 760`).
class CashierBottomNavBar extends ConsumerWidget {
  const CashierBottomNavBar({super.key, required this.current});
  final String current; // 'menu' | 'custom'

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final txns = ref.watch(transactionsProvider);
    final customOrders = ref.watch(customOrdersProvider);
    final activeCustomCount = customOrders
        .where((o) => o.status != CustomOrderStatus.pickedUp)
        .length;
    final canViewAdmin = user?.can(Permission.viewSalesReports) ?? false;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF4A2511),
        border: Border(
          top: BorderSide(
            color: const Color(0xFFD99A5B).withValues(alpha: .45),
            width: 1.5,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 12,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MobileNavItem(
                icon: Icons.storefront_rounded,
                label: 'Menu',
                selected: current == 'menu',
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (current != 'menu') context.go('/cashier');
                },
              ),
              _MobileNavItem(
                icon: Icons.cake_rounded,
                label: 'Custom',
                badge: activeCustomCount > 0 ? '$activeCustomCount' : null,
                selected: current == 'custom',
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (current != 'custom') context.go('/cashier/custom');
                },
              ),
              _MobileNavItem(
                icon: Icons.receipt_long_rounded,
                label: 'Receipts',
                badge: txns.isNotEmpty ? '${txns.length}' : null,
                selected: false,
                onTap: () {
                  HapticFeedback.selectionClick();
                  showTransactionsHistoryDialog(context);
                },
              ),
              if (canViewAdmin)
                _MobileNavItem(
                  icon: Icons.analytics_outlined,
                  label: 'Admin',
                  selected: false,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    context.go('/admin');
                  },
                ),
              _MobileNavItem(
                icon: Icons.logout_rounded,
                label: 'Log-out',
                selected: false,
                onTap: () {
                  HapticFeedback.selectionClick();
                  showLogoutConfirmDialog(
                    context,
                    ref,
                    showCashierShiftSales: true,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileNavItem extends StatelessWidget {
  const _MobileNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.orange.withValues(alpha: .24)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Icon(
                      icon,
                      size: 22,
                      color: selected ? AppColors.orange : Colors.white70,
                    ),
                    if (badge != null)
                      Positioned(
                        right: -10,
                        top: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.maroon,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .6),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
