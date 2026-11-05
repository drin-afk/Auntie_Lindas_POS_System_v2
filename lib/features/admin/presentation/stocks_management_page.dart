import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/pos_success_dialog.dart';
import '../../../core/widgets/product_image_view.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../menu/domain/product.dart';
import '../../menu/presentation/menu_providers.dart';
import 'admin_rail.dart';
import 'restock_dialog.dart';

enum StocksPanelTab {
  levels('Stock Levels & Batches'),
  batches('FIFO Batch & Shelf-Life'),
  movements('Inventory Movement Log');

  const StocksPanelTab(this.label);
  final String label;
}

final stocksTabProvider =
    StateProvider<StocksPanelTab>((_) => StocksPanelTab.levels);
final stocksCategoryFilterProvider =
    StateProvider<ProductCategory?>((_) => null);
final stocksHealthFilterProvider = StateProvider<String>((_) => 'All');
final stocksSearchProvider = StateProvider<String>((_) => '');
final stocksMovementTypeFilterProvider =
    StateProvider<StockMovementType?>((_) => null);

class StocksManagementPage extends ConsumerStatefulWidget {
  const StocksManagementPage({super.key});

  @override
  ConsumerState<StocksManagementPage> createState() =>
      _StocksManagementPageState();
}

class _StocksManagementPageState extends ConsumerState<StocksManagementPage> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(stocksSearchProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _productRetailValuationCentavos(Product p) {
    if (p.tracksVariantStock) {
      return p.options.fold<int>(
        0,
        (sum, opt) => sum + ((opt.stock ?? 0) * opt.priceCentavos),
      );
    }
    return p.stock * p.lowestPriceCentavos;
  }

  Future<void> _openRestockDialog(BuildContext context, Product product) async {
    final result = await showDialog<RestockResult>(
      context: context,
      builder: (_) => RestockDialog(product: product),
    );
    if (result != null && context.mounted) {
      final isMto = result.product.isMadeToOrder;
      await showPosSuccessDialog(
        context: context,
        title: isMto
            ? 'Cup / Serving Quota Replenished!'
            : 'Fresh Batch Restocked!',
        badgeText: isMto ? 'MADE-TO-ORDER QUOTA' : 'FIFO BATCH CREATED',
        productName: result.product.name,
        imageAsset: result.product.imageAsset,
        highlight:
            '+${result.addedQty} ${isMto ? "cups" : "units"} added${result.variantLabel != null ? " (${result.variantLabel})" : ""}',
        details: [
          'Updated Stock: ${result.newStock} ${isMto ? "cups" : "units"} available',
          if (isMto)
            'Preparation: Made-to-Order (Prepared fresh per cup)'
          else
            'Shelf-Life Window: ${result.product.shelfLifeHours} hrs (${result.product.shelfLifeDays}d)',
          'Logged in Inventory Movement Audit Trail',
        ],
      );
    }
  }

  Future<void> _openAdjustStockDialog(
    BuildContext context,
    Product product,
  ) async {
    final result = await showDialog<_StockAdjustResult>(
      context: context,
      builder: (_) => _StockAdjustmentDialog(product: product),
    );
    if (result != null && context.mounted) {
      final isAdd = result.movement.qtyDelta > 0;
      await showPosSuccessDialog(
        context: context,
        title: isAdd
            ? 'Stock Audit Surplus Recorded!'
            : 'Stock Adjustment Recorded!',
        badgeText: result.movement.type.label.toUpperCase(),
        productName: result.product.name,
        imageAsset: result.product.imageAsset,
        icon: isAdd ? Icons.inventory_rounded : Icons.fact_check_rounded,
        accentColor:
            isAdd ? const Color(0xFF2E7D32) : const Color(0xFFD84315),
        highlight:
            '${isAdd ? "+" : ""}${result.movement.qtyDelta} units (${result.movement.previousStock} → ${result.movement.newStock} units)',
        details: [
          if (result.movement.variantLabel != null)
            'Variant: ${result.movement.variantLabel}',
          if (result.movement.batchId != null)
            'FIFO Batch: ${result.movement.batchId}',
          'Value Impact: ${formatPeso(result.movement.totalValueImpactCentavos)}',
          if (result.movement.notes.isNotEmpty)
            'Reason: ${result.movement.notes}',
        ],
      );
    }
  }

  Future<void> _openBatchInspectorDialog(
    BuildContext context,
    Product product,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductBatchesDialog(
        productId: product.id,
        onRestock: () {
          Navigator.pop(context);
          _openRestockDialog(context, product);
        },
        onPullBatch: (batch) {
          Navigator.pop(context);
          _confirmPullBatch(context, product, batch);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allProducts = ref.watch(productsProvider);
    final activeTab = ref.watch(stocksTabProvider);
    final selectedCategory = ref.watch(stocksCategoryFilterProvider);
    final selectedHealth = ref.watch(stocksHealthFilterProvider);
    final query = ref.watch(stocksSearchProvider).trim().toLowerCase();
    final movements = ref.watch(stockMovementsProvider);

    // Compute store-wide inventory KPIs in exact integer centavos
    final totalUnits = allProducts.fold<int>(0, (s, p) => s + p.stock);
    final totalValuationCentavos = allProducts.fold<int>(
      0,
      (s, p) => s + _productRetailValuationCentavos(p),
    );
    final lowStockProducts =
        allProducts.where((p) => p.active && p.stock > 0 && p.stock <= 5).toList();
    final outOfStockProducts =
        allProducts.where((p) => p.stock <= 0).toList();
    final expiringSoonProducts = allProducts
        .where(
          (p) => p.batches.any((b) {
            if (b.qtyRemaining <= 0) return false;
            final eff = b.effectiveStatus(p.shelfLifeHours);
            return eff == BatchStatus.expiringSoon ||
                eff == BatchStatus.expired;
          }),
        )
        .toList();
    final activeBatchesCount = allProducts.fold<int>(
      0,
      (s, p) => s + p.batches.where((b) => b.qtyRemaining > 0).length,
    );

    // Filter products for Levels & Batches tabs
    final filteredProducts = allProducts.where((p) {
      if (selectedCategory != null && p.category != selectedCategory) {
        return false;
      }
      switch (selectedHealth) {
        case 'Healthy':
          if (p.stock <= 5) return false;
        case 'Low Stock':
          if (p.stock <= 0 || p.stock > 5) return false;
        case 'Out of Stock':
          if (p.stock > 0) return false;
        case 'Near Expiry':
          if (!p.batches.any((b) {
            if (b.qtyRemaining <= 0) return false;
            final eff = b.effectiveStatus(p.shelfLifeHours);
            return eff == BatchStatus.expiringSoon ||
                eff == BatchStatus.expired;
          })) {
            return false;
          }
      }
      if (query.isNotEmpty) {
        final matchName = p.name.toLowerCase().contains(query);
        final matchCode = p.code.toLowerCase().contains(query);
        final matchCat = p.category.label.toLowerCase().contains(query);
        final matchBatch =
            p.batches.any((b) => b.batchId.toLowerCase().contains(query));
        if (!matchName && !matchCode && !matchCat && !matchBatch) return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompact = constraints.maxWidth < 980;

        final kpi1 = _StockKpiCard(
          title: 'TOTAL UNITS IN STOCK',
          value: '$totalUnits units',
          subtitle: 'Across ${allProducts.length} catalog products',
          icon: Icons.layers_rounded,
          accentColor: const Color(0xFF4F6B12),
          isSelected: selectedHealth == 'All',
          onTap: () {
            ref.read(stocksHealthFilterProvider.notifier).state = 'All';
          },
        );
        final kpi2 = _StockKpiCard(
          title: 'RETAIL STOCK VALUATION',
          value: formatPeso(totalValuationCentavos),
          subtitle: '$activeBatchesCount active FIFO batches on floor',
          icon: Icons.payments_rounded,
          accentColor: AppColors.maroon,
          isSelected: false,
          onTap: null,
        );
        final kpi3 = _StockKpiCard(
          title: 'LOW & OUT OF STOCK',
          value:
              '${lowStockProducts.length} Low • ${outOfStockProducts.length} Out',
          subtitle: 'Reorder threshold: ≤ 5 units remaining',
          icon: Icons.warning_amber_rounded,
          accentColor: const Color(0xFFED6C02),
          isSelected: selectedHealth == 'Low Stock' ||
              selectedHealth == 'Out of Stock',
          onTap: () {
            final cur = ref.read(stocksHealthFilterProvider);
            ref.read(stocksHealthFilterProvider.notifier).state =
                cur == 'Low Stock'
                    ? 'Out of Stock'
                    : (cur == 'Out of Stock' ? 'All' : 'Low Stock');
            if (activeTab == StocksPanelTab.movements) {
              ref.read(stocksTabProvider.notifier).state =
                  StocksPanelTab.levels;
            }
          },
        );
        final kpi4 = _StockKpiCard(
          title: 'NEAR EXPIRY BATCHES',
          value: '${expiringSoonProducts.length} products',
          subtitle: 'Prioritize FEFO/FIFO sale or pull',
          icon: Icons.hourglass_bottom_rounded,
          accentColor: const Color(0xFFB3261E),
          isSelected: selectedHealth == 'Near Expiry',
          onTap: () {
            final cur = ref.read(stocksHealthFilterProvider);
            ref.read(stocksHealthFilterProvider.notifier).state =
                cur == 'Near Expiry' ? 'All' : 'Near Expiry';
            if (activeTab == StocksPanelTab.movements) {
              ref.read(stocksTabProvider.notifier).state =
                  StocksPanelTab.batches;
            }
          },
        );

        final viewSwitcher = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .28),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withValues(alpha: .22),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tab in StocksPanelTab.values)
                _TabPillButton(
                  label: tab.label,
                  icon: switch (tab) {
                    StocksPanelTab.levels => Icons.inventory_2_rounded,
                    StocksPanelTab.batches => Icons.schedule_rounded,
                    StocksPanelTab.movements => Icons.receipt_long_rounded,
                  },
                  badgeCount: switch (tab) {
                    StocksPanelTab.levels => null,
                    StocksPanelTab.batches =>
                      expiringSoonProducts.isNotEmpty
                          ? expiringSoonProducts.length
                          : null,
                    StocksPanelTab.movements => movements.length,
                  },
                  selected: activeTab == tab,
                  onTap: () =>
                      ref.read(stocksTabProvider.notifier).state = tab,
                ),
            ],
          ),
        );

        return Scaffold(
          bottomNavigationBar:
              isPhone ? const AdminBottomNavBar(current: 'stocks') : null,
          body: AppBackground(
            child: Row(
              children: [
                if (!isPhone) const AdminRail(current: 'stocks'),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isPhone ? 12 : 36,
                      isPhone ? 10 : 18,
                      isPhone ? 12 : 36,
                      isPhone ? 10 : 20,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top Header Row — Balanced so Title & View Switcher never overflow on tablets
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: isPhone ? 20 : 26,
                              backgroundColor: Colors.white,
                              backgroundImage:
                                  const AssetImage('assets/images/logo.png'),
                            ),
                            SizedBox(width: isPhone ? 10 : 12),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Stocks & Batch Inventory',
                                      maxLines: 1,
                                      style: GoogleFonts.leagueSpartan(
                                        fontSize: isPhone ? 22 : 34,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        height: 1.05,
                                        shadows: const [
                                          Shadow(
                                            blurRadius: 6,
                                            color: Colors.black38,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'FIFO Baking Batch Tracking • Per-Variant Stock Control • Spoilage & Audit Ledger',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: .92),
                                      fontSize: isPhone ? 11 : 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!isCompact) ...[
                              const SizedBox(width: 14),
                              Flexible(
                                flex: 6,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: viewSwitcher,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (isCompact) ...[
                          const SizedBox(height: 8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: viewSwitcher,
                          ),
                        ],
                        SizedBox(height: isPhone ? 8 : 14),

                        // KPI Summary Row (4 Professional Cards — 2x2 on compact, 1x4 on desktop)
                        if (isCompact) ...[
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 8),
                              Expanded(child: kpi2),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: kpi3),
                              const SizedBox(width: 8),
                              Expanded(child: kpi4),
                            ],
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(child: kpi1),
                              const SizedBox(width: 12),
                              Expanded(child: kpi2),
                              const SizedBox(width: 12),
                              Expanded(child: kpi3),
                              const SizedBox(width: 12),
                              Expanded(child: kpi4),
                            ],
                          ),
                        SizedBox(height: isPhone ? 8 : 12),

                        // Two-Tier Filter Bar
                        _buildFilterToolbar(
                          allProducts: allProducts,
                          selectedCategory: selectedCategory,
                          selectedHealth: selectedHealth,
                          activeTab: activeTab,
                          lowCount: lowStockProducts.length,
                          outCount: outOfStockProducts.length,
                          expiringCount: expiringSoonProducts.length,
                        ),
                        SizedBox(height: isPhone ? 8 : 12),

                        // Main Tab Content Area
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, tabConstraints) {
                              final tabView = switch (activeTab) {
                                StocksPanelTab.levels => _buildStockLevelsTable(
                                    context,
                                    filteredProducts,
                                  ),
                                StocksPanelTab.batches => _buildFifoBatchesView(
                                    context,
                                    filteredProducts,
                                  ),
                                StocksPanelTab.movements =>
                                  _buildMovementLogView(
                                    context,
                                    movements,
                                    query,
                                  ),
                              };
                              if (tabConstraints.maxWidth >= 1160) {
                                return tabView;
                              }
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: 1160,
                                  height: tabConstraints.maxHeight,
                                  child: tabView,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterToolbar({
    required List<Product> allProducts,
    required ProductCategory? selectedCategory,
    required String selectedHealth,
    required StocksPanelTab activeTab,
    required int lowCount,
    required int outCount,
    required int expiringCount,
  }) {
    final movType = ref.watch(stocksMovementTypeFilterProvider);
    final hasActiveFilters = selectedCategory != null ||
        selectedHealth != 'All' ||
        movType != null ||
        ref.watch(stocksSearchProvider).isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Row 1: Category Filter Chips (or Movement Type chips in Movement Log tab)
        if (activeTab == StocksPanelTab.batches)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StocksCategoryChip(
                label: 'All Perishable Bakes',
                count: allProducts.where((p) => p.tracksFifoBatches).length,
                icon: Icons.bakery_dining_rounded,
                selected: selectedCategory == null ||
                    selectedCategory == ProductCategory.drinks,
                onTap: () => ref
                    .read(stocksCategoryFilterProvider.notifier)
                    .state = null,
              ),
              for (final cat in ProductCategory.values.where(
                (c) => c.isPerishableBatchTracked,
              ))
                _StocksCategoryChip(
                  label: cat.label,
                  count: allProducts.where((p) => p.category == cat).length,
                  icon: switch (cat) {
                    ProductCategory.cakes => Icons.cake_rounded,
                    ProductCategory.breadPastry => Icons.bakery_dining_rounded,
                    ProductCategory.drinks => Icons.local_cafe_rounded,
                  },
                  selected: selectedCategory == cat,
                  onTap: () => ref
                      .read(stocksCategoryFilterProvider.notifier)
                      .state = cat,
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6.5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .28),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .22),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_cafe_rounded,
                      size: 14,
                      color: Colors.white70,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Drinks: Made-to-Order (Prepared Fresh • Non-Perishable Batch)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          )
        else if (activeTab == StocksPanelTab.levels)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StocksCategoryChip(
                label: 'All Categories',
                count: allProducts.length,
                icon: Icons.grid_view_rounded,
                selected: selectedCategory == null,
                onTap: () => ref
                    .read(stocksCategoryFilterProvider.notifier)
                    .state = null,
              ),
              for (final cat in ProductCategory.values)
                _StocksCategoryChip(
                  label: cat.label,
                  count: allProducts.where((p) => p.category == cat).length,
                  icon: switch (cat) {
                    ProductCategory.cakes => Icons.cake_rounded,
                    ProductCategory.breadPastry => Icons.bakery_dining_rounded,
                    ProductCategory.drinks => Icons.local_cafe_rounded,
                  },
                  selected: selectedCategory == cat,
                  onTap: () => ref
                      .read(stocksCategoryFilterProvider.notifier)
                      .state = cat,
                ),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StocksCategoryChip(
                label: 'All Movements',
                count: ref.watch(stockMovementsProvider).length,
                icon: Icons.list_alt_rounded,
                selected: movType == null,
                onTap: () => ref
                    .read(stocksMovementTypeFilterProvider.notifier)
                    .state = null,
              ),
              for (final t in StockMovementType.values)
                _StocksCategoryChip(
                  label: t.label,
                  count: ref
                      .watch(stockMovementsProvider)
                      .where((m) => m.type == t)
                      .length,
                  icon: t.isAddition
                      ? Icons.add_circle_outline_rounded
                      : Icons.remove_circle_outline_rounded,
                  selected: movType == t,
                  onTap: () => ref
                      .read(stocksMovementTypeFilterProvider.notifier)
                      .state = t,
                ),
            ],
          ),
        const SizedBox(height: 8),

        // Row 2: Expanded Search Bar + Stock Health Filter Dropdown + Reset
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) =>
                      ref.read(stocksSearchProvider.notifier).state = v,
                  decoration: InputDecoration(
                    hintText: activeTab == StocksPanelTab.movements
                        ? 'Search movements by product, batch ID, code, or reason...'
                        : 'Search inventory by product name, SKU code, or FIFO batch ID (e.g. BTH-2610)...',
                    hintStyle: const TextStyle(fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: ref.watch(stocksSearchProvider).isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(stocksSearchProvider.notifier).state =
                                  '';
                            },
                          )
                        : null,
                    fillColor: Colors.white.withValues(alpha: .95),
                    filled: true,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            if (activeTab != StocksPanelTab.movements) ...[
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                tooltip: 'Filter by stock health',
                position: PopupMenuPosition.under,
                onSelected: (val) =>
                    ref.read(stocksHealthFilterProvider.notifier).state = val,
                itemBuilder: (ctx) => [
                  _buildHealthMenuItem(
                    'All',
                    'All Stock Levels',
                    allProducts.length,
                    Colors.blueGrey,
                  ),
                  _buildHealthMenuItem(
                    'Healthy',
                    'Healthy (> 5 units)',
                    allProducts.where((p) => p.stock > 5).length,
                    const Color(0xFF4F6B12),
                  ),
                  _buildHealthMenuItem(
                    'Low Stock',
                    'Low Stock (1–5 units)',
                    lowCount,
                    const Color(0xFFED6C02),
                  ),
                  _buildHealthMenuItem(
                    'Out of Stock',
                    'Out of Stock (0 units)',
                    outCount,
                    const Color(0xFFD32F2F),
                  ),
                  _buildHealthMenuItem(
                    'Near Expiry',
                    'Expiring Soon Batch',
                    expiringCount,
                    const Color(0xFFB3261E),
                  ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: selectedHealth == 'All'
                        ? Colors.white.withValues(alpha: .95)
                        : AppColors.maroon,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.filter_list_rounded,
                        size: 16,
                        color: selectedHealth == 'All'
                            ? AppColors.maroon
                            : Colors.white,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        selectedHealth == 'All'
                            ? 'Stock Health: All'
                            : 'Health: $selectedHealth',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: selectedHealth == 'All'
                              ? AppColors.maroon
                              : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: selectedHealth == 'All'
                            ? AppColors.maroon
                            : Colors.white,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (hasActiveFilters) ...[
              const SizedBox(width: 8),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black26,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  _searchController.clear();
                  ref.read(stocksSearchProvider.notifier).state = '';
                  ref.read(stocksCategoryFilterProvider.notifier).state = null;
                  ref.read(stocksHealthFilterProvider.notifier).state = 'All';
                  ref.read(stocksMovementTypeFilterProvider.notifier).state =
                      null;
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text(
                  'Reset',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  PopupMenuItem<String> _buildHealthMenuItem(
    String value,
    String label,
    int count,
    Color dotColor,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: dotColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: dotColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockLevelsTable(
    BuildContext context,
    List<Product> products,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8).withValues(alpha: .97),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFD99A5B).withValues(alpha: .45),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Table Column Headers
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF3E5D8),
              borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 26,
                  child: Text(
                    'PRODUCT & SKU',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 24,
                  child: Text(
                    'VARIANT / OPTION STOCK',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: Text(
                    'ACTIVE FIFO BATCH & SHELF-LIFE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 13,
                  child: Text(
                    'STOCK & VALUE',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                SizedBox(width: 14),
                SizedBox(
                  width: 215,
                  child: Text(
                    'STOCK OPERATIONS',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2CBB8)),

          // Product Rows
          Expanded(
            child: products.isEmpty
                ? _buildEmptyState(
                    'No products match your current stock filters.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: products.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF0E4D8)),
                    itemBuilder: (context, index) {
                      final p = products[index];
                      final batch = p.activeBatch;
                      final valCentavos = _productRetailValuationCentavos(p);
                      final hasExpiring = p.batches.any((b) =>
                          b.qtyRemaining > 0 &&
                          b.effectiveStatus(p.shelfLifeHours) ==
                              BatchStatus.expiringSoon);

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            // 1. Product Image + Name + SKU + Category
                            Expanded(
                              flex: 26,
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: ProductImageView(
                                      imagePath: p.imageAsset,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF2B1912),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEAD8C8),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                p.code,
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.maroon,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              p.category.label,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 2. Variant / Option Breakdown Pills
                            Expanded(
                              flex: 24,
                              child: p.tracksVariantStock
                                  ? Wrap(
                                      spacing: 6,
                                      runSpacing: 5,
                                      children: [
                                        for (final opt in p.options)
                                          _VariantStockPill(
                                            label: opt.label,
                                            stock: opt.stock ?? 0,
                                          ),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF3ECE6),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: Colors.black12,
                                            ),
                                          ),
                                          child: Text(
                                            p.isMadeToOrder
                                                ? 'Made-to-Order (${p.options.length} Hot/Cold Sizes)'
                                                : 'Shared Pool (${p.options.length} sizes)',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),

                            // 3. Active FIFO Batch & Shelf-Life (or Made-to-Order Indicator for Drinks)
                            Expanded(
                              flex: 22,
                              child: p.isMadeToOrder
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                        horizontal: 4,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFEAD8C8),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: AppColors.maroon
                                                        .withValues(alpha: .25),
                                                  ),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.local_cafe_rounded,
                                                      size: 12,
                                                      color: AppColors.maroon,
                                                    ),
                                                    SizedBox(width: 4),
                                                    Text(
                                                      'Made-to-Order • Fresh Cup',
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: AppColors.maroon,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          const Text(
                                            'Prepared on order • Non-perishable cup quota',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () =>
                                          _openBatchInspectorDialog(context, p),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                          horizontal: 4,
                                        ),
                                        child: batch == null
                                            ? const Text(
                                                'No active batch',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black45,
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              )
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        Icons.qr_code_2_rounded,
                                                        size: 14,
                                                        color: AppColors.maroon,
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Flexible(
                                                        child: Text(
                                                          batch.batchId,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: AppColors
                                                                .maroon,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      _BatchStatusBadge(
                                                        status: hasExpiring
                                                            ? BatchStatus
                                                                .expiringSoon
                                                            : batch
                                                                .effectiveStatus(
                                                                p.shelfLifeHours,
                                                              ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    '${batch.shelfLifeCountdownLabel(p.shelfLifeHours)} • ${p.fifoOrderedActiveBatches.length} active batch(es)',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: Colors.black54,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                      ),
                                    ),
                            ),

                            // 4. Total Stock & Valuation
                            Expanded(
                              flex: 13,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _StockCountBadge(stock: p.stock),
                                  const SizedBox(height: 3),
                                  Text(
                                    formatPeso(valCentavos),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),

                            // 5. Action Buttons (+ Bake / Restock, Adjust / Write-Off, Batches)
                            SizedBox(
                              width: 215,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    // + Bake / Restock Button
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF4F6B12),
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _openRestockDialog(context, p),
                                      icon: const Icon(
                                        Icons.add_business_rounded,
                                        size: 14,
                                      ),
                                      label: const Text(
                                        'Restock',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    // Adjust / Spoilage Write-Off Button
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFB3261E),
                                        backgroundColor:
                                            const Color(0xFFFDECEA),
                                        side: const BorderSide(
                                          color: Color(0xFFF5C2C0),
                                        ),
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _openAdjustStockDialog(context, p),
                                      icon: const Icon(
                                        Icons.tune_rounded,
                                        size: 14,
                                      ),
                                      label: const Text(
                                        'Adjust',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    if (p.tracksFifoBatches)
                                      IconButton(
                                        tooltip: 'Inspect FIFO Batches',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            _openBatchInspectorDialog(
                                                context, p),
                                        icon: const Icon(
                                          Icons.history_edu_rounded,
                                          size: 18,
                                          color: AppColors.brown,
                                        ),
                                      )
                                    else
                                      const SizedBox(width: 32),
                                  ],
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
    );
  }

  Widget _buildFifoBatchesView(
    BuildContext context,
    List<Product> filteredProducts,
  ) {
    final now = DateTime.now();
    final batchItems = <({Product product, ProductBatch batch})>[];
    for (final p in filteredProducts) {
      if (!p.tracksFifoBatches) continue;
      for (final b in p.batches) {
        batchItems.add((product: p, batch: b));
      }
    }

    // Accurate FEFO / FIFO priority sorting:
    // 0: Expired with stock still remaining (urgent pull needed)
    // 1: Expiring Soon with stock remaining (sell first or pull)
    // 2: Fresh with stock remaining (ordered by remaining shelf-life / oldest bake first)
    // 3: Closed / Depleted / Pulled batches
    batchItems.sort((a, b) {
      int rank(Product p, ProductBatch batch) {
        final eff = batch.effectiveStatus(p.shelfLifeHours, now: now);
        if (batch.qtyRemaining > 0 && eff == BatchStatus.expired) return 0;
        if (batch.qtyRemaining > 0 && eff == BatchStatus.expiringSoon) return 1;
        if (batch.qtyRemaining > 0 && eff == BatchStatus.fresh) return 2;
        return 3;
      }

      final r = rank(a.product, a.batch).compareTo(rank(b.product, b.batch));
      if (r != 0) return r;
      final aRem =
          a.batch.remainingShelfLife(a.product.shelfLifeHours, now: now);
      final bRem =
          b.batch.remainingShelfLife(b.product.shelfLifeHours, now: now);
      return aRem.compareTo(bRem);
    });

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8).withValues(alpha: .97),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFD99A5B).withValues(alpha: .45),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF3E5D8),
              borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 19,
                  child: Text(
                    'BATCH ID & FIFO QUEUE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: Text(
                    'PRODUCT',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 25,
                  child: Text(
                    'SHELF-LIFE COUNTDOWN & EXPIRY',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 16,
                  child: Text(
                    'BATCH BALANCE & VALUE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                SizedBox(
                  width: 215,
                  child: Text(
                    'BATCH ACTIONS',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2CBB8)),
          Expanded(
            child: batchItems.isEmpty
                ? _buildEmptyState('No FIFO batches match your current filter.')
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: batchItems.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF0E4D8)),
                    itemBuilder: (context, index) {
                      final entry = batchItems[index];
                      final p = entry.product;
                      final b = entry.batch;
                      final expDate = b.expiresAtHours(p.shelfLifeHours);
                      final effStatus =
                          b.effectiveStatus(p.shelfLifeHours, now: now);
                      final freshness =
                          b.freshnessRatio(p.shelfLifeHours, now: now);
                      final countdownLabel = b.shelfLifeCountdownLabel(
                        p.shelfLifeHours,
                        now: now,
                      );
                      final fifoRank = p.fifoQueueRank(b.batchId);
                      final stockRatio = b.qtyBaked > 0
                          ? (b.qtyRemaining / b.qtyBaked).clamp(0.0, 1.0)
                          : 0.0;
                      final batchValueCentavos =
                          b.qtyRemaining * p.lowestPriceCentavos;

                      final freshnessColor = switch (effStatus) {
                        BatchStatus.fresh => const Color(0xFF2E7D32),
                        BatchStatus.expiringSoon => const Color(0xFFE65100),
                        BatchStatus.expired => const Color(0xFFB3261E),
                        BatchStatus.depleted => Colors.black45,
                      };

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            // 1. Batch ID, Status & FIFO Priority Rank
                            Expanded(
                              flex: 19,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 15,
                                        color: AppColors.maroon,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          b.batchId,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      _BatchStatusBadge(status: effStatus),
                                      if (fifoRank != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: fifoRank == 1
                                                ? const Color(0xFF4F6B12)
                                                    .withValues(alpha: .14)
                                                : const Color(0xFFEAD8C8),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: fifoRank == 1
                                                  ? const Color(0xFF4F6B12)
                                                      .withValues(alpha: .4)
                                                  : Colors.black12,
                                            ),
                                          ),
                                          child: Text(
                                            fifoRank == 1
                                                ? 'FIFO #1 • SELL FIRST'
                                                : 'FIFO #$fifoRank • QUEUED',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w900,
                                              color: fifoRank == 1
                                                  ? const Color(0xFF2E5205)
                                                  : const Color(0xFF4A2E2E),
                                            ),
                                          ),
                                        ),
                                      if (b.manualFreshOverride &&
                                          effStatus == BatchStatus.fresh)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEDF7ED),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: const Color(0xFF2E7D32)
                                                  .withValues(alpha: .35),
                                            ),
                                          ),
                                          child: const Text(
                                            '✓ VERIFIED',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w900,
                                              color: Color(0xFF2E7D32),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            // 2. Product Info
                            Expanded(
                              flex: 22,
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: ProductImageView(
                                      imagePath: p.imageAsset,
                                      width: 40,
                                      height: 40,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${p.code} • ${p.category.label} (${p.shelfLifeHours}h max)',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.black54,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 3. Exact Shelf-Life Countdown & Freshness Progress
                            Expanded(
                              flex: 25,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          effStatus == BatchStatus.expiringSoon ||
                                                  effStatus ==
                                                      BatchStatus.expired
                                              ? Icons.hourglass_bottom_rounded
                                              : Icons.schedule_rounded,
                                          size: 13.5,
                                          color: freshnessColor,
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            '$countdownLabel (${(freshness * 100).round()}% fresh)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: freshnessColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(5),
                                      child: LinearProgressIndicator(
                                        value: freshness,
                                        minHeight: 5.5,
                                        backgroundColor:
                                            const Color(0xFFEAD8C8),
                                        color: freshnessColor,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      b.qualityNote != null &&
                                              b.qualityNote!.isNotEmpty
                                          ? 'Baked: ${_formatTimestamp(b.bakedAt)} → Exp: ${_formatTimestamp(expDate)} • ${b.qualityNote}'
                                          : 'Baked: ${_formatTimestamp(b.bakedAt)} → Exp: ${_formatTimestamp(expDate)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.black54,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 4. Remaining / Baked Units & Value
                            Expanded(
                              flex: 16,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${b.qtyRemaining} / ${b.qtyBaked} units left',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Batch Value: ${formatPeso(batchValueCentavos)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black54,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(5),
                                      child: LinearProgressIndicator(
                                        value: stockRatio,
                                        minHeight: 5.5,
                                        backgroundColor:
                                            const Color(0xFFEAD8C8),
                                        color: AppColors.maroon,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 5. Professional Batch Actions (Flag / Unflag & Pull Batch)
                            SizedBox(
                              width: 215,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                  if (b.qtyRemaining > 0 &&
                                      effStatus == BatchStatus.fresh)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFE65100),
                                        backgroundColor:
                                            const Color(0xFFFFF8F0),
                                        side: const BorderSide(
                                          color: Color(0xFFFFCC80),
                                          width: 1.2,
                                        ),
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _confirmToggleBatchStatus(
                                        context,
                                        p,
                                        b,
                                        BatchStatus.expiringSoon,
                                      ),
                                      icon: const Icon(
                                        Icons.warning_amber_rounded,
                                        size: 13.5,
                                      ),
                                      label: const Text(
                                        'Flag Expiry',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    )
                                  else if (b.qtyRemaining > 0 &&
                                      effStatus == BatchStatus.expiringSoon)
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFF2E7D32),
                                        backgroundColor:
                                            const Color(0xFFEDF7ED),
                                        side: const BorderSide(
                                          color: Color(0xFFA5D6A7),
                                          width: 1.2,
                                        ),
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _confirmToggleBatchStatus(
                                        context,
                                        p,
                                        b,
                                        BatchStatus.fresh,
                                      ),
                                      icon: const Icon(
                                        Icons.verified_rounded,
                                        size: 13.5,
                                      ),
                                      label: const Text(
                                        'Set Fresh',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  if (b.qtyRemaining > 0) ...[
                                    const SizedBox(width: 6),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFFB3261E),
                                        foregroundColor: Colors.white,
                                        elevation: 1,
                                        shadowColor: const Color(0xFFB3261E)
                                            .withValues(alpha: .35),
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 6,
                                        ),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _confirmPullBatch(context, p, b),
                                      icon: const Icon(
                                        Icons.output_rounded,
                                        size: 14,
                                      ),
                                      label: const Text(
                                        'Pull Batch',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ] else
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEEEEEE),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        b.status == BatchStatus.expired
                                            ? 'Pulled / Closed'
                                            : 'Sold Out',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black45,
                                        ),
                                      ),
                                    ),
                                  ],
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
    );
  }

  Future<void> _confirmToggleBatchStatus(
    BuildContext context,
    Product product,
    ProductBatch batch,
    BatchStatus targetStatus,
  ) async {
    final result = await showDialog<_BatchFreshnessResult>(
      context: context,
      builder: (_) => _BatchFreshnessDialog(
        product: product,
        batch: batch,
        targetStatus: targetStatus,
      ),
    );

    if (result == null || !context.mounted) return;

    final isFlagging = targetStatus == BatchStatus.expiringSoon;
    await showPosSuccessDialog(
      context: context,
      title: isFlagging
          ? 'Batch Flagged as Near Expiry!'
          : 'Batch Verified & Restored to Fresh!',
      badgeText:
          isFlagging ? 'FEFO SELL-FIRST PRIORITY' : 'QUALITY VERIFIED FRESH',
      productName: result.product.name,
      imageAsset: result.product.imageAsset,
      icon: isFlagging ? Icons.warning_amber_rounded : Icons.verified_rounded,
      accentColor:
          isFlagging ? const Color(0xFFE65100) : const Color(0xFF2E7D32),
      highlight: isFlagging
          ? 'Batch ${batch.batchId} promoted to FIFO #1 (Sell First)'
          : 'Batch ${batch.batchId} marked Fresh${result.extendedHours > 0 ? " (+${result.extendedHours}h chiller extension)" : ""}',
      details: [
        'Batch Units: ${batch.qtyRemaining} / ${batch.qtyBaked} units on hand',
        'Inspection Reason: ${result.reasonNote}',
        if (isFlagging)
          'Cashier POS & Near-Expiry Alerts: Active'
        else
          'Near-Expiry Warning Cleared • Normal FIFO Queue Restored',
      ],
    );
  }

  Future<void> _confirmPullBatch(
    BuildContext context,
    Product product,
    ProductBatch batch,
  ) async {
    final result = await showDialog<_BatchPullResult>(
      context: context,
      builder: (_) => _BatchPullDialog(
        product: product,
        batch: batch,
      ),
    );

    if (result == null || !context.mounted) return;

    await showPosSuccessDialog(
      context: context,
      title: result.isFullPull
          ? 'Full Batch Pulled & Written Off!'
          : 'Partial Batch Pull Recorded!',
      badgeText: result.movement.type.label.toUpperCase(),
      productName: result.product.name,
      imageAsset: result.product.imageAsset,
      icon: Icons.output_rounded,
      accentColor: const Color(0xFFB3261E),
      highlight:
          '${result.movement.qtyDelta} units pulled from ${batch.batchId}${result.movement.variantLabel != null ? " (${result.movement.variantLabel})" : ""}',
      details: [
        'Store Stock Balance: ${result.movement.previousStock} → ${result.movement.newStock} units',
        'Batch Remaining: ${result.remainingBatchUnits} / ${batch.qtyBaked} units',
        'Write-off Valuation: ${formatPeso(result.movement.totalValueImpactCentavos)}',
        'Audit Ledger ID: ${result.movement.movementId}',
      ],
    );
  }

  Widget _buildMovementLogView(
    BuildContext context,
    List<StockMovementLog> movements,
    String query,
  ) {
    final movType = ref.watch(stocksMovementTypeFilterProvider);
    final filtered = movements.where((m) {
      if (movType != null && m.type != movType) return false;
      if (query.isNotEmpty) {
        final matchProd = m.productName.toLowerCase().contains(query);
        final matchCode = m.productCode.toLowerCase().contains(query);
        final matchBatch =
            (m.batchId ?? '').toLowerCase().contains(query);
        final matchNotes = m.notes.toLowerCase().contains(query);
        final matchId = m.movementId.toLowerCase().contains(query);
        if (!matchProd &&
            !matchCode &&
            !matchBatch &&
            !matchNotes &&
            !matchId) {
          return false;
        }
      }
      return true;
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF8).withValues(alpha: .97),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFD99A5B).withValues(alpha: .45),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF3E5D8),
              borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 16,
                  child: Text(
                    'AUDIT ID & TIME',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: Text(
                    'PRODUCT & VARIANT',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 18,
                  child: Text(
                    'MOVEMENT TYPE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 16,
                  child: Text(
                    'QTY DELTA & BALANCE',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
                Expanded(
                  flex: 28,
                  child: Text(
                    'VALUE IMPACT & AUDIT NOTES',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.maroon,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2CBB8)),
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState('No inventory movement records found.')
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF0E4D8)),
                    itemBuilder: (context, index) {
                      final m = filtered[index];
                      final isAdd = m.qtyDelta > 0;
                      final badgeColor = isAdd
                          ? const Color(0xFF4F6B12)
                          : const Color(0xFFB3261E);

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 16,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.movementId,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.maroon,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _formatTimestamp(m.timestamp),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 22,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.productName,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      m.productCode,
                                      if (m.variantLabel != null)
                                        m.variantLabel!,
                                      if (m.batchId != null) m.batchId!,
                                    ].join(' • '),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 18,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeColor.withValues(alpha: .12),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color:
                                            badgeColor.withValues(alpha: .35),
                                      ),
                                    ),
                                    child: Text(
                                      m.type.label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 16,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${isAdd ? "+" : ""}${m.qtyDelta} units',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: badgeColor,
                                    ),
                                  ),
                                  Text(
                                    '${m.previousStock} → ${m.newStock} in stock',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 28,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${isAdd ? "+" : "-"}${formatPeso(m.totalValueImpactCentavos)} • By ${m.performedBy}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  if (m.notes.isNotEmpty)
                                    Text(
                                      m.notes,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.black54,
                                      ),
                                    ),
                                ],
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
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 46,
            color: AppColors.brown.withValues(alpha: .45),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTimestamp(DateTime dt) {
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
  final m = months[dt.month - 1];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  final min = dt.minute.toString().padLeft(2, '0');
  return '$m ${dt.day}, $h:$min $ampm';
}

class _TabPillButton extends StatelessWidget {
  const _TabPillButton({
    required this.label,
    required this.icon,
    this.badgeCount,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int? badgeCount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.maroon : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
            if (badgeCount != null) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: .22)
                      : Colors.black26,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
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

class _StockKpiCard extends StatelessWidget {
  const _StockKpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.isSelected,
    this.onTap,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBF8).withValues(alpha: .95),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected
                  ? accentColor
                  : const Color(0xFFD99A5B).withValues(alpha: .45),
              width: isSelected ? 2.2 : 1.2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: accentColor,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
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
      ),
    );
  }
}

