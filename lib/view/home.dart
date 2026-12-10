import 'dart:async';
import 'dart:typed_data' show Uint8List;
import 'package:elephant_mall/models/product.dart';
import 'package:elephant_mall/services/Category_service.dart';
import 'package:elephant_mall/services/auth_service.dart';
import 'package:elephant_mall/view/category_detail.dart';
import 'package:elephant_mall/view/common/favorite_helper.dart';
import 'package:elephant_mall/view/common/loading_widget.dart';
import 'package:elephant_mall/view/new_in.dart';
import 'package:elephant_mall/view/sale.dart';
import 'package:elephant_mall/widgets/app_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/Category.dart';
import '../models/banner.dart';
import 'package:elephant_mall/services/home_service.dart';
import 'package:flutter/material.dart';
import '../models/promo.dart';
import 'common/footer.dart';
import 'common/header.dart';
import '../view/product_detail_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // final PageController _bannerController = PageController();
  // Timer? _timer;
  // int currentBanner = 0;
  final HomeService _service = HomeService();
  List<BannerModel> banners = [];
  List<Category> categories = [];
  List<Product> products = [];
  List<Promo> promos = [];
  bool loading = true;
  String? errorMessage;
  List<Product> recommendedProducts = [];

  // final Set<int> _favoriteProductIds = {};
  int _currentPage = 1;
  final int _itemsPerPage = 10;
  int get totalPages {
    final total = products.length;
    if (total == 0) return 1;
    return (total / _itemsPerPage).ceil();
  }

  @override
  void initState() {
    super.initState();
    loadHome();
    final auth = Provider.of<AuthService>(context, listen: false);
    auth.addListener(_onAuthChanged);
  }

  void _onAuthChanged() {
    final auth = Provider.of<AuthService>(context, listen: false);
    // When user transitions to logged-in and we don't have favourites yet
    loadHome();
    if (auth.isLoggedIn && auth.favoriteProductIds.isEmpty) {
      auth.getUserFavorites();
    }
  }

  Future<void> loadHome() async {
    setState(() {
      loading = true;
      errorMessage = null;
    });

    try {
      final auth = Provider.of<AuthService>(context, listen: false);

      // Conditionally add the recommended products call
      final futures = <Future>[
        _service.getBanners(),
        _service.getCategories(),
        _service.getProducts(),
        _service.getPromos(),
      ];

      if (auth.isLoggedIn) {
        futures.add(_service.getRecommendedProducts());
      }

      final result = await Future.wait(futures);

      if (!mounted) return;
      setState(() {
        final fetchedBanners = result[0] as List<BannerModel>;
        fetchedBanners.sort(
          (a, b) => (b.bannerId ?? 0).compareTo(a.bannerId ?? 0),
        );
        banners = fetchedBanners;
        categories = result[1] as List<Category>;
        products = result[2] as List<Product>;
        promos = result[3] as List<Promo>;

        if (auth.isLoggedIn && result.length > 4) {
          recommendedProducts = result[4] as List<Product>;
        } else {
          recommendedProducts = [];
        }

        _currentPage = 1;
        loading = false;
        errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        errorMessage = e.toString();
      });
    }
  }

  String imageUrl(dynamic path) {
    final value = path?.toString() ?? '';

    if (value.isEmpty) {
      return "";
    }

    if (value.startsWith("http")) {
      return value;
    }

    // return "http://localhost:5086$value";
    return value;
  }

  // void startAutoSlide() {
  //   _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
  //     if (!mounted) return;
  //     if (!_bannerController.hasClients) return;
  //     currentBanner = (currentBanner + 1) % banners.length;
  //     _bannerController.animateToPage(
  //       currentBanner,
  //       duration: const Duration(milliseconds: 500),
  //       curve: Curves.easeInOut,
  //     );
  //   });
  // }

  @override
  void dispose() {
    _categoryController.dispose();
    final auth = Provider.of<AuthService>(context, listen: false);
    auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  bool mobile(BuildContext context) {
    return MediaQuery.of(context).size.width < 800;
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = mobile(context);
    const sectionGap = SizedBox(height: 10);
    final auth = Provider.of<AuthService>(context, listen: false);
    return Scaffold(
      backgroundColor: const Color(0xffFFFFFF),
      body: Column(
        children: [
          const CommonHeader(),
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1400),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    // padding: EdgeInsets.only(left: 80,right: 80),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        buildHero(),
                        sectionGap,
                        if (isMobile) ...[buildPromotions(), sectionGap],
                        if (auth.isLoggedIn &&
                            recommendedProducts.isNotEmpty) ...[
                          buildTitle(
                            "RECOMMENDED FOR YOU",
                            onViewAll: () {
                              context.go(
                                '/foryou',
                              ); // or wherever you want to go
                            },
                          ),
                          sectionGap,
                          buildRecommendedProducts(),
                          sectionGap, // Add some space before the next section
                        ],
                        buildTitle("TRENDING CATEGORIES"),
                        sectionGap,
                        if (loading)
                          const CommonLoading(size: 32, height: 120)
                        else if (errorMessage != null)
                          CommonError(
                            height: 120,
                            title: 'Failed to load categories',
                            onRetry: loadHome,
                          )
                        else
                          buildCategories(),
                        buildTitle("TRENDING NOW IN PRODUCTS"),
                        sectionGap,
                        if (loading)
                          const CommonLoading(
                            size: 42,
                            message: 'Loading products...',
                            height: 240,
                          )
                        else if (errorMessage != null)
                          CommonError(
                            height: 240,
                            onRetry: loading ? null : loadHome,
                            isRetryEnabled: !loading,
                          )
                        else
                          buildProducts(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          if (!isMobile) const CommonFooter(),
        ],
      ),
      bottomNavigationBar: isMobile ? CommonBottomBar(currentIndex: 0) : null,
    );
  }

  final ScrollController _recommendedController = ScrollController();
  bool _showRecommendedLeft = false;
  bool _showRecommendedRight = false;

  void _scrollRecommendedLeft() {
    final width = MediaQuery.of(context).size.width;
    _recommendedController.animateTo(
      (_recommendedController.offset - width * 0.6).clamp(
        0.0,
        _recommendedController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _scrollRecommendedRight() {
    final width = MediaQuery.of(context).size.width;
    _recommendedController.animateTo(
      (_recommendedController.offset + width * 0.6).clamp(
        0.0,
        _recommendedController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Widget buildHero() {
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 600;
    final auth = Provider.of<AuthService>(context, listen: false);
    final isAdmin =
        auth.currentUser?.role?.toLowerCase().contains('admin') ?? false;

    if (banners.isEmpty) {
      return const SizedBox(
        height: 250,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final banner = banners.first;
    final rawPath = banner.bannerImage.trim();
    // debugPrint('RAW BANNER PATH: "$rawPath"');
    final bannerUrl = rawPath.startsWith('http')
        ? rawPath // It's a full URL from the API, use as-is
        : 'https://www.capital-sys.net/CKMMallAPI/$rawPath';
    // debugPrint('FINAL BANNER URL: "$bannerUrl"');
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: isMobile ? 150 : 250,
        width: double.infinity,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // SINGLE BANNER IMAGE
              bannerUrl.isNotEmpty
                  ? Image.network(
                      bannerUrl,
                      fit: BoxFit.cover,
                      // alignment: const Alignment(0, -0.3),
                      // ADD THIS LINE:
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey.shade300,
                          child: const Icon(
                            Icons.image_not_supported,
                            size: 40,
                          ),
                        );
                      },
                    )
                  : Container(
                      color: Colors.grey.shade300,
                      child: const Center(
                        child: Text("No banner image provided"),
                      ),
                    ),

              // DARK OVERLAY
              Container(color: Colors.black.withValues(alpha: 0.25)),
              if (isAdmin)
                Positioned(
                  top: 16,
                  right: 16,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.9),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () {
                      if (banners.isNotEmpty &&
                          banners.first.bannerId != null) {
                        // UPDATE MODE
                        final b = banners.first;
                        final title = Uri.encodeComponent(b.bannerTitle ?? '');
                        final link = Uri.encodeComponent(b.bannerLink ?? '');

                        // Pass bannerId, title, and link in the URL
                        context.go(
                          '/profile?tab=banner&bannerId=${b.bannerId}&title=$title&link=$link',
                        );
                      } else {
                        // INSERT MODE
                        context.go('/profile?tab=banner');
                      }
                    },
                    icon: const Icon(Icons.edit, size: 16),
                    label: const Text(
                      "Edit",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              // TEXT
              // Positioned(
              //   left: isMobile ? 15 : 40,
              //   top: isMobile ? 15 : 40,
              //   right: 10,
              //   child: Column(
              //     crossAxisAlignment: CrossAxisAlignment.start,
              //     children: [
              //       Text(
              //         'YANGON SUMMER HEATWAVE SAVINGS!',
              //         maxLines: 1,
              //         overflow: TextOverflow.ellipsis,
              //         style: TextStyle(
              //           color: Colors.white,
              //           fontSize: isMobile ? 14 : 28,
              //           fontWeight: FontWeight.bold,
              //         ),
              //       ),

              //       const SizedBox(height: 8),

              //       Text(
              //         'Cool styles for Yangon’s hottest days.',
              //         maxLines: 2,
              //         overflow: TextOverflow.ellipsis,
              //         style: TextStyle(
              //           color: Colors.white,
              //           fontSize: isMobile ? 11 : 16,
              //         ),
              //       ),

              //       const SizedBox(height: 15),

              //       ElevatedButton(
              //         style: ElevatedButton.styleFrom(
              //           backgroundColor: Colors.orange,
              //           shape: RoundedRectangleBorder(
              //             borderRadius: BorderRadius.circular(20),
              //           ),
              //         ),
              //         onPressed: () {},
              //         child: const Text(
              //           'SHOP NOW',
              //           style: TextStyle(
              //             color: Colors.white,
              //           ),
              //         ),
              //       ),
              //     ],
              //   ),
              // ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildPromotions() {
    if (promos.isEmpty) return const SizedBox();

    // Hardcode which promo goes to which page. Update these indices if you add more promos.
    // promo[0] = "Summer Sale 50% OFF"   -> /sale
    // promo[1] = "New Fashion Collection" -> /new-in
    final destinations = <String>['/new-in', '/sale'];

    return Row(
      spacing: 10,
      children: List.generate(promos.take(2).length, (i) {
        return Expanded(
          child: promo(promos[i], destinations[i % destinations.length]),
        );
      }),
    );
  }

  Widget promo(Promo item, String route) {
    return GestureDetector(
      onTap: () {
        context.go(route);
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            Image.asset(
              item.imagePath,
              height: 110,
              width: double.infinity,
              fit: BoxFit.fill,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 110,
                color: Colors.grey.shade300,
                child: const Icon(Icons.image_not_supported, size: 40),
              ),
            ),
            // Optional overlay so the card looks tappable
            Positioned.fill(
              child: Container(color: Colors.black.withValues(alpha: 0.05)),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildTitle(String text, {VoidCallback? onViewAll}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        if (onViewAll != null)
          TextButton(
            onPressed: onViewAll,
            child: const Text(
              'View All >> ',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xff6c8855), // Matches your theme color
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  final ScrollController _categoryController = ScrollController();
  bool _showCategoryLeft = false;
  bool _showCategoryRight = false;

  void _scrollCategoryLeft() {
    final width = MediaQuery.of(context).size.width;

    _categoryController.animateTo(
      (_categoryController.offset - width * 0.6).clamp(
        0.0,
        _categoryController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _scrollCategoryRight() {
    final width = MediaQuery.of(context).size.width;

    _categoryController.animateTo(
      (_categoryController.offset + width * 0.6).clamp(
        0.0,
        _categoryController.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  Widget buildCategories() {
    if (categories.isEmpty) {
      return const CommonError(
        height: 240,
        title: 'Failed to load Categories',
        message: 'No Categories available or connection timeout.',
        onRetry: null, // You can pass loadHome here
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_categoryController.hasClients) return;

          final position = _categoryController.position;

          final canScroll = position.maxScrollExtent > 0;

          if (mounted) {
            setState(() {
              _showCategoryLeft = position.pixels > 0;
              _showCategoryRight = canScroll;
            });
          }
        });

        return SizedBox(
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Category List
              ListView.builder(
                controller: _categoryController,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final item = categories[index];
                  return Container(
                    width: 90,
                    margin: const EdgeInsets.only(right: 0),
                    child: Column(
                      children: [
                        Container(
                          height: 90,
                          width: 80,
                          decoration: BoxDecoration(
                            color: const Color(0xffF3F3F3),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            // onTap: () {
                            //   Navigator.push(
                            //     context,
                            //     PageRouteBuilder(
                            //       pageBuilder:
                            //           (
                            //             context,
                            //             animation,
                            //             secondaryAnimation,
                            //           ) => ProductDetailPage(
                            //             productId: item.categoryId,
                            //           ),
                            //       transitionDuration: Duration.zero,
                            //       reverseTransitionDuration: Duration.zero,
                            //     ),
                            //   );
                            // },
                            onTap: () {
                               debugPrint('HOME CATEGORY CLICK: /category/${item.categoryId}?name=${Uri.encodeComponent(item.categoryName)}&image=${Uri.encodeComponent(item.photoPath)}');
                              context.go(
                                '/category/${item.categoryId}?name=${Uri.encodeComponent(item.categoryName)}',
                              );
                            },
                            child: AppImage(
                              imageUrl: item.photoPath,
                              height: 90,
                              width: 80,
                              fit: BoxFit.cover,
                              borderRadius: 12,
                            ),
                          ),
                        ),

                        const SizedBox(height: 5),
                        GestureDetector(
                          onTap: () {
                            context.go(
                              '/category/${item.categoryId}?name=${Uri.encodeComponent(item.categoryName)}',
                            );
                          },
                          child: Text(
                            item.categoryName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xff6c8855),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              // Left Arrow
              if (_showCategoryLeft)
                Positioned(
                  left: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      color: Colors.black,
                      icon: const Icon(Icons.chevron_left, size: 35),
                      onPressed: _scrollCategoryLeft,
                    ),
                  ),
                ),

              // Right Arrow
              if (_showCategoryRight)
                Positioned(
                  right: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      color: Colors.black,
                      icon: const Icon(Icons.chevron_right, size: 35),
                      onPressed: _scrollCategoryRight,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget buildProducts() {
    if (products.isEmpty) {
      return const CommonError(
        height: 240,
        title: 'Failed to load products',
        message: 'No products available or connection timeout.',
        onRetry: null, // You can pass loadHome here
      );
    }

    final int totalProducts = products.length;
    final int totalPages = (totalProducts / _itemsPerPage).ceil();

    // Guard against invalid page after data changes
    final int currentPage = _currentPage.clamp(
      1,
      totalPages == 0 ? 1 : totalPages,
    );

    final int startIndex = (currentPage - 1) * _itemsPerPage;
    final int endIndex = startIndex + _itemsPerPage > totalProducts
        ? totalProducts
        : startIndex + _itemsPerPage;

    final List<Product> pageProducts = products.sublist(startIndex, endIndex);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 0.5),
          child: Text(
            'Showing ${startIndex + 1}–$endIndex of $totalProducts products',
            style: TextStyle(fontSize: 13, color: Colors.grey[600]),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: pageProducts.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: mobile(context)
                ? 2
                : 5, // Adjust count based on screen
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 220,
          ),
          itemBuilder: (context, index) {
            final p = pageProducts[index];
            // final isFav = _favoriteProductIds.contains(p.productId);

            return Card(
              elevation: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Consumer<AuthService>(
                      builder: (context, authService, child) {
                        final isLoggedIn = authService.isLoggedIn;
                        final currentUserId = authService.currentUser?.id;

                        // 1. If not logged in, just show the image
                        if (!isLoggedIn || currentUserId == null) {
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(8),
                                ),
                                child: AppImage(
                                  imageUrl: p.image,
                                  height: 120,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  borderRadius: 12,
                                ),
                              ),
                            ],
                          );
                        }

                        // 2. If logged in, fetch the owner ID
                        return FutureBuilder<int?>(
                          // Use read to prevent unnecessary rebuilds
                          future: context.read<ApiService>().getProductOwnerId(
                            p.productId,
                          ),
                          builder: (context, snapshot) {
                            // DEBUG PRINT (Look at your console)
                            // print('Product ID: ${p.productId} | API Owner ID: ${snapshot.data} | Current User ID: $currentUserId');

                            // 3. Compare as Strings to prevent int vs string mismatch
                            final isOwner =
                                snapshot.hasData &&
                                snapshot.data.toString() ==
                                    currentUserId.toString();

                            return Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(8),
                                  ),
                                  child: AppImage(
                                    imageUrl: p.image,
                                    height: 120,
                                    width: double.infinity,
                                    fit: BoxFit.cover,
                                    borderRadius: 12,
                                  ),
                                ),

                                // 4. Show menu if verified owner
                                if (isOwner)
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: PopupMenuButton<String>(
                                      tooltip: 'Product options',
                                      padding: EdgeInsets.zero,
                                      iconSize: mobile(context) ? 18 : 22,
                                      icon: Icon(
                                        Icons.more_vert,
                                        color: Colors.black87,
                                        size: mobile(context) ? 18 : 22,
                                      ),
                                      color: Colors.white,
                                      elevation: 4,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      onSelected: (value) {
                                        if (value == 'edit') {
                                          editProduct(p);
                                        } else if (value == 'delete') {
                                          deleteProduct(p);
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
                                                style: TextStyle(
                                                  color: Colors.red,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      p.productName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        // Price
                        Flexible(
                          child: Text(
                            '${NumberFormat('#,##0').format(p.price)} MMK',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        // Rating
                        // Row(
                        //   mainAxisSize: MainAxisSize.min,
                        //   children: List.generate(
                        //     5,
                        //     (i) => Icon(
                        //       Icons.star,
                        //       size: 12,
                        //       color: i < p.rating.round()
                        //           ? Colors.amber
                        //           : Colors.grey,
                        //     ),
                        //   ),
                        // ),
                      ],
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        // VIEW DETAILS BUTTON
                        Expanded(
                          child: SizedBox(
                            height: 30,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.orange,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: () {
                                context.go('/product/${p.productId}');
                              },
                              child: const Text(
                                "View Details",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(width: 4),

                        // FAVORITE BUTTON
                        Consumer<AuthService>(
                          builder: (context, authService, child) {
                            final isFav = authService.isFavorite(p.productId);

                            return SizedBox(
                              width: 32,
                              height: 30,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                splashRadius: 18,
                                icon: Icon(
                                  isFav
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: 20,
                                  color: isFav
                                      ? Colors.red
                                      : Colors.grey.shade700,
                                ),
                                onPressed: () async {
                                  // 1) Not logged in → prompt to log in
                                  await FavoriteHelper.toggleFavorite(
                                    context,
                                    productId: p.productId,
                                    isCurrentlyFavorite: isFav,
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        _buildPagination(),
      ],
    );
  }

  Widget _buildPagination() {
    final int total = totalPages;
    if (products.isEmpty || total <= 1) {
      return const SizedBox.shrink();
    }

    final pages = _visiblePageNumbers(current: _currentPage, total: total);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // <
          _pageArrow(
            icon: Icons.chevron_left,
            enabled: _currentPage > 1,
            onTap: () => setState(() => _currentPage--),
          ),
          const SizedBox(width: 4),

          // 1 2 3 ... N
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
                    setState(() => _currentPage = page);
                  }
                },
                child: Container(
                  width: 40,
                  height: 32,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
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

          // >
          _pageArrow(
            icon: Icons.chevron_right,
            enabled: _currentPage < total,
            onTap: () => setState(() => _currentPage++),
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

  /// Builds [1, 2, 3, null, 11] where null = "..."
  List<int?> _visiblePageNumbers({required int current, required int total}) {
    if (total <= 7) {
      return List<int?>.generate(total, (i) => i + 1);
    }

    final Set<int> set = {1, total, current};

    for (int i = current - 1; i <= current + 1; i++) {
      if (i >= 1 && i <= total) set.add(i);
    }

    // Near start: 1 2 3 4 ... last
    if (current <= 3) {
      set.addAll([1, 2, 3, 4]);
    }
    // Near end: 1 ... last-3 last-2 last-1 last
    if (current >= total - 2) {
      set.addAll([total - 3, total - 2, total - 1, total]);
    }

    final sorted = set.where((p) => p >= 1 && p <= total).toList()..sort();

    final List<int?> result = [];
    int? prev;
    for (final p in sorted) {
      if (prev != null && p - prev > 1) {
        result.add(null); // ellipsis
      }
      result.add(p);
      prev = p;
    }
    return result;
  }

  void editProduct(Product product) {
    debugPrint('');
    debugPrint('==============================================');
    debugPrint('EDIT PRODUCT');
    debugPrint('Product ID: ${product.productId}');
    debugPrint('Product Name: ${product.productName}');
    debugPrint('==============================================');

    final id = product.productId;
    if (id == null) {
      debugPrint('Cannot edit: productId is null');
      return;
    }

    // Use GoRouter instead of Navigator.push
    context.go('/sell?productId=$id');
  }

  Future<void> deleteProduct(Product product) async {
    final productId = product.productId;

    if (productId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot delete this product: missing product ID.'),
        ),
      );
      return;
    }

    // 1. Show confirmation dialog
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

    // 2. Show loading state (Optional, but good UX)
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
            SizedBox(width: 12),
            Text('Deleting product...'),
          ],
        ),
        duration: Duration(seconds: 10), // Will be replaced
      ),
    );

    // 3. Call the API
    final apiService = context.read<ApiService>();
    final isDeleted = await apiService.deleteProductFromServer(productId);

    if (!mounted) return;

    // 4. Remove the loading snackbar
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (isDeleted) {
      // 5. Success: Update UI
      setState(() {
        products.removeWhere((item) => item.productId == productId);

        // Adjust pagination if the current page is now empty
        if (_currentPage > totalPages) {
          _currentPage = totalPages;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product deleted successfully.'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      // 6. Failure: Show error
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to delete product. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<Uint8List?> _fetchAuthenticatedImage(String url) async {
    try {
      final client = kIsWeb
          ? (BrowserClient()..withCredentials = true)
          : http.Client();
      final response = await client.get(Uri.parse(url));
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      debugPrint('Image fetch error: $e');
    }
    return null;
  }

  Widget buildRecommendedProducts() {
    if (recommendedProducts.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Update arrow visibility when the list changes
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_recommendedController.hasClients) return;

          final position = _recommendedController.position;
          final canScroll = position.maxScrollExtent > 0;

          if (mounted) {
            setState(() {
              _showRecommendedLeft = position.pixels > 0;
              _showRecommendedRight = canScroll;
            });
          }
        });

        return SizedBox(
          height: 150, //  INCREASED HEIGHT for better card view
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Product List
              ListView.builder(
                controller: _recommendedController,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: recommendedProducts.length,
                itemBuilder: (context, index) {
                  final p = recommendedProducts[index];
                  return Container(
                    width: 90, // INCREASED WIDTH
                    margin: const EdgeInsets.only(right: 12),
                    child: Card(
                      elevation: 2,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // IMAGE
                          AppImage(
                            imageUrl: p.image,
                            height: 90,
                            width: 80,
                            fit: BoxFit.cover,
                          ),
                          // INFO
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    p.productName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    '${NumberFormat('#,##0').format(p.price)} MMK',
                                    style: const TextStyle(
                                      color: Color(0xFF2B6E3B),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                    maxLines: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // LEFT ARROW
              if (_showRecommendedLeft)
                Positioned(
                  left: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      color: Colors.black,
                      icon: const Icon(Icons.chevron_left, size: 35),
                      onPressed: _scrollRecommendedLeft,
                    ),
                  ),
                ),

              // RIGHT ARROW
              if (_showRecommendedRight)
                Positioned(
                  right: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.white,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      color: Colors.black,
                      icon: const Icon(Icons.chevron_right, size: 35),
                      onPressed: _scrollRecommendedRight,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
