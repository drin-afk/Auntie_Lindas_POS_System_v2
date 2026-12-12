import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/product.dart';

enum StockFilter {
  all('All Stock'),
  inStock('In Stock'),
  lowStock('Low Stock'),
  expiringSoon('Near Expiry');

  const StockFilter(this.label);
  final String label;
}

enum StockMovementType {
  bakeIn('Fresh Batch (Bake-In)'),
  spoilage('Spoilage / Expired'),
  damaged('Damaged / Crushed'),
  qualityPull('Quality / Sample Pull'),
  auditLoss('Audit Shortage (-Qty)'),
  auditSurplus('Audit Surplus (+Qty)');

  const StockMovementType(this.label);
  final String label;

  bool get isAddition =>
      this == StockMovementType.bakeIn ||
      this == StockMovementType.auditSurplus;
}

class StockMovementLog {
  const StockMovementLog({
    required this.movementId,
    required this.productId,
    required this.productName,
    required this.productCode,
    this.variantLabel,
    this.batchId,
    required this.type,
    required this.qtyDelta,
    required this.previousStock,
    required this.newStock,
    required this.unitValueCentavos,
    required this.timestamp,
    this.performedBy = 'Admin',
    this.notes = '',
  });

  final String movementId;
  final String productId;
  final String productName;
  final String productCode;
  final String? variantLabel;
  final String? batchId;
  final StockMovementType type;
  final int qtyDelta;
  final int previousStock;
  final int newStock;
  final int unitValueCentavos;
  final DateTime timestamp;
  final String performedBy;
  final String notes;

  int get totalValueImpactCentavos => qtyDelta.abs() * unitValueCentavos;

  Map<String, dynamic> toJson() => {
        'movementId': movementId,
        'productId': productId,
        'productName': productName,
        'productCode': productCode,
        'variantLabel': variantLabel,
        'batchId': batchId,
        'type': type.label,
        'qtyDelta': qtyDelta,
        'previousStock': previousStock,
        'newStock': newStock,
        'unitValueCentavos': unitValueCentavos,
        'timestamp': timestamp.toIso8601String(),
        'performedBy': performedBy,
        'notes': notes,
      };

  factory StockMovementLog.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'Fresh Batch (Bake-In)';
    final matchedType = StockMovementType.values.firstWhere(
      (t) => t.label == typeStr || t.name == typeStr,
      orElse: () => StockMovementType.bakeIn,
    );
    return StockMovementLog(
      movementId: json['movementId'] as String? ?? '',
      productId: json['productId'] as String? ?? '',
      productName: json['productName'] as String? ?? '',
      productCode: json['productCode'] as String? ?? '',
      variantLabel: json['variantLabel'] as String?,
      batchId: json['batchId'] as String?,
      type: matchedType,
      qtyDelta: (json['qtyDelta'] as num?)?.toInt() ?? 0,
      previousStock: (json['previousStock'] as num?)?.toInt() ?? 0,
      newStock: (json['newStock'] as num?)?.toInt() ?? 0,
      unitValueCentavos: (json['unitValueCentavos'] as num?)?.toInt() ?? 0,
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      performedBy: json['performedBy'] as String? ?? 'Admin',
      notes: json['notes'] as String? ?? '',
    );
  }
}

final _seedNow = DateTime.now();

