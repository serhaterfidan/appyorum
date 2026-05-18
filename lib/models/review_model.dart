import 'package:flutter/foundation.dart';

enum ReviewStatus {
  pending('Beklemede'),
  submitted('Gönderildi'),
  approved('Onaylandı'),
  rejected('Reddedildi'),
  disputed('İtiraz Edildi');

  final String displayName;
  const ReviewStatus(this.displayName);
}

enum StoreCheckStatus {
  notChecked('Kontrol bekliyor'),
  matched('Mağazada bulundu'),
  notFound('Henüz görünmüyor'),
  uncertain('Manuel kontrol'),
  error('Kontrol edilemedi');

  final String displayName;
  const StoreCheckStatus(this.displayName);
}

class ReviewModel {
  final String id;
  final String listingId;
  final String reviewerId;
  final String reviewerName;
  final String? reviewerPhotoUrl;
  final String listingOwnerId;
  final String platformProfileName;
  final String? screenshotUrl;
  final ReviewStatus status;
  final String? rejectionReason;
  final StoreCheckStatus storeCheckStatus;
  final int? storeCheckScore;
  final String? storeCheckReason;
  final String? matchedStoreReviewId;
  final String? matchedStoreUserName;
  final int? matchedStoreRating;
  final String? matchedStoreReviewText;
  final DateTime? lastStoreCheckedAt;
  final DateTime createdAt;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final DateTime deadline;

  ReviewModel({
    required this.id,
    required this.listingId,
    required this.reviewerId,
    required this.reviewerName,
    this.reviewerPhotoUrl,
    required this.listingOwnerId,
    required this.platformProfileName,
    this.screenshotUrl,
    this.status = ReviewStatus.pending,
    this.rejectionReason,
    this.storeCheckStatus = StoreCheckStatus.notChecked,
    this.storeCheckScore,
    this.storeCheckReason,
    this.matchedStoreReviewId,
    this.matchedStoreUserName,
    this.matchedStoreRating,
    this.matchedStoreReviewText,
    this.lastStoreCheckedAt,
    required this.createdAt,
    this.submittedAt,
    this.reviewedAt,
    required this.deadline,
  });

  bool get isOverdue => DateTime.now().isAfter(deadline);
  bool get canSubmit => status == ReviewStatus.pending && !isOverdue;
  bool get canReview => status == ReviewStatus.submitted;
  DateTime get submittedAtOrCreated => submittedAt ?? createdAt;

  factory ReviewModel.fromRTDB(String key, Map<dynamic, dynamic> data) {
    try {
      return ReviewModel(
        id: key,
        listingId: data['listingId'] ?? '',
        reviewerId: data['reviewerId'] ?? '',
        reviewerName: data['reviewerName'] ?? '',
        reviewerPhotoUrl: data['reviewerPhotoUrl'],
        listingOwnerId: data['listingOwnerId'] ?? '',
        platformProfileName: data['platformProfileName'] ?? '',
        screenshotUrl: data['screenshotUrl'],
        status: ReviewStatus.values.firstWhere(
          (e) => e.name == data['status'],
          orElse: () => ReviewStatus.pending,
        ),
        rejectionReason: data['rejectionReason'],
        storeCheckStatus: StoreCheckStatus.values.firstWhere(
          (e) => e.name == data['storeCheckStatus'],
          orElse: () => StoreCheckStatus.notChecked,
        ),
        storeCheckScore: data['storeCheckScore'] != null
            ? (data['storeCheckScore'] as num).toInt()
            : null,
        storeCheckReason: data['storeCheckReason'],
        matchedStoreReviewId: data['matchedStoreReviewId'],
        matchedStoreUserName: data['matchedStoreUserName'],
        matchedStoreRating: data['matchedStoreRating'] != null
            ? (data['matchedStoreRating'] as num).toInt()
            : null,
        matchedStoreReviewText: data['matchedStoreReviewText'],
        lastStoreCheckedAt: data['lastStoreCheckedAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (data['lastStoreCheckedAt'] as num).toInt())
            : null,
        createdAt: data['createdAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (data['createdAt'] as num).toInt())
            : DateTime.now(),
        submittedAt: data['submittedAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (data['submittedAt'] as num).toInt())
            : null,
        reviewedAt: data['reviewedAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (data['reviewedAt'] as num).toInt())
            : null,
        deadline: data['deadline'] != null
            ? DateTime.fromMillisecondsSinceEpoch(
                (data['deadline'] as num).toInt())
            : DateTime.now().add(const Duration(hours: 48)),
      );
    } catch (e, stackTrace) {
      debugPrint(
          'ReviewModel.fromRTDB parse_error: $e\nData: $data\n$stackTrace');
      rethrow;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'listingId': listingId,
      'reviewerId': reviewerId,
      'reviewerName': reviewerName,
      'reviewerPhotoUrl': reviewerPhotoUrl,
      'listingOwnerId': listingOwnerId,
      'platformProfileName': platformProfileName,
      'screenshotUrl': screenshotUrl,
      'status': status.name,
      'rejectionReason': rejectionReason,
      'storeCheckStatus': storeCheckStatus.name,
      'storeCheckScore': storeCheckScore,
      'storeCheckReason': storeCheckReason,
      'matchedStoreReviewId': matchedStoreReviewId,
      'matchedStoreUserName': matchedStoreUserName,
      'matchedStoreRating': matchedStoreRating,
      'matchedStoreReviewText': matchedStoreReviewText,
      'lastStoreCheckedAt': lastStoreCheckedAt?.millisecondsSinceEpoch,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'submittedAt': submittedAt?.millisecondsSinceEpoch,
      'reviewedAt': reviewedAt?.millisecondsSinceEpoch,
      'deadline': deadline.millisecondsSinceEpoch,
    };
  }
}

enum TransactionType {
  deposit('Bakiye Yükleme'),
  withdrawal('Çekim'),
  escrowLock('Escrow Kilitle'),
  escrowRelease('Escrow Serbest Bırak'),
  reviewPayment('Review Ödemesi'),
  commission('Komisyon'),
  refund('İade');

  final String displayName;
  const TransactionType(this.displayName);
}

class WalletTransaction {
  final String id;
  final String userId;
  final TransactionType type;
  final double amount;
  final double balanceAfter;
  final String? description;
  final String? relatedListingId;
  final String? relatedReviewId;
  final DateTime createdAt;

  WalletTransaction({
    required this.id,
    required this.userId,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    this.description,
    this.relatedListingId,
    this.relatedReviewId,
    required this.createdAt,
  });

  bool get isIncome => amount > 0;

  factory WalletTransaction.fromRTDB(String key, Map<dynamic, dynamic> data) {
    return WalletTransaction(
      id: key,
      userId: data['userId'] ?? '',
      type: TransactionType.values.firstWhere(
        (e) => e.name == data['type'],
        orElse: () => TransactionType.deposit,
      ),
      amount: (data['amount'] ?? 0).toDouble(),
      balanceAfter: (data['balanceAfter'] ?? 0).toDouble(),
      description: data['description'],
      relatedListingId: data['relatedListingId'],
      relatedReviewId: data['relatedReviewId'],
      createdAt: data['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['createdAt'] as int)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'type': type.name,
      'amount': amount,
      'balanceAfter': balanceAfter,
      'description': description,
      'relatedListingId': relatedListingId,
      'relatedReviewId': relatedReviewId,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }
}
