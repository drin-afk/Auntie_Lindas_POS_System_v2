import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/product_photo_service.dart';
import '../../../core/widgets/product_image_view.dart';
import '../../menu/domain/product.dart';
import '../../menu/presentation/menu_providers.dart';

class _VariantRowData {
  _VariantRowData({
    required this.labelController,
    required this.priceController,
    required this.stockController,
  });

  final TextEditingController labelController;
  final TextEditingController priceController;
  final TextEditingController stockController;

  void dispose() {
    labelController.dispose();
    priceController.dispose();
    stockController.dispose();
  }
}

class ProductFormResult {
  const ProductFormResult({
    required this.product,
    required this.isNew,
  });

  final Product product;
  final bool isNew;
}

class ProductFormDialog extends ConsumerStatefulWidget {
  const ProductFormDialog({super.key, this.existingProduct});

  final Product? existingProduct;

  @override
  ConsumerState<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _shelfLifeController;

  late ProductCategory _selectedCategory;
  late bool _isActive;
  String _selectedImage = 'assets/images/logo.png';
  final _photoService = ProductPhotoService();
  bool _isUploadingPhoto = false;

  final List<_VariantRowData> _variantRows = [];
  bool _saving = false;

  bool get _isEditing => widget.existingProduct != null;
  bool get _hasCustomPhoto => _selectedImage != 'assets/images/logo.png';

  static String _centavosToInput(int centavos) {
    final pesos = centavos ~/ 100;
    final cents = centavos % 100;
    if (cents == 0) return '$pesos';
    return '$pesos.${cents.toString().padLeft(2, '0')}';
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  _VariantRowData _createVariantRow({
    required String label,
    required String price,
    required String stock,
  }) {
    final row = _VariantRowData(
      labelController: TextEditingController(text: label),
      priceController: TextEditingController(text: price),
      stockController: TextEditingController(text: stock),
    );
    row.labelController.addListener(_onFieldChanged);
    row.priceController.addListener(_onFieldChanged);
    row.stockController.addListener(_onFieldChanged);
    return row;
  }

  void _disposeVariantRow(_VariantRowData row) {
    row.labelController.removeListener(_onFieldChanged);
    row.priceController.removeListener(_onFieldChanged);
    row.stockController.removeListener(_onFieldChanged);
    row.dispose();
  }

  String get _previewStockText {
    final p = widget.existingProduct;
    if (p != null) {
      return '${p.stock} left';
    }
    var sum = 0;
    for (final row in _variantRows) {
      sum += int.tryParse(row.stockController.text.trim()) ?? 0;
    }
    return '$sum left';
  }

  String get _previewPriceText {
    if (_variantRows.isEmpty) return '₱150';
    final raw = _variantRows.first.priceController.text.trim();
    final priceStr = raw.isEmpty ? '150' : raw;
    return _variantRows.length > 1 ? 'From ₱$priceStr' : '₱$priceStr';
  }

  @override
  void initState() {
    super.initState();
    final p = widget.existingProduct;

    _nameController = TextEditingController(text: p?.name ?? '');
    _skuController = TextEditingController(text: p?.sku ?? '');
    _shelfLifeController =
        TextEditingController(text: '${p?.shelfLifeHours ?? 48}');

    _selectedCategory = p?.category ?? ProductCategory.cakes;
    _isActive = p?.active ?? true;
    _selectedImage = p?.imageAsset ?? 'assets/images/logo.png';

    if (p != null && p.options.isNotEmpty) {
      for (final opt in p.options) {
        _variantRows.add(_createVariantRow(
          label: opt.label,
          price: _centavosToInput(opt.priceCentavos),
          stock: '${opt.stock ?? p.stock}',
        ));
      }
    } else {
      // Seed 1 clean default option row; user can add more options anytime
      _variantRows.add(_createVariantRow(
        label: 'Regular',
        price: '150',
        stock: '${p?.stock ?? 20}',
      ));
    }

    _nameController.addListener(_onFieldChanged);
    _skuController.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFieldChanged);
    _skuController.removeListener(_onFieldChanged);

    _nameController.dispose();
    _skuController.dispose();
    _shelfLifeController.dispose();
    for (final row in _variantRows) {
      _disposeVariantRow(row);
    }
    super.dispose();
  }

