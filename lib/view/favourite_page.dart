import 'package:cached_network_image/cached_network_image.dart';
import 'package:elephant_mall/models/favourite.dart';
import 'package:elephant_mall/services/Category_service.dart';
import 'package:elephant_mall/view/common/footer.dart';
import 'package:elephant_mall/view/common/header.dart';
import 'package:elephant_mall/view/common/loading_widget.dart';
import 'package:elephant_mall/view/login.dart';
import 'package:elephant_mall/view/product_detail_page.dart';
import 'package:elephant_mall/widgets/app_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../services/auth_service.dart';

class MyFavouritePage extends StatefulWidget {
  const MyFavouritePage({super.key});

  @override
  State<MyFavouritePage> createState() => _MyFavouritePageState();
}

class _MyFavouritePageState extends State<MyFavouritePage> {
  List<Favorite> _favorites = [];
  List<Favorite> _displayedFavorites = [];

  bool _isLoading = false;
  bool _isGridView = true;
  String _selectedSort = 'Recently Added';
  String _selectedFilter = 'All';
  String _searchQuery = '';

  int _currentPage = 1; // Start from 1
  final int _itemsPerPage = 10; // 10 items per page
  bool _isLoadingMore = false;
  late Set<int> _lastFavoriteIds;
  String? _loadError;

  final List<String> _sortOptions = [
    'Recently Added',
    'Price: Low to High',
    'Price: High to Low',
    'Name: A to Z',
  ];

