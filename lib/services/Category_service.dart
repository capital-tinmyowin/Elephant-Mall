import 'dart:convert';
import 'package:elephant_mall/models/business_contact.dart';
import 'package:elephant_mall/models/productImage.dart';
import 'package:elephant_mall/models/product_variant.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import '../models/Category.dart';
import '../models/product.dart';
import '../models/cart_item.dart';

class ApiService extends ChangeNotifier {
  static const String baseUrl = 'http://localhost:5150/api';
  static String? _authCookie;
  static String? get authCookie => _authCookie;
  static void setAuthCookie(String? cookie) => _authCookie = cookie;
  final Map<int, int?> _productOwnerCache = {};

  final Map<int, int> _categoryCounts = {};
  Map<int, int> get categoryCounts => _categoryCounts;
  List<Product> sellerProducts = [];
  int? _sellerUserId;

  // ============= CART STATE =============
  List<CartItem> _cartItems = [];

  List<CartItem> get cartItems => _cartItems;
  int get cartItemCount => _cartItems.length;

  double get cartTotalPrice {
    return _cartItems.fold(0, (sum, item) => sum + item.totalPrice);
  }

  int get cartTotalQuantity {
    return _cartItems.fold(0, (sum, item) => sum + item.quantity);
  }

  // ============= CART METHODS =============
  void addItem(Product product) {
    addToCart(product);
  }

  void removeItem(int productId) {
    removeFromCart(productId);
  }

  void addToCart(Product product) {
    final existingItem = _cartItems.firstWhere(
      (item) => item.product.productId == product.productId,
      orElse: () => CartItem(product: product, quantity: 0),
    );

    if (existingItem.quantity > 0) {
      existingItem.quantity++;
    } else {
      _cartItems.add(CartItem(product: product));
    }
    notifyListeners();
  }

  void removeFromCart(int productId) {
    _cartItems.removeWhere((item) => item.product.productId == productId);
    notifyListeners();
  }

  void updateCartQuantity(int productId, int quantity) {
    final item = _cartItems.firstWhere(
      (item) => item.product.productId == productId,
      orElse: () => CartItem(
        product: Product(
          productId: -1,
          productCode: '',
          productName: '',
          price: 0,
          category: '',
          image: '',
        ),
        quantity: 0,
      ),
    );

    if (item.product.productId != -1) {
      if (quantity <= 0) {
        _cartItems.remove(item);
      } else {
        item.quantity = quantity;
      }
      notifyListeners();
    }
  }

  void clearCart() {
    _cartItems.clear();
    notifyListeners();
  }

  bool isInCart(int productId) {
    return _cartItems.any((item) => item.product.productId == productId);
  }

  int getCartItemQuantity(int productId) {
    final item = _cartItems.firstWhere(
      (item) => item.product.productId == productId,
      orElse: () => CartItem(
        product: Product(
          productId: -1,
          productCode: '',
          productName: '',
          price: 0,
          category: '',
          image: '',
        ),
        quantity: 0,
      ),
    );
    return item.product.productId != -1 ? item.quantity : 0;
  }

  // ============= PRODUCT STATE =============
  List<Product> _allProducts = [];
  List<Product> _filteredProducts = [];
  List<Category> _categories = [];
  List<Category> _sortedCategories = [];
  Product? _selectedProduct;
  late int _selectedCategory;
  late int _currentCategory;
  bool _isLoading = false;
  String? _errorMessage;

  // ============= GETTERS =============
  List<Product> get products => _filteredProducts;
  List<Product> get allProducts => _allProducts;
  List<Category> get categories => _sortedCategories;
  Product? get selectedProduct => _selectedProduct;
  int get selectedCategory => _selectedCategory;
  int get currentCategory => _currentCategory;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // ============= CATEGORY ORDER =============
  static const List<String> categoryOrder = [
    "All Items",
    "T-Shirts",
    "Blouses",
    "Bags",
    "Hats",
    "Shoes",
    "Jeans",
    "Accessories",
    "Electronics",
    "Headphones",
    "Power Banks",
    "Clearance",
    "Home Decor",
    "Appliances",
  ];

  set selectedProduct(Product? product) {
    _selectedProduct = product;
    notifyListeners();
  }

  // ============= IMAGE PROXY =============
  // static String getProxiedImageUrl(String originalUrl) {
  //   if (originalUrl.isEmpty) return '';
    
