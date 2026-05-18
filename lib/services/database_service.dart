import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../models/user_model.dart';
import '../models/notification_model.dart';
import '../models/withdrawal_request_model.dart';
import '../core/constants.dart';

import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';

class DatabaseService {
  final FirebaseDatabase _db = FirebaseDatabase.instance;

  // ============ CRYPTO DEPOSITS ============

  Future<void> createDepositIntent(
    String userId,
    double amountTry,
    double exactAmountUsdt,
  ) async {
    final intentRef =
        _db.ref().child(AppConstants.depositIntentsCollection).push();
    final txRef = _db.ref().child(AppConstants.transactionsCollection).push();

    await intentRef.set({
      'userId': userId,
      'amountTry': amountTry,
      'exactAmountUsdt': exactAmountUsdt,
      'status': 'pending',
      'createdAt': ServerValue.timestamp,
      'txId': txRef.key, // Worker onaylayinca bu islemi de Tamamlandi yapacak
    });

    // Add a WalletTransaction for history (Pending Deposit)
    final userSnap = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userId)
        .child('walletBalance')
        .get();
    final currentBalance = (userSnap.value as num?)?.toDouble() ?? 0.0;

    await txRef.set({
      'userId': userId,
      'amount': amountTry,
      'balanceAfter': currentBalance,
      'type': TransactionType.deposit.name,
      'createdAt': ServerValue.timestamp,
      'description': 'Bakiye Yükleme (Bekliyor - Kripto Ağı)',
      'relatedId': intentRef.key,
    });
  }

  Future<void> createWithdrawRequest(
    String userId,
    double amountTry,
    String destination, {
    String payoutMethod = 'crypto',
    String? ibanFullName,
    String? iban,
    double? cryptoAmountUsdt,
    double? cryptoRateTry,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("Oturum bulunamadı");

    final idToken = await user.getIdToken();
    try {
      final response = await http.post(
        Uri.parse('${AppConstants.workerBaseUrl}/api/withdraw'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'amount': amountTry,
          'address': destination,
          'payoutMethod': payoutMethod,
          'ibanFullName': ibanFullName,
          'iban': iban,
          'cryptoCurrency': payoutMethod == 'crypto' ? 'USDT' : null,
          'cryptoNetwork': payoutMethod == 'crypto' ? 'BEP20' : null,
          'cryptoAmountUsdt': cryptoAmountUsdt,
          'cryptoRateTry': cryptoRateTry,
        }),
      );

      final respData = jsonDecode(response.body);
      if (response.statusCode != 200 || respData['success'] != true) {
        throw Exception(respData['error'] ?? 'Bilinmeyen sunucu hatası');
      }
    } catch (e) {
      debugPrint('Cloudflare Error: $e');
      throw Exception('Çekim talebi oluşturulamadı: $e');
    }
  }

  Stream<List<WithdrawalRequestModel>> getWithdrawalRequests() {
    return _db
        .ref()
        .child(AppConstants.withdrawRequestsCollection)
        .onValue
        .asyncMap((event) async {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};

      final items = await Future.wait(data.entries.map((entry) async {
        final requestData = entry.value as Map<dynamic, dynamic>;
        final userId = requestData['userId']?.toString() ?? '';
        Map<dynamic, dynamic>? userData;

        if (userId.isNotEmpty) {
          final userSnapshot = await _db
              .ref()
              .child(AppConstants.usersCollection)
              .child(userId)
              .get();
          if (userSnapshot.value is Map) {
            userData = userSnapshot.value as Map<dynamic, dynamic>;
          }
        }

        return WithdrawalRequestModel.fromRTDB(
          entry.key.toString(),
          requestData,
          userData: userData,
        );
      }));

      items.sort((a, b) {
        if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
        return b.createdAt.compareTo(a.createdAt);
      });
      return items;
    });
  }

  Future<void> completeWithdrawalRequest(String requestId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("Oturum bulunamadı");

    final idToken = await user.getIdToken();
    try {
      final response = await http.post(
        Uri.parse(
          '${AppConstants.workerBaseUrl}/api/admin/complete-withdrawal',
        ),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({'requestId': requestId}),
      );

      final respData = jsonDecode(response.body);
      if (response.statusCode != 200 || respData['success'] != true) {
        throw Exception(respData['error'] ?? 'Bilinmeyen sunucu hatası');
      }
    } catch (e) {
      throw Exception('Çekim tamamlanamadı: $e');
    }
  }

  Future<Map<String, dynamic>> triggerStoreReviewMonitor() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("Oturum bulunamadı");

    final idToken = await user.getIdToken();
    try {
      final response = await http.post(
        Uri.parse(
            '${AppConstants.workerBaseUrl}/api/admin/store-review-monitor'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
      );

      final respData = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 || respData['success'] != true) {
        throw Exception(respData['error'] ??
            respData['message'] ??
            'Bilinmeyen sunucu hatası');
      }
      return respData;
    } catch (e) {
      throw Exception('Store review kontrolü başlatılamadı: $e');
    }
  }

  // ============ LISTINGS ============

  Future<String> createListing(ListingModel listing) async {
    final ref = _db.ref().child(AppConstants.listingsCollection).push();
    await ref.set(listing.toMap());

    // Increment owner's listing count
    final userRef =
        _db.ref().child(AppConstants.usersCollection).child(listing.ownerId);
    final userSnapshot = await userRef.child('createdListings').get();
    final currentCount = (userSnapshot.value as int?) ?? 0;
    await userRef.update({'createdListings': currentCount + 1});

    return ref.key!;
  }

  Stream<List<ListingModel>> getActiveListings() {
    return _db
        .ref()
        .child(AppConstants.listingsCollection)
        .orderByChild('status')
        .equalTo(ListingStatus.active.name)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => ListingModel.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ListingModel>> getListingsByOwner(String ownerId) {
    return _db
        .ref()
        .child(AppConstants.listingsCollection)
        .orderByChild('ownerId')
        .equalTo(ownerId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => ListingModel.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<ListingModel?> getListing(String listingId) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.listingsCollection)
        .child(listingId)
        .get();
    if (snapshot.exists && snapshot.value != null) {
      final data = snapshot.value;
      if (data is Map) {
        return ListingModel.fromRTDB(
          snapshot.key!,
          data as Map<dynamic, dynamic>,
        );
      }
    }
    return null;
  }

  Stream<ListingModel?> getListingStream(String listingId) async* {
    debugPrint('getListingStream called for listingId: $listingId');

    // Web üzerinde aktif bir 'listings' query'si varken doğrudan child'a onValue atıldığında
    // ilk event'in takılma (gelmeme) sorununu aşmak için önce get() ile ilk veriyi yolluyoruz.
    try {
      final snap = await _db
          .ref()
          .child(AppConstants.listingsCollection)
          .child(listingId)
          .get();
      if (snap.exists && snap.value != null) {
        final data = snap.value;
        if (data is Map) {
          yield ListingModel.fromRTDB(snap.key!, data as Map<dynamic, dynamic>);
        }
      } else {
        yield null; // Eğer ilan yoksa null döndür
      }
    } catch (e) {
      debugPrint('getListingStream initial get error $e');
      // Hata olsa bile onValue'ya geçmeye çalış
    }

    // Gerçek zamanlı güncellemeler için onValue dinlemesini ekle
    yield* _db
        .ref()
        .child(AppConstants.listingsCollection)
        .child(listingId)
        .onValue
        .map((event) {
      debugPrint(
        'getListingStream event received. exists: ${event.snapshot.exists}',
      );
      try {
        if (event.snapshot.exists && event.snapshot.value != null) {
          final data = event.snapshot.value;
          if (data is Map) {
            return ListingModel.fromRTDB(
              event.snapshot.key!,
              data as Map<dynamic, dynamic>,
            );
          } else {
            debugPrint(
              'getListingStream error: data is not a Map. It is ${data.runtimeType}',
            );
          }
        }
        return null;
      } catch (e, stack) {
        debugPrint('getListingStream mapping error: $e\n$stack');
        throw Exception('İlan verisi işlenemedi: $e');
      }
    });
  }

  Future<void> updateListing(
    String listingId,
    Map<String, dynamic> data,
  ) async {
    await _db
        .ref()
        .child(AppConstants.listingsCollection)
        .child(listingId)
        .update(data);
  }

  Future<void> stopListing(ListingModel listing, UserModel owner) async {
    // 1. Get pending reviews
    final snapshot = await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingId')
        .equalTo(listing.id)
        .get();

    int pendingCount = 0;
    final List<String> reviewersToNotify = [];

    if (snapshot.exists && snapshot.value != null) {
      final data = snapshot.value as Map<dynamic, dynamic>;
      for (final value in data.values) {
        if (value['status'] == ReviewStatus.submitted.name) {
          pendingCount++;
        }
        // Eğer reviewer bir şekilde bu ilanla etkileşimdeyse (pending veya submitted) bildirim atalım
        if (value['reviewerId'] != null) {
          reviewersToNotify.add(value['reviewerId']);
        }
      }
    }

    // Görev yapanlara bildirim gönder
    for (final rId in reviewersToNotify) {
      await sendNotification(
        userId: rId,
        title: 'İlan İptal Edildi',
        message:
            'Görev aldığınız bir ilan sahibi tarafından durduruldu. Teslim ettiğiniz kanıtlar incelenecektir.',
        type: NotificationType.listingCancelled,
        relatedId: listing.id,
      );
    }

    // 2. Calculate remaining budget to refund
    final remainingReviews =
        (listing.requestedReviews - listing.completedReviews - pendingCount)
            .toInt();
    if (remainingReviews > 0) {
      final perCost = listing.totalCost / listing.requestedReviews;
      final refundAmount = remainingReviews * perCost;

      // 3. Update wallet and escrow
      final newWallet = owner.walletBalance + refundAmount;
      final newEscrow = owner.escrowBalance - refundAmount;

      await updateUserBalance(owner.uid, newWallet);
      await updateUserEscrow(owner.uid, newEscrow);

      // 4. Add transaction history
      final txRef = _db.ref().child(AppConstants.transactionsCollection).push();
      await txRef.set({
        'userId': owner.uid,
        'amount': refundAmount,
        'balanceAfter': newWallet,
        'type': TransactionType.deposit.name,
        'createdAt': ServerValue.timestamp,
        'description': 'İlan İptal İadesi',
        'relatedId': listing.id,
      });
    }

    // 5. Update listing status and target
    final newTarget = listing.completedReviews + pendingCount;
    await _db
        .ref()
        .child(AppConstants.listingsCollection)
        .child(listing.id)
        .update({
      'status': ListingStatus.cancelled.name,
      'requestedReviews': newTarget > 0 ? newTarget : 0,
    });
  }

  Stream<List<ListingModel>> getListingsByPlatform(ReviewPlatform platform) {
    return _db
        .ref()
        .child(AppConstants.listingsCollection)
        .orderByChild('platform')
        .equalTo(platform.name)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => ListingModel.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .where((element) => element.status == ListingStatus.active)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  // ============ REVIEWS ============

  Future<String> createReview(ReviewModel review) async {
    final ref = _db.ref().child(AppConstants.reviewsCollection).push();
    await ref.set(review.toMap());
    return ref.key!;
  }

  Future<List<ReviewModel>> getReviewsForListingFuture(String listingId) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingId')
        .equalTo(listingId)
        .get();

    final data = snapshot.value as Map<dynamic, dynamic>? ?? {};
    final items = data.entries
        .map(
          (e) => ReviewModel.fromRTDB(
            e.key.toString(),
            e.value as Map<dynamic, dynamic>,
          ),
        )
        .toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Stream<List<ReviewModel>> getReviewsForListing(String listingId) async* {
    final query = _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingId')
        .equalTo(listingId);

    try {
      final snapshot = await query.get();
      final items = _reviewsFromSnapshotValue(snapshot.value);
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      yield items;
    } catch (e) {
      debugPrint('getReviewsForListing initial get error $e');
    }

    yield* query.onValue.map((event) {
      final items = _reviewsFromSnapshotValue(event.snapshot.value);
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ReviewModel>> getReviewsByReviewer(String reviewerId) async* {
    final query = _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('reviewerId')
        .equalTo(reviewerId);

    try {
      final snapshot = await query.get();
      final items = _reviewsFromSnapshotValue(snapshot.value);
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      yield items;
    } catch (e) {
      debugPrint('getReviewsByReviewer initial get error $e');
    }

    yield* query.onValue.map((event) {
      final items = _reviewsFromSnapshotValue(event.snapshot.value);
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ReviewModel>> getPendingReviewsForOwner(String ownerId) async* {
    // RTDB doesn't query multiple fields effectively without compound keys.
    // We will query listingOwnerId and do local filtering for 'status' == 'submitted'
    final query = _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingOwnerId')
        .equalTo(ownerId);

    try {
      final snapshot = await query.get();
      final items = _reviewsFromSnapshotValue(snapshot.value)
          .where((e) => e.status == ReviewStatus.submitted)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      yield items;
    } catch (e) {
      debugPrint('getPendingReviewsForOwner initial get error $e');
    }

    yield* query.onValue.map((event) {
      final items = _reviewsFromSnapshotValue(event.snapshot.value)
          .where((e) => e.status == ReviewStatus.submitted)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ReviewModel>> getSubmittedReviewsForAdmin() {
    return _db.ref().child(AppConstants.reviewsCollection).onValue.map((
      event,
    ) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => ReviewModel.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .where((e) => e.status == ReviewStatus.submitted)
          .toList();
      items.sort(
          (a, b) => b.submittedAtOrCreated.compareTo(a.submittedAtOrCreated));
      return items;
    });
  }

  List<ReviewModel> _reviewsFromSnapshotValue(Object? value) {
    final data = value as Map<dynamic, dynamic>? ?? {};
    return data.entries
        .where((e) => e.value is Map)
        .map(
          (e) => ReviewModel.fromRTDB(
            e.key.toString(),
            e.value as Map<dynamic, dynamic>,
          ),
        )
        .toList();
  }

  Future<void> updateReview(String reviewId, Map<String, dynamic> data) async {
    await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .child(reviewId)
        .update(data);
  }

  Future<void> submitReview(ReviewModel review, String screenshotUrl) async {
    await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .child(review.id)
        .update({
      'screenshotUrl': screenshotUrl,
      'status': ReviewStatus.submitted.name,
      'submittedAt': DateTime.now().millisecondsSinceEpoch,
    });

    // İlan sahibine bildirim gönder
    await sendNotification(
      userId: review.listingOwnerId,
      title: 'Yeni Kanıt Yüklendi!',
      message:
          '${review.reviewerName} az önce görev kanıtı yükledi, onayını bekliyor.',
      type: NotificationType.reviewSubmitted,
      relatedId: review.listingId,
    );
  }

  Future<void> approveReview(ReviewModel review) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("Oturum bulunamadı");

    final idToken = await user.getIdToken();
    try {
      final response = await http.post(
        Uri.parse('${AppConstants.workerBaseUrl}/api/approve-review'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({'reviewId': review.id}),
      );

      final respData = jsonDecode(response.body);
      if (response.statusCode != 200 || respData['success'] != true) {
        throw Exception(respData['error'] ?? 'Bilinmeyen sunucu hatası');
      }
    } catch (e) {
      throw Exception('Görev onaylanamadı: $e');
    }
  }

  Future<void> rejectReview(ReviewModel review, String reason) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception("Oturum bulunamadı");

    final idToken = await user.getIdToken();
    try {
      final response = await http.post(
        Uri.parse('${AppConstants.workerBaseUrl}/api/reject-review'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({'reviewId': review.id, 'reason': reason}),
      );

      final respData = jsonDecode(response.body);
      if (response.statusCode != 200 || respData['success'] != true) {
        throw Exception(respData['error'] ?? 'Bilinmeyen sunucu hatası');
      }
    } catch (e) {
      throw Exception('Görev reddedilemedi: $e');
    }
  }

  Future<void> deleteReview(String reviewId) async {
    await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .child(reviewId)
        .remove();
  }

  Future<bool> hasReviewedListing(String reviewerId, String listingId) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('reviewerId')
        .equalTo(reviewerId)
        .once();

    final data = snapshot.snapshot.value as Map<dynamic, dynamic>? ?? {};
    final reviews = data.values.map((e) => e as Map<dynamic, dynamic>).toList();

    for (final rev in reviews) {
      if (rev['listingId'] == listingId) return true;
    }
    return false;
  }

  // ============ WALLET / TRANSACTIONS ============

  Future<void> addTransaction(WalletTransaction transaction) async {
    final ref = _db.ref().child(AppConstants.transactionsCollection).push();
    await ref.set(transaction.toMap());
  }

  Stream<List<WalletTransaction>> getUserTransactions(String userId) {
    return _db
        .ref()
        .child(AppConstants.transactionsCollection)
        .orderByChild('userId')
        .equalTo(userId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => WalletTransaction.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<void> updateUserBalance(String userId, double newBalance) async {
    await _db.ref().child(AppConstants.usersCollection).child(userId).update({
      'walletBalance': newBalance,
    });
  }

  Future<void> updateUserEscrow(String userId, double newEscrow) async {
    await _db.ref().child(AppConstants.usersCollection).child(userId).update({
      'escrowBalance': newEscrow,
    });
  }

  Future<void> updateTrustScore(String userId, int delta) async {
    final ref = _db.ref().child(AppConstants.usersCollection).child(userId);
    final snapshot = await ref.child('trustScore').get();
    final currentScore = (snapshot.value as int?) ?? 0;

    await ref.update({'trustScore': currentScore + delta});
  }

  Future<void> incrementCompletedReviews(String userId) async {
    final ref = _db.ref().child(AppConstants.usersCollection).child(userId);
    final snapshot = await ref.child('completedReviews').get();
    final count = (snapshot.value as int?) ?? 0;

    await ref.update({'completedReviews': count + 1});
  }

  Stream<UserModel?> getUserStream(String userId) {
    return _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userId)
        .onValue
        .map((event) {
      if (event.snapshot.exists) {
        return UserModel.fromRTDB(
          event.snapshot.key!,
          event.snapshot.value as Map<dynamic, dynamic>,
        );
      }
      return null;
    });
  }

  // ============ NOTIFICATIONS ============

  Future<void> sendNotification({
    required String userId,
    required String title,
    required String message,
    required NotificationType type,
    String? relatedId,
  }) async {
    final ref = _db.ref().child(AppConstants.notificationsCollection).push();
    final notif = NotificationModel(
      id: ref.key!,
      userId: userId,
      title: title,
      message: message,
      type: type,
      relatedId: relatedId,
      createdAt: DateTime.now(),
    );
    await ref.set(notif.toMap());
  }

  Stream<List<NotificationModel>> getNotificationsStream(String userId) {
    return _db
        .ref()
        .child(AppConstants.notificationsCollection)
        .orderByChild('userId')
        .equalTo(userId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map(
            (e) => NotificationModel.fromRTDB(
              e.key.toString(),
              e.value as Map<dynamic, dynamic>,
            ),
          )
          .toList();
      items.sort(
        (a, b) => b.createdAt.compareTo(a.createdAt),
      ); // Yeni olan en üstte
      return items;
    });
  }

  Future<void> markNotificationAsRead(String notificationId) async {
    await _db
        .ref()
        .child(AppConstants.notificationsCollection)
        .child(notificationId)
        .update({'isRead': true});
  }
}
