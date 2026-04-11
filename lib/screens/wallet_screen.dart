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
import '../services/email_service.dart';
import 'package:http/http.dart' as http;

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  final _amountController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                _buildBalanceCard(user.walletBalance, user.escrowBalance, user.pendingWithdrawals),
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
      await http.get(Uri.parse('${AppConstants.workerBaseUrl}/api/process-chain'));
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
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF8B5CF6),
            Color(0xFF3B82F6),
            Color(0xFF06D6A0),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accentPurple.withOpacity(0.25),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Toplam Bakiye',
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '₺${balance.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.5,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_rounded, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Text(
                  'Escrow: ₺${escrow.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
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
      String label, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.withOpacity(0.1),
              color.withOpacity(0.04),
            ],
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
    final isPending = t.description?.contains('Bekliyor') == true || t.description?.contains('Alındı') == true;
    final color = isPending
        ? AppTheme.accentOrange
        : (isIncome ? AppTheme.accentGreen : AppTheme.accentRed);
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
                        isPending
                            ? Icons.access_time_rounded
                            : (isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded),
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
                            t.description ?? DateFormat('dd MMM HH:mm', 'tr').format(t.createdAt),
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${isIncome ? '+' : ''}₺${t.amount.toStringAsFixed(2)}',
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGreen.withOpacity(0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.currency_bitcoin_rounded, color: AppTheme.accentGreen),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Kripto (USDT) İle Yükle',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Uygulamada harcamak istediğiniz TL bakiye siparişini girin. Size özel USDT gönderme adresi oluşturulacaktır.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Bakiye Tutarı (₺)',
                prefixIcon: Icon(Icons.payments_rounded),
              ),
            ),
            const SizedBox(height: 12),
            // Quick amounts
            Wrap(
              spacing: 8,
              children: [100, 250, 500, 1000].map((amount) {
                return ActionChip(
                  label: Text('₺$amount'),
                  onPressed: () =>
                      _amountController.text = amount.toString(),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => _generateCryptoPayment(ctx),
                child: const Text('Ödeme Talebi Oluştur'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Binance API'den güncel USDT/TRY kurunu çeker. Başarısız olursa fallback kullanır.
  Future<double> _fetchLiveUsdtRate() async {
    try {
      // Önce kendi Worker endpoint'imizden dene
      final workerRes = await http.get(Uri.parse('${AppConstants.workerBaseUrl}/api/usdt-rate'))
          .timeout(const Duration(seconds: 5));
      if (workerRes.statusCode == 200) {
        final data = Uri.decodeFull(workerRes.body);
        final rate = double.tryParse(RegExp(r'"rate"\s*:\s*([\d.]+)').firstMatch(data)?.group(1) ?? '');
        if (rate != null && rate > 0) return rate;
      }
    } catch (_) {}

    try {
      // Fallback: Direkt Binance API
      final binanceRes = await http.get(Uri.parse('https://api.binance.com/api/v3/ticker/price?symbol=USDTTRY'))
          .timeout(const Duration(seconds: 5));
      if (binanceRes.statusCode == 200) {
        final rate = double.tryParse(RegExp(r'"price"\s*:\s*"([\d.]+)"').firstMatch(binanceRes.body)?.group(1) ?? '');
        if (rate != null && rate > 0) return rate;
      }
    } catch (_) {}

    // Son çare: Hardcoded fallback
    return AppConstants.usdToTryRate;
  }

  Future<void> _generateCryptoPayment(BuildContext ctx) async {
    final amountTry = double.tryParse(_amountController.text);
    if (amountTry == null || amountTry < 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimum 50 ₺ girmelisiniz')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // 1) Güncel USDT/TRY kurunu Binance'dan çek
    final liveRate = await _fetchLiveUsdtRate();
    final baseUsdt = amountTry / liveRate;
    
    // 2) Generate random 4 digit fractional part to uniquely identify this transaction
    final randomFraction = Random().nextInt(8999) + 1000; // e.g. 1954
    final fractionString = (randomFraction / 10000).toStringAsFixed(4).substring(1); // e.g. .1954
    final exactAmountUsdt = double.parse(baseUsdt.toInt().toString() + fractionString);

    try {
      // 3) Create Intent in DB
      await ref.read(databaseServiceProvider).createDepositIntent(user.uid, amountTry, exactAmountUsdt);
      
      _amountController.clear();
      if (ctx.mounted) Navigator.pop(ctx);

      // 4) Show the Crypto Wallet Information Screen
      if (mounted) {
        _showCryptoInvoiceScreen(exactAmountUsdt);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    }
  }

  void _showCryptoInvoiceScreen(double requiredAmountUsdt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.accentTeal.withOpacity(0.15),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: QrImageView(
                data: AppConstants.masterUsdtWallet,
                version: QrVersions.auto,
                size: 160.0,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'AŞAĞIDAKİ ADRESE TAM OLARAK',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '$requiredAmountUsdt USDT',
              style: const TextStyle(
                color: AppTheme.accentTeal,
                fontSize: 32,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'gönderin. Bakiye anında yüklenecektir.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 24),
            
            // Network Warning
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.accentRed.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.accentRed.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_rounded, color: AppTheme.accentRed, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'DİKKAT: Yalnızca BSC (BEP20) ağı üzerinden ödeme yapınız. Ve eksik/fazla tutar girmeyiniz.',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Address Section
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Şirket USDT (BEP20) Adresi', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppConstants.masterUsdtWallet,
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, color: AppTheme.accentTeal, size: 20),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: AppConstants.masterUsdtWallet));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cüzdan Adresi Kopyalandı!')));
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            Container(
              padding: const EdgeInsets.all(12),
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppTheme.accentGreen.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentGreen),
                  ),
                  SizedBox(width: 10),
                  Text('Ödeme Ağı Dinleniyor...', style: TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Kapat (Ödeme Yaptım)'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showWithdrawDialog(double balance) {
    final withdrawController = TextEditingController();
    final walletController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          24, 28, 24, MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentPurple.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.accentPurple),
                ),
                const SizedBox(width: 16),
                const Text(
                  'Çekim Talebi Yarat',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primaryDark,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withOpacity(0.04)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Kullanılabilir Bakiye', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text('₺${balance.toStringAsFixed(2)}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('Minimum Çekim', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text('₺${AppConstants.minWithdrawTry.toStringAsFixed(0)}', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 16, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: withdrawController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: 'Çekilecek Tutar (₺)',
                prefixIcon: const Icon(Icons.currency_lira_rounded),
                filled: true,
                fillColor: Colors.white.withOpacity(0.03),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppTheme.accentPurple),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: walletController,
              decoration: InputDecoration(
                labelText: 'Binance USDT (BEP20) Adresiniz',
                prefixIcon: const Icon(Icons.wallet_rounded),
                filled: true,
                fillColor: Colors.white.withOpacity(0.03),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppTheme.accentPurple),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('İptal'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppTheme.accentPurple, AppTheme.accentBlue],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.accentPurple.withOpacity(0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () async {
                        final amount = double.tryParse(withdrawController.text);
                        final address = walletController.text.trim();
                        
                        if (amount == null || amount <= 0 || amount > balance) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Geçersiz veya yetersiz tutar girdiniz.')),
                          );
                          return;
                        }
                        
                        if (amount < AppConstants.minWithdrawTry) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Minimum çekim tutarı ₺${AppConstants.minWithdrawTry.toStringAsFixed(0)} olmalıdır.')),
                          );
                          return;
                        }
                        
                        if (address.isEmpty || !address.startsWith('0x') || address.length < 40) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Geçerli bir BSC (BEP20) cüzdan adresi giriniz.')),
                          );
                          return;
                        }
                        
                        if (ctx.mounted) Navigator.pop(ctx);
                        
                        final user = FirebaseAuth.instance.currentUser;
                        if (user != null) {
                          try {
                            await ref.read(databaseServiceProvider).createWithdrawRequest(user.uid, amount, address);
                            
                            EmailService.sendWithdrawalNotification(
                              userEmail: user.email ?? 'Bilinmeyen E-posta',
                              amountTry: amount,
                              bep20Address: address,
                            );

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('✅ Çekim talebiniz başarıyla oluşturuldu!'),
                                  backgroundColor: AppTheme.accentGreen,
                                ),
                              );
                            }
                          } catch (e) {
                             if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Hata oluştu: $e')),
                              );
                            }
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text(
                        'Talebi Onayla',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
