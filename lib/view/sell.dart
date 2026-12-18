import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';

import '../services/product_service.dart';
import '../models/Category.dart';
import '../models/product_variant.dart';
import '../models/sell_product_model.dart';

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'common/header.dart';
import 'common/footer.dart';

import 'login.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import 'common/favorite_helper.dart';

class SellPage extends StatefulWidget {
  final int? productId;

  const SellPage({super.key, this.productId});

  @override
  State<SellPage> createState() => _SellPageState();
}

class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  static const separator = ',';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Keep only digits
    String newText = newValue.text.replaceAll(RegExp(r'[^\d]'), '');

    if (newText.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final formatted = _formatNumber(newText);

    // Keep cursor in a sensible place
    int selectionIndex =
        formatted.length - (newValue.text.length - newValue.selection.end);
    selectionIndex = selectionIndex.clamp(0, formatted.length);

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: selectionIndex),
    );
  }

  String _formatNumber(String value) {
    final buffer = StringBuffer();
    for (int i = 0; i < value.length; i++) {
      if (i > 0 && (value.length - i) % 3 == 0) {
        buffer.write(separator);
      }
      buffer.write(value[i]);
    }
    return buffer.toString();
  }
}

class ProductImageSlot {
  final int? id;
  final String? imageUrl;
  final Uint8List? bytes;
  final int sortOrder;

  const ProductImageSlot({
    this.id,
    this.imageUrl,
    this.bytes,
    this.sortOrder = 1,
  });

  bool get isEmpty =>
      (imageUrl == null || imageUrl!.isEmpty) &&
      (bytes == null || bytes!.isEmpty);

  bool get isExisting =>
      id != null && id! > 0 && imageUrl != null && imageUrl!.isNotEmpty;

  bool get isNew => bytes != null && bytes!.isNotEmpty;
}

/// Helper to parse price that may contain commas
double? parsePrice(String text) {
  if (text.trim().isEmpty) return null;
  final cleaned = text.replaceAll(',', '');
  return double.tryParse(cleaned);
}

// ========== ADD THESE TWO FUNCTIONS HERE ==========

/// Shared price validator for main form + variant dialog.
String? priceValidator(
  String? value, {
  bool required = true,
  String emptyMessage = 'Please enter Price',
  bool mustBePositive = true,
}) {
  if (value == null || value.trim().isEmpty) {
    return required ? emptyMessage : null;
  }

  final price = parsePrice(value);
  if (price == null) {
    return 'Invalid price';
  }

  if (mustBePositive && price <= 0) {
    return 'Must be > 0';
  }

  return null;
}

/// Discount price validator (only when discount is enabled).
String? discountPriceValidator(String? value, {required bool enabled}) {
  if (!enabled) return null;
  return priceValidator(
    value,
    required: true,
    emptyMessage: 'Enter discount price',
    mustBePositive: false,
  );
}

// ========== END ==========

class _VariantDialog extends StatefulWidget {
  final ProductVariant? existingVariant;
  final bool isEdit;

  const _VariantDialog({this.existingVariant, required this.isEdit});

  @override
  State<_VariantDialog> createState() => _VariantDialogState();
}

class _VariantDialogState extends State<_VariantDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController variantController;
  late final TextEditingController variantqtyController;
  late final TextEditingController variantpriceController;
  late final TextEditingController variantdiscountPriceController;
  bool enableDiscountPrice = false;

  @override
  void initState() {
    super.initState();

    variantController = TextEditingController();
    variantqtyController = TextEditingController();
    variantpriceController = TextEditingController();
    variantdiscountPriceController = TextEditingController();

    // If editing an existing variant, load its values.
    if (widget.existingVariant != null) {
      final item = widget.existingVariant!;

      variantController.text = item.variantName;
      variantqtyController.text = item.quantity.toStringAsFixed(0);

      variantpriceController.text = NumberFormat('#,##0').format(item.price);

      if (item.discountPrice != null && item.discountPrice! > 0) {
        variantdiscountPriceController.text = NumberFormat(
          '#,##0',
        ).format(item.discountPrice!);
        enableDiscountPrice = true;
      }
    }
  }

  @override
  void dispose() {
    variantController.dispose();
    variantqtyController.dispose();
    variantpriceController.dispose();
    variantdiscountPriceController.dispose();
    super.dispose();
  }

  void saveVariant() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final price = parsePrice(variantpriceController.text);
    final quantity = int.tryParse(variantqtyController.text.trim());

    final discountPriceText = variantdiscountPriceController.text.trim();
    final discountPrice = discountPriceText.isEmpty
        ? null
        : parsePrice(discountPriceText);

    if (price == null || quantity == null) {
      return;
    }

    if (discountPriceText.isNotEmpty && discountPrice == null) {
      return;
    }

    // Variant discount must be less than variant price
    if (discountPrice != null && discountPrice >= price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Discount price must be less than price.'),
        ),
      );
      return;
    }

    final variant = ProductVariant(
      variantId: widget.existingVariant?.variantId ?? '',
      variantName: variantController.text.trim(),
      quantity: quantity,
      price: price,
      discountPrice: discountPrice,
    );

    Navigator.pop(context, variant);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xfffdfaf4),

      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),

      titlePadding: EdgeInsets.zero,

      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),

        decoration: const BoxDecoration(
          color: Color(0xFFC77C2E),

          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
          ),
        ),

        child: Row(
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              color: Colors.white,
              size: 28,
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Text(
                widget.isEdit ? "Edit Product Variant" : "Add Product Variant",

                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),

      content: SizedBox(
        width: 400,

        child: Form(
          key: _formKey,

          child: Column(
            mainAxisSize: MainAxisSize.min,

            children: [
              // VARIANT NAME
              TextFormField(
                controller: variantController,

                decoration: const InputDecoration(
                  labelText: "SKU",
                  border: OutlineInputBorder(),
                ),

                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return "Please enter SKU";
                  }

                  return null;
                },
              ),

              const SizedBox(height: 12),

              // PRICE + DISCOUNT PRICE
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // PRICE
                  Expanded(
                    child: TextFormField(
                      controller: variantpriceController,
                      textAlign: TextAlign.right,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),

                      inputFormatters: [ThousandsSeparatorInputFormatter()],

                      decoration: const InputDecoration(
                        labelText: "Price",
                        suffixText: "Ks",
                        border: OutlineInputBorder(),
                      ),

                      validator: (value) => priceValidator(value),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      children: [
                        TextFormField(
                          controller: variantdiscountPriceController,
                          enabled: enableDiscountPrice,
                          textAlign: TextAlign.right,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [ThousandsSeparatorInputFormatter()],
                          decoration: const InputDecoration(
                            labelText: "Discount Price",
                            suffixText: "Ks",
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (!enableDiscountPrice) return null;

                            if (value == null || value.trim().isEmpty) {
                              return 'Enter discount price';
                            }

                            final disc = parsePrice(value);
                            if (disc == null) {
                              return 'Invalid price';
                            }

                            final main = parsePrice(
                              variantpriceController.text,
                            );
                            if (main != null && disc >= main) {
                              return 'Discount price must be less than price.';
                            }

                            return null;
                          },
                        ),
                        Row(
                          children: [
                            Checkbox(
                              value: enableDiscountPrice == true,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (value) {
                                setState(() {
                                  enableDiscountPrice = value == true;

                                  if (!enableDiscountPrice) {
                                    variantdiscountPriceController.clear();
                                  }
                                });
                              },
                            ),

                            const Text(
                              "Discount Item",
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // QUANTITY
              TextFormField(
                controller: variantqtyController,

                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),

                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
                ],

                decoration: const InputDecoration(
                  labelText: "Quantity",
                  border: OutlineInputBorder(),
                ),

                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return "Please enter Quantity";
                  }

                  final quantity = double.tryParse(value.trim());

                  if (quantity == null) {
                    return "Please enter a valid quantity";
                  }

                  if (quantity <= 0) {
                    return "Quantity must be greater than 0";
                  }

                  return null;
                },
              ),
            ],
          ),
        ),
      ),

      actions: [
        // CANCEL
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },

          child: const Text("Cancel"),
        ),

        // SAVE / UPDATE
        ElevatedButton(
          onPressed: saveVariant,

          child: Text(widget.isEdit ? "Update" : "Save"),
        ),
      ],
    );
  }
}

