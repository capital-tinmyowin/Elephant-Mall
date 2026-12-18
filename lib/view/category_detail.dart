import 'package:elephant_mall/models/Category.dart';
import 'package:elephant_mall/services/auth_service.dart';
import 'package:elephant_mall/view/common/favorite_helper.dart';
import 'package:elephant_mall/view/common/loading_widget.dart';
import 'package:elephant_mall/widgets/app_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../services/Category_service.dart';
import 'common/footer.dart';
import 'common/header.dart';
import 'product_detail_page.dart';

class CategoryDetailPage extends StatefulWidget {
  final int categoryId;
  final String categoryName;
  final String photopath;
  const CategoryDetailPage({
    super.key,
    required this.categoryId,
    required this.categoryName,
    required this.photopath,
  });

  @override
  State<CategoryDetailPage> createState() => _CategoryDetailPageState();
}

class _CategoryDetailPageState extends State<CategoryDetailPage> {
  late ApiService _apiService;
  final ScrollController _chipScrollController = ScrollController();
  String _selectedSort = 'Newest First';
  // String _selectedSize = 'All';
  // String _selectedColor = 'All';
  // bool _isSizeExpanded = true;
  // bool _isColorExpanded = true;
  bool _isPriceExpanded = true;
  // RangeValues _priceRange = const RangeValues(10, 200);
  bool _isFilterOpen = false;
  int _currentPage = 1;
  final int _itemsPerPage = 8;
  bool _isGridView = true;
  late int _currentCategoryId;
  late String _currentCategoryName;
  Set<int> _expandedCategories = {}; // Tracks which parent categories are open
  Map<int, List<Category>> _loadedSubcategories = {};
  double _priceMin = 0;
  double _priceMax = 1000000;
  RangeValues _priceRange = const RangeValues(0, 1000000);
  bool _priceInitialized = false;
  String? _fetchedCategoryImagePath;
  List<Category> _allFlatCategories = [];
  bool _isFlattening = false;

  int get totalPages {
    final total = _sortedProducts(
      Provider.of<ApiService>(
        context,
        listen: false,
      ).getProductsWithColorVariations(
        Provider.of<ApiService>(context, listen: false).products,
      ),
    ).length;
    if (total == 0) return 1;
    return (total / _itemsPerPage).ceil();
  }

  final List<String> _sortOptions = [
    'Newest First',
    'Price: Low to High',
    'Price: High to Low',
  ];

  // final List<String> _sizeOptions = ['All', 'S', 'M', 'L', 'XL', 'XXL'];
  // final List<String> _colorOptions = [
  //   'Black',
  //   'White',
  //   'Gray',
  //   'Blue',
  //   'Green',
  //   'Red',
  //   'Brown',
  // ];

