import 'dart:convert';

import 'package:elephant_mall/models/banner.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/browser_client.dart' show BrowserClient;
import 'package:image_picker/image_picker.dart';

import '../models/profile_model.dart';
import 'auth_service.dart';
import 'package:http_parser/http_parser.dart'; // for MediaType

class ProfileService {
  static const bool USE_MOCK_BANNER_API = true;
  final List<Map<String, dynamic>> _mockBanners = [];
  static const String _profileUrl =
      'https://www.capital-sys.net/CKMMallAPI/api/User/profile';

  // static const String _uploadAvatarUrl =
  //     'https://www.capital-sys.net/CKMMallAPI/api/User/UploadAvatar';

  // static const String _uploadCoverUrl =
  //     'https://www.capital-sys.net/CKMMallAPI/api/User/UploadCover';

  final AuthService authService;

  ProfileService({required this.authService});

  // ============================================================
  // GET PROFILE
  // ============================================================
  Future<ProfileModel> fetchProfile() async {
    final url = Uri.parse(_profileUrl);

    debugPrint('========== PROFILE API REQUEST ==========');
    debugPrint('Method: GET');
    debugPrint('URL: $url');
    debugPrint('Platform: ${kIsWeb ? "Web" : "Mobile"}');

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;

      try {
        response = await client.get(
          url,
          headers: const {'Accept': 'application/json'},
        );
      } finally {
        client.close();
      }
    } else {
      final headers = <String, String>{'Accept': 'application/json'};

      final cookie = authService.authCookie;

      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
        debugPrint('PROFILE AUTH: Cookie attached.');
      } else {
        debugPrint('PROFILE AUTH WARNING: No authentication cookie.');
      }

      final client = http.Client();

