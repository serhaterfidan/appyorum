import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../models/review_model.dart';
import '../models/withdrawal_request_model.dart';
import '../providers/providers.dart';

class AdminWithdrawalsScreen extends ConsumerStatefulWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  ConsumerState<AdminWithdrawalsScreen> createState() =>
      _AdminWithdrawalsScreenState();
}

class _AdminWithdrawalsScreenState
    extends ConsumerState<AdminWithdrawalsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isTriggeringStoreCheck = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    final requestsAsync = ref.watch(withdrawalRequestsProvider);
    final submittedReviewsAsync = ref.watch(adminSubmittedReviewsProvider);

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
            'Withdrawals',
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
        onRefresh: () async => ref.invalidate(withdrawalRequestsProvider),
        child: requestsAsync.when(
          data: (requests) {
            final normalizedQuery = _searchQuery.trim().toLowerCase();
            final filteredRequests = normalizedQuery.isEmpty
                ? requests
                : requests.where((request) {
                    return request.userEmail.toLowerCase().contains(
                              normalizedQuery,
                            ) ||
                        request.userId.toLowerCase().contains(
                              normalizedQuery,
                            ) ||
                        request.ibanFullName.toLowerCase().contains(
                              normalizedQuery,
                            ) ||
                        request.iban.toLowerCase().contains(normalizedQuery);
                  }).toList();

            if (requests.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  _StoreReviewMonitorCard(
                    isLoading: _isTriggeringStoreCheck,
                    onPressed: _triggerStoreReviewMonitor,
                  ),
                  const SizedBox(height: 16),
                  _ReviewQueueSection(
                    reviewsAsync: submittedReviewsAsync,
                    onOpen: _openReviewQueue,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: AppTheme.glassDecoration(),
                    child: const Center(
                      child: Text(
                        'Henüz çekim talebi yok',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  ),
                ],
              );
            }

            final pendingTotal = requests
                .where((request) => request.isPending)
                .fold<double>(0, (sum, request) => sum + request.amount);

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                _StoreReviewMonitorCard(
                  isLoading: _isTriggeringStoreCheck,
                  onPressed: _triggerStoreReviewMonitor,
                ),
                const SizedBox(height: 16),
                _ReviewQueueSection(
                  reviewsAsync: submittedReviewsAsync,
                  onOpen: _openReviewQueue,
                ),
                const SizedBox(height: 16),
                _SummaryCard(
                  pendingCount:
                      requests.where((request) => request.isPending).length,
                  pendingTotal: pendingTotal,
                ),
                const SizedBox(height: 16),
                _SearchField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  onClear: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                ),
                const SizedBox(height: 16),
                if (filteredRequests.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: AppTheme.glassDecoration(),
                    child: const Center(
                      child: Text(
                        'Arama ile eşleşen çekim talebi yok',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  )
                else
                  ...filteredRequests.map(
                    (request) => _WithdrawalCard(request: request),
                  ),
                const SizedBox(height: 80),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Hata: $e')),
        ),
      ),
    );
  }

  Future<void> _triggerStoreReviewMonitor() async {
    setState(() => _isTriggeringStoreCheck = true);
    try {
      await ref.read(databaseServiceProvider).triggerStoreReviewMonitor();
      ref.invalidate(pendingApprovalsProvider);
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
      data: (reviews) {
        return Container(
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
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppTheme.accentAmber.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.rate_review_rounded,
                      color: AppTheme.accentAmber,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Yorum inceleme kuyruğu',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reviews.isEmpty
                              ? 'Bekleyen yorum yok'
                              : '${reviews.length} yorum onay bekliyor',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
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
              if (reviews.isNotEmpty) ...[
                const SizedBox(height: 14),
                ...reviews.asMap().entries.map((entry) {
                  final index = entry.key;
                  final review = entry.value;
                  return _AdminReviewListItem(
                    review: review,
                    onTap: () => onOpen(reviews, index),
                  );
                }),
              ],
            ],
          ),
        );
      },
      loading: () => Container(
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.glassDecoration(),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text(
              'Yorum kuyruğu yükleniyor',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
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

  const _AdminReviewListItem({
    required this.review,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<ListingModel?>(
      future: ref.read(databaseServiceProvider).getListing(review.listingId),
      builder: (context, snapshot) {
        final listing = snapshot.data;
        final comment = review.matchedStoreReviewText;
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
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceDark,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: listing?.appIconUrl != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CachedNetworkImage(
                            imageUrl: listing!.appIconUrl!,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const Icon(
                          Icons.apps_rounded,
                          color: AppTheme.textMuted,
                        ),
                ),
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
                      if (comment != null && comment.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          comment,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppTheme.textMuted,
                ),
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
    if (_reviews.isEmpty) {
      return AlertDialog(
        backgroundColor: AppTheme.surfaceDark,
        content: const Text(
          'Kuyruk bitti.',
          style: TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Kapat'),
          ),
        ],
      );
    }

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
                        if (review.matchedStoreReviewText != null &&
                            review.matchedStoreReviewText!.isNotEmpty)
                          _StoreCommentBox(review: review),
                        if (review.matchedStoreReviewText != null &&
                            review.matchedStoreReviewText!.isNotEmpty)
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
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
          Text(
            'Reviewer: ${review.reviewerName}',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          Text(
            'Profil: ${review.platformProfileName}',
            style: const TextStyle(color: AppTheme.textMuted),
          ),
          if (review.storeCheckStatus != StoreCheckStatus.notChecked) ...[
            const SizedBox(height: 8),
            _Badge(
              label:
                  '${review.storeCheckStatus.displayName}${review.storeCheckScore != null ? ' · ${review.storeCheckScore}' : ''}',
              color: review.storeCheckStatus == StoreCheckStatus.matched
                  ? AppTheme.accentGreen
                  : AppTheme.accentAmber,
            ),
          ],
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if (review.matchedStoreUserName != null)
                review.matchedStoreUserName,
              if (review.matchedStoreRating != null)
                '${review.matchedStoreRating} yıldız',
            ].join(' · '),
            style: const TextStyle(
              color: AppTheme.accentGreen,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            review.matchedStoreReviewText ?? '',
            style: const TextStyle(
              color: AppTheme.textSecondary,
              height: 1.35,
            ),
          ),
        ],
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
        child: const Text(
          'Ekran görüntüsü yok',
          style: TextStyle(color: AppTheme.textMuted),
        ),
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
          errorWidget: (_, __, ___) => Container(
            height: 260,
            alignment: Alignment.center,
            color: AppTheme.cardDark,
            child: const Text(
              'Görsel yüklenemedi',
              style: TextStyle(color: AppTheme.accentRed),
            ),
          ),
        ),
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
                      'Store review kontrolü',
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

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: AppTheme.textPrimary),
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Mail ile ara',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Temizle',
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Colors.white.withOpacity(0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.06)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.accentTeal, width: 1.5),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int pendingCount;
  final double pendingTotal;

  const _SummaryCard({required this.pendingCount, required this.pendingTotal});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.premiumCardDecoration(
        borderRadius: 18,
        glowColor: AppTheme.accentTeal,
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.accentTeal.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.payments_rounded,
              color: AppTheme.accentTeal,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bekleyen çekimler',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$pendingCount talep · ₺${pendingTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WithdrawalCard extends ConsumerStatefulWidget {
  final WithdrawalRequestModel request;

  const _WithdrawalCard({required this.request});

  @override
  ConsumerState<_WithdrawalCard> createState() => _WithdrawalCardState();
}

class _WithdrawalCardState extends ConsumerState<_WithdrawalCard> {
  bool _isCompleting = false;

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final statusColor =
        request.isPending ? AppTheme.accentOrange : AppTheme.accentGreen;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.premiumCardDecoration(borderRadius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.userEmail.isEmpty
                          ? request.userId
                          : request.userEmail,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat(
                        'dd MMM yyyy HH:mm',
                        'tr',
                      ).format(request.createdAt),
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _Badge(
                label: request.isPending ? 'pending' : 'completed',
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Metric(
                label: 'Talep',
                value: '₺${request.amount.toStringAsFixed(2)}',
              ),
              _Metric(
                label: 'Bakiye',
                value: '₺${request.userBalance.toStringAsFixed(2)}',
              ),
              _Metric(
                label: 'Bekleyen',
                value: '₺${request.userPendingWithdrawals.toStringAsFixed(2)}',
              ),
              _Badge(
                label: request.isIban ? 'IBAN' : request.cryptoAssetLabel,
                color: request.isIban
                    ? AppTheme.accentBlue
                    : AppTheme.accentPurple,
              ),
              if (!request.isIban)
                _Metric(
                  label: 'Gönderilecek',
                  value: request.cryptoAmountLabel,
                ),
              if (!request.isIban)
                _Metric(
                  label: 'Kur',
                  value: request.cryptoRateLabel,
                ),
              _Badge(
                label: request.isMailSent
                    ? 'mail sent'
                    : request.mailStatus.replaceAll('_', ' '),
                color: request.isMailSent
                    ? AppTheme.accentGreen
                    : AppTheme.textMuted,
              ),
              if (request.completedManually)
                const _Badge(label: 'manual', color: AppTheme.accentBlue),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(
                ClipboardData(
                  text: request.isIban
                      ? '${request.displayFullName}\n${request.destinationLabel}'
                      : '${request.cryptoAssetLabel}\n${request.cryptoAmountLabel}\n${request.address}',
                ),
              );
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      request.isIban
                          ? 'IBAN bilgisi kopyalandı'
                          : 'Kripto çekim bilgisi kopyalandı',
                    ),
                  ),
                );
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.06)),
              ),
              child: Text(
                request.isIban
                    ? '${request.displayFullName}\n${request.destinationLabel}'
                    : '${request.cryptoAssetLabel}\n${request.cryptoAmountLabel}\n${request.cryptoRateLabel}\n${request.address}',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
              ),
            ),
          ),
          if (request.isPending) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isCompleting ? null : () => _complete(request.id),
                icon: _isCompleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_rounded),
                label: const Text('Completed yap ve bakiyeyi sıfırla'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _complete(String requestId) async {
    setState(() => _isCompleting = true);
    try {
      await ref
          .read(databaseServiceProvider)
          .completeWithdrawalRequest(requestId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Çekim completed yapıldı, bakiye sıfırlandı.'),
            backgroundColor: AppTheme.accentGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;

  const _Metric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.24)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
