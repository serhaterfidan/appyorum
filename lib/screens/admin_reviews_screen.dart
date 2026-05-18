import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../providers/providers.dart';

class AdminReviewsScreen extends ConsumerStatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  ConsumerState<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends ConsumerState<AdminReviewsScreen> {
  bool _isTriggeringStoreCheck = false;

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    final reviewsAsync = ref.watch(adminSubmittedReviewsProvider);

    if (!isAdmin) {
      return const Scaffold(
        backgroundColor: AppTheme.primaryDark,
        body: Center(child: Text('Bu alana erişim yetkiniz yok.')),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        title: AppTheme.gradientText(
          gradient: AppTheme.tealGradient,
          child: const Text(
            'Review Admin',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        color: AppTheme.accentTeal,
        backgroundColor: AppTheme.surfaceDark,
        onRefresh: () async {
          ref.invalidate(adminSubmittedReviewsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            _StoreReviewMonitorCard(
              isLoading: _isTriggeringStoreCheck,
              onPressed: _triggerStoreReviewMonitor,
            ),
            const SizedBox(height: 16),
            _ReviewQueueSection(
              reviewsAsync: reviewsAsync,
              onOpen: _openReviewQueue,
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Future<void> _triggerStoreReviewMonitor() async {
    setState(() => _isTriggeringStoreCheck = true);
    try {
      await ref.read(databaseServiceProvider).triggerStoreReviewMonitor();
      ref.invalidate(adminSubmittedReviewsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Store review kontrolü başlatıldı.'),
            backgroundColor: AppTheme.accentGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isTriggeringStoreCheck = false);
    }
  }

  void _openReviewQueue(List<ReviewModel> reviews, int initialIndex) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReviewQueueDialog(
        reviews: reviews,
        initialIndex: initialIndex,
      ),
    );
  }
}

class _StoreReviewMonitorCard extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onPressed;

  const _StoreReviewMonitorCard({
    required this.isLoading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.premiumCardDecoration(
        borderRadius: 18,
        glowColor: AppTheme.accentPurple,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppTheme.accentPurple.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.manage_search_rounded,
                  color: AppTheme.accentPurple,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Otomatik review kontrolü',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Bekleyen yorumları mağazada ara ve kontrol rozetlerini güncelle.',
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isLoading ? null : onPressed,
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded),
              label:
                  Text(isLoading ? 'Kontrol başlatılıyor' : 'Kontrolü Başlat'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewQueueSection extends ConsumerWidget {
  final AsyncValue<List<ReviewModel>> reviewsAsync;
  final void Function(List<ReviewModel> reviews, int initialIndex) onOpen;

  const _ReviewQueueSection({
    required this.reviewsAsync,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return reviewsAsync.when(
      data: (reviews) => Container(
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.premiumCardDecoration(
          borderRadius: 18,
          glowColor: AppTheme.accentAmber,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Yorum inceleme kuyruğu',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (reviews.isNotEmpty)
                  ElevatedButton.icon(
                    onPressed: () => onOpen(reviews, 0),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Başla'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              reviews.isEmpty
                  ? 'Bekleyen yorum yok'
                  : '${reviews.length} yorum onay bekliyor',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
            if (reviews.isNotEmpty) ...[
              const SizedBox(height: 14),
              ...reviews.asMap().entries.map(
                    (entry) => _AdminReviewListItem(
                      review: entry.value,
                      onTap: () => onOpen(reviews, entry.key),
                    ),
                  ),
            ],
          ],
        ),
      ),
      loading: () => Container(
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.glassDecoration(),
        child: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Container(
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.glassDecoration(),
        child: Text(
          'Yorum kuyruğu yüklenemedi: $e',
          style: const TextStyle(color: AppTheme.accentRed),
        ),
      ),
    );
  }
}

class _AdminReviewListItem extends ConsumerWidget {
  final ReviewModel review;
  final VoidCallback onTap;

  const _AdminReviewListItem({required this.review, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<ListingModel?>(
      future: ref.read(databaseServiceProvider).getListing(review.listingId),
      builder: (context, snapshot) {
        final listing = snapshot.data;
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Row(
              children: [
                _AppIcon(url: listing?.appIconUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing?.appName ?? 'Uygulama yükleniyor',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${review.reviewerName} · ${review.platformProfileName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _StoreBadge(review: review),
                const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.textMuted),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ReviewQueueDialog extends ConsumerStatefulWidget {
  final List<ReviewModel> reviews;
  final int initialIndex;

  const _ReviewQueueDialog({
    required this.reviews,
    required this.initialIndex,
  });

  @override
  ConsumerState<_ReviewQueueDialog> createState() => _ReviewQueueDialogState();
}

class _ReviewQueueDialogState extends ConsumerState<_ReviewQueueDialog> {
  late List<ReviewModel> _reviews;
  late int _index;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _reviews = List.of(widget.reviews);
    _index = widget.initialIndex.clamp(0, _reviews.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final review = _reviews[_index];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_index + 1}/${_reviews.length} · ${review.reviewerName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _isProcessing
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<ListingModel?>(
                  future: ref
                      .read(databaseServiceProvider)
                      .getListing(review.listingId),
                  builder: (context, snapshot) {
                    final listing = snapshot.data;
                    return ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        _ReviewDetailHeader(review: review, listing: listing),
                        const SizedBox(height: 12),
                        if (review.matchedStoreReviewText?.isNotEmpty == true)
                          _StoreCommentBox(review: review),
                        if (review.matchedStoreReviewText?.isNotEmpty == true)
                          const SizedBox(height: 12),
                        _ScreenshotPreview(url: review.screenshotUrl),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing ? null : () => _reject(review),
                        icon: const Icon(Icons.close_rounded),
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
                        onPressed:
                            _isProcessing ? null : () => _approve(review),
                        icon: _isProcessing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_rounded),
                        label: const Text('Onayla'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _approve(ReviewModel review) async {
    await _process(
      review,
      () => ref.read(databaseServiceProvider).approveReview(review),
    );
  }

  Future<void> _reject(ReviewModel review) async {
    await _process(
      review,
      () => ref
          .read(databaseServiceProvider)
          .rejectReview(review, 'Admin incelemesi sonucu reddedildi.'),
    );
  }

  Future<void> _process(ReviewModel review, Future<void> Function() run) async {
    setState(() => _isProcessing = true);
    try {
      await run();
      ref.invalidate(adminSubmittedReviewsProvider);
      ref.invalidate(pendingApprovalsProvider);
      if (!mounted) return;
      setState(() {
        _reviews.removeWhere((item) => item.id == review.id);
        if (_reviews.isEmpty) {
          _index = 0;
        } else if (_index >= _reviews.length) {
          _index = _reviews.length - 1;
        }
        _isProcessing = false;
      });
      if (_reviews.isEmpty && mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum kuyruğu bitti.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _ReviewDetailHeader extends StatelessWidget {
  final ReviewModel review;
  final ListingModel? listing;

  const _ReviewDetailHeader({required this.review, required this.listing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.glassDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            listing?.appName ?? 'Uygulama yükleniyor',
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text('Reviewer: ${review.reviewerName}',
              style: const TextStyle(color: AppTheme.textSecondary)),
          Text('Profil: ${review.platformProfileName}',
              style: const TextStyle(color: AppTheme.textMuted)),
          const SizedBox(height: 8),
          _StoreBadge(review: review),
        ],
      ),
    );
  }
}

class _StoreCommentBox extends StatelessWidget {
  final ReviewModel review;

  const _StoreCommentBox({required this.review});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.glassDecoration(),
      child: Text(
        review.matchedStoreReviewText ?? '',
        style: const TextStyle(color: AppTheme.textSecondary, height: 1.35),
      ),
    );
  }
}

class _ScreenshotPreview extends StatelessWidget {
  final String? url;

  const _ScreenshotPreview({required this.url});

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return Container(
        height: 260,
        alignment: Alignment.center,
        decoration: AppTheme.glassDecoration(),
        child: const Text('Ekran görüntüsü yok',
            style: TextStyle(color: AppTheme.textMuted)),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4,
        child: CachedNetworkImage(
          imageUrl: url!,
          fit: BoxFit.contain,
          placeholder: (_, __) => Container(
            height: 360,
            alignment: Alignment.center,
            child: const CircularProgressIndicator(),
          ),
        ),
      ),
    );
  }
}

class _AppIcon extends StatelessWidget {
  final String? url;

  const _AppIcon({required this.url});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(10),
      ),
      child: url != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CachedNetworkImage(imageUrl: url!, fit: BoxFit.cover),
            )
          : const Icon(Icons.apps_rounded, color: AppTheme.textMuted),
    );
  }
}

class _StoreBadge extends StatelessWidget {
  final ReviewModel review;

  const _StoreBadge({required this.review});

  @override
  Widget build(BuildContext context) {
    final matched = review.storeCheckStatus == StoreCheckStatus.matched;
    final color = matched ? AppTheme.accentGreen : AppTheme.accentAmber;
    final label = review.storeCheckStatus == StoreCheckStatus.notChecked
        ? 'Kontrol bekliyor'
        : '${review.storeCheckStatus.displayName}${review.storeCheckScore != null ? ' · ${review.storeCheckScore}' : ''}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.24)),
      ),
      child: Text(
        label,
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}
