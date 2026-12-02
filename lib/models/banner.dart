class BannerModel {
  final int?
  bannerId; // Optional (null when creating a new banner before saving)
  final String bannerTitle;
  final String
  bannerImage; // This will hold the URL/path returned from the server
  final String bannerLink;
  final String description;
  final int displayOrder;
  final bool isActive; // 1 for true, 0 for false
  final DateTime? startDate;
  final DateTime? endDate;

  BannerModel({
    this.bannerId,
    required this.bannerTitle,
    required this.bannerImage,
    required this.bannerLink,
    this.description = '',
    this.displayOrder = 1,
    this.isActive = true,
    this.startDate,
    this.endDate,
  });

  /// Used when parsing the GET All Banners response
  factory BannerModel.fromJson(Map<String, dynamic> json) {
    return BannerModel(
      bannerId: json['id'] ?? json['bannerId'],
      bannerTitle: json['bannerTitle'] ?? json['title'] ?? '',

      // ADD 'bannerImageUrl' HERE
      bannerImage:
          json['bannerImageUrl'] ??
          json['bannerImage'] ??
          json['imagePath'] ??
          json['image'] ??
          '',

      bannerLink: json['bannerLink'] ?? json['link'] ?? '',
      description: json['description'] ?? '',
      displayOrder: json['displayOrder'] ?? 1,
      isActive: json['isActive'] is bool
          ? json['isActive']
          : (json['isActive'] == 1),
      startDate: json['startDate'] != null
          ? DateTime.tryParse(json['startDate'])
          : null,
      endDate: json['endDate'] != null
          ? DateTime.tryParse(json['endDate'])
          : null,
    );
  }

  /// Used when converting the model back to JSON (if ever needed)
  Map<String, dynamic> toJson() {
    return {
      if (bannerId != null) 'id': bannerId,
      'BannerTitle': bannerTitle,
      'BannerLink': bannerLink,
      'Description': description,
      'DisplayOrder': displayOrder,
      'IsActive': isActive,
      'StartDate': startDate?.toIso8601String(),
      'EndDate': endDate?.toIso8601String(),
    };
  }

  @override
  String toString() {
    return 'BannerModel(id: $bannerId, title: $bannerTitle, image: $bannerImage, link: $bannerLink)';
  }
}