class _SellPageState extends State<SellPage> {
  final titleController = TextEditingController();
  final descriptionController = TextEditingController();
  final priceController = TextEditingController();
  final discountPriceController = TextEditingController();
  bool enableDiscountPrice = false;
  final skuController = TextEditingController();
  final qtyController = TextEditingController();
  final ScrollController _categoryScrollController = ScrollController();
  // final variantqtyController = TextEditingController();
  // final variantpriceController = TextEditingController();

  final locationController = TextEditingController();
  final phoneController = TextEditingController();
  final messengerController = TextEditingController();
  final telegramController = TextEditingController();
  final viberController = TextEditingController();
  final conditionController = TextEditingController();

  List<BuyerContactMethod> buyerContactMethods = [];

  BuyerContactMethod? selectedBuyerContactMethod;
  bool isSubcategoryListExpanded = true;

  // Actual API group ID selected in the dropdown.
  int? selectedBusinessContactGroupId;

  bool isLoadingBuyerMethods = false;
  bool isLoadingBuyerDetail = false;

  int? _productBusinessContactGroupId;

  bool isNewBuyerMethod = false;

  bool isSubmitting = false;

  bool telegramVisible = false;
  bool viberVisible = false;

  bool agreedToTerms = false;

  List<Category> categories = [];
  List<int> selectedCategoryIds = [];

  /// Parent main-category id → subcategory tree from API
  Map<int, List<CategoryNode>> subcategoriesByParentId = {};

  /// Selected subcategory / child ids (any depth)
  Set<int> selectedSubcategoryIds = {};

  /// Expanded nodes (show children when checked or expanded)
  Set<int> expandedSubcategoryIds = {};

  bool isLoadingSubcategories = false;

  List<ProductVariant> variants = [];
  List<ProductImageSlot> imageSlots = List.generate(
    10,
    (i) => ProductImageSlot(sortOrder: i + 1),
  );
  final ImagePicker picker = ImagePicker();
  bool isActive = true;

  String? _productCode;

  int? _productId;

  String? titleError;
  String? descriptionError;
  String? priceError;
  String? skuError;
  String? qtyError;
  String? phoneError;
  String? messengerError;
  String? categoryError;
  String? discountPriceError;

  // Count only selected subcategories.
  int get _totalSelectedCategoryCount => selectedSubcategoryIds.length;

