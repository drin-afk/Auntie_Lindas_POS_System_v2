enum ProductCategory {
  cakes('cat-cakes', 'Cakes'),
  breadPastry('cat-bread-pastry', 'Bread & Pastry'),
  drinks('cat-drinks', 'Drinks');

  const ProductCategory(this.categoryId, this.label);
  final String categoryId;
  final String label;

  /// True for pre-baked goods (`Cakes` and `Bread & Pastry`) that are baked in
  /// oven batches with perishable shelf-life windows. False for `Drinks`, which
  /// are Made-to-Order (MTO) beverages prepared fresh per cup.
  bool get isPerishableBatchTracked => this != ProductCategory.drinks;
}

enum BatchStatus {
  fresh('Fresh'),
  expiringSoon('Expiring Soon'),
  expired('Expired'),
  depleted('Depleted');

  const BatchStatus(this.label);
  final String label;
}

/// Represents a row in the `batches` table from the ERD:
/// `batch_id`, `product_id`, `baked_at`, `qty_baked`, `qty_remaining`, `status`.
class ProductBatch {
  const ProductBatch({
    required this.batchId,
    required this.productId,
    required this.bakedAt,
    required this.qtyBaked,
    required this.qtyRemaining,
    this.status = BatchStatus.fresh,
    this.manualFreshOverride = false,
    this.qualityNote,
  });

  final String batchId;
  final String productId;
  final DateTime bakedAt;
  final int qtyBaked;
  final int qtyRemaining;
  final BatchStatus status;

  /// True when a manager/baker has physically inspected a near-expiry batch
  /// and verified its quality is still fresh (`Set Fresh`).
  final bool manualFreshOverride;

  /// Optional inspection/override note recorded when flagging expiry or verifying freshness.
  final String? qualityNote;

  DateTime expiresAt(int shelfLifeDays) =>
      bakedAt.add(Duration(days: shelfLifeDays));

  /// Exact hour-precision expiration timestamp based on product's [shelfLifeHours].
  DateTime expiresAtHours(int shelfLifeHours) =>
      bakedAt.add(Duration(hours: shelfLifeHours));

  /// Exact remaining shelf-life duration relative to [now] (or `DateTime.now()`).
  Duration remainingShelfLife(int shelfLifeHours, {DateTime? now}) {
    final refNow = now ?? DateTime.now();
    return expiresAtHours(shelfLifeHours).difference(refNow);
  }

  /// Fraction of shelf-life remaining in `[0.0, 1.0]` (`1.0` = freshly baked, `0.0` = expired).
  double freshnessRatio(int shelfLifeHours, {DateTime? now}) {
    if (shelfLifeHours <= 0 || qtyRemaining <= 0) return 0.0;
    if (status == BatchStatus.expired || status == BatchStatus.depleted) {
      return 0.0;
    }
    final totalMinutes = shelfLifeHours * 60;
    final remMinutes = remainingShelfLife(shelfLifeHours, now: now).inMinutes;
    return (remMinutes / totalMinutes).clamp(0.0, 1.0);
  }

  /// Evaluates real-time batch status using both manual flags and elapsed shelf-life hours:
  /// - `Depleted` when `qtyRemaining <= 0` (and not pulled/expired)
  /// - `Expired` when manually pulled/expired OR `remainingShelfLife <= 0`
  /// - `Expiring Soon` when manually flagged OR remaining time is `<= 25%` of shelf-life
  ///   (unless `manualFreshOverride` is true from a manager quality check)
  /// - `Fresh` otherwise
  BatchStatus effectiveStatus(int shelfLifeHours, {DateTime? now}) {
    if (status == BatchStatus.expired) return BatchStatus.expired;
    if (qtyRemaining <= 0) return BatchStatus.depleted;
    final rem = remainingShelfLife(shelfLifeHours, now: now);
    if (rem <= Duration.zero) return BatchStatus.expired;
    if (status == BatchStatus.expiringSoon) return BatchStatus.expiringSoon;
    if (manualFreshOverride) return BatchStatus.fresh;
    final totalMinutes = shelfLifeHours * 60;
    final warningThresholdMinutes = shelfLifeHours >= 24
        ? (totalMinutes * 0.25).round().clamp(360, 1440)
        : (totalMinutes * 0.25).round().clamp(90, 360);
    if (rem.inMinutes <= warningThresholdMinutes) {
      return BatchStatus.expiringSoon;
    }
    return BatchStatus.fresh;
  }

