import 'dart:async';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/theme/app_theme.dart';
import '../models/review_model.dart';
import '../providers/providers.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:http/http.dart' as http;

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  final _amountController = TextEditingController();
  final Set<String> _notifiedTxIds = {};

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Canlı İşlem Durumu Taraması (Toast Bildirimi İçin)
    ref.listen<AsyncValue<List<WalletTransaction>>>(userTransactionsProvider, (
      previous,
      next,
    ) {
      if (previous != null && previous.hasValue && next.hasValue && mounted) {
        final prevList = previous.value!;
        final nextList = next.value!;

        for (final nextTx in nextList) {
          final descLower = (nextTx.description ?? '').toLowerCase();
          final isNowCompleted = descLower.contains('tamamlandı');

          if (isNowCompleted && !_notifiedTxIds.contains(nextTx.id)) {
            final prevTx = prevList.where((t) => t.id == nextTx.id).firstOrNull;
            if (prevTx != null) {
              final prevDescLower = (prevTx.description ?? '').toLowerCase();
              final wasPending = prevDescLower.contains('bekliyor') ||
                  prevDescLower.contains('alındı');

              if (wasPending) {
                _notifiedTxIds.add(nextTx.id);
                // Başarı Toast/Snackbar Bildirimi
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'İşlem Onaylandı: ₺${nextTx.amount.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    backgroundColor: AppTheme.accentGreen,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    margin: const EdgeInsets.all(16),
                    duration: const Duration(seconds: 4),
                  ),
                );
              }
            }
          }
        }
      }
    });

    final userAsync = ref.watch(currentUserProvider);
    final transactionsAsync = ref.watch(userTransactionsProvider);

    return Scaffold(
      backgroundColor: AppTheme.primaryDark,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryDark,
        title: AppTheme.gradientText(
          gradient: AppTheme.tealGradient,
          child: const Text(
            'Cüzdan',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ),
      body: userAsync.when(
        data: (user) {
          if (user == null) {
            return const Center(child: Text('Giriş yapın'));
          }
          return RefreshIndicator(
            color: AppTheme.accentTeal,
            backgroundColor: AppTheme.surfaceDark,
            onRefresh: () => _onRefresh(ref),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                // Balance Card
                _buildBalanceCard(
                  user.walletBalance,
                  user.escrowBalance,
                  user.pendingWithdrawals,
                ),
                const SizedBox(height: 16),

                // Quick Actions
                Row(
                  children: [
                    Expanded(
                      child: _buildActionButton(
                        'Bakiye Yükle',
                        Icons.add_circle_rounded,
                        AppTheme.accentGreen,
                        () => _showDepositDialog(),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildActionButton(
                        'Çekim Talebi',
                        Icons.arrow_circle_down_rounded,
                        AppTheme.accentPurple,
                        () => _showWithdrawDialog(user.walletBalance),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Transactions
                const Text(
                  'İşlem Geçmişi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                transactionsAsync.when(
                  data: (transactions) {
                    if (transactions.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(24),
                        decoration: AppTheme.glassDecoration(),
                        child: const Center(
                          child: Text(
                            'Henüz işlem yok',
                            style: TextStyle(color: AppTheme.textMuted),
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: transactions
                          .map((t) => _buildTransactionCard(t))
                          .toList(),
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Hata: $e'),
                ),
                const SizedBox(height: 80),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Hata: $e')),
      ),
    );
  }

  Future<void> _onRefresh(WidgetRef ref) async {
    // 1) Trigger the Cloudflare worker to scan blockchain for pending deposits/withdrawals
    try {
      await http.get(
        Uri.parse('${AppConstants.workerBaseUrl}/api/process-chain'),
      );
    } catch (_) {
      // Silently fail - the cron will catch up anyway
    }
    // 2) Refresh the user data stream
    ref.read(currentUserProvider.notifier).refresh();
    // 3) Invalidate transactions to force re-fetch
    ref.invalidate(userTransactionsProvider);
    // Small delay to let Firebase streams settle
    await Future.delayed(const Duration(milliseconds: 500));
  }

  Widget _buildBalanceCard(double balance, double escrow, double pending) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Base Dark Background
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF1E1E2C), Color(0xFF111118)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: Colors.white.withOpacity(0.06),
                width: 1.5,
              ),
            ),
          ),
          // Top Right Glow
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.accentPurple.withOpacity(0.4),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Bottom Left Glow
          Positioned(
            bottom: -60,
            left: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.accentBlue.withOpacity(0.35),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Content
          Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Toplam Bakiye',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(
                      Icons.account_balance_wallet_rounded,
                      color: Colors.white.withOpacity(0.3),
                      size: 24,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '₺${balance.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        color: AppTheme.accentOrange.withOpacity(0.9),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Escrow (Kilitli): ₺${escrow.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.85),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color.withOpacity(0.1), color.withOpacity(0.04)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.1)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionCard(WalletTransaction t) {
    final isIncome = t.amount > 0;
    final rawDesc = t.description ?? '';
    final descLower = rawDesc.toLowerCase();

    // Check both raw and lower to bypass Turkish 'İ' lowercase issues
    final isPending = descLower.contains('bekliyor') ||
        rawDesc.contains('Bekliyor') ||
        descLower.contains('alındı') ||
        rawDesc.contains('Alındı');
    final isCancelled =
        descLower.contains('iptal') || rawDesc.contains('İptal');

    final color = isCancelled
        ? AppTheme.accentRed
        : (!isIncome
            ? AppTheme.accentPurple
            : (isPending ? AppTheme.accentOrange : AppTheme.accentGreen));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Left accent bar
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isCancelled
                            ? Icons.cancel_outlined
                            : (isPending
                                ? Icons.access_time_rounded
                                : (isIncome
                                    ? Icons.arrow_downward_rounded
                                    : Icons.arrow_upward_rounded)),
                        color: color,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.type.displayName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t.description ??
                                DateFormat(
                                  'dd MMM HH:mm',
                                  'tr',
                                ).format(t.createdAt),
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${isIncome && !isCancelled ? '+' : ''}₺${t.amount.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDepositDialog() {
    double? liveRateValue;
    bool isLoadingRate = false;
    bool isSubmitting = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          // Fetch live rate on first build
          if (liveRateValue == null && !isLoadingRate) {
            isLoadingRate = true;
            _fetchLiveUsdtRate().then((rate) {
              if (ctx.mounted) setSheetState(() => liveRateValue = rate);
            });
          }
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.92,
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Handle bar
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.accentGreen.withOpacity(0.3),
                                  AppTheme.accentTeal.withOpacity(0.15),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.currency_bitcoin_rounded,
                              color: AppTheme.accentGreen,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'Kripto (USDT) İle Yükle',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Live rate badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(10),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: liveRateValue != null
                                    ? AppTheme.accentGreen
                                    : AppTheme.accentOrange,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              liveRateValue != null
                                  ? 'Güncel Kur: 1 USDT = ₺${liveRateValue!.toStringAsFixed(2)}'
                                  : 'Kur yükleniyor...',
                              style: TextStyle(
                                color: liveRateValue != null
                                    ? AppTheme.accentGreen
                                    : AppTheme.accentOrange,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Harcamak istediğiniz TL bakiye tutarını girin. Güncel USDT kuruna göre ödeme adresi oluşturulacaktır.',
                        style:
                            TextStyle(color: AppTheme.textMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Bakiye Tutarı (₺)',
                          prefixIcon: const Icon(Icons.payments_rounded),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.04),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide:
                                const BorderSide(color: AppTheme.accentGreen),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [100, 250, 500, 1000].map((amount) {
                          return ActionChip(
                            label: Text(
                              '₺$amount',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            backgroundColor: Colors.white.withOpacity(0.06),
                            side: BorderSide(
                                color: Colors.white.withOpacity(0.1)),
                            onPressed: () =>
                                _amountController.text = amount.toString(),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF06D6A0), Color(0xFF00B4D8)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.accentGreen.withOpacity(0.3),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: (liveRateValue == null || isSubmitting)
                                ? null
                                : () async {
                                    if (isSubmitting) return;
                                    setSheetState(() => isSubmitting = true);
                                    await _generateCryptoPayment(
                                        ctx, liveRateValue!);
                                    if (ctx.mounted)
                                      setSheetState(() => isSubmitting = false);
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              disabledBackgroundColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    liveRateValue == null
                                        ? 'Kur Yükleniyor...'
                                        : 'Ödeme Talebi Oluştur',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Binance API'den güncel USDT/TRY kurunu çeker. Başarısız olursa fallback kullanır.
  Future<double> _fetchLiveUsdtRate() async {
    try {
      final workerRes = await http
          .get(Uri.parse('${AppConstants.workerBaseUrl}/api/usdt-rate'))
          .timeout(const Duration(seconds: 5));
      if (workerRes.statusCode == 200) {
        final data = Uri.decodeFull(workerRes.body);
        final rate = double.tryParse(
          RegExp(r'"rate"\s*:\s*([\d.]+)').firstMatch(data)?.group(1) ?? '',
        );
        if (rate != null && rate > 0) return rate;
      }
    } catch (_) {}

    try {
      final binanceRes = await http
          .get(
            Uri.parse(
              'https://api.binance.com/api/v3/ticker/price?symbol=USDTTRY',
            ),
          )
          .timeout(const Duration(seconds: 5));
      if (binanceRes.statusCode == 200) {
        final rate = double.tryParse(
          RegExp(
                r'"price"\s*:\s*"([\d.]+)"',
              ).firstMatch(binanceRes.body)?.group(1) ??
              '',
        );
        if (rate != null && rate > 0) return rate;
      }
    } catch (_) {}

    return AppConstants.usdToTryRate;
  }

  Future<void> _generateCryptoPayment(BuildContext ctx, double liveRate) async {
    final amountTry = double.tryParse(_amountController.text);
    if (amountTry == null || amountTry < 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimum 50 ₺ girmelisiniz')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // 1) Güncel kur ile USDT hesapla
    final baseUsdt = amountTry / liveRate;

    // 2) Benzersiz tanımlama için rastgele 4 haneli ondalık ekle
    final randomFraction = Random().nextInt(8999) + 1000;
    final fractionString =
        (randomFraction / 10000).toStringAsFixed(4).substring(1);
    final exactAmountUsdt = double.parse(
      baseUsdt.toInt().toString() + fractionString,
    );

    try {
      await ref
          .read(databaseServiceProvider)
          .createDepositIntent(user.uid, amountTry, exactAmountUsdt);

      _amountController.clear();
      if (ctx.mounted) Navigator.pop(ctx);

      if (mounted) {
        _showCryptoInvoiceScreen(exactAmountUsdt, liveRate);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    }
  }

  void _showCryptoInvoiceScreen(double requiredAmountUsdt, double liveRate) {
    const expirationDuration = Duration(hours: 2);
    final expiresAt = DateTime.now().add(expirationDuration);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        Timer? countdownTimer;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            // Start countdown timer
            countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
              if (ctx.mounted) setSheetState(() {});
            });

            final remaining = expiresAt.difference(DateTime.now());
            final isExpired = remaining.isNegative;
            final hours = remaining.inHours.clamp(0, 99);
            final minutes = (remaining.inMinutes % 60).clamp(0, 59);
            final seconds = (remaining.inSeconds % 60).clamp(0, 59);
            final timerText =
                '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
            final timerProgress = isExpired
                ? 0.0
                : remaining.inSeconds / expirationDuration.inSeconds;

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.92,
              decoration: const BoxDecoration(
                color: Color(0xFF0D0D14),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 12, 16, 0),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () {
                            countdownTimer?.cancel();
                            Navigator.pop(ctx);
                          },
                          icon: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'AppYorum',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withOpacity(0.6),
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 24),

                          // Amount Section
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Flexible(
                                child: Text(
                                  '${requiredAmountUsdt.toStringAsFixed(4)} USDT',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -1,
                                    height: 1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: requiredAmountUsdt.toStringAsFixed(
                                        4,
                                      ),
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Tutar kopyalandı!'),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    Icons.copy_rounded,
                                    color: Colors.white.withOpacity(0.5),
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Network Badge
                          Row(
                            children: [
                              const Text(
                                'Network · ',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFF0B90B,
                                  ).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'BSC (BEP20)',
                                  style: TextStyle(
                                    color: Color(0xFFF0B90B),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Rate info
                          Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: Colors.white.withOpacity(0.4),
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Güncel Kur: 1 USDT = ₺${liveRate.toStringAsFixed(2)}',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.4),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 28),

                          // QR + Address Card
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A2E),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.06),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // QR Code
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: QrImageView(
                                        data: AppConstants.masterUsdtWallet,
                                        version: QrVersions.auto,
                                        size: 100.0,
                                        backgroundColor: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    // Address info
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Alıcı Cüzdan Adresi',
                                            style: TextStyle(
                                              color: AppTheme.accentGreen
                                                  .withOpacity(0.8),
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  AppConstants.masterUsdtWallet,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    fontFamily: 'monospace',
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              GestureDetector(
                                                onTap: () {
                                                  Clipboard.setData(
                                                    const ClipboardData(
                                                      text: AppConstants
                                                          .masterUsdtWallet,
                                                    ),
                                                  );
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        'Adres kopyalandı!',
                                                      ),
                                                    ),
                                                  );
                                                },
                                                child: Container(
                                                  padding: const EdgeInsets.all(
                                                    6,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withOpacity(0.08),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      8,
                                                    ),
                                                  ),
                                                  child: const Icon(
                                                    Icons.copy_rounded,
                                                    color: Colors.white,
                                                    size: 16,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            'TAM OLARAK ${requiredAmountUsdt.toStringAsFixed(4)} USDT gönderin.',
                                            style: TextStyle(
                                              color: Colors.white.withOpacity(
                                                0.4,
                                              ),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Timer & Status Row
                          Row(
                            children: [
                              // Expiration Timer
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1A1A2E),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.06),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: CircularProgressIndicator(
                                          value: timerProgress,
                                          strokeWidth: 3,
                                          backgroundColor:
                                              Colors.white.withOpacity(0.08),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            isExpired
                                                ? AppTheme.accentRed
                                                : AppTheme.accentGreen,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Kalan Süre',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            isExpired
                                                ? 'SÜRESİ DOLDU'
                                                : timerText,
                                            style: TextStyle(
                                              color: isExpired
                                                  ? AppTheme.accentRed
                                                  : AppTheme.accentGreen,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              fontFamily: 'monospace',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              // Confirmations
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1A1A2E),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.06),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: CircularProgressIndicator(
                                          value: 0,
                                          strokeWidth: 3,
                                          backgroundColor:
                                              Colors.white.withOpacity(0.08),
                                          valueColor:
                                              const AlwaysStoppedAnimation<
                                                  Color>(AppTheme.accentGreen),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      const Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Durum',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          SizedBox(height: 2),
                                          Text(
                                            'Bekleniyor',
                                            style: TextStyle(
                                              color: AppTheme.accentGreen,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // Warning
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.accentRed.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.accentRed.withOpacity(0.15),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppTheme.accentRed,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Yalnızca BSC (BEP20) ağı üzerinden ödeme yapınız. Eksik veya fazla tutar göndermeyin.',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.7),
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Listening indicator
                          Container(
                            padding: const EdgeInsets.all(14),
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: AppTheme.accentGreen.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.accentGreen.withOpacity(0.15),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.accentGreen.withOpacity(
                                      0.8,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Blockchain Ağı Dinleniyor...',
                                  style: TextStyle(
                                    color: AppTheme.accentGreen,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Close Button
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: OutlinedButton(
                              onPressed: () {
                                countdownTimer?.cancel();
                                Navigator.pop(ctx);
                              },
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: Colors.white.withOpacity(0.15),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text(
                                'Kapat (Ödeme Yaptım)',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showWithdrawDialog(double balance) {
    final withdrawController = TextEditingController();
    final walletController = TextEditingController();
    final fullNameController = TextEditingController();
    final ibanController = TextEditingController();
    String payoutMethod = 'crypto';
    double? liveRateValue;
    bool isLoadingRate = false;
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          // Fetch live rate on first build
          if (liveRateValue == null && !isLoadingRate) {
            isLoadingRate = true;
            _fetchLiveUsdtRate().then((rate) {
              if (ctx.mounted) setSheetState(() => liveRateValue = rate);
            });
          }

          final enteredAmount = double.tryParse(withdrawController.text) ?? 0;
          final estimatedUsdt = liveRateValue != null && enteredAmount > 0
              ? (enteredAmount / liveRateValue!).toStringAsFixed(2)
              : '0.00';
          final isCrypto = payoutMethod == 'crypto';
          final ibanRaw = _normalizeIban(ibanController.text);
          final showIbanError =
              !isCrypto && ibanRaw.length > 2 && !_isValidTurkishIban(ibanRaw);

          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.92,
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Handle bar
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.accentPurple.withOpacity(0.3),
                                  AppTheme.accentBlue.withOpacity(0.15),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet_rounded,
                              color: AppTheme.accentPurple,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'Çekim Talebi',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.03),
                          borderRadius: BorderRadius.circular(16),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.06)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kullanılabilir Bakiye',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.5),
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₺${balance.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Minimum Çekim',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.5),
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '₺${AppConstants.minWithdrawTry.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (liveRateValue != null) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: Colors.white.withOpacity(0.4),
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Güncel Kur: 1 USDT = ₺${liveRateValue!.toStringAsFixed(2)}',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.4),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'crypto',
                            icon: Icon(Icons.currency_bitcoin_rounded),
                            label: Text('Kripto'),
                          ),
                          ButtonSegment(
                            value: 'iban',
                            icon: Icon(Icons.account_balance_rounded),
                            label: Text('IBAN'),
                          ),
                        ],
                        selected: {payoutMethod},
                        onSelectionChanged: isSubmitting
                            ? null
                            : (selection) {
                                setSheetState(() {
                                  payoutMethod = selection.first;
                                });
                              },
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: withdrawController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        onChanged: (val) {
                          setSheetState(
                            () {},
                          ); // Trigger rebuild to update estimated USDT
                        },
                        decoration: InputDecoration(
                          labelText: 'Çekilecek Tutar (₺)',
                          labelStyle:
                              TextStyle(color: Colors.white.withOpacity(0.6)),
                          prefixIcon: const Icon(
                            Icons.currency_lira_rounded,
                            color: Colors.white70,
                          ),
                          suffixIcon: isCrypto
                              ? Padding(
                                  padding: const EdgeInsets.only(right: 16),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '~ $estimatedUsdt USDT',
                                        style: TextStyle(
                                          color:
                                              AppTheme.accentGreen.withOpacity(
                                            0.8,
                                          ),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.04),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: AppTheme.accentPurple,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (isCrypto)
                        TextField(
                          controller: walletController,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 15),
                          decoration: InputDecoration(
                            labelText: 'Binance USDT (BEP20) Adresiniz',
                            labelStyle: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                            ),
                            prefixIcon: const Icon(
                              Icons.wallet_rounded,
                              color: Colors.white70,
                            ),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.04),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppTheme.accentPurple,
                              ),
                            ),
                          ),
                        )
                      else ...[
                        TextField(
                          controller: fullNameController,
                          textCapitalization: TextCapitalization.words,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 15),
                          decoration: InputDecoration(
                            labelText: 'Ad Soyad',
                            labelStyle: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                            ),
                            prefixIcon: const Icon(
                              Icons.person_rounded,
                              color: Colors.white70,
                            ),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.04),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppTheme.accentPurple,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: ibanController,
                          textCapitalization: TextCapitalization.characters,
                          keyboardType: TextInputType.text,
                          inputFormatters: const [_TurkishIbanInputFormatter()],
                          onChanged: (_) => setSheetState(() {}),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 15),
                          decoration: InputDecoration(
                            labelText: 'IBAN',
                            hintText: 'TR00 0000 0000 0000 0000 0000 00',
                            errorText: showIbanError
                                ? 'Geçerli bir TR IBAN giriniz.'
                                : null,
                            labelStyle: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                            ),
                            prefixIcon: const Icon(
                              Icons.account_balance_rounded,
                              color: Colors.white70,
                            ),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.04),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: AppTheme.accentPurple,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 32),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: Colors.white.withOpacity(0.15),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text(
                                'İptal',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF8B5CF6),
                                    Color(0xFF3B82F6)
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        AppTheme.accentPurple.withOpacity(0.3),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ElevatedButton(
                                onPressed: ((isCrypto &&
                                            liveRateValue == null) ||
                                        isSubmitting)
                                    ? null
                                    : () async {
                                        if (isSubmitting) return;
                                        setSheetState(
                                            () => isSubmitting = true);

                                        final amount = double.tryParse(
                                          withdrawController.text,
                                        );
                                        final address =
                                            walletController.text.trim();
                                        final fullName =
                                            fullNameController.text.trim();
                                        final iban = ibanController.text
                                            .trim()
                                            .replaceAll(' ', '')
                                            .toUpperCase();
                                        final cryptoAmountUsdt =
                                            isCrypto && liveRateValue != null
                                                ? amount == null
                                                    ? null
                                                    : amount / liveRateValue!
                                                : null;

                                        if (amount == null ||
                                            amount <= 0 ||
                                            amount > balance) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Geçersiz veya yetersiz tutar girdiniz.',
                                              ),
                                            ),
                                          );
                                          setSheetState(
                                              () => isSubmitting = false);
                                          return;
                                        }

                                        if (amount <
                                            AppConstants.minWithdrawTry) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Minimum çekim tutarı ₺${AppConstants.minWithdrawTry.toStringAsFixed(0)} olmalıdır.',
                                              ),
                                            ),
                                          );
                                          setSheetState(
                                              () => isSubmitting = false);
                                          return;
                                        }

                                        if (isCrypto &&
                                            (address.isEmpty ||
                                                !address.startsWith('0x') ||
                                                address.length < 40)) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Geçerli bir BSC (BEP20) cüzdan adresi giriniz.',
                                              ),
                                            ),
                                          );
                                          setSheetState(
                                              () => isSubmitting = false);
                                          return;
                                        }

                                        if (!isCrypto &&
                                            (fullName.length < 3 ||
                                                !_isValidTurkishIban(iban))) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Ad soyad ve geçerli bir TR IBAN giriniz.',
                                              ),
                                            ),
                                          );
                                          setSheetState(
                                              () => isSubmitting = false);
                                          return;
                                        }

                                        final user =
                                            FirebaseAuth.instance.currentUser;
                                        if (user != null) {
                                          try {
                                            await ref
                                                .read(databaseServiceProvider)
                                                .createWithdrawRequest(
                                                  user.uid,
                                                  amount,
                                                  isCrypto ? address : iban,
                                                  payoutMethod: payoutMethod,
                                                  ibanFullName: isCrypto
                                                      ? null
                                                      : fullName,
                                                  iban: isCrypto ? null : iban,
                                                  cryptoAmountUsdt:
                                                      cryptoAmountUsdt,
                                                  cryptoRateTry: isCrypto
                                                      ? liveRateValue
                                                      : null,
                                                );

                                            if (ctx.mounted) {
                                              Navigator.pop(
                                                ctx,
                                              ); // Popup'ı işlem bitince kapat
                                            }

                                            if (mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    '✅ Çekim talebiniz başarıyla oluşturuldu!',
                                                  ),
                                                  backgroundColor:
                                                      AppTheme.accentGreen,
                                                ),
                                              );
                                            }
                                          } catch (e) {
                                            if (mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content:
                                                      Text('Hata oluştu: $e'),
                                                ),
                                              );
                                            }
                                          }
                                        }
                                        if (ctx.mounted) {
                                          setSheetState(
                                              () => isSubmitting = false);
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  shadowColor: Colors.transparent,
                                  disabledBackgroundColor: Colors.transparent,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: isSubmitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        isCrypto && liveRateValue == null
                                            ? 'Kur Yükleniyor...'
                                            : 'Talebi Onayla',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _normalizeIban(String value) {
    final raw = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (raw.startsWith('TR')) {
      return 'TR${raw.substring(2).replaceAll(RegExp(r'[^0-9]'), '')}';
    }
    if (raw.startsWith('T')) {
      return 'TR${raw.substring(1).replaceAll(RegExp(r'[^0-9]'), '')}';
    }
    return 'TR${raw.replaceAll(RegExp(r'[^0-9]'), '')}';
  }

  bool _isValidTurkishIban(String value) {
    final iban = _normalizeIban(value);
    if (!RegExp(r'^TR\d{24}$').hasMatch(iban)) return false;

    final rearranged = '${iban.substring(4)}${iban.substring(0, 4)}';
    var remainder = 0;
    for (final codeUnit in rearranged.codeUnits) {
      final char = String.fromCharCode(codeUnit);
      final replacement = int.tryParse(char) ?? (codeUnit - 55);
      for (final digit in replacement.toString().codeUnits) {
        remainder = (remainder * 10 + digit - 48) % 97;
      }
    }
    return remainder == 1;
  }
}

class _TurkishIbanInputFormatter extends TextInputFormatter {
  const _TurkishIbanInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw =
        newValue.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final digits = raw.startsWith('TR')
        ? raw.substring(2).replaceAll(RegExp(r'[^0-9]'), '')
        : raw.startsWith('T')
            ? raw.substring(1).replaceAll(RegExp(r'[^0-9]'), '')
            : raw.replaceAll(RegExp(r'[^0-9]'), '');
    final normalized = 'TR$digits';
    final limited =
        normalized.length > 26 ? normalized.substring(0, 26) : normalized;
    final buffer = StringBuffer();

    for (var i = 0; i < limited.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(limited[i]);
    }

    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
