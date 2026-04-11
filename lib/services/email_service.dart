import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/constants.dart';

class EmailService {
  static Future<void> sendWithdrawalNotification({
    required String userEmail,
    required double amountTry,
    required String bep20Address,
  }) async {
    const String targetEmail = 'betulusluagency@gmail.com';
    const String domain = 'sandbox87a26811fce34bc5a56ad5b89644f845.mailgun.org';
    
    // Geriye dönük Mailgun API anahtarının eklendiğini kontrol et (hata fırlatmaması için)
    if (AppConstants.mailgunApiKey == 'BURAYA_MAILGUN_API_KEY_GELECEK') {
      debugPrint('Mailgun API Key eksik, mail gönderimi atlandı.');
      return; 
    }

    final url = Uri.parse('https://api.mailgun.net/v3/$domain/messages');
    final authToken = base64Encode(utf8.encode('api:${AppConstants.mailgunApiKey}'));
    
    // QR Code for Binance transfer (Google Charts API is used to prevent Gmail Proxy blocking)
    final qrCodeUrl = 'https://chart.googleapis.com/chart?chs=250x250&cht=qr&chl=$bep20Address';

    final response = await http.post(
      url,
      headers: {
        'Authorization': 'Basic $authToken',
      },
      body: {
        'from': 'AppYorum Sistem <postmaster@sandbox87a26811fce34bc5a56ad5b89644f845.mailgun.org>',
        'to': targetEmail,
        'subject': '💸 Yeni Çekim Talebi - ${DateTime.now().millisecondsSinceEpoch}',
        'html': '''
          <div style="font-family: sans-serif; max-width: 500px; margin: auto; padding: 20px; border: 1px solid #ddd; border-radius: 10px;">
            <h2 style="color: #7C3AED;">Yeni Çekim (Cashout) Talebi</h2>
            <p><strong>GÖNDERİLECEK TUTAR:</strong> ₺${amountTry.toStringAsFixed(2)}</p>
            <p><strong>KULLANICI:</strong> $userEmail</p>
            <hr />
            <p style="font-size: 13px; color: #555;">Kullanıcının teslim edilmesini istediği Binance USDT (BEP20) Adresi:</p>
            <div style="background-color: #f7f7f7; padding: 12px; border-radius: 6px; word-break: break-all; font-family: monospace; font-size: 14px; font-weight: bold;">
              $bep20Address
            </div>
            
            <p style="text-align: center; margin-top: 20px;">
              <strong>Hızlı Gönderim İçin QR Kodunu Okutun:</strong><br><br>
              <img src="$qrCodeUrl" alt="Cüzdan Adresi QR" style="border-radius: 10px; width: 250px; height: 250px; border: 2px solid #00D1B2;" />
            </p>
          </div>
        ''',
      },
    );

    if (response.statusCode != 200) {
      debugPrint('Mail Gönderilemedi: \${response.statusCode} - \${response.body}');
    } else {
      debugPrint('Mail Başarıyla Gönderildi: \${targetEmail}');
    }
  }
}