final _seedProducts = <Product>[
  Product(
    id: 'p-carrot-cake',
    name: 'Carrot Cake',
    category: ProductCategory.cakes,
    options: const [
      ProductVariant(label: 'Sliced', priceCentavos: 18000, stock: 12),
      ProductVariant(label: 'Tub', priceCentavos: 36000, stock: 6),
      ProductVariant(label: 'Whole', priceCentavos: 85000, stock: 2),
    ],
    stock: 20,
    shelfLifeHours: 72,
    imageAsset: 'assets/images/carrot.jpg',
    sku: 'CK-001',
    createdAt: DateTime(2026, 10, 1, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-01',
        productId: 'p-carrot-cake',
        bakedAt: _seedNow.subtract(const Duration(hours: 32)),
        qtyBaked: 12,
        qtyRemaining: 8,
        status: BatchStatus.fresh,
      ),
      ProductBatch(
        batchId: 'BTH-2610-09',
        productId: 'p-carrot-cake',
        bakedAt: _seedNow.subtract(const Duration(hours: 6)),
        qtyBaked: 12,
        qtyRemaining: 12,
        status: BatchStatus.fresh,
      ),
    ],
  ),
  Product(
    id: 'p-strawberry-cake',
    name: 'Strawberry Cake',
    category: ProductCategory.cakes,
    options: const [
      ProductVariant(label: 'Sliced', priceCentavos: 19000, stock: 10),
      ProductVariant(label: 'Tub', priceCentavos: 38000, stock: 5),
      ProductVariant(label: 'Whole', priceCentavos: 92000, stock: 0),
    ],
    stock: 15,
    shelfLifeHours: 48,
    imageAsset: 'assets/images/strawcake.jpg',
    sku: 'CK-002',
    createdAt: DateTime(2026, 10, 1, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-02',
        productId: 'p-strawberry-cake',
        bakedAt: _seedNow.subtract(const Duration(hours: 43)),
        qtyBaked: 10,
        qtyRemaining: 5,
        status: BatchStatus.expiringSoon,
      ),
      ProductBatch(
        batchId: 'BTH-2610-10',
        productId: 'p-strawberry-cake',
        bakedAt: _seedNow.subtract(const Duration(hours: 5)),
        qtyBaked: 10,
        qtyRemaining: 10,
        status: BatchStatus.fresh,
      ),
    ],
  ),
  Product(
    id: 'p-chocolate-cake',
    name: 'Chocolate Moist Cake',
    category: ProductCategory.cakes,
    options: const [
      ProductVariant(label: 'Sliced', priceCentavos: 17500, stock: 16),
      ProductVariant(label: 'Whole', priceCentavos: 80000, stock: 2),
    ],
    stock: 18,
    shelfLifeHours: 72,
    imageAsset: 'assets/images/carrot.jpg',
    sku: 'CK-003',
    createdAt: DateTime(2026, 10, 1, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-03',
        productId: 'p-chocolate-cake',
        bakedAt: _seedNow.subtract(const Duration(hours: 14)),
        qtyBaked: 20,
        qtyRemaining: 18,
        status: BatchStatus.fresh,
      ),
    ],
  ),
  Product(
    id: 'p-cookies',
    name: 'Choco Chip Cookies',
    category: ProductCategory.breadPastry,
    options: const [
      ProductVariant(label: 'Piece', priceCentavos: 6500, stock: 30),
      ProductVariant(label: 'Box of 6', priceCentavos: 35000, stock: 6),
    ],
    stock: 36,
    shelfLifeHours: 96,
    imageAsset: 'assets/images/cookies.jpg',
    sku: 'BP-001',
    createdAt: DateTime(2026, 10, 2, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-04',
        productId: 'p-cookies',
        bakedAt: _seedNow.subtract(const Duration(hours: 22)),
        qtyBaked: 40,
        qtyRemaining: 36,
        status: BatchStatus.fresh,
      ),
    ],
  ),
  Product(
    id: 'p-croissant',
    name: 'Butter Croissant',
    category: ProductCategory.breadPastry,
    options: const [
      ProductVariant(label: 'Regular', priceCentavos: 9500, stock: 4),
    ],
    stock: 4,
    shelfLifeHours: 24,
    imageAsset: 'assets/images/cookies.jpg',
    sku: 'BP-002',
    createdAt: DateTime(2026, 10, 2, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-05',
        productId: 'p-croissant',
        bakedAt: _seedNow.subtract(const Duration(hours: 20)),
        qtyBaked: 24,
        qtyRemaining: 4,
        status: BatchStatus.expiringSoon,
      ),
    ],
  ),
  Product(
    id: 'p-ensaymada',
    name: 'Cheese Ensaymada',
    category: ProductCategory.breadPastry,
    options: const [
      ProductVariant(label: 'Solo', priceCentavos: 7500, stock: 24),
      ProductVariant(label: 'Box of 4', priceCentavos: 28000, stock: 6),
    ],
    stock: 30,
    shelfLifeHours: 48,
    imageAsset: 'assets/images/cookies.jpg',
    sku: 'BP-003',
    createdAt: DateTime(2026, 10, 3, 8, 0),
    batches: [
      ProductBatch(
        batchId: 'BTH-2610-06',
        productId: 'p-ensaymada',
        bakedAt: _seedNow.subtract(const Duration(hours: 10)),
        qtyBaked: 32,
        qtyRemaining: 30,
        status: BatchStatus.fresh,
      ),
    ],
  ),
  Product(
    id: 'p-strawberry-matcha',
    name: 'Strawberry Matcha',
    category: ProductCategory.drinks,
    options: const [
      ProductVariant(label: 'Medium (Cold)', priceCentavos: 19000),
      ProductVariant(label: 'Large (Cold)', priceCentavos: 22000),
      ProductVariant(label: 'Medium (Hot)', priceCentavos: 17500),
      ProductVariant(label: 'Large (Hot)', priceCentavos: 20500),
    ],
    stock: 25,
    shelfLifeHours: 0,
    imageAsset: 'assets/images/matcha.jpg',
    sku: 'DR-001',
    createdAt: DateTime(2026, 10, 4, 8, 0),
    batches: const [],
  ),
  Product(
    id: 'p-mocha',
    name: 'Mocha',
    category: ProductCategory.drinks,
    options: const [
      ProductVariant(label: 'Medium (Hot)', priceCentavos: 15000),
      ProductVariant(label: 'Medium (Cold)', priceCentavos: 16500),
      ProductVariant(label: 'Large (Hot)', priceCentavos: 18000),
      ProductVariant(label: 'Large (Cold)', priceCentavos: 19500),
    ],
    stock: 30,
    shelfLifeHours: 0,
    imageAsset: 'assets/images/matcha.jpg',
    sku: 'DR-002',
    createdAt: DateTime(2026, 10, 4, 8, 0),
    batches: const [],
  ),
  Product(
    id: 'p-americano',
    name: 'Americano',
    category: ProductCategory.drinks,
    options: const [
      ProductVariant(label: 'Medium (Hot)', priceCentavos: 12000),
      ProductVariant(label: 'Medium (Cold)', priceCentavos: 13500),
      ProductVariant(label: 'Large (Hot)', priceCentavos: 14500),
      ProductVariant(label: 'Large (Cold)', priceCentavos: 16000),
    ],
    stock: 40,
    shelfLifeHours: 0,
    sku: 'DR-003',
    createdAt: DateTime(2026, 10, 4, 8, 0),
    batches: const [],
  ),
  Product(
    id: 'p-matcha-latte',
    name: 'Matcha Latte',
    category: ProductCategory.drinks,
    options: const [
      ProductVariant(label: 'Medium (Hot)', priceCentavos: 16500),
      ProductVariant(label: 'Medium (Cold)', priceCentavos: 18000),
      ProductVariant(label: 'Large (Hot)', priceCentavos: 19500),
      ProductVariant(label: 'Large (Cold)', priceCentavos: 21000),
    ],
    stock: 28,
    shelfLifeHours: 0,
    imageAsset: 'assets/images/matcha.jpg',
    sku: 'DR-004',
    createdAt: DateTime(2026, 10, 4, 8, 0),
    batches: const [],
  ),
];

