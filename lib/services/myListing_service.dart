import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:http/http.dart' as http;
import 'http_client/http_client_factory.dart';
import '../models/sellerpagemodel.dart';
import '../services/auth_service.dart';
import '../models/category.dart';
import '../models/new_in.dart';
import '../models/SellerInfo.dart';

class SellerPageService {
  static const String baseUrl = 'https://www.capital-sys.net/CKMMallAPI';
  final http.Client _client = createHttpClient();

  Map<String, String> _authHeaders(AuthService authService) {
    final headers = <String, String>{'Accept': 'application/json'};

    // Android / iOS: send authentication cookie manually.
    // Web: BrowserClient sends cookies automatically.
    if (!kIsWeb) {
      final cookie = authService.authCookie;

      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
    }

    return headers;
  }

  Future<SellerInfo> fetchSellerInfo({required AuthService authService}) async {
    final url = Uri.parse('$baseUrl/api/User/getuserprofiledetail');

    try {
      final response = await _client.get(
        url,
        headers: _authHeaders(authService),
      );

      debugPrint('========== SELLER INFO API ==========');
      debugPrint('URL: $url');
      debugPrint('Status: ${response.statusCode}');
      debugPrint('Body: ${response.body}');
      debugPrint('=====================================');

      if (response.statusCode == 401) {
        throw Exception('Please login or sign up first.');
      }

      if (response.statusCode != 200) {
        throw Exception('Failed to load seller info: ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);

      if (decoded is List && decoded.isNotEmpty) {
        return SellerInfo.fromJson(
          Map<String, dynamic>.from(decoded.first as Map),
        );
      }

      if (decoded is Map) {
        return SellerInfo.fromJson(Map<String, dynamic>.from(decoded));
      }

      throw Exception('Invalid seller info response.');
    } catch (e, st) {
      debugPrint('SELLER INFO ERROR: $e\n$st');
      rethrow;
    }
  }

  // GET ALL CATEGORIES

  Future<List<Category>> fetchCategories() async {
    final url = Uri.parse('$baseUrl/api/category/all');

    final response = await _client.get(
      url,
      headers: {'Accept': 'application/json'},
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load categories. '
        'Status: ${response.statusCode}',
      );
    }

    final dynamic decoded = jsonDecode(response.body);

    if (decoded is! List) {
      throw Exception('Invalid category response.');
    }

    return decoded
        .map((item) => Category.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  // GET NEWEST ARRIVALS

  Future<List<NewInModel>> fetchNewestArrivals({
    required AuthService authService,
  }) async {
    final url = Uri.parse('$baseUrl/api/productshowcase/GetNewProductList');

    final response = await _client.get(url, headers: _authHeaders(authService));

    debugPrint('========== NEWEST ARRIVALS API ==========');
    debugPrint('URL: $url');
    debugPrint('Status: ${response.statusCode}');
    debugPrint('Response: ${response.body}');
    debugPrint('=========================================');

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load newest arrivals: '
        '${response.statusCode} - ${response.body}',
      );
    }

    final dynamic decoded = jsonDecode(response.body);

    if (decoded is! List) {
      throw Exception('Invalid newest arrivals response.');
    }

    return decoded
        .map((item) => NewInModel.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  // SELLER PRODUCTS
  Future<List<Product>> fetchSellerProducts(
    String sellerId, {
    required AuthService authService,
  }) async {
    final url = Uri.parse('$baseUrl/api/Product/GetProductByUserId/$sellerId');

    final response = await _client.get(url, headers: _authHeaders(authService));

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load seller products. Status: ${response.statusCode}',
      );
    }

    final dynamic decoded = jsonDecode(response.body);

    if (decoded is! List) {
      throw Exception('Invalid seller products response.');
    }

    return decoded
        .map((item) => Product.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> deleteProduct(
    int productId, {
    required AuthService authService,
  }) async {
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/Product/DeleteProduct/$productId',
    );

    final response = await _client.delete(
      url,
      headers: _authHeaders(authService),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Delete product failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  // ADD TO FAVOURITE

  Future<bool> addFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$baseUrl/api/UserAction/addFavourite/$productId');

    try {
      final response = await _client.post(
        url,
        headers: _authHeaders(authService),
      );

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('Add favourite error: $e');
      return false;
    }
  }

  // REMOVE FROM FAVOURITE

  Future<bool> removeFavourite({
    required AuthService authService,
    required int productId,
  }) async {
    final url = Uri.parse('$baseUrl/api/UserAction/removeFavourite/$productId');

    try {
      final response = await _client.post(
        url,
        headers: _authHeaders(authService),
      );

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('Remove favourite error: $e');
      return false;
    }
  }
}
