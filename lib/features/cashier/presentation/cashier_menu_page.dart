import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/cloud_sync_dialog.dart';
import '../../../core/widgets/stock_alert.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../menu/domain/product.dart';
import '../../menu/presentation/menu_providers.dart';
import 'checkout_payment_dialog.dart';
import 'item_edit_dialog.dart';
import 'order_panel.dart';
import 'product_card.dart';
import 'receipt_dialog.dart';
import 'side_rail.dart';

class CashierMenuPage extends ConsumerStatefulWidget {
  const CashierMenuPage({super.key});

  @override
  ConsumerState<CashierMenuPage> createState() => _CashierMenuPageState();
}

class _CashierMenuPageState extends ConsumerState<CashierMenuPage> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _addProduct(
    BuildContext context,
    Product product, {
    ProductVariant? variant,
  }) {
    final cartCtrl = ref.read(cartProvider.notifier);
    final anyAvailable =
        product.options.any((o) => cartCtrl.availableFor(product, o) > 0);
    if (!product.active || !anyAvailable) {
      StockAlert.show(
        context,
        productName: product.name,
        available: 0,
        title: 'Out of Stock',
      );
      return;
    }
    if (variant != null && cartCtrl.availableFor(product, variant) <= 0) {
      StockAlert.show(
        context,
        productName: '${product.name} (${variant.label})',
        available: 0,
        title: '${variant.label} Sold Out',
      );
      return;
    }
    showProductOrderDialog(
      context,
      product,
      initialVariant: variant ??
          product.options.firstWhere(
            (o) => cartCtrl.availableFor(product, o) > 0,
            orElse: () => product.options.first,
          ),
    );
  }

  void _quickAddProduct(BuildContext context, Product product) {
    final cartCtrl = ref.read(cartProvider.notifier);
    final cart = ref.read(cartProvider);
    // Prefer incrementing the variant already in the cart for this product, if available
    final existingLine =
        cart.items.where((e) => e.product.id == product.id).lastOrNull;
    final targetVariant = existingLine != null &&
            cartCtrl.availableFor(product, existingLine.variant) > 0
        ? existingLine.variant
        : product.options
            .where((o) => cartCtrl.availableFor(product, o) > 0)
            .firstOrNull;

    if (!product.active || targetVariant == null) {
      StockAlert.show(
        context,
        productName: product.name,
        available: 0,
        title: 'Out of Stock',
      );
      return;
    }

    final ok = cartCtrl.add(
      product,
      variant: targetVariant,
      batchId: existingLine?.batchId ?? product.activeBatch?.batchId,
    );
    if (!ok) {
      StockAlert.show(
        context,
        productName: product.tracksVariantStock
            ? '${product.name} (${targetVariant.label})'
            : product.name,
        available: product.stockFor(targetVariant),
      );
    }
  }

  void _quickDecrementProduct(Product product) {
    final cart = ref.read(cartProvider);
    final existingLine =
        cart.items.where((e) => e.product.id == product.id).lastOrNull;
    if (existingLine != null) {
      ref.read(cartProvider.notifier).decrement(existingLine.key);
    }
  }

  void _openMobileBasketSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => FractionallySizedBox(
        heightFactor: 0.90,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          child: Container(
            color: const Color(0xFF4A2511),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
                  child: Row(
                    children: [
                      const Spacer(),
                      Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white38,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Close Basket',
                        onPressed: () => Navigator.pop(sheetCtx),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ],
                  ),
                ),
                const Expanded(
                  child: OrderPanel(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allProducts = ref.watch(productsProvider);
    final products = ref.watch(filteredProductsProvider);
    final cat = ref.watch(selectedCategoryProvider);
    final stockFilter = ref.watch(stockFilterProvider);
    final query = ref.watch(searchQueryProvider);
    final cart = ref.watch(cartProvider);
    final txns = ref.watch(transactionsProvider);

    final shiftSales = txns
        .where((t) => t.status == TransactionStatus.completed)
        .fold(0, (s, t) => s + t.totalAmountCentavos);
    final lowStockCount = allProducts
        .where((p) => p.active && p.stock > 0 && p.stock <= 5)
        .length;
    final expiringCount = allProducts
        .where(
          (p) =>
              p.active &&
              p.batches.any(
                (b) =>
                    b.qtyRemaining > 0 && b.status == BatchStatus.expiringSoon,
              ),
        )
        .length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 920;
        final isPhone = constraints.maxWidth < 760;

        return Scaffold(
          bottomNavigationBar: isPhone
              ? const CashierBottomNavBar(current: 'menu')
              : null,
          body: AppBackground(
            child: SafeArea(
              bottom: !isPhone,
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (!isPhone) const SideRail(current: 'menu'),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              isPhone ? 12 : 22,
                              isPhone ? 10 : 16,
                              isPhone ? 12 : 22,
                              0,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Brand, Search, and Quick Status Header
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: isPhone ? 21 : 30,
                                      backgroundColor: Colors.white,
                                      backgroundImage: const AssetImage(
                                        'assets/images/logo.png',
                                      ),
                                    ),
                                    SizedBox(width: isPhone ? 8 : 14),
                                    Expanded(
                                      child: SizedBox(
                                        height: isPhone ? 42 : 48,
                                        child: TextField(
                                          controller: _searchCtrl,
                                          onChanged: (v) => ref
                                              .read(
                                                  searchQueryProvider.notifier)
                                              .state = v,
                                          style: TextStyle(
                                            fontSize: isPhone ? 13 : 14,
                                          ),
                                          decoration: InputDecoration(
                                            hintText: isPhone
                                                ? 'Search bakes, drinks, code...'
                                                : 'Search bakes, drinks, code (e.g. CK-001) or batch...',
                                            prefixIcon: const Icon(
                                              Icons.search,
                                              size: 20,
                                            ),
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            suffixIcon: query.isEmpty
                                                ? null
                                                : IconButton(
                                                    icon: const Icon(
                                                      Icons.clear,
                                                      size: 18,
                                                    ),
                                                    onPressed: () {
                                                      _searchCtrl.clear();
                                                      ref
                                                          .read(
                                                            searchQueryProvider
                                                                .notifier,
                                                          )
                                                          .state = '';
                                                    },
                                                  ),
                                            fillColor: Colors.white
                                                .withValues(alpha: .88),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(30),
                                              borderSide: BorderSide.none,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: isPhone ? 6 : 8),
                                    CloudSyncStatusPill(
                                      compact: true,
                                      iconOnly: !isWide,
                                    ),
                                    SizedBox(width: isPhone ? 6 : 8),
                                    _TopMetricPill(
                                      icon: Icons.point_of_sale_rounded,
                                      label: 'Shift Sales',
                                      value: formatPeso(shiftSales)
                                          .replaceAll('.00', ''),
                                      compact: isPhone,
                                      onTap: () =>
                                          showTransactionsHistoryDialog(
                                              context),
                                    ),
                                  ],
                                ),
                                SizedBox(height: isPhone ? 8 : 12),

                                // Category Filter Chips + Batch/Stock Status Filter
                                if (isPhone)
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        _CatChip(
                                          'All (${allProducts.where((p) => p.active).length})',
                                          Icons.apps,
                                          cat == null,
                                          () => _setCat(ref, null),
                                          compact: true,
                                        ),
                                        const SizedBox(width: 6),
                                        _CatChip(
                                          'Cakes',
                                          Icons.cake_outlined,
                                          cat == ProductCategory.cakes,
                                          () => _setCat(
                                              ref, ProductCategory.cakes),
                                          compact: true,
                                        ),
                                        const SizedBox(width: 6),
                                        _CatChip(
                                          'Bread & Pastry',
                                          Icons.bakery_dining_outlined,
                                          cat == ProductCategory.breadPastry,
                                          () => _setCat(
                                            ref,
                                            ProductCategory.breadPastry,
                                          ),
                                          compact: true,
                                        ),
                                        const SizedBox(width: 6),
                                        _CatChip(
                                          'Drinks',
                                          Icons.local_cafe_outlined,
                                          cat == ProductCategory.drinks,
                                          () => _setCat(
                                              ref, ProductCategory.drinks),
                                          compact: true,
                                        ),
                                        const SizedBox(width: 8),
                                        _buildStockDropdown(
                                          stockFilter,
                                          lowStockCount,
                                          expiringCount,
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          spacing: 10,
                                          runSpacing: 8,
                                          children: [
                                            _CatChip(
                                              'All (${allProducts.where((p) => p.active).length})',
                                              Icons.apps,
                                              cat == null,
                                              () => _setCat(ref, null),
                                            ),
                                            _CatChip(
                                              'Cakes',
                                              Icons.cake_outlined,
                                              cat == ProductCategory.cakes,
                                              () => _setCat(
                                                  ref, ProductCategory.cakes),
                                            ),
                                            _CatChip(
                                              'Bread & Pastry',
                                              Icons.bakery_dining_outlined,
                                              cat ==
                                                  ProductCategory.breadPastry,
                                              () => _setCat(
                                                ref,
                                                ProductCategory.breadPastry,
                                              ),
                                            ),
                                            _CatChip(
                                              'Drinks',
                                              Icons.local_cafe_outlined,
                                              cat == ProductCategory.drinks,
                                              () => _setCat(
                                                  ref, ProductCategory.drinks),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _buildStockDropdown(
                                        stockFilter,
                                        lowStockCount,
                                        expiringCount,
                                      ),
                                    ],
                                  ),
                                SizedBox(height: isPhone ? 8 : 12),

                                // Product Grid
                                Expanded(
                                  child: products.isEmpty
                                      ? Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.search_off_rounded,
                                                color: Colors.white70,
                                                size: 48,
                                              ),
                                              const SizedBox(height: 8),
                                              const Text(
                                                'No items found',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: () {
                                                  _searchCtrl.clear();
                                                  ref
                                                      .read(
                                                        searchQueryProvider
                                                            .notifier,
                                                      )
                                                      .state = '';
                                                  ref
                                                      .read(
                                                        selectedCategoryProvider
                                                            .notifier,
                                                      )
                                                      .state = null;
                                                  ref
                                                      .read(
                                                        stockFilterProvider
                                                            .notifier,
                                                      )
                                                      .state = StockFilter.all;
                                                },
                                                icon: const Icon(Icons.refresh),
                                                label:
                                                    const Text('Reset Filters'),
                                              ),
                                            ],
                                          ),
                                        )
                                      : GridView.builder(
                                          padding:
                                              const EdgeInsets.only(bottom: 16),
                                          gridDelegate:
                                              SliverGridDelegateWithMaxCrossAxisExtent(
                                            maxCrossAxisExtent:
                                                isPhone ? 210 : 235,
                                            mainAxisSpacing: isPhone ? 10 : 14,
                                            crossAxisSpacing: isPhone ? 10 : 14,
                                            childAspectRatio:
                                                isPhone ? 0.72 : 0.80,
                                          ),
                                          itemCount: products.length,
                                          itemBuilder: (_, i) {
                                            final p = products[i];
                                            final qtyInCart = cart.items
                                                .where(
                                                    (e) => e.product.id == p.id)
                                                .fold(0, (s, e) => s + e.qty);
                                            final cartCtrl = ref
                                                .read(cartProvider.notifier);
                                            return ProductCard(
                                              product: p,
                                              qtyInCart: qtyInCart,
                                              availableFor: (v) => cartCtrl
                                                  .availableFor(p, v),
                                              onTap: () =>
                                                  _addProduct(context, p),
                                              onVariantTap: (v) => _addProduct(
                                                context,
                                                p,
                                                variant: v,
                                              ),
                                              onQuickAdd: () =>
                                                  _quickAddProduct(context, p),
                                              onQuickDecrement: () =>
                                                  _quickDecrementProduct(p),
                                            );
                                          },
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isWide) ...[
                          const VerticalDivider(
                            width: 2,
                            color: Color(0xFFD9A06B),
                          ),
                          const OrderPanel(),
                        ],
                      ],
                    ),
                  ),

                  // Interactive Sticky Mobile/Compact Basket Bar
                  if (!isWide)
                    _MobileStickyBasketBar(
                      cart: cart,
                      onOpenBasket: () => _openMobileBasketSheet(context),
                      onQuickCheckout: cart.items.isEmpty
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              final txn =
                                  await showCheckoutPaymentDialog(context);
                              if (txn != null && context.mounted) {
                                await showReceiptDialog(context, txn);
                              }
                            },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStockDropdown(
    StockFilter stockFilter,
    int lowStockCount,
    int expiringCount,
  ) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .28),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: .25),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<StockFilter>(
          value: stockFilter,
          dropdownColor: const Color(0xFF4A2511),
          iconEnabledColor: Colors.white,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
          items: [
            for (final f in StockFilter.values)
              DropdownMenuItem(
                value: f,
                child: Text(
                  f == StockFilter.lowStock && lowStockCount > 0
                      ? '${f.label} ($lowStockCount)'
                      : (f == StockFilter.expiringSoon && expiringCount > 0
                          ? '${f.label} ($expiringCount)'
                          : f.label),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) {
              HapticFeedback.selectionClick();
              ref.read(stockFilterProvider.notifier).state = v;
            }
          },
        ),
      ),
    );
  }

  void _setCat(WidgetRef ref, ProductCategory? c) {
    HapticFeedback.selectionClick();
    ref.read(selectedCategoryProvider.notifier).state = c;
  }
}