  Future<void> _pickPhotoFromGallery() async {
    setState(() => _isUploadingPhoto = true);
    try {
      final path = await _photoService.pickFromGallery();
      if (path != null && mounted) {
        setState(() => _selectedImage = path);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Product photo uploaded and auto-resized to HD successfully.'),
            backgroundColor: Color(0xFF4F6B12),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load image: $e'),
            backgroundColor: AppColors.maroon,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _pickPhotoFromCamera() async {
    setState(() => _isUploadingPhoto = true);
    try {
      final path = await _photoService.pickFromCamera();
      if (path != null && mounted) {
        setState(() => _selectedImage = path);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Product photo captured and auto-resized to HD successfully.'),
            backgroundColor: Color(0xFF4F6B12),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to capture photo: $e'),
            backgroundColor: AppColors.maroon,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  void _addVariant() {
    setState(() {
      _variantRows.add(_createVariantRow(
        label: 'Option ${_variantRows.length + 1}',
        price: '200',
        stock: _isEditing ? '0' : '5',
      ));
    });
  }

  void _removeVariant(int index) {
    if (_variantRows.length <= 1) return;
    setState(() {
      final removed = _variantRows.removeAt(index);
      _disposeVariantRow(removed);
    });
  }

  void _save() {
    if (_saving || !_formKey.currentState!.validate()) return;
    _saving = true;

    final existing = widget.existingProduct;
    final name = _nameController.text.trim();
    final sku = _skuController.text.trim().isEmpty
        ? 'CK-${(name.hashCode.abs() % 900 + 100)}'
        : _skuController.text.trim().toUpperCase();
    final shelfLife = _selectedCategory.isPerishableBatchTracked
        ? (int.tryParse(_shelfLifeController.text.trim()) ?? 48)
        : 0;

    final options = <ProductVariant>[];
    var stockSum = 0;
    final tracksPerOption = existing == null || existing.tracksVariantStock;

    for (final row in _variantRows) {
      final label = row.labelController.text.trim();
      final priceCentavos =
          parsePesoToCentavos(row.priceController.text.trim()) ?? 0;
      final stock = int.tryParse(row.stockController.text.trim()) ?? 0;
      options.add(ProductVariant(
        label: label.isEmpty ? 'Regular' : label,
        priceCentavos: priceCentavos,
        stock: tracksPerOption ? stock : null,
      ));
      stockSum += stock;
    }

    final totalStock = existing != null ? existing.stock : stockSum;

    if (existing != null) {
      final updated = existing.copyWith(
        name: name,
        category: _selectedCategory,
        sku: sku,
        shelfLifeHours: shelfLife,
        active: _isActive,
        imageAsset: _selectedImage,
        options: options,
        stock: totalStock,
      );
      ref.read(productsProvider.notifier).update(updated);
      Navigator.pop(
        context,
        ProductFormResult(product: updated, isNew: false),
      );
      return;
    }

    final newId = 'p-${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '-')}-${DateTime.now().millisecondsSinceEpoch % 10000}';
    final initialBatch = ProductBatch(
      batchId: 'BTH-${DateTime.now().year.toString().substring(2)}${DateTime.now().month.toString().padLeft(2, '0')}-01',
      productId: newId,
      bakedAt: DateTime.now(),
      qtyBaked: totalStock,
      qtyRemaining: totalStock,
      status: BatchStatus.fresh,
    );

    final newProduct = Product(
      id: newId,
      name: name,
      category: _selectedCategory,
      sku: sku,
      shelfLifeHours: shelfLife,
      active: _isActive,
      imageAsset: _selectedImage,
      options: options,
      stock: totalStock,
      createdAt: DateTime.now(),
      batches: (_selectedCategory.isPerishableBatchTracked && totalStock > 0)
          ? [initialBatch]
          : const [],
    );

    ref.read(productsProvider.notifier).add(newProduct);
    Navigator.pop(
      context,
      ProductFormResult(product: newProduct, isNew: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPhone = MediaQuery.sizeOf(context).width < 620;
    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isPhone ? 12 : 32,
        vertical: isPhone ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isPhone ? 16 : 36,
            isPhone ? 18 : 28,
            isPhone ? 16 : 36,
            isPhone ? 16 : 24,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: isPhone ? 42 : 48,
                      height: isPhone ? 42 : 48,
                      decoration: BoxDecoration(
                        color: AppColors.maroon.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.inventory_2_rounded,
                        color: AppColors.maroon,
                        size: isPhone ? 22 : 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing ? 'Edit Product' : 'Add New Product',
                            style: GoogleFonts.leagueSpartan(
                              fontSize: isPhone ? 24 : 32,
                              fontWeight: FontWeight.w800,
                              color: AppColors.maroon,
                            ),
                          ),
                          Text(
                            _isEditing
                                ? 'Update catalog details, pricing, shelf life, and variants'
                                : 'Create a fresh catalog item for Auntie Linda\'s POS',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 24),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 14),

                // Scrollable Body
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Basic Details Row (Name + SKU)
                        if (isPhone) ...[
                          _buildTextField(
                            controller: _nameController,
                            label: 'Product Name',
                            hint: 'e.g., Ube Custard Cake',
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Product name is required'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          _buildTextField(
                            controller: _skuController,
                            label: 'SKU / Item Code',
                            hint: 'e.g., CK-005',
                          ),
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: _buildTextField(
                                  controller: _nameController,
                                  label: 'Product Name',
                                  hint: 'e.g., Ube Custard Cake',
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                          ? 'Product name is required'
                                          : null,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 4,
                                child: _buildTextField(
                                  controller: _skuController,
                                  label: 'SKU / Item Code',
                                  hint: 'e.g., CK-005',
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 14),

                        // Category & Shelf Life & Active Status Row
                        if (isPhone) ...[
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Category',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.black26),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<ProductCategory>(
                                    value: _selectedCategory,
                                    isExpanded: true,
                                    borderRadius: BorderRadius.circular(16),
                                    items: [
                                      for (final cat in ProductCategory.values)
                                        DropdownMenuItem(
                                          value: cat,
                                          child: Text(
                                            cat.label,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _selectedCategory = v);
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                flex: 6,
                                child: _selectedCategory
                                        .isPerishableBatchTracked
                                    ? _buildTextField(
                                        controller: _shelfLifeController,
                                        label: 'Shelf Life (Hours)',
                                        hint: '48',
                                        keyboardType: TextInputType.number,
                                        validator: (v) {
                                          final n = int.tryParse(v ?? '');
                                          if (n == null || n <= 0) {
                                            return 'Enter valid hours';
                                          }
                                          return null;
                                        },
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Preparation Mode',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            height: 48,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF6EFE8),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: const Color(0xFFD99A5B)
                                                    .withValues(alpha: .5),
                                              ),
                                            ),
                                            child: const Row(
                                              children: [
                                                Icon(
                                                  Icons.local_cafe_rounded,
                                                  size: 16,
                                                  color: AppColors.maroon,
                                                ),
                                                SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    'Made-to-Order',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppColors.maroon,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Status',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      value: _isActive,
                                      activeThumbColor: AppColors.maroon,
                                      title: Text(
                                        _isActive ? 'Active' : 'Inactive',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: _isActive
                                              ? const Color(0xFF4F6B12)
                                              : Colors.grey,
                                        ),
                                      ),
                                      onChanged: (val) =>
                                          setState(() => _isActive = val),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Category',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border:
                                            Border.all(color: Colors.black26),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<ProductCategory>(
                                          value: _selectedCategory,
                                          isExpanded: true,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          items: [
                                            for (final cat
                                                in ProductCategory.values)
                                              DropdownMenuItem(
                                                value: cat,
                                                child: Text(cat.label,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600)),
                                              ),
                                          ],
                                          onChanged: (v) {
                                            if (v != null) {
                                              setState(
                                                  () => _selectedCategory = v);
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 4,
                                child: _selectedCategory
                                        .isPerishableBatchTracked
                                    ? _buildTextField(
                                        controller: _shelfLifeController,
                                        label: 'Shelf Life (Hours)',
                                        hint: '48',
                                        keyboardType: TextInputType.number,
                                        validator: (v) {
                                          final n = int.tryParse(v ?? '');
                                          if (n == null || n <= 0) {
                                            return 'Enter valid hours';
                                          }
                                          return null;
                                        },
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Preparation Mode',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            height: 48,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF6EFE8),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: const Color(0xFFD99A5B)
                                                    .withValues(alpha: .5),
                                              ),
                                            ),
                                            child: const Row(
                                              children: [
                                                Icon(
                                                  Icons.local_cafe_rounded,
                                                  size: 17,
                                                  color: AppColors.maroon,
                                                ),
                                                SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    'Made-to-Order (Fresh per Cup)',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppColors.maroon,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Status',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SwitchListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      value: _isActive,
                                      activeThumbColor: AppColors.maroon,
                                      title: Text(
                                        _isActive ? 'Active' : 'Inactive',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: _isActive
                                              ? const Color(0xFF4F6B12)
                                              : Colors.grey,
                                        ),
                                      ),
                                      onChanged: (val) =>
                                          setState(() => _isActive = val),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 16),

                        // Product Thumbnail & Card Box Preview Section
                        Container(
                          padding: EdgeInsets.all(isPhone ? 12 : 16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFFEAD8C8),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.image_rounded,
                                        size: 20,
                                        color: AppColors.maroon,
                                      ),
                                      SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          'Product Thumbnail & Live Card Preview',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF4F6B12)
                                          .withValues(alpha: .12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.hd_rounded,
                                          size: 14,
                                          color: Color(0xFF4F6B12),
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'HD Auto-Resized (1:1 Fit)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF4F6B12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 16,
                                runSpacing: 14,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  // Left side: Photo Upload Controls
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: isPhone ? 420 : 380,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Upload Buttons
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            FilledButton.icon(
                                              style: FilledButton.styleFrom(
                                                backgroundColor: AppColors.maroon,
                                                minimumSize: const Size(0, 42),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 16,
                                                  vertical: 10,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                              icon: _isUploadingPhoto
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Colors.white,
                                                      ),
                                                    )
                                                  : const Icon(
                                                      Icons
                                                          .add_photo_alternate_rounded,
                                                      size: 18,
                                                    ),
                                              label: Text(
                                                _isUploadingPhoto
                                                    ? 'Processing HD...'
                                                    : (_hasCustomPhoto
                                                        ? 'Change Photo'
                                                        : 'Upload / Choose Photo'),
                                              ),
                                              onPressed: _isUploadingPhoto
                                                  ? null
                                                  : _pickPhotoFromGallery,
                                            ),
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    AppColors.maroon,
                                                side: const BorderSide(
                                                    color: AppColors.maroon),
                                                minimumSize: const Size(0, 42),
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 10,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.camera_alt_rounded,
                                                size: 18,
                                              ),
                                              label: const Text('Take Photo'),
                                              onPressed: _isUploadingPhoto
                                                  ? null
                                                  : _pickPhotoFromCamera,
                                            ),
                                            if (_hasCustomPhoto)
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor: Colors.red.shade700,
                                                  minimumSize: const Size(0, 42),
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 10,
                                                  ),
                                                ),
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 18,
                                                ),
                                                label: const Text('Use Default Logo'),
                                                onPressed: () {
                                                  setState(() {
                                                    _selectedImage = 'assets/images/logo.png';
                                                  });
                                                },
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 14),

                                        // Status summary / instructions banner
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF9F3EC),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: const Color(0xFFEAD8C8),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                _hasCustomPhoto
                                                    ? Icons.check_circle_rounded
                                                    : Icons.info_outline_rounded,
                                                size: 20,
                                                color: _hasCustomPhoto
                                                    ? const Color(0xFF4F6B12)
                                                    : Colors.brown.shade600,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  _hasCustomPhoto
                                                      ? 'Custom HD product photo active. Auto-resized to 1:1 square for crisp display on the POS terminal.'
                                                      : 'No photo uploaded yet. Auntie Linda\'s brand logo will be used by default until a photo is added.',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    height: 1.35,
                                                    color: _hasCustomPhoto
                                                        ? const Color(0xFF334A06)
                                                        : Colors.brown.shade800,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Right side: Exact Live Product Box / Card Preview
                                  Container(
                                    width: 164,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFAF4EE)
                                          .withValues(alpha: .96),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: const Color(0xFFD99A5B),
                                        width: 1.5,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 6,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    padding: const EdgeInsets.all(9),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // Top Box with exact 1:1 image and badges
                                        SizedBox(
                                          height: 110,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                ProductImageView(
                                                  imagePath: _selectedImage,
                                                  fit: BoxFit.cover,
                                                ),
                                                // Top-left SKU badge
                                                Positioned(
                                                  top: 4,
                                                  left: 4,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(alpha: .68),
                                                      borderRadius:
                                                          BorderRadius.circular(6),
                                                    ),
                                                    child: Text(
                                                      _skuController.text
                                                              .trim()
                                                              .isEmpty
                                                          ? 'CODE'
                                                          : _skuController.text
                                                              .trim()
                                                              .toUpperCase(),
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                // Top-right Stock badge
                                                Positioned(
                                                  top: 4,
                                                  right: 4,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(alpha: .68),
                                                      borderRadius:
                                                          BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      _previewStockText,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 9,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        // Product Name (live)
                                        Text(
                                          _nameController.text.trim().isEmpty
                                              ? 'Product Name'
                                              : _nameController.text.trim(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF3E2418),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        // Price (live)
                                        Text(
                                          _previewPriceText,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.maroon,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        // Exact fit confirmation badge
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2, horizontal: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEAD8C8),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: const Center(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 11,
                                                    color: Color(0xFF4F6B12),
                                                  ),
                                                  SizedBox(width: 3),
                                                  Text(
                                                    'Exact Panel Fit',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF4F6B12),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Unified Pricing & Options Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Pricing & Options',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.maroon,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Keep 1 option for a single-price item (e.g. Regular), or add sizes/variants.',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.black54,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.maroon.withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _variantRows.length == 1
                                    ? '1 Option'
                                    : '${_variantRows.length} Options',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.maroon,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (_isEditing) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF6EFE8),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: const Color(0xFFD99A5B).withValues(alpha: .45)),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.lock_clock_rounded,
                                  size: 18,
                                  color: AppColors.maroon,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Stock quantities are read-only in Catalog Edit mode (${widget.existingProduct!.stock} units on hand). To restock or adjust inventory with FIFO batch & audit tracking, use the Stocks panel.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF4A2E2E),
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        Container(
                          padding: EdgeInsets.all(isPhone ? 12 : 16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < _variantRows.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: isPhone && !_isEditing
                                      ? Column(
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  flex: 5,
                                                  child: _buildTextField(
                                                    controller: _variantRows[i]
                                                        .labelController,
                                                    label:
                                                        'Option / Size Label',
                                                    hint: 'e.g., Regular',
                                                    validator: (v) => (v ==
                                                                null ||
                                                            v.trim().isEmpty)
                                                        ? 'Required'
                                                        : null,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  flex: 4,
                                                  child: _buildTextField(
                                                    controller: _variantRows[i]
                                                        .priceController,
                                                    label: 'Price (₱)',
                                                    hint: '180.00',
                                                    keyboardType:
                                                        const TextInputType
                                                            .numberWithOptions(
                                                      decimal: true,
                                                    ),
                                                    validator: (v) {
                                                      final c =
                                                          parsePesoToCentavos(
                                                              v ?? '');
                                                      if (c == null || c <= 0) {
                                                        return 'Invalid';
                                                      }
                                                      return null;
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: _buildTextField(
                                                    controller: _variantRows[i]
                                                        .stockController,
                                                    label: 'Initial Stock',
                                                    hint: '10',
                                                    keyboardType:
                                                        TextInputType.number,
                                                    validator: (v) {
                                                      final n =
                                                          int.tryParse(v ?? '');
                                                      if (n == null || n < 0) {
                                                        return 'Invalid';
                                                      }
                                                      return null;
                                                    },
                                                  ),
                                                ),
                                                if (_variantRows.length >
                                                    1) ...[
                                                  const SizedBox(width: 8),
                                                  IconButton(
                                                    icon: const Icon(
                                                      Icons
                                                          .delete_outline_rounded,
                                                      color: Color(0xFFB3261E),
                                                    ),
                                                    tooltip: 'Remove option',
                                                    onPressed: () =>
                                                        _removeVariant(i),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        )
                                      : Row(
                                          children: [
                                            Expanded(
                                              flex: 4,
                                              child: _buildTextField(
                                                controller: _variantRows[i]
                                                    .labelController,
                                                label: 'Option / Size Label',
                                                hint:
                                                    'e.g., Regular / Sliced / Whole',
                                                validator: (v) => (v == null ||
                                                        v.trim().isEmpty)
                                                    ? 'Required'
                                                    : null,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              flex: 4,
                                              child: _buildTextField(
                                                controller: _variantRows[i]
                                                    .priceController,
                                                label: isPhone
                                                    ? 'Price (₱)'
                                                    : 'Price in PHP (₱)',
                                                hint: '180.00',
                                                keyboardType:
                                                    const TextInputType
                                                        .numberWithOptions(
                                                  decimal: true,
                                                ),
                                                validator: (v) {
                                                  final c = parsePesoToCentavos(
                                                      v ?? '');
                                                  if (c == null || c <= 0) {
                                                    return 'Invalid price';
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ),
                                            if (!_isEditing) ...[
                                              const SizedBox(width: 10),
                                              Expanded(
                                                flex: 3,
                                                child: _buildTextField(
                                                  controller: _variantRows[i]
                                                      .stockController,
                                                  label: 'Initial Stock',
                                                  hint: '10',
                                                  keyboardType:
                                                      TextInputType.number,
                                                  validator: (v) {
                                                    final n =
                                                        int.tryParse(v ?? '');
                                                    if (n == null || n < 0) {
                                                      return 'Invalid';
                                                    }
                                                    return null;
                                                  },
                                                ),
                                              ),
                                            ],
                                            if (_variantRows.length > 1) ...[
                                              const SizedBox(width: 6),
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: Color(0xFFB3261E),
                                                ),
                                                tooltip: 'Remove option',
                                                onPressed: () =>
                                                    _removeVariant(i),
                                              ),
                                            ],
                                          ],
                                        ),
                                ),
                              const SizedBox(height: 6),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.maroon,
                                  side: const BorderSide(
                                      color: AppColors.maroon, width: 1.2),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: _addVariant,
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Add Option / Size'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 14),

                // Bottom Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(isPhone ? 0 : 120, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: AppColors.brown,
                          side: const BorderSide(
                              color: AppColors.brown, width: 1.4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: Size(isPhone ? 0 : 160, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          backgroundColor: AppColors.maroon,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _save,
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _isEditing ? 'Save Changes' : 'Create Product',
                            style: const TextStyle(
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
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.black38, fontSize: 14),
            fillColor: Colors.white,
            filled: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Colors.black26),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Colors.black26),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide:
                  const BorderSide(color: AppColors.maroon, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