class _StocksCategoryChip extends StatelessWidget {
  const _StocksCategoryChip({
    required this.label,
    required this.count,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.maroon
              : Colors.white.withValues(alpha: .92),
          borderRadius: BorderRadius.circular(18),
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
              icon,
              size: 15,
              color: selected ? Colors.white : AppColors.maroon,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppColors.maroon,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: .22)
                    : const Color(0xFFEAD8C8),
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
        ),
      ),
    );
  }
}

class _VariantStockPill extends StatelessWidget {
  const _VariantStockPill({
    required this.label,
    required this.stock,
  });

  final String label;
  final int stock;

  @override
  Widget build(BuildContext context) {
    final isOut = stock <= 0;
    final isLow = stock > 0 && stock <= 3;
    final bgColor = isOut
        ? const Color(0xFFFDECEA)
        : (isLow ? const Color(0xFFFFF3E0) : const Color(0xFFEDF7ED));
    final textColor = isOut
        ? const Color(0xFFB3261E)
        : (isLow ? const Color(0xFFE65100) : const Color(0xFF2E7D32));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: textColor.withValues(alpha: .3)),
      ),
      child: Text(
        '$label: $stock',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }
}

class _BatchStatusBadge extends StatelessWidget {
  const _BatchStatusBadge({required this.status});

