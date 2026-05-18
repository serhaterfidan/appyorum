import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/theme/app_theme.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    final requestsAsync = ref.watch(withdrawalRequestsProvider);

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
