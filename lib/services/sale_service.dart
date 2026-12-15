import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/sale.dart';
import '../services/auth_service.dart';
import 'http_client/http_client_factory.dart';

class SaleService {
  static const String _baseUrl = 'https://www.capital-sys.net/CKMMallAPI';

  static const String _saleUrl =
      '$_baseUrl/api/ProductShowcase/GetSaleProductList';

  static const String _saveRecentViewBaseUrl =
      '$_baseUrl/api/Trending/SaveRecentViewData';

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
        debugPrint('[Sale] Authentication cookie attached.');
      } else {
        debugPrint('[Sale] No authentication cookie found.');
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

  Future<http.Response> _postOrDelete(
    Uri url,
    AuthService authService, {
    required bool isDelete,
  }) async {
    final client = _createClient();

    try {
      final headers = _headers(authService: authService);

      if (isDelete) {
        return await client.delete(url, headers: headers);
      }

      return await client.post(url, headers: headers);
    } finally {
      client.close();
    }
  }

  // ============================================================
  // GET SALE PRODUCTS
  // ============================================================

  Future<List<SaleModel>> getSaleProducts({AuthService? authService}) async {
    try {
      final response = await _get(
        Uri.parse(_saleUrl),
        authService: authService,
      );

      debugPrint('SALE Status: ${response.statusCode}');

      debugPrint(
        'SALE Body start: ${response.body.substring(0, response.body.length.clamp(0, 200))}',
      );

      if (response.statusCode == 401) {
        throw Exception('Unauthorized (401). Please log in again.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to load sale products: ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! List) {
        throw Exception('Expected List, got ${decoded.runtimeType}');
      }

      final list = <SaleModel>[];

      for (final item in decoded) {
        try {
          list.add(SaleModel.fromJson(Map<String, dynamic>.from(item as Map)));
        } catch (e) {
          debugPrint('Skip bad sale item: $e');
        }
      }

      return list;
    } catch (e, stackTrace) {
      debugPrint('SALE API ERROR: $e\n$stackTrace');
      rethrow;
    }
  }

  // ============================================================
  // SAVE RECENT VIEW
  // ============================================================

  /// POST /api/Trending/SaveRecentViewData/{productId}
  /// Requires authentication.
  Future<bool> saveRecentView({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_saveRecentViewBaseUrl/$productId');

    debugPrint('========== SAVE RECENT VIEW (SALE) API ==========');
    debugPrint('URL: $url');
    debugPrint('ProductId: $productId');

    try {
      final response = await _postOrDelete(url, authService, isDelete: false);

      debugPrint('Status Code: ${response.statusCode}');
      debugPrint('Response Body: ${response.body}');
      debugPrint('Headers: ${response.headers}');

      if (response.statusCode == 401) {
        debugPrint('SAVE RECENT VIEW (SALE): 401 Unauthorized');
        throw Exception('Unauthorized (401)');
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        try {
          final decoded = jsonDecode(response.body);

          debugPrint('Decoded response: $decoded');

          if (decoded is Map && decoded['success'] == true) {
            debugPrint(
              'SAVE RECENT VIEW (SALE): success = true, '
              'message = ${decoded['message']}',
            );

            return true;
          }
        } catch (e) {
          debugPrint('SAVE RECENT VIEW (SALE): JSON decode error → $e');
        }

        // Treat any successful 2xx response as success.
        return true;
      }

      debugPrint(
        'SAVE RECENT VIEW (SALE): '
        'Unexpected status ${response.statusCode}',
      );

      throw Exception(
        'Failed to save recent view: '
        '${response.statusCode} - ${response.body}',
      );
    } catch (e, stackTrace) {
      debugPrint('========== SAVE RECENT VIEW (SALE) API ERROR ==========');
      debugPrint('$e');
      debugPrint('$stackTrace');
      debugPrint('=======================================================');
      rethrow;
    }
  }

  // ============================================================
  // ADD FAVOURITE
  // ============================================================

  /// POST /api/UserAction/addFavourite/{productId}
  Future<bool> addFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$_baseUrl/api/UserAction/addFavourite/$productId');

    final response = await _postOrDelete(url, authService, isDelete: false);

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401)');
    }

    return response.statusCode >= 200 && response.statusCode < 300;
  }

  // ============================================================
  // REMOVE FAVOURITE
  // ============================================================

  /// DELETE /api/UserAction/removeFavourite/{productId}
  Future<bool> removeFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse(
      '$_baseUrl/api/UserAction/removeFavourite/$productId',
    );

    final response = await _postOrDelete(url, authService, isDelete: true);

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401)');
    }

    return response.statusCode >= 200 && response.statusCode < 300;
  }
}
