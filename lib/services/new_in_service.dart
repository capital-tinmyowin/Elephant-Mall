import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/new_in.dart';
import '../services/auth_service.dart';
import 'http_client/http_client_factory.dart';
import 'package:flutter/foundation.dart';

class CategoryOption {
  final String id;
  final String name;
  CategoryOption({required this.id, required this.name});
}

class NewInService {
  static const String _mockJson = '''
  [
    {
      "productCode": 1,
      "productName": "Men's Sneakers",
      "category": "Shoes",
      "price": 89.00,
      "rating": 4.5,
      "reviewCount": 24,
      "imagePath": "assets/man-sneaker.png",
      "isNew": true
    }
  ]
  ''';

  static const String _newInUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/productshowcase/GetNewProductList';

  static const String _saveRecentViewBaseUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/Trending/SaveRecentViewData';

  static const String _categoryUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/category/all';

  static const String _addFavBaseUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/UserAction/addFavourite';

  static const String _removeFavBaseUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/UserAction/removeFavourite';

  /// Creates an HTTP client for the current platform.
  ///
  /// Web: BrowserClient with credentials.
  /// Android/iOS: Normal HTTP client.
  http.Client _createClient() {
    return createHttpClient();
  }

  /// Adds authentication cookie for Android/iOS requests.
  ///
  /// BrowserClient handles cookies automatically on Web.
  Map<String, String> _headers({
    AuthService? authService,
    bool jsonContent = false,
  }) {
    final headers = <String, String>{'Accept': 'application/json'};

    if (jsonContent) {
      headers['Content-Type'] = 'application/json';
    }

    if (!kIsWeb &&
        authService?.authCookie != null &&
        authService!.authCookie!.isNotEmpty) {
      headers['Cookie'] = authService.authCookie!;
    }

    return headers;
  }

  // ============================================================
  // GET NEW IN PRODUCTS
  // ============================================================

  Future<List<NewInModel>> getNewInProducts({AuthService? authService}) async {
    final client = _createClient();

    try {
      final response = await client.get(
        Uri.parse(_newInUrl),
        headers: _headers(authService: authService),
      );

      debugPrint('Status: ${response.statusCode}');
      debugPrint('Body length: ${response.body.length}');
      debugPrint(
        'Body start: ${response.body.substring(0, response.body.length.clamp(0, 300))}',
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to load new products: ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! List) {
        throw Exception('Expected List, got ${decoded.runtimeType}: $decoded');
      }

      final List<dynamic> jsonData = decoded;

      debugPrint('Decoded type: ${decoded.runtimeType}');
      debugPrint('Item count: ${jsonData.length}');

      return jsonData
          .map((json) => NewInModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      debugPrint('========== NEW IN API ERROR ==========');
      debugPrint('$e');
      debugPrint('$stackTrace');
      debugPrint('======================================');
      rethrow;
    } finally {
      client.close();
    }
  }

  // ============================================================
  // SAVE RECENT VIEW
  // ============================================================

  Future<bool> saveRecentView({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_saveRecentViewBaseUrl/$productId');

    debugPrint('========== SAVE RECENT VIEW API ==========');
    debugPrint('URL: $url');
    debugPrint('ProductId: $productId');

    final client = _createClient();

    try {
      final response = await client.post(
        url,
        headers: _headers(authService: authService, jsonContent: true),
      );

      debugPrint('Status Code: ${response.statusCode}');
      debugPrint('Response Body: ${response.body}');
      debugPrint('Headers: ${response.headers}');

      if (response.statusCode == 401) {
        throw Exception('Please login or sign up first.');
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        try {
          final decoded = jsonDecode(response.body);

          debugPrint('Decoded response: $decoded');

          if (decoded is Map && decoded['success'] == true) {
            debugPrint(
              'SAVE RECENT VIEW: success = true, '
              'message = ${decoded['message']}',
            );
            return true;
          }
        } catch (e) {
          debugPrint('SAVE RECENT VIEW: JSON decode error → $e');
        }

        return true;
      }

      throw Exception(
        'Failed to save recent view: '
        '${response.statusCode} - ${response.body}',
      );
    } catch (e, stackTrace) {
      debugPrint('========== SAVE RECENT VIEW API ERROR ==========');
      debugPrint('$e');
      debugPrint('$stackTrace');
      debugPrint('================================================');
      rethrow;
    } finally {
      client.close();
    }
  }

  // ============================================================
  // GET CATEGORIES
  // ============================================================

  Future<List<CategoryOption>> getCategories() async {
    final client = _createClient();

    try {
      final response = await client.get(
        Uri.parse(_categoryUrl),
        headers: _headers(),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to load categories: ${response.statusCode}');
      }

      final List<dynamic> jsonData = jsonDecode(response.body);

      return jsonData
          .map((json) {
            final id =
                json['categoryId']?.toString() ?? json['id']?.toString() ?? '';

            final name =
                json['categoryName']?.toString() ??
                json['name']?.toString() ??
                '';

            return CategoryOption(id: id, name: name);
          })
          .where((c) => c.name.toLowerCase() != 'root' && c.id.isNotEmpty)
          .toList();
    } finally {
      client.close();
    }
  }

  // ============================================================
  // ADD FAVOURITE
  // ============================================================

  Future<bool> addFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_addFavBaseUrl/$productId');

    debugPrint('========== ADD FAV API ==========');
    debugPrint('URL: $url');

    final client = _createClient();

    try {
      final response = await client.post(
        url,
        headers: _headers(authService: authService, jsonContent: true),
      );

      debugPrint('Status Code: ${response.statusCode}');
      debugPrint('Response: ${response.body}');

      if (response.statusCode == 401) {
        throw Exception('Please login or sign up first.');
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        return true;
      }

      throw Exception('Failed to add favourite: ${response.statusCode}');
    } catch (e, stackTrace) {
      debugPrint('========== ADD FAV API ERROR ==========');
      debugPrint('$e');
      debugPrint('$stackTrace');
      debugPrint('=======================================');
      rethrow;
    } finally {
      client.close();
    }
  }

  // ============================================================
  // REMOVE FAVOURITE
  // ============================================================

  Future<bool> removeFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_removeFavBaseUrl/$productId');

    debugPrint('========== REMOVE FAV API ==========');
    debugPrint('URL: $url');

    final client = _createClient();

    try {
      final response = await client.delete(
        url,
        headers: _headers(authService: authService),
      );

      debugPrint('Status Code: ${response.statusCode}');
      debugPrint('Response: ${response.body}');

      if (response.statusCode == 401) {
        throw Exception('Please login or sign up first.');
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return true;
      }

      throw Exception('Failed to remove favourite: ${response.statusCode}');
    } catch (e, stackTrace) {
      debugPrint('========== REMOVE FAV API ERROR ==========');
      debugPrint('$e');
      debugPrint('$stackTrace');
      rethrow;
    } finally {
      client.close();
    }
  }
}
