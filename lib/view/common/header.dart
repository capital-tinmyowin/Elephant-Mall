import 'package:elephant_mall/services/auth_service.dart';
import 'package:elephant_mall/view/recommand.dart';
import 'package:go_router/go_router.dart';
import '../profile.dart';
import 'package:elephant_mall/view/category_page.dart';
import 'package:elephant_mall/view/favourite_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../home.dart';
import '../sell.dart';
import '../login.dart';
import '../new_in.dart';
import '../sellernew.dart';
import '../sale.dart';
import '../myListing.dart';

class CommonHeader extends StatefulWidget {
  final bool showMobileHeader;

  const CommonHeader({super.key, this.showMobileHeader = false});

  @override
  State<CommonHeader> createState() => _CommonHeaderState();
}

class _CommonHeaderState extends State<CommonHeader> {
  bool _isMenuOpen = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose(); // Dispose it
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uri = GoRouterState.of(context).uri;
    if (uri.path == '/search') {
      final q = uri.queryParameters['q'] ?? '';
      if (_searchController.text != q) {
        _searchController.text = q;
      }
    }
  }

  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 800;
    final authService = context.watch<AuthService>();
    final isLoggedIn = authService.isLoggedIn;
    if (isMobile) {
      if (!widget.showMobileHeader) {
        return const SizedBox.shrink();
      }

      return _buildMobileHeader();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,

        border: Border(
          bottom: BorderSide(color: Colors.grey.shade300, width: 1),
        ),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 1250;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              /// FIRST ROW
              SizedBox(
                height: 70,
                child: Row(
                  children: [
                    if (!isCompact)
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _menuItem(context, "HOME", const HomePage()),
                              _menuItem(
                                context,
                                "CATEGORIES",
                                const CategoryPage(),
                              ),
                              _menuItem(context, "SALE", const SalePage()),
                              _menuItem(context, "NEW IN", const NewInPage()),
                              if (isLoggedIn)
                                _menuItem(
                                  context,
                                  "FOR YOU",
                                  const RecommendedPage(),
                                ),
                              // _menuItem(
                              //   context,
                              //   "ABOUT US",
                              //   const SellerStorePage(sellerId: 1),
                              // ),
                            ],
                          ),
                        ),
                      )
                    else ...[
                      IconButton(
                        icon: Icon(
                          _isMenuOpen ? Icons.close : Icons.menu,
                          size: 30,
                        ),
                        onPressed: () {
                          setState(() {
                            _isMenuOpen = !_isMenuOpen;
                          });
                        },
                      ),

                      const Spacer(),
                    ],

                    if (!isCompact) const SizedBox(width: 15),

                    SizedBox(
                      width: 300,
                      height: 42,
                      child: TextField(
                        controller: _searchController,
                        textAlignVertical: TextAlignVertical.center,
                        onSubmitted: (value) {
                          final trimmed = value.trim();
                          if (trimmed.isEmpty) return;

                          // Record search
                          final authService = Provider.of<AuthService>(
                            context,
                            listen: false,
                          );
                          authService.recordUserSearch(trimmed);

                          // Build relatedPage/queryParams (same as before)
                          final currentUri = GoRouterState.of(context).uri;
                          final currentPath = currentUri.path;
                          String relatedPage = 'Home';
                          String queryParams = '';

                          if (currentPath == '/search') {
                            relatedPage =
                                currentUri.queryParameters['page'] ?? 'Home';
                            final existingCatId =
                                currentUri.queryParameters['categoryId'];
                            if (existingCatId != null) {
                              queryParams = '&categoryId=$existingCatId';
                            }
                          } else if (currentPath == '/category') {
                            relatedPage = 'Categories';
                          } else if (currentPath.startsWith('/category/')) {
                            relatedPage = 'CategoryDetails';
                            final segs = currentPath.split('/');
                            if (segs.length > 2)
                              queryParams = '&categoryId=${segs[2]}';
                          } else if (currentPath == '/sale') {
                            relatedPage = 'Sale';
                          } else if (currentPath == '/new-in') {
                            relatedPage = 'NewIn';
                          } else if (currentPath == '/favourites') {
                            relatedPage = 'Favorites';
                          } else if (currentPath == '/foryou') {
                            relatedPage = 'ForYou';
                          }

                          FocusScope.of(context).unfocus();

                          // IMPORTANT: use go() so the route is fully replaced and
                          // SearchPage.didUpdateWidget runs when q changes.
                          final newLocation =
                              '/search?q=${Uri.encodeComponent(trimmed)}&page=$relatedPage$queryParams';

                          // If we're already on /search with the exact same q, force a refresh:
                          if (currentPath == '/search' &&
                              currentUri.queryParameters['q'] == trimmed) {
                            // Trigger a re-fetch by navigating away and back, or just call go() which
                            // may not rebuild since params are identical. To force, we can use a
                            // ValueKey on SearchPage or just push a replacement with a nonce.
                            // Simpler: just call context.go with the same location; SearchPage
                            // will be rebuilt because GoRouter creates a new widget.
                          }
                          context.go(newLocation);
                        },
                        decoration: InputDecoration(
                          hintText: "Search",
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 15),

                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC77C2E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () {
                        context.go('/sell');
                      },
                      child: const Text("SELL ITEMS"),
                    ),

                    const SizedBox(width: 10),

                    IconButton(
                      icon: const Icon(Icons.favorite_border, size: 28),
                      onPressed: () {
                        if (!isLoggedIn) {
                          _showLoginRequiredDialog(context);
                          return;
                        }
                        context.go('/favourites');
                      },
                    ),

                    const SizedBox(width: 10),
                    if (!isLoggedIn)
                      GestureDetector(
                        onTap: () => context.go('/login'),
                        child: const Text(
                          "Sign In",
                          style: TextStyle(
                            color: Color(0xff2f6b2f),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    const SizedBox(width: 10),
                    // PROFILE BUTTON - Shows Login/Logout based on state
                    if (isLoggedIn) _buildProfileButton(context, true),
                  ],
                ),
              ),

              if (isCompact && _isMenuOpen)
                Container(
                  width: double.infinity,
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _menuItem(context, "HOME", const HomePage()),
                      _menuItem(context, "CATEGORIES", const CategoryPage()),
                      _menuItem(context, "SALE", const SalePage()),
                      _menuItem(context, "NEW IN", const NewInPage()),
                      _menuItem(
                        context,
                        "MY FAVOURITES",
                        const MyFavouritePage(),
                      ),
                      if (isLoggedIn)
                        _menuItem(context, "FOR YOU", const RecommendedPage()),
                      // _menuItem(context, "ABOUT US", const NewSellerPage()),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  bool isCurrentPage(String menuName) {
    final currentRoute = GoRouterState.of(context).uri.path;

    switch (currentRoute) {
      case "/":
      case "/home":
        return menuName == "HOME";

      case "/category":
        return menuName == "CATEGORIES";

      case "/sale":
        return menuName == "SALE";

      case "/new-in":
        return menuName == "NEW IN";
      case "/foryou":
        return menuName == "FOR YOU";

      // case "/about":
      //   return menuName == "ABOUT US";

      default:
        return false;
    }
  }

  Widget _buildMobileHeader() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        children: [
          // ELEPHANT MALL LOGO
          SizedBox(
            height: 45,
            child: Image.asset(
              "images/logo.png",
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return const Text(
                  "Elephant Mall",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                );
              },
            ),
          ),

          const SizedBox(height: 5),

          // SEARCH INPUT
          SizedBox(
            height: 38,
            child: TextField(
              decoration: InputDecoration(
                hintText: "Search in Elephant Mall",
                hintStyle: const TextStyle(fontSize: 12, color: Colors.grey),
                prefixIcon: const Icon(
                  Icons.search,
                  size: 20,
                  color: Colors.grey,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 0,
                  horizontal: 10,
                ),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: Colors.grey.shade400),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: Colors.grey.shade400),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: Color(0xFFC77C2E)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileButton(BuildContext context, bool isLoggedIn) {
    return GestureDetector(
      onTap: () {
        if (isLoggedIn) {
          // Show logout dialog
          _showLogoutDialog(context);
        } else {
          // Navigate to login page
          context.go('/login');
        }
      },
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isLoggedIn
              ? const Color(0xFF2B6E3B).withOpacity(0.1)
              : Colors.transparent,
        ),
        child: Stack(
          children: [
            const Icon(Icons.person_outline, size: 28),
            if (isLoggedIn)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============= LOGOUT DIALOG =============
  void _showLogoutDialog(BuildContext context) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final user = authService.currentUser;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Account',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ' ${user?.fullName ?? user?.username ?? 'User'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              user?.email ?? '',
              style: TextStyle(fontSize: 14, color: Colors.grey[600]),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            _buildLogoutMenuItem(
              icon: Icons.person_outline,
              title: 'Profile',
              onTap: () {
                Navigator.pop(context);
                // Navigate to profile
                context.go('/profile');
              },
            ),
            _buildLogoutMenuItem(
              icon: Icons.favorite_border,
              title: 'My Favorites',
              onTap: () {
                Navigator.pop(context);
                // Navigate to favorites
                context.go('/favourites');
              },
            ),
            _buildLogoutMenuItem(
              icon: Icons.shopping_bag_outlined,
              title: 'My Listings',
              onTap: () {
                Navigator.pop(context);
                if (user == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Please login first.")),
                  );
                  return;
                }
                context.go(
                  '/my-store/${user.id}?name=${Uri.encodeComponent(user.username)}',
                );
              },
            ),
            const Divider(),
            _buildLogoutMenuItem(
              icon: Icons.logout,
              title: 'Logout',
              isDestructive: true,
              onTap: () async {
                Navigator.pop(context); // Close dialog

                await authService.logout(); // Clear session and cookies

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Logged out successfully'),
                      backgroundColor: Colors.green,
                      duration: Duration(seconds: 2),
                    ),
                  );
                  setState(() {});
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoutMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return ListTile(
      leading: Icon(
        icon,
        color: isDestructive ? Colors.red : Colors.grey[700],
        size: 22,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isDestructive ? Colors.red : Colors.black87,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
    );
  }

  // ============= LOGIN REQUIRED DIALOG =============
  void _showLoginRequiredDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Login Required'),
        content: const Text(
          'Please sign in to access this feature.',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.go('/login');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2B6E3B),
              foregroundColor: Colors.white,
            ),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _menuItem(BuildContext context, String text, Widget? page) {
    final bool isActive = isCurrentPage(text);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: InkWell(
        onTap: () async {
          // 1. Check session first
          final authService = Provider.of<AuthService>(context, listen: false);
          if (authService.isLoggedIn) {
            final isAlive = await authService.checkSessionStatus();
            if (!isAlive)
              return; // Will trigger the logout dialog automatically
          }

          // 2. Proceed to navigate
          if (_isMenuOpen) {
            setState(() {
              _isMenuOpen = false;
            });
          }
          if (page == null) return;

          String routeName;

          switch (text) {
            case "HOME":
              routeName = "/";
              break;

            case "CATEGORIES":
              routeName = "/category";
              break;

            case "SALE":
              routeName = "/sale";
              break;

            case "NEW IN":
              routeName = "/new-in";
              break;
            case "FOR YOU":
              routeName = "/foryou";
              break;
            // case "ABOUT US":
            //   routeName = "/about";
            //   break;

            default:
              routeName = "/";
          }

          // CHANGE pushReplacement TO push
          context.go(routeName);
        },

        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFFC77C2E) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isActive ? Colors.white : Colors.black,
            ),
          ),
        ),
      ),
    );
  }
} // <-- CLOSE CommonHeader HERE