      try {
        response = await client.get(url, headers: headers);
      } finally {
        client.close();
      }
    }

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
        : 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final request = http.MultipartRequest('POST', url);
    request.headers['Accept'] = 'application/json';

    if (kIsWeb) {
      debugPrint('PROFILE UPLOAD AUTH: Browser credentials enabled.');
    } else {
      final cookie = authService.authCookie;
      if (cookie != null && cookie.isNotEmpty) {
        request.headers['Cookie'] = cookie;
        debugPrint('PROFILE UPLOAD AUTH: Cookie attached.');
      } else {
        debugPrint('PROFILE UPLOAD AUTH: No authentication cookie found.');
      }
    }

    request.files.add(
      http.MultipartFile.fromBytes(
        fieldName, // "avatar" or "cover"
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
      late http.Response response;

      if (kIsWeb) {
        final client = BrowserClient()..withCredentials = true;
        try {
          final streamedResponse = await client.send(request);
          response = await http.Response.fromStream(streamedResponse);
        } finally {
          client.close();
        }
      } else {
        final client = http.Client();
        try {
          final streamedResponse = await client.send(request);
          response = await http.Response.fromStream(streamedResponse);
        } finally {
          client.close();
        }
      }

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

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;
      try {
        response = await client.put(
          url,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    } else {
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      final cookie = authService.authCookie;
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
      final client = http.Client();
      try {
        response = await client.put(url, headers: headers, body: body);
      } finally {
        client.close();
      }
    }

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

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;

      try {
        response = await client.put(
          url,
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    } else {
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      final cookie = authService.authCookie;
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }

      final client = http.Client();

      try {
        response = await client.put(url, headers: headers, body: body);
      } finally {
        client.close();
      }
    }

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

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;
      try {
        response = await client.patch(
          // ← PATCH
          url,
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    } else {
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      final cookie = authService.authCookie;
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }

      final client = http.Client();
      try {
        response = await client.patch(
          url,
          headers: headers,
          body: body,
        ); // ← PATCH
      } finally {
        client.close();
      }
    }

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

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/User/ChangePassword',
    );

    final body = jsonEncode({
      'currentPassword': currentPassword,
      'newPassword': newPassword,
      'confirmPassword': confirmPassword,
    });

    debugPrint('========== CHANGE PASSWORD REQUEST ==========');
    debugPrint('URL: $url');
    debugPrint('Body: $body');

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;
      try {
        response = await client.put(
          // <-- CHANGED FROM POST TO PUT
          url,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    } else {
      final headers = <String, String>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      final cookie = authService.authCookie;
      if (cookie != null && cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
      final client = http.Client();
      try {
        response = await client.put(
          url,
          headers: headers,
          body: body,
        ); // <-- CHANGED FROM POST TO PUT
      } finally {
        client.close();
      }
    }

    debugPrint('CHANGE PASSWORD STATUS: ${response.statusCode}');
    debugPrint('CHANGE PASSWORD BODY: ${response.body}');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401). Please log in again.');
    }

    if (response.statusCode != 200) {
      String errorMsg = 'Failed to change password.';
      try {
        final errorData = jsonDecode(response.body);
        if (errorData is Map && errorData['message'] != null) {
          errorMsg = errorData['message'].toString();
        }
      } catch (_) {}
      throw Exception(errorMsg);
    }

    try {
      final data = jsonDecode(response.body);
      if (data is Map<String, dynamic> && data['success'] == true) {
        return true;
      }
      return true;
    } catch (e) {
      return true;
    }
  }

  // Future<List<Map<String, dynamic>>> getBanners() async {
  //   final url = Uri.parse(
  //     'https://www.capital-sys.net/CKMMallAPI/api/HomeBanner/GetAllBanners',
  //   );

  //   try {
  //     http.Response response;
  //     if (kIsWeb) {
  //       final client = BrowserClient()..withCredentials = true;
  //       try {
  //         response = await client.get(
  //           url,
  //           headers: {'Accept': 'application/json'},
  //         );
  //       } finally {
  //         client.close();
  //       }
  //     } else {
  //       final headers = <String, String>{'Accept': 'application/json'};
  //       if (authService.authCookie != null) {
  //         headers['Cookie'] = authService.authCookie!;
  //       }
  //       final client = http.Client();
  //       try {
  //         response = await client.get(url, headers: headers);
  //       } finally {
  //         client.close();
  //       }
  //     }

  //     debugPrint('GET BANNERS STATUS: ${response.statusCode}');
  //     debugPrint('GET BANNERS BODY: ${response.body}');

  //     if (response.statusCode != 200) return [];

  //     final dynamic data = jsonDecode(response.body);
  //     final List<dynamic> list = data is List
  //         ? data
  //         : (data['data'] as List? ?? []);

  //     return list.whereType<Map<String, dynamic>>().map((json) {
  //       // Normalize the backend keys to the shape the UI expects
  //       return {
  //         'bannerId': json['id'] ?? json['bannerId'] ?? 0,
  //         'title':
  //             json['bannerTitle'] ?? json['BannerTitle'] ?? json['title'] ?? '',
  //         'link':
  //             json['bannerLink'] ?? json['BannerLink'] ?? json['link'] ?? '',
  //         'description': json['description'] ?? json['Description'] ?? '',
  //         'imagePath':
  //             json['bannerImage'] ??
  //             json['BannerImage'] ??
  //             json['imagePath'] ??
  //             json['imageUrl'] ??
  //             '',
  //         'displayOrder': json['displayOrder'] ?? json['DisplayOrder'] ?? 0,
  //         'isActive': json['isActive'] ?? json['IsActive'] ?? 1,
  //         'startDate': json['startDate'] ?? json['StartDate'] ?? '',
  //         'endDate': json['endDate'] ?? json['EndDate'] ?? '',
  //       };
  //     }).toList();
  //   } catch (e) {
  //     debugPrint('GET BANNERS ERROR: $e');
  //     return [];
  //   }
  // }

  // Future<bool> updateBanner({
  //   required int bannerId,
  //   required XFile image,
  //   required String title,
  //   required String link,
  //   String description = '',
  //   int displayOrder = 1,
  //   int isActive = 1,
  //   DateTime? startDate,
  //   DateTime? endDate,
  // }) async {
  //   final url = Uri.parse(
  //     'https://www.capital-sys.net/CKMMallAPI/api/HomeBanner/UpdateBanner/$bannerId',
  //   );

  //   try {
  //     final imageBytes = await image.readAsBytes();

  //     final request = http.MultipartRequest('PUT', url);
  //     request.headers['Accept'] = 'application/json';

  //     request.fields['Id'] = bannerId.toString();
  //     request.fields['BannerTitle'] = title;
  //     request.fields['BannerLink'] = link;
  //     request.fields['Description'] = description;
  //     request.fields['DisplayOrder'] = displayOrder.toString();
  //     request.fields['IsActive'] = 'true';
  //     request.fields['StartDate'] = (startDate ?? DateTime.now())
  //         .toIso8601String();
  //     request.fields['EndDate'] =
  //         (endDate ?? DateTime.now().add(const Duration(days: 365)))
  //             .toIso8601String();

  //     request.files.add(
  //       http.MultipartFile.fromBytes(
  //         'BannerImage',
  //         imageBytes,
  //         filename: image.name.isNotEmpty
  //             ? image.name
  //             : 'banner_${DateTime.now().millisecondsSinceEpoch}.jpg',
  //         contentType: MediaType('image', 'jpeg'),
  //       ),
  //     );

  //     http.Response response;
  //     if (kIsWeb) {
  //       final client = BrowserClient()..withCredentials = true;
  //       try {
  //         final streamed = await client.send(request);
  //         response = await http.Response.fromStream(streamed);
  //       } finally {
  //         client.close();
  //       }
  //     } else {
  //       final client = http.Client();
  //       try {
  //         final streamed = await client.send(request);
  //         response = await http.Response.fromStream(streamed);
  //       } finally {
  //         client.close();
  //       }
  //     }

  //     debugPrint('UPDATE BANNER STATUS: ${response.statusCode}');
  //     debugPrint('UPDATE BANNER BODY: ${response.body}');

  //     return response.statusCode == 200 || response.statusCode == 201;
  //   } catch (e) {
  //     debugPrint('UPDATE BANNER ERROR: $e');
  //     return false;
  //   }
  // }

  // // Upload new banner
  // Future<bool> uploadBanner({
  //   required XFile image,
  //   required String title,
  //   required String link,
  //   String description = '',
  //   int displayOrder = 1,
  //   int isActive = 1,
  //   DateTime? startDate,
  //   DateTime? endDate,
  // }) async {

  //   final url = Uri.parse(
  //     'https://www.capital-sys.net/CKMMallAPI/api/HomeBanner/InsertBanner',
  //   );

  //   try {
  //     final imageBytes = await image.readAsBytes();

  //     final request = http.MultipartRequest('POST', url);
  //     request.headers['Accept'] = 'application/json';

  //     // ─── EXACT field names from the backend contract ───
  //     request.fields['BannerTitle'] = title;
  //     request.fields['BannerLink'] = link;
  //     request.fields['Description'] = description;
  //     request.fields['DisplayOrder'] = displayOrder.toString();
  //     request.fields['IsActive'] = 'true'; 
  //     request.fields['StartDate'] = (startDate ?? DateTime.now())
  //         .toIso8601String();
  //     request.fields['EndDate'] =
  //         (endDate ?? DateTime.now().add(const Duration(days: 365)))
  //             .toIso8601String();

  //     request.files.add(
  //       http.MultipartFile.fromBytes(
  //         'BannerImage', // ← EXACT field name
  //         imageBytes,
  //         filename: image.name.isNotEmpty
  //             ? image.name
  //             : 'banner_${DateTime.now().millisecondsSinceEpoch}.jpg',
  //         contentType: MediaType('image', 'jpeg'),
  //       ),
  //     );

  //     debugPrint('========== UPLOAD BANNER REQUEST ==========');
  //     debugPrint('URL: $url');
  //     debugPrint('Fields: ${request.fields}');
  //     debugPrint('File: ${image.name} (${imageBytes.length} bytes)');

  //     http.Response response;
  //     if (kIsWeb) {
  //       final client = BrowserClient()..withCredentials = true;
  //       try {
  //         final streamed = await client.send(request);
  //         response = await http.Response.fromStream(streamed);
  //       } finally {
  //         client.close();
  //       }
  //     } else {
  //       final client = http.Client();
  //       try {
  //         final streamed = await client.send(request);
  //         response = await http.Response.fromStream(streamed);
  //       } finally {
  //         client.close();
  //       }
  //     }

  //     debugPrint('UPLOAD BANNER STATUS: ${response.statusCode}');
  //     debugPrint('UPLOAD BANNER BODY: ${response.body}');

  //     if (response.statusCode == 200 || response.statusCode == 201) {
  //       try {
  //         final data = jsonDecode(response.body);
  //         if (data is Map && data['success'] == true) return true;
  //       } catch (_) {}
  //       return true;
  //     }
  //     return false;
  //   } catch (e, st) {
  //     debugPrint('UPLOAD BANNER ERROR: $e');
  //     debugPrint('$st');
  //     return false;
  //   }
  // }

  static const String _baseUrl = 'https://www.capital-sys.net/CKMMallAPI/api';

  /// GET ALL BANNERS
  Future<List<BannerModel>> getBanners() async {
    final url = Uri.parse('$_baseUrl/HomeBanner/GetAllBanners');
    try {
      http.Response response;
      if (kIsWeb) {
        final client = BrowserClient()..withCredentials = true;
        try {
          response = await client.get(url, headers: {'Accept': 'application/json'});
        } finally {
          client.close();
        }
      } else {
        final client = http.Client();
        try {
          response = await client.get(url, headers: {'Accept': 'application/json'});
        } finally {
          client.close();
        }
      }

      if (response.statusCode != 200) return [];
      final decoded = jsonDecode(response.body);
      final list = decoded is List ? decoded : (decoded['data'] ?? []);
      
      // Safe parsing to prevent the "int vs null" error
      return list.map((json) {
        return BannerModel(
          bannerId: json['id'] ?? json['bannerId'] ?? 1, // fallback to 1 if null
          bannerTitle: json['bannerTitle'] ?? json['title'] ?? '',
          bannerLink: json['bannerLink'] ?? json['link'] ?? '',
          bannerImage: json['bannerImageUrl'] ?? json['bannerImage'] ?? json['imagePath'] ?? '',
        );
      }).toList();
    } catch (e) {
      debugPrint('GET BANNERS ERROR: $e');
      return [];
    }
  }

  Future<bool> insertBanner({
    required XFile image,
    required String title,
    required String link,
  }) async {
    final url = Uri.parse('$_baseUrl/HomeBanner/InsertBanner');
    try {
      final imageBytes = await image.readAsBytes();
      final request = http.MultipartRequest('POST', url);
      request.headers['Accept'] = 'application/json';

      // Exact fields required by your backend
      request.fields['BannerTitle'] = title;
      request.fields['BannerLink'] = link;
      request.fields['Description'] = '';
      request.fields['DisplayOrder'] = '1';
      request.fields['IsActive'] = 'true'; // FIXED: 'true' instead of '1'
      
      final now = DateTime.now().toIso8601String();
      final nextYear = DateTime.now().add(const Duration(days: 365)).toIso8601String();
      request.fields['StartDate'] = now;
      request.fields['EndDate'] = nextYear;

      request.files.add(
        http.MultipartFile.fromBytes(
          'BannerImage',
          imageBytes,
          filename: image.name.isNotEmpty ? image.name : 'banner.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      http.Response response;
      if (kIsWeb) {
        final client = BrowserClient()..withCredentials = true;
        try {
          final streamed = await client.send(request);
          response = await http.Response.fromStream(streamed);
        } finally {
          client.close();
        }
      } else {
        final client = http.Client();
        try {
          final streamed = await client.send(request);
          response = await http.Response.fromStream(streamed);
        } finally {
          client.close();
        }
      }

      debugPrint('INSERT BANNER STATUS: ${response.statusCode}');
      debugPrint('INSERT BANNER BODY: ${response.body}');
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      debugPrint('INSERT BANNER ERROR: $e');
      return false;
    }
  }

  /// UPDATE BANNER
  Future<bool> updateBanner({
    required int bannerId,
    XFile? image, // Optional for update
    required String title,
    required String link,
  }) async {
    final url = Uri.parse('$_baseUrl/HomeBanner/UpdateBanner/$bannerId');
    try {
      final request = http.MultipartRequest('PUT', url);
      request.headers['Accept'] = 'application/json';

      // Exact fields required by your backend
      request.fields['id'] = bannerId.toString();
      request.fields['BannerTitle'] = title;
      request.fields['BannerLink'] = link;
      request.fields['Description'] = '';
      request.fields['DisplayOrder'] = '1';
      request.fields['IsActive'] = 'true'; // FIXED: 'true' instead of '1'
      
      final now = DateTime.now().toIso8601String();
      final nextYear = DateTime.now().add(const Duration(days: 365)).toIso8601String();
      request.fields['StartDate'] = now;
      request.fields['EndDate'] = nextYear;

      if (image != null) {
        final imageBytes = await image.readAsBytes();
        request.files.add(
          http.MultipartFile.fromBytes(
            'BannerImage',
            imageBytes,
            filename: image.name.isNotEmpty ? image.name : 'banner.jpg',
            contentType: MediaType('image', 'jpeg'),
          ),
        );
      }

      http.Response response;
      if (kIsWeb) {
        final client = BrowserClient()..withCredentials = true;
        try {
          final streamed = await client.send(request);
          response = await http.Response.fromStream(streamed);
        } finally {
          client.close();
        }
      } else {
        final client = http.Client();
        try {
          final streamed = await client.send(request);
          response = await http.Response.fromStream(streamed);
        } finally {
          client.close();
        }
      }

      debugPrint('UPDATE BANNER STATUS: ${response.statusCode}');
      debugPrint('UPDATE BANNER BODY: ${response.body}');
      
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      debugPrint('UPDATE BANNER ERROR: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> forgotPassword({required String email}) async {
    final url = Uri.parse(
      'https://www.capital-sys.net/CKMMallAPI/api/User/ForgotPassword',
    );
    final body = jsonEncode({'email': email.trim()});

    debugPrint('========== FORGOT PASSWORD REQUEST ==========');
    debugPrint('URL: $url');
    debugPrint('Body: $body');

    late http.Response response;

    if (kIsWeb) {
      final client = BrowserClient()..withCredentials = true;
      try {
        response = await client.post(
          url,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    } else {
      final client = http.Client();
      try {
        response = await client.post(
          url,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: body,
        );
      } finally {
        client.close();
      }
    }

    debugPrint('FORGOT PASSWORD STATUS: ${response.statusCode}');
    debugPrint('FORGOT PASSWORD BODY: ${response.body}');

    if (response.statusCode == 401) {
      throw Exception('Unauthorized (401).');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String errorMsg = 'Failed to send reset email (${response.statusCode}).';
      try {
        final errorData = jsonDecode(response.body);
        if (errorData is Map && errorData['message'] != null) {
          errorMsg = errorData['message'].toString();
        }
      } catch (_) {}
      throw Exception(errorMsg);
    }

    if (response.body.trim().isEmpty) return {'success': true};

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return {'data': decoded};
    } catch (_) {
      return {'message': response.body};
    }
  }
}
