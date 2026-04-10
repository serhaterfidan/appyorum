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
      backgroundColor: AppTheme.primaryDark,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: true,
            snap: true,
            backgroundColor: AppTheme.primaryDark,
            title: AppTheme.gradientText(
              gradient: AppTheme.tealGradient,
              child: const Text(
                'Dashboard',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: userAsync.when(
              data: (user) {
                if (user == null) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Text('Giriş yapın', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Summary Cards
                      _buildSummaryRow(user.trustScore, user.completedReviews,
                          user.walletBalance),
                      const SizedBox(height: 28),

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
                              const SizedBox(height: 28),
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
                              Icons.post_add_rounded,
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
                      const SizedBox(height: 28),

                      // My Reviews
                      _buildSectionHeader('✍️ Görevlerim', null),
                      const SizedBox(height: 12),
                      myReviewsAsync.when(
                        data: (reviews) {
                          if (reviews.isEmpty) {
                            return _buildEmptyCard(
                              'Henüz review yapmadınız',
                              'Aktif ilanlardan görev alarak para kazanın!',
                              Icons.rate_review_rounded,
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
                      const SizedBox(height: 100),
                    ],
                  ),
                );
              },
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
              error: (e, _) => Center(child: Text('Hata: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(int trust, int reviews, double balance) {
    return Row(
      children: [
        _buildSummaryCard('Trust', '$trust', AppTheme.accentOrange,
            Icons.star_rounded),
        const SizedBox(width: 10),
        _buildSummaryCard('Reviewlar', '$reviews', AppTheme.accentTeal,
            Icons.rate_review_rounded),
        const SizedBox(width: 10),
        _buildSummaryCard('Bakiye', '₺${balance.toStringAsFixed(2)}', AppTheme.accentGreen,
            Icons.account_balance_wallet_rounded),
      ],
    );
  }

  Widget _buildSummaryCard(
      String label, String value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.withOpacity(0.12),
              color.withOpacity(0.04),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.12)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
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
                fontWeight: FontWeight.w500,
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
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF87171), Color(0xFFEF4444)],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyCard(String title, String subtitle, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: AppTheme.premiumCardDecoration(),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.accentTeal.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppTheme.accentTeal.withOpacity(0.4), size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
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
        gradient: LinearGradient(
          colors: [
            AppTheme.accentOrange.withOpacity(0.08),
            AppTheme.accentAmber.withOpacity(0.03),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.accentOrange.withOpacity(0.12)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: AppTheme.amberGradient,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.pending_actions_rounded,
              color: Colors.white, size: 20),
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
      decoration: AppTheme.premiumCardDecoration(
        glowColor: listing.status == ListingStatus.active ? AppTheme.accentGreen : null,
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.accentPurple.withOpacity(0.15),
                AppTheme.accentBlue.withOpacity(0.08),
              ],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: listing.platform.buildIcon(size: 22),
          ),
        ),
        title: Text(
          listing.appName,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: AppTheme.textPrimary,
          ),
        ),
        subtitle: Text(
          '${listing.completedReviews}/${listing.requestedReviews} tamamlandı',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: (listing.status == ListingStatus.active
                ? AppTheme.accentGreen
                : AppTheme.textMuted).withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            listing.status.displayName,
            style: TextStyle(
              color: listing.status == ListingStatus.active
                  ? AppTheme.accentGreen
                  : AppTheme.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        onTap: () => context.push('/listing/${listing.id}'),
      ),
    );
  }

  Widget _buildMyReviewCard(BuildContext context, ReviewModel review) {
    Color statusColor;
    switch (review.status) {
      case ReviewStatus.approved:
        statusColor = AppTheme.accentGreen;
        break;
      case ReviewStatus.rejected:
        statusColor = AppTheme.accentRed;
        break;
      default:
        statusColor = AppTheme.accentOrange;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: AppTheme.premiumCardDecoration(),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            review.status == ReviewStatus.approved
                ? Icons.check_circle_rounded
                : review.status == ReviewStatus.rejected
                    ? Icons.cancel_rounded
                    : Icons.schedule_rounded,
            color: statusColor,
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
          style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.w500),
        ),
        trailing: const Icon(Icons.arrow_forward_rounded,
            color: AppTheme.textMuted, size: 18),
        onTap: () => context.push('/listing/${review.listingId}'),
      ),
    );
  }
}
