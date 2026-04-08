class AppConstants {
  // App
  static const String appName = 'AppYorum';
  static const String appTagline = 'Yorum Yap, Para Kazan';
  
  // Commission
  static const double commissionRate = 0.15; // %15
  
  // Review limits
  static const int maxActiveTasksNewUser = 2;
  static const int maxActiveTasksMidUser = 5;
  static const int maxActiveTasksTrustedUser = 10;
  static const int dailyReviewLimitNew = 3;
  static const int dailyReviewLimitTrusted = 10;
  
  // Trust Score
  static const int trustScorePerSuccess = 2;
  static const int trustScorePenaltyReject = -5;
  static const int trustScorePenaltyDispute = -10;
  
  // Trust Levels
  static const int trustLevelMid = 11;
  static const int trustLevelTrusted = 51;
  
  // Time limits (hours)
  static const int maxScreenshotAge = 24;
  static const int reviewDeadlineHours = 48;
  
  // Min/Max values  
  static const double minReviewPrice = 5.0;
  static const double maxReviewPrice = 500.0;
  static const int minStarRating = 4;
  static const int maxReviewCount = 100;
  
  // Firestore Collections
  static const String usersCollection = 'users';
  static const String listingsCollection = 'listings';
  static const String reviewsCollection = 'reviews';
  static const String transactionsCollection = 'transactions';
  static const String depositIntentsCollection = 'deposit_intents'; // Yeni koleksiyon

  // Crypto Constants
  static const String masterUsdtWallet = 'TXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX'; // Sizin cüzdan adresiniz
  static const double usdToTryRate = 32.5; // USDT -> TRY Kuru (Dinamik yapılabilir)
  static const String reportsCollection = 'reports';
  
  // Storage Paths
  static const String avatarsPath = 'avatars';
  static const String screenshotsPath = 'screenshots';
}
