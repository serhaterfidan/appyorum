import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../models/notification_model.dart';
import '../models/withdrawal_request_model.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../services/storage_service.dart';
import '../core/constants.dart';

// ============ SERVICES ============

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final databaseServiceProvider = Provider<DatabaseService>(
  (ref) => DatabaseService(),
);
final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService(),
);

// ============ AUTH ============

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.read(authServiceProvider).authStateChanges;
});

final currentUserProvider =
    StateNotifierProvider<CurrentUserNotifier, AsyncValue<UserModel?>>((ref) {
  return CurrentUserNotifier(ref);
});

class CurrentUserNotifier extends StateNotifier<AsyncValue<UserModel?>> {
  final Ref _ref;
  StreamSubscription? _subscription;

  CurrentUserNotifier(this._ref) : super(const AsyncValue.loading()) {
    // Initial fetch sync
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _listenToUser(user.uid);
    } else {
      state = const AsyncValue.data(null);
    }

    _ref.listen(authStateProvider, (previous, next) {
      next.whenData((user) {
        if (user != null) {
          _listenToUser(user.uid);
        } else {
          _subscription?.cancel();
          state = const AsyncValue.data(null);
        }
      });
    });
  }

  void _listenToUser(String uid) {
    _subscription?.cancel();
    _subscription =
        _ref.read(databaseServiceProvider).getUserStream(uid).listen((
      user,
    ) async {
      if (user == null) {
        // Self-healing: if auth user exists but RTDB doc is missing, create it
        final firebaseUser = FirebaseAuth.instance.currentUser;
        if (firebaseUser != null && firebaseUser.uid == uid) {
          await _ref.read(authServiceProvider).createMissingUser(firebaseUser);
        } else {
          state = const AsyncValue.data(null);
        }
      } else {
        state = AsyncValue.data(user);
      }
    }, onError: (e) => state = AsyncValue.error(e, StackTrace.current));
  }

  Future<void> refresh() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _listenToUser(user.uid);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

// ============ LISTINGS ============

final activeListingsProvider = StreamProvider<List<ListingModel>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getActiveListings();
});

final myListingsProvider = StreamProvider<List<ListingModel>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getListingsByOwner(user.uid);
});

final listingDetailProvider =
    StreamProvider.autoDispose.family<ListingModel?, String>((ref, listingId) {
  return ref.read(databaseServiceProvider).getListingStream(listingId);
});

final allowedPlatformsProvider = Provider<List<ReviewPlatform>>((ref) {
  // authStateProvider yerine currentUserProvider'ı dinleyerek User modeline (ve lastSignInProvider'a) ulaşıyoruz.
  final userModel = ref.watch(currentUserProvider).value;
  if (userModel == null) return ReviewPlatform.values;

  if (userModel.lastSignInProvider == 'apple.com') {
    return [ReviewPlatform.appStore];
  } else if (userModel.lastSignInProvider == 'google.com') {
    return [ReviewPlatform.googlePlay, ReviewPlatform.googleMaps];
  }

  // E-posta ile giriş veya hata durumu: hepsini göster
  return ReviewPlatform.values;
});

final filteredListingsProvider =
    StreamProvider.family<List<ListingModel>, ReviewPlatform?>((ref, platform) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);

  final allowedPlatforms = ref.watch(allowedPlatformsProvider);

  if (platform != null && !allowedPlatforms.contains(platform)) {
    return Stream.value([]);
  }

  Stream<List<ListingModel>> baseStream;
  if (platform == null) {
    baseStream = ref.read(databaseServiceProvider).getActiveListings();
  } else {
    baseStream =
        ref.read(databaseServiceProvider).getListingsByPlatform(platform);
  }

  if (allowedPlatforms.length == ReviewPlatform.values.length) {
    return baseStream;
  }

  return baseStream.map(
    (listings) =>
        listings.where((l) => allowedPlatforms.contains(l.platform)).toList(),
  );
});

// ============ REVIEWS ============

final listingReviewsProvider = StreamProvider.family<List<ReviewModel>, String>(
  (ref, listingId) {
    final user = ref.watch(authStateProvider).value;
    if (user == null) return Stream.value([]);
    return ref.read(databaseServiceProvider).getReviewsForListing(listingId);
  },
);

final myReviewsProvider = StreamProvider<List<ReviewModel>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getReviewsByReviewer(user.uid);
});

final pendingApprovalsProvider = StreamProvider<List<ReviewModel>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getPendingReviewsForOwner(user.uid);
});

final adminSubmittedReviewsProvider = StreamProvider<List<ReviewModel>>((ref) {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return Stream.value([]);
  return ref.read(databaseServiceProvider).getSubmittedReviewsForAdmin();
});

// ============ WALLET ============

final userTransactionsProvider = StreamProvider<List<WalletTransaction>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getUserTransactions(user.uid);
});

final isAdminProvider = Provider<bool>((ref) {
  final userModelEmail = ref.watch(currentUserProvider).value?.email;
  final authEmail = ref.watch(authStateProvider).value?.email;
  final email =
      (userModelEmail?.isNotEmpty == true ? userModelEmail : authEmail)
          ?.toLowerCase();
  return email == AppConstants.adminEmail;
});

final withdrawalRequestsProvider = StreamProvider<List<WithdrawalRequestModel>>(
  (ref) {
    final isAdmin = ref.watch(isAdminProvider);
    if (!isAdmin) return Stream.value([]);
    return ref.read(databaseServiceProvider).getWithdrawalRequests();
  },
);

// ============ NOTIFICATIONS ============

final myNotificationsProvider = StreamProvider<List<NotificationModel>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value([]);
  return ref.read(databaseServiceProvider).getNotificationsStream(user.uid);
});

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final notificationsAsync = ref.watch(myNotificationsProvider);
  return notificationsAsync.when(
    data: (notifications) => notifications.where((n) => !n.isRead).length,
    loading: () => 0,
    error: (_, __) => 0,
  );
});

// ============ UI STATE ============

final selectedPlatformFilterProvider = StateProvider<ReviewPlatform?>(
  (ref) => null,
);

final selectedTabIndexProvider = StateProvider<int>((ref) => 0);

final localeProvider = StateProvider<String>((ref) => 'tr');
