import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/pos_success_dialog.dart';
import '../../../core/widgets/product_image_view.dart';
import '../../admin/presentation/admin_rail.dart';
import '../../menu/domain/product.dart';
import '../../menu/presentation/menu_providers.dart';
import 'product_form_dialog.dart';

final productSearchProvider = StateProvider<String>((_) => '');
final productCategoryFilterProvider = StateProvider<ProductCategory?>((_) => null);
final productStatusFilterProvider = StateProvider<String>((_) => 'All');

final _adminFilteredProductsProvider = Provider<List<Product>>((ref) {
  final query = ref.watch(productSearchProvider).trim().toLowerCase();
  final cat = ref.watch(productCategoryFilterProvider);
  final status = ref.watch(productStatusFilterProvider);

  return ref.watch(productsProvider).where((p) {
    if (cat != null && p.category != cat) return false;

    if (status == 'Active' && (!p.active || p.stock <= 0)) return false;
    if (status == 'Low Stock' && (!p.active || p.stock <= 0 || p.stock > 5)) {
      return false;
    }
    if (status == 'Out of Stock' && p.stock > 0) return false;
    if (status == 'Inactive' && p.active) return false;

    if (query.isNotEmpty) {
      final matchName = p.name.toLowerCase().contains(query);
      final matchCat = p.category.label.toLowerCase().contains(query);
      final matchCode = p.code.toLowerCase().contains(query);
      if (!matchName && !matchCat && !matchCode) return false;
    }
    return true;
  }).toList();
});

class ProductsManagementPage extends ConsumerStatefulWidget {
  const ProductsManagementPage({super.key});

  @override
  ConsumerState<ProductsManagementPage> createState() =>
      _ProductsManagementPageState();
}

