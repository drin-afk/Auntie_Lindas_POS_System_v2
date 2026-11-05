import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/product_image_view.dart';
import '../../../core/widgets/stock_alert.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../../menu/domain/product.dart';

/// Opens the POS item pop-up before adding [product] to the cart.
Future<void> showProductOrderDialog(
  BuildContext context,
  Product product, {
  ProductVariant? initialVariant,
}) =>
    showDialog(
      context: context,
      barrierColor: Colors.black38,
      builder: (_) => _ProductOrderPopup(
        product: product,
        initialVariant: initialVariant,
      ),
    );

/// Opens the POS item pop-up to edit or void an existing [item] in the cart.
Future<void> showItemEditDialog(BuildContext context, CartItem item) =>
    showDialog(
      context: context,
      barrierColor: Colors.black38,
      builder: (_) => _ProductOrderPopup(
        product: item.product,
        initialVariant: item.variant,
        existingItem: item,
      ),
    );

class _ProductOrderPopup extends ConsumerStatefulWidget {
  const _ProductOrderPopup({
    required this.product,
    this.initialVariant,
    this.existingItem,
  });

  final Product product;
  final ProductVariant? initialVariant;
  final CartItem? existingItem;

  @override
  ConsumerState<_ProductOrderPopup> createState() => _ProductOrderPopupState();
}

class _ProductOrderPopupState extends ConsumerState<_ProductOrderPopup> {
  late ProductVariant _variant;
  late int _qty;
  late String _batchId;

  // Drink-specific split selectors (Size + Temperature)
  String _drinkSize = 'Medium';
  String _drinkTemp = 'Cold';

  Product get _p => widget.product;
  bool get _isDrink => _p.category == ProductCategory.drinks;
  bool get _isEditing => widget.existingItem != null;
  int get _total => _variant.priceCentavos * _qty;

  @override
  void initState() {
    super.initState();
    _variant = widget.initialVariant ??
        widget.existingItem?.variant ??
        _p.firstAvailableOption ??
        _p.options.first;
    _qty = widget.existingItem?.qty ?? 1;
    _batchId = widget.existingItem?.resolvedBatchId ??
        _p.activeBatch?.batchId ??
        'BTH-STD';

    if (_isDrink) {
      _parseDrinkVariant(_variant.label);
    }
  }

  void _parseDrinkVariant(String label) {
    final lower = label.toLowerCase();
    _drinkSize = lower.contains('large') ? 'Large' : 'Medium';
    _drinkTemp = lower.contains('hot') ? 'Hot' : 'Cold';
  }

  void _syncDrinkVariant() {
    final targetLabel = '$_drinkSize ($_drinkTemp)'.toLowerCase();
    final exact = _p.options.where((o) => o.label.toLowerCase() == targetLabel);
    if (exact.isNotEmpty) {
      _variant = exact.first;
      return;
    }
    final byTemp = _p.options.where(
      (o) => o.label.toLowerCase().contains(_drinkTemp.toLowerCase()),
    );
    if (byTemp.isNotEmpty) {
      _variant = byTemp.first;
      return;
    }
    final bySize = _p.options.where(
      (o) => o.label.toLowerCase().contains(_drinkSize.toLowerCase()),
    );
    if (bySize.isNotEmpty) {
      _variant = bySize.first;
    }
  }

  /// Stock still available for the selected option (excludes the line being edited).
  int get _available => ref.read(cartProvider.notifier).availableFor(
        _p,
        _variant,
        excludeKey: widget.existingItem?.key,
      );

  /// Keeps the chosen quantity within what the selected option can supply.
  void _clampQtyToAvailable() {
    final a = _available;
    if (a > 0 && _qty > a) _qty = a;
  }

  void _showStockAlert() => StockAlert.show(
        context,
        productName:
            _p.tracksVariantStock ? '${_p.name} (${_variant.label})' : _p.name,
        available: _available,
      );

  void _increment() {
    if (_qty >= _available) {
      _showStockAlert();
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _qty++);
  }

  void _decrement() {
    HapticFeedback.lightImpact();
    setState(() {
      if (_qty > 1) _qty--;
    });
  }

  void _setQuickQty(int target) {
    if (target > _available) {
      if (_available > 0) {
        setState(() => _qty = _available);
      }
      _showStockAlert();
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _qty = target);
  }

  void _submit() {
    HapticFeedback.mediumImpact();
    final ctrl = ref.read(cartProvider.notifier);
    final bool ok;
    if (_isEditing) {
      ok = ctrl.update(
        widget.existingItem!.key,
        _variant,
        _qty,
        batchId: _batchId,
      );
    } else {
      ok = ctrl.add(
        _p,
        variant: _variant,
        batchId: _batchId,
        qty: _qty,
      );
    }

    if (ok) {
      StockAlert.dismiss();
      Navigator.pop(context);
    } else {
      _showStockAlert();
    }
  }