  /// Human-readable shelf-life countdown or status summary string.
  String shelfLifeCountdownLabel(int shelfLifeHours, {DateTime? now}) {
    if (qtyRemaining <= 0 && status == BatchStatus.expired) {
      return 'Pulled / Written Off';
    }
    if (qtyRemaining <= 0) {
      return 'Sold Out (Depleted)';
    }
    final rem = remainingShelfLife(shelfLifeHours, now: now);
    if (status == BatchStatus.expired && rem > Duration.zero) {
      return 'Pulled Early';
    }
    if (rem <= Duration.zero) {
      final overdue = rem.abs();
      if (overdue.inHours >= 24) {
        return 'Expired ${overdue.inDays}d ${overdue.inHours % 24}h ago';
      }
      if (overdue.inHours >= 1) {
        return 'Expired ${overdue.inHours}h ${overdue.inMinutes % 60}m ago';
      }
      return 'Expired ${overdue.inMinutes.clamp(1, 59)}m ago';
    }
    if (rem.inHours >= 24) {
      final days = rem.inDays;
      final hrs = rem.inHours % 24;
      return '${days}d ${hrs}h remaining';
    }
    if (rem.inHours >= 1) {
      final hrs = rem.inHours;
      final mins = rem.inMinutes % 60;
      return mins > 0 ? '${hrs}h ${mins}m remaining' : '${hrs}h remaining';
    }
    return '${rem.inMinutes.clamp(1, 59)}m remaining';
  }

  ProductBatch copyWith({
    String? batchId,
    String? productId,
    DateTime? bakedAt,
    int? qtyBaked,
    int? qtyRemaining,
    BatchStatus? status,
    bool? manualFreshOverride,
    String? qualityNote,
  }) {
    return ProductBatch(
      batchId: batchId ?? this.batchId,
      productId: productId ?? this.productId,
      bakedAt: bakedAt ?? this.bakedAt,
      qtyBaked: qtyBaked ?? this.qtyBaked,
      qtyRemaining: qtyRemaining ?? this.qtyRemaining,
      status: status ?? this.status,
      manualFreshOverride: manualFreshOverride ?? this.manualFreshOverride,
      qualityNote: qualityNote ?? this.qualityNote,
    );
  }

  Map<String, dynamic> toJson() => {
        'batchId': batchId,
        'productId': productId,
        'bakedAt': bakedAt.toIso8601String(),
        'qtyBaked': qtyBaked,
        'qtyRemaining': qtyRemaining,
        'status': status.label,
        'manualFreshOverride': manualFreshOverride,
        'qualityNote': qualityNote,
      };

  factory ProductBatch.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String? ?? 'Fresh';
    final matchedStatus = BatchStatus.values.firstWhere(
      (s) => s.label == statusStr || s.name == statusStr,
      orElse: () => BatchStatus.fresh,
    );
    return ProductBatch(
      batchId: json['batchId'] as String? ?? '',
      productId: json['productId'] as String? ?? '',
      bakedAt: DateTime.tryParse(json['bakedAt'] as String? ?? '') ??
          DateTime.now(),
      qtyBaked: (json['qtyBaked'] as num?)?.toInt() ?? 0,
      qtyRemaining: (json['qtyRemaining'] as num?)?.toInt() ?? 0,
      status: matchedStatus,
      manualFreshOverride: json['manualFreshOverride'] as bool? ?? false,
      qualityNote: json['qualityNote'] as String?,
    );
  }
}

class ProductVariant {
  const ProductVariant({
    required this.label,
    required this.priceCentavos,
    this.stock,
  });

  final String label;
  final int priceCentavos;

  /// Stock tracked for this specific option (e.g. Sliced vs Whole).
  /// `null` means the option shares the product-level stock
  /// (e.g. made-to-order drinks).
  final int? stock;

  bool get tracksStock => stock != null;