/// Manages the bakeshop product catalog, variant stock, and FIFO baking batches.
///
/// Every stock change creates a new immutable list of [Product] objects so
/// Riverpod listeners (Cashier Menu, Stocks page, and Cloud Sync) update instantly.
class ProductsController extends StateNotifier<List<Product>> {
  /// Initializes the catalog with the starter bakery menu items.
  ProductsController() : super(_seedProducts);

  /// Adds a new [product] to the catalog.
  void add(Product product) {
    state = [...state, product];
  }

  /// Replaces the catalog item matching [updated]'s ID.
  void update(Product updated) {
    state = [
      for (final p in state)
        if (p.id == updated.id) updated else p,
    ];
  }

  /// Removes the product matching [id] from the catalog.
  void remove(String id) {
    state = state.where((p) => p.id != id).toList();
  }

  /// Deducts [qty] units from [productId] and updates its FIFO/FEFO `batches`
  /// (`qty_remaining` and `status` in the ERD).
  ///
  /// For products with per-option stock, [variantLabel] identifies the option
  /// (e.g. `Sliced` or `Whole`) whose stock is reduced.
  void deductStock(
    String productId,
    int qty, {
    String? preferredBatchId,
    String? variantLabel,
  }) {
    state = [
      for (final p in state)
        if (p.id == productId)
          _deductFromProduct(
            p,
            qty,
            preferredBatchId: preferredBatchId,
            variantLabel: variantLabel,
          )
        else
          p,
    ];
  }