  //   if (originalUrl.contains('/image/proxy?url=')) return originalUrl;
  //   if (originalUrl.startsWith('assets/')) return originalUrl;
  //   if (originalUrl.startsWith('images/')) return 'assets/$originalUrl';

  //   // Hosts that DO send CORS headers on Web
  //   const corsSafeHosts = [
  //     'picsum.photos',
  //     'gstatic.com', // encrypted-tbn*.gstatic.com works
  //     'images.unsplash.com',
  //     'placehold.co',
      
  //   ];
  //   final lower = originalUrl.toLowerCase();
  //   if (corsSafeHosts.any(lower.contains)) {
  //     return originalUrl;
  //   }

  //   // Everything else → placeholder (since we can't proxy)
  //   return 'https://picsum.photos/seed/${originalUrl.hashCode.abs()}/400/400';
  // }
  static String getProxiedImageUrl(String originalUrl) {
    if (originalUrl.isEmpty) return '';
    //  If it's already a full URL, just return it!
    if (originalUrl.startsWith('http://') || originalUrl.startsWith('https://')) {
      // Handle the broken path issue in your backend:
      // Backend sometimes sends: https://www.capital-sys.net/CKMMallAPI/ProductImages/https://...
      // We extract the real part after the second 'http'
      final httpsIdx = originalUrl.indexOf('https://', 10); 
      if (httpsIdx > 0) {
        return originalUrl.substring(httpsIdx);
      }
      
      final httpIdx = originalUrl.indexOf('http://', 10);
      if (httpIdx > 0) {
        return originalUrl.substring(httpIdx);
      }

      return originalUrl;
    }

    // If it's an asset
    if (originalUrl.startsWith('assets/')) return originalUrl;
    if (originalUrl.startsWith('images/')) return 'assets/$originalUrl';

    // Bare filename → prefix with backend host
    return 'https://www.capital-sys.net/CKMMallAPI/ProductImages/$originalUrl';
  }
  // ============= GET LOCAL IMAGE URL =============
  static String getLocalImageUrl(Product product) {
    if (product.image != null && product.image!.isNotEmpty) {
      return getProxiedImageUrl(product.image!);
    }
    // Final fallback
    return 'assets/images/placeholders/default_placeholder.jpg';
  }

  // ============= LOAD PRODUCTS =============
  Future<void> loadProducts() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      print('🔄 LOADING PRODUCTS...');
      _allProducts = await _getProductsFromApi();
      _filteredProducts = _allProducts;
      print(' SUCCESS: Loaded ${_allProducts.length} products');

