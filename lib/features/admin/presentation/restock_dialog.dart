import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../menu/domain/product.dart';
import '../../menu/presentation/menu_providers.dart';

class RestockResult {
  const RestockResult({
    required this.product,
    required this.addedQty,
    this.variantLabel,
    required this.newStock,
  });

  final Product product;
  final int addedQty;
  final String? variantLabel;
  final int newStock;
}

class RestockDialog extends ConsumerStatefulWidget {
  const RestockDialog({super.key, required this.product});

  final Product product;

  @override
  ConsumerState<RestockDialog> createState() => _RestockDialogState();
}

class _RestockDialogState extends ConsumerState<RestockDialog> {
  late final TextEditingController _qtyController;
  ProductVariant? _selectedVariant;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(text: '10');
    if (widget.product.tracksVariantStock &&
        widget.product.options.isNotEmpty) {
      _selectedVariant = widget.product.options.first;
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  void _applyAdd(int amount) {
    final cur = int.tryParse(_qtyController.text.trim()) ?? 0;
    _qtyController.text = '${cur + amount}';
  }

  void _confirm() {
    final qty = int.tryParse(_qtyController.text.trim()) ?? 0;
    if (qty <= 0) return;

    final prevStock = _selectedVariant != null
        ? widget.product.stockFor(_selectedVariant!)
        : widget.product.stock;

    final batchId = ref.read(productsProvider.notifier).restock(
          widget.product.id,
          qty,
          variantLabel: _selectedVariant?.label,
        );

    final updated = ref.read(productsProvider).firstWhere(
          (p) => p.id == widget.product.id,
          orElse: () => widget.product,
        );

    final newStock = _selectedVariant != null
        ? updated.stockFor(_selectedVariant!)
        : updated.stock;

    ref.read(stockMovementsProvider.notifier).recordMovement(
          product: updated,
          variantLabel: _selectedVariant?.label,
          batchId: batchId,
          type: StockMovementType.bakeIn,
          qtyDelta: qty,
          previousStock: prevStock,
          newStock: newStock,
          notes: updated.isMadeToOrder
              ? 'Made-to-Order cup/ingredient quota replenished (+$qty cups)'
              : 'Fresh batch restocked (${batchId ?? "FIFO"})',
        );

    Navigator.pop(
      context,
      RestockResult(
        product: updated,
        addedQty: qty,
        variantLabel: _selectedVariant?.label,
        newStock: newStock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final currentStock = _selectedVariant != null
        ? p.stockFor(_selectedVariant!)
        : p.stock;

    final isPhone = MediaQuery.sizeOf(context).width < 560;
    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 14 : 32,
        vertical: 20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isPhone ? 18 : 28,
            isPhone ? 20 : 24,
            isPhone ? 18 : 28,
            isPhone ? 20 : 24,
          ),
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
                      color: const Color(0xFF4F6B12).withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.add_shopping_cart_rounded,
                      color: Color(0xFF4F6B12),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Quick Restock',
                          style: GoogleFonts.leagueSpartan(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                          ),
                        ),
                        Text(
                          p.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 14),

              if (p.tracksVariantStock) ...[
                const Text(
                  'Select Variant / Size to Restock:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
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
                            fontSize: 13,
                            fontWeight: _selectedVariant == opt
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: _selectedVariant == opt
                                ? AppColors.maroon
                                : Colors.black87,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text('Current Stock:',
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: Colors.black54, fontSize: 13)),
                    ),
                    const SizedBox(width: 8),
                    Text('$currentStock units',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.maroon,
                            fontSize: 15)),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Text(
                p.isMadeToOrder
                    ? 'Cup / Serving Quota to Add (Made-to-Order):'
                    : 'Quantity to Add (Fresh FIFO Batch):',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _qtyController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  hintText: 'Enter quantity to add',
                  fillColor: Colors.white,
                  filled: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Colors.black26),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Quick Add: ',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.black54)),
                  for (final add in [5, 10, 20, 50])
                    InkWell(
                      onTap: () => _applyAdd(add),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAD8C8),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '+$add',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.maroon,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        foregroundColor: AppColors.brown,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Cancel',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: const Color(0xFF4F6B12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _confirm,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Restock Now',
                            style: TextStyle(fontWeight: FontWeight.w800)),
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
