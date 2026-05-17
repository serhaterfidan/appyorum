class WithdrawalRequestModel {
  final String id;
  final String userId;
  final String userEmail;
  final double userBalance;
  final double userPendingWithdrawals;
  final double amount;
  final String address;
  final String payoutMethod;
  final String cryptoCurrency;
  final String cryptoNetwork;
  final double? cryptoAmountUsdt;
  final double? cryptoRateTry;
  final String ibanFullName;
  final String iban;
  final String status;
  final String mailStatus;
  final String? txId;
  final String? txHash;
  final bool completedManually;
  final DateTime createdAt;
  final DateTime? updatedAt;

  WithdrawalRequestModel({
    required this.id,
    required this.userId,
    required this.userEmail,
    required this.userBalance,
    required this.userPendingWithdrawals,
    required this.amount,
    required this.address,
    required this.payoutMethod,
    required this.cryptoCurrency,
    required this.cryptoNetwork,
    this.cryptoAmountUsdt,
    this.cryptoRateTry,
    required this.ibanFullName,
    required this.iban,
    required this.status,
    required this.mailStatus,
    this.txId,
    this.txHash,
    this.completedManually = false,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isPending => status == 'pending';
  bool get isMailSent => mailStatus == 'mail_sent';
  bool get isIban =>
      payoutMethod == 'iban' ||
      _looksLikeTurkishIban(iban) ||
      _looksLikeTurkishIban(address);
  bool get hasCryptoAmount => cryptoAmountUsdt != null && cryptoAmountUsdt! > 0;
  String get cryptoAssetLabel =>
      '${cryptoCurrency.isEmpty ? 'USDT' : cryptoCurrency} (${cryptoNetwork.isEmpty ? 'BEP20' : cryptoNetwork})';
  String get cryptoAmountLabel => hasCryptoAmount
      ? '${cryptoAmountUsdt!.toStringAsFixed(2)} ${cryptoCurrency.isEmpty ? 'USDT' : cryptoCurrency}'
      : 'USDT tutarı kaydedilmemiş';
  String get cryptoRateLabel => cryptoRateTry != null && cryptoRateTry! > 0
      ? '1 ${cryptoCurrency.isEmpty ? 'USDT' : cryptoCurrency} = ₺${cryptoRateTry!.toStringAsFixed(2)}'
      : 'Kur kaydedilmemiş';
  String get destinationLabel =>
      isIban ? (iban.isNotEmpty ? iban : address) : address;
  String get displayFullName =>
      ibanFullName.isNotEmpty ? ibanFullName : 'Ad soyad yok';

  static bool _looksLikeTurkishIban(String value) {
    final normalized = value.replaceAll(' ', '').toUpperCase();
    return RegExp(r'^TR\d{24}$').hasMatch(normalized);
  }

  factory WithdrawalRequestModel.fromRTDB(
    String key,
    Map<dynamic, dynamic> data, {
    Map<dynamic, dynamic>? userData,
  }) {
    return WithdrawalRequestModel(
      id: data['id']?.toString() ?? key,
      userId: data['userId']?.toString() ?? '',
      userEmail:
          userData?['email']?.toString() ?? data['userEmail']?.toString() ?? '',
      userBalance: (userData?['walletBalance'] as num?)?.toDouble() ?? 0.0,
      userPendingWithdrawals:
          (userData?['pendingWithdrawals'] as num?)?.toDouble() ?? 0.0,
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      address: data['address']?.toString() ?? '',
      payoutMethod: data['payoutMethod']?.toString() ?? 'crypto',
      cryptoCurrency: data['cryptoCurrency']?.toString() ?? 'USDT',
      cryptoNetwork: data['cryptoNetwork']?.toString() ?? 'BEP20',
      cryptoAmountUsdt: (data['cryptoAmountUsdt'] as num?)?.toDouble(),
      cryptoRateTry: (data['cryptoRateTry'] as num?)?.toDouble(),
      ibanFullName: data['ibanFullName']?.toString() ?? '',
      iban: data['iban']?.toString() ?? data['address']?.toString() ?? '',
      status: data['status']?.toString() ?? 'pending',
      mailStatus: data['mailStatus']?.toString() ?? 'unknown',
      txId: data['txId']?.toString(),
      txHash: data['txHash']?.toString(),
      completedManually: data['completedManually'] == true,
      createdAt: data['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['createdAt'] as int)
          : DateTime.now(),
      updatedAt: data['updatedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['updatedAt'] as int)
          : null,
    );
  }
}