  @override
  Widget build(BuildContext context) {
    const darkBrown = Color(0xFF4A2E2E);
    const buttonBrown = Color(0xFF7A4A12);
    const borderCaramel = Color(0xFFD99A5B);
    const priceOrange = Color(0xFFD9822B);

    final formattedPrice =
        formatPeso(_total).replaceAll('.00', '').replaceFirst('₱', '₱ ');

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = MediaQuery.sizeOf(context).width;
        final effectiveW =
            constraints.maxWidth.isFinite ? constraints.maxWidth : screenW;
        final isPhone = effectiveW < 540;

        Widget buildControlsColumn() {
          return Column(
            crossAxisAlignment:
                isPhone ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
          Text(
            _p.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: isPhone ? TextAlign.center : TextAlign.left,
            style: TextStyle(
              fontSize: isPhone ? 26 : 36,
              height: 1.08,
              fontWeight: FontWeight.w800,
              color: darkBrown,
            ),
          ),
          const SizedBox(height: 10),

          // Option Pills Row
          if (_isDrink)
            Wrap(
              alignment: isPhone ? WrapAlignment.center : WrapAlignment.start,
              spacing: 10,
              runSpacing: 8,
              children: [
                _OptionPillDropdown<String>(
                  value: _drinkSize,
                  items: const ['Medium', 'Large'],
                  labelBuilder: (s) => s,
                  textColor: darkBrown,
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      _drinkSize = val;
                      _syncDrinkVariant();
                    });
                  },
                ),
                _OptionPillDropdown<String>(
                  value: _drinkTemp,
                  items: const ['Cold', 'Hot'],
                  labelBuilder: (t) => t,
                  textColor: _drinkTemp == 'Cold'
                      ? const Color(0xFF0A1D8F)
                      : const Color(0xFFB71C1C),
                  itemColorBuilder: (t) => t == 'Cold'
                      ? const Color(0xFF0A1D8F)
                      : const Color(0xFFB71C1C),
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      _drinkTemp = val;
                      _syncDrinkVariant();
                    });
                  },
                ),
              ],
            )
          else
            Wrap(
              alignment: isPhone ? WrapAlignment.center : WrapAlignment.start,
              spacing: 10,
              runSpacing: 8,
              children: [
                _OptionPillDropdown<ProductVariant>(
                  value: _p.options.firstWhere(
                    (o) => o.label == _variant.label,
                    orElse: () => _p.options.first,
                  ),
                  items: _p.options,
                  labelBuilder: (v) => v.label,
                  textColor: darkBrown,
                  isDisabled: (v) =>
                      _p.tracksVariantStock &&
                      ref.read(cartProvider.notifier).availableFor(
                            _p,
                            v,
                            excludeKey: widget.existingItem?.key,
                          ) <=
                          0,
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      _variant = val;
                      _clampQtyToAvailable();
                    });
                  },
                ),
                if (_p.batches.where((b) => b.qtyRemaining > 0).isNotEmpty)
                  _OptionPillDropdown<String>(
                    value: _p.batches.any((b) => b.batchId == _batchId)
                        ? _batchId
                        : _p.batches.first.batchId,
                    items: _p.batches
                        .where((b) => b.qtyRemaining > 0)
                        .map((b) => b.batchId)
                        .toList(),
                    labelBuilder: (b) => b,
                    textColor: const Color(0xFF1B5E20),
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() => _batchId = val);
                    },
                  ),
              ],
            ),

          const SizedBox(height: 10),

          // Price Label + Available Stock Indicator
          Wrap(
            alignment: isPhone ? WrapAlignment.center : WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Padding(
                padding: EdgeInsets.only(left: isPhone ? 0 : 6),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Text(
                    formattedPrice,
                    key: ValueKey<int>(_total),
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: priceOrange,
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$_available avail.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: darkBrown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // White Stadium Quantity Control: [ +    1    — ]
          Container(
            height: isPhone ? 54 : 60,
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StepperIconBtn(
                  icon: Icons.add_rounded,
                  onTap: _increment,
                  dimmed: _qty >= _available,
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 140),
                  child: Text(
                    '$_qty',
                    key: ValueKey<int>(_qty),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: darkBrown,
                    ),
                  ),
                ),
                _StepperIconBtn(
                  icon: Icons.remove_rounded,
                  onTap: _decrement,
                ),
              ],
            ),
          ),

          // Quick Quantity Presets for faster mobile ordering
          if (_available > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final preset in [1, 2, 3, 5].where((n) => n <= _available))
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _setQuickQty(preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _qty == preset ? AppColors.maroon : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _qty == preset
                              ? AppColors.maroon
                              : Colors.black12,
                        ),
                      ),
                      child: Text(
                        '×$preset',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: _qty == preset ? Colors.white : darkBrown,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 14 : 24,
        vertical: isPhone ? 16 : 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          child: Container(
            padding: EdgeInsets.fromLTRB(
              isPhone ? 18 : 28,
              isPhone ? 18 : 26,
              isPhone ? 18 : 28,
              isPhone ? 18 : 24,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFF6EFEA).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(isPhone ? 28 : 36),
              border: Border.all(
                color: borderCaramel,
                width: isPhone ? 4 : 6,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 28,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isPhone) ...[
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: SizedBox(
                          width: double.infinity,
                          height: 145,
                          child: ProductImageView(
                            imagePath: _p.imageAsset,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Material(
                          color: Colors.black54,
                          shape: const CircleBorder(),
                          child: IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  buildControlsColumn(),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Left: Product Image
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: SizedBox(
                          width: 190,
                          height: 195,
                          child: ProductImageView(
                            imagePath: _p.imageAsset,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 26),

                      // Right: Title, Pill Dropdowns, Price, and Quantity Pill
                      Expanded(child: buildControlsColumn()),
                    ],
                  ),
                SizedBox(height: isPhone ? 16 : 20),

                // Bottom Action Row: Full-Width Brown "Add" / "Update" Pill Button (+ Void when editing)
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: isPhone ? 54 : 62,
                        child: Material(
                          color: buttonBrown,
                          borderRadius: BorderRadius.circular(32),
                          elevation: 2,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(32),
                            onTap: _submit,
                            child: Center(
                              child: Text(
                                _isEditing ? 'Update' : 'Add',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: isPhone ? 22 : 28,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_isEditing) ...[
                      const SizedBox(width: 12),
                      SizedBox(
                        width: isPhone ? 108 : 130,
                        height: isPhone ? 54 : 62,
                        child: Material(
                          color: AppColors.maroon,
                          borderRadius: BorderRadius.circular(32),
                          elevation: 2,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(32),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(cartProvider.notifier)
                                  .remove(widget.existingItem!.key);
                              Navigator.pop(context);
                            },
                            child: Center(
                              child: Text(
                                'Void',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: isPhone ? 20 : 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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
  }
}

/// Pill selector that always opens its menu strictly downward below the pill.
class _OptionPillDropdown<T> extends StatelessWidget {
  const _OptionPillDropdown({
    required this.value,
    required this.items,
    required this.labelBuilder,
    required this.textColor,
    required this.onChanged,
    this.itemColorBuilder,
    this.isDisabled,
  });

  final T value;
  final List<T> items;
  final String Function(T) labelBuilder;
  final Color textColor;
  final ValueChanged<T?> onChanged;
  final Color Function(T)? itemColorBuilder;

  /// Returns true for options that are sold out and cannot be selected.
  final bool Function(T)? isDisabled;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      initialValue: null,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: Colors.white,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      popUpAnimationStyle: const AnimationStyle(
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
        duration: Duration(milliseconds: 180),
      ),
      onSelected: (v) {
        HapticFeedback.selectionClick();
        onChanged(v);
      },
      itemBuilder: (context) => [
        for (final item in items)
          if (isDisabled?.call(item) ?? false)
            PopupMenuItem<T>(
              enabled: false,
              height: 42,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.block_rounded,
                    size: 16,
                    color: Colors.black26,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    labelBuilder(item),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.black38,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFB3261E).withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Sold out',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB3261E),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            PopupMenuItem<T>(
              value: item,
              height: 42,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item == value
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 16,
                    color: itemColorBuilder != null
                        ? itemColorBuilder!(item)
                        : const Color(0xFF4A2E2E),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    labelBuilder(item),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: itemColorBuilder != null
                          ? itemColorBuilder!(item)
                          : const Color(0xFF4A2E2E),
                    ),
                  ),
                ],
              ),
            ),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.arrow_drop_down_rounded,
              color: Colors.black,
              size: 26,
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                labelBuilder(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperIconBtn extends StatelessWidget {
  const _StepperIconBtn({
    required this.icon,
    required this.onTap,
    this.dimmed = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 24,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          icon,
          size: 32,
          color: dimmed
              ? AppColors.orange.withValues(alpha: .35)
              : AppColors.orange,
        ),
      ),
    );
  }
}
