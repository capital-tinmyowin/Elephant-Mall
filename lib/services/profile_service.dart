import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:http_parser/http_parser.dart';

import '../models/profile_model.dart';
import 'auth_service.dart';
import 'http_client/http_client_factory.dart';

class ProfileService {
  static const String _profileUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/User/profile';

  // ============================================================
  // HTTP CLIENT FACTORY
  // ============================================================

  http.Client _createClient() => createHttpClient();

  Future<http.Response> _sendRequest(http.BaseRequest request) async {
    request.headers['Accept'] = 'application/json';

    // Android / iOS: attach the saved authentication cookie.
    // Web: BrowserClient handles cookies through withCredentials.
    if (!kIsWeb) {
      final cookie = authService.authCookie;

      if (cookie != null && cookie.isNotEmpty) {
        request.headers['Cookie'] = cookie;
        debugPrint('PROFILE AUTH: Cookie attached.');
      } else {
        debugPrint('PROFILE AUTH WARNING: No authentication cookie.');
      }
    }

    final client = _createClient();

    try {
      final streamedResponse = await client.send(request);
      return await http.Response.fromStream(streamedResponse);
    } finally {
      client.close();
    }
  }

  Future<http.Response> _sendJsonRequest({
    required String method,
    required Uri url,
    required String body,
  }) async {
    final request = http.Request(method, url);

    request.headers['Content-Type'] = 'application/json';
    request.body = body;

    return _sendRequest(request);
  }

  // static const String _uploadAvatarUrl =
  //     'https://www.capital-sys.net/CKMMallAPI/api/User/UploadAvatar';

  // static const String _uploadCoverUrl =
  //     'https://www.capital-sys.net/CKMMallAPI/api/User/UploadCover';

  final AuthService authService;

  ProfileService({required this.authService});

  // GET PROFILE
  Future<ProfileModel> fetchProfile() async {
    final url = Uri.parse(_profileUrl);

    debugPrint('========== PROFILE API REQUEST ==========');
    debugPrint('Method: GET');
    debugPrint('URL: $url');
    debugPrint('Platform: ${kIsWeb ? "Web" : "Mobile"}');

    final request = http.Request('GET', url);
    final response = await _sendRequest(request);

    debugPrint('PROFILE STATUS: ${response.statusCode}');
    debugPrint('PROFILE BODY: ${response.body}');
    debugPrint('==========================================');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }

