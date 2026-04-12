import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/theme/app_theme.dart';
import '../core/constants.dart';
import '../models/listing_model.dart';
import '../providers/providers.dart';

class CreateListingScreen extends ConsumerStatefulWidget {
  const CreateListingScreen({super.key});

  @override
  ConsumerState<CreateListingScreen> createState() => _CreateListingScreenState();
}

class _CreateListingScreenState extends ConsumerState<CreateListingScreen> {
  final _formKey = GlobalKey<FormState>();
  
  ReviewPlatform _selectedPlatform = ReviewPlatform.googlePlay;
  final _appNameController = TextEditingController();
  final _appUrlController = TextEditingController();
  final _priceController = TextEditingController();
  final _reviewCountController = TextEditingController(text: '5');
  final _guidelinesController = TextEditingController();
  int _minStars = 5;
  int _deadlineDays = 7;
  bool _isLoading = false;

  double get _pricePerReview => double.tryParse(_priceController.text) ?? 0;
  int get _reviewCount => int.tryParse(_reviewCountController.text) ?? 0;
  double get _subtotal => _pricePerReview * _reviewCount;
  double get _commission => _subtotal * AppConstants.commissionRate;
  double get _totalCost => _subtotal + _commission;

  @override
  void dispose() {
    _appNameController.dispose();
    _appUrlController.dispose();
    _priceController.dispose();
    _reviewCountController.dispose();
    _guidelinesController.dispose();
    super.dispose();
  }