  ProductVariant copyWith({String? label, int? priceCentavos, int? stock}) =>
      ProductVariant(
        label: label ?? this.label,
        priceCentavos: priceCentavos ?? this.priceCentavos,
        stock: stock ?? this.stock,
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'priceCentavos': priceCentavos,
        'stock': stock,
      };

  factory ProductVariant.fromJson(Map<String, dynamic> json) => ProductVariant(
        label: json['label'] as String? ?? '',
        priceCentavos: (json['priceCentavos'] as num?)?.toInt() ?? 0,
        stock: (json['stock'] as num?)?.toInt(),
      );

  // Identity is label + price only so cart lines stay stable when stock changes.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProductVariant &&
          runtimeType == other.runtimeType &&
          label == other.label &&
          priceCentavos == other.priceCentavos;

  @override
  int get hashCode => Object.hash(label, priceCentavos);
}

/// Represents a row in the `products` table from the ERD:
/// `product_id`, `category_id`, `code`, `name`, `price`, `quantity`,
/// `shelf_life_days`, `status`, `created_at`.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.options,
    required int stock,
    this.shelfLifeHours = 48,
    this.active = true,
    this.imageAsset,
    this.sku,
    this.batches = const [],
    this.createdAt,
  }) : _baseStock = stock;

  final String id;
  final String name;
  final ProductCategory category;
  final List<ProductVariant> options;
  final int _baseStock;
  final int shelfLifeHours;
  final bool active;
  final String? imageAsset;
  final String? sku;
  final List<ProductBatch> batches;
  final DateTime? createdAt;

  /// True when at least one option (e.g. Sliced / Whole) keeps its own stock.
  bool get tracksVariantStock => options.any((o) => o.tracksStock);

  /// True for pre-baked goods (`Cakes`, `Bread & Pastry`) tracked in FIFO baking
  /// batches with perishable shelf-life countdowns.
  bool get tracksFifoBatches => category.isPerishableBatchTracked;

  /// True for Made-to-Order beverages (`Drinks`) prepared fresh per cup.
  bool get isMadeToOrder => !tracksFifoBatches;

  /// Total sellable stock. For per-option products this is the sum of all
  /// option stocks; otherwise it is the shared product-level stock.
  int get stock => tracksVariantStock
      ? options.fold<int>(0, (s, o) => s + (o.stock ?? 0))
      : _baseStock;

  /// Stock available for a specific option.
  int stockFor(ProductVariant v) {
    if (!tracksVariantStock) return stock;
    for (final o in options) {
      if (o.label == v.label) return o.stock ?? 0;
    }
    return 0;
  }

  bool isOptionSoldOut(ProductVariant v) => stockFor(v) <= 0;

  /// Options that currently have no stock left.
  List<ProductVariant> get soldOutOptions =>
      options.where(isOptionSoldOut).toList();

  /// First option that can still be sold (falls back to the first option).
  ProductVariant? get firstAvailableOption {
    if (options.isEmpty) return null;
    for (final o in options) {
      if (!isOptionSoldOut(o)) return o;
    }
    return options.first;
  }

  /// Maps to `category_id` in the ERD.
  String get categoryId => category.categoryId;

  /// Maps to `code` in the ERD.
  String get code => sku ?? id.toUpperCase();

  /// Maps to `shelf_life_days` in the ERD.
  int get shelfLifeDays => (shelfLifeHours / 24).ceil().clamp(1, 365);

  /// Maps to `status` in the ERD (`Active`, `Low Stock`, `Out of Stock`, `Inactive`).
  String get statusLabel {
    if (!active) return 'Inactive';
    if (stock <= 0) return 'Out of Stock';
    if (stock <= 5) return 'Low Stock';
    return 'Active';
  }

  /// Active batches with remaining sellable stock ordered strictly by FEFO/FIFO
  /// (Expiring Soon first, then earliest `bakedAt` / earliest expiry first).
  ///
  /// CS Note (Priority Queue Sorting — O(B log B) where B = number of batches):
  /// 1. Filters out depleted (`qtyRemaining <= 0`) and expired batches in O(B).
  /// 2. Sorts remaining batches using a 2-key comparator:
  ///    - Primary Key: `BatchStatus.expiringSoon` takes priority over `BatchStatus.fresh` (FEFO).
  ///    - Secondary Key: Chronological `bakedAt.compareTo(b.bakedAt)` (FIFO — oldest bake first).
  List<ProductBatch> get fifoOrderedActiveBatches {
    if (!tracksFifoBatches) return const [];
    // Step 1: Filter only sellable batches that have stock > 0 and are not expired.
    final sellable = batches
        .where(
          (b) =>
              b.qtyRemaining > 0 &&
              b.effectiveStatus(shelfLifeHours) != BatchStatus.expired,
        )
        .toList();
    // Step 2: Sort by FEFO (Expiring Soon first) then FIFO (oldest bakedAt timestamp first).
    sellable.sort((a, b) {
      final aStatus = a.effectiveStatus(shelfLifeHours);
      final bStatus = b.effectiveStatus(shelfLifeHours);
      if (aStatus != bStatus) {
        if (aStatus == BatchStatus.expiringSoon) return -1;
        if (bStatus == BatchStatus.expiringSoon) return 1;
      }
      return a.bakedAt.compareTo(b.bakedAt);
    });
    return sellable;
  }

  /// Returns the 1-based FIFO queue rank (`1` = sell first, `2` = next in line)
  /// for an active sellable batch, or `null` if depleted/expired/non-batch.
  int? fifoQueueRank(String batchId) {
    if (!tracksFifoBatches) return null;
    final queue = fifoOrderedActiveBatches;
    for (var i = 0; i < queue.length; i++) {
      if (queue[i].batchId == batchId) return i + 1;
    }
    return null;
  }

  /// Returns the primary FEFO/FIFO active batch with remaining stock.
  ProductBatch? get activeBatch {
    if (!tracksFifoBatches) return null;
    final queue = fifoOrderedActiveBatches;
    if (queue.isNotEmpty) return queue.first;
    return batches.isNotEmpty ? batches.first : null;
  }

  int get lowestPriceCentavos {
    if (options.isEmpty) return 0;
    return options.map((o) => o.priceCentavos).reduce((a, b) => a < b ? a : b);
  }

  Product copyWith({
    String? id,
    String? name,
    ProductCategory? category,
    List<ProductVariant>? options,
    int? stock,
    int? shelfLifeHours,
    bool? active,
    String? imageAsset,
    String? sku,
    List<ProductBatch>? batches,
    DateTime? createdAt,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      options: options ?? this.options,
      stock: stock ?? _baseStock,
      shelfLifeHours: shelfLifeHours ?? this.shelfLifeHours,
      active: active ?? this.active,
      imageAsset: imageAsset ?? this.imageAsset,
      sku: sku ?? this.sku,
      batches: batches ?? this.batches,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category.categoryId,
        'options': options.map((o) => o.toJson()).toList(),
        'stock': _baseStock,
        'shelfLifeHours': shelfLifeHours,
        'active': active,
        'imageAsset': imageAsset,
        'sku': sku,
        'batches': batches.map((b) => b.toJson()).toList(),
        'createdAt': createdAt?.toIso8601String(),
      };

  factory Product.fromJson(Map<String, dynamic> json) {
    final catStr = json['category'] as String? ?? 'cat-cakes';
    final matchedCat = ProductCategory.values.firstWhere(
      (c) => c.categoryId == catStr || c.label == catStr || c.name == catStr,
      orElse: () => ProductCategory.cakes,
    );
    final rawOptions = json['options'] as List<dynamic>? ?? const [];
    final rawBatches = json['batches'] as List<dynamic>? ?? const [];
    return Product(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      category: matchedCat,
      options: rawOptions
          .whereType<Map<String, dynamic>>()
          .map(ProductVariant.fromJson)
          .toList(),
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      shelfLifeHours: (json['shelfLifeHours'] as num?)?.toInt() ?? 48,
      active: json['active'] as bool? ?? true,
      imageAsset: json['imageAsset'] as String?,
      sku: json['sku'] as String?,
      batches: rawBatches
          .whereType<Map<String, dynamic>>()
          .map(ProductBatch.fromJson)
          .toList(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
    );
  }
}
