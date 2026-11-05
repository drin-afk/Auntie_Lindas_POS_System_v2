import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/product_image_view.dart';
import '../../menu/domain/product.dart';

class ProductCard extends StatefulWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.onVariantTap,
    this.onQuickAdd,
    this.onQuickDecrement,
    this.qtyInCart = 0,
    this.availableFor,
  });

  final Product product;
  final VoidCallback onTap;
  final ValueChanged<ProductVariant>? onVariantTap;
  final VoidCallback? onQuickAdd;
  final VoidCallback? onQuickDecrement;
  final int qtyInCart;

  /// Units of an option that can still be added (stock minus what's in cart).
  final int Function(ProductVariant)? availableFor;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final qtyInCart = widget.qtyInCart;
    final price = formatPeso(product.lowestPriceCentavos).replaceAll('.00', '');
    int avail(ProductVariant v) =>
        widget.availableFor?.call(v) ??
        (product.stockFor(v) - qtyInCart).clamp(0, product.stock);

    final soldOutOptions = product.options.where((o) => avail(o) <= 0).toList();
    final remainingStock = product.tracksVariantStock
        ? product.options.fold<int>(0, (s, o) => s + avail(o))
        : (product.stock - qtyInCart).clamp(0, product.stock);
    final outOfStock = product.options.isEmpty ||
        remainingStock <= 0 ||
        soldOutOptions.length == product.options.length;
    // Some options (e.g. Whole) are sold out but others (e.g. Sliced) remain.
    final partiallySoldOut =
        !outOfStock && product.tracksVariantStock && soldOutOptions.isNotEmpty;
    final lowStock = !outOfStock && remainingStock <= 5;
    final badgeText = outOfStock
        ? 'Out of stock'
        : partiallySoldOut
            ? (soldOutOptions.length == 1
                ? '${soldOutOptions.first.label} sold out'
                : '${soldOutOptions.length} options sold out')
            : '$remainingStock left';
    final badgeColor = outOfStock
        ? AppColors.maroon
        : partiallySoldOut
            ? const Color(0xFFC2410C)
            : (lowStock
                ? const Color(0xFFD97706)
                : Colors.black.withValues(alpha: .68));
    final activeBatch = product.activeBatch;
    final isExpiringSoon = activeBatch?.status == BatchStatus.expiringSoon;

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: Material(
        color: const Color(0xFFFAF4EE).withValues(alpha: .96),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        elevation: qtyInCart > 0 ? 6 : 2,
        child: InkWell(
          onTapDown: outOfStock ? null : (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: outOfStock
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  widget.onTap();
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: qtyInCart > 0
                    ? AppColors.orange
                    : (lowStock
                        ? Colors.amber.shade700.withValues(alpha: .5)
                        : Colors.black12),
                width: qtyInCart > 0 ? 2.4 : 1,
              ),
            ),
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ProductImageView(
                          imagePath: product.imageAsset,
                          fit: BoxFit.cover,
                          colorFilter: outOfStock
                              ? const ColorFilter.mode(
                                  Colors.grey,
                                  BlendMode.saturation,
                                )
                              : null,
                        ),
                        // Top-left: Product Code (ERD `products.code`)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .68),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              product.code,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ),
                        // Top-right: Stock status badge
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              badgeText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        // Bottom-left: Active Batch & Shelf life badge (ERD `batches`)
                        if (activeBatch != null)
                          Positioned(
                            bottom: 6,
                            left: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: isExpiringSoon
                                    ? const Color(0xFFB45309)
                                        .withValues(alpha: .9)
                                    : const Color(0xFF1B5E20)
                                        .withValues(alpha: .85),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${activeBatch.batchId} • ${product.shelfLifeDays}d',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        // Bottom-right: In-Cart animated badge
                        if (qtyInCart > 0)
                          Positioned(
                            bottom: 6,
                            right: 6,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(scale: anim, child: child),
                              child: Container(
                                key: ValueKey<int>(qtyInCart),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.orange,
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '$qtyInCart in basket',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF3E2418),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  product.options.length > 1 ? 'From $price' : price,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.maroon,
                  ),
                ),
                const SizedBox(height: 4),
                if (product.options.length > 1 && widget.onVariantTap != null)
                  SizedBox(
                    height: 24,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: product.options.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 4),
                      itemBuilder: (_, idx) {
                        final v = product.options[idx];
                        final vPrice =
                            formatPeso(v.priceCentavos).replaceAll('.00', '');
                        final vSoldOut =
                            product.tracksVariantStock && avail(v) <= 0;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: outOfStock
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  widget.onVariantTap!(v);
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: vSoldOut
                                  ? Colors.grey.shade200
                                  : const Color(0xFFEAD8C8),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: vSoldOut
                                    ? Colors.black12
                                    : AppColors.brown.withValues(alpha: .35),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              vSoldOut
                                  ? '${v.label} • Sold out'
                                  : '${v.label} $vPrice',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: vSoldOut
                                    ? Colors.black38
                                    : const Color(0xFF4A2E2E),
                                decoration:
                                    vSoldOut ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                else
                  const SizedBox(height: 4),
                const SizedBox(height: 5),
                if (qtyInCart > 0 &&
                    widget.onQuickAdd != null &&
                    widget.onQuickDecrement != null)
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.maroon,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(12),
                          ),
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onQuickDecrement!();
                          },
                          child: const SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(
                              Icons.remove_rounded,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: widget.onTap,
                            child: Text(
                              '$qtyInCart IN BASKET',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(12),
                          ),
                          onTap: outOfStock
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  widget.onQuickAdd!();
                                },
                          child: SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(
                              Icons.add_rounded,
                              color:
                                  outOfStock ? Colors.white38 : Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: outOfStock ? Colors.grey.shade500 : AppColors.brown,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                outOfStock
                                    ? Icons.block_rounded
                                    : Icons.add_shopping_cart_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                outOfStock ? 'UNAVAILABLE' : '+ ADD',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!outOfStock && widget.onQuickAdd != null)
                          Material(
                            color: Colors.black.withValues(alpha: .18),
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(12),
                            ),
                            child: InkWell(
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(12),
                              ),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                widget.onQuickAdd!();
                              },
                              child: const Tooltip(
                                message: 'Quick +1 to Basket',
                                child: SizedBox(
                                  width: 34,
                                  height: 32,
                                  child: Icon(
                                    Icons.flash_on_rounded,
                                    color: AppColors.orange,
                                    size: 16,
                                  ),
                                ),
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
      ),
    );
  }
}
