import 'package:flutter/material.dart';

enum ReviewPlatform {
  appStore('Apple', '🍎', Icons.apple),
  googlePlay('Google Play', '🤖', Icons.android),
  googleMaps('Google Maps', '📍', null);

  final String displayName;
  final String emoji;
  final IconData? iconData;
  const ReviewPlatform(this.displayName, this.emoji, this.iconData);

  Widget buildIcon({double size = 16}) {
    if (iconData != null) {
      return Icon(iconData, size: size + 2, color: this == googlePlay ? const Color(0xFFa4c639) : Colors.white);
    }
    return Text(emoji, style: TextStyle(fontSize: size));
  }
}

enum ListingStatus {
  active('Aktif'),
  completed('Tamamlandı'),
  expired('Süresi Doldu'),
  cancelled('İptal Edildi');

  final String displayName;
  const ListingStatus(this.displayName);
}

class ListingModel {
  final String id;
  final String ownerId;
  final String ownerName;
  final String? ownerPhotoUrl;
  final ReviewPlatform platform;
  final String appName;
  final String appUrl;
  final String? appIconUrl;
  final int minStars;
  final int requestedReviews;
  final int completedReviews;
  final double pricePerReview;
  final double totalCost; // price * count * 1.15
  final double commission;
  final String? guidelines;
  final ListingStatus status;
  final DateTime createdAt;
  final DateTime deadline;

  ListingModel({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    this.ownerPhotoUrl,
    required this.platform,
    required this.appName,
    required this.appUrl,
    this.appIconUrl,
    required this.minStars,
    required this.requestedReviews,
    this.completedReviews = 0,
    required this.pricePerReview,
    required this.totalCost,
    required this.commission,
    this.guidelines,
    this.status = ListingStatus.active,
    required this.createdAt,
    required this.deadline,
  });

  int get remainingReviews => requestedReviews - completedReviews;
  bool get isCompleted => completedReviews >= requestedReviews;
  bool get isExpired => DateTime.now().isAfter(deadline);
  double get progress => requestedReviews == 0 ? 0.0 : completedReviews / requestedReviews;

  factory ListingModel.fromRTDB(String key, Map<dynamic, dynamic> data) {
    try {
      return ListingModel(
        id: key,
        ownerId: data['ownerId'] ?? '',
        ownerName: data['ownerName'] ?? '',
        ownerPhotoUrl: data['ownerPhotoUrl'],
        platform: ReviewPlatform.values.firstWhere(
          (e) => e.name == data['platform'],
          orElse: () => ReviewPlatform.appStore,
        ),
        appName: data['appName'] ?? '',
        appUrl: data['appUrl'] ?? '',
        appIconUrl: data['appIconUrl'],
        minStars: (data['minStars'] ?? 4) is int ? (data['minStars'] ?? 4) as int : int.tryParse(data['minStars'].toString()) ?? 4,
        requestedReviews: (data['requestedReviews'] ?? 1) is int ? (data['requestedReviews'] ?? 1) as int : int.tryParse(data['requestedReviews'].toString()) ?? 1,
        completedReviews: (data['completedReviews'] ?? 0) is int ? (data['completedReviews'] ?? 0) as int : int.tryParse(data['completedReviews'].toString()) ?? 0,
        pricePerReview: (data['pricePerReview'] ?? 0).toDouble(),
        totalCost: (data['totalCost'] ?? 0).toDouble(),
        commission: (data['commission'] ?? 0).toDouble(),
        guidelines: data['guidelines'],
        status: ListingStatus.values.firstWhere(
          (e) => e.name == data['status'],
          orElse: () => ListingStatus.active,
        ),
        createdAt: data['createdAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch((data['createdAt'] as num).toInt())
            : DateTime.now(),
        deadline: data['deadline'] != null
            ? DateTime.fromMillisecondsSinceEpoch((data['deadline'] as num).toInt())
            : DateTime.now().add(const Duration(days: 7)),
      );
    } catch (e, stackTrace) {
      debugPrint('ListingModel.fromRTDB parse_error: $e\nData: $data\n$stackTrace');
      rethrow;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'ownerId': ownerId,
      'ownerName': ownerName,
      'ownerPhotoUrl': ownerPhotoUrl,
      'platform': platform.name,
      'appName': appName,
      'appUrl': appUrl,
      'appIconUrl': appIconUrl,
      'minStars': minStars,
      'requestedReviews': requestedReviews,
      'completedReviews': completedReviews,
      'pricePerReview': pricePerReview,
      'totalCost': totalCost,
      'commission': commission,
      'guidelines': guidelines,
      'status': status.name,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'deadline': deadline.millisecondsSinceEpoch,
    };
  }
}