  Future<void> _createListing() async {
    if (!_formKey.currentState!.validate()) return;
    
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    setState(() => _isLoading = true);

    try {
      final userModel = await ref.read(authServiceProvider).getUserModel(user.uid);
      
      // Check wallet balance
      if (userModel != null && userModel.walletBalance < _totalCost) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Yetersiz bakiye! Lütfen cüzdanınıza bakiye yükleyin.')),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      final listing = ListingModel(
        id: '',
        ownerId: user.uid,
        ownerName: userModel?.displayName ?? user.displayName ?? 'Kullanıcı',
        ownerPhotoUrl: userModel?.photoUrl ?? user.photoURL,
        platform: _selectedPlatform,
        appName: _appNameController.text.trim(),
        appUrl: _appUrlController.text.trim(),
        minStars: _minStars,
        requestedReviews: _reviewCount,
        pricePerReview: _pricePerReview,
        totalCost: _totalCost,
        commission: _commission,
        guidelines: _guidelinesController.text.trim().isNotEmpty
            ? _guidelinesController.text.trim()
            : null,
        createdAt: DateTime.now(),
        deadline: DateTime.now().add(Duration(days: _deadlineDays)),
      );

      await ref.read(databaseServiceProvider).createListing(listing);

      // Lock escrow
      if (userModel != null) {
        final newBalance = userModel.walletBalance - _totalCost;
        final newEscrow = userModel.escrowBalance + _totalCost;
        await ref.read(databaseServiceProvider).updateUserBalance(user.uid, newBalance);
        await ref.read(databaseServiceProvider).updateUserEscrow(user.uid, newEscrow);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('İlan başarıyla oluşturuldu! ✅')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowedPlatforms = ref.watch(allowedPlatformsProvider);
    // Seçili platform kullanıcının filtre listesinde yoksa ilk müsait olan seçilsin
    if (allowedPlatforms.isNotEmpty && !allowedPlatforms.contains(_selectedPlatform)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _selectedPlatform = allowedPlatforms.first;
          });
        }
      });
    }

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        title: AppTheme.gradientText(
          gradient: AppTheme.tealGradient,
          child: const Text(
            'İlan Oluştur',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Platform Selection
            _buildSectionTitle('Platform Seçimi'),
            const SizedBox(height: 8),
            _buildPlatformSelector(),
            const SizedBox(height: 24),

            // App Info
            _buildSectionTitle('Uygulama Bilgileri'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _appNameController,
              decoration: const InputDecoration(
                labelText: 'Uygulama / İşletme Adı',
                hintText: 'örn: MyApp',
                prefixIcon: Icon(Icons.apps_rounded, size: 20),
              ),
              validator: (v) => v?.isEmpty == true ? 'Zorunlu alan' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _appUrlController,
              decoration: const InputDecoration(
                labelText: 'Uygulama Linki',
                hintText: 'https://play.google.com/store/apps/...',
                prefixIcon: Icon(Icons.link_rounded, size: 20),
              ),
              keyboardType: TextInputType.url,
              validator: (v) {
                if (v?.isEmpty == true) return 'Zorunlu alan';
                if (!v!.startsWith('http')) return 'Geçerli bir URL girin';
                return null;
              },
            ),
            const SizedBox(height: 24),

            // Review Requirements
            _buildSectionTitle('Yorum Gereksinimleri'),
            const SizedBox(height: 8),
            _buildStarSelector(),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _reviewCountController,
                    decoration: const InputDecoration(
                      labelText: 'Yorum Sayısı',
                      prefixIcon: Icon(Icons.format_list_numbered, size: 20),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final count = int.tryParse(v ?? '') ?? 0;
                      if (count < 1) return 'En az 1';
                      if (count > 100) return 'En fazla 100';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _priceController,
                    decoration: const InputDecoration(
                      labelText: 'Yorum Başı (₺)',
                      prefixIcon: Icon(Icons.payments_rounded, size: 20),
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final price = double.tryParse(v ?? '') ?? 0;
                      if (price < AppConstants.minReviewPrice) return 'Min ₺${AppConstants.minReviewPrice.toInt()}';
                      if (price > AppConstants.maxReviewPrice) return 'Max ₺${AppConstants.maxReviewPrice.toInt()}';
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Deadline
            _buildSectionTitle('İlan Süresi'),
            const SizedBox(height: 8),
            _buildDeadlineSelector(),
            const SizedBox(height: 24),

            // Guidelines
            _buildSectionTitle('Yorum Yönergeleri (Opsiyonel)'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _guidelinesController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText:
                    'Reviewer\'lara özel talimatlar yazabilirsiniz...\nörn: "Lütfen uygulamanın X özelliğinden bahsedin"',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 24),

            // Cost Summary
            _buildCostSummary(),
            const SizedBox(height: 24),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: Container(
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: AppTheme.glowShadow,
                ),
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _createListing,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'İlanı Yayınla 🚀',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AppTheme.textPrimary,
        letterSpacing: -0.3,
      ),
    );
  }

  Widget _buildPlatformSelector() {
    final allowedPlatforms = ref.watch(allowedPlatformsProvider);
    
    if (allowedPlatforms.isEmpty) return const SizedBox();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: allowedPlatforms.map((platform) {
        final isSelected = _selectedPlatform == platform;
        return GestureDetector(
          onTap: () => setState(() => _selectedPlatform = platform),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? LinearGradient(
                      colors: [
                        AppTheme.accentTeal.withOpacity(0.15),
                        AppTheme.accentCyan.withOpacity(0.08),
                      ],
                    )
                  : null,
              color: isSelected ? null : const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? AppTheme.accentTeal.withOpacity(0.5)
                    : Colors.white.withOpacity(0.06),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                platform.buildIcon(size: 18),
                const SizedBox(width: 8),
                Text(
                  platform.displayName,
                  style: TextStyle(
                    color: isSelected
                        ? AppTheme.accentTeal
                        : AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStarSelector() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.premiumCardDecoration(borderRadius: 14),
      child: Row(
        children: [
          const Text(
            'Minimum Yıldız: ',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
          ),
          const Spacer(),
          ...List.generate(2, (i) {
            final stars = i + 4;
            final isSelected = _minStars == stars;
            return Padding(
              padding: const EdgeInsets.only(left: 8),
              child: GestureDetector(
                onTap: () => setState(() => _minStars = stars),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: isSelected
                        ? AppTheme.amberGradient
                        : null,
                    color: isSelected ? null : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? Colors.transparent
                          : Colors.white.withOpacity(0.06),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '$stars',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppTheme.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.star_rounded,
                        size: 16,
                        color: isSelected
                            ? Colors.white
                            : AppTheme.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDeadlineSelector() {
    final options = [3, 7, 14, 30];
    return Row(
      children: options.map((days) {
        final isSelected = _deadlineDays == days;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: days == 30 ? 0 : 8),
            child: GestureDetector(
              onTap: () => setState(() => _deadlineDays = days),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? LinearGradient(
                          colors: [
                            AppTheme.accentPurple.withOpacity(0.2),
                            AppTheme.accentBlue.withOpacity(0.1),
                          ],
                        )
                      : null,
                  color: isSelected ? null : const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.accentPurple.withOpacity(0.4)
                        : Colors.white.withOpacity(0.06),
                  ),
                ),
                child: Center(
                  child: Text(
                    '$days gün',
                    style: TextStyle(
                      color: isSelected
                          ? AppTheme.accentPurple
                          : AppTheme.textSecondary,
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCostSummary() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: AppTheme.premiumCardDecoration(borderRadius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sipariş Özeti',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          _buildCostRow('Yorum Ücreti', '${_reviewCount}x ₺${_pricePerReview.toStringAsFixed(2)}', '₺${_subtotal.toStringAsFixed(2)}'),
          const SizedBox(height: 12),
          _buildCostRow('Platform Komisyonu (%15)', '', '₺${_commission.toStringAsFixed(2)}',
              color: AppTheme.accentOrange),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withOpacity(0.0),
                    Colors.white.withOpacity(0.1),
                    Colors.white.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Toplam Ödenecek',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              AppTheme.gradientText(
                gradient: AppTheme.tealGradient,
                child: Text(
                  '₺${_totalCost.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCostRow(String label, String detail, String amount,
      {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 14,
              ),
            ),
            if (detail.isNotEmpty)
              Text(
                ' ($detail)',
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                ),
              ),
          ],
        ),
        Text(
          amount,
          style: TextStyle(
            color: color ?? AppTheme.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
