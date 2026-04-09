class AppTranslations {
  static const Map<String, Map<String, String>> translations = {
    'tr': {
      'auth_title_desktop': 'Uygulamanı Zirveye Taşı,\nDeğerlendirerek Para Kazan!',
      'auth_subtitle_desktop': 'AppYorum; uygulama yayıncılarıyla gerçek ve onaylı kullanıcıları buluşturan güvenilir pazaryeridir.\n\nSadece gerçek cihazlardan yapılan organik değerlendirmelerle mağaza sıralamanı yükselt veya değerli yorumlarınla anında gelir elde et.',
      'auth_header_subtitle': 'Gerçek İnceleme Pazaryeri',
      'auth_welcome': 'Hoş Geldiniz',
      'auth_select_account': 'Devam etmek için bir hesap seçin',
      'auth_google': 'Google ile devam et',
      'auth_apple': 'Apple ile devam et',
      'splash_subtitle': 'Gerçek İnceleme Pazaryeri',
    },
    'en': {
      'auth_title_desktop': 'Boost Your App to the Top,\nReview to Earn!',
      'auth_subtitle_desktop': 'AppYorum is the trusted marketplace connecting publishers with real and verified users.\n\nSkyrocket your store rankings with organic reviews strictly from real devices, or start earning instantly as a reviewer.',
      'auth_header_subtitle': 'Real Review Marketplace',
      'auth_welcome': 'Welcome',
      'auth_select_account': 'Select an account to continue',
      'auth_google': 'Continue with Google',
      'auth_apple': 'Continue with Apple',
      'splash_subtitle': 'Real Review Marketplace',
    }
  };

  static String get(String langCode, String key) {
    return translations[langCode]?[key] ?? key;
  }
}