  @override
  void initState() {
    super.initState();
    _currentCategoryId = widget.categoryId;
    _currentCategoryName = widget.categoryName;

    _apiService = Provider.of<ApiService>(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadAndInitProducts();
      // FETCH THE IMAGE AUTOMATICALLY BASED ON ID
      final imagePath = await _apiService.getCategoryImageById(_currentCategoryId);
      if (mounted && imagePath != null && imagePath.isNotEmpty) {
        setState(() {
          _fetchedCategoryImagePath = imagePath;
        });
      }

      if (_apiService.categoryCounts.isEmpty) {
        _apiService.loadCategoryCounts();
      }
      await _loadAllFlatCategories();
      await _autoExpandCurrentCategory();
    });
  }

  @override
  void dispose() {
    _chipScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CategoryDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryId != widget.categoryId) {
      setState(() {
        _currentCategoryId = widget.categoryId;
        _currentCategoryName = widget.categoryName;
        _currentPage = 1;
        _selectedSort = 'Newest First';
        _priceInitialized = false;
        _priceMin = 0;
        _priceMax = 1000000;
        _priceRange = const RangeValues(0, 1000000);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _loadAndInitProducts();
        await _autoExpandCurrentCategory();
        if (_allFlatCategories.isEmpty) {
          await _loadAllFlatCategories();
        } else {
          _scrollSelectedChipIntoView();
        }
      });
    }
  }
  Future<void> _loadAllFlatCategories() async {
    if (_isFlattening) return;
    _isFlattening = true;

    final List<Category> flat = [];

    Future<void> walk(List<Category> level) async {
      for (final cat in level) {
        flat.add(cat);

        List<Category> subs;
        if (_loadedSubcategories.containsKey(cat.categoryId)) {
          subs = _loadedSubcategories[cat.categoryId]!;
        } else {
          subs = await _apiService.fetchSubcategories(cat.categoryId);
          _loadedSubcategories[cat.categoryId] = subs;
        }

        if (subs.isNotEmpty) {
          await walk(subs);
        }
      }
    }

    await walk(_apiService.categories);

    if (!mounted) return;
    setState(() {
      _allFlatCategories = flat;
      _isFlattening = false;
    });
    _scrollSelectedChipIntoView();
  }

  Future<void> _loadAndInitProducts() async {
    setState(() {
      // We'll use a local flag to trigger the rebuild safely
      _isGridView = _isGridView;
    });
    await _apiService.loadProductsByCategory(_currentCategoryId);
    if (!mounted) return;

    final rawProducts = _apiService.getProductsWithColorVariations(
      _apiService.products,
    );

    if (rawProducts.isNotEmpty) {
      final prices = rawProducts
          .map((p) => p.price.isFinite ? p.price : 0.0)
          .where((p) => p > 0)
          .toList();

      if (prices.isNotEmpty) {
        final minP = prices.reduce((a, b) => a < b ? a : b).floorToDouble();
        final maxP = prices.reduce((a, b) => a > b ? a : b).ceilToDouble();
        setState(() {
          _priceMin = minP;
          _priceMax = maxP;
          _priceRange = RangeValues(minP, maxP);
          _priceInitialized = true;
        });
      }
    } else {
      // If empty, make sure the range is reset so it doesn't block empty states
      setState(() {
        _priceInitialized = true;
      });
    }
  }

  Future<void> _autoExpandCurrentCategory() async {
    if (!mounted) return;

    // Helper function to find the path of parents
    Future<bool> expandPath(int targetId, List<Category> currentLevel) async {
      for (var cat in currentLevel) {
        // If this IS the target, we stop here (no need to expand its children yet)
        if (cat.categoryId == targetId) return true;

        // Fetch its children
        final subs = await _apiService.fetchSubcategories(cat.categoryId);
        if (subs.isEmpty) continue;

        // Check if the target is somewhere inside these children
        final isTargetInside = await expandPath(targetId, subs);

        if (isTargetInside) {
          // If the target is inside, we MUST expand this parent to show the path
          if (mounted) {
            setState(() {
              _expandedCategories.add(cat.categoryId);
              _loadedSubcategories[cat.categoryId] = subs;
            });
          }
          return true; // Stop searching other siblings
        }
      }
      return false;
    }
    // Start the search from the top-level categories
    await expandPath(_currentCategoryId, _apiService.categories);
  }

  List<Product> _getFilteredAndSortedProducts(List<Product> allProducts) {
    var list = allProducts.where((p) {
      if (!_priceInitialized) return true;
      return p.price >= (_priceRange.start - 0.01) &&
          p.price <= (_priceRange.end + 0.01);
    }).toList();

    switch (_selectedSort) {
      case 'Price: Low to High':
        list.sort((a, b) => a.price.compareTo(b.price));
        break;
      case 'Price: High to Low':
        list.sort((a, b) => b.price.compareTo(a.price));
        break;
      default:
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 900;

    return Scaffold(
      body: Column(
        children: [
          const CommonHeader(),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _buildCategoryHeader(isMobile),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 16 : 40,
                    ),
                    child: isMobile
                        ? _buildMobileLayout()
                        : _buildDesktopLayout(),
                  ),
                  const SizedBox(height: 40),
                  if (!isMobile) const CommonFooter(),
                ],
              ),
            ),
          ),
          if (isMobile) const CommonBottomBar(currentIndex: 1),
        ],
      ),
    );
  }

  // ============= CATEGORY HEADER =============
  Widget _buildCategoryHeader(bool isMobile) {
    return Consumer<ApiService>(
      builder: (context, productController, child) {
        final expandedProducts = productController
            .getProductsWithColorVariations(productController.products);
        final productCount = expandedProducts.length;

        // Find the current category to get its image
        Category? currentCat;
        try {
          currentCat = productController.categories.firstWhere(
            (c) => c.categoryId == _currentCategoryId,
          );
        } catch (_) {
          currentCat = null; // Not found in top-level list
        }

        // 2. Determine the image path
        // Priority: Found Category Photo > Passed Widget Photo > Default Asset
        String headerImagePath = '';
        
        if (_fetchedCategoryImagePath != null && _fetchedCategoryImagePath!.isNotEmpty) {
          headerImagePath = _fetchedCategoryImagePath!;
        } else if (widget.photopath.isNotEmpty && widget.photopath != 'null') {
          headerImagePath = widget.photopath;
        } else if (productController.products.isNotEmpty) {
          headerImagePath = productController.products.first.image;
        }
        // print(currentCat.photoPath);
        return Container(
          width: double.infinity,
          margin: EdgeInsets.symmetric(
            horizontal: isMobile
                ? 16
                : MediaQuery.of(context).size.width * 0.07,
            vertical: 16,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 16 : 4,
            vertical: isMobile ? 12 : 2,
          ),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            border: Border(
              bottom: BorderSide(color: Colors.grey[200]!, width: 1),
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: isMobile
              ? Row(
                  children: [
                    // Category Info (left side)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _currentCategoryName,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${productCount} items',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    ),
                    //  Filter & Sort Button (right side)
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _isFilterOpen = !_isFilterOpen;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.filter_list,
                              size: 18,
                              color: Colors.grey[700],
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Filter & Sort',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    // Category Icon
                    Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B6E3B).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(35),
                      ),
                      child: Center(
                        child: _getCategoryIconWidget(
                          _currentCategoryName,
                          size: 36,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Category Info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _currentCategoryName,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2B6E3B),
                            ),
                            maxLines: 1,
                          ),
                          const SizedBox(height: 2),
                          // Text(
                          //   _getCategoryDescription(_currentCategoryName),
                          //   style: TextStyle(
                          //     fontSize: 14,
                          //     color: Colors.grey[700],
                          //   ),
                          //   maxLines: 2,
                          // ),
                        ],
                      ),
                    ),
                    if (headerImagePath.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: AppImage(
                          imageUrl: headerImagePath, // Use our calculated path
                          height: 130,
                          width: 300,
                          fit: BoxFit.cover,
                        ),
                      ),
                    // else
                    //   // Fallback asset
                    //   ClipRRect(
                    //     borderRadius: BorderRadius.circular(20),
                    //     child: Image.asset(
                    //       'assets/images/heroslider/category_detail_header.png',
                    //       height: 130,
                    //       width: 300,
                    //       fit: BoxFit.cover,
                    //     ),
                    //   ),
                  ],
                ),
        );
      },
    );
  }

  Widget _getCategoryIconWidget(
    String category, {
    double size = 30,
    Color color = const Color(0xFF2B6E3B),
  }) {
    switch (category) {
      case 'T-Shirts':
        return FaIcon(FontAwesomeIcons.tshirt, size: size, color: color);
      case 'Blouses':
        return FaIcon(FontAwesomeIcons.vest, size: size, color: color);
      case 'Bags':
        return FaIcon(FontAwesomeIcons.bagShopping, size: size, color: color);
      case 'Hats':
        return FaIcon(FontAwesomeIcons.redhat, size: size, color: color);
      case 'Shoes':
        return FaIcon(FontAwesomeIcons.shoePrints, size: size, color: color);
      case 'Jeans':
        return FaIcon(FontAwesomeIcons.personRunning, size: size, color: color);
      case 'Accessories':
        return FaIcon(FontAwesomeIcons.glasses, size: size, color: color);
      case 'Electronics':
        return FaIcon(FontAwesomeIcons.boltLightning, size: size, color: color);
      case 'Headphones':
        return FaIcon(FontAwesomeIcons.headphones, size: size, color: color);
      case 'PowerBanks':
        return FaIcon(FontAwesomeIcons.powerOff, size: size, color: color);
      case 'Clearance':
        return FaIcon(FontAwesomeIcons.swatchbook, size: size, color: color);
      case 'HomeDecor':
        return FaIcon(FontAwesomeIcons.house, size: size, color: color);
      case 'Appearance':
        return FaIcon(FontAwesomeIcons.kitchenSet, size: size, color: color);
      default:
        return FaIcon(
          FontAwesomeIcons.circleQuestion,
          size: size,
          color: color,
        );
    }
  }

  List<Product> _sortedProducts(List<Product> products) {
    // final list = List<Product>.from(products);
    var list = products.where((p) {
      // Only filter when the user has actually narrowed the range
      if (!_priceInitialized) return true;
      final inRange =
          p.price >= _priceRange.start && p.price <= _priceRange.end;
      return inRange;
    }).toList();
    switch (_selectedSort) {
      case 'Price: Low to High':
        list.sort((a, b) => a.price.compareTo(b.price));
        break;

      case 'Price: High to Low':
        list.sort((a, b) => b.price.compareTo(a.price));
        break;

      case 'Newest First':
      default:
        // Backend returns products in "newest first" order already.
        // If you later add a `createdAt` field to Product, sort by it here.
        break;
    }

    return list;
  }

  Future<void> _switchCategory(
    int newId,
    String newName, {
    String? photoPath,
  }) async {
    if (newId == _currentCategoryId) return;
    final encodedPhoto = photoPath != null
        ? Uri.encodeComponent(photoPath)
        : '';
    context.go(
      '/category/$newId?name=${Uri.encodeComponent(newName)}&image=$encodedPhoto',
    );
  }

  String _getCategoryDescription(String category) {
    return 'Discover comfortable and stylish ' +
        category +
        '\nfor every casual occasion.';
  }

  // ============= DESKTOP LAYOUT =============
  Widget _buildDesktopLayout() {
    final safeMax = _priceMax > _priceMin ? _priceMax : _priceMin + 1;
    final safeRange = RangeValues(
      _priceRange.start.clamp(_priceMin, safeMax),
      _priceRange.end.clamp(_priceMin, safeMax),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.of(context).size.width * 0.04,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Sidebar - Only Categories
          SizedBox(
            width: MediaQuery.of(context).size.width * 0.18,
            child: _buildCategoriesOnlySidebar(),
          ),
          const SizedBox(width: 32),

          // Right - Products Grid with Price Filter at Top
          Expanded(
            child: Column(
              children: [
                // NEW: Price Slider at the top in Desktop View
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title + Clear Filters Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Price Range',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _priceRange = RangeValues(
                                  _priceMin,
                                  _priceMax > _priceMin
                                      ? _priceMax
                                      : _priceMin + 1,
                                );
                                _currentPage = 1;
                              });
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(
                                0xFF2B6E3B,
                              ), // Match desktop theme
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Clear Filters',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      RangeSlider(
                        values: safeRange,
                        min: _priceMin,
                        max: safeMax,
                        activeColor: const Color(0xFF2B6E3B),
                        inactiveColor: Colors.grey[300],
                        labels: RangeLabels(
                          NumberFormat('#,##0').format(safeRange.start),
                          NumberFormat('#,##0').format(safeRange.end),
                        ),
                        onChanged: (values) {
                          setState(() {
                            _priceRange = values;
                            _currentPage = 1;
                          });
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${NumberFormat('#,##0').format(safeRange.start)} MMK',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                          Text(
                            '${NumberFormat('#,##0').format(safeRange.end)} MMK',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _buildSortBar(),
                const SizedBox(height: 12),
                _buildProductGrid(),
                const SizedBox(height: 20),
                _buildPagination(),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // ============= MOBILE LAYOUT =============
  Widget _buildMobileLayout() {
    return Column(
      children: [
        SizedBox(
          height: 50,
          width: double.infinity,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
              },
            ),
            child: _allFlatCategories.isEmpty
                ? const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : ListView.separated(
                    controller: _chipScrollController,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: _allFlatCategories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = _allFlatCategories[index];
                      final isSelected = _currentCategoryId == cat.categoryId;

                      return Center(
                        child: FilterChip(
                          label: Text(cat.categoryName),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected) {
                              _switchCategory(
                                cat.categoryId,
                                cat.categoryName,
                                photoPath: cat.photoPath,
                              );
                            }
                          },
                          backgroundColor: Colors.grey[100],
                          selectedColor:
                              const Color(0xFF2B6E3B).withOpacity(0.2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          labelStyle: TextStyle(
                            fontSize: 13,
                            color: isSelected
                                ? const Color(0xFF2B6E3B)
                                : Colors.black87,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        if (_isFilterOpen)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey[200]!),
            ),
            child: _buildPriceSlider(),
          ),
        _buildProductGrid(),
        const SizedBox(height: 20),
        _buildPagination(),
      ],
    );
  }

  void _scrollSelectedChipIntoView() {
    if (!_chipScrollController.hasClients) return;
    final index = _allFlatCategories
        .indexWhere((c) => c.categoryId == _currentCategoryId);
    if (index < 0) return;

    // Approximate: each chip is ~120 px wide
    final target = (index * 120.0).clamp(
      0.0,
      _chipScrollController.position.maxScrollExtent,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chipScrollController.hasClients) return;
      _chipScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    });
  }

  // ============= FILTERS =============
  Widget _buildCategoriesOnlySidebar() {
    final isSmallDesktop = MediaQuery.of(context).size.width < 1100;

    return Container(
      padding: EdgeInsets.all(isSmallDesktop ? 12 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Categories',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Consumer<ApiService>(
            builder: (context, api, _) {
              final cats = api.categories;
              if (cats.isEmpty)
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('No categories'),
                );
              return Column(
                children: cats
                    .map(
                      (c) => _buildExpandableCategoryItem(
                        api,
                        c,
                        api.categoryCounts[c.categoryId] ?? 0,
                        0,
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildExpandableSection({
    required String title,
    required bool isExpanded,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onToggle,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                isExpanded ? Icons.expand_less : Icons.expand_more,
                color: Colors.grey[600],
                size: 24,
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (isExpanded) child,
        const SizedBox(height: 4),
      ],
    );
  }

  //  Helper method to get size count (mock data)
  int _getSizeCount(String size) {
    // Mock counts for each size
    switch (size) {
      case 'S':
        return 28;
      case 'M':
        return 56;
      case 'L':
        return 78;
      case 'XL':
        return 64;
      case 'XXL':
        return 32;
      default:
        return 0;
    }
  }

  Color _getColorValue(String colorName) {
    switch (colorName) {
      case 'Black':
        return Colors.black;
      case 'White':
        return Colors.white;
      case 'Grey':
        return Colors.grey;
      case 'Blue':
        return Colors.blue;
      case 'Green':
        return Colors.green;
      case 'Red':
        return Colors.red;
      case 'Brown':
        return Colors.brown;
      default:
        return Colors.grey;
    }
  }

  // Widget _buildCategoryItem(int categoryId, String name, int count) {
  //   final isSelected = _currentCategoryName == name;

  //   return GestureDetector(
  //     onTap: () => _switchCategory(categoryId, name),
  //     child: Padding(
  //       padding: const EdgeInsets.symmetric(vertical: 4),
  //       child: Row(
  //         mainAxisAlignment: MainAxisAlignment.spaceBetween,
  //         children: [
  //           Text(
  //             name,
  //             style: TextStyle(
  //               fontSize: 14,
  //               color: isSelected ? const Color(0xFF2B6E3B) : Colors.black87,
  //               fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
  //             ),
  //           ),
  //           Text(
  //             count.toString(),
  //             style: TextStyle(fontSize: 12, color: Colors.grey[500]),
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  // }

  Widget _buildExpandableCategoryItem(
    ApiService api,
    Category cat,
    int count,
    int level,
  ) {
    final isSelected = _currentCategoryId == cat.categoryId;
    final isExpanded = _expandedCategories.contains(cat.categoryId);
    final subcats = _loadedSubcategories[cat.categoryId] ?? [];
    final hasSubcats = subcats.isNotEmpty;

    //CHANGE: Only show arrow if subcategories actually exist
    final showArrow = hasSubcats;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () async {
            // 1. Navigate/Filter by this category
            _switchCategory(cat.categoryId, cat.categoryName, photoPath: cat.photoPath);

            // 2. Fetch subcategories if not loaded
            if (!_loadedSubcategories.containsKey(cat.categoryId)) {
              final subs = await api.fetchSubcategories(cat.categoryId);
              setState(() {
                _loadedSubcategories[cat.categoryId] = subs;
                // Only expand if it actually has subcategories
                if (subs.isNotEmpty) {
                  _expandedCategories.add(cat.categoryId);
                }
              });
            } else {
              // 3. Toggle expansion ONLY if it has subcategories
              if (hasSubcats) {
                setState(() {
                  if (isExpanded) {
                    _expandedCategories.remove(cat.categoryId);
                  } else {
                    _expandedCategories.add(cat.categoryId);
                  }
                });
              }
            }
          },
          child: Padding(
            padding: EdgeInsets.only(
              left: level * 12.0, // Indent based on depth level
              top: 8,
              bottom: 8,
              right: 4,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    cat.categoryName,
                    style: TextStyle(
                      fontSize: 14,
                      color: isSelected
                          ? const Color(0xFF2B6E3B)
                          : Colors.black87,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
                // Count
                Text(
                  count.toString(),
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
                const SizedBox(width: 4),

                // Show Arrow if has subcategories
                if (showArrow)
                  Icon(
                    isExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: Colors.grey[500],
                  )
                else
                  const SizedBox(
                    width: 16,
                  ), // Empty space so text aligns properly
              ],
            ),
          ),
        ),

        // Render children recursively if expanded
        if (isExpanded && hasSubcats)
          ...subcats.map((subCat) {
            final count = api.categoryCounts[subCat.categoryId] ?? 0;
            print('subCategory count $count');
            return _buildExpandableCategoryItem(api, subCat, count, level + 1);
          }),
      ],
    );
  }

  // ============= MOBILE FILTERS =============
  Widget _buildPriceSlider() {
    final safeMax = _priceMax > _priceMin ? _priceMax : _priceMin + 1;
    final safeRange = RangeValues(
      _priceRange.start.clamp(_priceMin, safeMax),
      _priceRange.end.clamp(_priceMin, safeMax),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // CHANGED: Wrapped title and button in a Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Price Range',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _priceRange = RangeValues(_priceMin, safeMax);
                  _currentPage = 1;
                });
              },
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF2B6E3B), // Match your theme
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Clear Filters',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
        RangeSlider(
          values: safeRange,
          min: _priceMin,
          max: safeMax,
          activeColor: const Color(0xFF2B6E3B),
          inactiveColor: Colors.grey[300],
          labels: RangeLabels(
            NumberFormat('#,##0').format(safeRange.start),
            NumberFormat('#,##0').format(safeRange.end),
          ),
          onChanged: (values) {
            setState(() {
              _priceRange = values;
              _currentPage = 1;
            });
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${NumberFormat('#,##0').format(safeRange.start)} MMK',
              style: TextStyle(color: Colors.grey[600]),
            ),
            Text(
              '${NumberFormat('#,##0').format(safeRange.end)} MMK',
              style: TextStyle(color: Colors.grey[600]),
            ),
          ],
        ),
      ],
    );
  }

  // ============= SORT BAR =============
  Widget _buildSortBar() {
    final bool isMobile = MediaQuery.of(context).size.width < 800;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Text(
                'Sort by :',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 2),
              DropdownButton<String>(
                value: _selectedSort,
                items: _sortOptions
                    .map(
                      (option) =>
                          DropdownMenuItem(value: option, child: Text(option)),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedSort = value!;
                    _currentPage = 1;
                  });
                },
                underline: const SizedBox(),
                icon: const Icon(Icons.arrow_drop_down),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _isGridView = true),
                icon: Icon(
                  Icons.grid_view,
                  color: _isGridView
                      ? const Color(0xFFC77C2E)
                      : Colors.grey[400],
                  size: 22,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32),
              ),
              IconButton(
                onPressed: () => setState(() => _isGridView = false),
                icon: Icon(
                  Icons.view_list,
                  color: _isGridView
                      ? Colors.grey[400]
                      : const Color(0xFFC77C2E),
                  size: 22,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32),
              ),
              if (!isMobile)
                Consumer<ApiService>(
                  builder: (context, productController, child) {
                    final totalProducts = _getFilteredAndSortedProducts(
                      productController.getProductsWithColorVariations(
                        productController.products,
                      ),
                    ).length;
                    final int startIndex = totalProducts == 0
                        ? 0
                        : ((_currentPage - 1) * _itemsPerPage) + 1;
                    final int endIndex = (startIndex + _itemsPerPage - 1).clamp(
                      0,
                      totalProducts,
                    );

                    return Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        totalProducts == 0
                            ? 'No products'
                            : 'Showing $startIndex-$endIndex of $totalProducts products',
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ============= PRODUCT GRID =============
  Widget _buildProductGrid() {
    return Consumer<ApiService>(
      builder: (context, productController, child) {
        final allProducts = _getFilteredAndSortedProducts(
          productController.getProductsWithColorVariations(
            productController.products,
          ),
        );

        // 1. If there are no products, show the empty state IMMEDIATELY
        // (Bypass the loading spinner if the list is empty)
        if (allProducts.isEmpty && !productController.isLoading) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Text(
                'No products found in this category',
                style: TextStyle(fontSize: 16, color: Colors.black54),
              ),
            ),
          );
        }

        // 2. Only show loading if it's actually loading AND we have no data yet
        if (productController.isLoading && allProducts.isEmpty) {
          return const CommonLoading(
            size: 42,
            message: 'Loading products...',
            height: 300,
          );
        }

        // 3. Handle Error
        if (productController.errorMessage != null) {
          return CommonError(
            height: 300,
            title: 'Failed to load products',
            message: productController.errorMessage!,
            onRetry: () => _loadAndInitProducts(),
          );
        }

        final int totalProducts = allProducts.length;
        final int totalPages = (totalProducts / _itemsPerPage).ceil();
        final int safePage = _currentPage.clamp(
          1,
          totalPages == 0 ? 1 : totalPages,
        );

        if (_currentPage > totalPages) _currentPage = totalPages;

        final int startIndex = (safePage - 1) * _itemsPerPage;
        final int endIndex = startIndex + _itemsPerPage > totalProducts
            ? totalProducts
            : startIndex + _itemsPerPage;
        final List<Product> products = allProducts.sublist(
          startIndex,
          endIndex,
        );

        final bool isMobile = MediaQuery.of(context).size.width < 768;
        if (!_isGridView) {
          return ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: products.length,
            itemBuilder: (context, index) =>
                _buildListProductCard(products[index], isMobile),
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isMobile ? 2 : 4,
            crossAxisSpacing: 16,
            mainAxisSpacing: 20,
            mainAxisExtent: isMobile ? 270 : 340,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) =>
              _buildProductCard(products[index], isMobile),
        );
      },
    );
  }

  Widget _buildListProductCard(Product product, bool isMobile) {
    return GestureDetector(
      onTap: () {
        context.go('/product/${product.productId}');
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image - Smaller in list view
            Container(
              width: isMobile ? 100 : 140,
              height: isMobile ? 100 : 140,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
                color: Colors.grey[200],
              ),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      bottomLeft: Radius.circular(12),
                    ),
                    child: AppImage(
                      imageUrl: product.image,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  // Discount Badge
                  if (product.productId % 2 == 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B6E3B),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${((product.productId % 3) + 1) * 5}% OFF',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Product Info
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(isMobile ? 10 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.productName,
                      style: TextStyle(
                        fontSize: isMobile ? 14 : 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '${NumberFormat('#,##0').format(product.price)} MMK',
                          style: TextStyle(
                            fontSize: isMobile ? 16 : 18,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF2B6E3B),
                          ),
                        ),
                        // const SizedBox(width: 8),
                        if (product.productId % 2 == 0)
                          Text(
                            '\$${(product.price * 1.15).toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: isMobile ? 12 : 14,
                              decoration: TextDecoration.lineThrough,
                              color: Colors.grey[500],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: isMobile ? 100 : 120,
                          child: ElevatedButton(
                            onPressed: () {
                              context.go('/product/${product.productId}');
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey[100],
                              foregroundColor: const Color(0xFF2B6E3B),
                              padding: EdgeInsets.symmetric(
                                vertical: isMobile ? 6 : 8,
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              minimumSize: Size(
                                isMobile ? 80 : 100,
                                isMobile ? 28 : 32,
                              ),
                            ),
                            child: Text(
                              'View Detail',
                              style: TextStyle(
                                fontSize: isMobile ? 10 : 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 🔥 Favorite Button for List View
                        Consumer<AuthService>(
                          builder: (context, authService, child) {
                            final isFav = authService.isFavorite(
                              product.productId,
                            );
                            final isLoggedIn = authService.isLoggedIn;

                            return GestureDetector(
                              onTap: () async {
                                await FavoriteHelper.toggleFavorite(
                                  context,
                                  productId: product.productId,
                                  isCurrentlyFavorite: isFav,
                                );
                              },
                              child: Container(
                                height: isMobile ? 28 : 32,
                                width: isMobile ? 32 : 40,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.grey[300]!),
                                ),
                                child: Icon(
                                  isFav
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: isMobile ? 16 : 18,
                                  color: isFav ? Colors.red : Colors.grey[700],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============= PRODUCT CARD =============
  // Widget _buildProductCard(Product product, bool isMobile) {
  //   return GestureDetector(
  //     onTap: () {
  //       context.go('/product/${product.productId}');
  //     },
  //     child: Container(
  //       decoration: BoxDecoration(
  //         color: Colors.white,
  //         borderRadius: BorderRadius.circular(12),
  //         border: Border.all(color: Colors.grey[200]!),
  //         boxShadow: [
  //           BoxShadow(
  //             color: Colors.black.withOpacity(0.04),
  //             blurRadius: 8,
  //             offset: const Offset(0, 2),
  //           ),
  //         ],
  //       ),
  //       child: Column(
  //         crossAxisAlignment: CrossAxisAlignment.start,
  //         children: [
  //           // ── Image takes whatever height is left after text ──
  //           Expanded(
  //             child: Stack(
  //               fit: StackFit.expand,
  //               children: [
  //                 ClipRRect(
  //                   borderRadius: const BorderRadius.vertical(
  //                     top: Radius.circular(12),
  //                   ),
  //                   child: AppImage(
  //                     imageUrl: product.image,
  //                     width: double.infinity,
  //                     fit: BoxFit.cover,
  //                   ),
  //                 ),
  //                 // Discount badge
  //                 if (product.productId % 2 == 0)
  //                   Positioned(
  //                     top: 8,
  //                     left: 8,
  //                     child: Container(
  //                       padding: const EdgeInsets.symmetric(
  //                         horizontal: 8,
  //                         vertical: 4,
  //                       ),
  //                       decoration: BoxDecoration(
  //                         color: const Color(0xFF2B6E3B),
  //                         borderRadius: BorderRadius.circular(4),
  //                       ),
  //                       child: Text(
  //                         '${((product.productId % 3) + 1) * 5}% OFF',
  //                         style: const TextStyle(
  //                           color: Colors.white,
  //                           fontSize: 10,
  //                           fontWeight: FontWeight.bold,
  //                         ),
  //                       ),
  //                     ),
  //                   ),
  //                 // Favorite
  //                 Positioned(
  //                   top: 8,
  //                   right: 8,
  //                   child: Consumer<AuthService>(
  //                     builder: (context, authService, child) {
  //                       final isFav = authService.isFavorite(product.productId);
  //                       final isLoggedIn = authService.isLoggedIn;

  //                       return GestureDetector(
  //                         onTap: () async {
  //                           await FavoriteHelper.toggleFavorite(
  //                             context,
  //                             productId: product.productId,
  //                             isCurrentlyFavorite: isFav,
  //                           );
  //                         },
  //                         child: Container(
  //                           decoration: const BoxDecoration(
  //                             color: Colors.white,
  //                             shape: BoxShape.circle,
  //                           ),
  //                           padding: const EdgeInsets.all(6),
  //                           child: Icon(
  //                             isFav ? Icons.favorite : Icons.favorite_border,
  //                             size: isMobile ? 16 : 18,
  //                             color: isFav ? Colors.red : Colors.grey[700],
  //                           ),
  //                         ),
  //                       );
  //                     },
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           ),
  //           // Product Info
  //           Padding(
  //             padding: EdgeInsets.fromLTRB(
  //               isMobile ? 8 : 10,
  //               isMobile ? 8 : 10,
  //               isMobile ? 8 : 10,
  //               isMobile ? 8 : 12,
  //             ),
  //             child: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               mainAxisSize: MainAxisSize.min, // Add this
  //               children: [
  //                 Text(
  //                   product.productName,
  //                   style: TextStyle(
  //                     fontSize: isMobile ? 12 : 14,
  //                     fontWeight: FontWeight.w600,
  //                     color: Colors.black87,
  //                   ),
  //                   maxLines: 1,
  //                   overflow: TextOverflow.ellipsis,
  //                 ),
  //                 SizedBox(height: isMobile ? 4 : 6),
  //                 Row(
  //                   children: [
  //                     Text(
  //                       '${NumberFormat('#,##0').format(product.price)}MMK',
  //                       style: TextStyle(
  //                         fontSize: isMobile ? 13 : 15,
  //                         fontWeight: FontWeight.bold,
  //                         color: const Color(0xFF2B6E3B),
  //                       ),
  //                     ),
  //                     const SizedBox(width: 1),
  //                     if (product.productId % 2 == 0)
  //                       Text(
  //                         '${NumberFormat('#,##0').format(product.price * 1.15)}MMK',
  //                         style: TextStyle(
  //                           fontSize: isMobile ? 10 : 12,
  //                           decoration: TextDecoration.lineThrough,
  //                           color: Colors.grey[500],
  //                         ),
  //                       ),
  //                   ],
  //                 ),

  //                 SizedBox(height: isMobile ? 6 : 8),
  //                 SizedBox(
  //                   width: double.infinity,
  //                   height: isMobile ? 30 : 34,
  //                   child: ElevatedButton(
  //                     onPressed: () {
  //                       context.go('/product/${product.productId}');
  //                     },
  //                     style: ElevatedButton.styleFrom(
  //                       backgroundColor: Colors.grey[100],
  //                       foregroundColor: const Color(0xFF2B6E3B),
  //                       // padding: EdgeInsets.symmetric(
  //                       //   vertical: isMobile ? 10 : 15,
  //                       // ),
  //                       padding: EdgeInsets.zero,
  //                       shape: RoundedRectangleBorder(
  //                         borderRadius: BorderRadius.circular(6),
  //                       ),
  //                       // minimumSize: Size(double.infinity, isMobile ? 30 : 32),
  //                     ),
  //                     child: Text(
  //                       'View Detail',
  //                       style: TextStyle(
  //                         fontSize: isMobile ? 10 : 11,
  //                         fontWeight: FontWeight.bold,
  //                       ),
  //                     ),
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  // }
  Widget _buildProductCard(Product product, bool isMobile) {
    return GestureDetector(
      onTap: () {
        context.go('/product/${product.productId}');
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Image takes whatever height is left after text ──
            Expanded(
              child: Consumer<AuthService>(
                builder: (context, authService, child) {
                  final isLoggedIn = authService.isLoggedIn;
                  final currentUserId = authService.currentUser?.id;

                  // If not logged in, just return the image stack
                  if (!isLoggedIn || currentUserId == null) {
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                          child: AppImage(
                            imageUrl: product.image,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                    );
                  }

                  // If logged in, fetch owner ID to check if user is the owner
                  return FutureBuilder<int?>(
                    future: context.read<ApiService>().getProductOwnerId(
                      product.productId,
                    ),
                    builder: (context, snapshot) {
                      final isOwner =
                          snapshot.hasData &&
                          snapshot.data.toString() == currentUserId.toString();

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(12),
                            ),
                            child: AppImage(
                              imageUrl: product.image,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),

                          // Discount badge
                          if (product.productId % 2 == 0)
                            Positioned(
                              bottom: 8,
                              left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2B6E3B),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '${((product.productId % 3) + 1) * 5}% OFF',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),

                          //  3-DOT MENU (Only if owner)
                          if (isOwner)
                            Positioned(
                              top: 8,
                              left:
                                  9, // Placed on the left to avoid conflicting with the favorite heart
                              child: Container(
                                decoration: BoxDecoration(
                                  // color: Colors.white.withOpacity(0.9),
                                  shape: BoxShape.circle,
                                ),
                                child: PopupMenuButton<String>(
                                  padding: EdgeInsets.zero,
                                  iconSize: 18,
                                  icon: const Icon(
                                    Icons.more_vert,
                                    color: Colors.black87,
                                  ),
                                  onSelected: (value) {
                                    if (value == 'edit') {
                                      context.go(
                                        '/sell?productId=${product.productId}',
                                      );
                                    } else if (value == 'delete') {
                                      _deleteProduct(context, product);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem<String>(
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: Color(0xff28733D),
                                          ),
                                          SizedBox(width: 10),
                                          Text('Edit'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: Colors.red,
                                          ),
                                          SizedBox(width: 10),
                                          Text(
                                            'Delete',
                                            style: TextStyle(color: Colors.red),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          // Favorite Heart
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Consumer<AuthService>(
                              builder: (context, authService, child) {
                                final isFav = authService.isFavorite(
                                  product.productId,
                                );
                                return GestureDetector(
                                  onTap: () async {
                                    await FavoriteHelper.toggleFavorite(
                                      context,
                                      productId: product.productId,
                                      isCurrentlyFavorite: isFav,
                                    );
                                  },
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    child: Icon(
                                      isFav
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      size: isMobile ? 16 : 18,
                                      color: isFav
                                          ? Colors.red
                                          : Colors.grey[700],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),

            // Product Info ... (Keep your existing code below this)
            Padding(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 8 : 10,
                isMobile ? 8 : 10,
                isMobile ? 8 : 10,
                isMobile ? 8 : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    product.productName,
                    style: TextStyle(
                      fontSize: isMobile ? 12 : 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: isMobile ? 4 : 6),
                  Row(
                    children: [
                      Text(
                        '${NumberFormat('#,##0').format(product.price)}MMK',
                        style: TextStyle(
                          fontSize: isMobile ? 13 : 15,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF2B6E3B),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: isMobile ? 6 : 8),
                  SizedBox(
                    width: double.infinity,
                    height: isMobile ? 30 : 34,
                    child: ElevatedButton(
                      onPressed: () {
                        context.go('/product/${product.productId}');
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey[100],
                        foregroundColor: const Color(0xFF2B6E3B),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: Text(
                        'View Detail',
                        style: TextStyle(
                          fontSize: isMobile ? 10 : 11,
                          fontWeight: FontWeight.bold,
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
    );
  }

  // ============= PAGINATION =============
  Widget _buildPagination() {
    return Consumer<ApiService>(
      builder: (context, productController, child) {
        final totalProducts = _getFilteredAndSortedProducts(
          productController.getProductsWithColorVariations(
            productController.products,
          ),
        ).length;
        final total = (totalProducts / _itemsPerPage).ceil();

        if (totalProducts == 0 || total <= 1) return const SizedBox.shrink();

        final pages = _visiblePageNumbers(current: _currentPage, total: total);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pageArrow(
                icon: Icons.chevron_left,
                enabled: _currentPage > 1,
                onTap: () => setState(() => _currentPage--),
              ),
              const SizedBox(width: 4),
              ...pages.map((page) {
                if (page == null) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '...',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                  );
                }
                final isSelected = page == _currentPage;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      if (page != _currentPage)
                        setState(() => _currentPage = page);
                    },
                    child: Container(
                      width: 40,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFF28C00)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFF28C00)
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Text(
                        '$page',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(width: 4),
              _pageArrow(
                icon: Icons.chevron_right,
                enabled: _currentPage < total,
                onTap: () => setState(() => _currentPage++),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _pageArrow({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: enabled ? Colors.grey.shade400 : Colors.grey.shade200,
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? Colors.black87 : Colors.grey.shade400,
        ),
      ),
    );
  }

  List<int?> _visiblePageNumbers({required int current, required int total}) {
    if (total <= 7) return List<int?>.generate(total, (i) => i + 1);
    final Set<int> set = {1, total, current};
    for (int i = current - 1; i <= current + 1; i++) {
      if (i >= 1 && i <= total) set.add(i);
    }
    if (current <= 3) set.addAll([1, 2, 3, 4]);
    if (current >= total - 2)
      set.addAll([total - 3, total - 2, total - 1, total]);
    final sorted = set.where((p) => p >= 1 && p <= total).toList()..sort();
    final List<int?> result = [];
    int? prev;
    for (final p in sorted) {
      if (prev != null && p - prev > 1) result.add(null);
      result.add(p);
      prev = p;
    }
    return result;
  }

  Future<void> _deleteProduct(BuildContext context, Product product) async {
    final productId = product.productId;

    // 1. Confirm
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text(
          'Are you sure you want to delete "${product.productName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // 2. Call API
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Deleting product...'),
        duration: Duration(seconds: 2),
      ),
    );

    final apiService = context.read<ApiService>();
    final isDeleted = await apiService.deleteProductFromServer(productId);

    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (isDeleted) {
      // 3. Remove from local list and refresh
      setState(() {
        _apiService.products.removeWhere((item) => item.productId == productId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product deleted successfully.'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to delete product.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