  /// Adds [qty] units to [productId]. For perishable baked goods (`Cakes` and
  /// `Bread & Pastry`), creates a new FIFO batch and returns its batch ID.
  /// For Made-to-Order beverages (`Drinks`), replenishes cup/serving stock
  /// without creating a perishable baking batch.
  String? restock(
    String productId,
    int qty, {
    String? variantLabel,
  }) {
    if (qty <= 0) return null;
    String? createdBatchId;
    state = [
      for (final p in state)
        if (p.id == productId) () {
            if (!p.tracksFifoBatches) {
              if (p.tracksVariantStock) {
                return p.copyWith(
                  options:
                      _adjustOptionStock(p, qty, variantLabel: variantLabel),
                );
              }
              return p.copyWith(stock: p.stock + qty);
            }
            final now = DateTime.now();
            final batchNum = (p.batches.length + 10).toString().padLeft(2, '0');
            final newBatchId =
                'BTH-${now.year.toString().substring(2)}${now.month.toString().padLeft(2, '0')}-$batchNum';
            createdBatchId = newBatchId;
            final newBatch = ProductBatch(
              batchId: newBatchId,
              productId: p.id,
              bakedAt: now,
              qtyBaked: qty,
              qtyRemaining: qty,
              status: BatchStatus.fresh,
            );
            if (p.tracksVariantStock) {
              return p.copyWith(
                options: _adjustOptionStock(p, qty, variantLabel: variantLabel),
                batches: [...p.batches, newBatch],
              );
            }
            return p.copyWith(
              stock: p.stock + qty,
              batches: [...p.batches, newBatch],
            );
          }()
        else
          p,
    ];
    return createdBatchId;
  }

  /// Pulls/writes off units from a specific batch (supports both full batch pull
  /// and partial pull of [qtyToPull] units) and adjusts product/variant stock.
  /// Returns the actual quantity deducted.
  int disposeBatch(
    String productId,
    String batchId, {
    int? qtyToPull,
    String? variantLabel,
  }) {
    var deducted = 0;
    state = [
      for (final p in state)
        if (p.id == productId) () {
            final updatedBatches = <ProductBatch>[];
            for (final b in p.batches) {
              if (b.batchId == batchId && b.qtyRemaining > 0) {
                final maxPull = b.qtyRemaining.clamp(0, p.stock);
                final take = qtyToPull == null
                    ? maxPull
                    : qtyToPull.clamp(1, maxPull);
                deducted = take;
                final newRem = (b.qtyRemaining - take).clamp(0, b.qtyBaked);
                updatedBatches.add(
                  b.copyWith(
                    qtyRemaining: newRem,
                    status: newRem == 0 ? BatchStatus.expired : b.status,
                  ),
                );
              } else {
                updatedBatches.add(b);
              }
            }
            if (deducted <= 0) return p;
            if (p.tracksVariantStock) {
              return p.copyWith(
                options: _adjustOptionStock(
                  p,
                  -deducted,
                  variantLabel: variantLabel,
                ),
                batches: updatedBatches,
              );
            }
            return p.copyWith(
              stock: (p.stock - deducted).clamp(0, 999999),
              batches: updatedBatches,
            );
          }()
        else
          p,
    ];
    return deducted;
  }

