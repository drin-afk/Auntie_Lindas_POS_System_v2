import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/domain/auth.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../cashier/presentation/side_rail.dart';

class AdminRail extends ConsumerWidget {
  const AdminRail({super.key, required this.current});
  final String current; // sales | products | stocks | transactions | users

  static const _items = [
    ('sales', 'Sales', '/admin'),
    ('products', 'Products', '/admin/products'),
    ('stocks', 'Stocks', '/admin/stocks'),
    ('transactions', 'Transactions', '/admin/transactions'),
    ('users', 'Users', '/admin/users'),
    ('cashier', 'POS Terminal', '/cashier'),
  ];
  // Routes are enabled as each admin screen gets built.
  static const _built = {
    'sales',
    'products',
    'stocks',
    'transactions',
    'users',
    'cashier',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final name = user == null || user.username.isEmpty
        ? 'Admin'
        : user.username[0].toUpperCase() + user.username.substring(1);
    final role = user?.role == UserRole.manager ? 'Manager' : 'Admin';
    return Container(
      width: 138,
      color: const Color(0xFFD99A5B).withValues(alpha: .9),
      child: Column(children: [
        const SizedBox(height: 44),
        const CircleAvatar(
            radius: 24,
            backgroundColor: Colors.black,
            child: Icon(Icons.person, color: Colors.white, size: 30)),
        const SizedBox(height: 8),
        Text(name,
            style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Colors.white)),
        Text(role,
            style: TextStyle(
                fontWeight: FontWeight.w700, color: Colors.brown.shade700)),
        const SizedBox(height: 36),
        for (final (id, label, route) in _items)
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              if (_built.contains(id)) {
                context.go(route);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('$label comes with the next screens.')));
              }
            },
            child: Container(
              height: 54,
              width: double.infinity,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 20, right: 8),
              color: id == current
                  ? AppColors.maroon.withValues(alpha: .35)
                  : null,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        const Spacer(),
        InkWell(
          onTap: () => showLogoutConfirmDialog(
            context,
            ref,
            showCashierShiftSales: false,
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(children: [
              Icon(Icons.logout_rounded, color: Colors.white, size: 36),
              SizedBox(height: 4),
              Text('Log-out',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Phone-friendly bottom navigation bar for Admin screens (`maxWidth < 760`).
class AdminBottomNavBar extends ConsumerWidget {
  const AdminBottomNavBar({super.key, required this.current});
  final String current;

  static const _items = [
    ('sales', 'Sales', Icons.insights_rounded, '/admin'),
    ('products', 'Products', Icons.cake_rounded, '/admin/products'),
    ('stocks', 'Stocks', Icons.inventory_2_rounded, '/admin/stocks'),
    ('transactions', 'Receipts', Icons.receipt_long_rounded, '/admin/transactions'),
    ('users', 'Users', Icons.people_alt_rounded, '/admin/users'),
    ('cashier', 'POS', Icons.point_of_sale_rounded, '/cashier'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              for (final (id, label, icon, route) in _items)
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        if (id != current) context.go(route);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        decoration: BoxDecoration(
                          color: id == current
                              ? AppColors.orange.withValues(alpha: .24)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 20,
                              color: id == current
                                  ? AppColors.orange
                                  : Colors.white70,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: id == current
                                    ? Colors.white
                                    : Colors.white70,
                                fontSize: 10,
                                fontWeight: id == current
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      showLogoutConfirmDialog(
                        context,
                        ref,
                        showCashierShiftSales: false,
                      );
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.logout_rounded,
                            size: 20,
                            color: Colors.white70,
                          ),
                          SizedBox(height: 3),
                          Text(
                            'Log-out',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