class _MobileStickyBasketBar extends StatelessWidget {
  const _MobileStickyBasketBar({
    required this.cart,
    required this.onOpenBasket,
    this.onQuickCheckout,
  });

  final CartState cart;
  final VoidCallback onOpenBasket;
  final VoidCallback? onQuickCheckout;

  @override
  Widget build(BuildContext context) {
    final hasItems = cart.items.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: hasItems
            ? const Color(0xFF3E1F0D).withValues(alpha: .96)
            : Colors.black.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasItems
              ? AppColors.orange.withValues(alpha: .85)
              : Colors.white24,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpenBasket,
              borderRadius: BorderRadius.circular(14),
              child: Row(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Container(
                      key: ValueKey<int>(cart.itemCount),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: hasItems ? AppColors.orange : Colors.white24,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.shopping_basket_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${cart.itemCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          hasItems
                              ? 'Basket (${cart.itemCount}) • ${formatPeso(cart.total)}'
                              : 'Basket (0) • ${formatPeso(0)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          hasItems
                              ? 'Tap to review items, discount, or hold order'
                              : 'Tap any product or lightning icon to add',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (hasItems && onQuickCheckout != null)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.maroon,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: onQuickCheckout,
              icon: const Icon(Icons.point_of_sale_rounded, size: 18),
              label: const Text(
                'Checkout',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            )
          else
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: onOpenBasket,
              child: const Text(
                'Open',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip(
    this.label,
    this.icon,
    this.selected,
    this.onTap, {
    this.compact = false,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 15,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: .28)
                : AppColors.maroon.withValues(alpha: .65),
            border: Border.all(
              color: selected ? Colors.white : AppColors.maroon,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: compact ? 16 : 18),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 12.5 : 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
}

class _TopMetricPill extends StatelessWidget {
  const _TopMetricPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.maroon.withValues(alpha: .82),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 14,
            vertical: compact ? 6 : 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.orange, size: compact ? 18 : 20),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 12.5 : 14,
                      fontWeight: FontWeight.w900,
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