  final BatchStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, bg) = switch (status) {
      BatchStatus.fresh => (const Color(0xFF2E7D32), const Color(0xFFEDF7ED)),
      BatchStatus.expiringSoon => (
          const Color(0xFFE65100),
          const Color(0xFFFFF3E0)
        ),
      BatchStatus.expired => (
          const Color(0xFFB3261E),
          const Color(0xFFFDECEA)
        ),
      BatchStatus.depleted => (Colors.black54, const Color(0xFFEEEEEE)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _StockCountBadge extends StatelessWidget {
  const _StockCountBadge({required this.stock});

  final int stock;

  @override
  Widget build(BuildContext context) {
    final isOut = stock <= 0;
    final isLow = stock > 0 && stock <= 5;
    final color = isOut
        ? const Color(0xFFB3261E)
        : (isLow ? const Color(0xFFED6C02) : const Color(0xFF2E7D32));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$stock units',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}

class _StockAdjustResult {
  const _StockAdjustResult({
    required this.product,
    required this.movement,
  });

  final Product product;
  final StockMovementLog movement;
}

class _StockAdjustmentDialog extends ConsumerStatefulWidget {
  const _StockAdjustmentDialog({required this.product});

  final Product product;

  @override
  ConsumerState<_StockAdjustmentDialog> createState() =>
      _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState
    extends ConsumerState<_StockAdjustmentDialog> {
  final _qtyController = TextEditingController(text: '1');
  final _notesController = TextEditingController();
  StockMovementType _selectedType = StockMovementType.spoilage;
  ProductVariant? _selectedVariant;
  String? _selectedBatchId;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p.tracksVariantStock && p.options.isNotEmpty) {
      _selectedVariant = p.firstAvailableOption ?? p.options.first;
    }
    _selectedBatchId = p.activeBatch?.batchId;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _submit() {
    final rawQty = int.tryParse(_qtyController.text.trim()) ?? 0;
    if (rawQty <= 0) return;

    final p = widget.product;
    final currentStock =
        _selectedVariant != null ? p.stockFor(_selectedVariant!) : p.stock;

    final isAdd = _selectedType.isAddition;
    final effectiveQty = isAdd ? rawQty : rawQty.clamp(0, currentStock);
    if (effectiveQty <= 0) return;

    final user = ref.read(authControllerProvider).valueOrNull;
    final actor = user?.username ?? 'Admin';

    if (isAdd) {
      ref.read(productsProvider.notifier).restoreStock(
            p.id,
            effectiveQty,
            batchId: _selectedBatchId,
            variantLabel: _selectedVariant?.label,
          );
    } else {
      ref.read(productsProvider.notifier).deductStock(
            p.id,
            effectiveQty,
            preferredBatchId: _selectedBatchId,
            variantLabel: _selectedVariant?.label,
          );
    }

    final updated = ref.read(productsProvider).firstWhere(
          (item) => item.id == p.id,
          orElse: () => p,
        );

    final newStock = _selectedVariant != null
        ? updated.stockFor(_selectedVariant!)
        : updated.stock;

    final movement = ref.read(stockMovementsProvider.notifier).recordMovement(
          product: updated,
          variantLabel: _selectedVariant?.label,
          batchId: _selectedBatchId,
          type: _selectedType,
          qtyDelta: isAdd ? effectiveQty : -effectiveQty,
          previousStock: currentStock,
          newStock: newStock,
          performedBy: actor,
          notes: _notesController.text.trim().isEmpty
              ? _selectedType.label
              : _notesController.text.trim(),
        );

    Navigator.pop(
      context,
      _StockAdjustResult(product: updated, movement: movement),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final currentStock =
        _selectedVariant != null ? p.stockFor(_selectedVariant!) : p.stock;
    final activeBatches = p.batches.where((b) => b.qtyRemaining > 0).toList();

    final adjustmentTypes = [
      StockMovementType.spoilage,
      StockMovementType.damaged,
      StockMovementType.qualityPull,
      StockMovementType.auditLoss,
      StockMovementType.auditSurplus,
    ];

    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFB3261E).withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.fact_check_rounded,
                      color: Color(0xFFB3261E),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stock Adjustment & Write-Off',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          '${p.name} (${p.code})',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 14),

              const Text(
                'Adjustment Reason / Classification:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in adjustmentTypes)
                    ChoiceChip(
                      selected: _selectedType == t,
                      selectedColor: t.isAddition
                          ? const Color(0xFFEDF7ED)
                          : const Color(0xFFFDECEA),
                      onSelected: (_) => setState(() => _selectedType = t),
                      label: Text(
                        t.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: _selectedType == t
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: _selectedType == t
                              ? (t.isAddition
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFFB3261E))
                              : Colors.black87,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              if (p.tracksVariantStock) ...[
                const Text(
                  'Target Variant / Option:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in p.options)
                      ChoiceChip(
                        selected: _selectedVariant == opt,
                        selectedColor: const Color(0xFFEAD8C8),
                        onSelected: (_) =>
                            setState(() => _selectedVariant = opt),
                        label: Text(
                          '${opt.label} (${opt.stock ?? 0} in stock)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedVariant == opt
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              if (activeBatches.isNotEmpty) ...[
                const Text(
                  'Target FIFO Batch:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in activeBatches)
                      ChoiceChip(
                        selected: _selectedBatchId == b.batchId,
                        selectedColor: const Color(0xFFEAD8C8),
                        onSelected: (_) =>
                            setState(() => _selectedBatchId = b.batchId),
                        label: Text(
                          '${b.batchId} (${b.qtyRemaining} rem • ${b.status.label})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],

              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedType.isAddition
                              ? 'Units to Add (+):'
                              : 'Units to Deduct (-):',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _qtyController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFDCC7B4)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFFDCC7B4)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.maroon,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5D2C0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'Current Available',
                          style: TextStyle(fontSize: 11, color: Colors.black54),
                        ),
                        Text(
                          '$currentStock units',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.maroon,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              const Text(
                'Audit Remarks / Reason Note:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _notesController,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'e.g., End-of-day pastry display pull, damaged box, or physical count adjustment...',
                  hintStyle:
                      const TextStyle(fontSize: 12, color: Colors.black45),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.maroon,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: AppColors.maroon,
                        side: const BorderSide(color: Color(0xFFD0B8A4)),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: _selectedType.isAddition
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFB3261E),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed:
                          (!_selectedType.isAddition && currentStock <= 0)
                              ? null
                              : _submit,
                      child: Text(
                        _selectedType.isAddition
                            ? 'Record Stock Surplus'
                            : 'Confirm Write-Off',
                      ),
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

class _BatchPullResult {
  const _BatchPullResult({
    required this.product,
    required this.movement,
    required this.isFullPull,
    required this.remainingBatchUnits,
  });

  final Product product;
  final StockMovementLog movement;
  final bool isFullPull;
  final int remainingBatchUnits;
}

class _BatchPullDialog extends ConsumerStatefulWidget {
  const _BatchPullDialog({
    required this.product,
    required this.batch,
  });

  final Product product;
  final ProductBatch batch;

  @override
  ConsumerState<_BatchPullDialog> createState() => _BatchPullDialogState();
}

class _BatchPullDialogState extends ConsumerState<_BatchPullDialog> {
  bool _isFullPull = true;
  late final TextEditingController _qtyController;
  final _notesController = TextEditingController();
  StockMovementType _selectedReason = StockMovementType.spoilage;
  ProductVariant? _selectedVariant;

  int get _maxPullable {
    final p = widget.product;
    final b = widget.batch;
    if (_selectedVariant != null && p.tracksVariantStock) {
      final varStock = p.stockFor(_selectedVariant!);
      if (varStock > 0) {
        return b.qtyRemaining < varStock ? b.qtyRemaining : varStock;
      }
    }
    return b.qtyRemaining < p.stock ? b.qtyRemaining : p.stock;
  }

  int get _plannedPullQty {
    final max = _maxPullable;
    if (max <= 0) return 0;
    if (_isFullPull) return max;
    final parsed = int.tryParse(_qtyController.text.trim()) ?? 1;
    return parsed.clamp(1, max);
  }

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    if (p.tracksVariantStock && p.options.isNotEmpty) {
      _selectedVariant = p.firstAvailableOption ?? p.options.first;
    }
    _qtyController = TextEditingController(text: '${widget.batch.qtyRemaining}');
    _qtyController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _stepQty(int delta) {
    final max = _maxPullable;
    if (max <= 0) return;
    final cur = int.tryParse(_qtyController.text.trim()) ?? 1;
    final next = (cur + delta).clamp(1, max);
    setState(() {
      _isFullPull = next == max;
      _qtyController.text = '$next';
    });
  }

  void _submit() {
    final pullQty = _plannedPullQty;
    if (pullQty <= 0) return;

    final p = widget.product;
    final b = widget.batch;
    final prevStoreStock = p.stock;
    final user = ref.read(authControllerProvider).valueOrNull;
    final actor = user?.username ?? 'Admin';

    final deducted = ref.read(productsProvider.notifier).disposeBatch(
          p.id,
          b.batchId,
          qtyToPull: _isFullPull ? null : pullQty,
          variantLabel: _selectedVariant?.label,
        );
    if (deducted <= 0) return;

    final updated = ref.read(productsProvider).firstWhere(
          (item) => item.id == p.id,
          orElse: () => p,
        );

    final updatedBatch = updated.batches.firstWhere(
      (item) => item.batchId == b.batchId,
      orElse: () => b.copyWith(qtyRemaining: 0, status: BatchStatus.expired),
    );

    final isFull = updatedBatch.qtyRemaining == 0;
    final defaultNote = isFull
        ? 'Full FIFO batch pull (${b.batchId}) — ${_selectedReason.label}.'
        : 'Partial FIFO batch pull ($deducted of ${b.qtyRemaining} units from ${b.batchId}) — ${_selectedReason.label}.';

    final movement = ref.read(stockMovementsProvider.notifier).recordMovement(
          product: updated,
          variantLabel: _selectedVariant?.label,
          batchId: b.batchId,
          type: _selectedReason,
          qtyDelta: -deducted,
          previousStock: prevStoreStock,
          newStock: updated.stock,
          performedBy: actor,
          notes: _notesController.text.trim().isEmpty
              ? defaultNote
              : _notesController.text.trim(),
        );

    Navigator.pop(
      context,
      _BatchPullResult(
        product: updated,
        movement: movement,
        isFullPull: isFull,
        remainingBatchUnits: updatedBatch.qtyRemaining,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final b = widget.batch;
    final expDate = b.expiresAtHours(p.shelfLifeHours);
    final effStatus = b.effectiveStatus(p.shelfLifeHours);
    final countdown = b.shelfLifeCountdownLabel(p.shelfLifeHours);
    final freshnessRatio = b.freshnessRatio(p.shelfLifeHours).clamp(0.0, 1.0);
    final fifoRank = p.fifoQueueRank(b.batchId);
    final pullQty = _plannedPullQty;
    final maxPull = _maxPullable;
    final unitPriceCentavos =
        _selectedVariant?.priceCentavos ?? p.lowestPriceCentavos;
    final writeOffCentavos = pullQty * unitPriceCentavos;
    final remBatchAfter = (b.qtyRemaining - pullQty).clamp(0, b.qtyBaked);
    final newStoreStock = (p.stock - pullQty).clamp(0, 999999);

    final pullReasons = <({
      StockMovementType type,
      String title,
      String subtitle,
      IconData icon,
    })>[
      (
        type: StockMovementType.spoilage,
        title: 'Spoilage / Expired',
        subtitle: 'Past shelf-life',
        icon: Icons.timer_off_outlined,
      ),
      (
        type: StockMovementType.damaged,
        title: 'Damaged / Crushed',
        subtitle: 'Handling defect',
        icon: Icons.broken_image_outlined,
      ),
      (
        type: StockMovementType.qualityPull,
        title: 'Quality / Sample',
        subtitle: 'QA / display pull',
        icon: Icons.fact_check_outlined,
      ),
    ];

    final statusColor = switch (effStatus) {
      BatchStatus.fresh => const Color(0xFF2E7D32),
      BatchStatus.expiringSoon => const Color(0xFFE65100),
      BatchStatus.expired => const Color(0xFFB3261E),
      BatchStatus.depleted => Colors.black54,
    };

    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 590),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFFB3261E).withValues(alpha: .16),
                          const Color(0xFFB3261E).withValues(alpha: .08),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFB3261E).withValues(alpha: .22),
                      ),
                    ),
                    child: const Icon(
                      Icons.output_rounded,
                      color: Color(0xFFB3261E),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pull & Write-Off FIFO Batch',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Batch ${b.batchId} • ${p.name} (${p.code})',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: const Color(0xFFF3E7DC),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.pop(context),
                      child: const Padding(
                        padding: EdgeInsets.all(7),
                        child: Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: AppColors.maroon,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: Color(0xFFE8D7C7)),
              const SizedBox(height: 14),

              // Batch Snapshot Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5D2C0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .025),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFEAD8C8)),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: ProductImageView(
                              imagePath: p.imageAsset,
                              width: 56,
                              height: 56,
                            ),
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          b.batchId,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                        _BatchStatusBadge(status: effStatus),
                                        if (fifoRank != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEAD8C8),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'FIFO #$fifoRank',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                                color: AppColors.maroon,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF5EC),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: const Color(0xFFE5D2C0),
                                      ),
                                    ),
                                    child: Text(
                                      '${b.qtyRemaining} / ${b.qtyBaked} units',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.maroon,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 13,
                                    color: Colors.black45,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      'Baked: ${_formatTimestamp(b.bakedAt)}  •  Exp: ${_formatTimestamp(expDate)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black54,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: freshnessRatio,
                                        minHeight: 6,
                                        backgroundColor:
                                            const Color(0xFFF2E8DF),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          statusColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    countdown,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: statusColor,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Pull Mode Selection (Full Batch vs Partial Pull)
              const Text(
                'Pull Scope',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          _isFullPull = true;
                          _qtyController.text = '$maxPull';
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: _isFullPull
                              ? const Color(0xFFFDECEA)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _isFullPull
                                ? const Color(0xFFB3261E)
                                : const Color(0xFFDCC7B4),
                            width: _isFullPull ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _isFullPull
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 19,
                              color: _isFullPull
                                  ? const Color(0xFFB3261E)
                                  : Colors.black38,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Full Batch Pull',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: _isFullPull
                                          ? const Color(0xFFB3261E)
                                          : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'Pull all $maxPull remaining units',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        setState(() {
                          _isFullPull = false;
                          if ((int.tryParse(_qtyController.text) ?? maxPull) >=
                                  maxPull &&
                              maxPull > 1) {
                            _qtyController.text = '1';
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: !_isFullPull
                              ? const Color(0xFFFFF3E0)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: !_isFullPull
                                ? const Color(0xFFE65100)
                                : const Color(0xFFDCC7B4),
                            width: !_isFullPull ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              !_isFullPull
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              size: 19,
                              color: !_isFullPull
                                  ? const Color(0xFFE65100)
                                  : Colors.black38,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Partial Batch Pull',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: !_isFullPull
                                          ? const Color(0xFFE65100)
                                          : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  const Text(
                                    'Pull specific spoiled units',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (!_isFullPull) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5D2C0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.exposure_minus_1_rounded,
                        size: 16,
                        color: AppColors.maroon,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Quantity to Pull:',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFDCC7B4)),
                        ),
                        onPressed: () => _stepQty(-1),
                        icon: const Icon(Icons.remove_rounded, size: 16),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 68,
                        child: TextField(
                          controller: _qtyController,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.maroon,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFFFFF9F5),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: Color(0xFFDCC7B4)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: Color(0xFFDCC7B4)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: AppColors.maroon,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFDCC7B4)),
                        ),
                        onPressed: () => _stepQty(1),
                        icon: const Icon(Icons.add_rounded, size: 16),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'of $maxPull max',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 15),

              // Variant selector for per-option products
              if (p.tracksVariantStock && p.options.length > 1) ...[
                const Text(
                  'Deduct From Variant / Option',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in p.options)
                      ChoiceChip(
                        selected: _selectedVariant == opt,
                        selectedColor: const Color(0xFFEAD8C8),
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: _selectedVariant == opt
                              ? AppColors.maroon
                              : const Color(0xFFDCC7B4),
                          width: _selectedVariant == opt ? 1.4 : 1,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        onSelected: (opt.stock ?? 0) > 0
                            ? (_) {
                                setState(() {
                                  _selectedVariant = opt;
                                  if (_isFullPull) {
                                    _qtyController.text = '$_maxPullable';
                                  }
                                });
                              }
                            : null,
                        label: Text(
                          '${opt.label} (${opt.stock ?? 0} in stock • ${formatPeso(opt.priceCentavos)})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedVariant == opt
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _selectedVariant == opt
                                ? AppColors.maroon
                                : Colors.black87,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 15),
              ],

              // Pull Classification (3 Equal-Width Cards)
              const Text(
                'Pull Classification / Reason',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  for (var i = 0; i < pullReasons.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final item = pullReasons[i];
                          final isSelected = _selectedReason == item.type;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                setState(() => _selectedReason = item.type),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFFFDECEA)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? const Color(0xFFB3261E)
                                      : const Color(0xFFDCC7B4),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        item.icon,
                                        size: 16,
                                        color: isSelected
                                            ? const Color(0xFFB3261E)
                                            : Colors.black54,
                                      ),
                                      const Spacer(),
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons.circle_outlined,
                                        size: 15,
                                        color: isSelected
                                            ? const Color(0xFFB3261E)
                                            : Colors.black26,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: isSelected
                                          ? const Color(0xFFB3261E)
                                          : Colors.black87,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    item.subtitle,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black54,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 15),

              // Live Write-Off Financial Impact Summary Card
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECEA).withValues(alpha: .72),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF2B8B5)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFB3261E).withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.trending_down_rounded,
                        size: 20,
                        color: Color(0xFFB3261E),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pulling -$pullQty ${pullQty == 1 ? "unit" : "units"} (${remBatchAfter == 0 ? "Closes Batch" : "$remBatchAfter left in batch"})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFB3261E),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Store Stock: ${p.stock} → $newStoreStock units  •  ${_selectedReason.label}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF2B8B5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'WRITE-OFF VALUE',
                            style: TextStyle(
                              fontSize: 9.5,
                              letterSpacing: 0.4,
                              fontWeight: FontWeight.w900,
                              color: Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            formatPeso(writeOffCentavos),
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFB3261E),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Audit Notes
              const Text(
                'Audit Remarks (Optional)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _notesController,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText:
                      'e.g., Pulled during closing shelf-life inspection...',
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    color: Colors.black45,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.maroon,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: AppColors.maroon,
                        side: const BorderSide(color: Color(0xFFD0B8A4)),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: const Color(0xFFB3261E),
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: pullQty <= 0 ? null : _submit,
                      icon: const Icon(Icons.output_rounded, size: 18),
                      label: Text(
                        remBatchAfter == 0
                            ? 'Pull Entire Batch (-$pullQty)'
                            : 'Pull -$pullQty ${pullQty == 1 ? "Unit" : "Units"}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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

class _ProductBatchesDialog extends ConsumerWidget {
  const _ProductBatchesDialog({
    required this.productId,
    required this.onRestock,
    this.onPullBatch,
  });

  final String productId;
  final VoidCallback onRestock;
  final void Function(ProductBatch batch)? onPullBatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(productsProvider).firstWhere(
          (p) => p.id == productId,
        );

    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ProductImageView(
                      imagePath: product.imageAsset,
                      width: 46,
                      height: 46,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${product.name} — FIFO Batches',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          'Code: ${product.code} • Shelf-Life: ${product.shelfLifeHours}h • Total Stock: ${product.stock} units',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Expanded(
                child: product.batches.isEmpty
                    ? const Center(
                        child: Text('No batches recorded for this product.'),
                      )
                    : ListView.separated(
                        itemCount: product.batches.length,
                        separatorBuilder: (_, __) => const Divider(height: 14),
                        itemBuilder: (ctx, i) {
                          final b = product.batches[i];
                          final exp = b.expiresAtHours(product.shelfLifeHours);
                          final effStatus =
                              b.effectiveStatus(product.shelfLifeHours);
                          final countdown =
                              b.shelfLifeCountdownLabel(product.shelfLifeHours);
                          final fifoRank = product.fifoQueueRank(b.batchId);
                          return Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          b.batchId,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                        _BatchStatusBadge(status: effStatus),
                                        if (fifoRank != null)
                                          Text(
                                            'FIFO #$fifoRank',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF4F6B12),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Baked: ${_formatTimestamp(b.bakedAt)}  •  Exp: ${_formatTimestamp(exp)} ($countdown)',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.black54,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${b.qtyRemaining} / ${b.qtyBaked} units',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (b.qtyRemaining > 0 && onPullBatch != null) ...[
                                const SizedBox(width: 10),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFB3261E),
                                    side: const BorderSide(
                                      color: Color(0xFFF5C2C0),
                                    ),
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => onPullBatch!(b),
                                  icon: const Icon(
                                    Icons.output_rounded,
                                    size: 13.5,
                                  ),
                                  label: const Text(
                                    'Pull',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(110, 44),
                      foregroundColor: AppColors.maroon,
                      side: const BorderSide(color: Color(0xFFD0B8A4)),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      backgroundColor: const Color(0xFF4F6B12),
                      textStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: onRestock,
                    icon: const Icon(Icons.add_business_rounded, size: 16),
                    label: const Text('+ Bake / Restock New Batch'),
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

class _BatchFreshnessResult {
  const _BatchFreshnessResult({
    required this.product,
    required this.extendedHours,
    required this.reasonNote,
  });

  final Product product;
  final int extendedHours;
  final String reasonNote;
}

class _BatchFreshnessDialog extends ConsumerStatefulWidget {
  const _BatchFreshnessDialog({
    required this.product,
    required this.batch,
    required this.targetStatus,
  });

  final Product product;
  final ProductBatch batch;
  final BatchStatus targetStatus;

  @override
  ConsumerState<_BatchFreshnessDialog> createState() =>
      _BatchFreshnessDialogState();
}

class _BatchFreshnessDialogState extends ConsumerState<_BatchFreshnessDialog> {
  final _notesController = TextEditingController();
  late String _selectedPreset;
  int _extendHours = 0;

  bool get _isFlaggingExpiry => widget.targetStatus == BatchStatus.expiringSoon;

  List<String> get _presets => _isFlaggingExpiry
      ? const [
          'Push to Sell First (FEFO Priority)',
          'Display Chiller / Frosting Check',
          'Warm Ambient Temp / Early Aging',
          'Clear Display Before Next Oven Bake',
        ]
      : const [
          'Chiller Quality Inspection Passed',
          'Cleared Accidental Expiry Flag',
          'Properly Chilled — Still Prime Texture',
        ];

  @override
  void initState() {
    super.initState();
    _selectedPreset = _presets.first;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _submit() {
    final p = widget.product;
    final b = widget.batch;
    final customNote = _notesController.text.trim();
    final finalNote = customNote.isNotEmpty
        ? '$_selectedPreset — $customNote'
        : _selectedPreset;

    ref.read(productsProvider.notifier).updateBatchStatus(
          p.id,
          b.batchId,
          widget.targetStatus,
          extendHours: _isFlaggingExpiry ? 0 : _extendHours,
          qualityNote: finalNote,
        );

    final updated = ref.read(productsProvider).firstWhere(
          (item) => item.id == p.id,
          orElse: () => p,
        );

    Navigator.pop(
      context,
      _BatchFreshnessResult(
        product: updated,
        extendedHours: _isFlaggingExpiry ? 0 : _extendHours,
        reasonNote: finalNote,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final b = widget.batch;
    final isFlagging = _isFlaggingExpiry;
    final accent =
        isFlagging ? const Color(0xFFE65100) : const Color(0xFF2E7D32);
    final expDate = b
        .expiresAtHours(p.shelfLifeHours)
        .add(Duration(hours: isFlagging ? 0 : _extendHours));
    final countdown = b.shelfLifeCountdownLabel(p.shelfLifeHours);

    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      isFlagging
                          ? Icons.warning_amber_rounded
                          : Icons.verified_rounded,
                      color: accent,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isFlagging
                              ? 'Flag Batch as Near Expiry'
                              : 'Verify Quality & Set Fresh',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          'Batch ${b.batchId} • ${p.name} (${b.qtyRemaining} units left)',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 14),

              // Operational impact explanation card
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: isFlagging
                      ? const Color(0xFFFFF3E0)
                      : const Color(0xFFEDF7ED),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accent.withValues(alpha: .35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isFlagging
                          ? Icons.trending_up_rounded
                          : Icons.fact_check_rounded,
                      size: 19,
                      color: accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isFlagging
                                ? 'FEFO Priority Sell-First Override'
                                : 'Bakeshop Chiller Quality Verification',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isFlagging
                                ? 'Promotes Batch ${b.batchId} to the front of the FIFO queue (FIFO #1 • SELL FIRST) so cashiers sell these ${b.qtyRemaining} units first, and highlights this product in the Near-Expiry alerts.'
                                : 'Marks Batch ${b.batchId} as Quality-Verified Fresh, clearing the Near-Expiry alert and restoring normal FIFO queue order ($countdown).',
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Reason Presets
              Text(
                isFlagging
                    ? 'Reason for Early Expiry Flag:'
                    : 'Quality Verification Reason:',
                style:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in _presets)
                    ChoiceChip(
                      selected: _selectedPreset == preset,
                      selectedColor: accent.withValues(alpha: .16),
                      onSelected: (_) =>
                          setState(() => _selectedPreset = preset),
                      label: Text(
                        preset,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: _selectedPreset == preset
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: _selectedPreset == preset
                              ? accent
                              : Colors.black87,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Optional Chiller Extension when Setting Fresh
              if (!isFlagging) ...[
                const Text(
                  'Chiller Shelf-Life Window Adjustment:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ext in const [
                      (hours: 0, label: 'Keep Current Timer (Verify Only)'),
                      (hours: 6, label: '+6h Chiller Extension'),
                      (hours: 12, label: '+12h Chiller Extension'),
                    ])
                      ChoiceChip(
                        selected: _extendHours == ext.hours,
                        selectedColor: const Color(0xFFEDF7ED),
                        onSelected: (_) =>
                            setState(() => _extendHours = ext.hours),
                        label: Text(
                          ext.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: _extendHours == ext.hours
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _extendHours == ext.hours
                                ? const Color(0xFF2E7D32)
                                : Colors.black87,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Updated Expiry Window: ${_formatTimestamp(expDate)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.black54,
                  ),
                ),
                const SizedBox(height: 14),
              ],

              const Text(
                'Inspector Note (Optional)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _notesController,
                maxLines: 2,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: isFlagging
                      ? 'e.g., Prioritize selling slices during afternoon rush...'
                      : 'e.g., Checked cake moisture and frosting at 3:00 PM; still fresh...',
                  hintStyle:
                      const TextStyle(fontSize: 12, color: Colors.black45),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDCC7B4)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.maroon,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: AppColors.maroon,
                        side: const BorderSide(color: Color(0xFFD0B8A4)),
                        textStyle: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _submit,
                      icon: Icon(
                        isFlagging
                            ? Icons.warning_amber_rounded
                            : Icons.verified_rounded,
                        size: 18,
                      ),
                      label: Text(
                        isFlagging
                            ? 'Confirm Expiry Flag'
                            : 'Confirm Fresh Status',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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