      if (_allProducts.isEmpty) {
        _errorMessage = 'No products found in database';
        print(' No products found');
      }
    } catch (e) {
      _errorMessage = 'Error loading products: $e';
      print(' ERROR: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Product>> _getProductsFromApi() async {
    try {
      final url = Uri.parse('$baseUrl/products');
      // final url = Uri.parse('$baseUrl/product/all');
      print(' Requesting: $url');

      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print(' API timeout, using mock data');
              // _apiAvailable = false;
              // useMockDataStatic = true;
              throw Exception('Timeout');
            },
          );

      print(' Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final dynamic data = json.decode(response.body);
        print(' Response data type: ${data.runtimeType}');
        // Check if it's the backend format (with 'data' field)
        if (data is Map<String, dynamic> && data['data'] is List) {
          final List<dynamic> productsData = data['data'];
          print(' Found ${productsData.length} products (wrapped)');
          return productsData.map((j) => _parseProductFromJson(j)).toList();
        } else if (data is List) {
          print(' Found ${data.length} products (direct)');
          return data.map((j) => _parseProductFromJson(j)).toList();
        } else {
          throw Exception('Unexpected response format');
        }
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      print(' Products API Error: $e');
      print(' Using mock data as fallback');
      // _apiAvailable = false;
      // useMockDataStatic = true;
      return [];
    }
  }

  void setProductFromJson(Map<String, dynamic> json) {
    _selectedProduct = _parseProductFromJson(json);
    notifyListeners();
  }

  // Parse product from backend format
  Product _parseProductFromJson(Map<String, dynamic> json) {
    // ───── productId ─────
    int productId = 0;
    if (json['productId'] is int) {
      productId = json['productId'];
    } else if (json['productId'] != null) {
      productId = int.tryParse(json['productId'].toString()) ?? 0;
    }

    // ───── productCode ─────
    String productCode =
        json['productCode']?.toString() ?? productId.toString();

    // ───── userId ─────
    int? userId;
    if (json['userId'] != null) {
      userId = json['userId'] is int
          ? json['userId']
          : int.tryParse(json['userId'].toString());
    }
    final userName =
        json['userName']?.toString() ?? json['username']?.toString() ?? '';

    // ───── name ─────
    final productName =
        json['productName']?.toString() ?? json['name']?.toString() ?? '';

    // ───── price ─────
    double price = 0;
    final rawPrice = json['price'];
    if (rawPrice is num) {
      price = rawPrice.toDouble();
    } else if (rawPrice is String) {
      price = double.tryParse(rawPrice.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
    }

    // ───── category from pCategoryList ─────
    List<String> categories = [];
    if (json['pCategoryList'] is List) {
      for (final item in json['pCategoryList'] as List) {
        if (item is Map) {
          final name = item['categoryName']?.toString() ?? '';
          if (name.isNotEmpty) categories.add(name);
        }
      }
    }
    if (categories.isEmpty) {
      final single =
          json['category']?.toString() ??
          json['categoryName']?.toString() ??
          '';
      if (single.isNotEmpty) categories.add(single);
    }
    final category = categories.isNotEmpty ? categories.first : '';

    // ───── image ─────
    String imageUrl = '';
    // prefer first image from pImageList if product-level imageUrl is empty
    if (json['pImageList'] is List && (json['pImageList'] as List).isNotEmpty) {
      final first = (json['pImageList'] as List).first;
      if (first is Map &&
          first['imageUrl'] is String &&
          (first['imageUrl'] as String).isNotEmpty) {
        imageUrl = first['imageUrl'];
      }
    }
    if (imageUrl.isEmpty) {
      imageUrl =
          json['imageUrl']?.toString() ??
          json['ImageUrl']?.toString() ??
          json['image']?.toString() ??
          '';
    }
    if (imageUrl.isEmpty) {
      imageUrl = 'https://picsum.photos/seed/$productId/300/300';
    }

    // ───── product images (from pImageList) ─────
    List<ProductImage> productImages = [];
    if (json['pImageList'] is List) {
      for (var item in json['pImageList']) {
        if (item is Map<String, dynamic>) {
          final url = item['imageUrl']?.toString() ?? '';
          if (url.isNotEmpty) {
            productImages.add(
              ProductImage(
                id: item['id'] ?? 0,
                productId: item['productId'] ?? productId,
                imageUrl: url,
                sortOrder: item['sortOrder'] ?? 0,
              ),
            );
          }
        }
      }
    }

    // ───── variants (from pVariantList) ─────
    List<ProductVariant> variants = [];
    if (json['pVariantList'] is List) {
      for (var item in json['pVariantList']) {
        if (item is Map<String, dynamic>) {
          variants.add(ProductVariant.fromJson(item));
        }
      }
    }
    List<BusinessContact> businessContacts = [];
    if (json['businesscontact'] is List) {
      businessContacts = (json['businesscontact'] as List)
          .whereType<Map<String, dynamic>>()
          .map((c) => BusinessContact.fromJson(c))
          .toList();
    }

    return Product(
      productId: productId,
      productCode: productCode,
      productName: productName,
      price: price,
      category: category,
      categories: categories,
      location: json['location']?.toString() ?? '',
      condition: json['condition']?.toString() ?? '',
      image: imageUrl,
      description: json['description']?.toString() ?? '',
      userId: userId,
      userName: userName,
      productImages: productImages,
      variants: variants,
      colors: const [],
      businessContacts: businessContacts,
    );
  }

  // ============= LOAD CATEGORIES =============
  // Future<void> loadCategoryCounts() async {
  //   try {
  //     // Fetch the full category list (id + name)
  //     final url = Uri.parse(
  //       'https://www.capital-sys.net/CKMMallAPI/api/Category/getallsubcategoriesbycategoryId/7',
  //     );
  //     final response = await http
  //         .get(url, headers: {'Content-Type': 'application/json'})
  //         .timeout(const Duration(seconds: 15));

  //     if (response.statusCode != 200) return;

  //     final dynamic data = json.decode(response.body);
  //     List<dynamic> list = [];
  //     if (data is List) {
  //       list = data;
  //     } else if (data is Map<String, dynamic> && data['data'] is List) {
  //       list = data['data'];
  //     }
  //     _categories = list
  //         .whereType<Map<String, dynamic>>()
  //         .map(_parseCategoryFromJson)
  //         .toList();
  //     _sortedCategories = _categories;

  //     for (final cat in list) {
  //       if (cat is! Map) continue;
  //       final id = cat['id'] ?? cat['categoryId'];
  //       if (id is! int) continue;
      
  //       // Fetch products for this category, count them
  //       try {
  //         final prodUrl = Uri.parse(
  //           'https://www.capital-sys.net/CKMMallAPI/api/Category/categoryproductwithparentId/$id',
  //         );
  //         final prodRes = await http
  //             .get(prodUrl, headers: {'Content-Type': 'application/json'})
  //             .timeout(const Duration(seconds: 10));

  //         if (prodRes.statusCode == 200) {
  //           final pData = json.decode(prodRes.body);
  //           int count = 0;
  //           if (pData is List) {
  //             count = pData.length;
  //           } else if (pData is Map<String, dynamic> && pData['data'] is List) {
  //             count = (pData['data'] as List).length;
  //           }
  //           _categoryCounts[id] = count;
  //         }
  //       } catch (_) {
  //         _categoryCounts[id] = 0;
  //       }
  //     }
  //     notifyListeners();
  //   } catch (e) {
  //     print('category counts error: $e');
  //   }
  // }
   Future<void> loadCategoryCounts() async {
    try {
      // 1. Fetch categories using the specific root ID (7)
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Category/getallsubcategoriesbycategoryId/7',
      );
      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) return;

      final dynamic data = json.decode(response.body);
      List<dynamic> list = [];
      if (data is List) {
        list = data;
      } else if (data is Map<String, dynamic> && data['data'] is List) {
        list = data['data'];
      }

      // 2. Parse ONLY top-level items and remove duplicates
      final Set<int> processedIds = {}; 
      _categories = []; // Reset categories list
      
      for (var item in list) {
        if (item is! Map<String, dynamic>) continue;
        
        final id = item['id'] ?? item['categoryId'];
        if (id is! int) continue;

        // PREVENT DUPLICATES: If we already processed this ID at the top level, skip it
        if (processedIds.contains(id)) continue;
        processedIds.add(id);

        _categories.add(_parseCategoryFromJson(item));
      }
      
      _sortedCategories = _categories;

      // 3. Recursively fetch counts for all categories and subcategories
      for (var category in _categories) {
        await _fetchRecursiveCounts(category.categoryId);
      }
       _sortedCategories = _sortCategoriesByOrder(_categories);
      notifyListeners();
    } catch (e) {
      print('category counts error: $e');
    }
  }

  // New recursive method to fetch counts for a category and all its children
  Future<void> _fetchRecursiveCounts(int categoryId) async {
    // Fetch the count for this specific category
    _categoryCounts[categoryId] = await _fetchCategoryProductCount(categoryId);

    // Fetch subcategories for this category
    final subCats = await fetchSubcategories(categoryId);
    for (var subCat in subCats) {
      // Avoid infinite loops if API returns itself as a child
      if (subCat.categoryId == categoryId) continue; 
      
      // Recursively fetch counts for the subcategory
      await _fetchRecursiveCounts(subCat.categoryId);
    }
  }

  //  Helper method to fetch the product count for a specific category
  Future<int> _fetchCategoryProductCount(int categoryId) async {
    try {
      final prodUrl = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Category/categoryproductwithparentId/$categoryId',
      );
      final prodRes = await http
          .get(prodUrl, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 10));

      if (prodRes.statusCode == 200) {
        final pData = json.decode(prodRes.body);
        if (pData is List) {
          return pData.length;
        } else if (pData is Map<String, dynamic> && pData['data'] is List) {
          return (pData['data'] as List).length;
        }
      }
    } catch (_) {
      return 0;
    }
    return 0;
  }

  Future<void> loadCategories() async {
    _isLoading = true;
    notifyListeners();
    try {
      _categories = await _getCategoriesFromApi();
      _sortedCategories = _categories;
    } catch (e) {
      _sortedCategories = _categories;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Category>> _getCategoriesFromApi() async {
    try {
      // final url = Uri.parse('$baseUrl/categories');
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/category/all',
      );
      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        print('📦 Category data type: ${data.runtimeType}');
        List<dynamic> categoriesData = [];

        if (data is List) {
          categoriesData = data;
        } else if (data is Map<String, dynamic> && data['data'] is List) {
          categoriesData = data['data'];
        } else {
          throw Exception('Unexpected category format');
        }

        print('Found ${categoriesData.length} categories');
        return categoriesData.map((j) => _parseCategoryFromJson(j)).toList();
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      print(' Categories API error: $e');
      return []; //  empty, no mock
    }
  }

   // ============= SUBCATEGORY FETCHING =============
  final Map<int, List<Category>> _subcategoriesCache = {};
  Map<int, List<Category>> get subcategoriesCache => _subcategoriesCache;

  Future<List<Category>> fetchSubcategories(int categoryId) async {
    // Return from cache if exists
    if (_subcategoriesCache.containsKey(categoryId)) {
      return _subcategoriesCache[categoryId]!;
    }

    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Category/getallsubcategoriesbycategoryId/$categoryId',
      );
      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final dynamic data = json.decode(response.body);
        List<dynamic> list = [];

        if (data is List) {
          list = data;
        } else if (data is Map<String, dynamic> && data['data'] is List) {
          list = data['data'];
        }
      // print("printing"+data);
        // Parse the categories
        final subs = list
            .whereType<Map<String, dynamic>>()
            .map((j) => _parseCategoryFromJson(j))
            .toList();
            
        _subcategoriesCache[categoryId] = subs;
        return subs;
      }
    } catch (e) {
      print('Error fetching subcategories: $e');
    }
    return [];
  }

  Category _parseCategoryFromJson(Map<String, dynamic> json) {
    final id = json['id'] ?? json['categoryId'] ?? 0;
    final name = json['name'] ?? json['categoryName'] ?? '';
    String imagePath =
        json['categoryImageUrl'] ??
        json['photoPath'] ??
        json['imageUrl'] ;

    // if (imagePath.isEmpty) {
    //   imagePath = 'assets/images/placeholders/category_placeholder.jpg';
    // }
    // if (imagePath.isNotEmpty && imagePath.startsWith('https://i.pinimg.com')) {
    //   imagePath = getProxiedImageUrl(imagePath);
    // }
    print(id);
    return Category(categoryId: id, categoryName: name, photoPath: imagePath);
  }

  Future<String?> getCategoryImageById(int categoryId) async {
    // 1. Check if it's a top-level category
    final topLevelCat = _categories.firstWhere(
      (c) => c.categoryId == categoryId,
      orElse: () => Category(categoryId: 0, categoryName: '', photoPath: ''),
    );
    if (topLevelCat.categoryId != 0 && topLevelCat.photoPath.isNotEmpty) {
      return topLevelCat.photoPath;
    }

    // 2. Check subcategories cache
    for (var subList in _subcategoriesCache.values) {
      final found = subList.firstWhere(
        (c) => c.categoryId == categoryId,
        orElse: () => Category(categoryId: 0, categoryName: '', photoPath: ''),
      );
      if (found.categoryId != 0 && found.photoPath.isNotEmpty) {
        return found.photoPath;
      }
    }

    // 3. If not found, fetch directly from the API using the category ID
    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Category/getallsubcategoriesbycategoryId/$categoryId',
      );
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        // If the API returns an object for this ID with an image, grab it
        if (data is Map<String, dynamic> && data['categoryImageUrl'] != null) {
          return data['categoryImageUrl'];
        }
        // If it returns a list, look for the exact ID
        if (data is List) {
          final match = data.firstWhere(
            (item) => item['id'] == categoryId,
            orElse: () => null,
          );
          if (match != null && match['categoryImageUrl'] != null) {
            return match['categoryImageUrl'];
          }
        }
      }
    } catch (e) {
      debugPrint('Failed to fetch category image for ID $categoryId: $e');
    }
    return null;
  }

  // ============= LOAD PRODUCT DETAIL =============
  Future<void> loadProductDetail(int id) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // First check if product exists in loaded list
      Product? found;
      for (var p in _allProducts) {
        if (p.productId == id || p.productCode == id.toString()) {
          found = p;
          break;
        }
      }

      if (found != null) {
        _selectedProduct = found;
      } else {
        _selectedProduct = await _getProductByIdFromApi(id);
      }
    } catch (e) {
      _errorMessage = 'Error loading product: $e';
      _selectedProduct = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Product> _getProductByIdFromApi(int id) async {
    print("productId $id");
    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Product/GetProductByProductID/$id',
      );
      print('📡 Fetching product: $url');

      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 30));

      print('📡 Response: ${response.statusCode}');

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final data = json.decode(response.body);

      //  Handle both: single object or list
      Map<String, dynamic> mainJson;
      if (data is Map<String, dynamic>) {
        mainJson = data;
      } else if (data is List && data.isNotEmpty) {
        mainJson = data.first as Map<String, dynamic>;
      } else {
        throw Exception('No product found');
      }

      //  Parse the single product — variants + images come from within
      return _parseProductFromJson(mainJson);
    } catch (e) {
      print(' Product detail error: $e');
      rethrow;
    }
  }

  Future<Product?> fetchProductDetail(int productId) async {
    try {
      return await _getProductByIdFromApi(productId);
    } catch (e) {
      debugPrint('Error fetching product detail: $e');
      return null;
    }
  }

   Future<int?> getProductOwnerId(int productId) async {
    // 1. Return immediately if cached
    if (_productOwnerCache.containsKey(productId)) {
      return _productOwnerCache[productId];
    }

    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Product/GetProductByProductID/$productId',
      );
      
      // Use a plain http get (No notifyListeners needed here)
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final dynamic data = json.decode(response.body);
        Map<String, dynamic>? productMap;
        
        if (data is Map<String, dynamic>) {
          productMap = data;
        } else if (data is List && data.isNotEmpty) {
          productMap = data.first as Map<String, dynamic>;
        }

        if (productMap != null && productMap['userId'] != null) {
          final uid = productMap['userId'] is int 
              ? productMap['userId'] 
              : int.tryParse(productMap['userId'].toString());
          
          _productOwnerCache[productId] = uid;
          return uid;
        }
      }
    } catch (e) {
      debugPrint('Failed to fetch owner for product $productId: $e');
    }
    
    _productOwnerCache[productId] = null;
    return null;
  }

  Future<bool> deleteProductFromServer(int productId) async {
    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Product/DeleteProduct/$productId',
      );

      debugPrint('📡 Attempting to delete product: $url');

      // Use BrowserClient for web to handle cookies automatically
      final client = kIsWeb ? (BrowserClient()..withCredentials = true) : http.Client();

      final response = await client.delete(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          // If you are on mobile and need to pass the cookie manually:
          if (!kIsWeb && authCookie != null) 'Cookie': authCookie!,
        },
      ).timeout(const Duration(seconds: 15));

      client.close();

      debugPrint(' Delete response status: ${response.statusCode}');
      debugPrint(' Delete response body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 204) {
        // Remove from the local cache so it doesn't show the 3-dots if re-fetched
        _productOwnerCache.remove(productId);
        return true;
      }
      
      return false;
    } catch (e) {
      debugPrint('❌ Error deleting product: $e');
      return false;
    }
  }

  // ============= LOAD PRODUCTS BY CATEGORY =============
  Future<void> loadProductsByCategory(int categoryId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentCategory = categoryId;
      _selectedCategory = categoryId;

      final products = await _getProductsByCategoryFromApi(categoryId);

      //  For API data, DON'T expand color variations
      // Use products directly since API already returns proper products
      _filteredProducts = products;
      print('Loaded ${products.length} products for category: $categoryId');
      // for(int i=0;i<=products.length;i++){
      print(products);
      // }
    } catch (e) {
      _errorMessage = 'Error loading products by category: $e';
      print(' Error: $e');
      _filteredProducts = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Product>> _getProductsByCategoryFromApi(int categoryId) async {
    try {
      //  Log the exact URL being requested
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/category/categoryproductwithparentId/$categoryId',
      );
      // final url = Uri.parse('$baseUrl/products/category/$category');
      print('📡 Requesting: $url');

      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      print(' Status: ${response.statusCode}');
      print(' Body: ${response.body}'); //  Log full response

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        List<dynamic> productsData = [];

        // Handle both wrapped and direct responses
        if (data is Map<String, dynamic> && data['data'] is List) {
          productsData = data['data'];
        } else if (data is List) {
          productsData = data;
        } else {
          throw Exception('Unexpected response format: ${data.runtimeType}');
        }

        print(' Parsed ${productsData.length} products from API');
        return productsData.map((json) => _parseProductFromJson(json)).toList();
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      print(' API Error: $e');
      //  Return empty list, DON'T fall back to mock
      return [];
    }
  }

  // ============= GET TRENDING PRODUCTS =============
  List<Product> _trendingProducts = [];
  bool _isTrendingLoading = false;

  List<Product> get trendingProducts => _trendingProducts;
  bool get isTrendingLoading => _isTrendingLoading;

  // Load trending products from backend or mock
  Future<void> loadTrendingProducts() async {
    if (_isTrendingLoading) return;

    _isTrendingLoading = true;
    notifyListeners();

    try {
      _trendingProducts = await _fetchTrendingProducts();
      // print("_trendingProducts : $_trendingProducts");
    } catch (e) {
      _trendingProducts = [];
    } finally {
      _isTrendingLoading = false;
      notifyListeners();
    }
  }

  Future<List<Product>> _fetchTrendingProducts() async {
    try {
      // final url = Uri.parse('$baseUrl/products/trending');
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/trending/GetTrendingProducts',
      );
      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        List<dynamic> productsData = [];
        if (data is Map<String, dynamic> && data['data'] is List) {
          productsData = data['data'];
        } else if (data is List) {
          productsData = data;
        } else {
          throw Exception('Unexpected format');
        }

        return productsData.map((j) => _parseProductFromJson(j)).toList();
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      print(' Trending error: $e');
      return []; //  no mock
    }
  }

  // ============= GET New Arrival PRODUCTS =============
  List<Product> _newProducts = [];
  bool _isNewLoading = false;

  List<Product> get newProducts => _newProducts;
  bool get isNewLoading => _isNewLoading;

  // Load trending products from backend or mock
  Future<void> loadNewProducts() async {
    if (_isNewLoading) return;

    _isNewLoading = true;
    notifyListeners();

    try {
      _newProducts = await _fetchNewProducts();
      print("_newProducts : $_newProducts");
    } catch (e) {
      _newProducts = [];
    } finally {
      _isNewLoading = false;
      notifyListeners();
    }
  }

  Future<List<Product>> _fetchNewProducts() async {
    try {
      // final url = Uri.parse('$baseUrl/products/trending');
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/productshowcase/GetNewProductList',
      );
      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        List<dynamic> productsData = [];
        if (data is Map<String, dynamic> && data['data'] is List) {
          productsData = data['data'];
        } else if (data is List) {
          productsData = data;
        } else {
          throw Exception('Unexpected format');
        }

        return productsData.map((j) => _parseProductFromJson(j)).toList();
      } else {
        throw Exception('HTTP ${response.statusCode}');
      }
    } catch (e) {
      print(' New Product error: $e');
      return []; //  no mock
    }
  }

  // ============= SORTING =============
  List<Category> _sortCategoriesByOrder(List<Category> categories) {
    final orderMap = <String, int>{};
    for (int i = 0; i < categoryOrder.length; i++) {
      orderMap[categoryOrder[i]] = i;
    }
    categories.sort((a, b) {
      final indexA = orderMap[a.categoryName] ?? 999;
      final indexB = orderMap[b.categoryName] ?? 999;
      return indexA.compareTo(indexB);
    });
    return categories;
  }

  // ============= CLEAR SELECTED PRODUCT =============
  void clearSelectedProduct() {
    _selectedProduct = null;
    notifyListeners();
  }

  // ============= GET CATEGORY NAMES =============
  List<String> getCategoryNames() {
    return _sortedCategories.map((c) => c.categoryName).toList();
  }

  // ============= TOGGLE MOCK DATA =============
  void toggleMockData(bool useMock) {
    loadProducts();
    notifyListeners();
  }

  // ============= GET PRODUCTS WITH COLOR VARIATIONS =============
  List<Product> getProductsWithColorVariations(List<Product> products) {
    List<Product> expandedProducts = [];

    for (var product in products) {
      if (product.colors.isNotEmpty) {
        String baseName = _getProductNameWithoutColor(product.productName);
        for (var color in product.colors) {
          String colorName = _getColorName(color);
          String newName = '$baseName - $colorName';
          expandedProducts.add(
            Product(
              productCode: product.productCode,
              productName: newName,
              price: product.price,
              category: product.category,
              image: product.image ?? '',
              // rating: product.rating,
              // ratingCount: product.ratingCount,
              description: product.description,
              userId: product.userId,
              productImages: product.productImages,
              colors: [color],
            ),
          );
        }
      } else {
        expandedProducts.add(product);
      }
    }
    return expandedProducts;
  }

  String _getProductNameWithoutColor(String name) {
    List<String> colorNames = [
      'Black',
      'White',
      'Cream',
      'Blue',
      'Pink',
      'Sky Blue',
      'Brown',
      'Gray',
      'Flower',
      'Green',
      'Red',
      'Purple',
      'Orange',
    ];
    String cleanName = name;
    for (var c in colorNames) {
      cleanName = cleanName.replaceAll(c, '').trim();
    }
    cleanName = cleanName.replaceAll(RegExp(r'\s*-\s*$'), '');
    cleanName = cleanName.replaceAll(RegExp(r'^\s*-\s*'), '');
    return cleanName.isEmpty ? name : cleanName;
  }

  String _getColorName(String color) {
    final colorMap = {
      'black': 'Black',
      'white': 'White',
      'cream': 'Cream',
      'blue': 'Blue',
      'pink': 'Pink',
      'skyblue': 'Sky Blue',
      'brown': 'Brown',
      'gray': 'Gray',
      'flower': 'Flower',
      'green': 'Green',
      'red': 'Red',
    };
    return colorMap[color.toLowerCase()] ?? color;
  }

  Future<void> loadSellerProducts(int userId) async {
    // If already loaded for this user, skip
    if (_sellerUserId == userId && sellerProducts.isNotEmpty) return;

    notifyListeners();

    try {
      final url = Uri.parse(
        'https://www.capital-sys.net/CKMMallAPI/api/Product/GetProductByUserId/$userId',
      );

      final response = await http
          .get(url, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        debugPrint('Seller products status: ${response.statusCode}');
        sellerProducts = [];
        return;
      }

      final dynamic data = json.decode(response.body);
      List<dynamic> list = [];
      if (data is List) {
        list = data;
      } else if (data is Map<String, dynamic> && data['data'] is List) {
        list = data['data'];
      }

      // Parse each row. The shape matches Product.fromJson,
      // but we must filter out the currently-viewed product when rendering.
      sellerProducts = list
          .whereType<Map<String, dynamic>>()
          .map((j) => _parseSellerProduct(j))
          .toList();

      _sellerUserId = userId;
      debugPrint('Loaded ${sellerProducts.length} seller products');
    } catch (e) {
      debugPrint('Seller products error: $e');
      sellerProducts = [];
    } finally {
      notifyListeners();
    }
  }

  Product _parseSellerProduct(Map<String, dynamic> json) {
    // productId
    int productId = 0;
    final rawId = json['productId'] ?? json['id'];
    if (rawId is int)
      productId = rawId;
    else if (rawId is String)
      productId = int.tryParse(rawId) ?? 0;

    // price: can be num or String
    double price = 0;
    final rawPrice = json['price'];
    if (rawPrice is num)
      price = rawPrice.toDouble();
    else if (rawPrice is String) {
      price = double.tryParse(rawPrice.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
    }

    // imageUrl
    final rawImg = json['imageUrl'] ?? json['ImageUrl'] ?? json['image'] ?? '';
    final image = rawImg is String ? rawImg : '';

    final name = (json['productName'] ?? json['name'] ?? '').toString();
    final category = (json['categoryName'] ?? '').toString();

    return Product(
      productId: productId,
      productCode: productId.toString(),
      productName: name,
      price: price,
      category: category,
      image: image,
      description: null,
      userId: null,
    );
  }

  List<Product> _recentlyViewedProducts = [];
  List<Product> get recentlyViewedProducts => _recentlyViewedProducts;

  Future<void> loadRecentlyViewedTrendingProducts() async {
    
    try {
      final bool isUserLoggedIn = _authCookie != null;
      // 2. Choose the URL based on login state
      final String urlStr = isUserLoggedIn
          ? 'https://www.capital-sys.net/CKMMallAPI/api/Search/UserRecentlyViewedTrendingProducts'
          : 'https://www.capital-sys.net/CKMMallAPI/api/trending/GetTrendingProducts';
      final url = Uri.parse(urlStr);
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }

      print('--- FETCHING RIGHT SLIDER ---');
      print('URL: $url');
      print('Is Logged In: $isUserLoggedIn');

      // 4. Fetch
      http.Response response;
      if (kIsWeb) {
        final browserClient = BrowserClient();
        browserClient.withCredentials = true; 
        response = await browserClient
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 15));
      } else {
        response = await http
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 15));
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        List<dynamic> list = [];
        
        if (data is List) {
          list = data;
        } else if (data is Map<String, dynamic> && data['data'] is List) {
          list = data['data'];
        }

        _recentlyViewedProducts = list
            .whereType<Map<String, dynamic>>()
            .map((j) => _parseProductFromJson(j))
            .toList();
            
        print(' Loaded ${_recentlyViewedProducts.length} products for right slider');
        notifyListeners();
      } else {
        debugPrint(' Failed to load. Status: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error loading trending products: $e');
    }
  }
}
