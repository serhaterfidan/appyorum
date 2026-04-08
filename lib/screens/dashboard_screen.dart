import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../providers/providers.dart';
import 'package:go_router/go_router.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);
    final myListingsAsync = ref.watch(myListingsProvider);
    final myReviewsAsync = ref.watch(myReviewsProvider);
    final pendingAsync = ref.watch(pendingApprovalsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
      ),
      body: userAsync.when(
        data: (user) {
          if (user == null) {
            return const Center(
              child: Text('Giriş yapın', style: TextStyle(color: AppTheme.textSecondary)),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Summary Cards
              _buildSummaryRow(user.createdListings, user.completedReviews,
                  user.trustScore),
              const SizedBox(height: 24),

              // Pending Approvals
              pendingAsync.when(
                data: (pending) {
                  if (pending.isEmpty) return const SizedBox();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionHeader(
                          '⏳ Onay Bekleyenler', pending.length),
                      const SizedBox(height: 12),
                      ...pending
                          .map((r) => _buildPendingCard(context, r))
                          .toList(),
                      const SizedBox(height: 24),
                    ],
                  );
                },
                loading: () => const SizedBox(),
                error: (_, __) => const SizedBox(),
              ),

              // My Listings
              _buildSectionHeader('📋 İlanlarım', null),
              const SizedBox(height: 12),
              myListingsAsync.when(
                data: (listings) {
                  if (listings.isEmpty) {
                    return _buildEmptyCard(
                      'Henüz ilan oluşturmadınız',
                      'İlk ilanınızı oluşturun ve reviewer\'ları çekin!',
                    );
                  }
                  return Column(
                    children:
                        listings.map((l) => _buildMyListingCard(context, l)).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('Hata: $e'),
              ),
              const SizedBox(height: 24),

              // My Reviews
              _buildSectionHeader('✍️ Görevlerim', null),
              const SizedBox(height: 12),
              myReviewsAsync.when(
                data: (reviews) {
                  if (reviews.isEmpty) {
                    return _buildEmptyCard(
                      'Henüz review yapmadınız',
                      'Aktif ilanlardan görev alarak para kazanın!',
                    );
                  }
                  return Column(
                    children:
                        reviews.map((r) => _buildMyReviewCard(context, r)).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('Hata: $e'),
              ),
              const SizedBox(height: 80),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
      ),
    );
  }

  Widget _buildSummaryRow(int listings, int reviews, int trust) {
    return Row(
      children: [
        _buildSummaryCard('İlanlarım', '$listings', AppTheme.accentPurple,
            Icons.post_add_rounded),
        const SizedBox(width: 10),
        _buildSummaryCard('Reviewlarım', '$reviews', AppTheme.accentTeal,
            Icons.rate_review_rounded),
        const SizedBox(width: 10),
        _buildSummaryCard('Trust', '$trust', AppTheme.accentOrange,
            Icons.verified_rounded),
      ],
    );
  }

  Widget _buildSummaryCard(
      String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.15)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, int? count) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.accentRed.withOpacity(0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: AppTheme.accentRed,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyCard(String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textMuted,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingCard(BuildContext context, ReviewModel review) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.accentOrange.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accentOrange.withOpacity(0.15)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: const CircleAvatar(
          backgroundColor: AppTheme.cardDarkLight,
          child: Icon(Icons.pending_actions_rounded,
              color: AppTheme.accentOrange, size: 20),
        ),
        title: Text(
          review.reviewerName,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Text(
          'Profil: ${review.platformProfileName}',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
        trailing: const Icon(Icons.arrow_forward_rounded,
            color: AppTheme.textMuted, size: 18),
        onTap: () => context.push('/listing/${review.listingId}'),
      ),
    );
  }

  Widget _buildMyListingCard(BuildContext context, ListingModel listing) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: AppTheme.glassDecoration(),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.accentPurple.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(listing.platform.emoji,
                style: const TextStyle(fontSize: 20)),
          ),
        ),
        title: Text(
          listing.appName,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Text(
          '${listing.completedReviews}/${listing.requestedReviews} tamamlandı',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
        trailing: Text(
          listing.status.displayName,
          style: TextStyle(
            color: listing.status == ListingStatus.active
                ? AppTheme.accentGreen
                : AppTheme.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        onTap: () => context.push('/listing/${listing.id}'),
      ),
    );
  }

  Widget _buildMyReviewCard(BuildContext context, ReviewModel review) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: AppTheme.glassDecoration(),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: AppTheme.cardDarkLight,
          child: Icon(
            review.status == ReviewStatus.approved
                ? Icons.check_circle_rounded
                : review.status == ReviewStatus.rejected
                    ? Icons.cancel_rounded
                    : Icons.schedule_rounded,
            color: review.status == ReviewStatus.approved
                ? AppTheme.accentGreen
                : review.status == ReviewStatus.rejected
                    ? AppTheme.accentRed
                    : AppTheme.accentOrange,
            size: 20,
          ),
        ),
        title: Text(
          review.platformProfileName,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Text(
          review.status.displayName,
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
        trailing: const Icon(Icons.arrow_forward_rounded,
            color: AppTheme.textMuted, size: 18),
        onTap: () => context.push('/listing/${review.listingId}'),
      ),
    );
  }
}