  Future<void> _showMaxCategoryDialog() async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xfffdfaf4),
          title: const Text("Maximum Reached"),
          content: const Text(
            "You can select up to 3 categories only (including subcategories).",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("OK"),
            ),
          ],
        );
      },
    );
  }

  String _subcategoryNameById(int id) {
    for (final tree in subcategoriesByParentId.values) {
      for (final node in tree.expand((n) => n.flatten())) {
        if (node.id == id) return node.name;
      }
    }
    return 'ID $id'; // fallback if tree not loaded yet
  }

  void _removeSubcategory(int id) {
    setState(() {
      selectedSubcategoryIds.remove(id);
      selectedCategoryIds.remove(id);
    });
  }

  final ProductService productService = ProductService();
  @override
  void initState() {
    super.initState();

    // Always load categories.
    loadCategories();
    loadBuyerContactMethods();

    // Only load product data when productCode is provided.
    if (widget.productId != null) {
      loadProduct(widget.productId!);
    }
  }

  @override
  void dispose() {
    _categoryScrollController.dispose();

    titleController.dispose();
    descriptionController.dispose();
    priceController.dispose();
    discountPriceController.dispose();
    skuController.dispose();
    qtyController.dispose();
    locationController.dispose();
    phoneController.dispose();
    messengerController.dispose();
    telegramController.dispose();
    viberController.dispose();
    conditionController.dispose();

    super.dispose();
  }

  void _scrollCategories(bool scrollRight) {
    if (!_categoryScrollController.hasClients) return;

    final double currentPosition = _categoryScrollController.offset;

    final double targetPosition = scrollRight
        ? currentPosition + 250
        : currentPosition - 250;

    _categoryScrollController.animateTo(
      targetPosition.clamp(
        0.0,
        _categoryScrollController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _selectProductBusinessContactGroup() {
    if (!mounted || buyerContactMethods.isEmpty) {
      return;
    }

    final groupId = _productBusinessContactGroupId;

    debugPrint('Product contact group ID: $groupId');
    debugPrint(
      'Available contact group IDs: '
      '${buyerContactMethods.map((m) => m.methodId).toList()}',
    );

    if (groupId == null) {
      return;
    }

    BuyerContactMethod? matchedMethod;

    for (final method in buyerContactMethods) {
      if (method.methodId == groupId) {
        matchedMethod = method;
        break;
      }
    }

    if (matchedMethod == null) {
      debugPrint('Contact group $groupId is not in the dropdown list.');
      return;
    }

    setState(() {
      selectedBusinessContactGroupId = groupId;
      selectedBuyerContactMethod = matchedMethod;
      isNewBuyerMethod = false;
    });

    debugPrint('Selected contact group ID: $groupId');

    // Group 0 is valid, but do not call the detail API for it.
    // The product's existing contact fields have already been loaded.
    if (groupId == 0) {
      setState(() {
        isLoadingBuyerDetail = false;
      });
      return;
    }

    onBuyerContactMethodSelected(matchedMethod);
  }

  bool get _contactsReadOnly {
    // Existing positive group IDs load saved contacts and remain read-only.
    return selectedBusinessContactGroupId != null &&
        selectedBusinessContactGroupId! > 0 &&
        !isNewBuyerMethod;
  }

  Future<void> _showLoginRequiredDialog() async {
    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xfffdfaf4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.lock_outline, color: Color(0xFFC77C2E), size: 28),
              SizedBox(width: 10),
              Text(
                "Login Required",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "Your session has expired or you are not logged in.\n\n"
            "Please login to continue.",
            style: TextStyle(fontSize: 16),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC77C2E),
                disabledBackgroundColor: Colors.grey.shade400,
                disabledForegroundColor: Colors.white70,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                if (!mounted) return;
                context.go('/login'); // same as FavoriteHelper
              },
              child: const Text(
                "Login",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showSomethingWentWrongDialog() async {
    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xfffdfaf4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.error_outline, color: Color(0xFFC77C2E), size: 30),
              SizedBox(width: 10),
              Text(
                "Something went wrong",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: const Text(
            "We couldn't complete your request.\n\n"
            "Please try again later.",
            style: TextStyle(fontSize: 16),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC77C2E),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text(
                "OK",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  bool _isUnauthorizedError(Object error) {
    final message = error.toString().toLowerCase();

    return message.contains('401') ||
        message.contains('unauthorized') ||
        message.contains('http 401');
  }

  Future<void> _handleApiError(Object error) async {
    debugPrint('API Error: $error');

    if (!mounted) return;

    if (_isUnauthorizedError(error)) {
      FavoriteHelper.showLoginRequiredDialog(context);
    }
  }

  Future<void> loadProduct(int productId) async {
    try {
      debugPrint('Loading product ID: $productId');

      final SellProductModel? product = await productService
          .getSellProductByCode(productId);

      if (!mounted) return;

      if (product == null) {
        debugPrint('Product not found for product ID: $productId');
        return;
      }

      debugPrint('Product found: ${product.productCode}');

      String formatMoney(double value) {
        if (value == value.roundToDouble()) {
          return NumberFormat('#,##0').format(value);
        }
        return NumberFormat('#,##0.##').format(value);
      }

      // Save BOTH values.
      _productId = product.productId;
      _productCode = product.productCode;

      titleController.text = product.title;
      descriptionController.text = product.description;
      // Status → Active checkbox
      final status = (product.status ?? '').toString().trim().toLowerCase();
      isActive = status == 'active';
      conditionController.text = product.condition;
      final topPrice = parsePrice(product.price) ?? 0;
      priceController.text = formatMoney(topPrice);

      final topDiscount = parsePrice(product.discountPrice);
      if (topDiscount != null && topDiscount > 0) {
        discountPriceController.text = formatMoney(topDiscount);
        enableDiscountPrice = true;
      } else {
        discountPriceController.clear();
        enableDiscountPrice = false;
      }
      skuController.text = product.sku;
      qtyController.text = product.quantity.toString();
      _productBusinessContactGroupId = product.businessContactGroupId;
      debugPrint(
        'Parsed product business contact group ID: '
        '$_productBusinessContactGroupId',
      );
      locationController.text = product.location;
      phoneController.text = product.phoneNumber;
      messengerController.text = product.messengerLink;
      telegramController.text = product.telegram;
      viberController.text = product.viber;

      final loadedVariants = List<ProductVariant>.from(product.variants);

      if (loadedVariants.length == 1) {
        final v = loadedVariants.first;

        // Price
        // final priceVal = v.price;
        priceController.text = formatMoney(v.price);

        // Discount price
        if (v.discountPrice != null && v.discountPrice! > 0) {
          discountPriceController.text = formatMoney(v.discountPrice!);
          enableDiscountPrice = true;
        } else {
          discountPriceController.clear();
          enableDiscountPrice = false;
        }

        // SKU = variantName
        skuController.text = v.variantName;

        // Quantity
        qtyController.text = v.quantity.toStringAsFixed(0);
      } else {
        final topPrice = parsePrice(product.price) ?? 0;
        // Multiple variants (or none) → use top-level product fields
        priceController.text = formatMoney(topPrice);

        final topDiscount = parsePrice(product.discountPrice);
        if (topDiscount != null && topDiscount > 0) {
          discountPriceController.text = formatMoney(topDiscount);
          enableDiscountPrice = true;
        } else {
          discountPriceController.clear();
          enableDiscountPrice = false;
        }

        skuController.text = product.sku;
        qtyController.text = product.quantity.toString();
      }

      final loaded = List<ProductImageSlot>.generate(
        10,
        (i) => ProductImageSlot(sortOrder: i + 1),
      );

      for (int i = 0; i < product.images.length && i < 10; i++) {
        final img = product.images[i];
        loaded[i] = ProductImageSlot(
          id: img.id,
          imageUrl: img.imageUrl,
          sortOrder: img.sortOrder > 0 ? img.sortOrder : (i + 1),
        );
      }

      if (categories.isEmpty) {
        try {
          final result = await productService.getCategories();
          if (mounted) setState(() => categories = result);
        } catch (e) {
          debugPrint('loadCategories during loadProduct: $e');
        }
      }

      final loadedIds = List<int>.from(product.categoryIds);
      final topLevelIdSet = categories.map((c) => c.categoryId).toSet();
      final parentIds = loadedIds
          .where((id) => topLevelIdSet.contains(id))
          .toList();
      final subIds = loadedIds
          .where((id) => !topLevelIdSet.contains(id))
          .toSet();

      setState(() {
        selectedCategoryIds = parentIds.isNotEmpty ? parentIds : loadedIds;
        selectedSubcategoryIds = subIds;
        expandedSubcategoryIds = Set<int>.from(subIds);
        subcategoriesByParentId = {};
        imageSlots = loaded;
        variants = loadedVariants.length == 1
            ? <ProductVariant>[]
            : loadedVariants;

        telegramVisible = product.telegram.trim().isNotEmpty;
        viberVisible = product.viber.trim().isNotEmpty;
        isActive = status == 'active';
      });

      for (final catId in List<int>.from(selectedCategoryIds)) {
        if (topLevelIdSet.contains(catId) || parentIds.isEmpty) {
          await _loadSubcategoriesForCategory(catId);
        }
      }

      _selectProductBusinessContactGroup();

      debugPrint('Product ID: $_productId');
      debugPrint('Product Code: $_productCode');
      debugPrint('Selected category IDs: $selectedCategoryIds');
      debugPrint('Loaded variants (UI): ${variants.length}');
    } catch (e) {
      debugPrint('Load product error: $e');
      await _handleApiError(e);
    }
  }

  Future<void> loadCategories() async {
    try {
      final result = await productService.getCategories();

      setState(() {
        categories = result;
      });
    } catch (e) {
      debugPrint(e.toString());
      await _handleApiError(e);
    }
  }

  Set<int> _collectNodeIds(List<CategoryNode> nodes) {
    final ids = <int>{};
    for (final node in nodes) {
      for (final n in node.flatten()) {
        ids.add(n.id);
      }
    }
    return ids;
  }

  void _clearSubcategoriesForParent(int parentId) {
    final tree = subcategoriesByParentId[parentId];
    if (tree != null) {
      final ids = _collectNodeIds(tree);
      selectedSubcategoryIds.removeWhere(ids.contains);
      expandedSubcategoryIds.removeWhere(ids.contains);
    }
    subcategoriesByParentId.remove(parentId);
  }

  Future<void> _loadSubcategoriesForCategory(int categoryId) async {
    if (subcategoriesByParentId.containsKey(categoryId)) return;

    setState(() => isLoadingSubcategories = true);

    try {
      final nodes = await productService.getSubcategoriesByCategoryId(
        categoryId,
      );
      if (!mounted) return;

      if (!selectedCategoryIds.contains(categoryId)) {
        setState(() => isLoadingSubcategories = false);
        return;
      }

      setState(() {
        subcategoriesByParentId[categoryId] = nodes;
        isLoadingSubcategories = false;

        // Restore any pre-selected ids that appear in this tree (edit mode)
        final treeIds = _collectNodeIds(nodes);
        for (final id in List<int>.from(selectedCategoryIds)) {
          if (treeIds.contains(id)) {
            selectedSubcategoryIds.add(id);
          }
        }
        for (final id in List<int>.from(selectedSubcategoryIds)) {
          if (treeIds.contains(id)) {
            // Expand ancestors path is handled by checkbox parent selection
            expandedSubcategoryIds.add(id);
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoadingSubcategories = false);
      debugPrint('Load subcategories error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load subcategories: $e')),
      );
    }
  }

  Widget _buildCategoryHeader({
    required String title,
    required bool isExpanded,
    required VoidCallback onToggle,
  }) {
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
              size: 24,
              color: Colors.grey.shade700,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandableSubcategorySection(Category mainCat) {
    final parentId = mainCat.categoryId;
    Set<int> expandedMainCategoryIds = {};
    final isExpanded = expandedMainCategoryIds.contains(parentId);
    final tree = subcategoriesByParentId[parentId] ?? [];

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + arrow top-right
          _buildCategoryHeader(
            title: mainCat.categoryName,
            isExpanded: isExpanded,
            onToggle: () {
              setState(() {
                if (isExpanded) {
                  expandedMainCategoryIds.remove(parentId);
                } else {
                  expandedMainCategoryIds.add(parentId);
                  // load children if needed
                  _loadSubcategoriesForCategory(parentId);
                }
              });
            },
          ),

          // Tree body (only when expanded)
          if (isExpanded) ...[
            const Divider(height: 1),
            if (isLoadingSubcategories && tree.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (tree.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'No subcategories',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 8, bottom: 8),
                child: Column(
                  children: tree
                      .map((node) => _buildCategoryNode(node, depth: 0))
                      .toList(),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryNode(CategoryNode node, {required int depth}) {
    final isChecked = selectedSubcategoryIds.contains(node.id);
    final hasChildren = node.subcategories.isNotEmpty;
    final isNodeExpanded = expandedSubcategoryIds.contains(node.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: depth * 16.0),
          child: Row(
            children: [
              Checkbox(
                value: isChecked,
                onChanged: (v) async {
                  if (v == true) {
                    // Already selected → ignore
                    if (selectedSubcategoryIds.contains(node.id)) return;

                    // Max 3 total (main + sub)
                    if (_totalSelectedCategoryCount >= 3) {
                      await _showMaxCategoryDialog();
                      return;
                    }

                    setState(() {
                      selectedSubcategoryIds.add(node.id);
                    });
                  } else {
                    setState(() {
                      selectedSubcategoryIds.remove(node.id);
                      // optional: also clear descendants
                      for (final n in node.flatten()) {
                        selectedSubcategoryIds.remove(n.id);
                      }
                    });
                  }
                },
              ),
              Expanded(child: Text(node.name)),
              if (hasChildren)
                IconButton(
                  icon: Icon(
                    isNodeExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 20,
                  ),
                  onPressed: () {
                    setState(() {
                      if (isNodeExpanded) {
                        expandedSubcategoryIds.remove(node.id);
                      } else {
                        expandedSubcategoryIds.add(node.id);
                      }
                    });
                  },
                ),
            ],
          ),
        ),
        if (hasChildren && isNodeExpanded)
          ...node.subcategories.map(
            (c) => _buildCategoryNode(c, depth: depth + 1),
          ),
      ],
    );
  }

  Widget _buildSelectedSubcategoryTags() {
    if (selectedSubcategoryIds.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: selectedSubcategoryIds.map((id) {
            final name = _subcategoryNameById(id);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InputChip(
                label: Text(name, style: const TextStyle(fontSize: 13)),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => _removeSubcategory(id),
                backgroundColor: const Color(0xFFFFF2E8),
                side: BorderSide(color: Colors.orange.shade200),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Future<void> _toggleMainCategory(Category category) async {
    final id = category.categoryId;
    final isSelected = selectedCategoryIds.contains(id);

    if (isSelected) {
      setState(() {
        categoryError = null;
        selectedCategoryIds.remove(id);
        _clearSubcategoriesForParent(id);
      });
      return;
    }

    setState(() {
      categoryError = null;
      selectedCategoryIds.add(id);
      expandedSubcategoryIds.add(id);
    });

    await _loadSubcategoriesForCategory(id);
  }

  List<int> get _categoryIdsForSubmit {
    return <int>{...selectedCategoryIds, ...selectedSubcategoryIds}.toList();
  }

  void _toggleSubcategoryNode(CategoryNode node, bool checked) {
    if (checked) {
      if (selectedSubcategoryIds.contains(node.id)) return;
      if (_totalSelectedCategoryCount >= 3) {
        _showMaxCategoryDialog();
        return;
      }
    }

    setState(() {
      if (checked) {
        selectedSubcategoryIds.add(node.id);
        if (node.hasChildren) {
          expandedSubcategoryIds.add(node.id);
        }
      } else {
        selectedSubcategoryIds.remove(node.id);
        for (final n in node.flatten()) {
          selectedSubcategoryIds.remove(n.id);
          expandedSubcategoryIds.remove(n.id);
        }
      }
    });
  }

  Widget _buildSubcategoryCheckboxNode(CategoryNode node, {int depth = 0}) {
    final isChecked = selectedSubcategoryIds.contains(node.id);
    final showChildren =
        node.hasChildren &&
        (isChecked || expandedSubcategoryIds.contains(node.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: depth * 16.0),
          child: Row(
            children: [
              Checkbox(
                value: isChecked,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: const VisualDensity(
                  horizontal: -4,
                  vertical: -4,
                ),
                activeColor: const Color(0xFF2F6B2F),
                onChanged: (value) {
                  _toggleSubcategoryNode(node, value == true);
                },
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    _toggleSubcategoryNode(node, !isChecked);
                  },
                  child: Text(
                    node.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isChecked ? FontWeight.w700 : FontWeight.w500,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showChildren)
          for (final child in node.subcategories)
            _buildSubcategoryCheckboxNode(child, depth: depth + 1),
      ],
    );
  }

  Widget _buildSubcategorySection() {
    if (selectedCategoryIds.isEmpty) {
      return const SizedBox.shrink();
    }

    final parentNames = <int, String>{
      for (final c in categories) c.categoryId: c.categoryName,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            const Text(
              "Subcategories",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
            if (isLoadingSubcategories) ...[
              const SizedBox(width: 12),
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          "Check a subcategory to select it. Checking an item with children shows the next level.",
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        for (final parentId in selectedCategoryIds) ...[
          Builder(
            builder: (context) {
              final tree = subcategoriesByParentId[parentId];
              final name = parentNames[parentId] ?? 'Category $parentId';

              if (tree == null) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    isLoadingSubcategories
                        ? 'Loading subcategories for $name…'
                        : 'No subcategories loaded for $name',
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                );
              }

              if (tree.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'No subcategories for $name',
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                );
              }

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7EDD9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFB7DDBA)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2F6B2F),
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final node in tree)
                      _buildSubcategoryCheckboxNode(node),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Future<void> loadBuyerContactMethods() async {
    try {
      setState(() => isLoadingBuyerMethods = true);

      final authService = Provider.of<AuthService>(context, listen: false);

      final methods = await productService.getBuyerContactMethods(
        authService: authService,
      );

      if (!mounted) return;

      setState(() {
        buyerContactMethods = methods;
        isLoadingBuyerMethods = false;
      });
      _selectProductBusinessContactGroup();
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoadingBuyerMethods = false);

      if (_isUnauthorizedError(e)) {
        FavoriteHelper.showSessionExpiredDialog(context);
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load buyer contact methods: $e')),
      );
    }
  }

  Future<void> onBuyerContactMethodSelected(BuyerContactMethod? method) async {
    if (method == null) return;

    // Group 0 is a valid dropdown option, but its detail endpoint
    if (method.methodId == 0) {
      setState(() {
        selectedBusinessContactGroupId = 0;
        selectedBuyerContactMethod = method;
        isNewBuyerMethod = false;
        isLoadingBuyerDetail = false;
      });
      return;
    }

    setState(() {
      selectedBusinessContactGroupId = method.methodId;
      selectedBuyerContactMethod = method;
      isNewBuyerMethod = false;
      isLoadingBuyerDetail = true;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);

      final detail = await productService.getBuyerContactDetail(
        authService: authService,
        groupId: method.methodId,
      );

      if (!mounted) return;

      // Do not apply an old response if the user selected another group.
      if (selectedBusinessContactGroupId != method.methodId) {
        return;
      }

      setState(() {
        phoneController.text = detail.phoneNumber;
        telegramController.text = detail.telegram;
        viberController.text = detail.viber;
        messengerController.text = detail.messenger;

        telegramVisible = detail.telegram.isNotEmpty;
        viberVisible = detail.viber.isNotEmpty;

        isLoadingBuyerDetail = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoadingBuyerDetail = false;
      });

      if (_isUnauthorizedError(e)) {
        FavoriteHelper.showSessionExpiredDialog(context);
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load buyer contact: $e')),
      );
    }
  }

  Widget _imageBox(int index) {
    final slot = imageSlots[index];

    final Widget content;
    if (slot.bytes != null) {
      content = Image.memory(slot.bytes!, fit: BoxFit.cover);
    } else if (slot.imageUrl != null && slot.imageUrl!.isNotEmpty) {
      content = Image.network(
        slot.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image, color: Colors.grey),
      );
    } else {
      content = const Center(child: Icon(Icons.image, color: Colors.grey));
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(6),
      ),
      child: slot.isEmpty
          ? content
          : Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: content,
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: InkWell(
                    onTap: () => _removeImage(index),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  void _removeImage(int index) {
    setState(() {
      imageSlots[index] = ProductImageSlot(sortOrder: index + 1);
    });
  }

  void _onNewBuyerMethodChanged(bool newValue) {
    setState(() {
      isNewBuyerMethod = newValue;

      if (newValue) {
        // The new-contact option uses group ID 0.
        selectedBusinessContactGroupId = 0;
        selectedBuyerContactMethod = null;

        phoneController.clear();
        telegramController.clear();
        viberController.clear();
        messengerController.clear();

        telegramVisible = false;
        viberVisible = false;
        isLoadingBuyerDetail = false;
      }
    });
  }

  Future<void> pickImageFromButton() async {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text("Take Photo"),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text("Choose from Gallery"),
                onTap: () async {
                  Navigator.pop(context);

                  final pickedImages = await picker.pickMultiImage();

                  for (final image in pickedImages) {
                    await _addImage(image);
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addImage(XFile image) async {
    final bytes = await image.readAsBytes();

    setState(() {
      final emptyIndex = imageSlots.indexWhere((s) => s.isEmpty);
      if (emptyIndex == -1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Maximum number of photos reached')),
        );
        return;
      }
      imageSlots[emptyIndex] = ProductImageSlot(
        bytes: bytes,
        sortOrder: emptyIndex + 1,
      );
    });
  }

  void syncPhoneToField({
    required bool enabled,
    required TextEditingController targetController,
  }) {
    if (enabled) {
      targetController.text = phoneController.text;
    }
  }

  Widget _contactField({
    required IconData icon,
    required String hint,
    required TextEditingController controller,
    required bool sameAsPhone,
    required ValueChanged<bool?> onChanged,
  }) {
    return Row(
      children: [
        /// ICON (outside input)
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.black87),
        ),

        const SizedBox(width: 10),

        /// INPUT
        Expanded(
          child: TextField(controller: controller, decoration: _input(hint)),
        ),

        const SizedBox(width: 10),

        /// CHECKBOX + TEXT (RIGHT SIDE)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(value: sameAsPhone, onChanged: onChanged),
            const Text("Same as Ph"),
          ],
        ),
      ],
    );
  }

  bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 800;

  bool isSmallPhotoLayout(BuildContext context) =>
      MediaQuery.of(context).size.width < 650;
  Future<void> showAddVariantDialog({int? editIndex}) async {
    final ProductVariant? result = await showDialog<ProductVariant>(
      context: context,
      builder: (context) {
        final existingVariant = editIndex != null ? variants[editIndex] : null;

        return _VariantDialog(
          existingVariant: existingVariant,
          isEdit: editIndex != null,
        );
      },
    );

    // User pressed Cancel or closed the dialog.
    if (result == null) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      if (editIndex == null) {
        // Add new variant
        variants.add(result);
      } else {
        // Update existing variant
        variants[editIndex] = result;
      }
    });
  }

  Widget buildVariantTable() {
    if (variants.isEmpty) {
      return const SizedBox.shrink();
    }

    const double rowHeight = 56;
    const double headingHeight = 56;
    const int maxVisibleRows = 3;

    final double tableHeight =
        headingHeight +
        (variants.length > maxVisibleRows
            ? rowHeight * maxVisibleRows
            : rowHeight * variants.length);

    return SizedBox(
      height: tableHeight,
      child: Scrollbar(
        thumbVisibility: variants.length > maxVisibleRows,
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: headingHeight,
              dataRowMinHeight: rowHeight,
              dataRowMaxHeight: rowHeight,
              columnSpacing: 20,

              // Table + cell borders
              border: TableBorder.all(color: Colors.grey.shade400, width: 1),

              columns: const [
                // VARIANT HEADER
                DataColumn(
                  label: SizedBox(
                    width: 160,
                    child: Center(child: Text("Variant")),
                  ),
                ),

                // QUANTITY HEADER
                DataColumn(
                  label: SizedBox(
                    width: 90,
                    child: Center(child: Text("Quantity")),
                  ),
                ),

                // PRICE HEADER
                DataColumn(
                  numeric: true,
                  label: SizedBox(
                    width: 110,
                    child: Center(child: Text("Price")),
                  ),
                ),

                // DISCOUNT PRICE HEADER
                DataColumn(
                  numeric: true,
                  label: SizedBox(
                    width: 130,
                    child: Center(child: Text("Discount Price")),
                  ),
                ),

                // ACTION HEADER
                DataColumn(
                  label: SizedBox(
                    width: 100,
                    child: Center(
                      child: Text(
                        'Action',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ],

              rows: List.generate(variants.length, (index) {
                final item = variants[index];

                return DataRow(
                  cells: [
                    // Variant
                    DataCell(
                      SizedBox(
                        width: 180,
                        child: Text(
                          item.variantName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),

                    // Quantity
                    DataCell(
                      SizedBox(
                        width: 100,
                        child: Text(item.quantity.toStringAsFixed(0)),
                      ),
                    ),

                    // Price - RIGHT ALIGN
                    DataCell(
                      SizedBox(
                        width: 120,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            item.price == null
                                ? "-"
                                : NumberFormat('#,##0').format(item.price),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ),
                    ),

                    DataCell(
                      SizedBox(
                        width: 120,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            item.discountPrice == null
                                ? "-"
                                : NumberFormat(
                                    '#,##0',
                                  ).format(item.discountPrice),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ),
                    ),

                    // Action
                    DataCell(
                      SizedBox(
                        width: 100,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit, size: 20),
                                tooltip: 'Edit',
                                onPressed: () {
                                  showAddVariantDialog(editIndex: index);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, size: 20),
                                tooltip: 'Delete',
                                onPressed: () {
                                  setState(() {
                                    variants.removeAt(index);
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xfffdfaf4), Color(0xfff7edd9)],
          ),
        ),
        child: Column(
          children: [
            const CommonHeader(),

            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: Container(
                    width: 1500,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        /// TITLE
                        Center(
                          child: Column(
                            children: [
                              Text(
                                widget.productId != null
                                    ? "Edit Your Listing"
                                    : "Create Your Listing",
                                style: const TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF3C6E2A),
                                ),
                              ),

                              const SizedBox(height: 5),

                              const Text(
                                "Start Selling in Yangon",
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 5),

                        /// MAIN LAYOUT
                        isMobile(context)
                            ? Column(
                                children: [
                                  _leftSection(),
                                  const SizedBox(height: 20),
                                  _rightSection(),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 5, child: _leftSection()),
                                  const SizedBox(width: 120),
                                  Expanded(flex: 5, child: _rightSection()),
                                ],
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            if (!isMobile(context)) const CommonFooter(),
          ],
        ),
      ),
      bottomNavigationBar: isMobile(context)
          ? CommonBottomBar(currentIndex: 2)
          : null,
    );
  }

  // LEFT SIDE
  Widget _leftSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: "Product Photos ",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: Colors.black,
                ),
              ),
              TextSpan(
                text: "(Up to 10 Photos)",
                style: TextStyle(
                  fontSize: 18, // Smaller
                  fontWeight: FontWeight.w400,
                  color: Colors.black, // Different color
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 5),

        isSmallPhotoLayout(context)
            ? Column(
                children: [
                  SizedBox(
                    height: 160,
                    child: Column(
                      children: [
                        Expanded(
                          child: Row(
                            children: List.generate(
                              5,
                              (index) => Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: _imageBox(index),
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        Expanded(
                          child: Row(
                            children: List.generate(
                              5,
                              (index) => Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: _imageBox(index + 5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 10),

                  SizedBox(
                    width: double.infinity,
                    height: 70,
                    child: GestureDetector(
                      onTap: pickImageFromButton,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7D1A8),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.camera_alt,
                              size: 30,
                              color: Colors.brown,
                            ),
                            SizedBox(width: 10),
                            Text(
                              "Add Photos",
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 8,
                      child: Column(
                        children: [
                          Expanded(
                            child: Row(
                              children: List.generate(
                                5,
                                (index) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _imageBox(index),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),

                          Expanded(
                            child: Row(
                              children: List.generate(
                                5,
                                (index) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _imageBox(index + 5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 160,
                        child: DottedBorder(
                          color: Colors.brown,
                          strokeWidth: 2,
                          borderType: BorderType.RRect,
                          radius: const Radius.circular(8),
                          dashPattern: const [6, 4],
                          child: GestureDetector(
                            onTap: pickImageFromButton,
                            child: Container(
                              width: double.infinity,
                              height: double.infinity,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7D1A8),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.camera_alt,
                                    size: 32,
                                    color: Colors.brown,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    "Add Photos",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

        const SizedBox(height: 15),

        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.folder_open, color: Colors.amber.shade700, size: 22),
              const SizedBox(width: 8),
              const Text(
                "Upload from Gallery",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),

        const SizedBox(height: 5),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: "Item Title",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  TextSpan(
                    text: " (e.g., Silk Longyi or Teak Bowl)",
                    style: TextStyle(
                      fontSize: 18, // Smaller
                      fontWeight: FontWeight.w400,
                      color: Colors.black, // Different color
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 5),

            TextField(
              controller: titleController,
              maxLength: 200,
              onChanged: (value) {
                if (value.trim().isNotEmpty && titleError != null) {
                  setState(() {
                    titleError = null;
                  });
                }
              },
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
              decoration: _input(
                "ပစ္စည်းအမည် (ဥပမာ - ပိုးလုံချည် သို့မဟုတ် ကျွန်းပန်းကန်)",
                errorText: titleError,
              ),
            ),

            const Text(
              "Product Description",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 6),

            TextField(
              controller: descriptionController,
              maxLines: 5,
              onChanged: (value) {
                if (value.trim().isNotEmpty && descriptionError != null) {
                  setState(() {
                    descriptionError = null;
                  });
                }
              },
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
              decoration: _input(
                "Describe your item. (Material, Condition, Size, etc.)\n"
                "သင့်ပစ္စည်းအကြောင်းဖော်ပြပါ။ (ပစ္စည်း၊ အခြေအနေ၊ အရွယ်အစား စသည်)",
                errorText: descriptionError,
              ),
            ),

            const SizedBox(height: 10),

            /// CONDITION
            const Text(
              "Condition",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 6),

            TextField(
              controller: conditionController,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
              decoration: _input("Enter condition (e.g., New, Used, Like New)"),
            ),
          ],
        ),

        const SizedBox(height: 10),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: "Myanmar Crafts & Daily Goods",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  TextSpan(
                    text: " (Suggected Categories)",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w400,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            _buildSelectedSubcategoryTags(),
            const SizedBox(height: 5),

            // Main category horizontal list
            SizedBox(
              height: 110,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ListView.builder(
                    controller: _categoryScrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 35),
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      final isSelected = selectedCategoryIds.contains(
                        category.categoryId,
                      );

                      return GestureDetector(
                        onTap: () => _toggleMainCategory(category),
                        child: Container(
                          width: 85,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color.fromARGB(255, 82, 149, 79)
                                : const Color.fromARGB(255, 186, 238, 182),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? const Color(0xFF2F6B2F)
                                  : const Color(0xFFB7DDBA),
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                flex: 6,
                                child: Padding(
                                  padding: const EdgeInsets.all(5),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Image.network(
                                      category.photoPath,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.image, size: 30),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 4,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    child: Text(
                                      category.categoryName,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected
                                            ? Colors.white
                                            : Colors.black,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  Positioned(
                    left: 0,
                    child: _categoryArrowButton(
                      icon: Icons.arrow_back_ios_new,
                      onTap: () => _scrollCategories(false),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    child: _categoryArrowButton(
                      icon: Icons.arrow_forward_ios,
                      onTap: () => _scrollCategories(true),
                    ),
                  ),
                ],
              ),
            ),

            // ========== Subcategory list + arrow top-right ==========
            // ========== One subcategory block per selected main category ==========
            if (selectedCategoryIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...selectedCategoryIds.map((parentId) {
                final matches = categories.where(
                  (c) => c.categoryId == parentId,
                );
                if (matches.isEmpty) return const SizedBox.shrink();
                return _buildPerMainCategorySubSection(matches.first);
              }),
            ],
          ],
        ),

        if (categoryError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 8),
            child: Text(
              categoryError!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),

        // // Nested subcategories (checkbox) for each selected main category
        // _buildSubcategorySection(),
        const SizedBox(height: 5),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),

            /// LOCATION
            const Text(
              "Location",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 6),

            TextField(
              controller: locationController,
              maxLength: 200,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
              decoration: _input(
                "Enter your location (e.g., Yangon, Mandalay)",
              ),
            ),

            const SizedBox(height: 4),

            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: const Offset(-8, 0),
                  child: Checkbox(
                    value: isActive,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: const VisualDensity(
                      horizontal: -2,
                      vertical: -4,
                    ),
                    onChanged: (value) {
                      setState(() {
                        isActive = value ?? false;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 0),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      isActive = !isActive;
                    });
                  },
                  child: const Text(
                    "Active",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPerMainCategorySubSection(Category mainCat) {
    final parentId = mainCat.categoryId;
    final isExpanded = expandedSubcategoryIds.contains(parentId);
    final tree = subcategoriesByParentId[parentId] ?? [];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  expandedSubcategoryIds.remove(parentId);
                } else {
                  expandedSubcategoryIds.add(parentId);
                  _loadSubcategoriesForCategory(parentId);
                }
              });
            },
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      mainCat.categoryName, // separate title per main category
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 24,
                    color: Colors.grey.shade700,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: isLoadingSubcategories && tree.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : tree.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'No subcategories',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : Column(
                      children: tree
                          .map((node) => _buildCategoryNode(node, depth: 0))
                          .toList(),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubcategoryTreeList() {
    final nodes = <CategoryNode>[];
    for (final parentId in selectedCategoryIds) {
      nodes.addAll(subcategoriesByParentId[parentId] ?? []);
    }

    if (nodes.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('No subcategories', style: TextStyle(color: Colors.grey)),
      );
    }

    return Column(
      children: nodes
          .map((node) => _buildCategoryNode(node, depth: 0))
          .toList(),
    );
  }

  Widget _categoryArrowButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 16, color: Colors.black87),
        ),
      ),
    );
  }

  /// RIGHT SIDE
  Widget _rightSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // PRICE + DISCOUNT PRICE
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // PRICE
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Price",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),

                  const SizedBox(height: 6),

                  TextFormField(
                    // changed to TextFormField for consistency
                    controller: priceController,
                    textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    decoration: InputDecoration(
                      labelText: "Price", // ← left-aligned label (like variant)
                      suffixText: "Ks",
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      errorText: priceError,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 15),

            // DISCOUNT PRICE
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Discount Price",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),

                  const SizedBox(height: 6),

                  TextFormField(
                    controller: discountPriceController,
                    enabled: enableDiscountPrice,
                    textAlign: TextAlign.right,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    inputFormatters: [ThousandsSeparatorInputFormatter()],
                    decoration: InputDecoration(
                      labelText: "Discount Price",
                      errorText: discountPriceError,
                      suffixText: "Ks",
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  Row(
                    children: [
                      Checkbox(
                        value: enableDiscountPrice == true,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (value) {
                          setState(() {
                            enableDiscountPrice = value == true;

                            if (!enableDiscountPrice) {
                              discountPriceController.clear();
                            }
                          });
                        },
                      ),

                      const Text(
                        "Discount Item",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),
        const Text(
          "SKU",
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),

        const SizedBox(height: 6),

        TextField(
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
          controller: skuController,
          enabled: variants.isEmpty,
          decoration: _input("SKU (Optional)", errorText: skuError),
        ),

        const SizedBox(height: 10),

        const Text(
          "Inventory (Stock)",
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),

        Row(
          children: [
            Expanded(
              child: TextField(
                controller: qtyController,
                enabled: variants.isEmpty,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (value) {
                  if (value.trim().isNotEmpty && qtyError != null) {
                    setState(() {
                      qtyError = null;
                    });
                  }
                },
                decoration: _input(
                  variants.isNotEmpty ? "Qty is managed by variants" : "Qty",
                  errorText: qtyError,
                ),
              ),
            ),

            const SizedBox(width: 10),

            IconButton(
              onPressed: variants.isEmpty
                  ? () {
                      int qty = int.tryParse(qtyController.text) ?? 0;

                      if (qty > 0) {
                        qty--;
                        qtyController.text = qty.toString();
                      }
                    }
                  : null,
              icon: const Icon(Icons.remove),
            ),

            IconButton(
              onPressed: variants.isEmpty
                  ? () {
                      int qty = int.tryParse(qtyController.text) ?? 0;

                      qty++;
                      qtyController.text = qty.toString();
                    }
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        ),

        const SizedBox(height: 10),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Product Variants",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 10),

            ElevatedButton.icon(
              onPressed: () {
                showAddVariantDialog();
              },
              icon: const Icon(Icons.add),
              label: const Text("Add Variant"),
            ),

            const SizedBox(height: 5),

            buildVariantTable(),
          ],
        ),

        const SizedBox(height: 10),

        const Text(
          "Business Contact",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),

        const SizedBox(height: 6),

        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // BUYER CONTACT METHOD DROPDOWN
            Expanded(
              child: DropdownButtonFormField<int>(
                value:
                    buyerContactMethods.any(
                      (method) =>
                          method.methodId == selectedBusinessContactGroupId,
                    )
                    ? selectedBusinessContactGroupId
                    : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Business Contact',
                  labelStyle: const TextStyle(fontSize: 14, color: Colors.grey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.grey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Colors.grey),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                ),
                style: const TextStyle(fontSize: 14, color: Colors.black87),
                hint: const Text(
                  'Select Business Contact',
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),

                items: buyerContactMethods.map((method) {
                  return DropdownMenuItem<int>(
                    value: method.methodId,
                    child: Text(method.methodName),
                  );
                }).toList(),
                onChanged: isLoadingBuyerMethods
                    ? null
                    : (groupId) {
                        if (groupId == null) return;

                        final method = buyerContactMethods.firstWhere(
                          (item) => item.methodId == groupId,
                        );

                        if (groupId == 0) {
                          setState(() {
                            selectedBusinessContactGroupId = 0;
                            selectedBuyerContactMethod = method;
                            isNewBuyerMethod = false;
                            isLoadingBuyerDetail = false;
                          });

                          // Do not request contact details for group 0.
                          return;
                        }

                        onBuyerContactMethodSelected(method);
                      },
              ),
            ),

            const SizedBox(width: 15),

            // NEW BUYER METHOD
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: isNewBuyerMethod,
                  onChanged: (value) =>
                      _onNewBuyerMethodChanged(value ?? false),
                ),
                GestureDetector(
                  onTap: () => _onNewBuyerMethodChanged(!isNewBuyerMethod),
                  child: const Text(
                    "New Contact Method",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 10),

        const Text(
          "Phone Number",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: phoneController,
          enabled: !_contactsReadOnly,
          keyboardType: TextInputType.phone,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (value) {
            if (value.trim().isNotEmpty && phoneError != null) {
              setState(() => phoneError = null);
            }
          },
          decoration: _input("Phone Number", errorText: phoneError),
        ),

        const SizedBox(height: 10),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Telegram",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 6),

            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const FaIcon(
                    FontAwesomeIcons.telegram,
                    color: Color(0xFF229ED9),
                    size: 22,
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: TextField(
                    controller: telegramController,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    enabled: !_contactsReadOnly,
                    decoration: _input("Telegram Username"),
                  ),
                ),

                const SizedBox(width: 10),

                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: telegramVisible,
                      onChanged: (value) {
                        setState(() {
                          telegramVisible = value ?? false;

                          if (telegramVisible) {
                            telegramController.text = phoneController.text;
                          }
                        });
                      },
                    ),

                    GestureDetector(
                      onTap: () {
                        setState(() {
                          telegramVisible = !telegramVisible;

                          if (telegramVisible) {
                            telegramController.text = phoneController.text;
                          }
                        });
                      },
                      child: const Text(
                        "Same as Ph",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 6),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Viber",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 6),

            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const FaIcon(
                    FontAwesomeIcons.viber,
                    color: Color(0xFF7360F2),
                    size: 22,
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: TextField(
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    controller: viberController,
                    enabled: !_contactsReadOnly,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _input("Viber Number"),
                  ),
                ),

                const SizedBox(width: 10),

                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: viberVisible,
                      onChanged: (value) {
                        setState(() {
                          viberVisible = value ?? false;

                          if (viberVisible) {
                            viberController.text = phoneController.text;
                          }
                        });
                      },
                    ),

                    GestureDetector(
                      onTap: () {
                        setState(() {
                          viberVisible = !viberVisible;

                          if (viberVisible) {
                            viberController.text = phoneController.text;
                          }
                        });
                      },
                      child: const Text(
                        "Same as Ph",
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 10),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Messenger",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),

            const SizedBox(height: 6),

            Row(
              children: [
                /// ICON
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const FaIcon(
                    FontAwesomeIcons.facebookMessenger,
                    color: Color(0xFF0084FF),
                    size: 22,
                  ),
                ),

                const SizedBox(width: 10),

                /// INPUT ONLY
                Expanded(
                  child: TextField(
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    controller: messengerController,
                    enabled: !_contactsReadOnly,
                    decoration: _input(
                      "Messenger Link",
                      errorText: messengerError,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 55,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC77C2E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
            onPressed: (isSubmitting || !agreedToTerms)
                ? null
                : () async {
                    setState(() {
                      titleError = null;
                      descriptionError = null;
                      priceError = null;
                      skuError = null;
                      qtyError = null;
                      discountPriceError = null;
                      phoneError = null;
                      messengerError = null;
                      categoryError = null;
                    });

                    if (titleController.text.trim().isEmpty) {
                      setState(() {
                        titleError = "Item title is required.";
                      });
                      return;
                    }
                    if (titleController.text.characters.length > 200) {
                      setState(() {
                        titleError = "Maximum 200 characters.";
                      });
                      return;
                    }

                    if (selectedSubcategoryIds.isEmpty) {
                      setState(() {
                        categoryError =
                            "Please select at least one subcategory.";
                      });
                      return;
                    }

                    if (descriptionController.text.trim().isEmpty) {
                      setState(() {
                        descriptionError = "Description is required.";
                      });
                      return;
                    }

                    if (descriptionController.text.characters.length > 500) {
                      setState(() {
                        descriptionError = "Maximum 500 characters.";
                      });
                      return;
                    }

                    // if (priceController.text.trim().isEmpty) {
                    //   setState(() {
                    //     priceError = "Price is required.";
                    //   });
                    //   return;
                    // }

                    // Validate inventory quantity
                    if (variants.isEmpty) {
                      // No variants → normal inventory quantity is required
                      // if (qtyController.text.trim().isEmpty ||
                      //     (int.tryParse(qtyController.text) ?? 0) <= 0) {
                      //   setState(() {
                      //     qtyError = "Quantity is required.";
                      //   });
                      //   return;
                      // }
                    } else {
                      // Variants exist → main inventory quantity is not required.
                      // Validate each variant quantity instead.
                      final hasInvalidVariantQuantity = variants.any(
                        (variant) => variant.quantity <= 0,
                      );

                      if (hasInvalidVariantQuantity) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              "Each variant must have a quantity greater than 0.",
                            ),
                          ),
                        );
                        return;
                      }
                    }

                    if (skuController.text.characters.length > 500) {
                      setState(() {
                        skuError = "Maximum 500 characters.";
                      });
                      return;
                    }

                    if (variants.isEmpty) {
                      final priceErr = priceValidator(priceController.text);
                      if (priceErr != null) {
                        setState(() => priceError = priceErr);
                        return;
                      }

                      if (enableDiscountPrice) {
                        final discountErr = discountPriceValidator(
                          discountPriceController.text,
                          enabled: true,
                        );
                        if (discountErr != null) {
                          setState(() => discountPriceError = discountErr);
                          return;
                        }

                        final mainPrice = parsePrice(priceController.text);
                        final discPrice = parsePrice(
                          discountPriceController.text,
                        );
                        if (mainPrice != null &&
                            discPrice != null &&
                            discPrice >= mainPrice) {
                          setState(() {
                            discountPriceError =
                                'Discount price must be less than price.';
                          });
                          return;
                        }
                      }
                    }
                    // if (locationController.text.trim().isEmpty) {
                    //   ScaffoldMessenger.of(context).showSnackBar(
                    //     const SnackBar(content: Text('Location is required.')),
                    //   );
                    //   return;
                    // }

                    // At least ONE contact method is required.
                    final hasContact =
                        phoneController.text.trim().isNotEmpty ||
                        telegramController.text.trim().isNotEmpty ||
                        viberController.text.trim().isNotEmpty ||
                        messengerController.text.trim().isNotEmpty;

                    if (!hasContact) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please enter at least one contact method '
                            '(Phone, Telegram, Viber, or Messenger).',
                          ),
                        ),
                      );
                      return;
                    }

                    if (messengerController.text.characters.length > 300) {
                      setState(() {
                        messengerError = "Maximum 300 characters.";
                      });
                      return;
                    }
                    // Business contact group + payload

                    final int groupId = isNewBuyerMethod
                        ? 0
                        : (selectedBusinessContactGroupId ?? 0);

                    final List<Map<String, dynamic>> businessContacts = [
                      if (phoneController.text.trim().isNotEmpty)
                        {
                          'type': 'Phone',
                          'value': phoneController.text.trim(),
                          'isPrimary': false,
                          'groupId': groupId,
                        },
                      if (telegramController.text.trim().isNotEmpty)
                        {
                          'type': 'Telegram',
                          'value': telegramController.text.trim(),
                          'isPrimary': true,
                          'groupId': groupId,
                        },
                      if (viberController.text.trim().isNotEmpty)
                        {
                          'type': 'Viber',
                          'value': viberController.text.trim(),
                          'isPrimary': false,
                          'groupId': groupId,
                        },
                      if (messengerController.text.trim().isNotEmpty)
                        {
                          'type': 'Messenger',
                          'value': messengerController.text.trim(),
                          'isPrimary': false,
                          'groupId': groupId,
                        },
                    ];
                    final double? discountPrice =
                        enableDiscountPrice &&
                            discountPriceController.text.trim().isNotEmpty
                        ? double.tryParse(discountPriceController.text.trim())
                        : null;

                    // Clean prices (commas removed)
                    final double? parsedMainPrice = parsePrice(
                      priceController.text,
                    );
                    final double? parsedDiscountPrice =
                        enableDiscountPrice &&
                            discountPriceController.text.trim().isNotEmpty
                        ? parsePrice(discountPriceController.text)
                        : null;

                    List<ProductVariant> variantsToSend =
                        List<ProductVariant>.from(variants);

                    // Always use main-form discount for product-level
                    final double? productLevelDiscount = parsedDiscountPrice;

                    final bool isEdit = widget.productId != null;

                    if (!isEdit) {
                      // CREATE only: add item-level row (SKU, price, discount, stock)
                      final int itemQty =
                          int.tryParse(qtyController.text.trim()) ?? 0;
                      final String itemSku = skuController.text.trim();

                      final itemLevelVariant = ProductVariant(
                        variantId: '',
                        variantName: itemSku,
                        price: parsedMainPrice ?? 0,
                        quantity: itemQty,
                        discountPrice: parsedDiscountPrice,
                      );

                      if (variantsToSend.isEmpty) {
                        variantsToSend = [itemLevelVariant];
                      } else {
                        variantsToSend = [...variantsToSend, itemLevelVariant];
                      }
                    } else {
                      // EDIT: only variants from the table/dialog
                      // If table is empty (single-variant product shown on main form),
                      // build one row from main form so update still has a variant
                      if (variantsToSend.isEmpty) {
                        final int itemQty =
                            int.tryParse(qtyController.text.trim()) ?? 0;
                        final String itemSku = skuController.text.trim();

                        variantsToSend = [
                          ProductVariant(
                            variantId: '',
                            variantName: itemSku,
                            price: parsedMainPrice ?? 0,
                            quantity: itemQty,
                            discountPrice: parsedDiscountPrice,
                          ),
                        ];
                      }
                    }

                    // Existing images the user kept (for UPDATE → pImageList)
                    final List<Map<String, dynamic>> imagesToKeep = [];
                    for (final slot in imageSlots) {
                      if (slot.isExisting) {
                        imagesToKeep.add({
                          'id': slot.id,
                          'productId': _productId,
                          'imageUrl': slot.imageUrl,
                          'sortOrder': slot.sortOrder,
                        });
                      }
                    }

                    final List<Uint8List?> newImageBytes = imageSlots
                        .map((s) => s.isNew ? s.bytes : null)
                        .toList();

                    debugPrint(
                      '========== SELL PAGE IMAGE DEBUG (before update) ==========',
                    );
                    debugPrint('Total slots: ${imageSlots.length}');
                    for (var i = 0; i < imageSlots.length; i++) {
                      final s = imageSlots[i];
                      debugPrint(
                        '  slot[$i] isEmpty=${s.isEmpty} isExisting=${s.isExisting} isNew=${s.isNew} '
                        'id=${s.id} sortOrder=${s.sortOrder} '
                        'url=${s.imageUrl} bytesLen=${s.bytes?.length}',
                      );
                    }
                    debugPrint('imagesToKeep count: ${imagesToKeep.length}');
                    for (var i = 0; i < imagesToKeep.length; i++) {
                      debugPrint('  keep[$i] ${imagesToKeep[i]}');
                    }
                    final newCount = newImageBytes
                        .where((b) => b != null && b.isNotEmpty)
                        .length;
                    debugPrint('newImageBytes non-empty count: $newCount');
                    for (var i = 0; i < newImageBytes.length; i++) {
                      final b = newImageBytes[i];
                      debugPrint(
                        '  bytes[$i] ${b == null ? "null" : "len=${b.length}"}',
                      );
                    }
                    debugPrint(
                      '============================================================',
                    );

                    setState(() {
                      isSubmitting = true;
                    });

                    ProductApiResponse? apiResponse;
                    bool requestSuccess = false;

                    try {
                      final authService = Provider.of<AuthService>(
                        context,
                        listen: false,
                      );

                      final currentUser = authService.currentUser;

                      if (currentUser == null) {
                        setState(() {
                          isSubmitting = false;
                        });

                        FavoriteHelper.showSessionExpiredDialog(context);
                        return;
                      }

                      final currentUserId = currentUser.id;
                      debugPrint('CURRENT USER ID: $currentUserId');
                      if (widget.productId != null) {
                        // UPDATE
                        apiResponse = await productService.updateProduct(
                          authService: authService,
                          productId: _productId!,
                          productCode: _productCode!,
                          userId: currentUserId,
                          productName: titleController.text.trim(),
                          description: descriptionController.text.trim(),
                          location: locationController.text.trim(),
                          price: parsedMainPrice ?? 0,
                          discountPrice: productLevelDiscount,
                          quantity:
                              int.tryParse(qtyController.text.trim()) ?? 0,
                          condition: conditionController.text.trim(),
                          status: isActive ? 'Active' : 'Inactive',
                          businessContactGroupId: groupId,
                          categoryIds: _categoryIdsForSubmit,
                          variants: variantsToSend, // ← uses synthetic list
                          images: imagesToKeep, // existing images still kept
                          imageBytes: newImageBytes,
                          businessContacts: businessContacts,
                        );

                        requestSuccess = apiResponse.success;
                        await loadBuyerContactMethods();
                      } else {
                        // CREATE
                        apiResponse = await productService.createProduct(
                          authService: authService,
                          productCode: '',
                          userId: currentUserId,

                          productName: titleController.text.trim(),
                          description: descriptionController.text.trim(),
                          location: locationController.text.trim(),
                          price: (parsedMainPrice ?? 0).toString(),
                          discountPrice: productLevelDiscount != null
                              ? productLevelDiscount.toString()
                              : null,
                          quantity:
                              int.tryParse(qtyController.text.trim()) ?? 0,
                          condition: conditionController.text.trim(),
                          status: isActive ? 'active' : 'inactive',
                          businessContactGroupId: groupId,
                          categoryIds: _categoryIdsForSubmit,
                          variants: variantsToSend, // ← uses synthetic list
                          images: [],
                          imageBytes: newImageBytes,
                          businessContacts: businessContacts,
                        );

                        requestSuccess = apiResponse?.success == true;
                      }
                    } catch (e) {
                      debugPrint("Submit error: $e");

                      requestSuccess = false;

                      // HTTP 401 Unauthorized
                      if (_isUnauthorizedError(e)) {
                        if (!mounted) return;

                        setState(() {
                          isSubmitting = false;
                        });

                        FavoriteHelper.showLoginRequiredDialog(context);
                        return;
                      }

                      // Keep the real error only in debug output.
                      debugPrint("Backend/API error: $e");

                      apiResponse = ProductApiResponse(
                        success: false,
                        message: 'Something went wrong',
                      );
                    }
                    if (!mounted) return;

                    setState(() {
                      isSubmitting = false;
                    });

                    if (apiResponse?.success == true) {
                      await showDialog(
                        context: context,
                        barrierDismissible: false,
                        builder: (context) => AlertDialog(
                          title: const Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: Colors.green,
                                size: 30,
                              ),
                              SizedBox(width: 10),
                              Text("Success"),
                            ],
                          ),
                          content: Text(
                            widget.productId != null
                                ? "Product updated successfully."
                                : "Product created successfully.",
                          ),
                          actions: [
                            ElevatedButton(
                              onPressed: () {
                                Navigator.pop(context);
                              },
                              child: const Text("OK"),
                            ),
                          ],
                        ),
                      );

                      titleController.clear();
                      descriptionController.clear();
                      conditionController.clear();
                      priceController.clear();
                      discountPriceController.clear();
                      skuController.clear();
                      qtyController.clear();
                      phoneController.clear();
                      messengerController.clear();
                      telegramController.clear();
                      viberController.clear();
                      locationController.clear();

                      setState(() {
                        imageSlots = List.generate(
                          10,
                          (i) => ProductImageSlot(sortOrder: i + 1),
                        );
                        selectedCategoryIds.clear();
                        selectedSubcategoryIds.clear();
                        expandedSubcategoryIds.clear();
                        subcategoriesByParentId.clear();
                        variants.clear();
                        agreedToTerms = false;
                      });
                    } else {
                      // HTTP 401 Unauthorized
                      if (apiResponse?.statusCode == 401) {
                        FavoriteHelper.showSessionExpiredDialog(context);
                        return;
                      }

                      // Do NOT show backend error message to user.
                      debugPrint('Backend error: ${apiResponse?.message}');

                      await _showSomethingWentWrongDialog();
                    }
                  },

            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.productId != null
                      ? "UPDATE YOUR LISTING"
                      : "POST YOUR LISTING",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: Colors.white),
                ),
                const SizedBox(height: 1),
                const Text(
                  "သင့်ပစ္စည်းကိုတင်ပါ။",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.white),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Checkbox(
                value: agreedToTerms,
                onChanged: (value) {
                  setState(() {
                    agreedToTerms = value ?? false;
                  });
                },
              ),

              RichText(
                text: const TextSpan(
                  style: TextStyle(
                    color: Colors.black87,
                    fontSize: 14,
                    height: 1.4,
                  ),
                  children: [
                    TextSpan(text: "By posting, you agree to our "),
                    TextSpan(
                      text: "Terms & Conditions",
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                    TextSpan(text: "."),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  InputDecoration _input(String hint, {String? errorText, String? suffixText}) {
    return InputDecoration(
      hintText: hint,
      errorText: errorText,

      hintStyle: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Colors.black,
        height: 1.4,
      ),

      suffixIcon: suffixText == null
          ? null
          : Container(
              width: 55,
              decoration: const BoxDecoration(
                color: Color.fromARGB(
                  255,
                  181,
                  179,
                  179,
                ), // Background only for Ks
                borderRadius: BorderRadius.only(
                  topRight: Radius.circular(10),
                  bottomRight: Radius.circular(10),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                suffixText,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),

      suffixIconConstraints: const BoxConstraints(minWidth: 45, minHeight: 45),

      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: errorText == null ? Colors.grey : Colors.red,
        ),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: errorText == null ? Colors.green : Colors.red,
          width: 2,
        ),
      ),

      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.red),
      ),

      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.red, width: 2),
      ),

      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }
}
