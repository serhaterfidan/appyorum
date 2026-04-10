import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';
import '../models/notification_model.dart';
import '../providers/providers.dart';
import 'package:intl/intl.dart';

class NotificationsSheet extends ConsumerWidget {
  const NotificationsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(myNotificationsProvider);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle Bar
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                AppTheme.gradientText(
                  gradient: AppTheme.tealGradient,
                  child: const Text(
                    'Bildirimler',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    final notifs = notificationsAsync.valueOrNull ?? [];
                    for (var n in notifs.where((element) => !element.isRead)) {
                      ref.read(databaseServiceProvider).markNotificationAsRead(n.id);
                    }
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.textMuted,
                  ),
                  child: const Text('Tümünü Okundu İşaretle'),
                ),
              ],
            ),
          ),
          
          Flexible(
            child: notificationsAsync.when(
              data: (notifications) {
                if (notifications.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: Text(
                        'Henüz hiç bildirim yok.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: notifications.length,
                  itemBuilder: (context, index) {
                    final notif = notifications[index];
                    return _buildNotificationTile(context, ref, notif);
                  },
                );
              },
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: AppTheme.accentTeal),
                ),
              ),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    'Bir hata oluştu: $e',
                    style: const TextStyle(color: AppTheme.accentRed),
                  ),
                ),
              ),
            ),
          ),
          
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildNotificationTile(BuildContext context, WidgetRef ref, NotificationModel notif) {
    Color iconColor;
    IconData iconData;

    switch (notif.type) {
      case NotificationType.reviewSubmitted:
        iconColor = AppTheme.accentPurple;
        iconData = Icons.file_upload_outlined;
        break;
      case NotificationType.reviewApproved:
        iconColor = AppTheme.accentGreen;
        iconData = Icons.verified_rounded;
        break;
      case NotificationType.reviewRejected:
        iconColor = AppTheme.accentRed;
        iconData = Icons.error_outline_rounded;
        break;
      case NotificationType.listingCancelled:
        iconColor = AppTheme.accentOrange;
        iconData = Icons.block_flipped;
        break;
      default:
        iconColor = AppTheme.textMuted;
        iconData = Icons.info_outline_rounded;
    }

    return InkWell(
      onTap: () async {
        if (!notif.isRead) {
          await ref.read(databaseServiceProvider).markNotificationAsRead(notif.id);
        }
        if (notif.relatedId != null && notif.relatedId!.isNotEmpty && context.mounted) {
          if (notif.type == NotificationType.reviewSubmitted || notif.type == NotificationType.listingCancelled) {
            context.push('/listing/${notif.relatedId}');
          }
          // Diğer yönlendirmeler router'a göre ayarlanabilir
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: notif.isRead ? Colors.transparent : AppTheme.accentTeal.withOpacity(0.05),
          border: Border(
            bottom: BorderSide(color: Colors.white.withOpacity(0.02)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(iconData, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notif.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: notif.isRead ? FontWeight.w600 : FontWeight.w800,
                            color: notif.isRead ? AppTheme.textSecondary : AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        DateFormat('dd MMM HH:mm', 'tr').format(notif.createdAt),
                        style: TextStyle(
                          fontSize: 10,
                          color: notif.isRead ? AppTheme.textMuted : AppTheme.accentTeal,
                          fontWeight: notif.isRead ? FontWeight.normal : FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    notif.message,
                    style: TextStyle(
                      fontSize: 13,
                      color: notif.isRead ? AppTheme.textMuted : AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            if (!notif.isRead) ...[
              const SizedBox(width: 12),
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6),
                decoration: const BoxDecoration(
                  color: AppTheme.accentTeal,
                  shape: BoxShape.circle,
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }
}