// ===============================
// MOBILE BOTTOM MENU
// ===============================

class CommonBottomBar extends StatelessWidget {
  final int currentIndex;

  const CommonBottomBar({super.key, required this.currentIndex});
  void _showLoginRequiredDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Login Required'),
        content: const Text(
          'Please sign in to access this feature.',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.go('/login');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2B6E3B),
              foregroundColor: Colors.white,
            ),
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  }

  void _navigate(BuildContext context, int index) {
    if (index == currentIndex) return;
    final authService = Provider.of<AuthService>(context, listen: false);

    if ((index == 3 || index == 4) && !authService.isLoggedIn) {
      _showLoginRequiredDialog(context);
      return; // Stop navigation
    }
    String routeName;
    // Widget page;

    switch (index) {
      case 0:
        routeName = '/';
        break;

      case 1:
        routeName = '/category';
        break;

      case 2:
        routeName = '/sell';
        break;

      case 3:
        routeName = '/favourites';
        break;

      case 4:
        routeName = '/profile';
        break;

      default:
        return;
    }

    context.go(routeName);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthService>(
      builder: (context, authService, child) {
        return BottomNavigationBar(
          currentIndex: currentIndex,
          onTap: (index) => _navigate(context, index),
          type: BottomNavigationBarType.fixed,
          selectedItemColor: const Color(0xFFC77C2E),
          unselectedItemColor: const Color.fromARGB(255, 2, 2, 2),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined, size: 38),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.grid_view, size: 38),
              label: "Categories",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.add_circle, size: 45),
              label: "Sell",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.favorite_border, size: 38),
              label: "Favorite",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline, size: 38),
              label: "Profile",
            ),
          ],
        );
      },
    );
  }
}
