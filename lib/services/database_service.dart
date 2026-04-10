import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../models/user_model.dart';
import '../core/constants.dart';

class DatabaseService {
  final FirebaseDatabase _db = FirebaseDatabase.instance;

  // ============ CRYPTO DEPOSITS ============

  Future<void> createDepositIntent(
      String userId, double amountTry, double exactAmountUsdt) async {
    final intentRef = _db.ref().child(AppConstants.depositIntentsCollection).push();
    await intentRef.set({
      'userId': userId,
      'amountTry': amountTry,
      'exactAmountUsdt': exactAmountUsdt, // Küsüratlı eşleşecek ödeme (örn: 10.0014)
      'status': 'pending', //pending, completed, expired
      'createdAt': ServerValue.timestamp,
    });
  }

  Future<void> createWithdrawRequest(
      String userId, double amountTry, String bep20Address) async {
    final intentRef = _db.ref().child(AppConstants.withdrawRequestsCollection).push();
    await intentRef.set({
      'userId': userId,
      'amountTry': amountTry,
      'bep20Address': bep20Address,
      'status': 'pending',
      'createdAt': ServerValue.timestamp,
    });
    
    // Decrease user wallet balance directly so they can't withdraw twice
    final userRef = _db.ref().child(AppConstants.usersCollection).child(userId);
    final userSnap = await userRef.child('walletBalance').get();
    final currentBalance = (userSnap.value as num?)?.toDouble() ?? 0.0;
    final newBalance = currentBalance - amountTry;
    await userRef.update({'walletBalance': newBalance});

    // Add a WalletTransaction for history
    final txRef = _db.ref().child(AppConstants.transactionsCollection).push();
    await txRef.set({
      'userId': userId,
      'amount': -amountTry,
      'balanceAfter': newBalance,
      'type': TransactionType.withdrawal.name,
      'createdAt': ServerValue.timestamp,
      'description': 'Çekim Talebi Alındı',
      'relatedId': intentRef.key,
    });
  }

  // ============ LISTINGS ============

