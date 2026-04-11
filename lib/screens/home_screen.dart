import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';
import '../models/listing_model.dart';
import '../providers/providers.dart';
import '../widgets/listing_card.dart';
import '../widgets/notifications_sheet.dart';
import '../widgets/platform_filter_chip.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Future<void> _onRefresh() async {
    final selectedPlatform = ref.read(selectedPlatformFilterProvider);
    ref.invalidate(filteredListingsProvider(selectedPlatform));
    ref.invalidate(activeListingsProvider);
    ref.read(currentUserProvider.notifier).refresh();
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final selectedPlatform = ref.watch(selectedPlatformFilterProvider);
    final listingsAsync = ref.watch(filteredListingsProvider(selectedPlatform));
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName ?? 'Kullanıcı';

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      body: RefreshIndicator(
        color: AppTheme.accentTeal,
        backgroundColor: AppTheme.surfaceDark,
        onRefresh: _onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          // Premium Header
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.accentPurple.withOpacity(0.08),
                    AppTheme.primaryDark,
                    AppTheme.accentTeal.withOpacity(0.04),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: AppTheme.tealGradient,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.accentTeal.withOpacity(0.2),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            'assets/images/app_icon.png',
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tekrar Hoşgeldin 👋',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              displayName.split(' ').first,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: Colors.transparent,
                            isScrollControlled: true,
                            builder: (ctx) => Padding(
                              padding: EdgeInsets.only(
                                top: MediaQuery.of(context).padding.top + 40,
                              ),
                              child: const NotificationsSheet(),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.cardDark.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withOpacity(0.04)),
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(Icons.notifications_none_rounded, color: AppTheme.textSecondary, size: 22),
                              Consumer(
                                builder: (context, ref, child) {
                                  final unreadCount = ref.watch(unreadNotificationsCountProvider);
                                  if (unreadCount == 0) return const SizedBox();
                                  return Positioned(
                                    top: -2,
                                    right: -2,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: AppTheme.accentRed,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        unreadCount > 9 ? '9+' : unreadCount.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Platform Filters
          SliverToBoxAdapter(
            child: _buildFilters(selectedPlatform),
          ),
          // Section Title
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AppTheme.gradientText(
                          gradient: AppTheme.tealGradient,
                          child: const Text(
                            'Pazardaki İlanlar',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  listingsAsync.whenOrNull(
                    data: (listings) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.accentTeal.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${listings.length} aktif',
                        style: const TextStyle(
                          color: AppTheme.accentTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ) ?? const SizedBox(),
                ],
              ),
            ),
          ),
          // Listings
          listingsAsync.when(
            data: (listings) {
              if (listings.isEmpty) {
                return SliverFillRemaining(
                  child: _buildEmptyState(),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ListingCard(
                          listing: listings[index],
                          onTap: () => context
                              .push('/listing/${listings[index].id}'),
                        ),
                      );
                    },
                    childCount: listings.length,
                  ),
                ),
              );
            },
            loading: () => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator(color: AppTheme.accentTeal)),
            ),
            error: (e, _) => SliverFillRemaining(
              child: Center(
                child: Text(
                  'Hata: ${e.toString()}',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          ),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters(ReviewPlatform? selected) {
    final allowedPlatforms = ref.watch(allowedPlatformsProvider);

    // İzin verilen platform listesi boşsa veya uygulamada tamamen hata çıkarsa güvenliği sağla
    if (allowedPlatforms.isEmpty) {
      return const SizedBox(height: 56);
    }

    // Eğer sadece bir platforma izin varsa (örn: sadece Apple), Tümü filtresine gerek yok
    // Tek platformu zorunlu olarak seçili gösterebilir veya sadece o platformu basabiliriz.
    // Şıklık açısından eğer 1 platform varsayılan ise, sadece o platformun filtresini gösterelim.
    if (allowedPlatforms.length == 1) {
      return SizedBox(
        height: 56,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            PlatformFilterChip(
              label: allowedPlatforms.first.displayName,
              icon: allowedPlatforms.first.buildIcon(size: 14),
              isSelected: true,
              onTap: () {}, // Zaten tek seçenek, değiştiremez
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          PlatformFilterChip(
            label: 'Tümü',
            icon: null,
            isSelected: selected == null,
            onTap: () =>
                ref.read(selectedPlatformFilterProvider.notifier).state = null,
          ),
          ...allowedPlatforms.map((platform) {
            return PlatformFilterChip(
              label: platform.displayName,
              icon: platform.buildIcon(size: 14),
              isSelected: selected == platform,
              onTap: () => ref
                  .read(selectedPlatformFilterProvider.notifier)
                  .state = platform,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.accentTeal.withOpacity(0.1),
                  AppTheme.accentPurple.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.04)),
            ),
            child: const Icon(
              Icons.search_off_rounded,
              color: AppTheme.textMuted,
              size: 40,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Henüz ilan yok',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'İlk ilanı sen oluştur!',
            style: TextStyle(
              fontSize: 14,
              color: AppTheme.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