    if (response.statusCode == 403) {
      throw Exception('Forbidden (403). You cannot access this profile.');
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load profile: '
        '${response.statusCode} - ${response.body}',
      );
    }

    if (response.body.trim().isEmpty) {
      throw Exception('The profile API returned an empty response.');
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid profile API response format.');
    }

    return ProfileModel.fromJson(decoded);
  }
  // AVATAR AND COVER UPLOAD

  static const String _uploadAvatarUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/User/UploadAvatar';

  static const String _uploadCoverUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/User/UploadCover';

  Future<Map<String, dynamic>> uploadAvatar(XFile image) {
    return _uploadImage(_uploadAvatarUrl, image, fieldName: 'avatar');
  }

  Future<Map<String, dynamic>> uploadCover(XFile image) {
    return _uploadImage(_uploadCoverUrl, image, fieldName: 'cover');
  }

  Future<Map<String, dynamic>> _uploadImage(
    String endpoint,
    XFile image, {
    required String fieldName,
  }) async {
    final url = Uri.parse(endpoint);
    final imageBytes = await image.readAsBytes();

    if (imageBytes.isEmpty) {
      throw Exception('The selected image is empty.');
    }

    final originalName = image.name.trim();

    final filename =
        (originalName.isNotEmpty && !originalName.startsWith('blob:'))
        ? originalName
        : '${fieldName}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final request = http.MultipartRequest('POST', url);

    request.files.add(
      http.MultipartFile.fromBytes(
        fieldName,
        imageBytes,
        filename: filename,
        contentType: MediaType('image', 'jpeg'),
      ),
    );

    debugPrint('========== PROFILE IMAGE UPLOAD REQUEST ==========');
    debugPrint('Method: ${request.method}');
    debugPrint('URL: $url');
    debugPrint('Form field: $fieldName');
    debugPrint('Filename: $filename');
    debugPrint('File size: ${imageBytes.length} bytes');
    debugPrint('Multipart file count: ${request.files.length}');
    debugPrint('===================================================');

    try {
      final response = await _sendRequest(request);

      debugPrint('========== PROFILE IMAGE UPLOAD RESPONSE ==========');
      debugPrint('Status: ${response.statusCode}');
      debugPrint('Body: ${response.body}');
      debugPrint('===================================================');

      if (response.statusCode == 401) {
        throw Exception('Unauthorized (401). Please log in again.');
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Image upload failed (${response.statusCode}): ${response.body}',
        );
      }

      if (response.body.trim().isEmpty) {
        return <String, dynamic>{'success': true};
      }

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return <String, dynamic>{'data': decoded};
    } catch (e, stackTrace) {
      debugPrint('========== PROFILE IMAGE UPLOAD ERROR ==========');
      debugPrint('Endpoint: $endpoint');
      debugPrint('Form field: $fieldName');
      debugPrint('Error: $e');
      debugPrint('Stack trace: $stackTrace');
      debugPrint('================================================');

      rethrow;
    }
  }

  Future<Map<String, dynamic>> updateBusinessInfo({
    required int userId,
    required String shopName,
    required String businessType,
    required String businessLocation,
    required String businessDescription,
  }) async {
    // final url = Uri.parse(
    //   'https://www.capital-sys.net/CKMMallAPI/api/User/UpdateBusinessInfo',
    // );
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/User/UpdateBusinessInfo',
    );

    final body = jsonEncode({
      'shopName': shopName,
      'businessType': businessType,
      'businessLocation': businessLocation,
      'businessDescription': businessDescription,
    });

    debugPrint('========== UPDATE BUSINESS REQUEST ==========');
    debugPrint('URL: $url');
    debugPrint('Body: $body');
    debugPrint('=============================================');

    final response = await _sendJsonRequest(
      method: 'PUT',
      url: url,
      body: body,
    );

    debugPrint('UPDATE BUSINESS STATUS: ${response.statusCode}');
    debugPrint('UPDATE BUSINESS BODY: ${response.body}');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to update business info (${response.statusCode}): ${response.body}',
      );
    }

    if (response.body.trim().isEmpty) {
      return {'success': true};
    }

    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    return {'data': decoded};
  }

  Future<Map<String, dynamic>> updatePersonalInfo({
    required int userId,
    required String fullName,
    required String email,
    required String phone,
    required String role,
    required String dateOfBirth,
    required String gender,
    required String location,
  }) async {
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/User/UpdateUser',
    );

    final body = jsonEncode({
      'userName': fullName,
      'email': email,
      'phone': phone,
      'role': role,
      'location': location,
      'dateOfBirth': dateOfBirth,
      'gender': gender,
    });

    debugPrint('========== UPDATE PERSONAL REQUEST ==========');
    debugPrint('Method: PUT');
    debugPrint('URL: $url');
    debugPrint('Body: $body');
    debugPrint('=============================================');

    final response = await _sendJsonRequest(
      method: 'PUT',
      url: url,
      body: body,
    );
    debugPrint('UPDATE PERSONAL STATUS: ${response.statusCode}');
    debugPrint('UPDATE PERSONAL BODY: ${response.body}');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to update personal info '
        '(${response.statusCode}): ${response.body}',
      );
    }

    if (response.body.trim().isEmpty) {
      return {'success': true};
    }

    try {
      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {'data': decoded};
    } catch (_) {
      return {'message': response.body};
    }
  }

  Future<Map<String, dynamic>> updateUserBio({
    required String description,
  }) async {
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/User/UpdateUserBio',
    );

    final body = jsonEncode({'bio': description});

    debugPrint('========== UPDATE BIO REQUEST ==========');
    debugPrint('Method: PATCH');
    debugPrint('URL: $url');
    debugPrint('Body: $body');
    debugPrint('========================================');

    final response = await _sendJsonRequest(
      method: 'PATCH',
      url: url,
      body: body,
    );
    debugPrint('UPDATE BIO STATUS: ${response.statusCode}');
    debugPrint('UPDATE BIO BODY: ${response.body}');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to update bio (${response.statusCode}): ${response.body}',
      );
    }

    if (response.body.trim().isEmpty) {
      return {'success': true};
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded};
    } catch (_) {
      return {'message': response.body};
    }
  }

  // LOG AND PARSE UPLOAD RESPONSE
  Map<String, dynamic> _parseUploadResponse(
    http.Response response, {
    required String uploadType,
    required String endpoint,
  }) {
    debugPrint('========== $uploadType UPLOAD RESPONSE ==========');
    debugPrint('URL: $endpoint');
    debugPrint('HTTP Status: ${response.statusCode}');
    debugPrint('Response Headers: ${response.headers}');
    debugPrint('Response Body: ${response.body}');
    debugPrint('==================================================');

    if (response.statusCode == 401) {
      throw Exception(
        '$uploadType upload failed: Unauthorized (401). '
        'Please log in again.',
      );
    }

    if (response.statusCode == 403) {
      throw Exception('$uploadType upload failed: Forbidden (403).');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        '$uploadType upload failed '
        '(${response.statusCode}): ${response.body}',
      );
    }

    if (response.body.trim().isEmpty) {
      debugPrint('$uploadType upload succeeded with an empty response body.');
      return <String, dynamic>{};
    }

    try {
      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return <String, dynamic>{'data': decoded};
    } catch (_) {
      // Some APIs return plain text after a successful upload.
      return <String, dynamic>{'message': response.body};
    }
  }
}
