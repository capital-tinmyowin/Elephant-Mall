import 'dart:convert';

import 'package:elephant_mall/services/new_in_service.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:http/http.dart' as http;

import '../models/new_in.dart';
import 'auth_service.dart';
import 'http_client/http_client_factory.dart';

class RecommendedService {
  static const String _baseUrl = 'https://www.capital-sys.net/CKMMallAPI/api';

  static const String _recommendedUrl =
      '$_baseUrl/Search/UserRecommendProductList';

  // ============================================================
  // HTTP CLIENT FACTORY
  // ============================================================

  http.Client _createClient() => createHttpClient();

  Map<String, String> _headers({AuthService? authService}) {
    final headers = <String, String>{'Accept': 'application/json'};

    // Android / iOS: attach authentication cookie.
    // Web: BrowserClient handles cookies through withCredentials.
    if (!kIsWeb) {
      final cookie = authService?.authCookie;

      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
        debugPrint('[Recommended] Authentication cookie attached.');
      } else {
        debugPrint('[Recommended] No authentication cookie found.');
      }
    }

    return headers;
  }

  Future<http.Response> _get(Uri url, {AuthService? authService}) async {
    final client = _createClient();

    try {
      return await client.get(url, headers: _headers(authService: authService));
    } finally {
      client.close();
    }
  }

  Future<http.Response> _post(
    Uri url, {
    required AuthService authService,
  }) async {
    final client = _createClient();

    try {
      return await client.post(
        url,
        headers: _headers(authService: authService),
      );
    } finally {
      client.close();
    }
  }

  // ============================================================
  // GET RECOMMENDED PRODUCTS
  // ============================================================

  Future<List<NewInModel>> getRecommendedProducts({
    AuthService? authService,
  }) async {
    try {
      final response = await _get(
        Uri.parse(_recommendedUrl),
        authService: authService,
      );

      debugPrint('[Recommended] status=${response.statusCode}');

      if (response.statusCode == 401) {
        throw Exception('401 Unauthorized');
      }

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to load recommended products: ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(response.body);

      debugPrint('[Recommended] top-level type: ${decoded.runtimeType}');

      List<dynamic> items;

      if (decoded is List) {
        // Case 1: Bare array.
        items = decoded;
      } else if (decoded is Map<String, dynamic>) {
        final dataField = decoded['data'];

        // Case 2: { "data": [ ... ] }
        if (dataField is List) {
          items = dataField;
        }
        // Case 3: { "data": { "products": [ ... ] } }
        else if (dataField is Map<String, dynamic> &&
            dataField['products'] is List) {
          items = dataField['products'] as List;
        }
        // Case 4: { "products": [ ... ] }
        else if (decoded['products'] is List) {
          items = decoded['products'] as List;
        }
        // Case 5: { "result": [ ... ] }
        else if (decoded['result'] is List) {
          items = decoded['result'] as List;
        } else {
          throw Exception(
            'Unexpected JSON shape. '
            'Keys: ${decoded.keys.toList()}, '
            'data keys: ${dataField is Map ? dataField.keys.toList() : dataField.runtimeType}',
          );
        }
      } else {
        throw Exception('Unexpected JSON type: ${decoded.runtimeType}');
      }

      return items
          .whereType<Map<String, dynamic>>()
          .map((json) => NewInModel.fromJson(json))
          .toList();
    } catch (e, stackTrace) {
      debugPrint('[Recommended] ERROR: $e');
      debugPrint('$stackTrace');
      rethrow;
    }
  }

  // ============================================================
  // GET CATEGORIES
  // ============================================================

  Future<List<CategoryOption>> getCategories() async {
    final response = await _get(Uri.parse('$_baseUrl/category/all'));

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
        .where(
          (category) =>
              category.name.toLowerCase() != 'root' && category.id.isNotEmpty,
        )
        .toList();
  }

  // ============================================================
  // SAVE RECENT VIEW
  // ============================================================

  Future<bool> saveRecentView({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_baseUrl/Trending/SaveRecentViewData/$productId');

    final response = await _post(url, authService: authService);

    if (response.statusCode == 401) {
      throw Exception('Please login or sign up first.');
    }

    return response.statusCode >= 200 && response.statusCode < 300;
  }
}
