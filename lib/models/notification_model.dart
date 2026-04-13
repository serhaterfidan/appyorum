import 'package:firebase_database/firebase_database.dart';

enum NotificationType {
  reviewSubmitted, // "Yeni yorum talebi geldi" (for Listing owner)
  reviewApproved,  // "Yorumun onaylandı" (for Reviewer)
  reviewRejected,  // "Yorumun reddedildi" (for Reviewer)
  listingCancelled, // "İlan iptal edildi" (for pending Reviewers)
  reviewExpired,   // "Görev süresi doldu" (for Reviewer - auto cleanup)
  deadlineReminder, // "Görev süreniz azalıyor" (for Reviewer - 6h before)
  systemMessage,   // "Sistem uyarısı"
}

class NotificationModel {
  final String id;
  final String userId;
  final String title;
  final String message;
  final NotificationType type;
  final String? relatedId; // reviewId or listingId depending on context
  final bool isRead;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    this.relatedId,
    this.isRead = false,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'title': title,
      'message': message,
      'type': type.name,
      'relatedId': relatedId,
      'isRead': isRead,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  factory NotificationModel.fromRTDB(String key, Map<dynamic, dynamic> data) {
    return NotificationModel(
      id: key,
      userId: data['userId'] ?? '',
      title: data['title'] ?? '',
      message: data['message'] ?? '',
      type: NotificationType.values.firstWhere(
        (e) => e.name == data['type'],
        orElse: () => NotificationType.systemMessage,
      ),
      relatedId: data['relatedId'],
      isRead: data['isRead'] ?? false,
      createdAt: data['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['createdAt'])
          : DateTime.now(),
    );
  }
}