  /// Updates the status of a specific batch (`Flag Expiry` -> `BatchStatus.expiringSoon`
  /// or `Set Fresh` -> `BatchStatus.fresh` with quality override and optional chiller extension).
  void updateBatchStatus(
    String productId,
    String batchId,
    BatchStatus newStatus, {
    int extendHours = 0,
    String? qualityNote,
  }) {
    state = [
      for (final p in state)
        if (p.id == productId)
          p.copyWith(
            batches: [
              for (final b in p.batches)
                if (b.batchId == batchId)
                  b.copyWith(
                    status: newStatus,
                    manualFreshOverride: newStatus == BatchStatus.fresh,
                    bakedAt: extendHours > 0
                        ? b.bakedAt.add(Duration(hours: extendHours))
                        : b.bakedAt,
                    qualityNote: qualityNote,
                  )
                else
                  b,
            ],
          )
        else
          p,
    ];
  }
  void restoreStock(
    String productId,
    int qty, {
    String? batchId,
    String? variantLabel,
  }) {
    state = [
      for (final p in state)
        if (p.id == productId)
          _restoreToProduct(p, qty,
              batchId: batchId, variantLabel: variantLabel)
        else
          p,
    ];
  }

  /// Applies a stock change to the option(s) of a per-option product.
  /// Negative [delta] deducts; if [variantLabel] is null, deductions are taken
  /// from options in order and restorations go to the first option.
  List<ProductVariant> _adjustOptionStock(
    Product p,
    int delta, {
    String? variantLabel,
  }) {
    final options = [...p.options];
    if (variantLabel != null) {
      final i = options.indexWhere((o) => o.label == variantLabel);
      if (i >= 0) {
        final cur = options[i].stock ?? 0;
        options[i] = options[i].copyWith(stock: (cur + delta).clamp(0, 999999));
        return options;
      }
    }
    if (delta >= 0) {
      final i = options.indexWhere((o) => o.tracksStock);
      if (i >= 0) {
        options[i] =
            options[i].copyWith(stock: (options[i].stock ?? 0) + delta);
      }
      return options;
    }
    var remaining = -delta;
    for (var i = 0; i < options.length && remaining > 0; i++) {
      final cur = options[i].stock ?? 0;
      if (cur <= 0) continue;
      final take = remaining <= cur ? remaining : cur;
      options[i] = options[i].copyWith(stock: cur - take);
      remaining -= take;
    }
    return options;
  }

  /// Core FEFO/FIFO Batch Inventory Deduction Algorithm:
  /// Deducts [qty] sold units from [p]'s active baking batches (oldest / expiring-soonest first)
  /// and updates either the specific option's stock (e.g., Sliced vs. Whole) or base stock.
  Product _deductFromProduct(
    Product p,
    int qty, {
    String? preferredBatchId,
    String? variantLabel,
  }) {
    var remainingToDeduct = qty;
    final updatedBatches = <ProductBatch>[];

    // Step 1: Strictly order batches by preferredBatchId (if specified), then FEFO/FIFO
    // (Expiring Soon first, then earliest bakedAt first).
    final orderedBatches = [...p.batches]..sort((a, b) {
        if (preferredBatchId != null) {
          if (a.batchId == preferredBatchId) return -1;
          if (b.batchId == preferredBatchId) return 1;
        }
        final aStatus = a.effectiveStatus(p.shelfLifeHours);
        final bStatus = b.effectiveStatus(p.shelfLifeHours);
        if (aStatus != bStatus) {
          if (aStatus == BatchStatus.expiringSoon) return -1;
          if (bStatus == BatchStatus.expiringSoon) return 1;
        }
        return a.bakedAt.compareTo(b.bakedAt);
      });

    // Step 2: Walk through the sorted batches and deduct sold units from the oldest active batch first.
    // If a batch's remaining quantity reaches 0, automatically mark it as BatchStatus.depleted.
    final deductedByBatchId = <String, ProductBatch>{};
    for (final b in orderedBatches) {
      final effStatus = b.effectiveStatus(p.shelfLifeHours);
      if (remainingToDeduct > 0 &&
          b.qtyRemaining > 0 &&
          effStatus != BatchStatus.expired) {
        final take = remainingToDeduct <= b.qtyRemaining
            ? remainingToDeduct
            : b.qtyRemaining;
        final newRem = b.qtyRemaining - take;
        remainingToDeduct -= take;
        deductedByBatchId[b.batchId] = b.copyWith(
          qtyRemaining: newRem,
          status: newRem == 0 ? BatchStatus.depleted : b.status,
        );
      } else {
        deductedByBatchId[b.batchId] = b;
      }
    }

    // Step 3: Preserve original batch list ordering while applying the updated quantities.
    for (final orig in p.batches) {
      updatedBatches.add(deductedByBatchId[orig.batchId] ?? orig);
    }

    // Step 4: Deduct from the specific variant's stock (if per-option stock is enabled) or shared stock.
    if (p.tracksVariantStock) {
      return p.copyWith(
        options: _adjustOptionStock(p, -qty, variantLabel: variantLabel),
        batches: updatedBatches,
      );
    }
    return p.copyWith(
      stock: (p.stock - qty).clamp(0, 999999),
      batches: updatedBatches,
    );
  }

