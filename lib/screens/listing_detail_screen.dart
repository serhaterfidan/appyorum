import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../models/notification_model.dart';
import '../models/review_model.dart';
import '../providers/providers.dart';
import 'package:intl/intl.dart';

class ListingDetailScreen extends ConsumerStatefulWidget {
  final String listingId;
  const ListingDetailScreen({super.key, required this.listingId});

  @override
  ConsumerState<ListingDetailScreen> createState() =>
      _ListingDetailScreenState();
}

class _ListingDetailScreenState extends ConsumerState<ListingDetailScreen> {
  bool _isAccepting = false;
  bool _isSubmitting = false;

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('ListingDetailScreen build. listingId: ${widget.listingId}');
    final listingAsync = ref.watch(listingDetailProvider(widget.listingId));
    final reviewsAsync = ref.watch(listingReviewsProvider(widget.listingId));

    debugPrint(
        'listingAsync: hasValue=${listingAsync.hasValue}, isLoading=${listingAsync.isLoading}, hasError=${listingAsync.hasError}');

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        title: AppTheme.gradientText(
          gradient: AppTheme.tealGradient,
          child: const Text(
            'İlan Detayı',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ),
      body: listingAsync.when(
        data: (listing) {
          if (listing == null) {
            return const Center(
              child: Text('İlan bulunamadı',
                  style: TextStyle(color: AppTheme.textSecondary)),
            );
          }
          return _buildContent(listing, reviewsAsync);
        },
        loading: () => const Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('İlan detayları yükleniyor...')
        ])),
        error: (e, stack) => Center(child: Text('Hata: $e')),
      ),
    );
  }

  Widget _buildContent(
      ListingModel listing, AsyncValue<List<ReviewModel>> reviewsAsync) {
    final user = FirebaseAuth.instance.currentUser;
    final isOwner = user?.uid == listing.ownerId;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Header Card
        _buildHeaderCard(listing),
        const SizedBox(height: 16),

        // Stats Card
        _buildStatsCard(listing),
        const SizedBox(height: 16),

        // Guidelines
        if (listing.guidelines != null && listing.guidelines!.isNotEmpty) ...[
          _buildGuidelinesCard(listing.guidelines!),
          const SizedBox(height: 16),
        ],

        // Action Button (if not owner and listing is active)
        if (!isOwner &&
            listing.status == ListingStatus.active &&
            listing.remainingReviews > 0)
          _buildAcceptButton(listing),

        // Cancel Listing Button for Owner
        if (isOwner && listing.status == ListingStatus.active)
          _buildOwnerCancelButton(context, listing),

        const SizedBox(height: 24),

        // Reviews Section
        const Text(
          'Gönderilen Reviewlar',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 12),
        reviewsAsync.when(
          data: (reviews) {
            if (reviews.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: AppTheme.glassDecoration(),
                child: const Center(
                  child: Text(
                    'Henüz review gönderilmedi',
                    style: TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              );
            }
            return Column(
              children: reviews
                  .map((review) => _buildReviewCard(review, isOwner))
                  .toList(),
            );
          },
          loading: () => const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Yorumlar yükleniyor...')
          ])),
          error: (e, _) => Text('Hata: $e'),
        ),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _buildHeaderCard(ListingModel listing) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.accentTeal.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: listing.platform.buildIcon(size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.appName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      listing.platform.displayName,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(listing.status),
            ],
          ),
          const SizedBox(height: 16),
          // Owner info
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: AppTheme.cardDarkLight,
                backgroundImage: listing.ownerPhotoUrl != null
                    ? CachedNetworkImageProvider(listing.ownerPhotoUrl!)
                    : null,
                child: listing.ownerPhotoUrl == null
                    ? const Icon(Icons.person,
                        size: 14, color: AppTheme.textMuted)
                    : null,
              ),
              const SizedBox(width: 8),
              Text(
                listing.ownerName,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                DateFormat('dd MMM yyyy', 'tr').format(listing.createdAt),
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          // App Link Button
          if (listing.appUrl.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.accentTeal.withOpacity(0.2),
                    AppTheme.accentPurple.withOpacity(0.2),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentTeal.withOpacity(0.3)),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _openAppUrl(listing.appUrl),
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        listing.platform == ReviewPlatform.googlePlay
                            ? Icons.android
                            : listing.platform == ReviewPlatform.appStore
                                ? Icons.apple
                                : Icons.map_rounded,
                        color: AppTheme.accentTeal,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        listing.platform == ReviewPlatform.googleMaps
                            ? 'Maps\'te Aç'
                            : 'Mağazada Aç',
                        style: const TextStyle(
                          color: AppTheme.accentTeal,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.open_in_new_rounded,
                        color: AppTheme.accentTeal,
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusBadge(ListingStatus status) {
    Color color;
    switch (status) {
      case ListingStatus.active:
        color = AppTheme.accentGreen;
        break;
      case ListingStatus.completed:
        color = AppTheme.accentBlue;
        break;
      case ListingStatus.expired:
        color = AppTheme.accentOrange;
        break;
      case ListingStatus.cancelled:
        color = AppTheme.accentRed;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        status.displayName,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildStatsCard(ListingModel listing) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              _buildStatItem(
                  'Yorum Başı',
                  '₺${listing.pricePerReview.toStringAsFixed(0)}',
                  AppTheme.accentTeal),
              _buildStatItem(
                  'Min Yıldız', '${listing.minStars} ⭐', AppTheme.accentOrange),
              _buildStatItem(
                  'Kalan',
                  '${listing.remainingReviews}/${listing.requestedReviews}',
                  AppTheme.accentPurple),
            ],
          ),
          const SizedBox(height: 12),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: listing.progress,
              backgroundColor: AppTheme.surfaceDark,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppTheme.accentTeal),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Son tarih: ${DateFormat('dd MMM', 'tr').format(listing.deadline)}',
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                ),
              ),
              Text(
                '${(listing.progress * 100).toStringAsFixed(0)}% tamamlandı',
                style: const TextStyle(
                  color: AppTheme.accentTeal,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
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
    );
  }

  Widget _buildGuidelinesCard(String guidelines) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.description_rounded,
                  size: 18, color: AppTheme.accentOrange),
              SizedBox(width: 8),
              Text(
                'Yönergeler',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            guidelines,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAcceptButton(ListingModel listing) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppTheme.glowShadow,
      ),
      child: ElevatedButton(
        onPressed: _isAccepting ? null : () => _joinWithScreenshot(listing),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, 52),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.upload_rounded, color: Colors.white),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _isAccepting
                    ? 'Ekran görüntüsü yükleniyor...'
                    : 'Ekran Görüntüsüyle Katıl — ₺${listing.pricePerReview.toStringAsFixed(0)} kazan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAppUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Link açılamadı')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    }
  }

  Future<void> _joinWithScreenshot(ListingModel listing) async {
    setState(() => _isAccepting = true);

    try {
      final user = FirebaseAuth.instance.currentUser!;
      final userModel =
          await ref.read(authServiceProvider).getUserModel(user.uid);

      // Check if already reviewed
      final hasReviewed = await ref
          .read(databaseServiceProvider)
          .hasReviewedListing(user.uid, widget.listingId);

      if (hasReviewed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bu ilana zaten review gönderdiniz')),
          );
        }
        return;
      }

      final storageService = ref.read(storageServiceProvider);
      final file = await storageService.pickImage();
      if (file == null) return;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ekran görüntüsü yükleniyor...')),
        );
      }

      final now = DateTime.now();
      final screenshotUrl = await storageService.uploadScreenshot(
        '${widget.listingId}_${user.uid}_${now.millisecondsSinceEpoch}',
        file,
      );
      final reviewerName =
          userModel?.displayName ?? user.displayName ?? 'Kullanıcı';
      final review = ReviewModel(
        id: '',
        listingId: widget.listingId,
        reviewerId: user.uid,
        reviewerName: reviewerName,
        reviewerPhotoUrl: userModel?.photoUrl ?? user.photoURL,
        listingOwnerId: listing.ownerId,
        platformProfileName: reviewerName,
        screenshotUrl: screenshotUrl,
        status: ReviewStatus.submitted,
        createdAt: now,
        submittedAt: now,
        deadline: now.add(const Duration(hours: 48)),
      );

      await ref.read(databaseServiceProvider).createReview(review);
      await ref.read(databaseServiceProvider).sendNotification(
            userId: listing.ownerId,
            title: 'Yeni Kanıt Yüklendi!',
            message:
                '$reviewerName az önce ekran görüntüsüyle ilana katıldı, onayını bekliyor.',
            type: NotificationType.reviewSubmitted,
            relatedId: widget.listingId,
          );

      ref.invalidate(listingReviewsProvider(widget.listingId));

      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Ekran görüntüsüyle ilana dahil oldunuz! ✅')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isAccepting = false);
    }
  }

  Widget _buildReviewCard(ReviewModel review, bool isOwner) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppTheme.cardDarkLight,
                backgroundImage: review.reviewerPhotoUrl != null
                    ? CachedNetworkImageProvider(review.reviewerPhotoUrl!)
                    : null,
                child: review.reviewerPhotoUrl == null
                    ? const Icon(Icons.person,
                        size: 16, color: AppTheme.textMuted)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.reviewerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Profil: ${review.platformProfileName}',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _buildReviewStatusBadge(review.status),
            ],
          ),
          if (review.status == ReviewStatus.submitted ||
              review.storeCheckStatus != StoreCheckStatus.notChecked) ...[
            const SizedBox(height: 10),
            _buildStoreCheckCard(review),
          ],
          // Screenshot Attachment
          if (review.screenshotUrl != null) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _showFullScreenshot(review.screenshotUrl!),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceDark.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryDark,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: review.screenshotUrl!,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => const Center(
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ekran Görüntüsü',
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Büyütmek için dokunun',
                            style: TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.accentTeal.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.fullscreen_rounded,
                        color: AppTheme.accentTeal,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          // Actions for owner
          if (isOwner && review.status == ReviewStatus.submitted) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _rejectReview(review),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Reddet'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.accentRed,
                      side: const BorderSide(color: AppTheme.accentRed),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _approveReview(review),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Onayla'),
                  ),
                ),
              ],
            ),
          ],
          // Upload button for reviewer
          if (!isOwner &&
              review.reviewerId == FirebaseAuth.instance.currentUser?.uid &&
              review.status == ReviewStatus.pending) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: _isSubmitting
                  ? Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppTheme.accentTeal.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppTheme.accentTeal.withOpacity(0.3)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.accentTeal,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Yükleniyor...',
                            style: TextStyle(
                              color: AppTheme.accentTeal,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => _uploadScreenshot(review),
                      icon: const Icon(Icons.upload_rounded, size: 18),
                      label: const Text('Ekran Görüntüsü Yükle'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewStatusBadge(ReviewStatus status) {
    Color color;
    switch (status) {
      case ReviewStatus.pending:
        color = AppTheme.accentOrange;
        break;
      case ReviewStatus.submitted:
        color = AppTheme.accentBlue;
        break;
      case ReviewStatus.approved:
        color = AppTheme.accentGreen;
        break;
      case ReviewStatus.rejected:
        color = AppTheme.accentRed;
        break;
      case ReviewStatus.disputed:
        color = AppTheme.accentPink;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.displayName,
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildStoreCheckCard(ReviewModel review) {
    final color = _storeCheckColor(review.storeCheckStatus);
    final reason = review.storeCheckReason;
    final rating = review.matchedStoreRating;
    final userName = review.matchedStoreUserName;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_storeCheckIcon(review.storeCheckStatus),
              color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  review.storeCheckStatus.displayName,
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (reason != null && reason.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    reason,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (userName != null || rating != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (userName != null) userName,
                      if (rating != null) '$rating yıldız',
                      if (review.storeCheckScore != null)
                        'Skor: ${review.storeCheckScore}',
                    ].join(' · '),
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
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

  Future<void> _uploadScreenshot(ReviewModel review) async {
    setState(() => _isSubmitting = true);
    try {
      final storageService = ref.read(storageServiceProvider);
      final file = await storageService.pickImage();
      if (file == null) {
        setState(() => _isSubmitting = false);
        return;
      }

      // Show uploading indicator
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ekran görüntüsü yükleniyor...')),
        );
      }

      final url = await storageService.uploadScreenshot(review.id, file);

      await ref.read(databaseServiceProvider).submitReview(review, url);

      // Force refresh reviews list
      ref.invalidate(listingReviewsProvider(widget.listingId));

      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ekran görüntüsü yüklendi! ✅')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yükleme hatası: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showFullScreenshot(String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                    placeholder: (_, __) => const SizedBox(
                      width: 60,
                      height: 60,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOwnerCancelButton(BuildContext context, ListingModel listing) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: () => _confirmCancelListing(context, listing),
        icon: const Icon(Icons.cancel_outlined, size: 20),
        label: const Text('İlanı Erken Bitir (İade Al)'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.accentRed,
          side: const BorderSide(color: AppTheme.accentRed, width: 1.5),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  Future<void> _confirmCancelListing(
      BuildContext context, ListingModel listing) async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('İlanı Sonlandır',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          'Bu ilanı erken bitirmek istediğinize emin misiniz? Alınmamış görevlerin bütçesi (bekleyenler hariç) cüzdanınıza anında iade edilecektir.',
          style: TextStyle(color: AppTheme.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç',
                style: TextStyle(color: AppTheme.textMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _cancelListing(listing);
            },
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.accentRed),
            child: const Text('Evet, Bitir',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelListing(ListingModel listing) async {
    try {
      final userModel = ref.read(currentUserProvider).value;
      if (userModel == null) return;

      await ref.read(databaseServiceProvider).stopListing(listing, userModel);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('İlan kapatıldı ve kalan bütçe iade edildi!')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    }
  }

  Future<void> _approveReview(ReviewModel review) async {
    try {
      await ref.read(databaseServiceProvider).approveReview(review);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review onaylandı! ✅')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    }
  }

  Future<void> _rejectReview(ReviewModel review) async {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Red Sebebi'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(
            hintText: 'Neden reddediyorsunuz?',
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (reasonController.text.isNotEmpty) {
                try {
                  await ref
                      .read(databaseServiceProvider)
                      .rejectReview(review, reasonController.text);

                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Review reddedildi')),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Hata: $e')),
                    );
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentRed,
            ),
            child: const Text('Reddet'),
          ),
        ],
      ),
    );
  }
}
