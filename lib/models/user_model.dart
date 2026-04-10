

class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
  final String? bio;
  final double walletBalance;
  final double escrowBalance;
  final double pendingWithdrawals;
  final int trustScore;
  final int completedReviews;
  final int createdListings;
  final DateTime createdAt;
  final DateTime lastLoginAt;
  final String? lastSignInProvider;

  UserModel({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.bio,
    this.walletBalance = 0.0,
    this.escrowBalance = 0.0,
    this.pendingWithdrawals = 0.0,
    this.trustScore = 0,
    this.completedReviews = 0,
    this.createdListings = 0,
    required this.createdAt,
    required this.lastLoginAt,
    this.lastSignInProvider,
  });

  String get trustLevel {
    if (trustScore >= 51) return 'Güvenilir';
    if (trustScore >= 11) return 'Orta Seviye';
    return 'Yeni';
  }

  int get trustStars {
    if (trustScore >= 100) return 5;
    if (trustScore >= 50) return 4;
    if (trustScore >= 20) return 3;
    if (trustScore >= 5) return 2;
    return 1;
  }

  int get maxActiveTasks {
    if (trustScore >= 51) return 10;
    if (trustScore >= 11) return 5;
    return 2;
  }

  factory UserModel.fromRTDB(String key, Map<dynamic, dynamic> data) {
    return UserModel(
      uid: key,
      email: data['email'] ?? '',
      displayName: data['displayName'] ?? '',
      photoUrl: data['photoUrl'],
      bio: data['bio'],
      walletBalance: (data['walletBalance'] ?? 0).toDouble(),
      escrowBalance: (data['escrowBalance'] ?? 0).toDouble(),
      pendingWithdrawals: (data['pendingWithdrawals'] ?? 0).toDouble(),
      trustScore: data['trustScore'] ?? 0,
      completedReviews: data['completedReviews'] ?? 0,
      createdListings: data['createdListings'] ?? 0,
      createdAt: data['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['createdAt'] as int)
          : DateTime.now(),
      lastLoginAt: data['lastLoginAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['lastLoginAt'] as int)
          : DateTime.now(),
      lastSignInProvider: data['lastSignInProvider'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'bio': bio,
      'walletBalance': walletBalance,
      'escrowBalance': escrowBalance,
      'pendingWithdrawals': pendingWithdrawals,
      'trustScore': trustScore,
      'completedReviews': completedReviews,
      'createdListings': createdListings,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'lastLoginAt': lastLoginAt.millisecondsSinceEpoch,
      'lastSignInProvider': lastSignInProvider,
    };
  }

  UserModel copyWith({
    String? displayName,
    String? photoUrl,
    String? bio,
    double? walletBalance,
    double? escrowBalance,
    double? pendingWithdrawals,
    int? trustScore,
    int? completedReviews,
    int? createdListings,
    DateTime? lastLoginAt,
    String? lastSignInProvider,
  }) {
    return UserModel(
      uid: uid,
      email: email,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      bio: bio ?? this.bio,
      walletBalance: walletBalance ?? this.walletBalance,
      escrowBalance: escrowBalance ?? this.escrowBalance,
      pendingWithdrawals: pendingWithdrawals ?? this.pendingWithdrawals,
      trustScore: trustScore ?? this.trustScore,
      completedReviews: completedReviews ?? this.completedReviews,
      createdListings: createdListings ?? this.createdListings,
      createdAt: createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      lastSignInProvider: lastSignInProvider ?? this.lastSignInProvider,
    );
  }
}