  Future<String> createListing(ListingModel listing) async {
    final ref = _db.ref().child(AppConstants.listingsCollection).push();
    await ref.set(listing.toMap());
    
    // Increment owner's listing count
    final userRef = _db.ref().child(AppConstants.usersCollection).child(listing.ownerId);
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
          .map((e) => ListingModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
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
          .map((e) => ListingModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<ListingModel?> getListing(String listingId) async {
    final snapshot = await _db.ref().child(AppConstants.listingsCollection).child(listingId).get();
    if (snapshot.exists && snapshot.value != null) {
      final data = snapshot.value;
      if (data is Map) {
        return ListingModel.fromRTDB(snapshot.key!, data as Map<dynamic, dynamic>);
      }
    }
    return null;
  }

  Stream<ListingModel?> getListingStream(String listingId) {
    debugPrint('getListingStream called for listingId: $listingId');
    return _db.ref().child(AppConstants.listingsCollection).child(listingId).onValue.map((event) {
      debugPrint('getListingStream event received. exists: ${event.snapshot.exists}');
      try {
        if (event.snapshot.exists && event.snapshot.value != null) {
          final data = event.snapshot.value;
          if (data is Map) {
            return ListingModel.fromRTDB(event.snapshot.key!, data as Map<dynamic, dynamic>);
          } else {
            debugPrint('getListingStream error: data is not a Map. It is ${data.runtimeType}');
          }
        }
        return null;
      } catch (e, stack) {
        debugPrint('getListingStream mapping error: $e\n$stack');
        // Hata durumunda loadingte takılmasın, hata ekranı göstersin
        throw Exception('İlan verisi işlenemedi: $e');
      }
    });
  }

  Future<void> updateListing(String listingId, Map<String, dynamic> data) async {
    await _db.ref().child(AppConstants.listingsCollection).child(listingId).update(data);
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
          .map((e) => ListingModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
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
        .map((e) => ReviewModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
        .toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Stream<List<ReviewModel>> getReviewsForListing(String listingId) {
    return _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingId')
        .equalTo(listingId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map((e) => ReviewModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ReviewModel>> getReviewsByReviewer(String reviewerId) {
    return _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('reviewerId')
        .equalTo(reviewerId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map((e) => ReviewModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Stream<List<ReviewModel>> getPendingReviewsForOwner(String ownerId) {
    // RTDB doesn't query multiple fields effectively without compound keys. 
    // We will query listingOwnerId and do local filtering for 'status' == 'submitted'
    return _db
        .ref()
        .child(AppConstants.reviewsCollection)
        .orderByChild('listingOwnerId')
        .equalTo(ownerId)
        .onValue
        .map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>? ?? {};
      final items = data.entries
          .map((e) => ReviewModel.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
          .where((e) => e.status == ReviewStatus.submitted)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<void> updateReview(String reviewId, Map<String, dynamic> data) async {
    await _db.ref().child(AppConstants.reviewsCollection).child(reviewId).update(data);
  }

  Future<void> submitReview(String reviewId, String screenshotUrl) async {
    await _db.ref().child(AppConstants.reviewsCollection).child(reviewId).update({
      'screenshotUrl': screenshotUrl,
      'status': ReviewStatus.submitted.name,
      'submittedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> approveReview(ReviewModel review) async {
    final updates = <String, dynamic>{
      '/${AppConstants.reviewsCollection}/${review.id}/status': ReviewStatus.approved.name,
      '/${AppConstants.reviewsCollection}/${review.id}/reviewedAt': DateTime.now().millisecondsSinceEpoch,
    };
    
    // 1. Update listing completed reviews count
    final listingSnap = await _db.ref().child(AppConstants.listingsCollection).child(review.listingId).get();
    if (listingSnap.exists) {
      final listingData = listingSnap.value as Map<dynamic, dynamic>;
      final currentCount = (listingData['completedReviews'] as int?) ?? 0;
      final pricePerReview = (listingData['pricePerReview'] as num?)?.toDouble() ?? 0.0;
      final ownerId = listingData['ownerId'] as String?;
      
      updates['/${AppConstants.listingsCollection}/${review.listingId}/completedReviews'] = currentCount + 1;

      // 2. Reduce Owner's Escrow Balance
      if (ownerId != null) {
        final ownerSnap = await _db.ref().child(AppConstants.usersCollection).child(ownerId).child('escrowBalance').get();
        final currentEscrow = (ownerSnap.value as num?)?.toDouble() ?? 0.0;
        final commissionDeduction = pricePerReview * (1 + AppConstants.commissionRate);
        updates['/${AppConstants.usersCollection}/$ownerId/escrowBalance'] = currentEscrow - commissionDeduction;
      }

      // 3. Increase Reviewer's Wallet Balance
      final reviewerSnap = await _db.ref().child(AppConstants.usersCollection).child(review.reviewerId).child('walletBalance').get();
      final currentWallet = (reviewerSnap.value as num?)?.toDouble() ?? 0.0;
      final newBalance = currentWallet + pricePerReview;
      updates['/${AppConstants.usersCollection}/${review.reviewerId}/walletBalance'] = newBalance;
      
      await _db.ref().update(updates);

      // 4. Add wallet transaction history for the reviewer
      final txRef = _db.ref().child(AppConstants.transactionsCollection).push();
      await txRef.set({
        'userId': review.reviewerId,
        'amount': pricePerReview,
        'balanceAfter': newBalance,
        'type': TransactionType.deposit.name,
        'createdAt': ServerValue.timestamp,
        'description': 'Görev Kazancı (Review Onaylandı)',
        'relatedId': review.id,
      });
    } else {
      await _db.ref().update(updates); // just update status if listing missing
    }
  }

  Future<void> rejectReview(String reviewId, String reason) async {
    await _db.ref().child(AppConstants.reviewsCollection).child(reviewId).update({
      'status': ReviewStatus.rejected.name,
      'rejectionReason': reason,
      'reviewedAt': DateTime.now().millisecondsSinceEpoch,
    });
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
          .map((e) => WalletTransaction.fromRTDB(e.key.toString(), e.value as Map<dynamic, dynamic>))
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
    
    await ref.update({
      'trustScore': currentScore + delta,
    });
  }

  Future<void> incrementCompletedReviews(String userId) async {
    final ref = _db.ref().child(AppConstants.usersCollection).child(userId);
    final snapshot = await ref.child('completedReviews').get();
    final count = (snapshot.value as int?) ?? 0;
    
    await ref.update({
      'completedReviews': count + 1,
    });
  }

  Stream<UserModel?> getUserStream(String userId) {
    return _db.ref().child(AppConstants.usersCollection).child(userId).onValue.map((event) {
      if (event.snapshot.exists) {
        return UserModel.fromRTDB(event.snapshot.key!, event.snapshot.value as Map<dynamic, dynamic>);
      }
      return null;
    });
  }
}
