import 'dart:async';
import 'dart:convert';
import 'package:elephant_mall/services/Category_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/browser_client.dart' show BrowserClient;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../models/product.dart';

class AuthService extends ChangeNotifier {
  static const String _baseUrl = 'https://www.capital-sys.net/CKMMallAPI/api';
  //  Platform-aware HTTP client
  // Web: BrowserClient with cookies enabled
  // Mobile: standard http.Client (cookies handled manually if needed)
  final http.Client _client = kIsWeb
      ? (BrowserClient()..withCredentials = true)
      : http.Client();

  //  Cookie storage (mobile fallback — on web, browser handles it)
  String? _authCookie;
  String? get authCookie => _authCookie;

  // JWT from signup
  String? _token;
  String? get token => _token;

  User? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isLoggingOut = false;
  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  final Set<int> _favoriteProductIds = {};
  Set<int> get favoriteProductIds => _favoriteProductIds;

  bool isFavorite(int productId) => _favoriteProductIds.contains(productId);
  static const _kLoggedInKey = 'is_logged_in';
  static const _kUserIdKey = 'user_id';
  static const _kUserEmailKey = 'user_email';
  static const _kAuthCookieKey = 'auth_cookie';
  Timer? _sessionCheckTimer;
  static const Duration _sessionCheckInterval = Duration(seconds: 10);
  // void _addFavoriteId(int id) {
  //   _favoriteProductIds.add(id);
  //   notifyListeners();
  // }

  // void _removeFavoriteId(int id) {
  //   _favoriteProductIds.remove(id);
  //   notifyListeners();
  // }
  void _startSessionHeartbeat() {
    _stopSessionHeartbeat();
    _sessionCheckTimer = Timer.periodic(_sessionCheckInterval, (_) async {
      if (_currentUser == null) {
        _stopSessionHeartbeat();
        return;
      }
      await _checkSessionAlive();
    });
  }

  void _stopSessionHeartbeat() {
    _sessionCheckTimer?.cancel();
    _sessionCheckTimer = null;
  }