  Product _restoreToProduct(
    Product p,
    int qty, {
    String? batchId,
    String? variantLabel,
  }) {
    final updatedBatches = <ProductBatch>[];
    var restored = false;
    for (var i = 0; i < p.batches.length; i++) {
      final b = p.batches[i];
      final isTarget = batchId != null ? b.batchId == batchId : i == 0;
      if (!restored && isTarget) {
        final newRem = (b.qtyRemaining + qty).clamp(0, b.qtyBaked);
        updatedBatches.add(
          b.copyWith(
            qtyRemaining: newRem,
            status: newRem > 0 && b.status == BatchStatus.depleted
                ? BatchStatus.fresh
                : b.status,
          ),
        );
        restored = true;
      } else {
        updatedBatches.add(b);
      }
    }
    if (p.tracksVariantStock) {
      return p.copyWith(
        options: _adjustOptionStock(p, qty, variantLabel: variantLabel),
        batches: updatedBatches,
      );
    }
    return p.copyWith(
      stock: (p.stock + qty).clamp(0, 999999),
      batches: updatedBatches,
    );
  }

  /// Hydrates the product catalog and FIFO batches from local/remote storage.
  void hydrate(List<Product> products) {
    if (products.isEmpty) return;
    state = List<Product>.unmodifiable(products);
  }
}

final productsProvider =
    StateNotifierProvider<ProductsController, List<Product>>(
  (_) => ProductsController(),
);

final selectedCategoryProvider = StateProvider<ProductCategory?>((_) => null);

final stockFilterProvider = StateProvider<StockFilter>((_) => StockFilter.all);

final searchQueryProvider = StateProvider<String>((_) => '');

final filteredProductsProvider = Provider<List<Product>>((ref) {
  final products = ref.watch(productsProvider);
  final category = ref.watch(selectedCategoryProvider);
  final stockFilter = ref.watch(stockFilterProvider);
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();

  return products.where((p) {
    if (!p.active) return false;
    if (category != null && p.category != category) return false;

    switch (stockFilter) {
      case StockFilter.all:
        break;
      case StockFilter.inStock:
        if (p.stock <= 0) return false;
      case StockFilter.lowStock:
        if (p.stock <= 0 || p.stock > 5) return false;
      case StockFilter.expiringSoon:
        if (!p.batches.any((b) =>
            b.qtyRemaining > 0 &&
            b.effectiveStatus(p.shelfLifeHours) == BatchStatus.expiringSoon)) {
          return false;
        }
    }

    if (query.isNotEmpty) {
      final matchesName = p.name.toLowerCase().contains(query);
      final matchesCategory = p.category.label.toLowerCase().contains(query);
      final matchesCode = p.code.toLowerCase().contains(query);
      final matchesBatch =
          p.batches.any((b) => b.batchId.toLowerCase().contains(query));
      if (!matchesName && !matchesCategory && !matchesCode && !matchesBatch) {
        return false;
      }
    }
    return true;
  }).toList();
});