class _ProductsManagementPageState
    extends ConsumerState<ProductsManagementPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(productSearchProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openProductForm(BuildContext context, {Product? product}) async {
    final result = await showDialog<ProductFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProductFormDialog(existingProduct: product),
    );
    if (result != null && context.mounted) {
      await showPosSuccessDialog(
        context: context,
        title: result.isNew
            ? 'Product Added Successfully!'
            : 'Product Updated Successfully!',
        badgeText: result.isNew ? 'CATALOG UPDATED' : 'CHANGES SAVED',
        productName: result.product.name,
        imageAsset: result.product.imageAsset,
        highlight: result.isNew
            ? '${result.product.stock} units initial stock'
            : '${result.product.stock} units in stock',
        details: [
          'Category: ${result.product.category.label}',
          if (result.product.sku != null && result.product.sku!.isNotEmpty)
            'SKU: ${result.product.sku}',
          if (result.product.options.length > 1)
            'Variants (${result.product.options.length}): ${result.product.options.map((o) => o.label).join(", ")}',
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(_adminFilteredProductsProvider);
    final allProducts = ref.watch(productsProvider);
    final selectedCategory = ref.watch(productCategoryFilterProvider);
    final selectedStatus = ref.watch(productStatusFilterProvider);

    final activeCount =
        allProducts.where((p) => p.active && p.stock > 0).length;
    final lowStockCount =
        allProducts.where((p) => p.active && p.stock > 0 && p.stock <= 5).length;
    final outOfStockCount = allProducts.where((p) => p.stock <= 0).length;
    final inactiveCount = allProducts.where((p) => !p.active).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompactTable = constraints.maxWidth < 920;

        return Scaffold(
          bottomNavigationBar:
              isPhone ? const AdminBottomNavBar(current: 'products') : null,
          body: AppBackground(
            child: Row(children: [
              if (!isPhone) const AdminRail(current: 'products'),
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
                        if (!isPhone) ...[
                          const CircleAvatar(
                              radius: 36,
                              backgroundColor: Colors.white,
                              backgroundImage:
                                  AssetImage('assets/images/logo.png')),
                          const SizedBox(height: 4),
                        ],
                        Row(
                          crossAxisAlignment: isPhone
                              ? CrossAxisAlignment.center
                              : CrossAxisAlignment.end,
                          children: [
                            if (isPhone) ...[
                              const CircleAvatar(
                                radius: 22,
                                backgroundColor: Colors.white,
                                backgroundImage:
                                    AssetImage('assets/images/logo.png'),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Products Management',
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: isPhone ? 24 : 44,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                            blurRadius: 6,
                                            color: Colors.black38)
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        '${allProducts.length} items in catalog',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: isPhone ? 12 : 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const Text('•',
                                          style:
                                              TextStyle(color: Colors.white70)),
                                      _HeaderStatusPill(
                                        label: '$activeCount Active',
                                        color: const Color(0xFF4F6B12),
                                        selected: selectedStatus == 'Active',
                                        onTap: () => ref
                                            .read(productStatusFilterProvider
                                                .notifier)
                                            .state = selectedStatus == 'Active'
                                                ? 'All'
                                                : 'Active',
                                      ),
                                      _HeaderStatusPill(
                                        label: '$lowStockCount Low Stock',
                                        color: const Color(0xFFED6C02),
                                        selected: selectedStatus == 'Low Stock',
                                        onTap: () => ref
                                            .read(productStatusFilterProvider
                                                .notifier)
                                            .state = selectedStatus ==
                                                    'Low Stock'
                                                ? 'All'
                                                : 'Low Stock',
                                      ),
                                      if (outOfStockCount > 0)
                                        _HeaderStatusPill(
                                          label: '$outOfStockCount Out of Stock',
                                          color: const Color(0xFFD32F2F),
                                          selected:
                                              selectedStatus == 'Out of Stock',
                                          onTap: () => ref
                                              .read(productStatusFilterProvider
                                                  .notifier)
                                              .state = selectedStatus ==
                                                      'Out of Stock'
                                                  ? 'All'
                                                  : 'Out of Stock',
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: Size(0, isPhone ? 40 : 48),
                                backgroundColor: AppColors.maroon,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(
                                    horizontal: isPhone ? 14 : 22,
                                    vertical: isPhone ? 8 : 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                elevation: 4,
                              ),
                              onPressed: () => _openProductForm(context),
                              icon: Icon(Icons.add_circle_outline_rounded,
                                  size: isPhone ? 18 : 20),
                              label: Text(
                                isPhone ? 'Add' : '+ Add Product',
                                style: TextStyle(
                                  fontSize: isPhone ? 14 : 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: isPhone ? 10 : 14),

                    // Category Filter Tabs (Row 1)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _FilterChip(
                          label: 'All Categories',
                          count: allProducts.length,
                          icon: Icons.grid_view_rounded,
                          selected: selectedCategory == null,
                          onTap: () => ref
                              .read(productCategoryFilterProvider.notifier)
                              .state = null,
                        ),
                        for (final cat in ProductCategory.values)
                          _FilterChip(
                            label: cat.label,
                            count: allProducts
                                .where((p) => p.category == cat)
                                .length,
                            icon: switch (cat) {
                              ProductCategory.cakes => Icons.cake_rounded,
                              ProductCategory.breadPastry =>
                                Icons.bakery_dining_rounded,
                              ProductCategory.drinks =>
                                Icons.local_cafe_rounded,
                            },
                            selected: selectedCategory == cat,
                            onTap: () => ref
                                .read(productCategoryFilterProvider.notifier)
                                .state = cat,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Search & Status Row (Row 2)
                    Row(
                      children: [
                        // Search Box (Expanded to fill available space)
                        Expanded(
                          child: SizedBox(
                            height: 42,
                            child: TextField(
                              controller: _searchController,
                              onChanged: (v) => ref
                                  .read(productSearchProvider.notifier)
                                  .state = v,
                              decoration: InputDecoration(
                                hintText: 'Search products by name, code, SKU...',
                                hintStyle: const TextStyle(fontSize: 13),
                                prefixIcon:
                                    const Icon(Icons.search_rounded, size: 20),
                                suffixIcon: ref
                                        .watch(productSearchProvider)
                                        .isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear_rounded,
                                            size: 16),
                                        onPressed: () {
                                          _searchController.clear();
                                          ref
                                              .read(
                                                  productSearchProvider.notifier)
                                              .state = '';
                                        },
                                      )
                                    : null,
                                fillColor: Colors.white.withValues(alpha: .94),
                                filled: true,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Status Dropdown Filter Button
                        PopupMenuButton<String>(
                          tooltip: 'Filter by inventory status',
                          position: PopupMenuPosition.under,
                          onSelected: (val) => ref
                              .read(productStatusFilterProvider.notifier)
                              .state = val,
                          itemBuilder: (ctx) => [
                            _buildStatusMenuItem('All', 'All Statuses',
                                allProducts.length, Colors.blueGrey),
                            _buildStatusMenuItem('Active', 'Active',
                                activeCount, const Color(0xFF4F6B12)),
                            _buildStatusMenuItem('Low Stock', 'Low Stock',
                                lowStockCount, const Color(0xFFED6C02)),
                            _buildStatusMenuItem('Out of Stock', 'Out of Stock',
                                outOfStockCount, const Color(0xFFD32F2F)),
                            _buildStatusMenuItem('Inactive', 'Inactive',
                                inactiveCount, Colors.grey),
                          ],
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: selectedStatus == 'All'
                                  ? Colors.white.withValues(alpha: .94)
                                  : AppColors.maroon,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 4,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.tune_rounded,
                                  size: 16,
                                  color: selectedStatus == 'All'
                                      ? AppColors.maroon
                                      : Colors.white,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  selectedStatus == 'All'
                                      ? 'Status: All'
                                      : 'Status: $selectedStatus',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: selectedStatus == 'All'
                                        ? const Color(0xFF3E2418)
                                        : Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.arrow_drop_down_rounded,
                                  size: 20,
                                  color: selectedStatus == 'All'
                                      ? Colors.black54
                                      : Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),

                        if (selectedCategory != null ||
                            selectedStatus != 'All' ||
                            ref.watch(productSearchProvider).isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Tooltip(
                            message: 'Reset all filters',
                            child: InkWell(
                              onTap: () {
                                _searchController.clear();
                                ref
                                    .read(productSearchProvider.notifier)
                                    .state = '';
                                ref
                                    .read(productCategoryFilterProvider.notifier)
                                    .state = null;
                                ref
                                    .read(productStatusFilterProvider.notifier)
                                    .state = 'All';
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                height: 42,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .94),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black12,
                                      blurRadius: 4,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.filter_alt_off_rounded,
                                        size: 16, color: Colors.black54),
                                    SizedBox(width: 6),
                                    Text(
                                      'Reset',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Products Table Container
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .94),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: LayoutBuilder(
                          builder: (context, tableConstraints) {
                            final tableBody = Column(
                              children: [
                                const _Header(),
                                const Divider(height: 1),
                                Expanded(
                                  child: products.isEmpty
                                      ? Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.inventory_2_outlined,
                                                size: 48,
                                                color: Colors.black38,
                                              ),
                                              const SizedBox(height: 10),
                                              const Text(
                                                'No products match your search or filter.',
                                                style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.black54),
                                              ),
                                              const SizedBox(height: 10),
                                              TextButton(
                                                onPressed: () {
                                                  _searchController.clear();
                                                  ref
                                                      .read(
                                                          productSearchProvider
                                                              .notifier)
                                                      .state = '';
                                                  ref
                                                      .read(
                                                          productCategoryFilterProvider
                                                              .notifier)
                                                      .state = null;
                                                  ref
                                                      .read(
                                                          productStatusFilterProvider
                                                              .notifier)
                                                      .state = 'All';
                                                },
                                                child:
                                                    const Text('Reset Filters'),
                                              ),
                                            ],
                                          ),
                                        )
                                      : ListView.separated(
                                          itemCount: products.length,
                                          separatorBuilder: (_, __) =>
                                              const Divider(height: 1),
                                          itemBuilder: (_, i) => _ProductRow(
                                            products[i],
                                            onEdit: () => _openProductForm(
                                                context,
                                                product: products[i]),
                                          ),
                                        ),
                                ),
                              ],
                            );

                            if (!isCompactTable) return tableBody;
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: 880,
                                height: tableConstraints.maxHeight,
                                child: tableBody,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ]),
            ),
          ),
        ]),
      ),
    );
      },
    );
  }
}

PopupMenuItem<String> _buildStatusMenuItem(
    String value, String label, int count, Color dotColor) {
  return PopupMenuItem<String>(
    value: value,
    child: Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$count',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _HeaderStatusPill extends StatelessWidget {
  const _HeaderStatusPill({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: .25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? Colors.white : color.withValues(alpha: .5),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: selected ? Colors.white : color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: .95),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.maroon : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.maroon : Colors.black12,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: [
            if (selected)
              BoxShadow(
                color: AppColors.maroon.withValues(alpha: .3),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.maroon,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF3E2418),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: .25)
                      : const Color(0xFFF0E5DA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.maroon,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _head = TextStyle(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.w700);
const _cell =
    TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.w600);

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(children: [
          Expanded(flex: 4, child: Text('Product & Code', style: _head)),
          Expanded(
              flex: 2,
              child:
                  Text('Category', textAlign: TextAlign.center, style: _head)),
          Expanded(
              flex: 2,
              child: Text('Price', textAlign: TextAlign.center, style: _head)),
          Expanded(
              flex: 4,
              child: Text('Stock / Variants',
                  textAlign: TextAlign.center, style: _head)),
          Expanded(
              flex: 2,
              child: Text('Shelf-life',
                  textAlign: TextAlign.center, style: _head)),
          Expanded(
              flex: 2,
              child: Text('Status', textAlign: TextAlign.center, style: _head)),
          SizedBox(width: 210, child: Text('Actions', textAlign: TextAlign.center, style: _head)),
        ]),
      );
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow(this.p, {required this.onEdit});

  final Product p;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final price = formatPeso(p.lowestPriceCentavos);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      child: Row(children: [
        // Name + Avatar + SKU
        Expanded(
          flex: 4,
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFFEAD8C8),
                backgroundImage: getProductImageProvider(p.imageAsset),
                child: p.imageAsset == null
                    ? const Icon(Icons.cake_rounded,
                        size: 18, color: AppColors.maroon)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        overflow: TextOverflow.ellipsis, style: _cell),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .06),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        p.code,
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Category
        Expanded(
          flex: 2,
          child: Text(p.category.label,
              textAlign: TextAlign.center, style: _cell),
        ),

        // Price
        Expanded(
          flex: 2,
          child: Text(
            p.options.length > 1 ? 'From $price' : price,
            textAlign: TextAlign.center,
            style: _cell,
          ),
        ),

        // Stock Breakdown
        Expanded(flex: 4, child: _StockBreakdown(p)),

        // Shelf Life / Preparation Mode
        Expanded(
          flex: 2,
          child: p.isMadeToOrder
              ? Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAD8C8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Made to Order',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF4A2E2E),
                      ),
                    ),
                  ),
                )
              : Text(
                  '${p.shelfLifeHours} hrs',
                  textAlign: TextAlign.center,
                  style: _cell,
                ),
        ),

        // Status Chip
        Expanded(flex: 2, child: Center(child: _StatusChip(p))),

        // Actions: Edit, Delete (Restocking is managed exclusively in the Stocks Panel)
        SizedBox(
          width: 210,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ActionPill(
                  label: 'Edit',
                  bg: const Color(0xFF5E4040),
                  fg: Colors.white,
                  icon: Icons.edit_rounded,
                  onTap: onEdit,
                ),
                const SizedBox(width: 8),
                _ActionPill(
                  label: 'Delete',
                  bg: const Color(0xFFFDECEA),
                  fg: const Color(0xFFB3261E),
                  borderColor: const Color(0xFFF5C2C0),
                  icon: Icons.delete_outline_rounded,
                  border: true,
                  onTap: () => _confirmDelete(context, ref, p),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Product p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: const Color(0xFFFFF9F5),
        elevation: 12,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: const Color(0xFFB3261E).withValues(alpha: .12),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.delete_forever_rounded,
                      color: Color(0xFFB3261E),
                      size: 36,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Delete ${p.name}?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.leagueSpartan(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFEADBCE)),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: ProductImageView(
                          imagePath: p.imageAsset,
                          width: 52,
                          height: 52,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.leagueSpartan(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.maroon,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${p.code} • ${p.category.label} • ${p.stock} units',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'This will remove "${p.name}" (${p.code}) from the active POS catalog. This action cannot be undone.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.black87,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.brown,
                            backgroundColor: Colors.white,
                            side: const BorderSide(
                              color: Color(0xFFD9B89C),
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFB3261E),
                            foregroundColor: Colors.white,
                            elevation: 2,
                            shadowColor:
                                const Color(0xFFB3261E).withValues(alpha: .35),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context, true),
                          icon: const Icon(
                            Icons.delete_forever_rounded,
                            size: 19,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Delete Product',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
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
    if (ok == true) {
      ref.read(productsProvider.notifier).remove(p.id);
      if (context.mounted) {
        await showPosSuccessDialog(
          context: context,
          title: 'Product Deleted Successfully!',
          badgeText: 'REMOVED FROM CATALOG',
          productName: p.name,
          imageAsset: p.imageAsset,
          highlight: 'Code: ${p.code} • Removed',
          highlightIcon: Icons.delete_sweep_rounded,
          details: [
            'Category: ${p.category.label}',
            if (p.sku != null && p.sku!.isNotEmpty) 'SKU: ${p.sku}',
            'Removed from active cashier POS catalog',
          ],
        );
      }
    }
  }
}

class _StockBreakdown extends StatelessWidget {
  const _StockBreakdown(this.p);

  final Product p;

  @override
  Widget build(BuildContext context) {
    if (!p.tracksVariantStock) {
      return Text(
        '${p.stock} units',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: p.stock <= 5 ? const Color(0xFFB3261E) : Colors.black87,
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final o in p.options)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (o.stock ?? 0) <= 0
                  ? const Color(0xFFB3261E).withValues(alpha: .12)
                  : (o.stock ?? 0) <= 3
                      ? const Color(0xFFE8963F).withValues(alpha: .18)
                      : const Color(0xFFEAD8C8),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              (o.stock ?? 0) <= 0
                  ? '${o.label}: Sold out'
                  : '${o.label}: ${o.stock}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: (o.stock ?? 0) <= 0
                    ? const Color(0xFFB3261E)
                    : (o.stock ?? 0) <= 3
                        ? const Color(0xFF9C5A14)
                        : const Color(0xFF4A2E2E),
              ),
            ),
          ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.p);

  final Product p;

  @override
  Widget build(BuildContext context) {
    final status = p.statusLabel;
    final Color bg;
    final Color fg;

    switch (status) {
      case 'Active':
        bg = const Color(0xFFD3D9B5);
        fg = const Color(0xFF4F6B12);
      case 'Low Stock':
        bg = const Color(0xFFFBE4C6);
        fg = const Color(0xFFB36200);
      case 'Out of Stock':
        bg = const Color(0xFFF9D5D5);
        fg = const Color(0xFFB3261E);
      default:
        bg = Colors.grey.shade300;
        fg = Colors.black54;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        textAlign: TextAlign.center,
        style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
    this.icon,
    this.border = false,
    this.borderColor,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  final IconData? icon;
  final bool border;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor: fg.withValues(alpha: .12),
        highlightColor: fg.withValues(alpha: .06),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: border
                ? Border.all(
                    color: borderColor ?? fg.withValues(alpha: .35),
                    width: 1.2,
                  )
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
