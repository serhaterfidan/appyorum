import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../providers/providers.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../widgets/user_quick_stats_bar.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Future<void> _onRefresh() async {
    ref.invalidate(myListingsProvider);
    ref.invalidate(myReviewsProvider);
    ref.invalidate(pendingApprovalsProvider);
    ref.read(currentUserProvider.notifier).refresh();
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    final myListingsAsync = ref.watch(myListingsProvider);
    final myReviewsAsync = ref.watch(myReviewsProvider);
    final pendingAsync = ref.watch(pendingApprovalsProvider);

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      body: RefreshIndicator(
        color: AppTheme.accentTeal,
        backgroundColor: AppTheme.surfaceDark,
        onRefresh: _onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              backgroundColor: AppTheme.primaryDark,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AppTheme.gradientText(
                  gradient: AppTheme.tealGradient,
                  child: const Text(
                    'Dashboard',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              actions: [
                Container(
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.accentRed.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.logout_rounded,
                        color: AppTheme.accentRed, size: 20),
                    onPressed: () => _signOut(context),
                  ),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: userAsync.when(
                data: (user) {
                  if (user == null) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: Text('Giriş yapın',
                            style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Column(
                            children: [
                              // Avatar with gradient glow
                              Container(
                                width: 110,
                                height: 110,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppTheme.primaryGradient,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.accentPurple
                                          .withOpacity(0.25),
                                      blurRadius: 32,
                                      offset: const Offset(0, 8),
                                    ),
                                    BoxShadow(
                                      color:
                                          AppTheme.accentTeal.withOpacity(0.15),
                                      blurRadius: 32,
                                      offset: const Offset(0, -4),
                                    ),
                                  ],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: CircleAvatar(
                                    radius: 52,
                                    backgroundColor: AppTheme.primaryDark,
                                    backgroundImage: user.photoUrl != null
                                        ? CachedNetworkImageProvider(
                                            user.photoUrl!)
                                        : null,
                                    child: user.photoUrl == null
                                        ? Text(
                                            user.displayName.isNotEmpty
                                                ? user.displayName[0]
                                                    .toUpperCase()
                                                : '?',
                                            style: const TextStyle(
                                              fontSize: 40,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.textPrimary,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),

                              // Name & Email
                              Text(
                                user.displayName,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                user.email,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              // 5 Star Trust Rating
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  5,
                                  (i) => Icon(
                                    i < user.trustStars
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: AppTheme.accentOrange,
                                    size: 26,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                            ],
                          ),
                        ),
                        // Summary Cards
                        UserQuickStatsBar(user: user),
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
                              children: listings
                                  .map((l) => _buildMyListingCard(context, l))
                                  .toList(),
                            );
                          },
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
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
                              children: reviews
                                  .map((r) => _buildMyReviewCard(context, r))
                                  .toList(),
                            );
                          },
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Text('Hata: $e'),
                        ),
                        const SizedBox(height: 100),
                      ],
                    ),
                  );
                },
                loading: () => const Center(
                    child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator())),
                error: (e, _) => Center(child: Text('Hata: $e')),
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
            child: Icon(icon,
                color: AppTheme.accentTeal.withOpacity(0.4), size: 28),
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
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profil: ${review.platformProfileName}',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 4),
            _buildStoreCheckInline(review),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_rounded,
            color: AppTheme.textMuted, size: 18),
        onTap: () => context.push('/listing/${review.listingId}'),
      ),
    );
  }

  Widget _buildStoreCheckInline(ReviewModel review) {
    final color = _storeCheckColor(review.storeCheckStatus);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_storeCheckIcon(review.storeCheckStatus), color: color, size: 13),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            review.storeCheckStatus.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Color _storeCheckColor(StoreCheckStatus status) {
    switch (status) {
      case StoreCheckStatus.matched:
        return AppTheme.accentGreen;
      case StoreCheckStatus.notFound:
        return AppTheme.accentAmber;
      case StoreCheckStatus.uncertain:
        return AppTheme.accentOrange;
      case StoreCheckStatus.error:
        return AppTheme.accentRed;
      case StoreCheckStatus.notChecked:
        return AppTheme.textMuted;
    }
  }

  IconData _storeCheckIcon(StoreCheckStatus status) {
    switch (status) {
      case StoreCheckStatus.matched:
        return Icons.verified_rounded;
      case StoreCheckStatus.notFound:
        return Icons.schedule_rounded;
      case StoreCheckStatus.uncertain:
        return Icons.manage_search_rounded;
      case StoreCheckStatus.error:
        return Icons.error_outline_rounded;
      case StoreCheckStatus.notChecked:
        return Icons.sync_rounded;
    }
  }

  Future<void> _signOut(BuildContext context) async {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withOpacity(0.04)),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accentRed.withOpacity(0.2),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.accentRed.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.logout_rounded,
                    color: AppTheme.accentRed, size: 32),
              ),
              const SizedBox(height: 16),
              const Text(
                'Çıkış Yapılıyor',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Hesabınızdan çıkış yapmak istediğinize emin misiniz?',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('İptal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        await ref.read(authServiceProvider).signOut();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) context.go('/auth');
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                      child: const Text('Çıkış Yap',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyListingCard(BuildContext context, ListingModel listing) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: AppTheme.premiumCardDecoration(
        glowColor: listing.status == ListingStatus.active
            ? AppTheme.accentGreen
            : null,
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
                    : AppTheme.textMuted)
                .withOpacity(0.1),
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
          style: TextStyle(
              color: statusColor, fontSize: 12, fontWeight: FontWeight.w500),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (review.status != ReviewStatus.approved)
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppTheme.accentRed, size: 20),
                onPressed: () => _deleteReview(context, review),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            if (review.status != ReviewStatus.approved)
              const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded,
                color: AppTheme.textMuted, size: 18),
          ],
        ),
        onTap: () => context.push('/listing/${review.listingId}'),
      ),
    );
  }

  Future<void> _deleteReview(BuildContext context, ReviewModel review) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Görevi Sil', style: TextStyle(color: Colors.white)),
        content: const Text(
            'Bu görevi listenizden tamamen kaldırmak istediğinize emin misiniz?',
            style: TextStyle(color: AppTheme.textMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal',
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.accentRed),
            child: const Text('Sil', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(databaseServiceProvider).deleteReview(review.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    }
  }
}