final _seedStockMovements = <StockMovementLog>[
  StockMovementLog(
    movementId: 'MOV-2610-004',
    productId: 'p-croissant',
    productName: 'Butter Croissant',
    productCode: 'BP-002',
    variantLabel: 'Regular',
    batchId: 'BTH-2610-05',
    type: StockMovementType.spoilage,
    qtyDelta: -2,
    previousStock: 6,
    newStock: 4,
    unitValueCentavos: 9500,
    timestamp: DateTime(2026, 10, 21, 9, 45),
    performedBy: 'Admin',
    notes: 'End-of-morning pastry tray quality check; 2 pieces overly dry.',
  ),
  StockMovementLog(
    movementId: 'MOV-2610-003',
    productId: 'p-carrot-cake',
    productName: 'Carrot Cake',
    productCode: 'CK-001',
    variantLabel: 'Sliced',
    batchId: 'BTH-2610-09',
    type: StockMovementType.bakeIn,
    qtyDelta: 12,
    previousStock: 8,
    newStock: 20,
    unitValueCentavos: 18000,
    timestamp: DateTime(2026, 10, 21, 7, 0),
    performedBy: 'Admin',
    notes: 'Morning oven batch #2 freshly frosted.',
  ),
  StockMovementLog(
    movementId: 'MOV-2610-002',
    productId: 'p-strawberry-cake',
    productName: 'Strawberry Cake',
    productCode: 'CK-002',
    variantLabel: 'Whole',
    batchId: 'BTH-2610-02',
    type: StockMovementType.damaged,
    qtyDelta: -1,
    previousStock: 1,
    newStock: 0,
    unitValueCentavos: 92000,
    timestamp: DateTime(2026, 10, 20, 17, 15),
    performedBy: 'Manager',
    notes: 'Top glaze smudged during chiller transfer; pulled from display.',
  ),
  StockMovementLog(
    movementId: 'MOV-2610-001',
    productId: 'p-ensaymada',
    productName: 'Cheese Ensaymada',
    productCode: 'BP-003',
    variantLabel: 'Solo',
    batchId: 'BTH-2610-06',
    type: StockMovementType.bakeIn,
    qtyDelta: 24,
    previousStock: 6,
    newStock: 30,
    unitValueCentavos: 7500,
    timestamp: DateTime(2026, 10, 20, 6, 45),
    performedBy: 'Admin',
    notes: 'Standard morning brioche bake.',
  ),
];

class StockMovementsController extends StateNotifier<List<StockMovementLog>> {
  StockMovementsController() : super(_seedStockMovements);

  int _seq = 5;

  StockMovementLog recordMovement({
    required Product product,
    String? variantLabel,
    String? batchId,
    required StockMovementType type,
    required int qtyDelta,
    required int previousStock,
    required int newStock,
    String performedBy = 'Admin',
    String notes = '',
  }) {
    final now = DateTime.now();
    final id =
        'MOV-${now.year.toString().substring(2)}${now.month.toString().padLeft(2, '0')}-${_seq.toString().padLeft(3, '0')}';
    _seq++;

    int unitPrice = product.lowestPriceCentavos;
    if (variantLabel != null) {
      for (final opt in product.options) {
        if (opt.label == variantLabel) {
          unitPrice = opt.priceCentavos;
          break;
        }
      }
    }

    final entry = StockMovementLog(
      movementId: id,
      productId: product.id,
      productName: product.name,
      productCode: product.code,
      variantLabel: variantLabel,
      batchId: batchId,
      type: type,
      qtyDelta: qtyDelta,
      previousStock: previousStock,
      newStock: newStock,
      unitValueCentavos: unitPrice,
      timestamp: now,
      performedBy: performedBy,
      notes: notes.trim(),
    );
    state = [entry, ...state];
    return entry;
  }

  /// Hydrates stock movement logs from local/remote storage.
  void hydrate(List<StockMovementLog> logs) {
    if (logs.isEmpty) return;
    state = List<StockMovementLog>.unmodifiable(logs);
    _seq = logs.length + 1;
  }
}

final stockMovementsProvider =
    StateNotifierProvider<StockMovementsController, List<StockMovementLog>>(
  (_) => StockMovementsController(),
);