  List<String> _filterOptions = ['All'];

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthService>(context, listen: false);
    _lastFavoriteIds = Set.from(auth.favoriteProductIds);
    auth.addListener(_onAuthChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final apiService = Provider.of<ApiService>(context, listen: false);
      await apiService.loadCategories();
      if (mounted) {
        setState(() {
          // Map categories to names, prepend 'All'
          _filterOptions = [
            'All',
            ...apiService.categories.map((c) => c.categoryName),
          ];
        });
      }
    });
    _loadFavorites();
  }

  void _onAuthChanged() {
    final auth = Provider.of<AuthService>(context, listen: false);
    if (!setEquals(auth.favoriteProductIds, _lastFavoriteIds)) {
      _lastFavoriteIds = Set.from(auth.favoriteProductIds);
      _loadFavorites();
    }
  }

  @override
  void dispose() {
    final auth = Provider.of<AuthService>(context, listen: false);
    auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  // Generate mock favorites for non-logged in users
  // List<Favorite> _getMockFavorites() {
  //   final mockProducts = _getMockProducts();
  //   return mockProducts.asMap().entries.map((entry) {
  //     final index = entry.key;
  //     final product = entry.value;
  //     return Favorite(
  //       id: index + 1,
  //       userId: 0,
  //       productId: product.productId,
  //       addedDate: DateTime.now().subtract(Duration(days: index * 5)),
  //       product: product,
  //     );
  //   }).toList();
  // }

  // Mock products for favorites (unchanged)

  Widget _buildFavouriteImage(String imageUrl, double height, double width) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(width: isMobile ? 0 : 10, color: Colors.white),
      ),
      child: AppImage(
        imageUrl: imageUrl,
        height: height,
        width: width,
        fit: BoxFit.cover,
        borderRadius: 10,
      ),
    );
  }

  Future<void> _loadFavorites() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    final authService = Provider.of<AuthService>(context, listen: false);
    final apiService = Provider.of<ApiService>(context, listen: false);

    if (!authService.isLoggedIn) {
      setState(() {
        _favorites = [];
        _isLoading = false;
        _resetPagination();
      });
      return;
    }

    try {
      final products = await authService.getUserFavorites();
      if (!mounted) return;

      // FIX: Fetch full details for any product with an empty category
      List<Product> fixedProducts = [];
      for (var p in products) {
        if (p.category.isEmpty) {
          // Fetch full product details to get the category name
          final json = await authService.getProductDetail(p.productId);
          if (json != null) {
            apiService.setProductFromJson(json);
            if (apiService.selectedProduct != null) {
              fixedProducts.add(apiService.selectedProduct!);
            } else {
              fixedProducts.add(p);
            }
          } else {
            fixedProducts.add(p);
          }
        } else {
          fixedProducts.add(p);
        }
      }

      setState(() {
        _favorites = fixedProducts.asMap().entries.map((entry) {
          return Favorite(
            id: entry.key + 1,
            userId: authService.currentUser?.id ?? 0,
            productId: entry.value.productId,
            addedDate: DateTime.now().subtract(
              Duration(milliseconds: entry.key),
            ),
            product: entry.value,
          );
        }).toList();
        _isLoading = false;
        _resetPagination();
      });

      if (products.isEmpty && authService.errorMessage != null) {
        setState(() => _loadError = authService.errorMessage);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    final authService = Provider.of<AuthService>(context);
    final isLoggedIn = authService.isLoggedIn;

    return Scaffold(
      body: Column(
        children: [
          const CommonHeader(),
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(isMobile, isLoggedIn),
                    if (isMobile) ...[
                      const SizedBox(height: 12),
                      _buildMobileSearchFilterBar(),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 12),
                    if (!isMobile) _buildSortBar(isMobile),
                    const SizedBox(height: 16),
                    _buildContent(isMobile),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
          if (!isMobile) const CommonFooter(),
          if (isMobile) const CommonBottomBar(currentIndex: 3),
        ],
      ),
    );
  }

  // ============= HEADER =============
  Widget _buildHeader(bool isMobile, bool isLoggedIn) {
    return Row(
      children: [
        Container(
          width: isMobile ? 50 : 70,
          height: isMobile ? 50 : 70,
          decoration: BoxDecoration(
            color: isMobile
                ? Color(0xFF2B6E3B).withOpacity(0.1)
                : const Color.fromARGB(255, 250, 250, 250),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Icon(
              isMobile ? Icons.favorite : Icons.favorite_border,
              color: isMobile ? Color(0xFF2B6E3B) : Color(0xFFC77C2E),
              size: 30,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'My Favourites',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Items you have added to your favourites',
                style: TextStyle(
                  fontSize: isMobile ? 13 : 15,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),

        if (!isMobile)
          Text(
            '${_favorites.length} items',
            style: TextStyle(fontSize: 13, color: Colors.grey[600]),
          ),
      ],
    );
  }

  Widget _buildMobileSearchFilterBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search Box with Filter Icon
        Row(
          children: [
            Expanded(
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[200]!),
                ),
                child: TextField(
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value;
                      _resetPagination();
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search your saved items...',
                    hintStyle: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 18,
                      color: Colors.grey[400],
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.clear,
                              size: 16,
                              color: Colors.grey[400],
                            ),
                            onPressed: () {
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Filter Icon
            Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: IconButton(
                icon: Icon(
                  Icons.filter_list,
                  size: 20,
                  color: Colors.grey[600],
                ),
                onPressed: () {
                  // Show filter dialog or bottom sheet
                  _showFilterBottomSheet();
                },
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ..._filterOptions.map((filter) {
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(
                      filter,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                    ),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        _selectedFilter = selected ? filter : 'All';
                        debugPrint('🔵 Selected Filter: $_selectedFilter');
                        for (var fav in _favorites) {
                          debugPrint(
                            '🟢 Item Category: ${fav.product?.category}',
                          );
                        }
                        _resetPagination();
                      });
                    },
                    backgroundColor: Colors.grey[100],
                    selectedColor: const Color(0xFF2B6E3B),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? const Color(0xFF2B6E3B)
                          : Colors.grey[300]!,
                    ),
                  ),
                );
              }).toList(),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Saved Items Count and Clear All
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bookmark_border,
                  size: 15,
                  color: const Color(0xFF2B6E3B),
                ),
                Text(
                  '${_favorites.length} saved items',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
            GestureDetector(
              onTap: () {
                setState(() {
                  _favorites.clear();
                  _searchQuery = '';
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('All favorites cleared'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
              child: Text(
                'Clear All',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC77C2E),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showFilterBottomSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalcontext) {
        return StatefulBuilder(
          builder: (context, setStateBottomSheet) {
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Filter by Category',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _filterOptions.map((filter) {
                      final isSelected = _selectedFilter == filter;
                      return FilterChip(
                        label: Text(filter),
                        selected: isSelected,
                        onSelected: (selected) {
                          //  Update the main page state
                          setState(() {
                            _selectedFilter = selected ? filter : 'All';
                            _resetPagination();
                          });

                          //  Update the bottom sheet state
                          setStateBottomSheet(() {});

                          //  Close the bottom sheet
                          Navigator.pop(modalcontext);
                        },
                        backgroundColor: Colors.grey[100],
                        selectedColor: const Color(0xFF2B6E3B),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : Colors.black87,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============= SORT BAR =============
  Widget _buildSortBar(bool isMobile) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: const Color.fromARGB(255, 231, 231, 231),
                  ),
                  borderRadius: BorderRadius.circular(5),
                  color: Colors.white,
                ),
                child: Row(
                  children: [
                    const Text(
                      '     Sort by:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _selectedSort,
                      items: _sortOptions.map((option) {
                        return DropdownMenuItem(
                          value: option,
                          child: Text(option),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedSort = value!;
                          _resetPagination();
                        });
                      },
                      underline: const SizedBox(),
                      icon: const Icon(Icons.arrow_drop_down),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 3),
              // Container(
              //   decoration: BoxDecoration(
              //     border: Border.all(
              //       color: const Color.fromARGB(255, 231, 231, 231),
              //     ),
              //     borderRadius: BorderRadius.circular(5),
              //     color: Colors.white,
              //   ),
              //   child: Padding(
              //     padding: EdgeInsetsGeometry.all(12),
              //     child: Icon(Icons.filter_list_rounded),
              //   ),
              // ),
            ],
          ),
          Row(
            children: [
              // Grid View Button
              Text(
                'View: ',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    _isGridView = true;
                  });
                },
                icon: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: _isGridView
                          ? const Color(0xFFC77C2E)
                          : Colors.grey,
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsetsGeometry.all(5),
                    child: Icon(
                      Icons.grid_view,
                      color: _isGridView
                          ? const Color(0xFFC77C2E)
                          : Colors.grey[400],
                      size: _isGridView ? 22 : 18,
                    ),
                  ),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32),
              ),
              SizedBox(width: 2),
              // List View Button
              IconButton(
                onPressed: () {
                  setState(() {
                    _isGridView = false;
                  });
                },
                icon: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: _isGridView
                          ? Colors.grey
                          : const Color(0xFFC77C2E),
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsetsGeometry.all(5),
                    child: Icon(
                      Icons.view_list,
                      color: _isGridView
                          ? Colors.grey[400]
                          : const Color(0xFFC77C2E),
                      size: _isGridView ? 18 : 22,
                    ),
                  ),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============= CONTENT =============
  Widget _buildContent(bool isMobile) {
    if (_isLoading) {
      return const CommonLoading(
        size: 42,
        message: 'Loading favourites...',
        height: 300,
      );
    }

    if (_loadError != null) {
      return CommonError(
        height: 300,
        title: 'Failed to load favourites',
        message: _loadError!,
        onRetry: _loadFavorites,
      );
    }

    if (_favorites.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.favorite_border, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No favourites yet',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                context.go('/category');
              },
              child: const Text(
                'Browse Products',
                style: TextStyle(color: Color(0xFFD68247)),
              ),
            ),
          ],
        ),
      );
    }

    if (_displayedFavorites.isEmpty && !_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No matching items found',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _selectedFilter = 'All';
                  _resetPagination();
                });
              },
              child: const Text(
                'Clear Search',
                style: TextStyle(color: Color(0xFFD68247)),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Grid View (PC and mobile)
        if (_isGridView)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _displayedFavorites.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isMobile
                  ? 3
                  : 5, // 3 items on mobile, 5 on desktop
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: isMobile ? 210 : 320, // Keep your current heights
            ),
            itemBuilder: (context, index) {
              final favorite = _displayedFavorites[index];
              return _buildGridFavoriteCard(favorite, isMobile);
            },
          ),

        // List View (PC and mobile)
        if (!_isGridView)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobile ? 10 : 70),
            child: ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _displayedFavorites.length,
              itemBuilder: (context, index) {
                final favorite = _displayedFavorites[index];
                return _buildListFavoriteCard(favorite, isMobile);
              },
            ),
          ),
        // Pagination
        const SizedBox(height: 16),
        _buildPagination(),
      ],
    );
  }

  // ============= UPDATED GRID FAVORITE CARD =============
  Widget _buildGridFavoriteCard(Favorite favorite, bool isMobile) {
    final product = favorite.product;
    if (product == null) return const SizedBox.shrink();

    return GestureDetector(
      onTap: () {
        context.go('/product/${product.productId}');
      },
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              child: Stack(
                children: [
                  _buildFavouriteImage(
                    product.proxiedImageUrl,
                    isMobile ? 80 : 180,
                    double.infinity,
                  ),
                  //  3-DOT MENU LOGIC ADDED HERE
                  Positioned(
                    top: 8,
                    left: 8, // Placed on the left
                    child: Consumer<AuthService>(
                      builder: (context, authService, child) {
                        final isLoggedIn = authService.isLoggedIn;
                        final currentUserId = authService.currentUser?.id;

                        if (!isLoggedIn || currentUserId == null) {
                          return const SizedBox.shrink();
                        }

                        return FutureBuilder<int?>(
                          future: context.read<ApiService>().getProductOwnerId(
                            product.productId,
                          ),
                          builder: (context, snapshot) {
                            final isOwner =
                                snapshot.hasData &&
                                snapshot.data.toString() ==
                                    currentUserId.toString();

                            if (!isOwner) return const SizedBox.shrink();

                            return Container(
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
                                    _deleteProduct(
                                      product.productId,
                                      product.productName,
                                    );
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
                            );
                          },
                        );
                      },
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: Icon(
                          Icons.favorite,
                          size: isMobile ? 16 : 18,
                          color: Colors.red,
                        ),
                        onPressed: () async {
                          final auth = Provider.of<AuthService>(
                            context,
                            listen: false,
                          );
                          final ok = await auth.removeFavorite(
                            product.productId,
                          );
                          if (!context.mounted) return;
                          if (ok) {
                            await auth.getUserFavorites(); // refetch list
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? '${product.productName} removed from favourites'
                                    : 'Could not remove',
                              ),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Product Name
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                product.productName,
                style: TextStyle(
                  fontSize: isMobile ? 11 : 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Price and Rating Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  // Price
                  Text(
                    '${NumberFormat('#,##0').format(product.price)} MMK',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: isMobile ? 11 : 14,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(width: 1),
                  // if (!isMobile)
                  //   Row(
                  //     children: [
                  //       const Icon(Icons.star, size: 12, color: Colors.amber),
                  //       const Icon(Icons.star, size: 12, color: Colors.amber),
                  //       const Icon(Icons.star, size: 12, color: Colors.amber),
                  //       const Icon(Icons.star, size: 12, color: Colors.amber),
                  //       const Icon(Icons.star, size: 12, color: Colors.amber),
                  //     ],
                  //   ),
                ],
              ),
            ),

            // Category
            Padding(
              padding: EdgeInsetsGeometry.only(left: 5),
              child: Row(
                children: [
                  // Icon(
                  //   Icons.house_outlined,
                  //   color: const Color(0xFF2B6E3B),
                  //   size: 15,
                  // ),
                  // SizedBox(width: 1),
                  Text(
                    product.category,
                    style: TextStyle(
                      fontSize: isMobile ? 9 : 11,
                      color: Colors.grey[500],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            Column(
              children: [
                isMobile
                    ?
                      // Padding(
                      // padding: const EdgeInsets.all(8),
                      // child:
                      SizedBox(
                        width: double.infinity,
                        height: isMobile ? 24 : 32,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF2B6E3B)),
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: () {
                              context.go('/product/${product.productId}');
                            },
                            child: Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.favorite,
                                    color: const Color(0xFF2B6E3B),
                                    size: 9,
                                  ),
                                  SizedBox(width: 1),
                                  Text(
                                    "Saved",
                                    style: TextStyle(
                                      color: const Color(0xFF2B6E3B),
                                      fontSize: isMobile ? 9 : 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      )
                    // )
                    : SizedBox(width: 1),
                SizedBox(height: 2),
                // View Detail Button
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: SizedBox(
                    width: double.infinity,
                    height: isMobile ? 24 : 32,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFC77C2E)),
                      ),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () {
                          context.go('/product/${product.productId}');
                        },
                        child: Text(
                          "View Details",
                          style: TextStyle(
                            color: const Color(0xFFC77C2E),
                            fontSize: isMobile ? 8 : 12,
                            fontWeight: FontWeight.w600,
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
    );
  }

  // ============= LIST FAVORITE CARD =============
  Widget _buildListFavoriteCard(Favorite favorite, bool isMobile) {
    final product = favorite.product;
    if (product == null) return const SizedBox.shrink();

    return GestureDetector(
      onTap: () {
        context.go('/product/${product.productId}');
      },
      child: Container(
        padding: EdgeInsets.symmetric(vertical: isMobile ? 14 : 16),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Colors.grey, width: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image
            Container(
              width: isMobile ? 90 : 120,
              height: isMobile ? 100 : 150,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.grey[200],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _buildFavouriteImage(
                  product.proxiedImageUrl,
                  double.infinity,
                  double.infinity,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Product Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    product.productName,
                    style: TextStyle(
                      fontSize: isMobile ? 15 : 17,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '\$${product.price.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: isMobile ? 16 : 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.favorite,
                        color: Color(0xFF2B6E3B),
                        size: 14,
                      ),
                      Expanded(
                        child: Text(
                          product.description ?? product.category,
                          style: TextStyle(
                            fontSize: isMobile ? 10 : 13,
                            color: Colors.grey[600],
                          ),
                          maxLines: 2,
                          // overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: 100,
                    height: isMobile ? 28 : 32,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFC77C2E)),
                      ),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () {
                          context.go('/product/${product.productId}');
                        },
                        child: Text(
                          "View Details",
                          style: TextStyle(
                            color: const Color(0xFFC77C2E),
                            fontSize: isMobile ? 10 : 12,
                            fontWeight: FontWeight.w600,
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
    );
  }

  void _resetPagination() {
    setState(() {
      _currentPage = 1;
      _displayedFavorites = [];
      _isLoadingMore = false;
    });
    _loadPageItems();
  }

  void _loadPageItems() {
    if (_isLoadingMore) return;

    setState(() {
      _isLoadingMore = true;
    });

    // Get filtered favorites
    List<Favorite> filteredFavorites = _getFilteredFavorites();

    // Calculate start and end index
    final totalPages = (filteredFavorites.length / _itemsPerPage).ceil();

    // Ensure current page is valid
    if (_currentPage > totalPages && totalPages > 0) {
      _currentPage = totalPages;
    }

    // Calculate start and end index
    final startIndex = (_currentPage - 1) * _itemsPerPage;
    final endIndex = startIndex + _itemsPerPage > filteredFavorites.length
        ? filteredFavorites.length
        : startIndex + _itemsPerPage;

    // Get the items for current page
    final pageItems = filteredFavorites.sublist(startIndex, endIndex);

    setState(() {
      _displayedFavorites = pageItems;
      _isLoadingMore = false;
    });
  }

  Widget _buildPagination() {
    final filteredFavorites = _getFilteredFavorites();
    final total = (filteredFavorites.length / _itemsPerPage).ceil();

    if (filteredFavorites.isEmpty || total <= 1) {
      return const SizedBox.shrink();
    }

    final pages = _visiblePageNumbers(current: _currentPage, total: total);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _pageArrow(
            icon: Icons.chevron_left,
            enabled: _currentPage > 1,
            onTap: () {
              setState(() {
                _currentPage--;
                _loadPageItems();
              });
            },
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
                  if (page != _currentPage) {
                    setState(() {
                      _currentPage = page;
                      _loadPageItems();
                    });
                  }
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
            onTap: () {
              setState(() {
                _currentPage++;
                _loadPageItems();
              });
            },
          ),
        ],
      ),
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
    if (total <= 7) {
      return List<int?>.generate(total, (i) => i + 1);
    }

    final Set<int> set = {1, total, current};

    for (int i = current - 1; i <= current + 1; i++) {
      if (i >= 1 && i <= total) set.add(i);
    }

    if (current <= 3) {
      set.addAll([1, 2, 3, 4]);
    }
    if (current >= total - 2) {
      set.addAll([total - 3, total - 2, total - 1, total]);
    }

    final sorted = set.where((p) => p >= 1 && p <= total).toList()..sort();

    final List<int?> result = [];
    int? prev;
    for (final p in sorted) {
      if (prev != null && p - prev > 1) {
        result.add(null);
      }
      result.add(p);
      prev = p;
    }
    return result;
  }

  // s Get filtered favorites based on search and category
  List<Favorite> _getFilteredFavorites() {
    List<Favorite> filtered = _favorites;
    // Filter by search query
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((favorite) {
        final product = favorite.product;
        if (product == null) return false;
        return product.productName.toLowerCase().contains(
              _searchQuery.toLowerCase(),
            ) ||
            product.category.toLowerCase().contains(_searchQuery.toLowerCase());
      }).toList();
    }

    // Filter by category
    if (_selectedFilter != 'All') {
      filtered = filtered.where((favorite) {
        final product = favorite.product;
        if (product == null) return false;

        // Standardize both strings for comparison
        final productCat = product.category.trim().toLowerCase();
        final selectedCat = _selectedFilter.trim().toLowerCase();

        // Exact match OR partial match (e.g., "Bag" matches "Bags")
        return productCat == selectedCat ||
            productCat.contains(selectedCat) ||
            selectedCat.contains(productCat);
      }).toList();
    }

    // Sort
    filtered = _sortFavorites(filtered);
    return filtered;
  }

  //  Sort favorites
  List<Favorite> _sortFavorites(List<Favorite> favorites) {
    final sorted = List<Favorite>.from(favorites);

    switch (_selectedSort) {
      case 'Price: Low to High':
        sorted.sort(
          (a, b) => (a.product?.price ?? 0).compareTo(b.product?.price ?? 0),
        );
        break;
      case 'Price: High to Low':
        sorted.sort(
          (a, b) => (b.product?.price ?? 0).compareTo(a.product?.price ?? 0),
        );
        break;
      case 'Name: A to Z':
        sorted.sort(
          (a, b) => (a.product?.productName ?? '').compareTo(
            b.product?.productName ?? '',
          ),
        );
        break;
      case 'Recently Added':
      default:
        sorted.sort((a, b) => b.addedDate.compareTo(a.addedDate));
        break;
    }

    return sorted;
  }

  Future<void> _deleteProduct(int productId, String productName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text('Are you sure you want to delete "$productName"?'),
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
      setState(() {
        // 1. Remove from favorites
        final auth = Provider.of<AuthService>(context, listen: false);
        auth.favoriteProductIds.remove(productId);

        // 2. Remove from UI
        _favorites.removeWhere((f) => f.productId == productId);
        _resetPagination();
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