  /// Ping a lightweight protected endpoint.
  /// If it 401s, `_handleSessionExpired` fires and the header updates.
  Future<void> _checkSessionAlive() async {
    if (_currentUser == null) return;

    try {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (!kIsWeb && _authCookie != null) headers['Cookie'] = _authCookie!;

      final response = await _client
          .get(
            Uri.parse('$_baseUrl/productshowcase/GetFavouriteProductList'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 401) {
        debugPrint('[Heartbeat] 401 — session expired, logging out');
        await handleSessionExpired();
      }
      // 200 → still alive. Do nothing.
      // Other errors → ignore (network blip, don't kick user out).
    } catch (e) {
      // Network error → don't log the user out. Retry next tick.
      debugPrint('[Heartbeat] network error, will retry: $e');
    }
  }

  @override
  void dispose() {
    _stopSessionHeartbeat();
    super.dispose();
  }

  // ============= REGISTER =============
  Future<bool> register(
    String fullName,
    String email,
    String password, {
    String? username,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final generatedUsername = username ?? email.split('@').first;

      final response = await _client
          .post(
            Uri.parse('$_baseUrl/auth/SignUp/'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'username': generatedUsername,
              'email': email,
              'password': password,
              'fullName': fullName,
            }),
          )
          .timeout(const Duration(seconds: 15));

      print('Register status: ${response.statusCode}');
      print('Register body: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json.decode(response.body);
        final userId = data['userId'];
        final message = data['message']?.toString() ?? '';
        final isSuccess =
            userId != null && message.toLowerCase().contains('success');

        if (isSuccess) {
          _token = data['token'];
          final rawRole = data['name'] ?? data['userName'];
          final parsedRole = rawRole is List
              ? rawRole.join(', ')
              : rawRole?.toString();
          _currentUser = User(
            id: userId is int ? userId : int.tryParse(userId.toString()) ?? 0,
            username: data['userName'] ?? generatedUsername,
            email: data['email'] ?? email,
            fullName: fullName,
            role: parsedRole,
          );
          _isLoading = false;
          notifyListeners();
          await getUserFavorites();
          _startSessionHeartbeat();
          return true;
        } else {
          _errorMessage = message.isNotEmpty ? message : 'Registration failed';
          _isLoading = false;
          notifyListeners();
          return false;
        }
      } else {
        _errorMessage = 'Registration failed: ${response.statusCode}';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = 'Network error: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============= LOGIN =============
  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _client
          .post(
            Uri.parse('$_baseUrl/auth/login-web'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'Email': email, 'Password': password, 'token': _token ?? ''},
          )
          .timeout(const Duration(seconds: 15));

      print('Login status: ${response.statusCode}');
      print('Login headers: ${response.headers}');
      print('Login body: ${response.body}');

      if (response.statusCode == 200) {
        //  On mobile (not web), capture Set-Cookie manually
        if (!kIsWeb) {
          final setCookie = response.headers['set-cookie'];
          if (setCookie != null && setCookie.isNotEmpty) {
            _authCookie = setCookie.split(';').first.trim();
            print(' Captured cookie: $_authCookie');
          }
        }

        final data = json.decode(response.body);
        final loginId = data['loginID'];
        final message = data['message']?.toString() ?? '';
        final isSuccess =
            loginId != null && message.toLowerCase().contains('success');

        if (isSuccess) {
          final rawRole = data['name'] ?? data['userName'];
          final parsedRole = rawRole is List
              ? rawRole.join(', ')
              : rawRole?.toString();
          _currentUser = User(
            id: loginId is int
                ? loginId
                : int.tryParse(loginId.toString()) ?? 0,
            username: email.split('@').first,
            email: email,
            fullName: data['name'] ?? '',
            role: parsedRole,
          );
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_kLoggedInKey, true);
          await prefs.setInt(_kUserIdKey, _currentUser!.id);
          await prefs.setString(_kUserEmailKey, email);
          await prefs.setString(
            'user_role',
            parsedRole ?? '',
          ); // Always save, even if empty
          await prefs.setString('user_name', data['name'] ?? '');
          if (_authCookie != null) {
            await prefs.setString(_kAuthCookieKey, _authCookie!);
          }
          _isLoading = false;
          notifyListeners();
          ApiService.setAuthCookie('is_logged_in_marker');
          // Pre-load favourites so the button state is correct on any screen
          await _syncUserRoleFromProfile();
          await getUserFavorites();
          _startSessionHeartbeat();
          return true;
        } else {
          _errorMessage = 'Login failed';
          _isLoading = false;
          notifyListeners();
          return false;
        }
      } else if (response.statusCode == 401) {
        _errorMessage = 'Invalid email or password';
        _isLoading = false;
        notifyListeners();
        return false;
      } else {
        _errorMessage = 'Login failed: ${response.statusCode}';
        _isLoading = false;
        notifyListeners();
        return false;
      }
    } catch (e) {
      _errorMessage = 'Network error: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============= LOGOUT =============
  Future<void> logout() async {
    await _doLogout(notifyBackend: true);
  }

  /// Internal: called both by user-initiated logout and by 401 handlers.
  /// When triggered by a 401, we skip the backend call (session is already dead).
  Future<void> _doLogout({required bool notifyBackend}) async {
    if (_isLoggingOut) return; // prevent double execution from concurrent 401s
    _isLoggingOut = true;

    try {
      _stopSessionHeartbeat();
      // 1) Tell the backend (best-effort, non-blocking on failure)
      if (notifyBackend) {
        try {
          await _client
              .post(Uri.parse('$_baseUrl/auth/logout-web'))
              .timeout(const Duration(seconds: 10));
        } catch (e) {
          debugPrint('Backend logout failed (ignored): $e');
        }
      }

      // 2) Wipe local state IMMEDIATELY so the header flips to "Sign In"
      _currentUser = null;
      _token = null;
      _authCookie = null;
      _favoriteProductIds.clear();
      ApiService.setAuthCookie(null);
      notifyListeners(); // <-- header rebuilds NOW

      // 3) Wipe persistent storage (await AFTER notify so UI updates fast)
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kLoggedInKey);
      await prefs.remove(_kUserIdKey);
      await prefs.remove(_kUserEmailKey);
      await prefs.remove(_kAuthCookieKey);
      await prefs.remove('user_role');
      // No second notify needed — nothing visually changed since step 2.
    } finally {
      _isLoggingOut = false;
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> handleSessionExpired() async {
    debugPrint('[AuthService] Session expired — auto logout');
    await _doLogout(notifyBackend: false);
  }

  Future<void> _handleSessionExpired() => handleSessionExpired();

  // ============= FAVORITES =============
  Future<Map<String, dynamic>?> getProductDetail(int id) async {
    try {
      final response = await _client
          .get(
            Uri.parse('$_baseUrl/Product/GetProductByProductID/$id'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 30));

      // print('📡 Product detail status: ${response.statusCode}');
      // print('📡 Product detail body: ${response.body}');
      if (response.statusCode == 401) {
        await _handleSessionExpired();
        return null;
      }
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) return data;
        if (data is List && data.isNotEmpty) {
          return data.first as Map<String, dynamic>;
        }
      }
      _errorMessage = 'Product detail failed (${response.statusCode})';
      notifyListeners();
      return null;
    } catch (e) {
      _errorMessage = 'Network error: $e';
      notifyListeners();
      return null;
    }
  }

  Future<List<Product>> getUserFavorites() async {
    if (_currentUser == null) {
      _favoriteProductIds.clear();
      notifyListeners();
      return [];
    }

    try {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }
      final response = await _client
          .get(
            Uri.parse('$_baseUrl/productshowcase/GetFavouriteProductList'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 5));

      // print('=== FAVORITES DEBUG ===');
      // print('Status: ${response.statusCode}');
      // print('Body: ${response.body}');
      // print('kIsWeb: $kIsWeb');
      // print('======================');

      if (response.statusCode == 401) {
        await _handleSessionExpired(); // Trigger logout
        return [];
      }
      if (response.statusCode == 200) {
        final dynamic data = json.decode(response.body);

        List<dynamic> items = [];
        if (data is List) {
          items = data; // ← your case
        } else if (data is Map<String, dynamic>) {
          if (data['data'] is List) {
            items = data['data'];
          } else if (data['favorites'] is List) {
            items = data['favorites'];
          }
        }

        final products = items.whereType<Map<String, dynamic>>().map((json) {
          // 1. Extract categoryId (e.g., "9,10")
          final rawCatId = json['categoryId']?.toString() ?? '';

          // 2. Create the product from JSON
          final p = Product.fromJson(json);

          // 3. If the product category is empty, try to find the name
          if (p.category.isEmpty && rawCatId.isNotEmpty) {
            // Here we need the ApiService categories.
            // Since we can't easily access it, we will resolve this in the UI.
            // For now, we will pass the rawCatId to a temporary variable
            // (You might need to update your Product model to accept a list of IDs).
          }

          return p;
        }).toList();

        // FIX: Update the cached IDs so the Home page hearts turn red!
        _favoriteProductIds.clear();
        for (var p in products) {
          _favoriteProductIds.add(p.productId);
        }
        notifyListeners(); // Notify UI to update

        return products;
      }
      //  Show exact backend message + status code inline
      String backendMsg = '';
      try {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          backendMsg =
              (body['message'] ??
                      body['title'] ??
                      body['error'] ??
                      body['detail'] ??
                      '')
                  .toString();
        }
      } catch (_) {}

      _errorMessage = backendMsg.isNotEmpty
          ? '$backendMsg (${response.statusCode})'
          : 'Request failed (${response.statusCode})';

      notifyListeners();
      return [];
    } catch (e) {
      _errorMessage = 'Network error: $e';
      notifyListeners();
      return [];
    }
  }

  Future<bool> addFavorite(int productId) async {
    if (_currentUser == null) {
      _errorMessage = 'Please login first';
      notifyListeners();
      return false;
    }

    try {
      final headers = <String, String>{
        'Content-Type': 'application/x-www-form-urlencoded',
      };
      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }

      final response = await _client
          .post(
            Uri.parse(
              'https://www.capital-sys.net/CKMMallAPI/api/UserAction/addFavourite/$productId',
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 401) {
        await handleSessionExpired();
        _errorMessage = 'Session has expired (401)';
        return false;
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        _favoriteProductIds.add(productId);
        notifyListeners();
        return true;
      }

      print('Add favorite status: ${response.statusCode}');
      print('Add favorite body: ${response.body}');

      //  Show exact backend message + status code inline
      String backendMsg = '';
      try {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          backendMsg =
              (body['message'] ??
                      body['title'] ??
                      body['error'] ??
                      body['detail'] ??
                      '')
                  .toString();
        }
      } catch (_) {}

      _errorMessage = backendMsg.isNotEmpty
          ? 'Failed to add favorite : $backendMsg (${response.statusCode})'
          : 'Failed to add favorite (${response.statusCode})';

      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Network error: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeFavorite(int productId) async {
    if (_currentUser == null) {
      _errorMessage = 'Please login first';
      notifyListeners();
      return false;
    }

    try {
      final uri = Uri.parse('$_baseUrl/UserAction/removeFavourite/$productId');
      final headers = <String, String>{};
      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }

      debugPrint('========== REMOVE FAVOURITE REQUEST ==========');
      debugPrint('URL: $uri');
      debugPrint('Method: POST');
      debugPrint('Headers: $headers');
      debugPrint('kIsWeb: $kIsWeb');
      debugPrint('authCookie: $_authCookie');
      debugPrint('==============================================');

      final response = await _client
          .delete(uri, headers: headers)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 401) {
        await handleSessionExpired();
        _errorMessage = 'Your session has expired. Please log in again.';
        return false;
      }
      debugPrint('========== REMOVE FAVOURITE RESPONSE ==========');
      debugPrint('Status: ${response.statusCode}');
      debugPrint('Headers: ${response.headers}');
      debugPrint('Body: ${response.body}');
      debugPrint('===============================================');

      if (response.statusCode == 200 || response.statusCode == 201) {
        _favoriteProductIds.remove(productId);
        notifyListeners();
        return true;
      }

      // Extract the backend's actual error message
      String backendMsg = '';
      try {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          backendMsg =
              (body['message'] ??
                      body['title'] ??
                      body['error'] ??
                      body['detail'] ??
                      '')
                  .toString();
        }
      } catch (_) {}

      _errorMessage = backendMsg.isNotEmpty
          ? '$backendMsg (${response.statusCode})'
          : 'Remove failed (${response.statusCode})';
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Network error: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> _syncUserRoleFromProfile() async {
    if (_currentUser == null) return;

    try {
      final response = await _client
          .get(
            Uri.parse('$_baseUrl/User/profile'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        String? parsedRole;
        // The profile response has "name": "Administrator"
        final rawRole = data['role'];
        if (rawRole is List) {
          parsedRole = rawRole.join(', ').trim();
        } else if (rawRole is String && rawRole.trim().isNotEmpty) {
          parsedRole = rawRole.trim();
        } else {
          // Fallback to 'name' ONLY if it's a real string
          final rawName = data['name'];
          if (rawName is String && rawName.trim().isNotEmpty) {
            parsedRole = rawName.trim();
          }
        }
        final userName = data['name'] ?? data['userName'] ?? '';
        final effectiveRole = (parsedRole == null || parsedRole.isEmpty)
            ? _currentUser!
                  .role // keep whatever we had
            : parsedRole;
        _currentUser = User(
          id: _currentUser!.id,
          username: _currentUser!.username,
          email: _currentUser!.email,
          fullName: userName,
          role: effectiveRole, // Now it will be "Administrator"
        );

        // Save the new role to prefs
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_role', effectiveRole ?? '');
        await prefs.setString('user_name', userName);
        debugPrint('[_syncUserRoleFromProfile] role = $effectiveRole');
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Failed to sync role from profile: $e');
    }
  }

  Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();

    final loggedIn = prefs.getBool(_kLoggedInKey) ?? false;
    if (!loggedIn) return false;

    final userId = prefs.getInt(_kUserIdKey);
    final email = prefs.getString(_kUserEmailKey) ?? '';
    final savedRole = prefs.getString('user_role');
    final savedName = prefs.getString('user_name') ?? '';
    if (userId == null) return false;
    // restore mobile cookie
    if (!kIsWeb) {
      _authCookie = prefs.getString(_kAuthCookieKey);
    }

    _currentUser = User(
      id: userId,
      username: email.split('@').first,
      email: email,
      fullName: savedName,
      role: savedRole,
    );
    // now actually rehydrate favorites from the server
    await _syncUserRoleFromProfile();
    await getUserFavorites();
    if (_currentUser == null) {
      // Cookie was stale. We're now logged out. Nothing to restore.
      debugPrint('[AuthService] restoreSession: cookie stale, logged out');
      return false;
    }
    // Valid session — notify the header now.
    notifyListeners();
    _startSessionHeartbeat();
    return true;
  }

  Future<Map<String, dynamic>?> getSellerProfileDetail(int sellerId) async {
    try {
      final response = await _client
          .get(
            Uri.parse('$_baseUrl/User/getuserprofiledetail/$sellerId'),
            headers: {'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) return data;
        if (data is List && data.isNotEmpty)
          return data.first as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching seller profile detail: $e');
      return null;
    }
  }

  Future<http.Response> postAction(Uri url) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (!kIsWeb && _authCookie != null) headers['Cookie'] = _authCookie!;
    return await _client.post(url, headers: headers);
  }

  Future<http.Response> deleteAction(Uri url) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (!kIsWeb && _authCookie != null) headers['Cookie'] = _authCookie!;
    return await _client.delete(url, headers: headers);
  }

  Future<Map<String, dynamic>?> performSearch({
    required String query,
    required String relatedPage,
    String? categoryId,
  }) async {
    try {
      final encodedQuery = Uri.encodeComponent(query);

      // Build URL
      String urlStr =
          '$_baseUrl/Search/Search?searchData=$encodedQuery&relatedPage=$relatedPage';
      if (categoryId != null && categoryId.isNotEmpty) {
        urlStr += '&categoryId=$categoryId';
      }

      final url = Uri.parse(urlStr);

      // Build Headers
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }

      print('--- SEARCH REQUEST ---');
      print('URL: $url');

      // 👇 THE CRITICAL FIX FOR WEB COOKIES 👇
      http.Response response;
      if (kIsWeb) {
        // Create a fresh BrowserClient just for this request to ensure cookies are sent
        final browserClient = BrowserClient();
        browserClient.withCredentials = true;

        response = await browserClient
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 15));
      } else {
        response = await _client
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 15));
      }

      print('--- SEARCH RESPONSE ---');
      print('Status: ${response.statusCode}');
      print('Body: ${response.body}');

      if (response.statusCode == 200) {
        return json.decode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('Search Error: $e');
      return null;
    }
  }

  Future<void> recordUserSearch(String searchTerm) async {
    // Don't record empty searches
    if (searchTerm.trim().isEmpty) return;

    try {
      final url = Uri.parse('$_baseUrl/Search/UserSearchValueRecord');

      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      // Mobile cookie fallback
      if (!kIsWeb && _authCookie != null) {
        headers['Cookie'] = _authCookie!;
      }

      final body = json.encode({"searchTerm": searchTerm.trim()});

      //  THE CRITICAL FIX FOR WEB COOKIES
      http.Response response;
      if (kIsWeb) {
        final browserClient = BrowserClient();
        browserClient.withCredentials = true;

        response = await browserClient
            .post(url, headers: headers, body: body)
            .timeout(const Duration(seconds: 10));
      } else {
        response = await _client
            .post(url, headers: headers, body: body)
            .timeout(const Duration(seconds: 10));
      }

      //  ONLY PRINT TO CONSOLE, NO UI CHANGES
      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint(' Search Recorded: ${response.body}');
      } else {
        debugPrint(
          ' Failed to record search. Status: ${response.statusCode}, Body: ${response.body}',
        );
      }
    } catch (e) {
      // Catch errors silently so it doesn't crash the search flow
      debugPrint(' Error recording search: $e');
    }
  }

  Future<bool> checkSessionStatus() async {
    if (_currentUser == null) return false;

    try {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (!kIsWeb && _authCookie != null) headers['Cookie'] = _authCookie!;

      final response = await _client
          .get(
            Uri.parse('$_baseUrl/productshowcase/GetFavouriteProductList'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 401) {
        await handleSessionExpired();
        return false;
      }
      return true;
    } catch (e) {
      return true; // Ignore network blips, don't kick user out for offline
    }
  }
}
