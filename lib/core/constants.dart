class AppConstants {
  // App
  static const String appName = 'AppYorum';
  static const String appTagline = 'İlan ver, yorumla, para kazan';
  static const String adminEmail = 'colorsnative@gmail.com';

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
  static const double minReviewPrice = 10.0;
  static const double maxReviewPrice = 500.0;
  static const int minStarRating = 4;
  static const int maxReviewCount = 100;

  // Firestore Collections
  static const String usersCollection = 'users';
  static const String listingsCollection = 'listings';
  static const String reviewsCollection = 'reviews';
  static const String transactionsCollection = 'transactions';
  static const String depositIntentsCollection =
      'deposit_intents'; // Yeni koleksiyon
  static const String withdrawRequestsCollection =
      'withdraw_requests'; // Eklendi
  static const String notificationsCollection = 'notifications';

  // Crypto Constants
  static const String masterUsdtWallet =
      '0xa7cc464e8f3e82919b4a3bea8ee3df56ec265634'; // Şirket Binance Adresi
  static const double usdToTryRate =
      44.63; // USDT -> TRY Kuru (11 Nisan 2026 güncel)
  static const double minWithdrawTry = 200.0; // Minimum Çekim (TL)
  static const double minWithdrawUsdt =
      minWithdrawTry / usdToTryRate; // Çekimin USDT karşılığı

  // API Keys
  static const String mailgunApiKey = 'BURAYA_MAILGUN_API_KEY_GELECEK';

  static const String reportsCollection = 'reports';

  // Storage Paths
  static const String avatarsPath = 'avatars';
  static const String screenshotsPath = 'screenshots';

  // Cloudflare Worker URL
  static const String workerBaseUrl =
      'https://appyorum.colorsnative.workers.dev';
}
